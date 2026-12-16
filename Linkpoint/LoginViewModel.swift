import Foundation
import Observation
import SwiftUI

// MARK: - Login state machine (design B.3, macOS form)
//
// Two modes, one screen: grid login (grid picker + first/last name +
// password) and saved-account select (the sidebar source list). The
// view model owns the form state and drives `CoreLoginService`; it
// never touches the base framework directly.

/// One saved account profile: name + grid only — the secret lives in
/// the Keychain (MacKeychainStore), never in this record.
///
/// Mirror cycle 341 (Android `SavedAccountProfiles`): `lastLoginMs`
/// is the trunk's recency stamp — milliseconds since epoch of the
/// last successful login as this account, 0 when never logged in
/// (legacy profiles decode with the synthesized Codable default).
/// The list is sorted by it, newest first, and capped at 16
/// (`SavedAccountProfile.maxStoredProfiles`).
struct SavedAccount: Codable, Hashable, Identifiable {
    var id: String { fullName + "|" + gridKey + "|" + (gridLoginUrl ?? "") }
    var firstName: String
    var lastName: String
    var gridKey: String
    /// The grid's login URL, so a saved custom grid resolves to the
    /// same grid (all custom grids share the key "custom").
    var gridLoginUrl: String? = nil
    var start: String
    var lastLoginMs: Int64 = 0

    var fullName: String { "\(firstName) \(lastName)" }

    /// Case-insensitive identity (the trunk's `SavedAccountProfile.
    /// normalizedIdentity`, en_US lowercase) — plus the login URL:
    /// the trunk's two-field key would collide two custom grids
    /// (all share key "custom"), so the macOS identity carries the
    /// URL (D-C341-3). Used by the upsert/remove funnels so
    /// "Test Resident" and "test resident" on one grid never
    /// duplicate.
    func normalizedIdentity() -> String {
        let locale = SavedAccountCodec.usLocale
        return "\(fullName.lowercased(with: locale))|\(gridKey.lowercased(with: locale))|\(gridLoginUrl?.lowercased(with: locale) ?? "")"
    }
}

// MARK: - Saved login profiles (O3 spec §3/§6, PC `PcLoginProfile`, mirror cycle 137)
//
// The macOS translation of the PC's saved-profiles surface: the
// sidebar source list IS the profile surface (B.3) — no dropdown
// is added — and these pure helpers are the SAVE / REMOVE rules
// the sidebar buttons drive. A profile is a name + grid + start;
// NEVER a password — the secret lives in the Keychain (see
// `MacKeychainStore`), never in this record.

/// Upsert a saved profile by identity — the trunk's
/// `Prefs.upsertSavedAccount`, translated: an existing entry with
/// the same identity is replaced, a new one appends. Differences,
/// all deliberate (D-C341-3/4/5): the match is the case-insensitive
/// `normalizedIdentity()` (name + grid + login URL, so two custom
/// grids never collide and "Test Resident" never duplicates
/// "test resident"); the list is then sorted by `lastLoginMs`,
/// newest first (the trunk's `sortedByDescending`), and capped at
/// `SavedAccountProfile.maxStoredProfiles` (16). A blank name never
/// saves. A profile-only save (lastLoginMs 0) sorts to the end until
/// a real login stamps it — the trunk stamps only on login.
func upsertSavedAccount(_ account: SavedAccount, into accounts: [SavedAccount]) -> [SavedAccount] {
    guard !account.fullName.trimmingCharacters(in: .whitespaces).isEmpty else { return accounts }
    var next = accounts.filter { $0.normalizedIdentity() != account.normalizedIdentity() }
    next.insert(account, at: 0)
    // Swift's `sort` is stable: equal timestamps keep file order,
    // the trunk's `sortedByDescending` behaviour (vector V6).
    next.sort { $0.lastLoginMs > $1.lastLoginMs }
    return Array(next.prefix(SavedAccountProfile.maxStoredProfiles))
}

/// Remove the saved profile with this identity — the trunk's
/// `Prefs.removeSavedAccount`, translated (the match is the
/// case-insensitive identity now, not the exact name + grid key).
func removeSavedAccount(_ account: SavedAccount, from accounts: [SavedAccount]) -> [SavedAccount] {
    accounts.filter { $0.normalizedIdentity() != account.normalizedIdentity() }
}

extension SavedAccount {
    /// The macOS grid keys a saved profile may name (O3 spec §6):
    /// the built-ins' keys, including the macOS local key
    /// "local-opensim" (the PC's "local" is the same grid under
    /// the PC's key — never conflated) and the on-device local
    /// region key "local" (Android PR #23, mirror cycle 180 —
    /// a DIFFERENT grid from local-opensim: the simulator at
    /// :19000, not the dev OpenSim at :9000). Anything else
    /// loads as Agni (fail-open, PC V-O3-5).
    static var knownGridKeys: Set<String> {
        ["agni", "aditi", "osgrid", "kitely", "local-opensim", "local", "custom"]
    }

    /// Fail-open load rule (PC `PcLoginProfile.sanitized` V-O3-5):
    /// an unknown grid key loads as Agni, a start that is neither
    /// "last" / "home" nor a `uri:` start that actually parses
    /// (`MacSlurlParser.parse` — the same parser the custom-start
    /// field and the saved-account restore path use) loads as
    /// "last"; a blank name drops the entry (nil). Applied on
    /// every load — a hand-edited defaults file can never wedge
    /// the login.
    static func sanitized(_ account: SavedAccount) -> SavedAccount? {
        let first = account.firstName.trimmingCharacters(in: .whitespaces)
        let last = account.lastName.trimmingCharacters(in: .whitespaces)
        guard !first.isEmpty, !last.isEmpty else { return nil }
        // Android PR #23 (mirror cycle 180): the legacy "mock"
        // preset key maps onto the on-device local region — the
        // trunk's `Grid.byKey` returns LOCAL for LEGACY_MOCK_KEY,
        // and `Prefs.gridKey` migrates it on read. A macOS profile
        // stored under "mock" lands on the local region, never on
        // Agni; "local-opensim" profiles are untouched (a
        // different grid — see `knownGridKeys`).
        let gridKey: String
        if account.gridKey == "mock" {
            gridKey = "local"
        } else {
            gridKey = knownGridKeys.contains(account.gridKey) ? account.gridKey : "agni"
        }
        let start: String
        if account.start == "last" || account.start == "home" {
            start = account.start
        } else if account.start.lowercased().hasPrefix("uri:"),
                  MacSlurlParser.parse(account.start) != nil {
            start = account.start
        } else {
            start = "last"
        }
        return SavedAccount(
            firstName: first, lastName: last,
            gridKey: gridKey, gridLoginUrl: account.gridLoginUrl,
            start: start, lastLoginMs: account.lastLoginMs)
    }
}

@MainActor
@Observable
final class LoginViewModel {
    // Mirror cycle 644 (@Observable batch 24, final): the
    // dedicated form-binding batch. Every formerly published
    // form/progress property is tracked; LoginView binds via
    // @Bindable, SessionView / JoinView / MacPresenceViews
    // read plainly, LinkpointApp owns with @State. The MFA
    // hash + last-submitted token are @ObservationIgnored —
    // no view reads them (secrets-adjacent internals).
    // Form state — tab order follows the visual order (B.3):
    // grid → first name → last name → password → Log In.
    var grid: LinkpointGrid = .agni
    var customGrids: [LinkpointGrid] = []
    var firstName = ""
    var lastName = ""
    var password = ""
    var showPassword = false
    var rememberAccount = false
    var startLocation = "last"

    // Custom start location (mirror cycle 74 — SLurl): the
    // trunk's `LoginScreen` custom-start mode, translated. When
    // `customStartMode` is on, the login sends
    // `startLocation` as the parsed destination's
    // `uri:Region&x&y&z` (base `LoginClient.normalizeStart`
    // accepts exactly that form); the text field holds the raw
    // input and `selectedDestination` the last valid parse, or
    // nil while the input does not parse (the field shows the
    // trunk's "Enter a valid region name, Region/x/y/z, or
    // SLurl" copy). An invalid input leaves `startLocation`
    // untouched — the trunk's behaviour, not a new gate.
    var customStartMode = false
    var customStartInput = ""
    var selectedDestination: MacSlurlDestination?

    // Saved accounts (sidebar source list, B.3).
    var savedAccounts: [SavedAccount] = []
    var selectedSavedAccount: SavedAccount?

    // Login progress / outcome.
    var isLoggingIn = false
    var error: LoginError?
    var session: SessionInfo?

    // Connect-failure surfacing (mirror cycle 653,
    // MacConnectFailure653): the one recorded
    // connect(result:) failure for THIS window's session
    // account, shown as a session-window banner + details
    // sheet + Session-menu item. Exactly-once and
    // account-keyed by policy; cleared on logout,
    // account switch, and a fresh login attempt. The
    // session is honestly not connected while this is
    // present - no CONNECTED claim rides alongside it.
    var connectFailureNotice: MacConnectFailure653.Notice?
    var showConnectFailureSheet = false

    func clearConnectFailure() {
        if connectFailureNotice != nil { connectFailureNotice = nil }
        if showConnectFailureSheet { showConnectFailureSheet = false }
    }

    // Terms of Service acceptance (mirror cycle 110, TPV): whether
    // the user has explicitly accepted THIS grid's ToS in-app.
    // Seeded from the per-grid store on init and on every grid
    // change (`refreshTosAcceptance`); the login screen's checkbox
    // writes it through `setTosAccepted`, which persists it at
    // once. Accepting on one grid never accepts another — the
    // store is keyed per grid (`MacTosAcceptanceStore`).
    var tosAccepted = false
    private let tosAcceptance = MacTosAcceptanceStore()

    // MFA (mirror cycle 418, Android PR64 `e46dd861`): an inline
    // field in the login window's form — Tab order after the
    // password, Return submits — shown per
    // `MacMfaHardening.showsMfaField` (NeedsMfa, agni/aditi up
    // front, or input already typed), replacing the B.3 sheet.
    // `mfaHash` lets a later login skip the challenge;
    // remember = false clears it (contract point 4).
    var mfaToken = ""
    /// NeedsMfa: the grid challenged (or rejected a code) and the
    /// next submit must carry a code. Drives the field, the
    /// submit gate, and the "Verify & Log in" label.
    var mfaChallengePending = false
    /// Contract point 3, latched at the failure that set it.
    var mfaCodeRejected = false
    @ObservationIgnored private var mfaHash = ""
    /// The sanitized token the last attempt actually submitted —
    /// the token arm of the `rejectedCode` rule.
    @ObservationIgnored private var lastSubmittedMfaToken = ""

    /// Contract point 5a, against the live form state.
    var showsMfaField: Bool {
        MacMfaHardening.showsMfaField(
            needsMfa: mfaChallengePending, gridKey: grid.key, input: mfaToken)
    }

    /// Contract point 6a, against the live form state.
    var mfaFieldShowsError: Bool {
        MacMfaHardening.mfaFieldShowsError(rejectedCode: mfaCodeRejected, input: mfaToken)
    }

    /// Contract point 6b.
    var submitButtonTitle: String {
        MacMfaHardening.submitTitle(needsMfa: mfaChallengePending)
    }

    /// Contract point 6: changing account clears the MFA input
    /// and the challenge prompt — a code typed for one account
    /// never rides another account's login.
    func clearMfaForAccountChange() {
        // Equal-value suppression (cycle 644): account change
        // with no MFA state in flight invalidates nothing.
        if !mfaToken.isEmpty { mfaToken = "" }
        if mfaChallengePending { mfaChallengePending = false }
        if mfaCodeRejected { mfaCodeRejected = false }
        lastSubmittedMfaToken = ""
    }

    private let service: CoreLoginService

    /// The live session owner for the current login, if
    /// one was attached (mirror cycle 650): the seam
    /// LinkpointApp reads to hand the owner's
    /// ViewerSession to the friends/recovery feeds.
    /// The service itself stays private.
    var liveSessionOwner: MacViewerSession? {
        service.liveSession
    }
    private let savedAccountsKey = "app.linkpoint.mac.savedAccounts"
    /// The codec store (mirror cycle 341, D-C341-1): the trunk's
    /// pipe-delimited wire string. The JSON key above is the legacy
    /// store — read once for migration, kept as a backup, never
    /// written again.
    private let savedAccountsCodecKey = "app.linkpoint.mac.savedAccountProfiles"

    init(service: CoreLoginService) {
        self.service = service
        // Custom grids FIRST: the codec load resolves custom-grid
        // profiles by grid label (= the custom grid's name), so
        // the grid list must exist before profiles load (D-C341-2).
        loadCustomGrids()
        loadSavedAccounts()
        if let first = savedAccounts.first {
            selectSavedAccount(first)
        }
        refreshTosAcceptance()
    }

    // MARK: - Terms of Service acceptance (mirror cycle 110, TPV)

    /// Re-read this grid's acceptance from the store — called on
    /// init, on every grid change (the view's `onChange(of: grid)`,
    /// saved-account selection, custom-grid add), so the checkbox
    /// always shows THIS grid's state (Android `LaunchedEffect
    /// (gridKey)` parity, `LoginScreen.kt:157`).
    func refreshTosAcceptance() {
        let accepted = tosAcceptance.accepted(gridKey: MacTosAcceptanceStore.storageKey(for: grid))
        if accepted != tosAccepted { tosAccepted = accepted }
    }

    /// The login screen's checkbox writes through here: persist at
    /// once (so a crash after checking still counts), then publish.
    /// Un-checking clears the stored acceptance for this grid and
    /// re-blocks login (spec vector V7).
    func setTosAccepted(_ accepted: Bool) {
        tosAcceptance.setAccepted(accepted, gridKey: MacTosAcceptanceStore.storageKey(for: grid))
        if accepted != tosAccepted { tosAccepted = accepted }
    }

    // MARK: - Login

    /// Contract point 5b (`MacMfaHardening.canSubmit`): Working,
    /// blank name, empty password, unaccepted ToS, custom start
    /// with no destination, or NeedsMfa with an empty sanitized
    /// code each block submit.
    var canLogIn: Bool {
        MacMfaHardening.canSubmit(
            working: isLoggingIn,
            firstName: firstName,
            lastName: lastName,
            password: password,
            tosAccepted: tosAccepted,
            customStartMode: customStartMode,
            hasCustomDestination: selectedDestination != nil,
            needsMfa: mfaChallengePending,
            mfaInput: mfaToken)
    }

    // MARK: - U-64 account creation (design §14, mirror cycle 20)

    /// The LINKS row (CREATE ACCOUNT) is visible if and only if
    /// the selected grid is a Linden system grid (spec §7) —
    /// hidden, never greyed, on OpenSim / custom grids. The gate
    /// is the CORE gate in `AccountCreation.swift`
    /// (`JoinFlow.isAccountCreationAvailable`, cycle 26), never
    /// `LinkpointGrid.isSecondLife` (a substring check that
    /// passes evil hosts).
    var isCreateAccountVisible: Bool {
        macIsSecondLifeLoginServer(grid.loginUrl)
    }

    /// The FORGOT PASSWORD? link rides the same system-grid gate
    /// (core `JoinFlow.isForgotPasswordAvailable` — the same gate
    /// as create-account; the official viewer sets
    /// `forgot_password_text` visibility on the same
    /// `isSystemGrid()` check). G-U64-1 CLOSED in cycle 26: the
    /// URL is pinned in core and the link opens externally.
    var isForgotPasswordVisible: Bool {
        macIsSecondLifeLoginServer(grid.loginUrl)
    }

    /// Apply a valid `join/<username>/<password>` handoff (spec
    /// §6): fill the form's name + password fields, save a
    /// profile (name + grid + start, NO password) if no profile
    /// with that name+grid already exists, and leave the login
    /// call itself unchanged. The password lives ONLY in the
    /// form field from this moment — it is never written to the
    /// Keychain, never written to a profile, never logged. If
    /// the user closes the app without logging in, the password
    /// is gone — that is the rule, not a bug. Remember-password
    /// has no effect in M2 (K-U64-4): there is no password store
    /// to set it on.
    func applyJoinPrefill(_ prefill: MacJoinPrefill) {
        firstName = prefill.firstName
        lastName = prefill.lastName
        password = prefill.password
        saveAccountProfileOnly(
            firstName: prefill.firstName,
            lastName: prefill.lastName,
            start: startLocation)
    }

    /// Save a name+grid+start profile WITHOUT a Keychain hash —
    /// the remember-name half of `setCredentialFields`. A no-op
    /// when a profile with that name+grid already exists.
    private func saveAccountProfileOnly(firstName: String, lastName: String, start: String) {
        var account = SavedAccount(
            firstName: firstName,
            lastName: lastName,
            gridKey: grid.key,
            gridLoginUrl: grid.loginUrl,
            start: start)
        // A profile-only save is NOT a login (D-C341-4): it keeps
        // the existing recency stamp when the profile already
        // exists, and stays 0 (never logged in) when new — the
        // trunk stamps `lastLoginMs` only on a successful login.
        if let existing = savedAccounts.first(where: { $0.normalizedIdentity() == account.normalizedIdentity() }) {
            account.lastLoginMs = existing.lastLoginMs
        }
        guard !savedAccounts.contains(where: { $0.normalizedIdentity() == account.normalizedIdentity() }) else {
            return
        }
        // Through the upsert funnel (sort + cap), not a raw
        // insert: a 0-stamp profile sorts to the end, never
        // to the front (D-C341-4/5).
        savedAccounts = upsertSavedAccount(account, into: savedAccounts)
        persistSavedAccounts()
        // Deliberately NOT setting `selectedSavedAccount`: the
        // view's onChange would call `selectSavedAccount`, which
        // replaces the password field with the Keychain hash —
        // empty for a profile-only account — and wipe the
        // prefilled password. The profile waits in the sidebar
        // until the user selects it.
    }

    func logIn() {
        error = nil
        clearConnectFailure()
        guard canLogIn else { return }
        isLoggingIn = true
        // Contract point 4: remember = false clears the stored
        // MFA hash before the attempt, so it cannot skip this
        // challenge either.
        mfaHash = MacMfaHardening.storedMfaHash(remember: rememberAccount, current: mfaHash) ?? ""
        // Contract point 1: only the sanitized token is submitted
        // (the inline field means a code typed up front on
        // agni/aditi rides the first attempt, Android parity).
        let submittedToken = MacMfaHardening.sanitizeMfaToken(mfaToken)
        lastSubmittedMfaToken = submittedToken
        Task {
            do {
                let info = try await service.login(
                    grid: grid,
                    firstName: firstName.trimmingCharacters(in: .whitespaces),
                    lastName: lastName.trimmingCharacters(in: .whitespaces),
                    password: password,
                    start: startLocation,
                    mfaToken: submittedToken,
                    mfaHash: mfaHash,
                    tosAccepted: tosAccepted)
                loginSucceeded(info)
            } catch let loginError as LoginError {
                loginFailed(loginError)
            } catch {
                loginFailed(.transport(error.localizedDescription))
            }
        }
    }

    // MARK: - Custom start location / SLurl (mirror cycle 74)

    /// Apply an external SLurl destination (deep link, or the
    /// login's own custom-start field via `applyCustomStartInput`
    /// once it parses): switch the grid when the link names a
    /// known one (the trunk's `matchKnownGridKey`, same as the
    /// trunk's login `LaunchedEffect`), then set the custom
    /// destination. The grid switch is the hint half — the
    /// destination itself is grid-independent (`uri:` carries
    /// no grid).
    func applySlurlDestination(_ dest: MacSlurlDestination) {
        if let key = MacSlurlParser.matchKnownGridKey(dest.gridHost),
           let matched = grid(forKey: key) {
            grid = matched
        }
        setCustomDestination(dest)
    }

    /// Parse the custom-start field as the user types: a valid
    /// region / coordinate string / SLurl sets the destination
    /// and the login `start` (`uri:Region&x&y&z`, plus the grid
    /// hint when the link names a known grid); an invalid input
    /// clears the destination and leaves `startLocation`
    /// untouched (the trunk's behaviour).
    func applyCustomStartInput(_ raw: String) {
        guard let parsed = MacSlurlParser.parse(raw) else {
            if selectedDestination != nil { selectedDestination = nil }
            return
        }
        if parsed != selectedDestination { selectedDestination = parsed }
        let uri = parsed.toStartLocationUri()
        if uri != startLocation { startLocation = uri }
        if let key = MacSlurlParser.matchKnownGridKey(parsed.gridHost),
           let matched = grid(forKey: key) {
            grid = matched
        }
    }

    /// Switch the Start picker: "last" / "home" clear the custom
    /// mode and destination; "custom" opens it and re-parses
    /// whatever the field already holds.
    func selectStartMode(_ mode: String) {
        if mode == "custom" {
            customStartMode = true
            applyCustomStartInput(customStartInput)
        } else {
            customStartMode = false
            selectedDestination = nil
            startLocation = mode
        }
    }

    /// Set the custom destination without touching the grid —
    /// the saved-account restore path, where the account's grid
    /// is authoritative and the SLurl's grid hint must not
    /// override it.
    private func setCustomDestination(_ dest: MacSlurlDestination) {
        selectedDestination = dest
        customStartMode = true
        customStartInput = dest.toCoordinatePath()
        startLocation = dest.toStartLocationUri()
    }

    /// Answer the MFA challenge from the inline field (cycle 418:
    /// the sheet is retired; the field, the gate, and the
    /// "Verify & Log in" label are the challenge surface). One
    /// submit path — `logIn` sanitizes and latches the submitted
    /// token for the `rejectedCode` rule.
    func answerMFA() {
        logIn()
    }

    private func loginSucceeded(_ info: SessionInfo) {
        isLoggingIn = false
        mfaToken = ""
        mfaChallengePending = false
        mfaCodeRejected = false
        lastSubmittedMfaToken = ""
        // Contract point 4, success side: a hash the grid issued
        // is only kept when remember is on. (Adopting a fresh
        // `mfa_hash` from the result still waits on `SessionInfo`
        // carrying one — see docs/MIRROR-CYCLE-418.md.)
        mfaHash = MacMfaHardening.storedMfaHash(remember: rememberAccount, current: mfaHash) ?? ""
        session = info
        clearConnectFailure()
        // Cycle 653: register before attachSession drives
        // connect, so the one failure cannot land before
        // the surface exists. Re-registered per login
        // because disconnect() clears the service seam.
        service.onConnectFailure = { [weak self] account, token, message in
            // The base completion may land off the main
            // actor; the notice is main-actor state.
            Task { @MainActor [weak self] in
            guard let self else { return }
            // Cycle 654: the token this login minted must
            // still be the service's current attempt - a
            // queued failure from a superseded same-
            // account login is stale, never a banner
            // over the live session.
            let decision = MacConnectAttempt654.decide(
                existing: connectFailureNotice,
                account: account,
                sessionAccount: session?.fullName,
                ownerTornDown: liveSessionOwner?.isTornDown ?? true,
                token: token,
                currentToken: service.connectAttempt)
            if decision == .present {
                connectFailureNotice = MacConnectFailure653.notice(
                    account: account, rawMessage: message)
            }
            }
        }
        // Adopt the session scope (mirror cycle 42): build the
        // session owner — one fresh `linkpointMainScope()` scope,
        // one `ViewerSession` on it — from the login's `Http`.
        // Since mirror cycle 652 attachSession() also drives
        // `connect(result:)` once from the retained LoginResult;
        // until base reports CONNECTED (or records a connect
        // failure) the session state is whatever base says.
        _ = service.attachSession()
        if rememberAccount {
            saveCurrentAccount()
        }
    }

    private func loginFailed(_ loginError: LoginError) {
        isLoggingIn = false
        error = loginError
        // Cycle 418: NeedsMfa latches the inline field + gate +
        // label; `rejectedCode` (point 3) latches from the code
        // and the token this attempt submitted, and the cleared
        // input makes the field error show (point 6a) until the
        // next code is typed.
        mfaChallengePending = loginError.needsMFA
        mfaCodeRejected = loginError.needsMFA && MacMfaHardening.isRejectedCode(
            code: loginError.mfaFailureCode,
            reason: nil,
            submittedToken: lastSubmittedMfaToken)
        if loginError.needsMFA {
            mfaToken = ""
        }
    }

    func logOut() {
        clearConnectFailure()
        service.disconnect()
        session = nil
        // The password field is cleared on logout; the saved hash in
        // the Keychain (if any) stays until the account is removed.
        password = ""
        mfaHash = ""
        clearMfaForAccountChange()
    }

    // MARK: - Saved accounts

    func selectSavedAccount(_ account: SavedAccount) {
        // Contract point 6: account change clears MFA + prompt.
        clearMfaForAccountChange()
        clearConnectFailure()
        selectedSavedAccount = account
        firstName = account.firstName
        lastName = account.lastName
        startLocation = account.start
        grid = grid(forKey: account.gridKey, loginUrl: account.gridLoginUrl) ?? .agni
        // A saved SLurl start (`uri:Region&x&y&z`) restores the
        // custom mode with its destination — grid untouched, the
        // account's grid is authoritative. Any other start
        // clears the custom mode.
        if startLocation.lowercased().hasPrefix("uri:"),
           let dest = MacSlurlParser.parse(startLocation) {
            setCustomDestination(dest)
        } else {
            customStartMode = false
            selectedDestination = nil
            customStartInput = ""
        }
        // The stored value is the base's "$1$"+md5 hash, which
        // LoginClient.hashPassword passes through untouched — the raw
        // password is never re-entered and never persisted.
        password = MacKeychainStore.passwordHash(account: account.fullName) ?? ""
        rememberAccount = !password.isEmpty
        // The grid just changed — re-read THIS grid's ToS acceptance.
        refreshTosAcceptance()
    }

    /// Save the form's current name + grid + start as a profile
    /// (O3 spec §3/§6, PC SAVE PROFILE, mirror cycle 137): upsert
    /// into the sidebar WITHOUT a login and WITHOUT a Keychain
    /// hash — the profile-only half of `saveCurrentAccount` (the
    /// `saveAccountProfileOnly` precedent). The selection is
    /// deliberately NOT changed: selecting the profile would call
    /// `selectSavedAccount`, which replaces the password field
    /// with the Keychain hash — empty for a profile-only account
    /// — and wipe a typed password. Returns false when the name
    /// is blank (the button is disabled then, so this is the
    /// belt under the braces).
    @discardableResult
    func saveProfileFromForm() -> Bool {
        let first = firstName.trimmingCharacters(in: .whitespaces)
        let last = lastName.trimmingCharacters(in: .whitespaces)
        guard !first.isEmpty, !last.isEmpty else { return false }
        var account = SavedAccount(
            firstName: first, lastName: last,
            gridKey: grid.key, gridLoginUrl: grid.loginUrl,
            start: startLocation)
        // A profile-only save is NOT a login (D-C341-4): keep
        // the existing recency stamp when re-saving a profile
        // that already has one.
        if let existing = savedAccounts.first(where: { $0.normalizedIdentity() == account.normalizedIdentity() }) {
            account.lastLoginMs = existing.lastLoginMs
        }
        savedAccounts = upsertSavedAccount(account, into: savedAccounts)
        persistSavedAccounts()
        return true
    }

    /// The sidebar row's grid line (O3 spec §3, PC `label`
    /// "name (gridKey)", mirror cycle 137): the resolved grid's
    /// human label, or the stored key when the grid no longer
    /// resolves (a custom grid deleted since the save).
    func gridLabel(for account: SavedAccount) -> String {
        grid(forKey: account.gridKey, loginUrl: account.gridLoginUrl)?.label ?? account.gridKey
    }

    /// Switch to a saved account (Android
    /// `ViewerHost.switchToSavedAccount`, translated): if a session
    /// is live, log out first; select the account (form prefill +
    /// Keychain hash); if the hash exists AND this grid's ToS is
    /// accepted, log in at once — otherwise the pre-filled form
    /// waits for Log In (Return). The trunk auto-logs-in only when
    /// a saved password exists and ToS is accepted; the macOS hash
    /// + per-grid ToS are the same two gates. Never stores or
    /// reads a raw password: the hash comes from the Keychain.
    /// The trunk waits up to 4 s for DISCONNECTED after logout;
    /// macOS `disconnect()` tears down local state synchronously,
    /// so no wait is needed here.
    func switchToSavedAccount(_ account: SavedAccount) {
        if session != nil {
            logOut()
        }
        selectSavedAccount(account)
        if !password.isEmpty && tosAccepted {
            logIn()
        }
    }

    func removeSavedAccount(_ account: SavedAccount) {
        savedAccounts = removeSavedAccount(account, from: savedAccounts)
        MacKeychainStore.removePasswordHash(account: account.fullName)
        persistSavedAccounts()
        if selectedSavedAccount == account {
            selectedSavedAccount = nil
            firstName = ""
            lastName = ""
            password = ""
        }
    }

    private func saveCurrentAccount() {
        var account = SavedAccount(
            firstName: firstName.trimmingCharacters(in: .whitespaces),
            lastName: lastName.trimmingCharacters(in: .whitespaces),
            gridKey: grid.key,
            gridLoginUrl: grid.loginUrl,
            start: startLocation)
        // Store the base's hash, not the password: `hashPassword`
        // (16-char truncation only for Second Life servers; whole
        // password for OpenSim) produces the "$1$"+md5 value, and the
        // base passes an already-hashed value through untouched — so
        // the Keychain-stored hash logs back in, and the raw password
        // is never persisted anywhere.
        let hash = service.hashPassword(password, for: grid)
        MacKeychainStore.storePasswordHash(hash, account: account.fullName)
        // The trunk's save-on-login (`ViewerHost.kt:657-665`):
        // stamp the recency clock (D-C341-4) and upsert through
        // the funnel (identity dedupe, recency sort, cap 16).
        account.lastLoginMs = Int64(Date().timeIntervalSince1970 * 1000)
        savedAccounts = upsertSavedAccount(account, into: savedAccounts)
        persistSavedAccounts()
        selectedSavedAccount = account
    }

    private func grid(forKey key: String, loginUrl: String? = nil) -> LinkpointGrid? {
        let grids = LinkpointGrid.builtIn + customGrids
        if let loginUrl {
            return grids.first { $0.loginUrl == loginUrl }
        }
        return grids.first { $0.key == key }
    }

    /// Resolve a wire profile back to a macOS profile
    /// (D-C341-2): built-ins resolve by grid key; a custom-grid
    /// profile resolves by grid LABEL (= the custom grid's name —
    /// the wire carries no login URL). An unresolvable grid fails
    /// open to Agni AT LOAD, so selection never has to guess.
    private func savedAccount(fromWire wire: SavedAccountProfile) -> SavedAccount? {
        guard let base = wire.toSavedAccount() else { return nil }
        let grid: LinkpointGrid
        if let builtin = LinkpointGrid.builtIn.first(where: { $0.key == wire.gridKey }) {
            grid = builtin
        } else if wire.gridKey == "custom",
                  let custom = customGrids.first(where: { $0.label == wire.gridLabel }) {
            grid = custom
        } else {
            grid = .agni
        }
        return SavedAccount(
            firstName: base.firstName, lastName: base.lastName,
            gridKey: grid.key, gridLoginUrl: grid.loginUrl,
            start: base.start, lastLoginMs: base.lastLoginMs)
    }

    private func loadSavedAccounts() {
        // 1. The codec store is authoritative once it exists —
        //    even when it decodes to empty (the user removed
        //    every account); the legacy JSON below is never
        //    re-read after migration, so a removal can never
        //    resurrect a deleted profile.
        if let wire = UserDefaults.standard.string(forKey: savedAccountsCodecKey) {
            savedAccounts = SavedAccountCodec.decode(wire)
                .compactMap { savedAccount(fromWire: $0) }
                .compactMap { SavedAccount.sanitized($0) }
            return
        }
        // 2. Legacy JSON store: migrate once into the codec
        //    format (D-C341-1). The JSON key stays on disk as a
        //    backup — never deleted, never read again while the
        //    codec key exists. A corrupt JSON file loads empty
        //    and does NOT write a codec store, so a later fix
        //    can still retry the migration.
        guard let data = UserDefaults.standard.data(forKey: savedAccountsKey),
              let decoded = try? JSONDecoder().decode([SavedAccount].self, from: data) else {
            savedAccounts = []
            return
        }
        // O3 fail-open (PC V-O3-5, mirror cycle 137): a stored
        // profile with an unknown grid, a bad start, or a blank
        // name loads sanitized — or not at all — never a throw.
        savedAccounts = decoded.compactMap { SavedAccount.sanitized($0) }
        persistSavedAccounts()
    }

    private func persistSavedAccounts() {
        let wire = savedAccounts.map { SavedAccountProfile(macAccount: $0, gridLabel: gridLabel(for: $0)) }
        UserDefaults.standard.set(SavedAccountCodec.encode(wire), forKey: savedAccountsCodecKey)
    }

    // MARK: - Custom grids (B.3: a popover on macOS)

    func addCustomGrid(name: String, loginUrl: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedUrl = loginUrl.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty, !trimmedUrl.isEmpty else { return }
        let grid = LinkpointGrid.custom(name: trimmedName, loginUrl: trimmedUrl)
        customGrids.removeAll { $0.label == trimmedName }
        customGrids.append(grid)
        persistCustomGrids()
        self.grid = grid
        // The grid just changed — re-read THIS grid's ToS acceptance.
        refreshTosAcceptance()
    }

    private func loadCustomGrids() {
        guard let data = UserDefaults.standard.data(forKey: "app.linkpoint.mac.customGrids"),
              let names = try? JSONDecoder().decode([[String]].self, from: data) else {
            return
        }
        customGrids = names.compactMap { pair in
            guard pair.count == 2 else { return nil }
            return LinkpointGrid.custom(name: pair[0], loginUrl: pair[1])
        }
    }

    private func persistCustomGrids() {
        let pairs = customGrids.compactMap { grid -> [String]? in
            if case .custom(let name, let url) = grid { return [name, url] }
            return nil
        }
        if let data = try? JSONEncoder().encode(pairs) {
            UserDefaults.standard.set(data, forKey: "app.linkpoint.mac.customGrids")
        }
    }
}

// MARK: - MFA hardening (mirror cycle 418, Android PR64 `e46dd861`)
//
// The Android MFA-hardening contract, translated to macOS desktop
// parameters (mouse + keyboard, Tab order through the login window's
// form, Return submits — never an iOS copy, no touch targets or
// safe areas). Pure policy: no SwiftUI, no base-framework calls, so
// the vectors below pin it without a window. `LoginViewModel` and
// `LoginView` drive it; `LinkpointBaseLoginService.mapFailure`
// uses the failure-code resolution.
//
// Contract, point for point:
//  1. `sanitizeMfaToken` strips whitespace plus U+00A0 / U+2007 /
//     U+202F, and '-' plus U+2010...U+2015 / U+2212; cap 32.
//  2. Failure reason falls back to `error_code`; an `mfa_hash`
//     that trims to empty is null (nil), never "".
//  3. `rejectedCode` = code `mfa_failed` OR reason `mfa_failure`
//     OR a non-empty submitted token.
//  4. remember = false clears the stored MFA hash.
//  5. The MFA field shows when NeedsMfa, or the grid is agni /
//     aditi, or the input is non-empty; input is filtered to
//     alphanumeric / space / dash, cap 32; submit is gated on
//     not-Working, non-blank name, non-empty password, ToS
//     accepted, custom-start having a destination, and — while
//     NeedsMfa — a non-empty sanitized code.
//  6. Changing account clears the MFA input and prompt; the
//     field error shows when `rejectedCode` and the sanitized
//     input is empty; the submit label becomes "Verify & Log in"
//     while NeedsMfa.
enum MacMfaHardening {
    /// Hard cap shared by sanitize and the input filter.
    static let maxTokenLength = 32

    /// Point 1: strip every whitespace scalar (including the
    /// no-break spaces authenticator apps and pasteboards love:
    /// U+00A0, U+2007, U+202F) and every dash variant ('-',
    /// U+2010...U+2015, U+2212 minus), then cap at 32 characters.
    static func sanitizeMfaToken(_ raw: String) -> String {
        let stripped: Set<Unicode.Scalar> = [
            "\u{00A0}", "\u{2007}", "\u{202F}",
            "-", "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}",
            "\u{2014}", "\u{2015}", "\u{2212}",
        ]
        let kept = raw.unicodeScalars.filter { scalar in
            !stripped.contains(scalar)
                && !CharacterSet.whitespacesAndNewlines.contains(scalar)
        }
        return String(String.UnicodeScalarView(kept).prefix(maxTokenLength))
    }

    /// Point 5 (input filter): as the user types or pastes, keep
    /// only alphanumeric / space / dash, cap 32. Grouping spaces
    /// and dashes survive typing; `sanitizeMfaToken` removes them
    /// at submit.
    static func filterMfaInput(_ raw: String) -> String {
        let kept = raw.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar)
                || scalar == " " || scalar == "-"
        }
        return String(String.UnicodeScalarView(kept).prefix(maxTokenLength))
    }

    /// Point 2a: the failure reason, falling back to `error_code`
    /// when the reason is missing or blank. Nil when both are.
    static func resolvedFailureReason(reason: String?, errorCode: String?) -> String? {
        let trimmedReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedReason, !trimmedReason.isEmpty { return trimmedReason }
        let trimmedCode = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedCode, !trimmedCode.isEmpty { return trimmedCode }
        return nil
    }

    /// Point 2b: an `mfa_hash` that trims to empty is null.
    static func normalizedMfaHash(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// Point 3: the submitted code counts as rejected when the
    /// failure code is `mfa_failed`, the reason is `mfa_failure`,
    /// or a (sanitized) token was actually submitted and the
    /// login still came back needing MFA.
    static func isRejectedCode(code: String?, reason: String?, submittedToken: String) -> Bool {
        code == "mfa_failed"
            || reason == "mfa_failure"
            || !sanitizeMfaToken(submittedToken).isEmpty
    }

    /// Point 4: remember = false clears the stored MFA hash;
    /// remember = true keeps it (normalized, point 2b).
    static func storedMfaHash(remember: Bool, current: String?) -> String? {
        remember ? normalizedMfaHash(current) : nil
    }

    /// Point 5a: show the MFA field while NeedsMfa, on the Linden
    /// grids (agni / aditi) up front, or whenever the user has
    /// already typed something (never yank a field away mid-entry
    /// on a grid switch).
    static func showsMfaField(needsMfa: Bool, gridKey: String, input: String) -> Bool {
        needsMfa || gridKey == "agni" || gridKey == "aditi" || !input.isEmpty
    }

    /// Point 5b: the submit gate. Working, a blank name, an empty
    /// password, unaccepted ToS, a custom start with no parsed
    /// destination, or NeedsMfa with an empty sanitized code each
    /// block submit.
    static func canSubmit(
        working: Bool,
        firstName: String,
        lastName: String,
        password: String,
        tosAccepted: Bool,
        customStartMode: Bool,
        hasCustomDestination: Bool,
        needsMfa: Bool,
        mfaInput: String
    ) -> Bool {
        !working
            && !firstName.trimmingCharacters(in: .whitespaces).isEmpty
            && !lastName.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
            && tosAccepted
            && !(customStartMode && !hasCustomDestination)
            && !(needsMfa && sanitizeMfaToken(mfaInput).isEmpty)
    }

    /// Point 6a: the field error shows exactly when a code was
    /// rejected and the (cleared) sanitized input is empty —
    /// typing the next code hides it again.
    static func mfaFieldShowsError(rejectedCode: Bool, input: String) -> Bool {
        rejectedCode && sanitizeMfaToken(input).isEmpty
    }

    /// Point 6b: the submit label while NeedsMfa; the macOS
    /// form's existing "Log In" otherwise.
    static func submitTitle(needsMfa: Bool) -> String {
        needsMfa ? "Verify & Log in" : "Log In"
    }
}

extension LoginError {
    /// The base failure-code spelling of this error, for the
    /// cycle-418 `rejectedCode` rule. Nil for non-MFA errors.
    var mfaFailureCode: String? {
        switch self {
        case .mfaFailed: return "mfa_failed"
        case .mfaRequired: return "mfa_required"
        default: return nil
        }
    }
}

/// Pinned vectors for the cycle-418 contract. Returns the list of
/// failures; empty means every vector holds. Pinned, not executed
/// on this VM (no Swift/Xcode toolchain — Apple proof pending).
enum MacMfaHardeningTestVectors {
    static func checkAll() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }
        typealias M = MacMfaHardening

        // 1. Sanitize: grouping spaces/dashes, no-break spaces,
        //    unicode dashes/minus, cap 32.
        check(M.sanitizeMfaToken("123 456") == "123456", "sanitize spaces")
        check(M.sanitizeMfaToken("123-456") == "123456", "sanitize dash")
        check(M.sanitizeMfaToken("12\u{00A0}34\u{2007}56\u{202F}78") == "12345678",
              "sanitize no-break spaces")
        check(M.sanitizeMfaToken("1\u{2010}2\u{2011}3\u{2012}4\u{2013}5\u{2014}6\u{2015}7\u{2212}8")
              == "12345678", "sanitize unicode dashes")
        check(M.sanitizeMfaToken("\t 12\n34 ") == "1234", "sanitize whitespace")
        check(M.sanitizeMfaToken(String(repeating: "7", count: 40)).count == 32,
              "sanitize cap 32")
        check(M.sanitizeMfaToken(" - ") == "", "sanitize to empty")

        // 2. Reason -> error_code fallback; mfa_hash empty -> nil.
        check(M.resolvedFailureReason(reason: "mfa_failure", errorCode: "x") == "mfa_failure",
              "reason wins")
        check(M.resolvedFailureReason(reason: "  ", errorCode: "mfa_failed") == "mfa_failed",
              "error_code fallback")
        check(M.resolvedFailureReason(reason: nil, errorCode: nil) == nil, "both nil")
        check(M.normalizedMfaHash("  abc ") == "abc", "hash trimmed")
        check(M.normalizedMfaHash("   ") == nil, "hash blank nil")
        check(M.normalizedMfaHash(nil) == nil, "hash nil")

        // 3. rejectedCode: each arm, and the all-clear case.
        check(M.isRejectedCode(code: "mfa_failed", reason: nil, submittedToken: ""),
              "rejected by code")
        check(M.isRejectedCode(code: nil, reason: "mfa_failure", submittedToken: ""),
              "rejected by reason")
        check(M.isRejectedCode(code: "mfa_required", reason: nil, submittedToken: "123 456"),
              "rejected by submitted token")
        check(!M.isRejectedCode(code: "mfa_required", reason: nil, submittedToken: " - "),
              "not rejected: no token submitted")

        // 4. remember = false clears the stored hash.
        check(M.storedMfaHash(remember: false, current: "abc") == nil, "remember off clears")
        check(M.storedMfaHash(remember: true, current: " abc ") == "abc", "remember on keeps")

        // 5. Field visibility, input filter, submit gate.
        check(M.showsMfaField(needsMfa: true, gridKey: "osgrid", input: ""), "show: NeedsMfa")
        check(M.showsMfaField(needsMfa: false, gridKey: "agni", input: ""), "show: agni")
        check(M.showsMfaField(needsMfa: false, gridKey: "aditi", input: ""), "show: aditi")
        check(M.showsMfaField(needsMfa: false, gridKey: "osgrid", input: "1"), "show: input")
        check(!M.showsMfaField(needsMfa: false, gridKey: "osgrid", input: ""), "hide: osgrid")
        check(M.filterMfaInput("12a 3-4!@#\u{00A0}5") == "12a 3-45", "filter alnum/space/dash")
        check(M.filterMfaInput(String(repeating: "9", count: 40)).count == 32, "filter cap 32")

        func submit(
            working: Bool = false, first: String = "Test", last: String = "Resident",
            password: String = "secret", tos: Bool = true,
            custom: Bool = false, destination: Bool = false,
            needsMfa: Bool = false, input: String = ""
        ) -> Bool {
            M.canSubmit(
                working: working, firstName: first, lastName: last,
                password: password, tosAccepted: tos,
                customStartMode: custom, hasCustomDestination: destination,
                needsMfa: needsMfa, mfaInput: input)
        }
        check(submit(), "submit: baseline")
        check(!submit(working: true), "submit: Working blocks")
        check(!submit(first: "  "), "submit: blank first name blocks")
        check(!submit(last: ""), "submit: blank last name blocks")
        check(!submit(password: ""), "submit: empty password blocks")
        check(!submit(tos: false), "submit: no ToS blocks")
        check(!submit(custom: true, destination: false), "submit: custom no destination blocks")
        check(submit(custom: true, destination: true), "submit: custom with destination")
        check(!submit(needsMfa: true, input: " - "), "submit: NeedsMfa empty code blocks")
        check(submit(needsMfa: true, input: "123 456"), "submit: NeedsMfa with code")
        check(submit(needsMfa: false, input: ""), "submit: no MFA needed, no code")

        // 6. Field error + submit label. (Account-change clearing
        //    is view-model state, wired in selectSavedAccount.)
        check(M.mfaFieldShowsError(rejectedCode: true, input: ""), "error: rejected + empty")
        check(!M.mfaFieldShowsError(rejectedCode: true, input: "123"), "error: typing hides")
        check(!M.mfaFieldShowsError(rejectedCode: false, input: ""), "error: not rejected")
        check(M.submitTitle(needsMfa: true) == "Verify & Log in", "label: Verify & Log in")
        check(M.submitTitle(needsMfa: false) == "Log In", "label: Log In")

        return failures
    }
}

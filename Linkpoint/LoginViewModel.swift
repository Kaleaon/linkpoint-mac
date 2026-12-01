import Foundation
import SwiftUI

// MARK: - Login state machine (design B.3, macOS form)
//
// Two modes, one screen: grid login (grid picker + first/last name +
// password) and saved-account select (the sidebar source list). The
// view model owns the form state and drives `CoreLoginService`; it
// never touches the base framework directly.

/// One saved account profile: name + grid only — the secret lives in
/// the Keychain (MacKeychainStore), never in this record.
struct SavedAccount: Codable, Hashable, Identifiable {
    var id: String { fullName + "|" + gridKey + "|" + (gridLoginUrl ?? "") }
    var firstName: String
    var lastName: String
    var gridKey: String
    /// The grid's login URL, so a saved custom grid resolves to the
    /// same grid (all custom grids share the key "custom").
    var gridLoginUrl: String? = nil
    var start: String

    var fullName: String { "\(firstName) \(lastName)" }
}

@MainActor
final class LoginViewModel: ObservableObject {
    // Form state — tab order follows the visual order (B.3):
    // grid → first name → last name → password → Log In.
    @Published var grid: LinkpointGrid = .agni
    @Published var customGrids: [LinkpointGrid] = []
    @Published var firstName = ""
    @Published var lastName = ""
    @Published var password = ""
    @Published var showPassword = false
    @Published var rememberAccount = false
    @Published var startLocation = "last"

    // Saved accounts (sidebar source list, B.3).
    @Published var savedAccounts: [SavedAccount] = []
    @Published var selectedSavedAccount: SavedAccount?

    // Login progress / outcome.
    @Published var isLoggingIn = false
    @Published var error: LoginError?
    @Published var session: SessionInfo?

    // MFA (B.3: a sheet attached to the login window, never a field
    // on the screen). `mfaHash` lets a later login skip the challenge.
    @Published var mfaToken = ""
    @Published var showMFASheet = false
    private var mfaHash = ""

    private let service: CoreLoginService
    private let savedAccountsKey = "app.linkpoint.mac.savedAccounts"

    init(service: CoreLoginService) {
        self.service = service
        loadSavedAccounts()
        loadCustomGrids()
        if let first = savedAccounts.first {
            selectSavedAccount(first)
        }
    }

    // MARK: - Login

    var canLogIn: Bool {
        !isLoggingIn
            && !firstName.trimmingCharacters(in: .whitespaces).isEmpty
            && !lastName.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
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
        let account = SavedAccount(
            firstName: firstName,
            lastName: lastName,
            gridKey: grid.key,
            gridLoginUrl: grid.loginUrl,
            start: start)
        guard !savedAccounts.contains(where: { $0.fullName == account.fullName && $0.gridKey == account.gridKey }) else {
            return
        }
        savedAccounts.insert(account, at: 0)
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
        guard canLogIn else { return }
        isLoggingIn = true
        Task {
            do {
                let info = try await service.login(
                    grid: grid,
                    firstName: firstName.trimmingCharacters(in: .whitespaces),
                    lastName: lastName.trimmingCharacters(in: .whitespaces),
                    password: password,
                    start: startLocation,
                    mfaToken: "",
                    mfaHash: mfaHash)
                loginSucceeded(info)
            } catch let loginError as LoginError {
                loginFailed(loginError)
            } catch {
                loginFailed(.transport(error.localizedDescription))
            }
        }
    }

    /// Answer the MFA challenge from the sheet. The grid returns an
    /// `mfaHash` on success so this device is not challenged again.
    func answerMFA() {
        error = nil
        isLoggingIn = true
        showMFASheet = false
        Task {
            do {
                let info = try await service.login(
                    grid: grid,
                    firstName: firstName.trimmingCharacters(in: .whitespaces),
                    lastName: lastName.trimmingCharacters(in: .whitespaces),
                    password: password,
                    start: startLocation,
                    mfaToken: mfaToken.replacingOccurrences(of: "\\s", with: "", options: .regularExpression),
                    mfaHash: mfaHash)
                loginSucceeded(info)
            } catch let loginError as LoginError {
                loginFailed(loginError)
            } catch {
                loginFailed(.transport(error.localizedDescription))
            }
        }
    }

    private func loginSucceeded(_ info: SessionInfo) {
        isLoggingIn = false
        mfaToken = ""
        session = info
        // Adopt the session scope (mirror cycle 42): build the
        // session owner — one fresh `linkpointMainScope()` scope,
        // one `ViewerSession` on it — from the login's `Http`.
        // `connect(result:)` is the session cycle's work; until
        // then the owner holds a DISCONNECTED session, honestly.
        _ = service.attachSession()
        if rememberAccount {
            saveCurrentAccount()
        }
    }

    private func loginFailed(_ loginError: LoginError) {
        isLoggingIn = false
        error = loginError
        showMFASheet = loginError.needsMFA
        if loginError.needsMFA {
            mfaToken = ""
        }
    }

    func logOut() {
        service.disconnect()
        session = nil
        // The password field is cleared on logout; the saved hash in
        // the Keychain (if any) stays until the account is removed.
        password = ""
        mfaHash = ""
    }

    // MARK: - Saved accounts

    func selectSavedAccount(_ account: SavedAccount) {
        selectedSavedAccount = account
        firstName = account.firstName
        lastName = account.lastName
        startLocation = account.start
        grid = grid(forKey: account.gridKey, loginUrl: account.gridLoginUrl) ?? .agni
        // The stored value is the base's "$1$"+md5 hash, which
        // LoginClient.hashPassword passes through untouched — the raw
        // password is never re-entered and never persisted.
        password = MacKeychainStore.passwordHash(account: account.fullName) ?? ""
        rememberAccount = !password.isEmpty
    }

    func removeSavedAccount(_ account: SavedAccount) {
        savedAccounts.removeAll { $0 == account }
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
        let account = SavedAccount(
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
        savedAccounts.removeAll { $0.fullName == account.fullName }
        savedAccounts.insert(account, at: 0)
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

    private func loadSavedAccounts() {
        guard let data = UserDefaults.standard.data(forKey: savedAccountsKey),
              let decoded = try? JSONDecoder().decode([SavedAccount].self, from: data) else {
            savedAccounts = []
            return
        }
        savedAccounts = decoded
    }

    private func persistSavedAccounts() {
        if let data = try? JSONEncoder().encode(savedAccounts) {
            UserDefaults.standard.set(data, forKey: savedAccountsKey)
        }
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

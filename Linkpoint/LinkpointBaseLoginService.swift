import Foundation
import Security

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place that touches the generated framework.
// Everything below the banner is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// CoreLoginService.swift — it has NOT been compiled against a built
// framework (no Xcode on this VM; base Apple targets UNVERIFIED).
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm: Kotlin/Native derives it
// from the base project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `HttpKt.createHttp()` — top-level `expect fun createHttp()` in
//     net/Http.kt, file Http.kt → class HttpKt;
//   * `LoginClient.shared` — Kotlin `object LoginClient`;
//   * `login(http:req:completionHandler:)` — Kotlin
//     `suspend fun login(http: Http, req: LoginRequest): LoginResult`;
//   * `Grid(key:label:loginUrl:)` / `Grid.companion.agni` etc. —
//     Kotlin `data class Grid` + companion;
//   * `LoginRequest(grid:username:password:start:mfaToken:mfaHash:
//     deviceId:platformVersion:platform:)` — Kotlin data class.
//     TPV FOLLOW-UP (mirror cycle 110): base-seed head `9ab9dd4`
//     has NO `viewerVersion` / `tosAccepted` / `criticalRead`
//     fields on `LoginRequest` and no `termsUrl` on `Grid` —
//     when base lands them (Android trunk `Login.kt:148-160`
//     + `Grid.termsUrl`), pass `viewerVersion` (this file's
//     property), `tosAccepted` (the `login(...)` parameter), and
//     `criticalRead` (true only after a critical message was
//     actually shown to the user for that grid, this session —
//     the Android `criticalMessageSeenGridKey` pattern; no such
//     state exists in the shell yet, add it when the field
//     lands, do not invent it now) into the request here, and
//     `termsUrl` into the base `Grid` construction.
//     Until then the request construction below is unchanged —
//     the shell must NOT work around the missing fields.
//   * `LoginResult` property names and the Kotlin Int → Int32 mapping;
//   * `LoginFailure` properties (`code`, `mfaRequired`, `message`,
//     `gridMessage`) — Kotlin `class LoginFailure : Exception`.
//   * `ShellScopeKt.linkpointMainScope()` — top-level
//     `fun linkpointMainScope(): CoroutineScope` in core/ShellScope.kt
//     (base f251ca87); the session's scope. The call lives in
//     MacViewerSession.swift — this file only retains the login's
//     `Http` for it and drives its teardown in `disconnect()`.
//   * `ViewerSession(http:scope:circuitFactory:clock:...)` — the
//     constructor labels; MacViewerSession.swift owns the call.
// Do NOT work around a mismatch by duplicating the login HTTP call in
// Swift: shared behaviour travels via linkpoint-base, always.

import LinkpointBase

/// The production login service: base `LoginClient.login` over the
/// Apple `NSURLSessionHttp` actual (`createHttp()`), called from Swift
/// through the Kotlin/Native framework. This file requires the
/// framework — there is no fallback login path in the shell, by
/// design: shared behaviour travels via linkpoint-base, always.
final class LinkpointBaseLoginService: CoreLoginService {
    var deviceId: String { MacLoginParameters.deviceId }
    var platform: String { MacLoginParameters.platform }
    var platformVersion: String { MacLoginParameters.platformVersion }

    /// The real build version of the running shell (the bundle's
    /// marketing version — `MacLoginParameters.viewerVersion`).
    /// FIRST XCODE BUILD + BASE FOLLOW-UP: base-seed head `9ab9dd4`
    /// has no `viewerVersion` field on `LoginRequest`, so this
    /// value is NOT sent yet — see the pin in
    /// `CoreLoginService.swift` (`MacLoginParameters.viewerVersion`).
    var viewerVersion: String { MacLoginParameters.viewerVersion }

    /// The `Http` the successful `login()` built, retained so the
    /// session is built on the same transport the login used (the
    /// Android one-http pattern — ViewerHost.kt:46). Set only on a
    /// successful login; a failed attempt (bad password, MFA
    /// challenge) never overwrites it, and `disconnect()` clears it.
    private var loginHttp: LinkpointBase.Http?

    /// The base `LoginResult` the successful `login()` returned,
    /// retained beside `loginHttp` (mirror cycle 651, O-MSC-2) so
    /// the session cycle can drive `ViewerSession.connect(result:)`
    /// - before this it was dropped after `SessionInfo` was mapped
    /// out of it. Same lifecycle as `loginHttp`: set only on a
    /// successful login, a failed attempt never overwrites it,
    /// `disconnect()` clears it. In memory only - it carries
    /// session ids and the seed capability, so it is never
    /// persisted or logged. `connectRetention` is the pure
    /// one-shot, account-keyed hand-off policy over it.
    private var retainedLoginResult: LinkpointBase.LoginResult?
    private var connectRetention = MacConnectRetention651()

    /// Cycle 654 attempt token (MacConnectAttempt654):
    /// minted beside the retention on each successful
    /// login, invalidated on disconnect. Per-window -
    /// this service instance serves one window.
    private var connectAttempts = MacConnectAttempt654.Tracker()
    var connectAttempt: Int { connectAttempts.current }

    /// The session owner for the current login, if one was
    /// attached. Built by `attachSession()` after a successful
    /// login; dropped by `disconnect()`.
    private var sessionOwner: MacViewerSession?

    /// The live session owner, if attached — the seam the session
    /// cycle and the adapters read the `ViewerSession` through.
    /// Nil until `attachSession()`, nil again after `disconnect()`.
    var liveSession: MacViewerSession? { sessionOwner }

    /// Cycle 653 surfacing seam (see CoreLoginService),
    /// attempt token cycle 654: set by this window's
    /// LoginViewModel, fired from the owner's one
    /// recorded connect failure with the retention's
    /// account key and that login's attempt token.
    /// Cleared on disconnect.
    var onConnectFailure: ((String, Int, String) -> Void)?

    func hashPassword(_ password: String, for grid: LinkpointGrid) -> String {
        // FIRST XCODE BUILD: confirm the export spelling
        // `LoginClient.shared.hashPassword(password:truncate:)`.
        LoginClient.shared.hashPassword(password: password, truncate: grid.isSecondLife)
    }

    func login(
        grid: LinkpointGrid,
        firstName: String,
        lastName: String,
        password: String,
        start: String,
        mfaToken: String,
        mfaHash: String,
        tosAccepted: Bool
    ) async throws -> SessionInfo {
        // TPV compliance (mirror cycle 110): never assert
        // `agree_to_tos` on the user's behalf. The login screen
        // presents the grid's Terms of Service and collects
        // explicit acceptance first; this refusal is the
        // defence-in-depth half (Android `ViewerHost` parity) —
        // it fires before any login RPC is built, so no caller
        // can bypass the screen's gate. NOTE the base half is
        // still a follow-up: base-seed `buildParams` hardcodes
        // `agree_to_tos = true` today (Login.kt:216), so the
        // wire assertion only becomes honest when base lands the
        // field — this guard is the shell refusing to even ask.
        guard tosAccepted else { throw LoginError.termsRequired }
        // The base hashes the password itself (16-char truncation only
        // for Second Life servers; OpenSim takes the whole password).
        // A value that already looks hashed ("$1$" + md5) passes
        // through untouched — that is how a Keychain-stored hash logs
        // back in without the raw password ever being re-entered.
        let http = HttpKt.createHttp()
        let baseGrid = LinkpointBase.Grid(
            key: grid.key, label: grid.label, loginUrl: grid.loginUrl)
        let request = LinkpointBase.LoginRequest(
            grid: baseGrid,
            username: "\(firstName) \(lastName)",
            password: password,
            start: start,
            mfaToken: mfaToken,
            // Cycle 418 point 2b: an mfa_hash that trims to empty
            // is null — the base field is a non-optional String
            // today, so nil crosses as "" (never a blank-space
            // hash the grid would read as a real one).
            mfaHash: MacMfaHardening.normalizedMfaHash(mfaHash) ?? "",
            deviceId: deviceId,
            platformVersion: platformVersion,
            platform: platform)
        let result: LinkpointBase.LoginResult
        do {
            result = try await withCheckedThrowingContinuation { continuation in
                LoginClient.shared.login(http: http, req: request) { loginResult, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else if let loginResult = loginResult {
                        continuation.resume(returning: loginResult)
                    } else {
                        continuation.resume(throwing: LoginError.unknown("The login server answered without a result."))
                    }
                }
            }
        } catch let failure as LinkpointBase.LoginFailure {
            // FIRST XCODE BUILD: confirm how a Kotlin LoginFailure
            // crosses the suspend boundary — Kotlin/Native delivers
            // thrown exceptions as NSError, and this `as` cast may
            // never match. If it does not, map from the NSError's
            // domain / userInfo here and keep the codes in mapFailure.
            throw mapFailure(failure)
        } catch {
            throw LoginError.transport(error.localizedDescription)
        }
        // The login succeeded: retain this `Http` for the session
        // (MacViewerSession.swift — one transport for login + the
        // session, the Android one-http pattern).
        loginHttp = http
        retainedLoginResult = result
        connectRetention.retain(account: result.fullName)
        _ = connectAttempts.begin()
        return SessionInfo(
            agentId: result.agentId,
            sessionId: result.sessionId,
            fullName: result.fullName,
            simIp: result.simIp,
            simPort: Int(result.simPort),
            regionX: Int(result.regionX),
            regionY: Int(result.regionY),
            seedCapabilityPresent: !result.seedCapability.isEmpty,
            gridMessage: result.message,
            firstLogin: result.firstLogin?.boolValue,
            buddyCount: result.buddies.count)
    }

    /// Build the session owner for the login that just succeeded —
    /// one fresh `linkpointMainScope()` scope, one `ViewerSession`
    /// on it (MacViewerSession.swift). Idempotent within one login:
    /// a second call returns the owner already built, never a
    /// second scope. Nil when no login has succeeded through this
    /// service instance — the login screen only calls it from
    /// `loginSucceeded`, so that means a bug, and the nil is the
    /// honest answer rather than a session on a borrowed transport.
    func attachSession() -> MacViewerSession? {
        if let owner = sessionOwner {
            startConnectIfRetained(owner)
            return owner
        }
        guard let http = loginHttp else { return nil }
        let owner = MacViewerSession(http: http)
        sessionOwner = owner
        startConnectIfRetained(owner)
        return owner
    }

    /// Drive `ViewerSession.connect(result:)` once, from the
    /// LoginResult retained at login (mirror cycle 652,
    /// MacConnectCall652). The account key is the retention's
    /// own — the account that actually logged in through this
    /// service instance (per-window on macOS) — never a
    /// caller-supplied name that could mismatch. Every hold
    /// (nothing retained, torn-down owner, connect already
    /// started) leaves the session honestly DISCONNECTED and
    /// retention untouched for `disconnect()` to clear; a
    /// start consumes the retention one-shot (c651) before
    /// the call, so no path can connect twice off one login.
    private func startConnectIfRetained(_ owner: MacViewerSession) {
        guard MacConnectCall652.decide(
            hasRetainedResult: connectRetention.hasRetainedResult,
            ownerTornDown: owner.isTornDown,
            connectAlreadyStarted: owner.connectStarted
        ) == .startConnect,
            let account = connectRetention.retainedAccount,
            let result = takeRetainedLoginResultForConnect(
                account: account, ownerTornDown: owner.isTornDown)
        else { return }
        let attempt = connectAttempts.current
        owner.onConnectFailure = { [weak self] message in
            self?.onConnectFailure?(account, attempt, message)
        }
        owner.startConnect(result: result)
    }

    /// Tear the session down. When a session owner was attached,
    /// this is the grid-side goodbye: `logout()` sends the UDP
    /// LogoutRequest, waits up to 5 s for the ack, and tears the
    /// session down (ViewerSession.kt:5087-5121) — then the owner
    /// cancels the scope the session ran on. The Task runs off the
    /// main actor so the login screen returns at once; the logout
    /// still completes, because the Task retains the owner until it
    /// finishes. On quit the Task is best-effort (the grid times
    /// the session out on silence) — the shell never blocks the
    /// UI, or the quit, on a goodbye. When no owner was attached
    /// there is nothing grid-side to tear down, and the shell
    /// never claims a logout it did not perform.
    func disconnect() {
        onConnectFailure = nil
        connectAttempts.invalidate()
        if let owner = sessionOwner {
            owner.onConnectFailure = nil
            sessionOwner = nil
            loginHttp = nil
            retainedLoginResult = nil
            connectRetention.clear()
            Task { await owner.logout() }
            return
        }
        loginHttp = nil
        retainedLoginResult = nil
        connectRetention.clear()
    }

    /// One-shot hand-off of the retained `LoginResult` for
    /// `ViewerSession.connect(result:)` (mirror cycle 651;
    /// consumed by `startConnectIfRetained` since cycle 652).
    /// A non-nil answer consumes the retention so connect
    /// can never be driven twice off one login, and every refusal
    /// (no retention, other account, torn-down owner) returns nil
    /// and leaves retention untouched. Not on the
    /// `CoreLoginService` protocol: base types never cross into
    /// the views.
    func takeRetainedLoginResultForConnect(
        account: String, ownerTornDown: Bool
    ) -> LinkpointBase.LoginResult? {
        guard connectRetention.takeForConnect(
            account: account, ownerTornDown: ownerTornDown)
        else { return nil }
        let result = retainedLoginResult
        retainedLoginResult = nil
        return result
    }

    private func mapFailure(_ failure: LinkpointBase.LoginFailure) -> LoginError {
        // Cycle 418 point 2a: reason -> error_code fallback. The
        // base's canonical `code` is the reason spelling this
        // shell switches on; when it is blank, the raw `reason`
        // (the grid's `error_code` spelling, e.g. `mfa_failure`)
        // decides instead of falling through to unknown.
        let effective = MacMfaHardening.resolvedFailureReason(
            reason: failure.code, errorCode: failure.reason) ?? ""
        switch effective {
        case "bad_credentials": return .badCredentials
        case "already_logged_in": return .alreadyLoggedIn
        case "mfa_required": return .mfaRequired
        case "mfa_failed", "mfa_failure": return .mfaFailed
        case "terms": return .termsRequired
        case "update_required": return .updateRequired
        case "critical_message": return .criticalMessage(failure.gridMessage ?? "")
        case "account_disabled": return .accountDisabled
        // Cycle 506 (Android PR #376): oversized login
        // reply, structured in base; keep its message
        // (it names the limit), never an MFA state.
        case MacLoginReplyCap506.responseTooLargeCode:
            return .responseTooLarge(failure.message)
        default: return .unknown(failure.message)
        }
    }
}

// MARK: - Keychain: the only place a credential lives (design B.3)
//
// The password HASH ("$1$" + md5, exactly what base `hashPassword`
// produces) is stored in the macOS Keychain under the account's full
// name, only when the user turns on "Save account" — that toggle is
// the explicit consent (TPV policy, design §1.6). The raw password is
// never persisted, never written to a plist, a log, or UserDefaults.
// Touch ID unlocks the stored hash where the Mac offers it
// (kSecUseAuthenticationUI / LAContext — the call site, not this
// store, owns the prompt). Saved account PROFILES (name + grid key,
// no secret) live in UserDefaults; the secret lives only here.

enum MacKeychainStore {
    private static let service = "app.linkpoint.mac"

    /// Store the hashed password for an account. Overwrites silently.
    @discardableResult
    static func storePasswordHash(_ hash: String, account: String) -> Bool {
        let data = Data(hash.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    /// Read the stored hash, or nil when nothing is saved / access denied.
    static func passwordHash(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let hash = String(data: data, encoding: .utf8) else {
            return nil
        }
        return hash
    }

    /// Forget one account's stored hash (the login screen's
    /// remove-account action). True when the item is gone afterwards.
    @discardableResult
    static func removePasswordHash(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    // MARK: - Generic secrets (mirror cycle 180, local region)
    //
    // The same Keychain service, for secrets that are not
    // password hashes — the local region's invite code
    // (`LocalRegionStore`, account "local-region-invite-code").
    // The invite code is a shared secret, not a credential for
    // an account: it is generated once, read back verbatim,
    // and never written to UserDefaults, a plist, or a log —
    // the password-hash rules above apply to it unchanged.

    /// Store a generic secret under a fixed account name.
    /// Overwrites silently.
    @discardableResult
    static func storeSecret(_ secret: String, account: String) -> Bool {
        let data = Data(secret.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    /// Read a stored generic secret, or nil when nothing is
    /// saved / access denied.
    static func secret(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let secret = String(data: data, encoding: .utf8) else {
            return nil
        }
        return secret
    }

    /// Forget a stored generic secret. True when the item is
    /// gone afterwards.
    @discardableResult
    static func removeSecret(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}


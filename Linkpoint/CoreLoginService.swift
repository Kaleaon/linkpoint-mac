import Foundation

// MARK: - The base surface this shell wires against (read-only reference)
//
// linkpoint-base, local ~/workspace/linkpoint-repos-work/base-seed — DO NOT
// modify the base from this repo. The shell consumes it as a Kotlin/Native
// framework (macosArm64 / macosX64). Base HEAD at mirror cycle 1:
// 9942442 "U-58 Animesh core side" (U-58 in flight, owned by the main
// session). Base Apple targets are UNVERIFIED — no Apple toolchain exists
// on this VM, and the framework has never been built or linked on macOS.
//
// Base login/session surface (src/commonMain/kotlin/app/linkpoint/core):
//
//   login/Login.kt
//     data class Grid(key, label, loginUrl) — AGNI, ADITI, OSGRID, KITELY,
//       MOCK (10.0.2.2 — Android emulator only, NOT macOS), ALL, byKey.
//       macOS adds its own local-OpenSim entry (127.0.0.1:9000) below.
//     class LoginFailure(reason, code, mfaRequired, message, gridMessage)
//       codes: mfa_required, bad_credentials ("key"), already_logged_in
//       ("presence"), terms, update_required, critical_message,
//       account_disabled, mfa_failed, login_failed.
//     data class LoginRequest(grid, username, password, start = "last",
//       mfaToken, mfaHash, deviceId, platformVersion = "Android",
//       platform = "Android")
//       — platform is a PER-PLATFORM parameter: the "Android" default must
//       NOT be carried to macOS verbatim (MESSAGE-DIGEST-SEAM-DESIGN §8).
//       macOS passes platform "Mac OS X" (the official viewer's value).
//     data class LoginResult(agentId, sessionId, secureSessionId,
//       circuitCode, simIp, simPort, seedCapability, firstName, lastName,
//       regionX, regionY, message, buddies, inventoryRootId,
//       inventorySkeleton, mfaHash, firstLogin, raw)
//       fullName == "$firstName $lastName".
//     object LoginClient
//       suspend fun login(http: Http, req: LoginRequest): LoginResult
//       fun hashPassword(password, truncate = true): String
//         — "$1$" + md5; truncated to 16 chars ONLY for Second Life login
//           servers; OpenSim hashes the whole password. A value that
//           already looks hashed (35 chars / "$1$" prefix) passes through.
//       fun parseName(username): Pair<first, last> — "Resident" default.
//       fun buildParams(req): Map — the exact XML-RPC login fields.
//       fun describeFailure(response): LoginFailure
//       const MAX_PASSWORD_LENGTH = 16
//     LoginClient.login verified live against the local OpenSim
//     (127.0.0.1:9000, account "Linkpoint Tester") by this cycle's
//     Python re-implementation of buildParams: the request the base
//     builds is accepted by the grid (see docs/MIRROR-CYCLE-1.md).
//
//   ViewerSession.kt
//     class ViewerSession(http, scope, circuitFactory, clock, ...)
//       val state: StateFlow<ConnectionState>
//       suspend fun connect(result: LoginResult)
//       suspend fun logout() — LOGGING_OUT, LogoutRequest, 5 s grace,
//         teardown; no-op when already DISCONNECTED.
//     Scope adoption (mirror cycle 42, base f251ca87 — ShellScope.kt):
//       the shell cannot build a CoroutineScope from Swift, so the
//       core hands it one: `linkpointMainScope()`. MacViewerSession
//       owns the construction — one fresh scope per ViewerSession,
//       from its own `linkpointMainScope()` call; the scope is
//       cancelled after `logout()` returns, or directly by
//       `disconnect()` when there is no goodbye to send; a
//       logged-out session is never reused. The scope is
//       PER-SESSION-WINDOW, not app-wide (macOS is multi-window;
//       a shared scope would let one window's logout cancel the
//       other's jobs). `connect(result:)` wiring is still the
//       session cycle's work: it needs the base `LoginResult`,
//       which the shell does not retain yet — see
//       docs/LINKPOINT-MAIN-SCOPE-MACOS.md (open item O-MSC-2).
//       The export spellings the construction uses are pinned in
//       MacViewerSession.swift's FIRST XCODE BUILD banner.
//
//   net/Http.kt + appleMain/net/HttpNSURLSession.kt
//     expect fun createHttp(): Http — Apple actual is NSURLSessionHttp
//       (ephemeral NSURLSession, no cookies, no background sessions).
//
//   ViewerIdentity.kt — CHANNEL "Linkpoint Viewer", VERSION "2.0.0".

import Foundation

// MARK: - Grids

/// A grid the macOS shell can log in to. Maps onto base `Grid` by key +
/// loginUrl; the local-OpenSim entry is macOS's own (base `Grid.MOCK`
/// points at 10.0.2.2, the Android emulator loopback — wrong on macOS).
enum LinkpointGrid: Hashable, Identifiable {
    case agni
    case aditi
    case osgrid
    case kitely
    case localOpenSim
    case custom(name: String, loginUrl: String)

    var id: String { key }

    var key: String {
        switch self {
        case .agni: return "agni"
        case .aditi: return "aditi"
        case .osgrid: return "osgrid"
        case .kitely: return "kitely"
        case .localOpenSim: return "local-opensim"
        case .custom: return "custom"
        }
    }

    var label: String {
        switch self {
        case .agni: return "Second Life (Main Grid — Agni)"
        case .aditi: return "Second Life Beta (Aditi)"
        case .osgrid: return "OSgrid (OpenSim)"
        case .kitely: return "Kitely (OpenSim)"
        case .localOpenSim: return "Local OpenSim (127.0.0.1:9000)"
        case .custom(let name, _): return name
        }
    }

    /// The login URL sent to base `LoginRequest.grid`. Mirrors base
    /// `Grid.loginUrl` exactly for the four built-ins.
    var loginUrl: String {
        switch self {
        case .agni: return "https://login.agni.lindenlab.com/cgi-bin/login.cgi"
        case .aditi: return "https://login.aditi.lindenlab.com/cgi-bin/login.cgi"
        case .osgrid: return "http://login.osgrid.org/"
        case .kitely: return "http://login.kitely.com/"
        case .localOpenSim: return "http://127.0.0.1:9000/"
        case .custom(_, let loginUrl): return loginUrl
        }
    }

    /// Whether this grid is a Second Life login server (base
    /// `LoginClient.isSecondLifeLoginServer`): only there is the
    /// password truncated to 16 characters before hashing.
    var isSecondLife: Bool {
        loginUrl.contains("lindenlab.com") || loginUrl.contains("secondlife.com")
    }

    static var builtIn: [LinkpointGrid] {
        [.agni, .aditi, .osgrid, .kitely, .localOpenSim]
    }
}

// MARK: - Session info (what the shell keeps from base `LoginResult`)

/// The login result as the shell sees it — a plain Swift value, so the
/// views never touch Kotlin types directly.
struct SessionInfo: Equatable {
    let agentId: String
    let sessionId: String
    let fullName: String
    let simIp: String
    let simPort: Int
    let regionX: Int
    let regionY: Int
    let seedCapabilityPresent: Bool
    let gridMessage: String
    let firstLogin: Bool?
    let buddyCount: Int
}

// MARK: - Login errors (base `LoginFailure.code` → user-facing copy)

enum LoginError: LocalizedError, Equatable {
    case badCredentials
    case alreadyLoggedIn
    case mfaRequired
    case termsRequired
    case updateRequired
    case criticalMessage(String)
    case accountDisabled
    case mfaFailed
    case transport(String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .badCredentials:
            return "The name or password is incorrect."
        case .alreadyLoggedIn:
            return "This account is already logged in. Wait a minute and try again, or log out of the other session."
        case .mfaRequired:
            return "This account uses multi-factor authentication. Enter the code from your authenticator app."
        case .termsRequired:
            return "The grid requires you to accept its Terms of Service before logging in."
        case .updateRequired:
            return "The grid requires a newer viewer version."
        case .criticalMessage(let text):
            return text.isEmpty ? "The grid has a critical message that must be read before logging in." : text
        case .accountDisabled:
            return "This account has been disabled."
        case .mfaFailed:
            return "The multi-factor code was not accepted. Try the next code."
        case .transport(let text):
            return text
        case .unknown(let text):
            return text.isEmpty ? "Login failed." : text
        }
    }

    /// True when the login screen must present the MFA sheet (B.3: a
    /// sheet attached to the login window, never a field on the screen).
    var needsMFA: Bool {
        self == .mfaRequired || self == .mfaFailed
    }
}

// MARK: - The service contract the login screen drives

/// Everything the login screen needs from linkpoint-base, behind a
/// protocol so the UI is testable without the framework and the
/// Kotlin/Native seam lives in exactly one file.
protocol CoreLoginService: AnyObject {
    /// A random id kept on this install; hashed into the base's id0 /
    /// mac fields, never sent raw. Stable across launches.
    var deviceId: String { get }

    /// The `platform` login field's value — macOS passes "Mac OS X",
    /// the official viewer's value, never the base default "Android".
    var platform: String { get }

    /// The `platform_version` login field's value, from the running Mac.
    var platformVersion: String { get }

    /// Log in through base `LoginClient.login`. Throws `LoginError`.
    /// `mfaToken` is empty except when answering an MFA challenge.
    func login(
        grid: LinkpointGrid,
        firstName: String,
        lastName: String,
        password: String,
        start: String,
        mfaToken: String,
        mfaHash: String
    ) async throws -> SessionInfo

    /// The base's password hash ("$1$" + md5) for storage: truncated
    /// to 16 characters only for Second Life servers, the whole
    /// password for OpenSim grids. A value that already looks hashed
    /// passes through untouched, so a Keychain-stored hash logs back
    /// in without the raw password ever being re-entered.
    func hashPassword(_ password: String, for grid: LinkpointGrid) -> String

    /// Build the session owner for the login that just succeeded:
    /// one fresh `linkpointMainScope()` scope, one `ViewerSession`
    /// on it (MacViewerSession.swift). Nil when no login has
    /// succeeded through this service instance.
    func attachSession() -> MacViewerSession?

    /// The live session owner, if attached — the seam the session
    /// cycle and the adapters read the `ViewerSession` through.
    /// Nil until `attachSession()`, nil again after `disconnect()`.
    var liveSession: MacViewerSession? { get }

    /// Tear the session down. When a session owner is attached,
    /// this drives its `logout()` (UDP LogoutRequest + teardown,
    /// then the scope cancel — see `LinkpointBaseLoginService`);
    /// when none is attached it is local-only and claims no
    /// grid-side logout.
    func disconnect()
}

// MARK: - macOS platform values

/// macOS parameters for the login request. Keyboard-first desktop:
/// no touch, no safe areas; the values below are what the grid sees.
enum MacLoginParameters {
    /// The official viewer's `platform` value for macOS.
    static let platform = "Mac OS X"

    /// e.g. "Version 14.2.1 (Build 23C71)" — the running Mac, not a
    /// hardcoded string, so the grid sees the real host.
    static var platformVersion: String {
        ProcessInfo.processInfo.operatingSystemVersionString
    }

    /// A stable per-install device id, kept in UserDefaults (it is
    /// hashed before it ever leaves the machine — base `buildParams`
    /// sends only md5(deviceId) / md5(deviceId + ":mac")).
    static var deviceId: String {
        let key = "app.linkpoint.mac.deviceId"
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }
}

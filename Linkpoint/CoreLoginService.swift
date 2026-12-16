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
//       Android PR #23 (mirror cycle 180) replaces MOCK with LOCAL
//       (the on-device simulator, 127.0.0.1:19000) and maps the
//       legacy "mock" key onto it — the shell mirrors that here
//       with its own `.localRegion` case; `.localOpenSim` (the dev
//       OpenSim at :9000) is a DIFFERENT grid and stays.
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
//       TPV GAP (mirror cycle 110 — base follow-up, NOT this shell):
//       base-seed head 9ab9dd4 has NONE of the Android TPV fields —
//       no `viewerVersion` / `tosAccepted` / `criticalRead` on
//       `LoginRequest` (Login.kt:33-56), no `termsUrl` on `Grid`
//       (Login.kt:11), and `buildParams` (Login.kt:201-217) still
//       hardcodes `version = ViewerIdentity.VERSION`,
//       `agree_to_tos = true`, `read_critical = true`, and
//       `viewer_digest = md5Hex(ViewerIdentity.IDENTITY)`. The
//       shell-side halves (real build version accessor, per-grid
//       ToS gate + disclosure) land in this cycle; the wire only
//       changes when base lands the fields — record it in
//       docs/TPV-MACOS.md, do not work around it in the shell.
//       REASONS null-check audit (cycle 110, Android follow-up
//       7d63ca88): base-seed `describeFailure` (Login.kt:224-235)
//       still has the OLD form — `known?.second ?: (gridMessage
//       ?: "Login failed")` — the nullable dereference was
//       introduced by Android 41e8d244's new critical branch,
//       which base does not have; no fix is owed here, and the
//       macOS `mapFailure` switch on `failure.code` (below)
//       never dereferences a nullable lookup at all.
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
//       other's jobs). Since mirror cycle 652 the shell drives
//       `connect(result:)` at `attachSession()` from the base
//       `LoginResult` retained beside the login `Http` in cycle
//       651 (one-shot, account-keyed, exactly-once latch in
//       MacViewerSession; failure recorded, never replayed) —
//       see docs/LINKPOINT-MAIN-SCOPE-MACOS.md (O-MSC-2). The
//       UDP circuit itself stays UNVERIFIED-ON-APPLE until an
//       Xcode run against a grid.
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
    /// The on-device local region (Android PR #23, mirror cycle
    /// 180): the single-region simulator the app itself hosts,
    /// at 127.0.0.1:19000 — NOT the dev OpenSim at :9000
    /// (`.localOpenSim`), and NOT the Android emulator's mock
    /// grid. Key `local` is the trunk's `Grid.LOCAL.key`; the
    /// legacy `mock` key maps onto this case (see
    /// `SavedAccount.sanitized`).
    case localRegion
    case custom(name: String, loginUrl: String)

    var id: String { key }

    var key: String {
        switch self {
        case .agni: return "agni"
        case .aditi: return "aditi"
        case .osgrid: return "osgrid"
        case .kitely: return "kitely"
        case .localOpenSim: return "local-opensim"
        case .localRegion: return "local"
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
        case .localRegion: return "On-device Local Region"
        case .custom(let name, _): return name
        }
    }

    /// The login URL sent to base `LoginRequest.grid`. Mirrors base
    /// `Grid.loginUrl` exactly for the four built-ins.
    var loginUrl: String {
        switch self {
        case .agni: return "https://login.agni.lindenlab.com/cgi-bin/login.cgi"
        case .aditi: return "https://login.aditi.lindenlab.com/cgi-bin/login.cgi"
        case .osgrid: return "https://login.osgrid.org/"
        case .kitely: return "https://login.kitely.com/"
        case .localOpenSim: return "http://127.0.0.1:9000/"
        case .localRegion: return LocalRegion.loginURL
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
        [.agni, .aditi, .osgrid, .kitely, .localOpenSim, .localRegion]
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
    /// Cycle 506 (Android PR #376): the login reply
    /// exceeded its byte cap — base LoginFailure code
    /// "response_too_large", never an MFA state. The
    /// payload is base's message naming the limit.
    case responseTooLarge(String)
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
        case .responseTooLarge(let text):
            return text.isEmpty
                ? MacLoginReplyCap506.defaultLoginMessage : text
        case .transport(let text):
            return text
        case .unknown(let text):
            return text.isEmpty ? "Login failed." : text
        }
    }

    /// True when the login is in the NeedsMfa state (mirror cycle
    /// 418: the inline MFA field + submit gate + "Verify & Log in"
    /// label, replacing the B.3 sheet).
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

    /// The real build version of the running shell (the bundle's
    /// marketing version — `MacLoginParameters.viewerVersion`),
    /// for the login `version` field once base lands it (see the
    /// pin in `LinkpointBaseLoginService`). Today base
    /// `buildParams` (base-seed `Login.kt:210`) still sends the
    /// constant `ViewerIdentity.VERSION` — this property is the
    /// shell-side half, ready to wire, not a claim that the wire
    /// already carries it.
    var viewerVersion: String { get }

    /// Log in through base `LoginClient.login`. Throws `LoginError`.
    /// `mfaToken` is empty except when answering an MFA challenge.
    /// `tosAccepted` is the user's explicit in-app acceptance of
    /// THIS grid's Terms of Service (mirror cycle 110, TPV): the
    /// service refuses with `.termsRequired` — without calling the
    /// login RPC — when it is false, so no caller can bypass the
    /// login screen's gate (Android `ViewerHost` parity).
    func login(
        grid: LinkpointGrid,
        firstName: String,
        lastName: String,
        password: String,
        start: String,
        mfaToken: String,
        mfaHash: String,
        tosAccepted: Bool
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

    /// Connect-failure surfacing seam (mirror cycle 653,
    /// attempt token cycle 654): fired at most once per
    /// login with the account that logged in through
    /// this service, that login's attempt token, and
    /// the failure text. Per-window on macOS - each
    /// window's service carries only its own session's
    /// failure and counts only its own attempts.
    var onConnectFailure: ((String, Int, String) -> Void)? { get set }

    /// The current login attempt token (cycle 654,
    /// MacConnectAttempt654): minted when a login
    /// result is retained, superseded by the next
    /// login, invalidated by disconnect. A failure
    /// carrying any other token is from a superseded
    /// attempt - including a same-account re-login -
    /// and must never surface.
    var connectAttempt: Int { get }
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

    /// The real build version of the running shell, for the login
    /// `version` field (mirror cycle 110, TPV — Android
    /// `BuildConfig.VERSION_NAME` parity, MIRROR-C110-ANDROID-SPEC
    /// §1): the bundle's marketing version (`CFBundleShortVersion-
    /// String`, the same source the Updates pane reads — see
    /// `MacUpdateController.installedVersionName`), never a
    /// hardcoded string. The fallback is base
    /// `ViewerIdentity.VERSION` ("2.0.0", base-seed
    /// `ViewerIdentity.kt:10`) — the same fallback base
    /// `buildParams` uses today — and exists ONLY for a bundle
    /// with no stamped version; a stamped build sends its stamp.
    /// FIRST XCODE BUILD + BASE FOLLOW-UP: base-seed head
    /// `9ab9dd4` has NO `viewerVersion` field on `LoginRequest`
    /// (`Login.kt:33-56`) and `buildParams` (`Login.kt:201-217`)
    /// still hardcodes `version = ViewerIdentity.VERSION`,
    /// `agree_to_tos = true`, `read_critical = true`, and
    /// `viewer_digest = md5Hex(ViewerIdentity.IDENTITY)` — so
    /// today the wire still carries the constant, and this value
    /// is NOT yet sent. Do NOT work around it in the shell (no
    /// second login path, no param smuggling): when base lands
    /// the Android `LoginRequest` fields (`viewerVersion`,
    /// `tosAccepted`, `criticalRead` — trunk `Login.kt:148-160`)
    /// and the `Grid.termsUrl` field, pass this value (and the
    /// ToS / critical flags) into `LoginRequest` in
    /// `LinkpointBaseLoginService.login`, in that file only.
    static var viewerVersion: String {
        MacVersionPolicy.loginWireVersion()
    }

    /// The bundle's build number (`CFBundleVersion`), beside the
    /// version on the About pane. Same source as
    /// `MacUpdateController.installedBuild`.
    static var buildNumber: String {
        MacVersionPolicy.buildNumber()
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


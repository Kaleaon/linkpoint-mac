import Foundation

// Mirror cycle 589 (macOS): production transport
// boundary — test doubles and legacy transports out of
// the app target. Owed #756 leg (cycle 588 macOS landed
// #694 instead; Win/iOS/Linux took #756 then).
//
// Android PR #756, merge
// 2ece76dcc144ac4cad7ecf70ae2a6c6865e2bf78 (11 files,
// +563/-557): OkHttpAisTransport was deleted from
// production AisClient.kt and reappears as
// FakeAisTransport in core tests; UrlConnectionHttp
// (477 lines of java.net HTTP) was deleted from
// production Http.kt and now lives in core testFixtures
// (+482); EndpointPolicy's doc now lists only the live
// transports. The contract: exactly one production HTTP
// stack, the live AIS transport bridges that stack
// (30 s timeout), and fake/legacy transports exist only
// where tests compile — never in the shipped app, in
// any build configuration.
//
// macOS audit at 640b21ce: no Fake/Mock/Stub transport
// files in the tree (992 paths). Credited, not
// duplicated: MacTransportSecurityPolicy (cycle 469,
// endpoint/redirect/ATS decisions), MacHttpByteCaps
// (cycle 455), MacAisCofBatchPolicy. What was missing
// is the boundary itself as a checked contract, so a
// future double cannot drift into the app target the
// way OkHttpAisTransport had on Android.
//
// macOS parameters (translation, never an iOS copy):
// - Mouse + keyboard, resizable multi-window: the
//   boundary is app-global — one production stack per
//   process shared by every window; windows own session
//   state, never their own stack or double. A transport
//   failure surfaces in the key window with a 28 pt
//   pointer retry target, keyboard-focusable, Return
//   activates it, and the menu bar carries the same
//   action (Connection > Retry, Cmd-R) enabled only
//   while a retry is actually pending — present but
//   disabled otherwise, never hidden.
// - Sandbox/entitlements: Linkpoint.entitlements already
//   claims app-sandbox + network.client (login/caps/
//   assets) + network.server (simulator circuit UDP) +
//   files.user-selected.read-only. This boundary claims
//   nothing new and a test double must never widen that
//   set; ATS defaults stand (no NSAllowsArbitraryLoads),
//   and a LAN/OpenSim grid is reached only through the
//   explicit ALLOW_LOCAL opt-in in
//   MacTransportSecurityPolicy, never a silent bypass
//   and never a raw-socket fallback stack.
// - File access: the manifest audit below is a pure
//   value check over declarations; reading a project or
//   manifest file at runtime would go through a
//   user-selected panel under the existing read-only
//   entitlement, not blanket access.
// - This repo has no test target yet, so doubles have
//   no home here at all today: they belong in a future
//   test target (the testFixtures analogue), and the
//   in-app TestVectors files are pure checks, not
//   transports.
//
// Defects not copied: the Android fake was named for a
// live stack (OkHttpAisTransport was a closure double,
// never OkHttp) — doubles here must carry an honest
// Fake/Mock/Stub name and production types must not.
// The fake also duplicated the live bridge's status
// mapping verbatim, a drift risk — here one shared
// mapping serves both.
//
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacTransportKind589: String, Equatable, Sendable,
    CaseIterable {
    /// The one production HTTP stack (URLSession).
    case liveHttpStack
    /// Live AIS bridge over the production HTTP stack.
    case liveAisBridge
    /// Cache wrapper over the live stack; not a stack.
    case cachingWrapper
    /// Closure/scripted AIS double for tests.
    case fakeAis
    /// Mock/stub HTTP double for tests.
    case mockHttp
    /// Legacy raw-socket HTTP, kept only for tests.
    case legacyRawSocketHttp

    var isLive: Bool {
        switch self {
        case .liveHttpStack, .liveAisBridge, .cachingWrapper:
            return true
        case .fakeAis, .mockHttp, .legacyRawSocketHttp:
            return false
        }
    }

    var isTestDouble: Bool { !isLive }

    /// Only the stack itself counts toward the
    /// single-production-stack rule; the AIS bridge and
    /// the caching wrapper ride on it.
    var isHttpStack: Bool {
        self == .liveHttpStack
            || self == .legacyRawSocketHttp
    }
}

enum MacTransportTarget589: String, Equatable, Sendable {
    case app
    case tests
}

enum MacTransportBoundaryDecision589: Equatable, Sendable {
    case allowed
    case forbidden(reason: String)

    var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }
}

struct MacTransportDeclaration589: Equatable, Sendable {
    var name: String
    var kind: MacTransportKind589
    var target: MacTransportTarget589

    init(
        name: String,
        kind: MacTransportKind589,
        target: MacTransportTarget589
    ) {
        self.name = name
        self.kind = kind
        self.target = target
    }
}

enum MacAisTransportOutcome589: Equatable, Sendable {
    case success(status: Int)
    /// HTTP 405/501: the grid endpoint does not offer
    /// the WebDAV verb — capability unavailable, the
    /// caller falls back instead of retrying.
    case capabilityUnavailable(status: Int)
    case httpError(status: Int, retryAfterSeconds: Int?)
}

enum MacProductionTransportBoundary589 {
    /// Pointer target for the key-window retry control
    /// (macOS 28 pt convention in this shell, not the
    /// iOS 44 pt touch target).
    static let retryPointerTargetPt: Double = 28
    /// Live AIS bridge timeout, matching Android's
    /// HttpAisTransport default of 30 s.
    static let aisTimeoutSeconds: Double = 30
    /// Retry-After is honoured only inside this bound;
    /// a hostile or broken grid cannot park the client.
    static let maxRetryAfterSeconds: Int = 86_400
    /// Menu-bar retry action; enabled only while a
    /// retry is pending in the key window.
    static let retryMenuTitle = "Retry Connection"
    static let retryMenuShortcut = "Cmd-R"

    static func hasHonestDoubleName(_ name: String) -> Bool {
        let prefixes = ["Fake", "Mock", "Stub"]
        return prefixes.contains { name.hasPrefix($0) }
    }

    static func decision(
        for declaration: MacTransportDeclaration589
    ) -> MacTransportBoundaryDecision589 {
        let name = declaration.name.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if name.isEmpty {
            return .forbidden(reason: "transport name is empty")
        }
        switch declaration.target {
        case .app:
            if declaration.kind.isTestDouble {
                return .forbidden(
                    reason: "\(name): test/legacy transport "
                        + "\(declaration.kind.rawValue) must not "
                        + "compile into the app target")
            }
            if hasHonestDoubleName(name) {
                return .forbidden(
                    reason: "\(name): production transport "
                        + "carries a test-double name")
            }
            return .allowed
        case .tests:
            if declaration.kind.isTestDouble
                && !hasHonestDoubleName(name) {
                return .forbidden(
                    reason: "\(name): test double must carry "
                        + "an honest Fake/Mock/Stub name, not "
                        + "a live-stack name")
            }
            return .allowed
        }
    }

    /// Deterministic audit of a target manifest: every
    /// violation, sorted so two runs over the same
    /// manifest agree byte for byte. Also enforces the
    /// single-production-stack rule app-globally: extra
    /// windows never justify a second stack.
    static func violations(
        in declarations: [MacTransportDeclaration589]
    ) -> [String] {
        var found: [String] = []
        for declaration in declarations {
            if case .forbidden(let reason)
                = decision(for: declaration) {
                found.append(reason)
            }
        }
        let appStacks = declarations.filter {
            $0.target == .app && $0.kind.isHttpStack
        }
        if appStacks.count > 1 {
            let names = appStacks.map(\.name).sorted()
                .joined(separator: ", ")
            found.append(
                "app target declares \(appStacks.count) HTTP "
                    + "stacks (\(names)); exactly one production "
                    + "stack is allowed")
        }
        return found.sorted()
    }

    /// Transports the endpoint policy governs. After
    /// Android #756 this list names live transports
    /// only; a test double is never an endpoint-policy
    /// subject because it never reaches a socket in
    /// production (MacTransportSecurityPolicy subjects).
    static func isEndpointPolicySubject(
        _ kind: MacTransportKind589
    ) -> Bool {
        kind.isLive
    }

    /// The one shared AIS status mapping, used by the
    /// live bridge and by test doubles alike so the two
    /// cannot drift. 405/501 mean the verb is
    /// unavailable at this grid endpoint; other non-2xx
    /// statuses are errors carrying a bounded
    /// Retry-After.
    static func aisOutcome(
        status: Int,
        headers: [String: String]
    ) -> MacAisTransportOutcome589 {
        if status == 405 || status == 501 {
            return .capabilityUnavailable(status: status)
        }
        if (200...299).contains(status) {
            return .success(status: status)
        }
        return .httpError(
            status: status,
            retryAfterSeconds: retryAfterSeconds(
                headers: headers))
    }

    /// Delta-seconds Retry-After only, case-insensitive
    /// header name, clamped to [0, maxRetryAfterSeconds].
    /// An HTTP-date or garbage value yields nil rather
    /// than a guessed delay.
    static func retryAfterSeconds(
        headers: [String: String]
    ) -> Int? {
        let raw = headers.first {
            $0.key.lowercased() == "retry-after"
        }?.value
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard let seconds = Int(trimmed), seconds >= 0 else {
            return nil
        }
        return min(seconds, maxRetryAfterSeconds)
    }

    /// macOS production plan constants: URLSession under
    /// ATS is the stack, shared app-globally across
    /// windows; the sandbox entitlements already claimed
    /// (network.client for login/caps/assets,
    /// network.server for the circuit UDP listener) are
    /// the whole set — this boundary adds none, and no
    /// ATS exemption is claimed.
    static let productionStackName = "URLSession"
    static let stackSharedAcrossWindows = true
    static let requiresAppTransportSecurity = true
    static let claimsAtsExemption = false
    static let sandboxNetworkClientEntitlement =
        "com.apple.security.network.client"
    static let sandboxNetworkServerEntitlement =
        "com.apple.security.network.server"
    static let boundaryAddsEntitlements = false
}

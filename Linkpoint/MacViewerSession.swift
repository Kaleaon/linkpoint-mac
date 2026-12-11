import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place that constructs a `ViewerSession` — the
// construction site for the `linkpointMainScope()` adoption (mirror
// cycle 42). It is written against the standard Kotlin/Native Obj-C
// export shapes for the base symbols named in
// docs/LINKPOINT-MAIN-SCOPE-MACOS.md — it has NOT been compiled
// against a built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and `ViewerSession.connect` is not wired yet (the
// session cycle's work), so the session this file builds starts in
// `DISCONNECTED` and waits for that cycle.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm: Kotlin/Native derives it
// from the base project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ShellScopeKt.linkpointMainScope()` — top-level
//     `fun linkpointMainScope(): CoroutineScope` in
//     core/ShellScope.kt (package app.linkpoint.core), landed in
//     base remote f251ca87. The `ShellScopeKt` file-facade shape is
//     the analogy with `HttpKt.createHttp()`, already used in
//     LinkpointBaseLoginService.swift — it is still UNCONFIRMED
//     until the header is read. If the facade name differs, fix it
//     here and in docs/LINKPOINT-MAIN-SCOPE-MACOS.md, nowhere else.
//   * `LinkpointBase.CoroutineScope` — the protocol type the helper
//     returns. `MainScope()` itself is NOT re-exported through the
//     framework header (that is why the helper exists at all), so
//     never call it from Swift.
//   * `ViewerSession(http:scope:circuitFactory:clock:
//     handshakeTimeoutMs:silenceTimeoutMs:watchdogIntervalMs:)` —
//     Kotlin `class ViewerSession` in core/ViewerSession.kt:97-105
//     (base f251ca87). Kotlin default arguments do NOT cross into
//     Swift, so all seven parameters are passed explicitly here —
//     the circuit factory, clock, and three timeouts are the core's
//     defaults re-expressed, not new choices (see the doc).
//   * `Circuit.companion.to(scope:host:port:)` — companion
//     `fun to(scope, host, port, ...)` in net/Circuit.kt:162. The
//     `.companion` shape is the in-repo precedent (iOS session 396:
//     `Messages.GrabSurfaceInfo.companion.ZERO`).
//   * `scope.cancel()` — kotlinx.coroutines'
//     `CoroutineScope.cancel()` extension. If it is not exported
//     through the header, the fix is a one-line core helper (the
//     `linkpointMainScope()` precedent — a base follow-up, recorded
//     in docs/LINKPOINT-MAIN-SCOPE-MACOS.md), never a Swift
//     re-implementation of scope teardown.
//   * `session.logout()` — Kotlin `suspend fun logout()` in
//     core/ViewerSession.kt:5087 (UDP LogoutRequest, 5 s grace,
//     teardown); called here as Swift `await`.
// Do NOT work around a mismatch by constructing a CoroutineScope in
// Swift, by sharing one scope across sessions, or by re-implementing
// session teardown in Swift: shared behaviour travels via
// linkpoint-base, always.

import LinkpointBase

// MARK: - The session owner (one scope per session, per window)

/// Owns one live base `ViewerSession` and the `CoroutineScope` it
/// runs on. One `MacViewerSession` per login, per window — never
/// shared, never reused after logout.
///
/// Scope lifecycle (base ViewerSession.kt, remote f251ca87 — read,
/// not assumed):
///   * Created here, at session construction, from exactly one
///     `linkpointMainScope()` call. Swift cannot build a
///     CoroutineScope, so the core hands shells one (ShellScope.kt).
///   * The core launches everything session-shaped in that scope —
///     the agent-update loop, the watchdog, the circuit jobs, the
///     caps job (ViewerSession.kt:760-761, :1021-1023, :1068).
///   * `logout()` (the grid-side goodbye) does NOT cancel the scope:
///     base `teardown()` cancels the session's *jobs* and closes the
///     circuit, but the scope itself belongs to the caller. So this
///     owner cancels it after `logout()` returns.
///   * `disconnect()` cancels the scope WITHOUT a grid-side logout —
///     the window was closed, the app is quitting, or the circuit
///     is already dead and there is nothing to say goodbye to.
///   * A logged-out session is never reused: a cancelled scope
///     cannot be un-cancelled, so a second login constructs a new
///     `MacViewerSession` with a fresh scope (the service's
///     `attachSession()` does this; `LoginViewModel.logIn` drives it).
///
/// Per-window, not app-wide (macOS parameters — the DIFFERENT
/// PARAMETERS RULE): macOS is multi-window — File > New Window opens
/// a second login window, and a second session window waits on the
/// session cycle (LinkpointApp.swift). A shared app-wide scope would
/// couple the windows: one window's logout would cancel the other's
/// circuit jobs, update loop, and watchdog. Android shares one app
/// scope only because Android has exactly one session per process
/// (ViewerHost is application-scoped, one ViewerSession). Each
/// macOS `ViewerSession` gets its own scope from its own
/// `linkpointMainScope()` call.
///
/// The `Http` comes from the login that produced this session — the
/// service retains the `Http` its successful `login()` built and
/// hands it here, the Android pattern (ViewerHost.kt:46:
/// `ViewerSession(http, scope)` on one shared `UrlConnectionHttp`).
/// The session's fetchers will take this scope when the world view
/// lands (M3); until then this owner holds the scope and nothing
/// else launches in it.
final class MacViewerSession {

    /// The live base session. `connect(result:)` is the session
    /// cycle's work — it needs the base `LoginResult`, which the
    /// shell does not retain yet (see docs/LINKPOINT-MAIN-SCOPE-
    /// MACOS.md, open item O-MSC-2). Until then this session sits
    /// in `DISCONNECTED`, which is its honest state.
    let session: LinkpointBase.ViewerSession

    /// The water-prim render-plan cache for this session (cycle
    /// 85): plans are computed per marked prim and dropped on
    /// logout/disconnect — `logout()` and `disconnect()` both
    /// call `clear()`, so no plan survives into the next session.
    let waterPrimAdapter = MacWaterPrimSessionAdapter()

    /// The scope this session runs on — created by the single
    /// `linkpointMainScope()` call in `init`, cancelled exactly
    /// once, by `logout()` or `disconnect()`.
    private let scope: LinkpointBase.CoroutineScope

    /// True once `logout()` or `disconnect()` has cancelled the
    /// scope. A cancelled owner must never be handed to an adapter
    /// or asked to connect — the session cycle checks this.
    private(set) var isTornDown = false

    /// Construct the session: one fresh scope from the core, one
    /// `ViewerSession` on it. The circuit factory, clock, and
    /// timeouts are the core's own defaults re-expressed because
    /// Kotlin defaults do not cross into Swift (ViewerSession.kt:
    /// 97-105 — circuitFactory `{ s, h, p -> Circuit.to(s, h, p) }`,
    /// clock wall-clock milliseconds, handshake 30 s, silence 60 s,
    /// watchdog 5 s).
    init(http: LinkpointBase.Http) {
        let scope = LinkpointBase.ShellScopeKt.linkpointMainScope()
        self.scope = scope
        self.session = LinkpointBase.ViewerSession(
            http: http,
            scope: scope,
            circuitFactory: { scope, host, port in
                LinkpointBase.Circuit.companion.to(scope: scope, host: host, port: port)
            },
            clock: { Int64(Date().timeIntervalSince1970 * 1000) },
            handshakeTimeoutMs: 30_000,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 5_000)
    }

    /// Log out grid-side, then cancel the scope. `logout()` sends
    /// the UDP LogoutRequest and waits up to 5 s for the ack, then
    /// tears the session down (ViewerSession.kt:5087-5121) — it
    /// never claims a logout it did not perform. The scope cancel
    /// after it is what actually stops the session's coroutines:
    /// `teardown()` cancels the jobs, this cancel retires the scope
    /// itself. Safe to call twice — the second call is a no-op.
    func logout() async {
        guard !isTornDown else { return }
        isTornDown = true
        await session.logout()
        scope.cancel()
        waterPrimAdapter.clear()
    }

    /// Cancel the scope WITHOUT a grid-side logout: the window was
    /// closed, the app is quitting, or the circuit is already dead.
    /// `teardown()` never ran here (no `logout()` call), so the
    /// scope cancel is what stops the session's coroutines — the
    /// circuit socket is closed by the scope's cancellation
    /// propagating into the circuit jobs. Safe to call twice, and
    /// safe after `logout()` — the second call is a no-op.
    func disconnect() {
        guard !isTornDown else { return }
        isTornDown = true
        scope.cancel()
        waterPrimAdapter.clear()
    }
}

// MARK: - Network handover recovery / cancellable login+teleport — Android cd1ee016 (cycle 424)
//
// macOS desktop translation of Android PR #72 (merge
// cd1ee0163fa9bc6feb4cdfcaac0071a13b852eda, +19 files):
// generation-counted handover detection, in-place UDP circuit
// rebind, supervised EventQueue/caps refresh, RECONNECTING
// watchdog recovery, teleport deadline + late-packet
// suppression, cancellable login/logout/HTTP, and a persistent
// disconnect notice. Pure policy only: live wiring stays
// base-verb-gated (U-67 — base has no networkGeneration /
// rebindActiveTransport / cancelConnection verbs yet), so
// nothing here fakes a live rebind. macOS parameters: state is
// per window/session (never app-wide), the notice lives in the
// login window with a menu-bar/window Cancel (Cmd-. / Escape)
// affordance, and interface identity is the desktop network
// path (Wi-Fi/Ethernet/VPN), not a mobile radio. No iOS copy.

public enum MacConnectionState424: String, Equatable {
    case disconnected, connecting, connected, reconnecting, loggingOut
}

public struct MacNetworkMonitor424: Equatable {
    public private(set) var isOnline: Bool
    public private(set) var networkGeneration: Int64 = 0
    public private(set) var activeHandle: Int64?
    public init(initialOnline: Bool = true) { isOnline = initialOnline }

    /// Offline->online restoration bumps the generation;
    /// online->online and any offline transition do not.
    public mutating func setOnlineStatus(_ online: Bool) {
        let wasOnline = isOnline
        isOnline = online
        if !wasOnline && online { networkGeneration += 1 }
    }
    /// Seamless handover while staying online.
    public mutating func notifyNetworkHandover() {
        isOnline = true
        networkGeneration += 1
    }
    /// Interface snapshot (AndroidConnectivityObserver
    /// onNetworkSnapshot, desktop path identity): an offline
    /// snapshot marks offline only when it matches the active
    /// interface (or either side is unknown); an online
    /// snapshot on a different known interface is a handover.
    public mutating func onInterfaceSnapshot(handle: Int64?, online: Bool) {
        if !online {
            let matches = handle == nil || activeHandle == nil || activeHandle == handle
            if matches { activeHandle = nil; setOnlineStatus(false) }
            return
        }
        let prev = activeHandle
        if let handle { activeHandle = handle }
        if let prev, let handle, prev != handle {
            notifyNetworkHandover()
        } else {
            setOnlineStatus(true)
        }
    }
}

public enum MacNetworkRecovery424 {
    // Pinned Android constants (PR #72).
    public static let teleportTimeoutMs: Int64 = 45_000
    public static let reconnectProbeMs: Int64 = 3_000
    public static let reconnectProbePollMs: Int64 = 50
    public static let eventQueueBaseBackoffMs: Int64 = 1_000
    public static let eventQueueMaxTransientFailures = 15
    public static let eventQueuePollTimeoutMs: Int64 = 100_000
    public static let maxCapRefreshes = 4
    public static let loginStepTimeoutMs: Int64 = 20_000
    public static let loginOverallTimeoutMs: Int64 = 45_000
    public static let loginMaxSteps = 4
    public static let logoutGraceMs: Int64 = 5_000
    public static let circuitSocketTimeoutMs = 500
    public static let watchdogMaxRetries = 3

    /// Generation collector: rebind only on a generation
    /// increase while online and connected/reconnecting;
    /// every other observation just advances the watermark.
    public static func handoverDecision(lastGeneration: Int64, generation: Int64,
                                        isOnline: Bool,
                                        state: MacConnectionState424) -> (rebind: Bool, watermark: Int64) {
        if generation > lastGeneration && isOnline {
            let live = state == .connected || state == .reconnecting
            return (live, generation)
        }
        return (false, generation)
    }
    public static let transportRebindRetry = (category: "network", code: "TRANSPORT_REBIND",
                                              description: "Reconnecting to region after network switch")

    // MARK: Circuit rebind (in place; sequence/pending/toAck/seen preserved)
    public struct CircuitRebindPlan: Equatable {
        public var succeeds: Bool
        public var preservesSequencePendingToAckSeen: Bool
        public var freshSocketTimeoutMs: Int
        public var retransmitPendingSequences: [Int]  // same sequences, sentAt = now
        public var retrySendOnNewSocketAfterSwapFailure: Bool
    }
    public static func circuitRebind(closed: Bool, pendingSequences: [Int]) -> CircuitRebindPlan {
        if closed {
            return CircuitRebindPlan(succeeds: false, preservesSequencePendingToAckSeen: true,
                                     freshSocketTimeoutMs: circuitSocketTimeoutMs,
                                     retransmitPendingSequences: [],
                                     retrySendOnNewSocketAfterSwapFailure: false)
        }
        return CircuitRebindPlan(succeeds: true, preservesSequencePendingToAckSeen: true,
                                 freshSocketTimeoutMs: circuitSocketTimeoutMs,
                                 retransmitPendingSequences: pendingSequences,
                                 retrySendOnNewSocketAfterSwapFailure: true)
    }

    /// StartPingCheck wire plan: u8 pingId & 0xFF, then
    /// u32 oldestUnacked & 0xFFFFFFFF, unreliable.
    public static func startPingCheck(pingId: Int, oldestUnacked: Int = 0)
        -> (pingIdByte: Int, oldestUnackedU32: Int64, reliable: Bool) {
        (pingId & 0xFF, Int64(oldestUnacked) & 0xFFFF_FFFF, false)
    }

    // MARK: rebindActiveTransport
    public struct TransportRebindPlan: Equatable {
        public var succeeds: Bool
        public var rootMessages: [String]
        public var childMessages: [[String]]
        public var circuitCodeUsed: Int
        public var restartCapsPreservingEnvironment: Bool
        public var preservesSceneChatHeightmap: Bool
    }
    public static func rebindActiveTransport(state: MacConnectionState424, hasRootCircuit: Bool,
                                             rootRebindSucceeds: Bool, currentCircuitCode: Int,
                                             loginCircuitCode: Int, childRebindSucceeds: [Bool],
                                             seedCapability: String) -> TransportRebindPlan {
        let idle = TransportRebindPlan(succeeds: false, rootMessages: [], childMessages: [],
                                       circuitCodeUsed: 0, restartCapsPreservingEnvironment: false,
                                       preservesSceneChatHeightmap: true)
        guard state == .connected || state == .reconnecting, hasRootCircuit, rootRebindSucceeds
        else { return idle }
        let code = currentCircuitCode != 0 ? currentCircuitCode : loginCircuitCode
        let msgs = ["UseCircuitCode", "AgentUpdate", "StartPingCheck"]
        return TransportRebindPlan(
            succeeds: true, rootMessages: msgs,
            childMessages: childRebindSucceeds.map { $0 ? msgs : [] },
            circuitCodeUsed: code,
            restartCapsPreservingEnvironment: !seedCapability.trimmingCharacters(in: .whitespaces).isEmpty,
            preservesSceneChatHeightmap: true)
    }
    /// Default AgentUpdate position when no region position is known.
    public static let fallbackPosition: (x: Float, y: Float, z: Float) = (128, 128, 30)

    // MARK: EventQueue supervision
    public enum EventQueueExit: Equatable { case cancelled, gone404, maxFailures }
    public enum EventQueueStep: Equatable {
        case pauseUntilOnline            // offline: wait, failures untouched
        case exit(EventQueueExit)
        case continuePoll(resetFailures: Bool)  // held-poll timeouts keep the ack
        case transientFailure(failures: Int, backoffMs: Int64)
    }
    public static func eventQueueStep(isOnline: Bool?, httpStatus: Int?,
                                      failures: Int) -> EventQueueStep {
        if let isOnline, !isOnline { return .pauseUntilOnline }
        guard let httpStatus else {  // transport exception while online
            let f = failures + 1
            if f >= eventQueueMaxTransientFailures { return .exit(.maxFailures) }
            return .transientFailure(failures: f,
                                     backoffMs: min(eventQueueBaseBackoffMs * Int64(f),
                                                    eventQueueBaseBackoffMs * 15))
        }
        switch httpStatus {
        case 404: return .exit(.gone404)
        case 499, 502, 503, 504: return .continuePoll(resetFailures: true)
        case 200...299: return .continuePoll(resetFailures: true)
        default:  // !ok throws IOException -> transient path
            return eventQueueStep(isOnline: true, httpStatus: nil, failures: failures)
        }
    }
    /// Caps supervision after EventQueue exit: 404 refreshes
    /// the seed capability up to MAX_CAP_REFRESHES (delay
    /// base*goneRefreshes, error surfaced only at the cap);
    /// MAX_FAILURES enqueues EVENT_QUEUE_RECOVERY guarded on
    /// the same seed and a live state; CANCELLED just stops.
    public enum CapsExitAction: Equatable {
        case refreshSeed(delayMs: Int64), giveUpGone, enqueueEventQueueRecovery, stop
    }
    public static func capsExitAction(exit: EventQueueExit, goneRefreshesBefore: Int,
                                      seedStillCurrent: Bool,
                                      state: MacConnectionState424) -> CapsExitAction {
        switch exit {
        case .cancelled: return .stop
        case .gone404:
            let gone = goneRefreshesBefore + 1
            if gone >= maxCapRefreshes { return .giveUpGone }
            return .refreshSeed(delayMs: eventQueueBaseBackoffMs * Int64(gone))
        case .maxFailures:
            let live = state != .disconnected && state != .loggingOut
            return (seedStillCurrent && live) ? .enqueueEventQueueRecovery : .stop
        }
    }

    // MARK: Watchdog RECONNECTING recovery
    public enum WatchdogAction: Equatable {
        case none, disconnectImmediately, enterReconnecting
    }
    public static func watchdogSilence(state: MacConnectionState424, silenceMs: Int64,
                                       silenceTimeoutMs: Int64,
                                       hasRecoveryManager: Bool) -> WatchdogAction {
        guard state == .connected, silenceMs > silenceTimeoutMs else { return .none }
        return hasRecoveryManager ? .enterReconnecting : .disconnectImmediately
    }
    /// Probe verdict after a rebind: any packet newer than the
    /// pre-rebind watermark (or a state already back to
    /// CONNECTED, e.g. an inbound packet during RECONNECTING)
    /// recovers; otherwise the retry throws and, once retries
    /// exhaust, the session disconnects cleanly with the
    /// "simulator stopped responding" notice.
    public static func reconnectProbeRecovered(lastReceivedBefore: Int64, lastReceivedNow: Int64,
                                               state: MacConnectionState424) -> Bool {
        lastReceivedNow > lastReceivedBefore || state == .connected
    }
    public static let circuitTimeoutRetry = (category: "session", code: "CIRCUIT_TIMEOUT",
                                             description: "Reconnecting to region simulator",
                                             maxRetries: watchdogMaxRetries)
    public static let disconnectReason = "The simulator stopped responding"

    // MARK: Teleport deadline / cancellation
    public static func teleportDeadlineFires(nowMs: Int64, askedAtMs: Int64, attemptMatches: Bool,
                                             cancelled: Bool, phaseCompletedOrFailed: Bool) -> Bool {
        !cancelled && askedAtMs != 0 && attemptMatches && !phaseCompletedOrFailed
            && nowMs - askedAtMs >= teleportTimeoutMs
    }
    public static let teleportTimeoutMessage = "The teleport timed out before the simulator responded"
    /// Late TeleportStart/Progress/Failed after a cancel (with
    /// no live session sheet) must not reopen it; a live sheet
    /// still receives updates. Progress: CONTACTING 40,
    /// PREPARING max(current, 65), ARRIVING 90.
    public static func teleportPacketAccepted(cancelled: Bool, hasLiveSession: Bool) -> Bool {
        !cancelled || hasLiveSession
    }
    public static func teleportProgressPercent(phase: String, currentPercent: Int) -> Int {
        switch phase {
        case "contacting": return 40
        case "preparing": return currentPercent < 65 ? 65 : currentPercent
        case "arriving": return 90
        default: return currentPercent
        }
    }

    // MARK: Cancellable login / logout / HTTP
    /// Overall login timeout surfaces as an IOException-style
    /// failure ("Login timed out after 45s"), never as a
    /// cancellation; a user cancel returns the login UI to
    /// Idle and rethrows, clearing the job only if it is
    /// still the current one.
    public static func loginTimeoutMessage(overallTimeoutMs: Int64 = loginOverallTimeoutMs) -> String {
        "Login timed out after \(overallTimeoutMs / 1000)s"
    }
    public static func loginJobClearedOnFinish(finishingJobIsCurrent: Bool) -> Bool {
        finishingJobIsCurrent
    }
    /// cancelConnection: no-op when already disconnected;
    /// otherwise cancels the pending logout wait and tears
    /// down immediately. A logout that finishes after a
    /// cancel/next session must not tear the new session down:
    /// teardown only when the wait is still current AND the
    /// state is still LOGGING_OUT.
    public static func cancelConnectionActs(state: MacConnectionState424) -> Bool {
        state != .disconnected
    }
    public static func logoutTeardownAllowed(waitIsCurrent: Bool,
                                             state: MacConnectionState424) -> Bool {
        waitIsCurrent && state == .loggingOut
    }
    /// HTTP cancellation aborts the in-flight request at once
    /// (call cancel / connection disconnect / socket close);
    /// a cancelled recovery retry is removed from the queue,
    /// isRetrying recomputed, and cancellation rethrown —
    /// never swallowed as a retryable failure.
    public static func recoveryCancellation(queueCountAfterRemoval: Int)
        -> (removedFromQueue: Bool, isRetrying: Bool, rethrows: Bool) {
        (true, queueCountAfterRemoval > 0, true)
    }
    /// Error-recovery redaction additions: seed capability,
    /// capability/cap URLs, session id, circuit code (plus
    /// any key containing session/capability/cap_url/capurl/
    /// seedcap, on top of the existing pass/token/secret set).
    public static func isRedactedKey(_ key: String) -> Bool {
        let k = key.lowercased()
        let exact: Set<String> = ["password", "pass", "token", "mfatoken", "mfahash", "auth",
            "authorization", "cookie", "secret", "credential", "credentials", "email", "ssn",
            "seedcapability", "seed_capability", "capability", "capurl", "cap_url",
            "sessionid", "session_id", "circuitcode", "circuit_code"]
        if exact.contains(k) { return true }
        return ["pass", "token", "secret", "session", "capability", "cap_url", "capurl", "seedcap"]
            .contains { k.contains($0) }
    }

    // MARK: Disconnect notice (per login window)
    public struct DisconnectNotice: Equatable {
        public var reason: String
        public var regionName: String?
        public var timestampMs: Int64
        public init(reason: String, regionName: String? = nil, timestampMs: Int64 = 0) {
            self.reason = reason; self.regionName = regionName; self.timestampMs = timestampMs
        }
        public var formattedDetail: String {
            var clean = reason.trimmingCharacters(in: .whitespaces)
            if clean.isEmpty { clean = MacNetworkRecovery424.disconnectReason }
            while clean.hasSuffix(".") { clean.removeLast() }
            let region = regionName?.trimmingCharacters(in: .whitespaces)
            if let region, !region.isEmpty,
               clean.range(of: region, options: .caseInsensitive) == nil {
                return "\(clean) in \(region)."
            }
            return "\(clean)."
        }
        public var reconnectLabel: String {
            if let regionName, !regionName.trimmingCharacters(in: .whitespaces).isEmpty {
                return "Reconnect to \(regionName)"
            }
            return "Reconnect"
        }
    }
    public static let disconnectTitle = "Session disconnected"
    public static let reconnectingBanner = "Network disconnected. Reconnecting automatically…"
    /// Notice is recorded only for unexpected drops (never a
    /// user-initiated logout) and cleared on connect / new
    /// login attempt / explicit dismiss.
    public static func recordDisconnectNotice(userInitiatedLogout: Bool) -> Bool {
        !userInitiatedLogout
    }
    public static func canReconnect(working: Bool, name: String, password: String,
                                    tosAccepted: Bool) -> Bool {
        !working && !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty && tosAccepted
    }
}

/// Pinned cycle-424 vectors (cd1ee016; not executed — no
/// Xcode/swiftc on this VM, Apple proof pending).
public enum MacNetworkRecovery424TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        typealias R = MacNetworkRecovery424

        var m = MacNetworkMonitor424()
        m.setOnlineStatus(true); check("genSameOnline", m.networkGeneration == 0)
        m.setOnlineStatus(false); check("genOffline", m.networkGeneration == 0 && !m.isOnline)
        m.setOnlineStatus(true); check("genRestore", m.networkGeneration == 1)
        m.notifyNetworkHandover(); check("genHandover", m.networkGeneration == 2 && m.isOnline)

        var iface = MacNetworkMonitor424()
        iface.onInterfaceSnapshot(handle: 10, online: true)
        check("ifaceFirst", iface.networkGeneration == 0 && iface.activeHandle == 10)
        iface.onInterfaceSnapshot(handle: 20, online: true)
        check("ifaceSwitch", iface.networkGeneration == 1 && iface.activeHandle == 20)
        iface.onInterfaceSnapshot(handle: 10, online: false)
        check("ifaceStaleOfflineIgnored", iface.isOnline && iface.activeHandle == 20)
        iface.onInterfaceSnapshot(handle: 20, online: false)
        check("ifaceActiveOffline", !iface.isOnline && iface.activeHandle == nil)
        iface.onInterfaceSnapshot(handle: 30, online: true)
        check("ifaceRestore", iface.isOnline && iface.networkGeneration == 2)

        check("handoverRebind", R.handoverDecision(lastGeneration: 1, generation: 2,
              isOnline: true, state: .connected).rebind)
        check("handoverReconnecting", R.handoverDecision(lastGeneration: 1, generation: 2,
              isOnline: true, state: .reconnecting).rebind)
        check("handoverOfflineNo", !R.handoverDecision(lastGeneration: 1, generation: 2,
              isOnline: false, state: .connected).rebind)
        check("handoverDisconnectedNo", !R.handoverDecision(lastGeneration: 1, generation: 2,
              isOnline: true, state: .disconnected).rebind)
        check("handoverWatermark", R.handoverDecision(lastGeneration: 5, generation: 3,
              isOnline: true, state: .connected).watermark == 3)

        let rebind = R.circuitRebind(closed: false, pendingSequences: [7, 9])
        check("circuitRebind", rebind.succeeds && rebind.preservesSequencePendingToAckSeen
              && rebind.retransmitPendingSequences == [7, 9]
              && rebind.freshSocketTimeoutMs == 500 && rebind.retrySendOnNewSocketAfterSwapFailure)
        check("circuitRebindClosed", !R.circuitRebind(closed: true, pendingSequences: [7]).succeeds)
        let ping = R.startPingCheck(pingId: 0x1FF, oldestUnacked: -1)
        check("startPingCheck", ping.pingIdByte == 0xFF && ping.oldestUnackedU32 == 0xFFFF_FFFF
              && !ping.reliable)

        let plan = R.rebindActiveTransport(state: .reconnecting, hasRootCircuit: true,
            rootRebindSucceeds: true, currentCircuitCode: 0, loginCircuitCode: 42,
            childRebindSucceeds: [true, false], seedCapability: "https://seed")
        check("transportRebind", plan.succeeds && plan.circuitCodeUsed == 42
              && plan.rootMessages == ["UseCircuitCode", "AgentUpdate", "StartPingCheck"]
              && plan.childMessages.count == 2 && plan.childMessages[1].isEmpty
              && plan.restartCapsPreservingEnvironment && plan.preservesSceneChatHeightmap)
        check("transportRebindGuards",
              !R.rebindActiveTransport(state: .connecting, hasRootCircuit: true,
                  rootRebindSucceeds: true, currentCircuitCode: 1, loginCircuitCode: 2,
                  childRebindSucceeds: [], seedCapability: "s").succeeds
              && !R.rebindActiveTransport(state: .connected, hasRootCircuit: false,
                  rootRebindSucceeds: true, currentCircuitCode: 1, loginCircuitCode: 2,
                  childRebindSucceeds: [], seedCapability: "s").succeeds
              && !R.rebindActiveTransport(state: .connected, hasRootCircuit: true,
                  rootRebindSucceeds: false, currentCircuitCode: 1, loginCircuitCode: 2,
                  childRebindSucceeds: [], seedCapability: "s").succeeds)
        check("transportBlankSeed", !R.rebindActiveTransport(state: .connected,
              hasRootCircuit: true, rootRebindSucceeds: true, currentCircuitCode: 7,
              loginCircuitCode: 2, childRebindSucceeds: [], seedCapability: "  ")
              .restartCapsPreservingEnvironment)

        check("eqOfflinePause", R.eventQueueStep(isOnline: false, httpStatus: nil, failures: 3)
              == .pauseUntilOnline)
        check("eq404", R.eventQueueStep(isOnline: true, httpStatus: 404, failures: 0)
              == .exit(.gone404))
        check("eqHeldPoll", [499, 502, 503, 504].allSatisfy {
            R.eventQueueStep(isOnline: true, httpStatus: $0, failures: 9)
                == .continuePoll(resetFailures: true) })
        check("eqBackoff", R.eventQueueStep(isOnline: true, httpStatus: nil, failures: 2)
              == .transientFailure(failures: 3, backoffMs: 3_000))
        check("eqMaxFailures", R.eventQueueStep(isOnline: true, httpStatus: 500, failures: 14)
              == .exit(.maxFailures))
        check("capsRefresh", R.capsExitAction(exit: .gone404, goneRefreshesBefore: 0,
              seedStillCurrent: true, state: .connected) == .refreshSeed(delayMs: 1_000)
              && R.capsExitAction(exit: .gone404, goneRefreshesBefore: 3,
                  seedStillCurrent: true, state: .connected) == .giveUpGone)
        check("capsRecovery", R.capsExitAction(exit: .maxFailures, goneRefreshesBefore: 0,
              seedStillCurrent: true, state: .reconnecting) == .enqueueEventQueueRecovery
              && R.capsExitAction(exit: .maxFailures, goneRefreshesBefore: 0,
                  seedStillCurrent: false, state: .connected) == .stop
              && R.capsExitAction(exit: .cancelled, goneRefreshesBefore: 0,
                  seedStillCurrent: true, state: .connected) == .stop)

        check("watchdog", R.watchdogSilence(state: .connected, silenceMs: 60_001,
              silenceTimeoutMs: 60_000, hasRecoveryManager: true) == .enterReconnecting
              && R.watchdogSilence(state: .connected, silenceMs: 60_001,
                  silenceTimeoutMs: 60_000, hasRecoveryManager: false) == .disconnectImmediately
              && R.watchdogSilence(state: .connected, silenceMs: 60_000,
                  silenceTimeoutMs: 60_000, hasRecoveryManager: true) == .none)
        check("probe", R.reconnectProbeRecovered(lastReceivedBefore: 100, lastReceivedNow: 101,
              state: .reconnecting)
              && R.reconnectProbeRecovered(lastReceivedBefore: 100, lastReceivedNow: 100,
                  state: .connected)
              && !R.reconnectProbeRecovered(lastReceivedBefore: 100, lastReceivedNow: 100,
                  state: .reconnecting))

        check("teleportDeadline", R.teleportDeadlineFires(nowMs: 45_000, askedAtMs: 0 + 1,
              attemptMatches: true, cancelled: false, phaseCompletedOrFailed: false) == false
              && R.teleportDeadlineFires(nowMs: 46_000, askedAtMs: 1_000, attemptMatches: true,
                  cancelled: false, phaseCompletedOrFailed: false)
              && !R.teleportDeadlineFires(nowMs: 46_000, askedAtMs: 1_000, attemptMatches: true,
                  cancelled: true, phaseCompletedOrFailed: false)
              && !R.teleportDeadlineFires(nowMs: 46_000, askedAtMs: 1_000, attemptMatches: false,
                  cancelled: false, phaseCompletedOrFailed: false))
        check("teleportLatePacket", !R.teleportPacketAccepted(cancelled: true, hasLiveSession: false)
              && R.teleportPacketAccepted(cancelled: true, hasLiveSession: true)
              && R.teleportPacketAccepted(cancelled: false, hasLiveSession: false))
        check("teleportProgress", R.teleportProgressPercent(phase: "contacting", currentPercent: 0) == 40
              && R.teleportProgressPercent(phase: "preparing", currentPercent: 40) == 65
              && R.teleportProgressPercent(phase: "preparing", currentPercent: 80) == 80
              && R.teleportProgressPercent(phase: "arriving", currentPercent: 65) == 90)

        check("loginTimeout", R.loginTimeoutMessage() == "Login timed out after 45s"
              && R.loginStepTimeoutMs == 20_000 && R.loginMaxSteps == 4)
        check("cancelGuards", R.cancelConnectionActs(state: .loggingOut)
              && !R.cancelConnectionActs(state: .disconnected)
              && R.logoutTeardownAllowed(waitIsCurrent: true, state: .loggingOut)
              && !R.logoutTeardownAllowed(waitIsCurrent: false, state: .loggingOut)
              && !R.logoutTeardownAllowed(waitIsCurrent: true, state: .connected)
              && R.loginJobClearedOnFinish(finishingJobIsCurrent: true)
              && !R.loginJobClearedOnFinish(finishingJobIsCurrent: false))
        let cancel = R.recoveryCancellation(queueCountAfterRemoval: 0)
        check("recoveryCancel", cancel.removedFromQueue && !cancel.isRetrying && cancel.rethrows
              && R.recoveryCancellation(queueCountAfterRemoval: 2).isRetrying)
        check("redaction", R.isRedactedKey("seedCapability") && R.isRedactedKey("cap_url")
              && R.isRedactedKey("sessionId") && R.isRedactedKey("circuit_code")
              && R.isRedactedKey("myCapabilityUrl") && !R.isRedactedKey("regionName"))

        check("noticeFormat", R.DisconnectNotice(reason: "Connection lost", regionName: "Ahern")
              .formattedDetail == "Connection lost in Ahern."
              && R.DisconnectNotice(reason: "  ", regionName: nil).formattedDetail
                  == "The simulator stopped responding."
              && R.DisconnectNotice(reason: "Lost in Ahern.", regionName: "ahern")
                  .formattedDetail == "Lost in Ahern.")
        check("noticeLabel", R.DisconnectNotice(reason: "x", regionName: "Ahern").reconnectLabel
              == "Reconnect to Ahern"
              && R.DisconnectNotice(reason: "x", regionName: " ").reconnectLabel == "Reconnect")
        check("noticeRecord", R.recordDisconnectNotice(userInitiatedLogout: false)
              && !R.recordDisconnectNotice(userInitiatedLogout: true))
        check("canReconnect", R.canReconnect(working: false, name: "Joe", password: "p",
              tosAccepted: true)
              && !R.canReconnect(working: true, name: "Joe", password: "p", tosAccepted: true)
              && !R.canReconnect(working: false, name: " ", password: "p", tosAccepted: true)
              && !R.canReconnect(working: false, name: "Joe", password: "", tosAccepted: true)
              && !R.canReconnect(working: false, name: "Joe", password: "p", tosAccepted: false))
        return failures
    }
}

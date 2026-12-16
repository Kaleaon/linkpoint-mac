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
//     handshakeTimeoutMs:silenceTimeoutMs:watchdogIntervalMs:
//     complexityDebounceMs:complexityMaxWaitMs:
//     complexityDispatcher:networkMonitor:
//     errorRecoveryManager:)` — Kotlin `class ViewerSession`
//     in core/ViewerSession.kt (base pin 4fa5741c surface;
//     the 7-parameter f251ca87 form this file used until
//     mirror cycle 658 no longer compiles against current
//     base). Kotlin default arguments do NOT cross into
//     Swift, so all twelve parameters are passed explicitly
//     here — circuit factory, clock, timeouts, and the
//     complexity/network/recovery wiring are the core's
//     defaults re-expressed, not new choices (see
//     MacSessionInit658.swift). `Dispatchers` /
//     `BasicNetworkMonitor` are not re-exported through the
//     header, so `ShellScopeKt.linkpointDefaultDispatcher()`,
//     `linkpointBasicNetworkMonitor()`, and
//     `linkpointErrorRecoveryManager(networkMonitor:scope:)`
//     hand them over — helpers added to base ShellScope.kt
//     by docs/linkpoint-base-shellscope-session-params.patch,
//     applied to the base checkout before building the
//     framework until they land upstream.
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

    /// The live base session. Since mirror cycle 652 the shell
    /// drives `connect(result:)` on it from
    /// `LinkpointBaseLoginService.attachSession()` with the
    /// LoginResult retained in cycle 651 (one-shot hand-off;
    /// see docs/LINKPOINT-MAIN-SCOPE-MACOS.md, O-MSC-2).
    /// Before that call — and after a recorded connect
    /// failure — this session sits in `DISCONNECTED`, its
    /// honest state; nothing here fabricates CONNECTED.
    let session: LinkpointBase.ViewerSession

    /// Lifecycle latch (mirror cycle 657): connect,
    /// teardown, and failure transitions are claimed
    /// exactly once under `lifecycleLock` — the base
    /// connect completion arrives on an unknown queue,
    /// and a window close can race a menu logout, so
    /// none of these flags may be plain vars. The
    /// handler is drained under the lock on teardown
    /// and fired outside it. Per-window, never shared.
    private let lifecycleLock = NSLock()
    private var lifecycle = MacSessionLifecycle657.Latch()
    private var failureHandler: ((String) -> Void)?

    /// True once `startConnect(result:)` has latched the one
    /// connect attempt this owner will ever make (cycle 652).
    /// Base `connect` throws on a non-DISCONNECTED session, so
    /// a second start must never reach it.
    var connectStarted: Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return lifecycle.connectStarted
    }

    /// Why the one connect attempt failed, when it did and
    /// the owner was still live (cycle 652). Nil before the
    /// attempt and after a successful connect. The result
    /// was consumed one-shot and base tore the session down,
    /// so recovery is a fresh login — never a replay.
    var connectFailure: String? {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return lifecycle.failure
    }

    /// Fired exactly once when `connectFailure` is recorded
    /// (mirror cycle 653): the surfacing seam the service
    /// forwards, account-keyed, to this window's
    /// LoginViewModel banner/sheet/menu. Cleared with the
    /// failure on logout/disconnect.
    var onConnectFailure: ((String) -> Void)? {
        get {
            lifecycleLock.lock()
            defer { lifecycleLock.unlock() }
            return failureHandler
        }
        set {
            lifecycleLock.lock()
            failureHandler = newValue
            lifecycleLock.unlock()
        }
    }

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
    var isTornDown: Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return lifecycle.tornDown
    }

    /// Claim the one teardown (cycle 657): true for the
    /// winner across logout/disconnect combined, which
    /// alone cancels the scope; drains the failure
    /// handler under the lock.
    private func claimTeardown() -> Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        guard lifecycle.claimTeardown() else {
            return false
        }
        failureHandler = nil
        return true
    }

    /// Construct the session: one fresh scope from the core, one
    /// `ViewerSession` on it. Every parameter is the core's own
    /// default re-expressed because Kotlin defaults do not cross
    /// into Swift (mirror cycle 658, MacSessionInit658):
    /// circuitFactory `{ s, h, p -> Circuit.to(s, h, p) }`, clock
    /// wall-clock milliseconds, handshake 30 s, silence 60 s,
    /// watchdog 5 s, complexity debounce 250 ms / max wait 1 s on
    /// `Dispatchers.Default`, and one fresh network monitor
    /// shared with the error recovery manager on this window's
    /// scope — per-window, never shared across windows, exactly
    /// as the scope already is.
    init(http: LinkpointBase.Http) {
        let scope = LinkpointBase.ShellScopeKt.linkpointMainScope()
        self.scope = scope
        let networkMonitor =
            LinkpointBase.ShellScopeKt.linkpointBasicNetworkMonitor()
        self.session = LinkpointBase.ViewerSession(
            http: http,
            scope: scope,
            circuitFactory: { scope, host, port in
                LinkpointBase.Circuit.companion.to(scope: scope, host: host, port: port)
            },
            clock: { Int64(Date().timeIntervalSince1970 * 1000) },
            handshakeTimeoutMs: MacSessionInit658.handshakeTimeoutMs,
            silenceTimeoutMs: MacSessionInit658.silenceTimeoutMs,
            watchdogIntervalMs: MacSessionInit658.watchdogIntervalMs,
            complexityDebounceMs: MacSessionInit658.complexityDebounceMs,
            complexityMaxWaitMs: MacSessionInit658.complexityMaxWaitMs,
            complexityDispatcher:
                LinkpointBase.ShellScopeKt.linkpointDefaultDispatcher(),
            networkMonitor: networkMonitor,
            errorRecoveryManager:
                LinkpointBase.ShellScopeKt.linkpointErrorRecoveryManager(
                    networkMonitor: networkMonitor,
                    scope: scope))
    }

    /// Drive the base session's `connect(result:)` exactly
    /// once (mirror cycle 652, MacConnectCall652). The latch
    /// is set before the call so a re-entrant attach during
    /// CONNECTING holds. Returns false — calling nothing —
    /// when torn down or already started. Base `connect`
    /// returns Unit, so its exported completion handler
    /// carries only the error (the iOS shell's proven
    /// spelling for the same base export); the login window
    /// never blocks on the UDP handshake, and a failure is
    /// recorded on `connectFailure` unless logout/disconnect
    /// tore the owner down first (teardown noise). Success
    /// needs no shell-side flag: base state CONNECTED is the
    /// truth the feeds already read.
    @discardableResult
    func startConnect(result: LinkpointBase.LoginResult) -> Bool {
        lifecycleLock.lock()
        let claimed = lifecycle.claimConnect()
        lifecycleLock.unlock()
        guard claimed else { return false }
        session.connect(result: result) { [weak self] (error: Error?) in
            guard let self, let error else { return }
            // Record exactly once under the lock (cycle
            // 657; the c652 disposition — teardown noise
            // is dropped — is the latch's tornDown
            // refusal), fire the handler outside it.
            lifecycleLock.lock()
            let recorded = lifecycle.recordFailure(
                error.localizedDescription)
            let handler = recorded ? failureHandler : nil
            lifecycleLock.unlock()
            if recorded {
                handler?(error.localizedDescription)
            }
        }
        return true
    }

    /// Log out grid-side, then cancel the scope. `logout()` sends
    /// the UDP LogoutRequest and waits up to 5 s for the ack, then
    /// tears the session down (ViewerSession.kt:5087-5121) — it
    /// never claims a logout it did not perform. The scope cancel
    /// after it is what actually stops the session's coroutines:
    /// `teardown()` cancels the jobs, this cancel retires the scope
    /// itself. Safe to call twice — the second call is a no-op.
    func logout() async {
        guard claimTeardown() else { return }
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
        guard claimTeardown() else { return }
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

// MARK: - Background session / notifications / auto-relogin — Android e2584fd5 sub-chunk A (cycle 426)
//
// macOS desktop translation of the Lumiya-model half of Android
// e2584fd5bd8072965afb53e2838e0ac2734b96fa (ViewerHost /
// ViewerService / Prefs / GraphicsSettingsSection / MainActivity;
// the crash-fix half is other sub-chunks, not here). Android's
// foreground service has no macOS equivalent and none is faked:
// START_STICKY + onTaskRemoved become "app inactive / last
// window closed does not log out" (multi-window desktop: the
// session lives per window, the app outlives its windows), the
// WiFi lock becomes a ProcessInfo activity assertion held while
// connected, the ongoing notification becomes Dock/menu-bar
// status text, and message notifications become
// UNUserNotificationCenter posts gated on the app not being
// foreground. Pure policy + a UserDefaults prefs store only:
// live posting / NSApp-active feed / base login verb are
// catch-up (no notification surface or wired connect() exists
// yet — see docs/MIRROR-CYCLE-426.md). No iOS copy.

public struct MacBackgroundSessionPrefs426: Equatable {
    public var autoReconnect: Bool      // Android auto_reconnect, default ON
    public var notifyImGroup: Bool      // Android notify_im_group, default ON
    public var notifyLocalChat: Bool    // Android notify_local_chat, default OFF
    public var keepConnectionInBackground: Bool  // Android keep_wifi_on, default ON
    public init(autoReconnect: Bool = true, notifyImGroup: Bool = true,
                notifyLocalChat: Bool = false,
                keepConnectionInBackground: Bool = true) {
        self.autoReconnect = autoReconnect
        self.notifyImGroup = notifyImGroup
        self.notifyLocalChat = notifyLocalChat
        self.keepConnectionInBackground = keepConnectionInBackground
    }
    public static let defaults = MacBackgroundSessionPrefs426()
}

/// UserDefaults-backed store (the macOS Prefs equivalent).
/// Absent key -> the Android default, never false-by-accident
/// for the three default-ON prefs.
public final class MacBackgroundSessionPrefsStore426 {
    public static let autoReconnectKey = "auto_reconnect"
    public static let notifyImGroupKey = "notify_im_group"
    public static let notifyLocalChatKey = "notify_local_chat"
    public static let keepConnectionKey = "keep_wifi_on"
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    private func bool(_ key: String, fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }
    public func load() -> MacBackgroundSessionPrefs426 {
        MacBackgroundSessionPrefs426(
            autoReconnect: bool(Self.autoReconnectKey, fallback: true),
            notifyImGroup: bool(Self.notifyImGroupKey, fallback: true),
            notifyLocalChat: bool(Self.notifyLocalChatKey, fallback: false),
            keepConnectionInBackground: bool(Self.keepConnectionKey, fallback: true))
    }
    public func save(_ prefs: MacBackgroundSessionPrefs426) {
        defaults.set(prefs.autoReconnect, forKey: Self.autoReconnectKey)
        defaults.set(prefs.notifyImGroup, forKey: Self.notifyImGroupKey)
        defaults.set(prefs.notifyLocalChat, forKey: Self.notifyLocalChatKey)
        defaults.set(prefs.keepConnectionInBackground, forKey: Self.keepConnectionKey)
    }
}

public enum MacBackgroundSession426 {
    // Pinned Android constants (e2584fd5 sub-chunk A).
    public static let maxAutoReloginAttempts = 10
    public static let autoReloginDelayMs: Int64 = 3_000
    public static let autoReloginWaitCapMs: Int64 = 45_000
    public static let autoReloginWaitPollMs: Int64 = 500
    public static let reloginStartLocation = "last"
    public static let notificationCategory = "messages"
    public static let notificationBodyLimit = 240
    public static let notificationExpandedLimit = 1_000
    public static let reconnectingStatusText = "Reconnecting…"
    public static let connectedStatusText = "Connected"

    // MARK: Settings toggles (Settings window pane; titles/summaries
    // are Android's, keep-connection row is the desktop fourth)
    public struct ToggleDescriptor: Equatable {
        public var key: String
        public var title: String
        public var summaryOn: String
        public var summaryOff: String
        public var testTag: String
    }
    public static let toggles: [ToggleDescriptor] = [
        ToggleDescriptor(
            key: MacBackgroundSessionPrefsStore426.autoReconnectKey,
            title: "Auto-Reconnect After Network Change",
            summaryOn: "Active — if the connection drops or you switch networks, Linkpoint logs back in at your last location automatically",
            summaryOff: "Off — a dropped connection stays logged out until you sign in again",
            testTag: "settings_auto_reconnect_toggle"),
        ToggleDescriptor(
            key: MacBackgroundSessionPrefsStore426.notifyImGroupKey,
            title: "IM & Group Notifications in Background",
            summaryOn: "Active — incoming IMs and group chat notify while Linkpoint runs in the background",
            summaryOff: "Off — no message notifications while backgrounded",
            testTag: "settings_notify_im_group_toggle"),
        ToggleDescriptor(
            key: MacBackgroundSessionPrefsStore426.notifyLocalChatKey,
            title: "Local Chat Notifications in Background",
            summaryOn: "Active — nearby local chat also notifies while backgrounded",
            summaryOff: "Off — nearby chat stays quiet in the background",
            testTag: "settings_notify_local_chat_toggle"),
        ToggleDescriptor(
            key: MacBackgroundSessionPrefsStore426.keepConnectionKey,
            title: "Keep Connection in Background",
            summaryOn: "Active — the session stays connected while Linkpoint is inactive or its windows are closed",
            summaryOff: "Off — macOS may suspend the connection while Linkpoint is in the background",
            testTag: "settings_keep_connection_background_toggle"),
    ]

    // MARK: Foreground definition (macOS parameters)
    /// Android appInForeground (MainActivity onStart/onStop,
    /// initial true) translated: foreground only while the app
    /// is active AND a session window is visible (not hidden,
    /// miniaturized, or closed). Anything else is background
    /// for notification purposes; the session itself stays up.
    public static func appInForeground(appActive: Bool,
                                       anySessionWindowVisible: Bool) -> Bool {
        appActive && anySessionWindowVisible
    }
    /// Closing the last window / resigning active NEVER logs
    /// out (onTaskRemoved translation); only explicit logout,
    /// alt-switch, or app termination ends the session.
    public static func sessionSurvivesWindowCloseOrResignActive(connected: Bool) -> Bool {
        connected
    }
    /// Activity-assertion (WiFi-lock translation) lifecycle:
    /// held while connected and the pref is on, released on
    /// disconnect/logout or when the pref turns off.
    public enum KeepAliveAction: Equatable { case acquire, release, none }
    public static func keepAliveAction(connected: Bool, prefOn: Bool,
                                       assertionHeld: Bool) -> KeepAliveAction {
        if connected && prefOn && !assertionHeld { return .acquire }
        if (!connected || !prefOn) && assertionHeld { return .release }
        return .none
    }
    /// Ongoing-notification status text -> Dock/menu-bar status.
    public static func statusText(state: MacConnectionState424) -> String? {
        switch state {
        case .connected: return connectedStatusText
        case .reconnecting, .connecting: return reconnectingStatusText
        case .disconnected, .loggingOut: return nil
        }
    }

    // MARK: Message notifications
    public enum ChatKind426: Equatable { case im, objectIm, group, local, system }
    public struct MessageNotification: Equatable {
        public var title: String
        public var body: String          // first 240 chars
        public var expandedBody: String  // first 1000 chars
        public var identifierBucket: Int // 2000 + (id & 0x3FF)
        public var category: String      // "messages"
        public var dismissOnOpen: Bool   // Android autoCancel
    }
    /// nil = do not post. Outgoing and SYSTEM never post;
    /// IM/object-IM/group follow notifyImGroup, LOCAL follows
    /// notifyLocalChat; nothing posts while foreground.
    public static func messageNotification(kind: ChatKind426, outgoing: Bool,
                                           appForeground: Bool,
                                           prefs: MacBackgroundSessionPrefs426,
                                           fromName: String, groupName: String? = nil,
                                           text: String,
                                           sessionHash: Int) -> MessageNotification? {
        if outgoing || appForeground { return nil }
        let wanted: Bool
        switch kind {
        case .im, .objectIm, .group: wanted = prefs.notifyImGroup
        case .local: wanted = prefs.notifyLocalChat
        case .system: wanted = false
        }
        guard wanted else { return nil }
        var title = fromName
        if kind == .group {
            title = "\(groupName ?? "Group") · \(fromName)"
        }
        if title.trimmingCharacters(in: .whitespaces).isEmpty { title = "Linkpoint" }
        return MessageNotification(
            title: title,
            body: String(text.prefix(notificationBodyLimit)),
            expandedBody: String(text.prefix(notificationExpandedLimit)),
            identifierBucket: 2000 + (sessionHash & 0x3FF),
            category: notificationCategory,
            dismissOnOpen: true)
    }
    /// Chat watermark: the first emission is login history, not
    /// new mail — it only sets the watermark. Later emissions
    /// yield ids above it; the watermark never moves backwards.
    public struct ChatWatermark: Equatable {
        public private(set) var lastChatId: Int64 = -1
        public private(set) var firstEmission = true
        public init() {}
        public mutating func freshIds(_ ids: [Int64]) -> [Int64] {
            if firstEmission {
                firstEmission = false
                if let maxId = ids.max() { lastChatId = maxId }
                return []
            }
            let fresh = ids.filter { $0 > lastChatId }
            if let maxId = ids.max() { lastChatId = max(lastChatId, maxId) }
            return fresh
        }
    }
    /// Group watermark: a group first seen counts as fully
    /// seen (no backfill); only indices past the previous
    /// count are fresh.
    public struct GroupWatermark: Equatable {
        public private(set) var seenCounts: [String: Int] = [:]
        public init() {}
        public mutating func freshIndices(groupId: String, count: Int) -> [Int] {
            let prev = seenCounts[groupId] ?? count
            seenCounts[groupId] = count
            guard prev < count else { return [] }
            return Array(prev..<count)
        }
    }

    // MARK: Retained credentials + auto-relogin (final fallback
    // behind cycle-424 PR72 handover: it runs only once the
    // session has reached DISCONNECTED, never while RECONNECTING)
    /// Memory-only retention (never persisted beyond the opt-in
    /// saved-password/Keychain store). Logout and alt-switch
    /// clear userWantsConnected + the secret and cancel the
    /// job; grid/name are retained exactly as Android retains
    /// them (only the secret is cleared).
    public struct RetainedLogin: Equatable {
        public private(set) var userWantsConnected = false
        public private(set) var gridKey: String?
        public private(set) var name = ""
        public private(set) var secret = ""
        public init() {}
        public mutating func retain(gridKey: String, name: String, secret: String) {
            userWantsConnected = true
            self.gridKey = gridKey
            self.name = name
            self.secret = secret
        }
        /// Returns true: the caller must also cancel any
        /// in-flight auto-relogin job.
        @discardableResult
        public mutating func clearOnLogoutOrAltSwitch() -> Bool {
            userWantsConnected = false
            secret = ""
            return true
        }
        /// Retained secret wins; empty falls back to the saved
        /// password (Keychain on macOS).
        public func secretForRelogin(savedPassword: String) -> String {
            secret.isEmpty ? savedPassword : secret
        }
    }
    /// Schedule gate, evaluated on the DISCONNECTED transition:
    /// was connected, user still wants the connection, pref on,
    /// no job already running, and a usable retained login.
    public static func shouldScheduleAutoRelogin(
        wasConnected: Bool, retained: RetainedLogin, prefs: MacBackgroundSessionPrefs426,
        jobAlreadyRunning: Bool, savedPassword: String) -> Bool {
        wasConnected && retained.userWantsConnected && prefs.autoReconnect
            && !jobAlreadyRunning && retained.gridKey != nil
            && !retained.name.trimmingCharacters(in: .whitespaces).isEmpty
            && !retained.secretForRelogin(savedPassword: savedPassword).isEmpty
    }
    public enum ReloginAttemptDecision: Equatable {
        case attempt(delayMs: Int64, startLocation: String)
        case stop
    }
    /// Per-attempt gate (attempt is 0-based, at most 10): stop
    /// when the user logged out, the pref turned off, or the
    /// session is already back; otherwise wait 3 s, re-check
    /// still-DISCONNECTED (caller), and log in at "last".
    public static func reloginAttempt(attempt: Int, retained: RetainedLogin,
                                      prefs: MacBackgroundSessionPrefs426,
                                      state: MacConnectionState424) -> ReloginAttemptDecision {
        guard attempt < maxAutoReloginAttempts, retained.userWantsConnected,
              prefs.autoReconnect, state != .connected else { return .stop }
        return .attempt(delayMs: autoReloginDelayMs, startLocation: reloginStartLocation)
    }
    public enum LoginUi426: Equatable { case idle, working, needsMfa, failed, connected }
    public enum ReloginWaitDecision: Equatable {
        case success, stopForMfa, nextAttempt, keepWaiting
    }
    /// Resolve-wait after each login call: poll every 500 ms
    /// for up to 45 s; CONNECTED wins, an MFA demand stops the
    /// whole loop, FAILED while DISCONNECTED moves to the next
    /// attempt, and the 45 s cap also moves on (Android loop).
    public static func reloginWait(state: MacConnectionState424, loginUi: LoginUi426,
                                   waitedMs: Int64,
                                   userWantsConnected: Bool) -> ReloginWaitDecision {
        if state == .connected { return .success }
        if !userWantsConnected { return .nextAttempt }
        if waitedMs >= autoReloginWaitCapMs { return .nextAttempt }
        if loginUi == .needsMfa { return .stopForMfa }
        if loginUi == .failed && state == .disconnected { return .nextAttempt }
        return .keepWaiting
    }
}

/// Pinned cycle-426 vectors (e2584fd5 sub-chunk A; not
/// executed — no Xcode/swiftc on this VM, Apple proof pending).
public enum MacBackgroundSession426TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        typealias B = MacBackgroundSession426
        let prefs = MacBackgroundSessionPrefs426.defaults

        check("defaults", prefs.autoReconnect && prefs.notifyImGroup
              && !prefs.notifyLocalChat && prefs.keepConnectionInBackground)
        check("toggleRows", B.toggles.count == 4
              && B.toggles[0].testTag == "settings_auto_reconnect_toggle"
              && B.toggles[1].title == "IM & Group Notifications in Background"
              && B.toggles[2].testTag == "settings_notify_local_chat_toggle")

        check("foreground", B.appInForeground(appActive: true, anySessionWindowVisible: true)
              && !B.appInForeground(appActive: false, anySessionWindowVisible: true)
              && !B.appInForeground(appActive: true, anySessionWindowVisible: false))
        check("survivesClose", B.sessionSurvivesWindowCloseOrResignActive(connected: true)
              && !B.sessionSurvivesWindowCloseOrResignActive(connected: false))
        check("keepAlive", B.keepAliveAction(connected: true, prefOn: true, assertionHeld: false) == .acquire
              && B.keepAliveAction(connected: true, prefOn: true, assertionHeld: true) == .none
              && B.keepAliveAction(connected: true, prefOn: false, assertionHeld: true) == .release
              && B.keepAliveAction(connected: false, prefOn: true, assertionHeld: true) == .release
              && B.keepAliveAction(connected: false, prefOn: true, assertionHeld: false) == .none)
        check("statusText", B.statusText(state: .connected) == "Connected"
              && B.statusText(state: .reconnecting) == "Reconnecting…"
              && B.statusText(state: .disconnected) == nil)

        let im = B.messageNotification(kind: .im, outgoing: false, appForeground: false,
                                       prefs: prefs, fromName: "Joe", text: "hi", sessionHash: 5)
        check("notifyIm", im?.title == "Joe" && im?.body == "hi"
              && im?.identifierBucket == 2005 && im?.category == "messages"
              && im?.dismissOnOpen == true)
        check("notifyObjectIm", B.messageNotification(kind: .objectIm, outgoing: false,
              appForeground: false, prefs: prefs, fromName: "Obj", text: "x",
              sessionHash: 0) != nil)
        let group = B.messageNotification(kind: .group, outgoing: false, appForeground: false,
                                          prefs: prefs, fromName: "Joe", groupName: "Crew",
                                          text: "yo", sessionHash: 0)
        check("notifyGroup", group?.title == "Crew · Joe")
        check("notifyGroupNoName", B.messageNotification(kind: .group, outgoing: false,
              appForeground: false, prefs: prefs, fromName: "Joe", text: "yo",
              sessionHash: 0)?.title == "Group · Joe")
        check("notifyLocalOffByDefault", B.messageNotification(kind: .local, outgoing: false,
              appForeground: false, prefs: prefs, fromName: "Joe", text: "hi",
              sessionHash: 0) == nil)
        var localOn = prefs; localOn.notifyLocalChat = true
        check("notifyLocalOn", B.messageNotification(kind: .local, outgoing: false,
              appForeground: false, prefs: localOn, fromName: "Joe", text: "hi",
              sessionHash: 0) != nil)
        var imOff = prefs; imOff.notifyImGroup = false
        check("notifyImOff", B.messageNotification(kind: .im, outgoing: false,
              appForeground: false, prefs: imOff, fromName: "Joe", text: "hi",
              sessionHash: 0) == nil)
        check("notifyGuards", B.messageNotification(kind: .im, outgoing: true,
              appForeground: false, prefs: prefs, fromName: "Joe", text: "hi", sessionHash: 0) == nil
              && B.messageNotification(kind: .im, outgoing: false, appForeground: true,
              prefs: prefs, fromName: "Joe", text: "hi", sessionHash: 0) == nil
              && B.messageNotification(kind: .system, outgoing: false, appForeground: false,
              prefs: localOn, fromName: "Sys", text: "hi", sessionHash: 0) == nil)
        let long = String(repeating: "a", count: 1500)
        let trunc = B.messageNotification(kind: .im, outgoing: false, appForeground: false,
                                          prefs: prefs, fromName: " ", text: long, sessionHash: -1)
        check("notifyTruncate", trunc?.title == "Linkpoint" && trunc?.body.count == 240
              && trunc?.expandedBody.count == 1000
              && trunc?.identifierBucket == 2000 + (-1 & 0x3FF))

        var wm = B.ChatWatermark()
        check("chatHistorySuppressed", wm.freshIds([1, 2, 3]).isEmpty && wm.lastChatId == 3)
        check("chatFresh", wm.freshIds([2, 3, 4, 5]) == [4, 5] && wm.lastChatId == 5)
        check("chatWatermarkMonotonic", wm.freshIds([1]).isEmpty && wm.lastChatId == 5)
        var gw = B.GroupWatermark()
        check("groupNoBackfill", gw.freshIndices(groupId: "g", count: 3).isEmpty)
        check("groupFresh", gw.freshIndices(groupId: "g", count: 5) == [3, 4])
        check("groupShrink", gw.freshIndices(groupId: "g", count: 2).isEmpty
              && gw.freshIndices(groupId: "g", count: 3) == [2])

        var retained = B.RetainedLogin()
        check("retainedEmpty", !retained.userWantsConnected && retained.secret.isEmpty)
        retained.retain(gridKey: "agni", name: "Joe Resident", secret: "s3cret")
        check("retainedSecretWins", retained.secretForRelogin(savedPassword: "saved") == "s3cret")
        check("schedule", B.shouldScheduleAutoRelogin(wasConnected: true, retained: retained,
              prefs: prefs, jobAlreadyRunning: false, savedPassword: ""))
        check("scheduleGuards", !B.shouldScheduleAutoRelogin(wasConnected: false, retained: retained,
              prefs: prefs, jobAlreadyRunning: false, savedPassword: "")
              && !B.shouldScheduleAutoRelogin(wasConnected: true, retained: retained,
              prefs: prefs, jobAlreadyRunning: true, savedPassword: ""))
        var noSecret = B.RetainedLogin()
        noSecret.retain(gridKey: "agni", name: "Joe Resident", secret: "")
        check("savedPasswordFallback", noSecret.secretForRelogin(savedPassword: "saved") == "saved"
              && B.shouldScheduleAutoRelogin(wasConnected: true, retained: noSecret,
                  prefs: prefs, jobAlreadyRunning: false, savedPassword: "saved")
              && !B.shouldScheduleAutoRelogin(wasConnected: true, retained: noSecret,
                  prefs: prefs, jobAlreadyRunning: false, savedPassword: ""))

        check("attempt", B.reloginAttempt(attempt: 0, retained: retained, prefs: prefs,
              state: .disconnected) == .attempt(delayMs: 3_000, startLocation: "last")
              && B.reloginAttempt(attempt: 9, retained: retained, prefs: prefs,
                  state: .disconnected) != .stop)
        check("attemptCap", B.reloginAttempt(attempt: 10, retained: retained, prefs: prefs,
              state: .disconnected) == .stop && B.maxAutoReloginAttempts == 10)
        var reloginOff = prefs; reloginOff.autoReconnect = false
        check("attemptGuards", B.reloginAttempt(attempt: 0, retained: retained,
              prefs: reloginOff, state: .disconnected) == .stop
              && B.reloginAttempt(attempt: 0, retained: retained, prefs: prefs,
                  state: .connected) == .stop)

        check("wait", B.reloginWait(state: .connected, loginUi: .working, waitedMs: 0,
              userWantsConnected: true) == .success
              && B.reloginWait(state: .disconnected, loginUi: .needsMfa, waitedMs: 0,
                  userWantsConnected: true) == .stopForMfa
              && B.reloginWait(state: .disconnected, loginUi: .failed, waitedMs: 0,
                  userWantsConnected: true) == .nextAttempt
              && B.reloginWait(state: .connecting, loginUi: .working, waitedMs: 44_500,
                  userWantsConnected: true) == .keepWaiting
              && B.reloginWait(state: .connecting, loginUi: .working, waitedMs: 45_000,
                  userWantsConnected: true) == .nextAttempt
              && B.autoReloginWaitPollMs == 500)

        let cancelJob = retained.clearOnLogoutOrAltSwitch()
        check("clearOnLogout", cancelJob && !retained.userWantsConnected
              && retained.secret.isEmpty && retained.name == "Joe Resident"
              && retained.gridKey == "agni")
        check("noScheduleAfterLogout", !B.shouldScheduleAutoRelogin(wasConnected: true,
              retained: retained, prefs: prefs, jobAlreadyRunning: false,
              savedPassword: "saved"))
        return failures
    }
}


// MARK: - Capability-gone (seed / ExtEnvironment 404/410) — Android 4fb59a32 (cycle 430)
//
// macOS desktop translation of Android
// 4fb59a32d6fb8802cef253ec697e024f4da0313d
// fix(caps): seed/ExtEnvironment 404/410 = capability-gone,
// not retryable. A 404/410 from the seed capability or from
// ExtEnvironment means the capability itself is gone (region
// restarted / caps reaped), not a transient failure: it is a
// typed CapabilityGoneException, classified PermanentFailure
// — non-retryable, exactly one attempt, one *_GONE telemetry
// event, and NO bug report (it is expected grid behaviour,
// not a client defect). The supervisor drops the stale cap
// URLs, re-probes the seed with doubling backoff, and if the
// seed is still gone after the bounded re-probes it
// disconnects so auto-relogin (cycle 426, at last location)
// can mint fresh caps. A gone ExtEnvironment is weaker: it
// is reported once, forgotten, and NEVER disconnects the
// session (environment falls back to defaults). Teardown
// clears all cap URLs so a dead session never leaks stale
// caps into the next login. Pure policy only: live wiring
// stays base-verb-gated (U-67 — base has no caps-supervisor
// verb yet), so nothing here fakes a live re-probe. macOS
// parameters: state is per window/session (never app-wide),
// the disconnect surfaces in that session's login window
// with the persistent notice (cycle 424), menu-bar status
// reflects reconnecting; no modal storm, no iOS copy.

public enum MacCapabilityKind430: Equatable {
    case seed
    case extEnvironment
    case other(name: String)

    /// Exact Android telemetry codes: seed CAPS_FETCH_GONE,
    /// ExtEnvironment ENV_FETCH_GONE; other caps use the
    /// generic PermanentFailure "<taskCode>_GONE" form.
    public var telemetryCode: String {
        switch self {
        case .seed: return "CAPS_FETCH_GONE"
        case .extEnvironment: return "ENV_FETCH_GONE"
        case .other(let name): return name + "_GONE"
        }
    }
}

/// Typed capability-gone error (Android CapabilityGoneException).
/// Only HTTP 404/410 construct one; every other status is an
/// ordinary (possibly retryable) failure, never gone.
public struct MacCapabilityGoneException430: Error, Equatable {
    public let kind: MacCapabilityKind430
    public let httpStatus: Int
    public init?(kind: MacCapabilityKind430, httpStatus: Int) {
        guard httpStatus == 404 || httpStatus == 410 else { return nil }
        self.kind = kind
        self.httpStatus = httpStatus
    }
}

public enum MacCapabilityGone430 {
    // Pinned policy constants (Android 4fb59a32).
    /// PermanentFailure: never retried by the generic retry loop.
    public static let isRetryable = false
    /// Exactly one attempt is made against a gone capability.
    public static let maxAttempts = 1
    /// Expected grid behaviour — never files a bug report.
    public static let filesBugReport = false
    /// Seed re-probe backoff base; doubles per re-probe
    /// (aligned with the cycle-424 EventQueue base backoff).
    public static let seedReprobeBaseBackoffMs: Int64 = 1_000
    /// Bounded seed re-probes before disconnect-for-relogin
    /// (Android MAX_SEED_GONE_PROBES = 6; disconnect on the
    /// 7th gone answer).
    public static let maxSeedReprobes = 6
    /// Notice shown once, on the first gone seed answer.
    public static let restoringNotice =
        "The region's capabilities expired; trying to restore them\u{2026}"
    /// Notice when the seed stays gone and we disconnect so
    /// auto-relogin can fetch a fresh seed.
    public static let disconnectedNotice =
        "The region's capabilities expired and could not be restored"

    public static func classify(kind: MacCapabilityKind430,
                                httpStatus: Int) -> MacCapabilityGoneException430? {
        MacCapabilityGoneException430(kind: kind, httpStatus: httpStatus)
    }

    /// One *_GONE telemetry event per gone capability.
    public static func telemetryCode(_ gone: MacCapabilityGoneException430) -> String {
        gone.kind.telemetryCode
    }

    /// Doubling backoff for seed re-probe `attempt` (0-based):
    /// Android delay is base * 2^probe with probe counting
    /// from 1, i.e. 2s, 4s, 8s, 16s, 32s, 64s at base 1s.
    public static func seedReprobeDelayMs(attempt: Int) -> Int64 {
        seedReprobeBaseBackoffMs << Int64(max(0, attempt) + 1)
    }

    public enum SupervisorAction: Equatable {
        /// Drop stale caps and re-probe the seed after the delay.
        case reprobeSeed(delayMs: Int64)
        /// Seed still gone: disconnect so auto-relogin (426)
        /// mints fresh caps at the last location.
        case disconnectForAutoRelogin
        /// ExtEnvironment gone: forget it once, stay connected.
        case forgetExtEnvironment
        /// Already forgotten / nothing to do; stay connected.
        case ignore
    }

    /// Per-session supervisor state (macOS: one per window).
    public struct Supervisor: Equatable {
        public private(set) var capURLs: [String: String] = [:]
        public private(set) var extEnvironmentForgotten = false
        public private(set) var seedReprobesUsed = 0
        public init() {}

        public mutating func installCaps(_ caps: [String: String]) {
            capURLs = caps
            extEnvironmentForgotten = false
            seedReprobesUsed = 0
        }

        /// Handle a typed gone error. Seed: drop ALL stale cap
        /// URLs first (they belong to the dead caps set), then
        /// bounded doubling re-probes, then disconnect for
        /// auto-relogin. ExtEnvironment: forget once, remove
        /// only its URL, never disconnect; repeats are ignored
        /// (reported once). Other caps: drop just that URL.
        public mutating func onGone(_ gone: MacCapabilityGoneException430) -> SupervisorAction {
            switch gone.kind {
            case .seed:
                capURLs.removeAll()
                if seedReprobesUsed < MacCapabilityGone430.maxSeedReprobes {
                    let delay = MacCapabilityGone430.seedReprobeDelayMs(attempt: seedReprobesUsed)
                    seedReprobesUsed += 1
                    return .reprobeSeed(delayMs: delay)
                }
                return .disconnectForAutoRelogin
            case .extEnvironment:
                if extEnvironmentForgotten { return .ignore }
                extEnvironmentForgotten = true
                capURLs.removeValue(forKey: "ExtEnvironment")
                return .forgetExtEnvironment
            case .other(let name):
                capURLs.removeValue(forKey: name)
                return .ignore
            }
        }

        /// A successful seed re-probe installs fresh caps and
        /// resets the re-probe budget.
        public mutating func onSeedReprobeSucceeded(_ caps: [String: String]) {
            installCaps(caps)
        }

        /// Teardown clears every cap URL (and the forgotten
        /// flag / re-probe budget) so no stale caps survive
        /// into the next login.
        public mutating func teardown() {
            capURLs.removeAll()
            extEnvironmentForgotten = false
            seedReprobesUsed = 0
        }
    }
}

/// Pinned cycle-430 vectors (Android 4fb59a32; not executed —
/// no Xcode/swiftc on this VM, Apple proof pending).
public enum MacCapabilityGone430TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        typealias G = MacCapabilityGone430

        check("classify404", G.classify(kind: .seed, httpStatus: 404) != nil)
        check("classify410", G.classify(kind: .extEnvironment, httpStatus: 410) != nil)
        check("classify500NotGone", G.classify(kind: .seed, httpStatus: 500) == nil)
        check("classify200NotGone", G.classify(kind: .seed, httpStatus: 200) == nil)
        check("permanentFailure", !G.isRetryable && G.maxAttempts == 1 && !G.filesBugReport)
        check("telemetrySeed", G.classify(kind: .seed, httpStatus: 404)
              .map(G.telemetryCode) == "CAPS_FETCH_GONE")
        check("telemetryExtEnv", G.classify(kind: .extEnvironment, httpStatus: 410)
              .map(G.telemetryCode) == "ENV_FETCH_GONE")
        check("telemetryOther", G.classify(kind: .other(name: "ChatSessionRequest"),
              httpStatus: 404).map(G.telemetryCode) == "ChatSessionRequest_GONE")
        check("backoffDoubling", G.seedReprobeDelayMs(attempt: 0) == 2_000
              && G.seedReprobeDelayMs(attempt: 1) == 4_000
              && G.seedReprobeDelayMs(attempt: 5) == 64_000
              && G.maxSeedReprobes == 6)

        var sup = G.Supervisor()
        sup.installCaps(["seed": "https://seed", "ExtEnvironment": "https://env",
                         "ChatSessionRequest": "https://chat"])
        let seedGone = G.classify(kind: .seed, httpStatus: 404)!
        check("seedDropsStaleCaps", sup.onGone(seedGone) == .reprobeSeed(delayMs: 2_000)
              && sup.capURLs.isEmpty)
        check("seedReprobeDoubling", sup.onGone(seedGone) == .reprobeSeed(delayMs: 4_000)
              && sup.onGone(seedGone) == .reprobeSeed(delayMs: 8_000)
              && sup.onGone(seedGone) == .reprobeSeed(delayMs: 16_000)
              && sup.onGone(seedGone) == .reprobeSeed(delayMs: 32_000)
              && sup.onGone(seedGone) == .reprobeSeed(delayMs: 64_000))
        check("seedStillGoneDisconnects", sup.onGone(seedGone) == .disconnectForAutoRelogin)
        sup.onSeedReprobeSucceeded(["seed": "https://seed2"])
        check("reprobeSuccessResets", sup.capURLs == ["seed": "https://seed2"]
              && sup.seedReprobesUsed == 0
              && sup.onGone(seedGone) == .reprobeSeed(delayMs: 2_000))

        var env = G.Supervisor()
        env.installCaps(["seed": "https://seed", "ExtEnvironment": "https://env"])
        let envGone = G.classify(kind: .extEnvironment, httpStatus: 410)!
        check("extEnvForgottenOnce", env.onGone(envGone) == .forgetExtEnvironment
              && env.capURLs == ["seed": "https://seed"])
        check("extEnvRepeatIgnoredNeverDisconnects", env.onGone(envGone) == .ignore
              && env.capURLs == ["seed": "https://seed"])

        var other = G.Supervisor()
        other.installCaps(["seed": "https://seed", "ChatSessionRequest": "https://chat"])
        check("otherDropsOnlyItself", other.onGone(
              G.classify(kind: .other(name: "ChatSessionRequest"), httpStatus: 404)!) == .ignore
              && other.capURLs == ["seed": "https://seed"])

        env.teardown()
        check("teardownClearsCaps", env.capURLs.isEmpty && !env.extEnvironmentForgotten
              && env.seedReprobesUsed == 0)
        return failures
    }
}

// MARK: - Consumed-seed / 4xx fail-fast / UDP rebind escalation — Android PR87 d51a1c19 (cycle 431)
//
// Exact Android semantics (merge d51a1c1951203e99bb7db9a1a4cc79b89e9739df,
// 9 files +737/-101, read via PAT gh.py GH_LIMIT=1000000). Supersedes the
// cycle-424 handover enqueue (TRANSPORT_REBIND retry, CONNECTED-or-
// RECONNECTING) and circuitTimeoutRetry.maxRetries=3 where they conflict;
// cycle-430 capability-gone probe loop still governs a never-consumed seed.
// macOS translation: per-session-window state, NWPathMonitor generation
// feed, menu-bar reconnecting status, notices in that session's window,
// no modal/alert-sound/bug-report storm. Contract/policy only — live
// caps/circuit/voice wiring stays base-verb-gated (U-67); no live
// re-POST, probe, or rebind is faked here. UNVERIFIED-ON-APPLE.

public struct MacHttpStatusException431: Error, Equatable {
    public let status: Int
    public let message: String
    public init(status: Int, message: String) { self.status = status; self.message = message }
    /// 4xx will not succeed on blind retry, excluding 408 and 429.
    public var isPermanentClientError: Bool {
        (400...499).contains(status) && status != 408 && status != 429
    }
}

public enum MacNetHandover431 {
    public static let seedFetchTimeoutMs = 30_000
    public static let featuresFetchTimeoutMs = 30_000
    public static let seedContentType = "application/llsd+xml"
    /// Caps.WANTED gains "SimulatorFeatures" (appended last in PR87).
    public static let wantedCapsAddition = "SimulatorFeatures"
    public static let circuitTimeoutMaxRetries = 2   // was 3 pre-PR87
    public static let retryMaxRetriesCap = 3         // enqueueRetry min(max,3)
    public static let autoReconnectAttempts = 10     // ViewerHost repeat(10)
    public static let circuitRequestErrorText = "The simulator did not answer the circuit request"
    public static let eventQueueGoneErrorText = "The event queue is gone (HTTP 404)"
    public static let capsExpiredDisconnectText =
        "The region's capabilities expired and could not be restored"
    public static let handoverEscalatedCode = "HANDOVER_RECONNECT_ESCALATED"

    // MARK: ErrorRecoveryManager fail-fast
    public enum FailureKind431: Equatable {
        case permanentFailure, httpStatus(Int), other, cancellation
    }
    /// isNonRetryable walks the whole cause chain.
    public static func isNonRetryable(chain: [FailureKind431]) -> Bool {
        chain.contains { kind in
            switch kind {
            case .permanentFailure: return true
            case .httpStatus(let s):
                return MacHttpStatusException431(status: s, message: "").isPermanentClientError
            case .other, .cancellation: return false
            }
        }
    }
    public struct RetryTask431: Equatable {
        public var code: String
        public var maxRetries: Int
        public var reportErrorOnFailure: Bool
        public init(code: String, maxRetries: Int = 3, reportErrorOnFailure: Bool = true) {
            self.code = code
            self.maxRetries = min(maxRetries, MacNetHandover431.retryMaxRetriesCap)
            self.reportErrorOnFailure = reportErrorOnFailure
        }
    }
    public enum RetryOutcome431: Equatable {
        /// Non-retryable: stop at once, "<code>_GONE" telemetry,
        /// no activeError (hence no bug report), no _EXHAUSTED.
        case failFastGone(telemetryCode: String)
        /// Exhausted: "<code>_EXHAUSTED" always; activeError
        /// only when reportErrorOnFailure is true.
        case exhausted(telemetryCode: String, raisesActiveError: Bool)
        case retry
    }
    public static func retryOutcome(task: RetryTask431, chain: [FailureKind431],
                                    attemptsUsed: Int) -> RetryOutcome431 {
        if isNonRetryable(chain: chain) { return .failFastGone(telemetryCode: task.code + "_GONE") }
        if attemptsUsed >= task.maxRetries {
            return .exhausted(telemetryCode: task.code + "_EXHAUSTED",
                              raisesActiveError: task.reportErrorOnFailure)
        }
        return .retry
    }
    /// Silent (reportErrorOnFailure=false) retry sites in PR87.
    public static let silentRetryCodes = ["ENV_FETCH", "EVENT_QUEUE_RECOVERY", "CIRCUIT_TIMEOUT"]

    // MARK: Seed fetch (Caps.fetchWithFeatures)
    public enum SeedFetch431: Equatable {
        case capabilityGone(status: Int)          // 404/410 only
        case httpStatusError(status: Int)         // any other !ok
        case parsed(caps: [String: String], hasInlineFeatures: Bool)
        case empty                                // unparseable map: SeedResult(empty, nil)
    }
    public static func seedFetch(status: Int, stringCaps: [String: String]?,
                                 hasInlineFeatures: Bool) -> SeedFetch431 {
        if status == 404 || status == 410 { return .capabilityGone(status: status) }
        guard (200...299).contains(status) else { return .httpStatusError(status: status) }
        guard let stringCaps else { return .empty }
        return .parsed(caps: stringCaps, hasInlineFeatures: hasInlineFeatures)
    }

    // MARK: Voice SimulatorFeatures source (never re-POST a consumed seed)
    public enum VoiceFeaturesSource431: Equatable {
        case none            // blank seed, no prefetched, blank cap URL
        case prefetched      // inline in the seed response
        case capUrlGet       // GET resolved SimulatorFeatures cap (30 s)
        case seedAlreadyFetchedNil  // consumed seed: features stay nil
        case seedPost        // legacy path, seed not yet fetched
    }
    public static func voiceFeaturesSource(seedBlank: Bool, hasPrefetched: Bool,
                                           featuresCapUrlBlank: Bool,
                                           seedAlreadyFetched: Bool) -> VoiceFeaturesSource431 {
        if seedBlank && !hasPrefetched && featuresCapUrlBlank { return .none }
        if hasPrefetched { return .prefetched }
        if !featuresCapUrlBlank { return .capUrlGet }
        if seedAlreadyFetched { return .seedAlreadyFetchedNil }
        return .seedPost
    }
    /// simulatorFeaturesFromCapUrl: !ok or unparseable -> nil;
    /// nested "SimulatorFeatures" map wins, else the root map.
    /// Cancellation always rethrows (never swallowed to nil).
    public static func capUrlFeatures(ok: Bool, parseable: Bool,
                                      hasNestedFeatures: Bool) -> String? {
        guard ok, parseable else { return nil }
        return hasNestedFeatures ? "SimulatorFeatures" : "root"
    }

    // MARK: Session seed/rebind state
    public struct SessionState431: Equatable {
        public var seedCapabilityConsumed = false
        public var lastRebindStartedAt: Int64 = 0
        public var handoverInProgress = false
        public init() {}
        /// New circuit installed: both markers reset.
        public mutating func onNewCircuit() {
            lastRebindStartedAt = 0; seedCapabilityConsumed = false
        }
        /// Teardown: both markers reset (caps cleared per cycle 430).
        public mutating func onTeardown() { onNewCircuit() }
        /// startCaps for a new region (!preserve && !reuse) resets
        /// consumed; preserve/reuse paths keep it.
        public mutating func onStartCaps(preserveEnvironment: Bool, reuseExistingCaps: Bool) {
            if !preserveEnvironment && !reuseExistingCaps { seedCapabilityConsumed = false }
        }
        /// Set only after a successful seed fetchWithFeatures.
        public mutating func onSeedFetchSucceeded() { seedCapabilityConsumed = true }
    }

    // MARK: rebindActiveTransport caps decision
    public enum RebindCaps431: Equatable {
        case keepExistingCaps                     // EQ supervisor still running
        case restartEventQueueReusingCaps         // reuseExistingCaps=true
        case fetchSeedPreservingEnvironment       // seed unconsumed, no caps job
        case doNothing                            // consumed seed: never re-POST
    }
    public static func rebindCaps(existingCaps: [String: String], capsJobActive: Bool,
                                  seedBlank: Bool, seedConsumed: Bool) -> RebindCaps431 {
        if !existingCaps.isEmpty {
            return (!capsJobActive && existingCaps["EventQueueGet"] != nil)
                ? .restartEventQueueReusingCaps : .keepExistingCaps
        }
        if !seedBlank && !seedConsumed && !capsJobActive {
            return .fetchSeedPreservingEnvironment
        }
        return .doNothing
    }
    /// lastRebindStartedAt stamps only after root.rebind() succeeds,
    /// in CONNECTED or RECONNECTING with a root circuit.
    public static func stampsRebind(state: MacConnectionState424, hasRootCircuit: Bool,
                                    rootRebindSucceeds: Bool) -> Bool {
        (state == .connected || state == .reconnecting) && hasRootCircuit && rootRebindSucceeds
    }
    /// UseCircuitCode-lost notice: suppressed while RECONNECTING,
    /// after any rebind stamp, or during teleport retry.
    public static func emitsCircuitRequestError(isUseCircuitCode: Bool,
                                                teleportRetryPending: Bool,
                                                state: MacConnectionState424,
                                                lastRebindStartedAt: Int64) -> Bool {
        isUseCircuitCode && !teleportRetryPending
            && state != .reconnecting && lastRebindStartedAt == 0
    }

    // MARK: probeOrReconnectAfterHandover
    public enum HandoverProbe431: Equatable {
        case alreadyInProgress        // CAS guard: second caller returns
        case notConnected             // only CONNECTED enters
        case noCircuit
        case rebindFailed             // first rebind false: return, stay CONNECTED
        case recoveredOnFirstProbe    // packet newer than watermark, or state left CONNECTED
        case recoveredOnSecondProbe   // -> CONNECTED + clearActiveError
        case escalateDisconnect       // telemetry + Disconnected + teardown
        case alreadyTornDown          // DISCONNECTED/LOGGING_OUT: no escalate
    }
    /// Two probes of reconnectProbeMs (3_000, cycle 424) polling
    /// every 50 ms; RECONNECTING entered only between them.
    public static func handoverProbe(alreadyInProgress: Bool,
                                     state: MacConnectionState424, hasCircuit: Bool,
                                     firstRebindSucceeds: Bool, firstProbeRecovered: Bool,
                                     secondRebindSucceeds: Bool, secondProbeRecovered: Bool,
                                     finalState: MacConnectionState424) -> HandoverProbe431 {
        if alreadyInProgress { return .alreadyInProgress }
        guard state == .connected else { return .notConnected }
        guard hasCircuit else { return .noCircuit }
        guard firstRebindSucceeds else { return .rebindFailed }
        if firstProbeRecovered { return .recoveredOnFirstProbe }
        if secondRebindSucceeds && secondProbeRecovered { return .recoveredOnSecondProbe }
        if finalState == .disconnected || finalState == .loggingOut { return .alreadyTornDown }
        return .escalateDisconnect
    }

    // MARK: startCaps reuse / EventQueue-gone / generic failure
    /// Reused caps skip every fresh-fetch side effect (publish,
    /// ObjectMedia dirty, gestures, voice, ExtEnvironment); only
    /// the EventQueue supervisor restarts on the existing URL.
    /// startCaps returns early only when seed blank AND no reuse caps.
    public static func startCapsEarlyReturn(seedBlank: Bool, reuseCaps: [String: String]?) -> Bool {
        seedBlank && (reuseCaps?.isEmpty ?? true)
    }
    public enum EventQueueGone431: Equatable {
        case giveUpErrorNotice        // goneRefreshes >= 4, or seed blank
        case recoverReusingCaps       // consumed + EventQueueGet present
        case recoverFetchingSeed      // unconsumed: fetch, then reuse-restart
        case recoverSeedGoneToSupervisor  // fetch 404/410: preserve-restart probes
    }
    public static func eventQueueGone(goneRefreshesAfterIncrement: Int, seedBlank: Bool,
                                      seedConsumed: Bool, hasEventQueueGet: Bool,
                                      seedFetchGone: Bool) -> EventQueueGone431 {
        if goneRefreshesAfterIncrement >= MacNetworkRecovery424.maxCapRefreshes || seedBlank {
            return .giveUpErrorNotice
        }
        if seedConsumed && hasEventQueueGet { return .recoverReusingCaps }
        return seedFetchGone ? .recoverSeedGoneToSupervisor : .recoverFetchingSeed
    }
    public enum SeedGone431: Equatable {
        case ignoreStaleOrDead        // seed superseded, or DISCONNECTED/LOGGING_OUT
        case escalateExpiredDisconnect  // EQ gone before + consumed seed gone
        case escalateExpiredErrorOnly   // same, but no recovery manager
        case cycle430ProbeLoop          // never-consumed seed: 6 probes, 7th disconnects
    }
    public static func seedGone(seedStillCurrent: Bool, state: MacConnectionState424,
                                goneRefreshes: Int, seedConsumed: Bool,
                                hasRecoveryManager: Bool) -> SeedGone431 {
        guard seedStillCurrent, state != .disconnected, state != .loggingOut else {
            return .ignoreStaleOrDead
        }
        if goneRefreshes > 0 && seedConsumed {
            return hasRecoveryManager ? .escalateExpiredDisconnect : .escalateExpiredErrorOnly
        }
        return .cycle430ProbeLoop
    }
    public enum SeedGenericFailure431: Equatable {
        case failFastGoneTelemetry    // non-retryable: CAPS_FETCH_GONE, return
        case enqueueCapsFetchRetry    // manager present, seed unconsumed, live
        case noRetry                  // consumed seed is never re-POSTed
    }
    public static func seedGenericFailure(chain: [FailureKind431], hasRecoveryManager: Bool,
                                          seedConsumed: Bool,
                                          state: MacConnectionState424) -> SeedGenericFailure431 {
        if isNonRetryable(chain: chain) { return .failFastGoneTelemetry }
        let live = state != .disconnected && state != .loggingOut
        return (hasRecoveryManager && !seedConsumed && live) ? .enqueueCapsFetchRetry : .noRetry
    }

    // MARK: ExtEnvironment permanent 4xx (extends cycle 430)
    public enum EnvFetch431: Equatable {
        case forgetAndKeepEnvironment  // 404/410 or permanent 4xx: ENV_FETCH_GONE
        case enqueueSilentRetry        // transient: ENV_FETCH, reportError=false
    }
    public static func envFetch(chain: [FailureKind431]) -> EnvFetch431 {
        isNonRetryable(chain: chain) ? .forgetAndKeepEnvironment : .enqueueSilentRetry
    }

    // MARK: ViewerHost (shell) decisions
    /// Handover generation bump: probe only from CONNECTED
    /// (RECONNECTING no longer re-enters), online, gen increased.
    public static func hostHandover(genIncreased: Bool, isOnline: Bool,
                                    state: MacConnectionState424) -> Bool {
        genIncreased && isOnline && state == .connected
    }
    /// Exact circuit text while RECONNECTING = breadcrumb only
    /// (no alert sound, no bug report); anything else alerts.
    public static func suppressHandoverCircuitNoise(state: MacConnectionState424,
                                                    noticeText: String) -> Bool {
        state == .reconnecting && noticeText == circuitRequestErrorText
    }
    /// activeError is breadcrumb-only when offline or code is
    /// CIRCUIT_TIMEOUT / TRANSPORT_REBIND; else NETWORK_ERROR capture.
    public static func activeErrorIsBreadcrumb(isOnline: Bool, code: String) -> Bool {
        !isOnline || code == "CIRCUIT_TIMEOUT" || code == "TRANSPORT_REBIND"
    }
    /// Auto-reconnect waits for connectivity (first online) before
    /// an attempt, then re-checks wants/auto/connected.
    public static func autoReconnectWaitsForNetwork(isOnline: Bool) -> Bool { !isOnline }
}

/// Pinned cycle-431 vectors (Android PR87 d51a1c19; not executed —
/// no Xcode/swiftc on this VM, Apple proof pending).
public enum MacNetHandover431TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        typealias H = MacNetHandover431

        check("permanent4xx", [400, 401, 403, 404, 410, 499].allSatisfy {
            MacHttpStatusException431(status: $0, message: "").isPermanentClientError })
        check("transient408_429_5xx", [408, 429, 500, 503].allSatisfy {
            !MacHttpStatusException431(status: $0, message: "").isPermanentClientError })
        check("nonRetryableChain", H.isNonRetryable(chain: [.other, .httpStatus(404)])
              && H.isNonRetryable(chain: [.permanentFailure])
              && !H.isNonRetryable(chain: [.httpStatus(429), .other]))
        let capsTask = H.RetryTask431(code: "CAPS_FETCH", maxRetries: 3)
        check("failFast404", H.retryOutcome(task: capsTask, chain: [.httpStatus(404)],
              attemptsUsed: 1) == .failFastGone(telemetryCode: "CAPS_FETCH_GONE"))
        check("transientRetries", H.retryOutcome(task: capsTask, chain: [.httpStatus(503)],
              attemptsUsed: 1) == .retry)
        let silent = H.RetryTask431(code: "CIRCUIT_TIMEOUT", maxRetries: H.circuitTimeoutMaxRetries,
                                    reportErrorOnFailure: false)
        check("silentExhaustion", silent.maxRetries == 2
              && H.retryOutcome(task: silent, chain: [.other], attemptsUsed: 2)
                 == .exhausted(telemetryCode: "CIRCUIT_TIMEOUT_EXHAUSTED", raisesActiveError: false))
        check("loudExhaustion", H.retryOutcome(task: capsTask, chain: [.other], attemptsUsed: 3)
              == .exhausted(telemetryCode: "CAPS_FETCH_EXHAUSTED", raisesActiveError: true))
        check("retryCap", H.RetryTask431(code: "X", maxRetries: 9).maxRetries == 3)

        check("seedGone404", H.seedFetch(status: 404, stringCaps: nil, hasInlineFeatures: false)
              == .capabilityGone(status: 404))
        check("seedHttp403", H.seedFetch(status: 403, stringCaps: nil, hasInlineFeatures: false)
              == .httpStatusError(status: 403))
        check("seedParsedInline", H.seedFetch(status: 200, stringCaps: ["EventQueueGet": "u"],
              hasInlineFeatures: true)
              == .parsed(caps: ["EventQueueGet": "u"], hasInlineFeatures: true))
        check("seedEmptyOnUnparseable", H.seedFetch(status: 200, stringCaps: nil,
              hasInlineFeatures: false) == .empty)

        check("voicePrefetchedWins", H.voiceFeaturesSource(seedBlank: false, hasPrefetched: true,
              featuresCapUrlBlank: false, seedAlreadyFetched: true) == .prefetched)
        check("voiceCapUrlGet", H.voiceFeaturesSource(seedBlank: true, hasPrefetched: false,
              featuresCapUrlBlank: false, seedAlreadyFetched: true) == .capUrlGet)
        check("voiceConsumedNil", H.voiceFeaturesSource(seedBlank: false, hasPrefetched: false,
              featuresCapUrlBlank: true, seedAlreadyFetched: true) == .seedAlreadyFetchedNil)
        check("voiceNone", H.voiceFeaturesSource(seedBlank: true, hasPrefetched: false,
              featuresCapUrlBlank: true, seedAlreadyFetched: false) == .none)
        check("capUrlFeatures", H.capUrlFeatures(ok: true, parseable: true, hasNestedFeatures: true)
              == "SimulatorFeatures"
              && H.capUrlFeatures(ok: false, parseable: true, hasNestedFeatures: true) == nil
              && H.capUrlFeatures(ok: true, parseable: false, hasNestedFeatures: false) == nil)

        var st = H.SessionState431()
        st.onSeedFetchSucceeded(); st.lastRebindStartedAt = 99
        st.onStartCaps(preserveEnvironment: true, reuseExistingCaps: false)
        check("preserveKeepsConsumed", st.seedCapabilityConsumed)
        st.onStartCaps(preserveEnvironment: false, reuseExistingCaps: false)
        check("newRegionResetsConsumed", !st.seedCapabilityConsumed)
        st.onSeedFetchSucceeded(); st.onTeardown()
        check("teardownResets", !st.seedCapabilityConsumed && st.lastRebindStartedAt == 0)

        check("rebindKeepCaps", H.rebindCaps(existingCaps: ["EventQueueGet": "u"],
              capsJobActive: true, seedBlank: false, seedConsumed: true) == .keepExistingCaps)
        check("rebindRestartEQReuse", H.rebindCaps(existingCaps: ["EventQueueGet": "u"],
              capsJobActive: false, seedBlank: false, seedConsumed: true)
              == .restartEventQueueReusingCaps)
        check("rebindFetchUnconsumed", H.rebindCaps(existingCaps: [:], capsJobActive: false,
              seedBlank: false, seedConsumed: false) == .fetchSeedPreservingEnvironment)
        check("rebindNeverRepostConsumed", H.rebindCaps(existingCaps: [:], capsJobActive: false,
              seedBlank: false, seedConsumed: true) == .doNothing)
        check("circuitNoticeSuppressed", !H.emitsCircuitRequestError(isUseCircuitCode: true,
              teleportRetryPending: false, state: .reconnecting, lastRebindStartedAt: 0)
              && !H.emitsCircuitRequestError(isUseCircuitCode: true, teleportRetryPending: false,
              state: .connected, lastRebindStartedAt: 5)
              && H.emitsCircuitRequestError(isUseCircuitCode: true, teleportRetryPending: false,
              state: .connected, lastRebindStartedAt: 0))

        check("probeEscalates", H.handoverProbe(alreadyInProgress: false, state: .connected,
              hasCircuit: true, firstRebindSucceeds: true, firstProbeRecovered: false,
              secondRebindSucceeds: true, secondProbeRecovered: false,
              finalState: .reconnecting) == .escalateDisconnect)
        check("probeRecoversSecond", H.handoverProbe(alreadyInProgress: false, state: .connected,
              hasCircuit: true, firstRebindSucceeds: true, firstProbeRecovered: false,
              secondRebindSucceeds: true, secondProbeRecovered: true,
              finalState: .reconnecting) == .recoveredOnSecondProbe)
        check("probeGuard", H.handoverProbe(alreadyInProgress: true, state: .connected,
              hasCircuit: true, firstRebindSucceeds: true, firstProbeRecovered: false,
              secondRebindSucceeds: false, secondProbeRecovered: false,
              finalState: .connected) == .alreadyInProgress)
        check("probeOnlyConnected", H.handoverProbe(alreadyInProgress: false, state: .reconnecting,
              hasCircuit: true, firstRebindSucceeds: true, firstProbeRecovered: false,
              secondRebindSucceeds: false, secondProbeRecovered: false,
              finalState: .reconnecting) == .notConnected)

        check("eqGoneReuse", H.eventQueueGone(goneRefreshesAfterIncrement: 1, seedBlank: false,
              seedConsumed: true, hasEventQueueGet: true, seedFetchGone: false)
              == .recoverReusingCaps)
        check("eqGoneCap", H.eventQueueGone(goneRefreshesAfterIncrement: 4, seedBlank: false,
              seedConsumed: true, hasEventQueueGet: true, seedFetchGone: false)
              == .giveUpErrorNotice)
        check("eqGoneBlankSeed", H.eventQueueGone(goneRefreshesAfterIncrement: 1, seedBlank: true,
              seedConsumed: false, hasEventQueueGet: false, seedFetchGone: false)
              == .giveUpErrorNotice)
        check("seedGoneExpired", H.seedGone(seedStillCurrent: true, state: .connected,
              goneRefreshes: 1, seedConsumed: true, hasRecoveryManager: true)
              == .escalateExpiredDisconnect)
        check("seedGoneProbeLoop", H.seedGone(seedStillCurrent: true, state: .connected,
              goneRefreshes: 0, seedConsumed: false, hasRecoveryManager: true)
              == .cycle430ProbeLoop)
        check("seedGenericNoRepost", H.seedGenericFailure(chain: [.other],
              hasRecoveryManager: true, seedConsumed: true, state: .connected) == .noRetry)
        check("envPermanentForget", H.envFetch(chain: [.httpStatus(404)])
              == .forgetAndKeepEnvironment
              && H.envFetch(chain: [.httpStatus(503)]) == .enqueueSilentRetry)

        check("hostHandoverConnectedOnly", H.hostHandover(genIncreased: true, isOnline: true,
              state: .connected)
              && !H.hostHandover(genIncreased: true, isOnline: true, state: .reconnecting))
        check("suppressCircuitNoise", H.suppressHandoverCircuitNoise(state: .reconnecting,
              noticeText: H.circuitRequestErrorText)
              && !H.suppressHandoverCircuitNoise(state: .connected,
              noticeText: H.circuitRequestErrorText))
        check("activeErrorBreadcrumb", H.activeErrorIsBreadcrumb(isOnline: true, code: "CIRCUIT_TIMEOUT")
              && H.activeErrorIsBreadcrumb(isOnline: false, code: "CAPS_FETCH")
              && !H.activeErrorIsBreadcrumb(isOnline: true, code: "CAPS_FETCH"))
        return failures
    }
}


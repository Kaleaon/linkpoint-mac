import Foundation

// MARK: - Monotonic circuit pings + AgentPause lifecycle (481)
//
// Android PR #233 "feat(net): monotonic circuit pings with
// AgentPause background lifecycle" (merge
// 164de5e84c78736d0624bc073993885ecad51ae3, head
// 203e0da701bb3c1ee709469abb50d9e06d312171; files read via
// PAT gh.py: ViewerSession.kt, Circuit.kt, Wire.kt,
// ViewerHost.kt, MonotonicCircuitAndPauseTest.kt, plus
// ForegroundLifecycleWiringTest.kt in the PR file list).
//
// What Android changed:
//  * Circuit/ViewerSession deadlines moved off the wall
//    clock onto an injected monotonic clock (host supplies
//    SystemClock.elapsedRealtime; core default nanoTime).
//    Wall-clock jumps no longer fire resends, ping
//    timeouts, teleport/arrival waits, or the watchdog.
//  * Active keepalive: after 10 s of inbound silence
//    (pingSilenceMs = 2 x 5 s pingIntervalMs) send
//    StartPingCheck (High 1) carrying ping id + oldest
//    unacked sequence; repeat every 5 s (pingTimeoutMs
//    defaults to the interval); after 3 unanswered probes
//    the next 5 s tick (silence +25 s) marks the circuit
//    timed out and emits once. Any valid inbound packet
//    resets anchor + unanswered count; rebind/start reset
//    the same state. ViewerSession's watchdog disconnects
//    immediately on that signal, ahead of the 60 s passive
//    silence timeout (strictly greater-than).
//  * Background lifecycle: setForeground(false) while
//    CONNECTED arms a 10 s debounce; still backgrounded at
//    the deadline sends ONE reliable AgentPause (Low 78)
//    and slows idle AgentUpdate 1 s -> 2 s. Returning
//    cancels a pending timer; if paused, sends reliable
//    AgentResume (Low 79) + an immediate AgentUpdate and
//    restores 1 s idle. Pause/resume share one serial
//    counter, incremented per send. New circuit / arrival
//    / rebind reset pause state and re-arm the debounce
//    if still backgrounded.
//
// macOS translation, desktop parameters only (never an
// iOS scenePhase copy): a Mac app is multi-window and
// stays alive hidden, occluded, minimized, or menu-bar
// only, and the machine sleeps. So "foreground" here is
// NOT NSApplication.isActive — an inactive Linkpoint
// window visible on a second display is still being
// watched, and pausing it would freeze a visible world.
// The pause candidate is: app hidden (Cmd-H), OR every
// window occluded/minimized/closed (menu-bar only).
// didBecomeActive/didResignActive alone never pause.
// Sleep/wake is its own axis: the monotonic source is
// ContinuousClock / mach_absolute_time (includes sleep;
// never Date), so a long sleep must not masquerade as
// 8 hours of circuit silence on wake — see wake handling
// below. Transport (UDP circuit, AgentUpdate sender,
// NSApplication/NSWorkspace observers) is base/host
// owned; this file is the pure shell policy it satisfies.
//
// Defects / sharp edges in the Android delta, noted:
//  * ANY valid inbound packet resets the unanswered
//    count, and a CompletePingCheck with a stale/wrong
//    ping id also clears awaiting/unanswered (the
//    receive loop resets unconditionally). Kept for
//    packet receipt (that is the silence contract);
//    pinned in vectors so a host does not read a stale
//    pong as proof the outstanding probe was answered —
//    RTT is recorded only for a matching id.
//  * Ping ids are a wrapping u8 (increment, then & 0xFF:
//    1...255, 0, 1...), so id reuse after 256 probes is
//    expected; matching is only against the one
//    outstanding probe.
//  * Paused + autopilot/stand/sit latch still sends
//    AgentUpdate at the 100 ms active cadence (active
//    overrides the paused idle interval). Pinned, not
//    silently "fixed": movement while hidden is a host
//    decision, the cadence table is Android's.
//  * Foreground return while disconnected clears the
//    paused flag without sending AgentResume (no live
//    circuit to resume). Pinned below.

enum MacMonotonicCircuitPausePolicy {
    // Circuit keepalive (Circuit.kt defaults).
    static let pingIntervalMs: Int64 = 5_000
    static let pingSilenceMs: Int64 = 10_000 // 2 x interval
    static let pingTimeoutMs: Int64 = 5_000 // = interval
    static let maxUnansweredPings = 3
    static let resendIntervalMs: Int64 = 1_000
    static let ackIntervalMs: Int64 = 200

    // Session watchdog + AgentUpdate cadence
    // (ViewerSession.kt defaults).
    static let silenceTimeoutMs: Int64 = 60_000
    static let watchdogIntervalMs: Int64 = 5_000
    static let backgroundPauseDelayMs: Int64 = 10_000
    static let agentUpdateActiveMs: Int64 = 100
    static let agentUpdateIdleMs: Int64 = 1_000
    static let agentUpdatePausedMs: Int64 = 2_000

    // Wire ids (Wire.kt / message_template.msg). High is
    // one byte; Low is 0xFFFF + two bytes.
    static let startPingCheckId: UInt32 = 1 // High 1
    static let completePingCheckId: UInt32 = 2 // High 2
    static let agentUpdateId: UInt32 = 4 // High 4
    static let agentPauseId: UInt32 = 0xFFFF_004E // Low 78
    static let agentResumeId: UInt32 = 0xFFFF_004F // Low 79
    static let reliableFlag: UInt8 = 0x40

    /// The only clock a host may feed this policy.
    /// ContinuousClock/mach_absolute_time is monotonic and
    /// includes sleep; Date/wall clock is forbidden for
    /// every deadline here (the PR #233 point).
    static let monotonicClockSource =
        "ContinuousClock (mach_absolute_time, includes sleep)"

    // MARK: Wire bodies

    /// AgentPause/AgentResume body: AgentData block of
    /// AgentID + SessionID + SerialNum (u32 LE), sent
    /// reliable. UUID bytes are network order, matching
    /// the Kotlin WireWriter uuid().
    static func pauseResumeBody(agentId: UUID,
                                sessionId: UUID,
                                serial: UInt32) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(36)
        withUnsafeBytes(of: agentId.uuid) { out += $0 }
        withUnsafeBytes(of: sessionId.uuid) { out += $0 }
        out.append(UInt8(serial & 0xFF))
        out.append(UInt8((serial >> 8) & 0xFF))
        out.append(UInt8((serial >> 16) & 0xFF))
        out.append(UInt8((serial >> 24) & 0xFF))
        return out
    }

    /// StartPingCheck body: PingID u8 + OldestUnacked u32
    /// LE (0 when nothing reliable is outstanding).
    static func startPingCheckBody(pingId: UInt8,
                                   oldestUnacked: UInt32)
        -> [UInt8] {
        [pingId,
         UInt8(oldestUnacked & 0xFF),
         UInt8((oldestUnacked >> 8) & 0xFF),
         UInt8((oldestUnacked >> 16) & 0xFF),
         UInt8((oldestUnacked >> 24) & 0xFF)]
    }

    /// CompletePingCheck body: the echoed PingID u8. The
    /// shell answers a simulator StartPingCheck with this
    /// (Circuit.handle), it does not wait for policy.
    static func completePingCheckBody(pingId: UInt8)
        -> [UInt8] { [pingId] }

    // MARK: Watchdog verdict

    enum WatchdogVerdict: Equatable {
        case keep
        case disconnectPingTimeout
        case disconnectSilence
    }

    /// ViewerSession.watchdog: while CONNECTED, a circuit
    /// ping timeout disconnects immediately; otherwise
    /// passive silence strictly over 60 s disconnects.
    /// Disconnected sessions never verdict-disconnect.
    static func watchdogVerdict(connected: Bool,
                                pingTimedOut: Bool,
                                nowMs: Int64,
                                lastReceivedMs: Int64)
        -> WatchdogVerdict {
        guard connected else { return .keep }
        if pingTimedOut { return .disconnectPingTimeout }
        if nowMs - lastReceivedMs > silenceTimeoutMs {
            return .disconnectSilence
        }
        return .keep
    }
}

// MARK: - Ping scheduler (Circuit.checkPing)

/// Pure state machine for Circuit's keepalive probing.
/// The host ticks it from its maintenance loop (Android:
/// every ackIntervalMs) with monotonic milliseconds and
/// the oldest unacked reliable sequence; it performs the
/// returned action on the real circuit.
struct MacPingScheduler: Equatable {
    var pingIntervalMs: Int64
    var pingSilenceMs: Int64
    var pingTimeoutMs: Int64
    var maxUnansweredPings: Int

    private(set) var silenceAnchorMs: Int64 = 0
    private(set) var lastPingSentMs: Int64 = 0
    private(set) var unansweredPings = 0
    private(set) var awaitingPong = false
    private(set) var isTimedOut = false
    private(set) var lastPingId: UInt8 = 0
    private(set) var lastPongMs: Int64 = 0
    private(set) var lastRttMs: Int64 = -1
    private var pingIdCounter = 0

    enum Action: Equatable {
        case none
        case sendStartPingCheck(id: UInt8,
                                oldestUnacked: UInt32)
        case timedOut(unanswered: Int)
    }

    /// Defaults mirror Circuit: silence defaults to
    /// 2 x interval, timeout defaults to the interval.
    /// A non-positive interval disables probing entirely.
    init(pingIntervalMs: Int64 =
            MacMonotonicCircuitPausePolicy.pingIntervalMs,
         pingSilenceMs: Int64? = nil,
         pingTimeoutMs: Int64? = nil,
         maxUnansweredPings: Int =
            MacMonotonicCircuitPausePolicy.maxUnansweredPings) {
        self.pingIntervalMs = pingIntervalMs
        self.pingSilenceMs = pingSilenceMs ?? pingIntervalMs * 2
        self.pingTimeoutMs = pingTimeoutMs ?? pingIntervalMs
        self.maxUnansweredPings = maxUnansweredPings
    }

    /// Circuit.start / rebind: fresh anchor, counters and
    /// timeout cleared, probing resumes from silence.
    mutating func start(nowMs: Int64) {
        silenceAnchorMs = nowMs
        lastPingSentMs = 0
        unansweredPings = 0
        awaitingPong = false
        isTimedOut = false
    }

    mutating func rebind(nowMs: Int64) { start(nowMs: nowMs) }

    /// Any valid inbound packet: the silence contract.
    /// Resets anchor, unanswered count, and timeout —
    /// including a packet that is not a pong.
    mutating func packetReceived(nowMs: Int64) {
        silenceAnchorMs = nowMs
        lastPingSentMs = 0
        unansweredPings = 0
        awaitingPong = false
        isTimedOut = false
    }

    /// CompletePingCheck: RTT only for the outstanding
    /// matching id (clamped at 0); lastPong always
    /// stamps. The host also calls packetReceived for
    /// this packet, which is what resets the counters —
    /// a stale id therefore still resets via receipt,
    /// exactly as Android, but earns no RTT.
    mutating func completePingCheck(id: UInt8, nowMs: Int64) {
        lastPongMs = nowMs
        if awaitingPong && id == lastPingId {
            lastRttMs = max(0, nowMs - lastPingSentMs)
        }
    }

    /// One maintenance tick. Probes at anchor+10 s, then
    /// every timeout (5 s); when the count already stands
    /// at maxUnansweredPings and another timeout elapses,
    /// emits timedOut once and stays timed out until a
    /// packet/start/rebind resets it.
    mutating func tick(nowMs: Int64,
                       oldestUnacked: UInt32) -> Action {
        guard pingIntervalMs > 0, !isTimedOut else {
            return .none
        }
        if unansweredPings == 0 {
            guard nowMs - silenceAnchorMs >= pingSilenceMs
            else { return .none }
            unansweredPings = 1
            return sendProbe(nowMs: nowMs,
                             oldestUnacked: oldestUnacked)
        }
        guard nowMs - lastPingSentMs >= pingTimeoutMs
        else { return .none }
        if unansweredPings >= maxUnansweredPings {
            isTimedOut = true
            awaitingPong = false
            return .timedOut(unanswered: unansweredPings)
        }
        unansweredPings += 1
        return sendProbe(nowMs: nowMs,
                         oldestUnacked: oldestUnacked)
    }

    private mutating func sendProbe(nowMs: Int64,
                                    oldestUnacked: UInt32)
        -> Action {
        pingIdCounter += 1
        lastPingId = UInt8(pingIdCounter & 0xFF)
        lastPingSentMs = nowMs
        awaitingPong = true
        return .sendStartPingCheck(id: lastPingId,
                                   oldestUnacked: oldestUnacked)
    }

    /// Wake from system sleep. The monotonic clock kept
    /// counting, but the circuit was frozen with the
    /// machine: re-anchor silence at wake so probing
    /// restarts cleanly instead of instantly timing out.
    /// A sleep at/over the 60 s silence timeout means the
    /// simulator has almost certainly dropped the circuit
    /// — report .longSleep so the host probes/rebinds
    /// rather than trusting the session.
    enum WakeOutcome: Equatable {
        case reanchored
        case longSleep(sleptMs: Int64)
    }

    mutating func wake(nowMs: Int64,
                       sleptMs: Int64) -> WakeOutcome {
        start(nowMs: nowMs)
        if sleptMs >=
            MacMonotonicCircuitPausePolicy.silenceTimeoutMs {
            return .longSleep(sleptMs: sleptMs)
        }
        return .reanchored
    }
}

// MARK: - macOS visibility aggregation

/// What the host observes from AppKit. Deliberately not
/// isActive: see the header. A window counts visible
/// only when its occlusionState contains .visible and it
/// is not minimized; a window on another Space the user
/// is not viewing is occluded by AppKit's definition.
struct MacWindowVisibility: Equatable {
    var appHidden = false
    var visibleWindowCount = 0
    var occludedOrMinimizedWindowCount = 0
    var appActive = false

    /// Watched-by-the-user test for AgentPause purposes.
    /// Menu-bar-only (no windows at all) is not visible.
    var isVisibleForeground: Bool {
        !appHidden && visibleWindowCount > 0
    }
}

/// AppKit signals the host wires, and what each means
/// here. Names are the notification raw values; the host
/// owns the observers (this file stays Foundation-only).
enum MacLifecycleSignal: String, CaseIterable {
    case appDidHide = "NSApplicationDidHideNotification"
    case appDidUnhide = "NSApplicationDidUnhideNotification"
    case appDidBecomeActive =
        "NSApplicationDidBecomeActiveNotification"
    case appDidResignActive =
        "NSApplicationDidResignActiveNotification"
    case windowOcclusionChanged =
        "NSWindowDidChangeOcclusionStateNotification"
    case windowDidMiniaturize =
        "NSWindowDidMiniaturizeNotification"
    case windowDidDeminiaturize =
        "NSWindowDidDeminiaturizeNotification"
    case workspaceWillSleep = "NSWorkspaceWillSleepNotification"
    case workspaceDidWake = "NSWorkspaceDidWakeNotification"
    case screensDidSleep = "NSWorkspaceScreensDidSleepNotification"
    case screensDidWake = "NSWorkspaceScreensDidWakeNotification"

    /// Whether this signal alone can change the pause
    /// candidate. Activation changes cannot: an inactive
    /// but visible window is still watched. Screen sleep
    /// occludes every window, so it flows through the
    /// occlusion recompute, not a direct pause.
    var recomputesVisibility: Bool {
        switch self {
        case .appDidBecomeActive, .appDidResignActive,
             .workspaceWillSleep, .workspaceDidWake:
            return false
        case .appDidHide, .appDidUnhide,
             .windowOcclusionChanged, .windowDidMiniaturize,
             .windowDidDeminiaturize, .screensDidSleep,
             .screensDidWake:
            return true
        }
    }
}

// MARK: - AgentPause lifecycle (ViewerSession.setForeground)

/// Pure debounce/pause/resume state machine. The host
/// feeds visibility recomputes and connection changes
/// with monotonic milliseconds, ticks it (Android polls
/// the deadline in <=100 ms steps), and performs the
/// returned actions on the real circuit.
struct MacAgentPauseLifecycle: Equatable {
    private(set) var connected = false
    private(set) var visibleForeground = true
    private(set) var agentPaused = false
    private(set) var pauseDeadlineMs: Int64? = nil
    private(set) var serial: UInt32 = 0
    private var sleepStartedMs: Int64? = nil

    enum Action: Equatable {
        case schedulePause(deadlineMs: Int64)
        case cancelPauseTimer
        case sendAgentPause(serial: UInt32)
        case sendAgentResume(serial: UInt32)
        case sendAgentUpdateNow
        /// Wake after >=60 s asleep: do not blindly
        /// resume; host probes/rebinds the circuit first.
        case wakeAfterLongSleep(sleptMs: Int64)
    }

    /// Idle AgentUpdate cadence: active movement
    /// (autopilot / stand / sit latch) always wins, even
    /// paused — pinned Android behaviour, see header.
    func agentUpdateIntervalMs(activeMovement: Bool) -> Int64 {
        if activeMovement {
            return MacMonotonicCircuitPausePolicy
                .agentUpdateActiveMs
        }
        return agentPaused
            ? MacMonotonicCircuitPausePolicy.agentUpdatePausedMs
            : MacMonotonicCircuitPausePolicy.agentUpdateIdleMs
    }

    /// Visibility recompute (hide/unhide/occlusion/
    /// minimize/menu-bar-only transitions).
    mutating func setVisibleForeground(_ visible: Bool,
                                       nowMs: Int64)
        -> [Action] {
        visibleForeground = visible
        if visible {
            var actions: [Action] = []
            if pauseDeadlineMs != nil {
                pauseDeadlineMs = nil
                actions.append(.cancelPauseTimer)
            }
            if agentPaused {
                agentPaused = false
                if connected {
                    serial &+= 1
                    actions.append(.sendAgentResume(serial: serial))
                    actions.append(.sendAgentUpdateNow)
                }
            }
            return actions
        }
        return armPauseTimerIfNeeded(nowMs: nowMs)
    }

    /// Connection gained/lost. Loss resets pause state
    /// with no resume sent (Android resetAgentPauseState
    /// on disconnect); gain while hidden re-arms the
    /// debounce (arrival/rebind rescheduleIfBackgrounded).
    mutating func setConnected(_ nowConnected: Bool,
                               nowMs: Int64) -> [Action] {
        connected = nowConnected
        if !nowConnected {
            agentPaused = false
            if pauseDeadlineMs != nil {
                pauseDeadlineMs = nil
                return [.cancelPauseTimer]
            }
            return []
        }
        if !visibleForeground && !agentPaused {
            return armPauseTimerIfNeeded(nowMs: nowMs)
        }
        return []
    }

    /// New circuit / teleport arrival / rebind while
    /// connected: pause state resets (the new simulator
    /// was never paused) and the debounce re-arms if
    /// still not visible.
    mutating func resetForNewCircuit(nowMs: Int64) -> [Action] {
        agentPaused = false
        pauseDeadlineMs = nil
        guard connected, !visibleForeground else { return [] }
        return armPauseTimerIfNeeded(nowMs: nowMs)
    }

    /// Deadline tick. Fires the one reliable AgentPause
    /// only if still hidden, connected, and unpaused;
    /// a stale deadline (disconnected meanwhile) is
    /// dropped silently, as Android's timer check does.
    mutating func tick(nowMs: Int64) -> [Action] {
        guard let deadline = pauseDeadlineMs,
              nowMs >= deadline else { return [] }
        pauseDeadlineMs = nil
        guard !visibleForeground, connected, !agentPaused
        else { return [] }
        agentPaused = true
        serial &+= 1
        return [.sendAgentPause(serial: serial)]
    }

    /// NSWorkspace willSleep: stamp it. No pause send is
    /// attempted on the way down — the machine may freeze
    /// before a reliable packet is acked, and wake
    /// handling below owns recovery.
    mutating func willSleep(nowMs: Int64) {
        sleepStartedMs = nowMs
    }

    /// NSWorkspace didWake. Short sleep: if we were
    /// paused and are now visible+connected, resume
    /// exactly like an unhide; still hidden stays paused.
    /// Long sleep (>=60 s): clear pause state and tell
    /// the host to probe/rebind — the circuit is presumed
    /// dropped, an AgentResume would be fiction.
    mutating func didWake(nowMs: Int64) -> [Action] {
        let slept = sleepStartedMs.map { nowMs - $0 } ?? 0
        sleepStartedMs = nil
        if slept >=
            MacMonotonicCircuitPausePolicy.silenceTimeoutMs {
            agentPaused = false
            pauseDeadlineMs = nil
            return [.wakeAfterLongSleep(sleptMs: slept)]
        }
        if agentPaused, visibleForeground, connected {
            agentPaused = false
            serial &+= 1
            return [.sendAgentResume(serial: serial),
                    .sendAgentUpdateNow]
        }
        return []
    }

    private mutating func armPauseTimerIfNeeded(nowMs: Int64)
        -> [Action] {
        guard connected, !agentPaused, pauseDeadlineMs == nil
        else { return [] }
        let deadline = nowMs +
            MacMonotonicCircuitPausePolicy.backgroundPauseDelayMs
        pauseDeadlineMs = deadline
        return [.schedulePause(deadlineMs: deadline)]
    }
}

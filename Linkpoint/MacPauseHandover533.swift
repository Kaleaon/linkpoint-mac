import Foundation

// Mirror cycle 533 (macOS): Android PR #373 "Fix
// ViewerSession sit-latch clock, pause parity, and
// handover coalescing" (merge ace173b6; 5 files,
// +322/-62), pause-parity + handover-coalescing slice,
// read exactly via PAT gh.py (GH_LIMIT=1000000).
//
// Android semantics mirrored (diff, not PR body):
//  1. Same-circuit transport rebind preserves simulator
//     AgentPause parity: hidden rebind keeps agentPaused
//     and sends no AgentResume (arming the 10 s pause
//     timer only if unpaused, timerless, CONNECTED);
//     visible rebind cancels the timer and, if paused,
//     sends AgentResume (shared pause serial, incremented)
//     between UseCircuitCode and the AgentUpdate.
//     A NEW region circuit still resets pause state
//     (that simulator was never paused).
//  2. Becoming foreground outside CONNECTED (e.g. while
//     RECONNECTING) no longer clears agentPaused: the
//     flag survives so AgentResume is owed on reconnect.
//  3. RECONNECTING -> CONNECTED syncs pause state:
//     visible + paused sends AgentResume + AgentUpdate;
//     hidden + unpaused arms the background pause timer
//     (backgrounding during RECONNECTING armed nothing).
//  4. Overlapping network handovers coalesce: a second
//     handover during an active probe sets a pending
//     flag, breaks the probe wait early, and the owner
//     rebinds to the newest interface immediately — one
//     bounded follow-up per flap, never dropped, never
//     queued unboundedly. Probe answer keys on the
//     current-socket stamp (host-owned); first timeout
//     enters RECONNECTING with one retry rebind, retry
//     timeout escalates to full reconnect. Teardown
//     clears the pending flag.
//
// Prior mac credit, untouched: MacMonotonicCircuitPause
// Policy + MacAgentPauseLifecycle (cycle 481) own the
// wire ids, monotonic-clock rule, 10 s debounce, idle
// cadences and sleep/wake axis. That lifecycle carries
// the pre-#373 defects (foreground-while-disconnected
// clears the pause flag; every rebind resets), so this
// machine supersedes its pause decisions; constants are
// reused, not redefined. No handover coalescing existed.
//
// macOS translation (never an iOS copy): "foreground"
// is any Linkpoint window visible and the app not
// hidden (Cmd-H / all windows minimized or occluded /
// menu-bar-only); a key-window change between windows
// is not a visibility change and never reaches this
// machine. Handover source is NWPathMonitor interface
// change (Wi-Fi <-> Ethernet <-> VPN), not cellular.
// Mouse/keyboard input, window layout and menus are
// unaffected; no entitlement change (outgoing network
// already granted). Policy only: no session wiring
// faked. UNVERIFIED-ON-APPLE (no Xcode).
//
// Defects in PR #373 recorded, not copied:
//  (a) Foreground rebind clears agentPaused only if
//      still foreground AFTER the resume send; a
//      backgrounding mid-send leaves flag=paused while
//      the simulator is resumed, and no pause timer can
//      arm (arming requires !paused) — parity inverted
//      until the next foreground duplicate resume.
//      Here the flag clears on confirmResumeSent
//      regardless of later visibility, and confirming
//      while hidden arms the timer.
//  (b) syncAgentPauseOnConnected clears the flag before
//      sending and sends via circuit?.send — a nil
//      circuit silently drops the resume with the flag
//      already cleared. Here resumeInFlight holds the
//      debt until the host confirms the send; an
//      undelivered resume restores agentPaused.

struct MacPauseHandover533: Equatable {

    enum Phase: Equatable {
        case disconnected
        case connected
        case reconnecting
        case loggingOut
    }

    enum Action: Equatable {
        case schedulePause(deadlineMs: Int64)
        case cancelPauseTimer
        case sendAgentPause(serial: UInt32)
        /// Host order on rebind: UseCircuitCode,
        /// AgentResume, AgentUpdate, StartPingCheck.
        /// Must call confirmResumeSent /
        /// resumeUndelivered afterwards.
        case sendAgentResume(serial: UInt32)
        case sendAgentUpdateNow
    }

    enum HandoverRequest: Equatable {
        /// Not connected/reconnecting: nothing to probe.
        case ignored
        /// Caller owns the probe: rebind, then wait for
        /// a current-socket answer or the probe deadline.
        case startProbe
        /// A probe is already running: pending is set
        /// and its wait must break now; the owner then
        /// rebinds to the newest interface.
        case coalescedBreakProbe
    }

    enum ProbeOutcome: Equatable {
        /// Pending flap consumed: rebind again and
        /// probe the newest interface.
        case rebindAgain
        /// First timeout: now RECONNECTING, one retry
        /// rebind + probe.
        case retryRebind
        /// Retry timeout: simulator never answered;
        /// tear down for a full login reconnect and
        /// surface the disconnect notice.
        case escalateFullReconnect
        /// Answered; handover finished. Actions carry
        /// any pause sync owed on RECONNECTING ->
        /// CONNECTED.
        case finished([Action])
    }

    private(set) var phase: Phase = .disconnected
    private(set) var visibleForeground = true
    private(set) var agentPaused = false
    private(set) var resumeInFlight = false
    private(set) var pauseDeadlineMs: Int64? = nil
    private(set) var serial: UInt32 = 0
    private(set) var handoverInProgress = false
    private(set) var handoverPending = false

    /// Idle AgentUpdate cadence; active movement always
    /// wins, even paused (cycle-481 pinned behaviour).
    func agentUpdateIntervalMs(activeMovement: Bool)
        -> Int64 {
        if activeMovement {
            return MacMonotonicCircuitPausePolicy
                .agentUpdateActiveMs
        }
        return agentPaused
            ? MacMonotonicCircuitPausePolicy
                .agentUpdatePausedMs
            : MacMonotonicCircuitPausePolicy
                .agentUpdateIdleMs
    }

    /// New region circuit connected (login / teleport
    /// arrival): that simulator was never paused, so
    /// pause state resets and the debounce re-arms if
    /// hidden. Distinct from a same-circuit rebind.
    mutating func newCircuitConnected(nowMs: Int64)
        -> [Action] {
        phase = .connected
        agentPaused = false
        resumeInFlight = false
        var actions: [Action] = []
        if pauseDeadlineMs != nil {
            pauseDeadlineMs = nil
            actions.append(.cancelPauseTimer)
        }
        if !visibleForeground {
            actions += armPauseTimerIfNeeded(nowMs: nowMs)
        }
        return actions
    }

    /// Visibility recompute across all windows (hide /
    /// unhide / occlusion / minimize). Becoming visible
    /// while RECONNECTING or disconnected keeps
    /// agentPaused intact — the resume is owed when the
    /// circuit returns (PR #373 fix 2).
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
            if agentPaused, !resumeInFlight,
               phase == .connected {
                actions += beginResume()
            }
            return actions
        }
        return armPauseTimerIfNeeded(nowMs: nowMs)
    }

    /// Same-circuit transport rebind (interface change,
    /// wake probe): pause parity is preserved. Hidden:
    /// no resume, timer armed only if unpaused,
    /// timerless and CONNECTED. Visible + paused:
    /// AgentResume owed between UseCircuitCode and the
    /// AgentUpdate (host ordering, see Action).
    mutating func rebindSameCircuit(nowMs: Int64)
        -> [Action] {
        guard phase == .connected
            || phase == .reconnecting else { return [] }
        if visibleForeground {
            var actions: [Action] = []
            if pauseDeadlineMs != nil {
                pauseDeadlineMs = nil
                actions.append(.cancelPauseTimer)
            }
            if agentPaused, !resumeInFlight {
                actions += beginResume()
            }
            return actions
        }
        return armPauseTimerIfNeeded(nowMs: nowMs)
    }

    /// RECONNECTING -> CONNECTED (probe answered,
    /// recovery, or first message on the circuit):
    /// visible + paused resumes; hidden + unpaused arms
    /// the timer that backgrounding during RECONNECTING
    /// could not arm. No-op from any other phase.
    mutating func syncOnConnected(nowMs: Int64)
        -> [Action] {
        guard phase == .reconnecting else { return [] }
        phase = .connected
        if visibleForeground {
            var actions: [Action] = []
            if pauseDeadlineMs != nil {
                pauseDeadlineMs = nil
                actions.append(.cancelPauseTimer)
            }
            if agentPaused, !resumeInFlight {
                actions += beginResume()
            }
            return actions
        }
        return armPauseTimerIfNeeded(nowMs: nowMs)
    }

    /// Host confirms the AgentResume actually went out:
    /// the pause debt clears whatever the current
    /// visibility is (defect (a) not copied); confirming
    /// while hidden arms the next pause timer.
    mutating func confirmResumeSent(nowMs: Int64)
        -> [Action] {
        guard resumeInFlight else { return [] }
        resumeInFlight = false
        agentPaused = false
        if !visibleForeground {
            return armPauseTimerIfNeeded(nowMs: nowMs)
        }
        return []
    }

    /// Host could not send the resume (no circuit):
    /// the debt stands, agentPaused stays true, and the
    /// next visible rebind / sync retries it with a
    /// fresh serial (defect (b) not copied).
    mutating func resumeUndelivered() {
        resumeInFlight = false
    }

    /// Pause deadline tick (monotonic ms). Fires the one
    /// reliable AgentPause only if still hidden,
    /// CONNECTED and unpaused; stale deadlines drop.
    mutating func tick(nowMs: Int64) -> [Action] {
        guard let deadline = pauseDeadlineMs,
              nowMs >= deadline else { return [] }
        pauseDeadlineMs = nil
        guard !visibleForeground, phase == .connected,
              !agentPaused, !resumeInFlight else {
            return []
        }
        agentPaused = true
        serial &+= 1
        return [.sendAgentPause(serial: serial)]
    }

    /// Interface-change handover request. Overlapping
    /// requests coalesce into the running probe instead
    /// of being dropped (PR #373 fix 4).
    mutating func requestHandover() -> HandoverRequest {
        guard phase == .connected
            || phase == .reconnecting else {
            return .ignored
        }
        if handoverInProgress {
            handoverPending = true
            return .coalescedBreakProbe
        }
        handoverInProgress = true
        handoverPending = false
        return .startProbe
    }

    /// Current-socket answer received during a probe.
    /// A pending flap wins over finishing: rebind to
    /// the newest interface first.
    mutating func probeAnswered(nowMs: Int64)
        -> ProbeOutcome {
        if handoverPending {
            handoverPending = false
            return .rebindAgain
        }
        handoverInProgress = false
        return .finished(syncOnConnected(nowMs: nowMs))
    }

    /// Probe deadline expired with no current-socket
    /// answer. `isRetry` marks the one RECONNECTING
    /// retry; its timeout escalates to full reconnect.
    mutating func probeTimedOut(isRetry: Bool)
        -> ProbeOutcome {
        if handoverPending {
            handoverPending = false
            return .rebindAgain
        }
        if !isRetry {
            if phase == .connected {
                phase = .reconnecting
            }
            return .retryRebind
        }
        teardown()
        return .escalateFullReconnect
    }

    /// Disconnect / logout / escalation teardown: pause
    /// state and any coalesced handover are cleared, no
    /// resume is sent on a dead circuit.
    mutating func teardown() {
        phase = .disconnected
        agentPaused = false
        resumeInFlight = false
        pauseDeadlineMs = nil
        handoverInProgress = false
        handoverPending = false
    }

    private mutating func beginResume() -> [Action] {
        resumeInFlight = true
        serial &+= 1
        return [.sendAgentResume(serial: serial),
                .sendAgentUpdateNow]
    }

    private mutating func armPauseTimerIfNeeded(
        nowMs: Int64) -> [Action] {
        guard phase == .connected, !agentPaused,
              !resumeInFlight, pauseDeadlineMs == nil
        else { return [] }
        let deadline = nowMs
            + MacMonotonicCircuitPausePolicy
                .backgroundPauseDelayMs
        pauseDeadlineMs = deadline
        return [.schedulePause(deadlineMs: deadline)]
    }
}

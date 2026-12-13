import Foundation

// Mirror cycle 533 (macOS): pinned vectors for
// MacPauseHandover533 (Android PR #373 pause parity +
// handover coalescing). UNVERIFIED-ON-APPLE (no Xcode);
// first Xcode run executes pinnedVectors533().

enum MacPauseHandover533TestVectors {

    static func pinnedVectors533() -> [String: Bool] {
        typealias M = MacPauseHandover533
        var out: [String: Bool] = [:]
        let delay = MacMonotonicCircuitPausePolicy
            .backgroundPauseDelayMs

        // Hidden 10 s debounce fires one AgentPause;
        // idle cadence throttles 1000 -> 2000, active
        // movement still wins at 100.
        var m = M()
        _ = m.newCircuitConnected(nowMs: 0)
        out["hideArmsTimer"] =
            m.setVisibleForeground(false, nowMs: 0)
            == [.schedulePause(deadlineMs: delay)]
        out["tickBeforeDeadline"] =
            m.tick(nowMs: delay - 1).isEmpty
        out["tickFiresPause"] =
            m.tick(nowMs: delay)
            == [.sendAgentPause(serial: 1)]
            && m.agentPaused
        out["pausedCadence"] =
            m.agentUpdateIntervalMs(activeMovement: false)
            == 2_000
            && m.agentUpdateIntervalMs(activeMovement: true)
            == 100

        // Hidden same-circuit rebind preserves parity:
        // no resume, still paused, still throttled.
        out["hiddenRebindPreservesPause"] =
            m.rebindSameCircuit(nowMs: delay + 100).isEmpty
            && m.agentPaused
            && m.agentUpdateIntervalMs(
                activeMovement: false) == 2_000

        // Visible return resumes with incremented serial;
        // flag clears only on host confirmation.
        out["visibleResumes"] =
            m.setVisibleForeground(true, nowMs: delay + 200)
            == [.sendAgentResume(serial: 2),
                .sendAgentUpdateNow]
            && m.resumeInFlight && m.agentPaused
        out["confirmClearsPause"] =
            m.confirmResumeSent(nowMs: delay + 300).isEmpty
            && !m.agentPaused && !m.resumeInFlight

        // Defect (a) not copied: backgrounding while the
        // resume is in flight, then confirming, clears
        // the flag AND arms the next pause timer.
        var a = M()
        _ = a.newCircuitConnected(nowMs: 0)
        _ = a.setVisibleForeground(false, nowMs: 0)
        _ = a.tick(nowMs: delay)
        _ = a.setVisibleForeground(true, nowMs: delay)
        _ = a.setVisibleForeground(false, nowMs: delay)
        out["confirmWhileHiddenArms"] =
            a.confirmResumeSent(nowMs: delay)
            == [.schedulePause(deadlineMs: delay + delay)]
            && !a.agentPaused

        // Defect (b) not copied: undelivered resume keeps
        // the debt; next visible rebind retries, serial 3.
        var b = M()
        _ = b.newCircuitConnected(nowMs: 0)
        _ = b.setVisibleForeground(false, nowMs: 0)
        _ = b.tick(nowMs: delay) // pause serial 1
        _ = b.setVisibleForeground(true, nowMs: delay)
        b.resumeUndelivered()
        out["undeliveredKeepsDebt"] =
            b.agentPaused && !b.resumeInFlight
            && b.rebindSameCircuit(nowMs: delay)
            == [.sendAgentResume(serial: 3),
                .sendAgentUpdateNow]

        // Visible rebind while paused resumes (serial
        // increments); hidden rebind unpaused + timerless
        // arms the timer; new circuit resets outright.
        var c = M()
        _ = c.newCircuitConnected(nowMs: 0)
        _ = c.setVisibleForeground(false, nowMs: 0)
        _ = c.tick(nowMs: delay)
        out["hiddenRebindNoResume"] =
            c.rebindSameCircuit(nowMs: delay).isEmpty
            && c.agentPaused
        _ = c.setVisibleForeground(true, nowMs: delay)
        _ = c.confirmResumeSent(nowMs: delay)
        out["newCircuitResets"] = {
            _ = c.setVisibleForeground(false, nowMs: delay)
            _ = c.tick(nowMs: delay + delay)
            let acts = c.newCircuitConnected(
                nowMs: delay + delay)
            return c.agentPaused == false
                && acts == [.schedulePause(
                    deadlineMs: delay + delay + delay)]
        }()

        // Foreground during RECONNECTING keeps the pause
        // debt; sync on reconnect pays it.
        var d = M()
        _ = d.newCircuitConnected(nowMs: 0)
        _ = d.setVisibleForeground(false, nowMs: 0)
        _ = d.tick(nowMs: delay)
        _ = d.requestHandover()
        out["firstTimeoutReconnecting"] =
            d.probeTimedOut(isRetry: false) == .retryRebind
            && d.phase == .reconnecting
        out["foregroundWhileReconnectingKeepsDebt"] =
            d.setVisibleForeground(true, nowMs: delay)
                .isEmpty
            && d.agentPaused
        out["syncOnConnectedResumes"] =
            d.probeAnswered(nowMs: delay)
            == .finished([.sendAgentResume(serial: 2),
                          .sendAgentUpdateNow])
            && d.phase == .connected

        // Backgrounding during RECONNECTING arms nothing;
        // sync on reconnect arms the timer, which then
        // fires AgentPause after the full delay.
        var e = M()
        _ = e.newCircuitConnected(nowMs: 0)
        _ = e.requestHandover()
        _ = e.probeTimedOut(isRetry: false)
        out["hideWhileReconnectingArmsNothing"] =
            e.setVisibleForeground(false, nowMs: 0).isEmpty
            && e.pauseDeadlineMs == nil
        out["syncArmsTimer"] =
            e.probeAnswered(nowMs: 1_000)
            == .finished([.schedulePause(
                deadlineMs: 1_000 + delay)])
        out["armedTimerFires"] =
            e.tick(nowMs: 1_000 + delay)
            == [.sendAgentPause(serial: 1)]

        // Handover coalescing: second request during a
        // probe breaks it and forces one follow-up
        // rebind, even if the first probe then answers
        // or times out; the follow-up can finish.
        var f = M()
        _ = f.newCircuitConnected(nowMs: 0)
        out["handoverStarts"] =
            f.requestHandover() == .startProbe
        out["overlapCoalesces"] =
            f.requestHandover() == .coalescedBreakProbe
            && f.handoverPending
        out["pendingBeatsAnswer"] =
            f.probeAnswered(nowMs: 0) == .rebindAgain
            && !f.handoverPending && f.handoverInProgress
        out["followUpFinishes"] =
            f.probeAnswered(nowMs: 0) == .finished([])
            && !f.handoverInProgress
        var g = M()
        _ = g.newCircuitConnected(nowMs: 0)
        _ = g.requestHandover()
        _ = g.requestHandover()
        out["pendingBeatsTimeout"] =
            g.probeTimedOut(isRetry: false) == .rebindAgain
            && g.phase == .connected

        // Retry timeout escalates and tears down pause +
        // handover state; handover while disconnected is
        // ignored; teardown clears a pending flap.
        var h = M()
        _ = h.newCircuitConnected(nowMs: 0)
        _ = h.setVisibleForeground(false, nowMs: 0)
        _ = h.tick(nowMs: delay)
        _ = h.requestHandover()
        _ = h.probeTimedOut(isRetry: false)
        out["retryTimeoutEscalates"] =
            h.probeTimedOut(isRetry: true)
            == .escalateFullReconnect
            && h.phase == .disconnected
            && !h.agentPaused && !h.handoverInProgress
        out["handoverIgnoredDisconnected"] =
            h.requestHandover() == .ignored
        var i = M()
        _ = i.newCircuitConnected(nowMs: 0)
        _ = i.requestHandover()
        _ = i.requestHandover()
        i.teardown()
        out["teardownClearsPending"] =
            !i.handoverPending && !i.handoverInProgress
            && i.phase == .disconnected

        // syncOnConnected is a no-op outside RECONNECTING.
        var j = M()
        _ = j.newCircuitConnected(nowMs: 0)
        out["syncNoOpWhenConnected"] =
            j.syncOnConnected(nowMs: 0).isEmpty
            && j.phase == .connected

        return out
    }
}

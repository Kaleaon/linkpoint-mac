import Foundation

// Mirror cycle 535 (macOS): pinned vectors for
// MacSitLatch535 (Android PR #373 part 1, sit-latch
// monotonic clock). UNVERIFIED-ON-APPLE (no Xcode);
// first Xcode run executes pinnedVectors535().

enum MacSitLatch535TestVectors {

    static func pinnedVectors535() -> [String: Bool] {
        typealias M = MacSitLatch535
        var out: [String: Bool] = [:]

        out["constants"] = M.standUpLatchMs == 600
            && M.sitOnGroundLatchMs == 600
            && M.sitTransitionGraceMs == 3_000
            && M.sitRequestTimeoutMs == 5_000
            && M.sitAutopilotTimeoutMs == 15_000
            && M.agentUpdateActiveMs == 100
            && M.foregroundIdleUpdateMs == 1_000
            && M.pausedIdleUpdateMs == 2_000

        // Ground sit: optimistic state, 600 ms latch,
        // 3 s grace, all on the monotonic stamp given.
        var s = M.State()
        let fx = s.sitOnGround(
            now: 10_000, source: .keyboardShortcut)
        out["groundSitEffects"] = fx
            == [.clearSitCamera, .sendAgentUpdate]
        out["groundSitState"] = s.isSeated
            && s.isGroundSitting
            && s.pendingSeated == true
            && s.sitOnGroundLatchUntilMs == 10_600
            && s.standUpLatchUntilMs == 0
            && s.pendingUntilMs == 13_000
            && s.lastCommandSource == .keyboardShortcut
        out["groundSitMenu"] = s.avatarMenuTitle
            == "Stand Up" && s.avatarMenuEnabled

        // Latch holds the 100 ms cadence even paused;
        // at exactly +600 it is expired.
        out["latchCadencePaused"] = s.agentUpdateDelayMs(
            now: 10_599, controlActive: false,
            autopilotActive: false, agentPaused: true)
            == 100
        out["latchExpiryCadence"] = s.agentUpdateDelayMs(
            now: 10_600, controlActive: false,
            autopilotActive: false, agentPaused: true)
            == 2_000
        out["idleCadence"] = s.agentUpdateDelayMs(
            now: 10_600, controlActive: false,
            autopilotActive: false, agentPaused: false)
            == 1_000
        out["controlCadence"] = s.agentUpdateDelayMs(
            now: 99_000, controlActive: true,
            autopilotActive: false, agentPaused: true)
            == 100
        out["autopilotCadence"] = s.agentUpdateDelayMs(
            now: 99_000, controlActive: false,
            autopilotActive: true, agentPaused: true)
            == 100

        // Next wakeup is the earliest live deadline.
        out["nextDeadlineLatch"] = s.nextDeadlineMs(
            now: 10_000) == 10_600
        out["nextDeadlineGrace"] = s.nextDeadlineMs(
            now: 10_600) == 13_000

        // Inside grace, unconfirmed: nothing reverts.
        var g = s
        let gfx = g.follow(
            simSeated: false, simGroundSitting: false,
            parented: false, now: 12_999)
        out["graceHoldsOptimistic"] = gfx.isEmpty
            && g.isSeated && g.isGroundSitting
            && g.pendingSeated == true

        // Grace expiry unconfirmed: revert to simulator
        // truth, BOTH latches cleared, effect surfaced.
        let rfx = g.follow(
            simSeated: false, simGroundSitting: false,
            parented: false, now: 13_000)
        out["graceExpiryReverts"] = rfx.contains(
            .revertedToSimulatorTruth)
            && !g.isSeated && !g.isGroundSitting
            && g.pendingSeated == nil
            && g.standUpLatchUntilMs == 0
            && g.sitOnGroundLatchUntilMs == 0
            && g.nextDeadlineMs(now: 13_000) == nil
            && g.avatarMenuTitle == "Sit Down"

        // Confirmation clears the matching latch only.
        var c = M.State()
        _ = c.sitOnGround(now: 0, source: .avatarMenu)
        _ = c.follow(
            simSeated: true, simGroundSitting: true,
            parented: true, now: 100)
        out["confirmClearsGroundLatch"] =
            c.pendingSeated == nil
            && c.sitOnGroundLatchUntilMs == 0
            && c.isSeated && c.isGroundSitting

        // Defect (a) fix: no pending transition, sim not
        // yet ground-sitting, latch still live — the
        // latch must NOT clear unconditionally.
        var d = M.State()
        _ = d.sitOnGround(
            now: 1_000, source: .mouseContextMenu)
        // Seated confirmed, ground not yet: pending
        // clears, ground latch (until 1,600) survives.
        _ = d.follow(
            simSeated: true, simGroundSitting: false,
            parented: true, now: 1_100)
        _ = d.follow(
            simSeated: true, simGroundSitting: false,
            parented: true, now: 1_200)
        out["liveGroundLatchSurvivesFollow"] =
            d.pendingSeated == nil
            && d.sitOnGroundLatchUntilMs == 1_600
            && d.anyLatchLive(now: 1_200)
        _ = d.follow(
            simSeated: true, simGroundSitting: false,
            parented: true, now: 1_600)
        out["expiredGroundLatchClears"] =
            d.sitOnGroundLatchUntilMs == 0
        _ = d.standUp(now: 2_000, source: .avatarMenu)
        _ = d.follow(
            simSeated: false, simGroundSitting: false,
            parented: false, now: 2_100)
        out["standConfirmClearsLatch"] =
            d.standUpLatchUntilMs == 0 && !d.isSeated
        var e = M.State()
        _ = e.sitOnGround(now: 5_000, source: .programmatic)
        e.confirmObjectSit(now: 5_100)
        out["confirmObjectSit"] = e.pendingSeated == true
            && e.pendingUntilMs == 8_100
            && e.standUpLatchUntilMs == 0
            && e.sitOnGroundLatchUntilMs == 0
            && e.isSeated && !e.isGroundSitting

        // Stand up: mirror-image latch + grace.
        var u = M.State()
        _ = u.sitOnGround(now: 0, source: .avatarMenu)
        _ = u.follow(
            simSeated: true, simGroundSitting: true,
            parented: true, now: 50)
        let ufx = u.standUp(
            now: 20_000, source: .keyboardShortcut)
        out["standUpState"] = ufx
            == [.clearSitCamera, .sendAgentUpdate]
            && !u.isSeated && !u.isGroundSitting
            && u.pendingSeated == false
            && u.standUpLatchUntilMs == 20_600
            && u.sitOnGroundLatchUntilMs == 0
            && u.pendingUntilMs == 23_000
        // Unconfirmed stand reverts to seated truth.
        let ufx2 = u.follow(
            simSeated: true, simGroundSitting: false,
            parented: true, now: 23_000)
        out["standGraceReverts"] = ufx2.contains(
            .revertedToSimulatorTruth)
            && u.isSeated
            && u.standUpLatchUntilMs == 0

        // Pending sit request deadlines: 5 s plain,
        // 15 s awaiting autopilot arrival; expiry
        // cancels exactly once.
        var r = M.State()
        r.requestSit(
            now: 0, awaitingArrival: false,
            source: .mouseContextMenu)
        out["requestDeadline5s"] =
            r.pendingRequestDeadlineMs == 5_000
            && r.nextDeadlineMs(now: 0) == 5_000
        let rfx1 = r.follow(
            simSeated: false, simGroundSitting: false,
            parented: false, now: 4_999)
        out["requestHoldsBeforeDeadline"] = !rfx1.contains(
            .cancelPendingSitRequest)
            && r.pendingRequestDeadlineMs == 5_000
        let rfx2 = r.follow(
            simSeated: false, simGroundSitting: false,
            parented: false, now: 5_000)
        out["requestExpiryCancels"] = rfx2.contains(
            .cancelPendingSitRequest)
            && r.pendingRequestDeadlineMs == nil
        var r2 = M.State()
        r2.requestSit(
            now: 1_000, awaitingArrival: true,
            source: .avatarMenu)
        out["requestDeadline15s"] =
            r2.pendingRequestDeadlineMs == 16_000

        // Sentinel: a deadline landing on 0 nudges to 1;
        // negative monotonic stamps (host epoch before
        // boot-relative zero) still order correctly.
        out["sentinelNudge"] = M.State.latchDeadline(
            now: -600, durationMs: 600) == 1
        var n = M.State()
        _ = n.sitOnGround(now: -600, source: .programmatic)
        out["negativeStampLatchLive"] =
            n.sitOnGroundLatchUntilMs == 1
            && n.anyLatchLive(now: 0)
            && !n.anyLatchLive(now: 1)

        // Command source never changes deadlines:
        // mouse, keyboard, and menu agree exactly.
        var m1 = M.State()
        var m2 = M.State()
        var m3 = M.State()
        _ = m1.sitOnGround(
            now: 7_000, source: .mouseContextMenu)
        _ = m2.sitOnGround(
            now: 7_000, source: .keyboardShortcut)
        _ = m3.sitOnGround(now: 7_000, source: .avatarMenu)
        out["sourceParity"] =
            m1.sitOnGroundLatchUntilMs
                == m2.sitOnGroundLatchUntilMs
            && m2.pendingUntilMs == m3.pendingUntilMs
            && m1.lastCommandSource != m2.lastCommandSource

        // Sleep/hide: no follow() calls for a long span
        // (app hidden, Mac asleep); first reconcile
        // after wake reverts unconfirmed state.
        var w = M.State()
        _ = w.sitOnGround(now: 0, source: .avatarMenu)
        let wfx = w.follow(
            simSeated: false, simGroundSitting: false,
            parented: false, now: 3_600_000)
        out["wakeReconciles"] = wfx.contains(
            .revertedToSimulatorTruth)
            && !w.isSeated
            && w.sitOnGroundLatchUntilMs == 0

        return out
    }
}

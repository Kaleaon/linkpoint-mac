import Foundation

// Mirror cycle 536 (macOS): pinned vectors for
// MacAppearanceBakeCas536 (Android PR #382 bake/wearables
// CAS slice). UNVERIFIED-ON-APPLE (no Xcode); first Xcode
// run executes pinnedVectors536().

enum MacAppearanceBakeCas536TestVectors {

    static func pinnedVectors536() -> [String: Bool] {
        typealias M = MacAppearanceBakeCas536
        var out: [String: Bool] = [:]

        // Android test, translated: debounced non-forced
        // legacy bake (wearItem), then immediate forced
        // rebake {0} before the debounce elapses — exactly
        // one dispatch, and the superseded timer never fires.
        var c = M.Coordinator()
        let debounced = c.scheduleDebounced(
            isRebake: false, indices: [], nowMs: 0, debounceMs: 80)
        let immediate = c.requestImmediate(
            isRebake: false, indices: [0], connected: true,
            ssaEnabled: false, nowMs: 10)
        if case .dispatchNow(let d, let cancelled) = immediate {
            out["immediateDispatchesOnce"] = !d.isRebake
                && d.indices == [0]
                && cancelled == debounced
        } else {
            out["immediateDispatchesOnce"] = false
        }
        out["supersededDebounceNeverFires"] =
            c.fireDebounced(generation: debounced, nowMs: 10_000) == nil
            && !c.hasPending

        // Pending rebake flag and indices merge into the
        // immediate dispatch; invalid indices are clamped.
        var m = M.Coordinator()
        _ = m.scheduleDebounced(
            isRebake: true, indices: [2, 99], nowMs: 0,
            debounceMs: 500)
        let merged = m.requestImmediate(
            isRebake: false, indices: [0, 2, -1], connected: true,
            ssaEnabled: false, nowMs: 5)
        if case .dispatchNow(let d, _) = merged {
            out["immediateMergesPending"] = d.isRebake
                && d.indices == [0, 2]
        } else {
            out["immediateMergesPending"] = false
        }

        // Debounce coalesces: flag ORs, indices union, old
        // generation stale, early fire refused, live fire
        // dispatches the merged request once.
        var d2 = M.Coordinator()
        let g1 = d2.scheduleDebounced(
            isRebake: false, indices: [1], nowMs: 0, debounceMs: 100)
        let g2 = d2.scheduleDebounced(
            isRebake: true, indices: [3], nowMs: 50, debounceMs: 100)
        out["debounceCoalesces"] = g2 != g1
            && d2.fireDebounced(generation: g1, nowMs: 200) == nil
            && d2.fireDebounced(generation: g2, nowMs: 149) == nil
        let fired = d2.fireDebounced(generation: g2, nowMs: 150)
        out["debounceFiresMerged"] = fired?.isRebake == true
            && fired?.indices == [1, 3]
            && d2.fireDebounced(generation: g2, nowMs: 200) == nil

        // Disconnected immediate is ignored, pending kept.
        var dc = M.Coordinator()
        let gd = dc.scheduleDebounced(
            isRebake: false, indices: [4], nowMs: 0, debounceMs: 10)
        out["disconnectedPreservesPending"] =
            dc.requestImmediate(
                isRebake: true, indices: [0], connected: false,
                ssaEnabled: false, nowMs: 1) == .ignoredDisconnected
            && dc.hasPending
            && dc.fireDebounced(generation: gd, nowMs: 10)?.indices == [4]

        // SSA immediate merges into a zero-debounce schedule
        // instead of dispatching legacy appearance.
        var ssa = M.Coordinator()
        _ = ssa.scheduleDebounced(
            isRebake: false, indices: [5], nowMs: 0, debounceMs: 900)
        let ssaResult = ssa.requestImmediate(
            isRebake: true, indices: [6], connected: true,
            ssaEnabled: true, nowMs: 100)
        if case .scheduledSsa(let g) = ssaResult {
            let d = ssa.fireDebounced(generation: g, nowMs: 100)
            out["ssaSchedulesMerged"] = d?.isRebake == true
                && d?.indices == [5, 6]
        } else {
            out["ssaSchedulesMerged"] = false
        }

        // Escape cancels pending only.
        var esc = M.Coordinator()
        let ge = esc.scheduleDebounced(
            isRebake: true, indices: [0], nowMs: 0, debounceMs: 100)
        out["escapeCancelsPending"] = esc.cancelPending() == ge
            && !esc.hasPending
            && esc.fireDebounced(generation: ge, nowMs: 200) == nil
            && esc.cancelPending() == nil

        // Serializer: second job waits, first (cancelled by
        // the newer enqueue) cannot publish, queued latest
        // then runs and publishes.
        var s = M.LegacyBakeSerializer()
        let t1 = s.enqueue()
        out["firstBakeRuns"] = s.begin(t1) == .run && s.isRunning
        let t2 = s.enqueue()
        out["secondBakeWaits"] = s.begin(t2) == .waitForRunning
        let f1 = s.finish(t1)
        out["cancelledRunningCannotPublish"] = !f1.publishResult
            && f1.nextToken == t2
        out["queuedLatestRuns"] = s.begin(t2) == .run
        out["latestPublishes"] = s.finish(t2).publishResult
            && !s.isRunning

        // Superseded queued token is refused at the mutex.
        var s2 = M.LegacyBakeSerializer()
        let a = s2.enqueue()
        _ = s2.begin(a)
        let b = s2.enqueue()
        let cToken = s2.enqueue()
        _ = s2.finish(a)
        out["supersededQueuedRefused"] =
            s2.begin(b) == .cancelledStale
            && s2.begin(cToken) == .run

        // Wearables CAS: first unsynced outfit attempt sends
        // exactly one request; the other entry point and
        // later attempts only report the syncing notice.
        var gate = M.WearablesGate()
        out["firstOutfitSendsRequest"] =
            gate.attemptOutfit(.wearOutfit, circuitUp: true, nowMs: 0)
            == .blockedSyncing(
                sendRequest: true, notice: M.syncingWearablesNotice)
        out["secondOutfitDeduped"] =
            gate.attemptOutfit(.replaceOutfit, circuitUp: true, nowMs: 1)
            == .blockedSyncing(
                sendRequest: false, notice: M.syncingWearablesNotice)

        // Circuit down does not consume the latch (defect
        // not copied): the first circuit-up attempt sends.
        var down = M.WearablesGate()
        out["circuitDownKeepsLatch"] =
            down.attemptOutfit(.wearOutfit, circuitUp: false, nowMs: 0)
            == .blockedSyncing(
                sendRequest: false, notice: M.syncingWearablesNotice)
            && down.attemptOutfit(
                .wearOutfit, circuitUp: true, nowMs: 1)
            == .blockedSyncing(
                sendRequest: true, notice: M.syncingWearablesNotice)

        // Sync response (current session) unblocks outfits;
        // a stale-session response is ignored.
        gate.noteWearablesSynced(sessionGeneration: 99)
        out["staleSessionSyncIgnored"] =
            gate.attemptOutfit(.wearOutfit, circuitUp: true, nowMs: 2)
            != .proceed
        gate.noteWearablesSynced(
            sessionGeneration: gate.sessionGeneration)
        out["syncedOutfitProceeds"] =
            gate.attemptOutfit(.replaceOutfit, circuitUp: true, nowMs: 3)
            == .proceed

        // Lost response: timeout re-arms the latch, the next
        // attempt re-requests; before timeout it does not.
        var lost = M.WearablesGate()
        _ = lost.attemptOutfit(.wearOutfit, circuitUp: true, nowMs: 0)
        out["timeoutRearmsLatch"] =
            !lost.expireIfTimedOut(nowMs: 14_999, timeoutMs: 15_000)
            && lost.expireIfTimedOut(nowMs: 15_000, timeoutMs: 15_000)
            && lost.attemptOutfit(
                .wearOutfit, circuitUp: true, nowMs: 15_001)
            == .blockedSyncing(
                sendRequest: true, notice: M.syncingWearablesNotice)

        // New session resets sync + latch and bumps generation.
        var relogin = M.WearablesGate()
        _ = relogin.attemptOutfit(.wearOutfit, circuitUp: true, nowMs: 0)
        relogin.noteWearablesSynced(
            sessionGeneration: relogin.sessionGeneration)
        let before = relogin.sessionGeneration
        relogin.resetForNewSession()
        out["newSessionResetsGate"] =
            relogin.sessionGeneration == before + 1
            && relogin.attemptOutfit(
                .wearOutfit, circuitUp: true, nowMs: 10)
            == .blockedSyncing(
                sendRequest: true, notice: M.syncingWearablesNotice)

        // Menu surface: Cmd-R, disabled disconnected/running.
        out["rebakeMenuItem"] =
            M.rebakeMenuItem(connected: true, bakeRunning: false)
            == M.RebakeMenuItem(
                title: "Rebake Textures", isEnabled: true,
                keyEquivalent: "r")
            && !M.rebakeMenuItem(
                connected: false, bakeRunning: false).isEnabled
            && M.rebakeMenuItem(connected: true, bakeRunning: true)
                .title == "Rebaking Textures…"

        return out
    }
}

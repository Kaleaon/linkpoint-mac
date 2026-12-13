// Mirror cycle 527 pinned vectors — MacVoiceMirror527.
// Android #346 shipped no guard/join tests; these pin the
// uniform cycle-526 semantics on macOS parameters.
// UNVERIFIED-ON-APPLE until the first Xcode run.

import Foundation

enum MacVoiceMirror527Vectors {
    static func pinnedVectors527() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        let snap = MacVoiceMirrorSnapshot527(
            state: .connected, failure: nil, participantIds: ["a", "b"],
            hasMicrophoneCapture: true, listenOnly: false,
            moderatorMuted: false, parcelChannelUri: "uri-1",
            audioRouteSuspended: false)

        // Attach: nine-channel replay in order, token minted.
        let c = MacVoiceMirrorController527()
        guard case .attached(let tok) = c.attach(sessionId: "s1", snapshot: snap)
        else { return ["attach"] }
        check("replayOrder9", c.replayOrder == MacVoiceMirrorChannel527.allCases)
        check("replayState", c.state == .connected && c.activeChannelUri == "uri-1")
        check("replayParticipants", c.participantIds == ["a", "b"])
        check("attachRefusesClobber",
              c.attach(sessionId: "s2", snapshot: snap) == .refusedLiveSession)
        check("sideEffectsQueuedNotInline",
              c.drainSideEffects(for: tok) == [.peerVolumeReapply(["a", "b"])])

        // Stale + ABA: same sessionId, older generation dropped.
        let aba = MacVoiceMirrorToken527(sessionId: "s1",
                                         generation: tok.generation - 1)
        check("abaDropped", c.deliver(.state(.idle), from: aba) == .droppedStale)
        check("abaStateKept", c.state == .connected)
        check("currentApplied",
              c.deliver(.participants(["a", "b", "c"]), from: tok) == .applied)
        check("newlyJoinedOnly",
              c.drainSideEffects(for: tok) == [.peerVolumeReapply(["c"])])

        // Channel semantics.
        _ = c.deliver(.hasMicrophoneCapture(false), from: tok)
        check("captureLossMutes", c.muted)
        check("captureLossEffect",
              c.drainSideEffects(for: tok) == [.microphoneDisable])
        _ = c.deliver(.parcelVoice(nil), from: tok)
        check("parcelNullClears", c.activeChannelUri == nil)
        _ = c.deliver(.parcelVoice(""), from: tok)
        check("parcelEmptyClears", c.activeChannelUri == nil)
        _ = c.deliver(.selfModeratorMuted(true), from: tok)
        check("selfModMuted", c.moderatorMuted && c.muted)
        _ = c.drainSideEffects(for: tok)

        // Detach: bounded join, caller + over-budget quarantined,
        // exact reset, failure retained, trace order pinned.
        _ = c.deliver(.failure("boom"), from: tok)
        c.pttEnabled = true
        c.noteRetryJob()
        c.setSpatial(true, joinDesired: true)
        c.setActiveCallLabel("Parcel")
        c.noteJobOutcome(.events, finishesWithinBudget: false)
        let report = c.detach(clearSpatialIntent: true, callerChannel: .state)
        check("detachHadSession", report.hadSession)
        check("detachCancelled9", report.jobsCancelled == 9)
        check("detachJoined7", report.jobsJoined == 7)
        check("detachQuarantined2", report.jobsQuarantined == 2)
        check("detachQuarantineList",
              c.quarantinedChannels == [.state, .events])
        check("detachRetry", report.retryCancelled)
        check("detachTrace", report.trace == ["clearSpatialIntent", "cancelRetry",
              "invalidateToken", "snapshotJobs", "cancelJobs",
              "boundedJoin", "resetState", "idle"])
        check("detachReset", c.state == .idle && c.participantIds.isEmpty
              && !c.spatial && !c.spatialJoinDesired
              && c.activeCallLabel == nil && !c.hasMicrophoneCapture
              && !c.listenOnly && !c.moderatorMuted && c.muted)
        check("failureRetained", c.failure == "boom")
        check("postDetachDropped",
              c.deliver(.state(.connected), from: tok) == .droppedDetached)

        // Reattach same sessionId: generation advances (ABA-safe),
        // old token stays stale, open-mic reset exact.
        c.pttEnabled = false; c.openMicMuted = false
        guard case .attached(let tok2) = c.attach(sessionId: "s1", snapshot: snap)
        else { return failures + ["reattach"] }
        check("generationAdvances", tok2.generation == tok.generation + 1)
        check("oldTokenStale",
              c.deliver(.state(.idle), from: tok) == .droppedStale)
        _ = c.detach(clearSpatialIntent: false)
        check("openMicReset", !c.muted)

        // PTT re-arm gate (macOS parameters).
        var gate = MacPttRearmGate527()
        check("pttArmsKeyWindow", gate.keyDown(isRepeat: false, windowIsKey: true,
              appActive: true, keyboardOwnedBySheetOrMenu: false,
              generationCurrent: true))
        gate.disarm() // focus loss while held
        check("pttHeldNeverResumes", !gate.keyDown(isRepeat: true,
              windowIsKey: true, appActive: true,
              keyboardOwnedBySheetOrMenu: false, generationCurrent: true))
        gate.keyUp()
        check("pttSheetBlocks", !gate.keyDown(isRepeat: false, windowIsKey: true,
              appActive: true, keyboardOwnedBySheetOrMenu: true,
              generationCurrent: true))
        gate.keyUp()
        check("pttRearmsFresh", gate.keyDown(isRepeat: false, windowIsKey: true,
              appActive: true, keyboardOwnedBySheetOrMenu: false,
              generationCurrent: true))
        gate.keyUp()
        check("pttStaleGenerationBlocks", !gate.keyDown(isRepeat: false,
              windowIsKey: true, appActive: true,
              keyboardOwnedBySheetOrMenu: false, generationCurrent: false))

        // Route suspension mutes + disarms.
        let c2 = MacVoiceMirrorController527()
        guard case .attached(let tok3) = c2.attach(sessionId: "s9", snapshot: snap)
        else { return failures + ["attach2"] }
        _ = c2.deliver(.audioRouteSuspended(true), from: tok3)
        check("routeSuspendedMutes", c2.audioRouteSuspended && c2.muted)
        return failures
    }
}

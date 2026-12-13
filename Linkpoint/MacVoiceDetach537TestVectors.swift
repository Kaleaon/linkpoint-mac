// Mirror cycle 537 pinned vectors — MacVoiceDetach537.
// Android PR #381 shipped no tests for the detach split;
// these pin its exact semantics on macOS parameters.
// UNVERIFIED-ON-APPLE until the first Xcode run.

import Foundation

enum MacVoiceDetach537Vectors {
    static func pinnedVectors537() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func attached(_ c: MacVoiceDetachController537,
                      spec: MacVoiceSpec537 = .local(parcelUri: "uri-1"))
            -> MacVoiceSessionHandle537? {
            c.attach(sessionId: "s1", spec: spec, channelUri: "uri-1",
                     participants: ["a", "b"], hasCapture: true)
        }

        // Synchronous detach: exact trace, resets, plan.
        let c = MacVoiceDetachController537()
        c.pttEnabled = true
        c.noteRetryJob("retry-1")
        c.noteMirrorJobs(9)
        c.setSpatialJoinDesired(true, pendingParcel: "uri-0")
        c.setActiveCallLabel("Parcel")
        guard let h1 = attached(c) else { return ["attach"] }
        check("menuEnabledLive", c.leaveMenuItemEnabled)
        check("attachRefusesClobber", attached(c) == nil)
        let r1 = c.detachActiveSession(clearSpatialIntent: true,
                                       currentJobId: nil)
        check("detachHandle", r1.detached == h1)
        check("detachPlan", r1.plan == .leaveDetached(h1))
        check("detachTrace", r1.trace == ["clearSpatialIntent",
              "cancelRetry", "captureAndNullSession",
              "cancelMirrorJobs", "resetState", "idle"])
        check("detachRetryMirror", r1.retryCancelled
              && r1.mirrorJobsCancelled == 9 && c.retryJobId == nil
              && c.mirrorJobCount == 0)
        check("detachReset", c.active == nil && c.activeSpec == nil
              && c.activeChannelUri == nil && !c.isSpatialChannel
              && c.state == .idle && c.participantIds.isEmpty
              && c.knownParticipantIds.isEmpty
              && c.activeCallLabel == nil && !c.hasMicrophoneCapture
              && !c.pttActive && c.pttDisarmedByDetach
              && !c.listenOnly && !c.moderatorMuted)
        check("detachIntentCleared", !c.spatialJoinDesired
              && c.pendingParcelForRejoin == nil
              && c.pendingMultiagentForRejoin == nil)
        check("detachPttMuteReset", c.muted) // pttEnabled -> muted
        check("menuDisabledAtDetach", !c.leaveMenuItemEnabled
              && c.leaveInFlight)

        // Idempotent second detach: no handle, no leave owed,
        // field resets still run, open-mic mute exact.
        c.pttEnabled = false; c.openMicMuted = false
        let r2 = c.detachActiveSession(clearSpatialIntent: true,
                                       currentJobId: nil)
        check("secondDetachNone", r2.detached == nil && r2.plan == .none)
        check("secondDetachOpenMic", !c.muted)

        // Completion re-asserts idle; duplicate is stale.
        check("completeReasserts",
              c.completeDetachedLeave(h1) == .reassertedIdle)
        check("completeDuplicateStale",
              c.completeDetachedLeave(h1) == .droppedStale)
        check("leaveNoLongerInFlight", !c.leaveInFlight)

        // Retry job leaving on its own behalf never cancels
        // itself, but the retry slot is still cleared.
        let c2 = MacVoiceDetachController537()
        c2.noteRetryJob("retry-9")
        guard let h2 = attached(c2) else { return failures + ["attach2"] }
        let r3 = c2.leave(currentJobId: "retry-9")
        check("retrySelfNotCancelled", !r3.retryCancelled
              && c2.retryJobId == nil && r3.detached == h2)
        check("retryTraceNoCancel", !r3.trace.contains("cancelRetry"))
        // A different caller does cancel it.
        _ = c2.completeDetachedLeave(h2)
        c2.noteRetryJob("retry-10")
        guard attached(c2) != nil else { return failures + ["attach3"] }
        check("retryOtherCancels",
              c2.leave(currentJobId: "menu").retryCancelled)

        // The PR #381 race: disconnect detaches synchronously,
        // a reconnect attaches before the old leave finishes,
        // and the old completion must not clobber the new
        // session (state/participants/label survive).
        let c3 = MacVoiceDetachController537()
        c3.noteAvailability(.webRtc, parcelUri: "uri-1")
        c3.noteIncomingCall("call-1")
        c3.noteCachedIceServers(3)
        c3.notePeerVolume("a", 0.5)
        c3.setActiveCallLabel("Parcel")
        guard let h3 = attached(c3) else { return failures + ["attach4"] }
        let rd = c3.onDisconnected(preserveIntent: true)
        check("disconnectDetachesSync", rd.detached == h3
              && c3.active == nil && c3.state == .idle)
        check("disconnectPreservesSpatial", c3.spatialJoinDesired
              && c3.pendingMultiagentForRejoin == nil
              && c3.pendingParcelForRejoin == nil)
        check("disconnectClearsScoped", c3.availability == .unknown
              && c3.parcelVoiceUri == nil && c3.incomingCallId == nil
              && c3.cachedIceServerCount == 0 && c3.peerVolumes.isEmpty)
        check("disconnectRegionBump", c3.regionGeneration == 1)
        guard let h4 = c3.attach(sessionId: "s1",
                                 spec: .local(parcelUri: "uri-2"),
                                 channelUri: "uri-2",
                                 participants: ["x"], hasCapture: true)
        else { return failures + ["reattach"] }
        check("reattachGenerationAdvances", h4.generation == h3.generation + 1)
        c3.setActiveCallLabel("New Parcel")
        check("oldLeaveSuperseded",
              c3.completeDetachedLeave(h3) == .supersededByNewSession)
        check("newSessionUnclobbered", c3.active == h4
              && c3.state == .connected && c3.participantIds == ["x"]
              && c3.activeCallLabel == "New Parcel")

        // Multiagent intent parked on preserve; cleared on
        // non-preserve, with label.
        let c4 = MacVoiceDetachController537()
        guard let h4b = attached(c4, spec: .multiagent(callId: "call-7"))
        else { return failures + ["attach5"] }
        _ = c4.onDisconnected(preserveIntent: true)
        check("multiagentParked",
              c4.pendingMultiagentForRejoin == .multiagent(callId: "call-7")
              && !c4.spatialJoinDesired)
        guard let h5 = attached(c4, spec: .multiagent(callId: "call-8"))
        else { return failures + ["attach6"] }
        c4.setActiveCallLabel("Call")
        let r5 = c4.onDisconnected(preserveIntent: false)
        check("nonPreserveClears", r5.detached == h5
              && c4.pendingMultiagentForRejoin == nil
              && !c4.spatialJoinDesired && c4.activeCallLabel == nil)

        // Two outstanding detached leaves: neither obligation
        // is lost; each completes independently.
        check("firstObligationKept",
              c4.completeDetachedLeave(h4b) == .reassertedIdle
              && c4.leaveInFlight)

        // Detached leave failure: recorded, not thrown, idle
        // already committed, obligation discharged.
        check("leaveFailureRecorded",
              c4.completeDetachedLeave(h5, failure: "boom")
                  == .failedRecorded("boom"))
        check("leaveFailureKept", c4.lastLeaveFailure == "boom"
              && c4.state == .idle && !c4.leaveInFlight)

        // No-session disconnect: no leave launched/owed.
        let c5 = MacVoiceDetachController537()
        let r6 = c5.onDisconnected(preserveIntent: false)
        check("noSessionNoLeave", r6.plan == .none && !c5.leaveInFlight)

        // macOS multi-window: closing one of two windows does
        // not detach; closing the last does, exactly once.
        let c6 = MacVoiceDetachController537()
        c6.noteVoiceWindowOpened(); c6.noteVoiceWindowOpened()
        guard attached(c6) != nil else { return failures + ["attach7"] }
        check("closeOneWindowKeepsSession",
              c6.noteVoiceWindowClosed() == nil && c6.active != nil)
        let r7 = c6.noteVoiceWindowClosed()
        check("closeLastWindowDetaches", r7?.detached != nil
              && c6.active == nil && !c6.leaveMenuItemEnabled)
        return failures
    }
}

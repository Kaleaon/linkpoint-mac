import Foundation

// Pinned vectors for MacIceRestart545 (mirror cycle 545,
// Android PR #371). Pure values; no live session, no
// socket, no peer connection is created by these vectors.

enum MacIceRestart545TestVectors {
    typealias P = MacIceRestart545

    static let constantsOK =
        P.trickleFlushIntervalMs == 150
        && P.iceDisconnectGraceMs == 5_000
        && P.iceGatheringTimeoutMs == 15_000
        && P.voiceServerType == "webrtc"
        && P.signalingCap == "VoiceSignalingRequest"

    static let gridVectors: [(String?, String?, P.GridTransition)] = [
        (nil, "agni", .initialAdopt(next: "agni")),
        ("", " Agni ", .initialAdopt(next: "agni")),
        ("agni", "AGNI", .sameGridPreserve(key: "agni")),
        (" agni", "agni ", .sameGridPreserve(key: "agni")),
        ("agni", "aditi", .crossGridReset(previous: "agni", next: "aditi")),
        ("agni", "", .rejectedBlankTarget(previous: "agni")),
        ("agni", nil, .rejectedBlankTarget(previous: "agni")),
        (nil, "  ", .rejectedBlankTarget(previous: nil)),
    ]

    static var gridOK: Bool {
        gridVectors.allSatisfy { P.gridTransition(previous: $0.0, next: $0.1) == $0.2 }
    }

    static var intentOK: Bool {
        let keep = P.intentOutcome(.eventQueueGoneExhausted)
        let same = P.intentOutcome(.sameGridReconnect)
        let logout = P.intentOutcome(.explicitLogout)
        let leave = P.intentOutcome(.manualLeaveVoice)
        let cross = P.intentOutcome(.crossGridSwitch)
        return keep == same
            && keep.preserveRejoinIntent && keep.preserveChannelLabel
            && keep.preserveMultiagentCall && keep.clearPendingOutgoing
            && logout == leave && leave == cross
            && !logout.preserveRejoinIntent && !logout.preserveChannelLabel
            && !logout.preserveMultiagentCall && logout.clearPendingOutgoing
    }

    static var preservedWindowOK: Bool {
        P.preservedIntentUsable(
            preservedAtMs: 1_000, nowMs: 1_000 + P.preservedIntentWindowMs,
            preservedGrid: "agni", reconnectGrid: "AGNI")
            && !P.preservedIntentUsable(
                preservedAtMs: 1_000, nowMs: 1_001 + P.preservedIntentWindowMs,
                preservedGrid: "agni", reconnectGrid: "agni")
            && !P.preservedIntentUsable(
                preservedAtMs: 1_000, nowMs: 2_000,
                preservedGrid: "agni", reconnectGrid: "aditi")
            && !P.preservedIntentUsable(
                preservedAtMs: 2_000, nowMs: 1_000,
                preservedGrid: "agni", reconnectGrid: "agni")
    }

    static var schedulerOK: Bool {
        var s = P.Scheduler()
        guard s.request(state: .connecting, isSessionOwner: true)
            == .ignoredNotConnected(state: .connecting),
            s.request(state: .connected, isSessionOwner: false)
            == .ignoredNotSessionOwner,
            s.request(state: .connected, isSessionOwner: true)
            == .startAttempt(epoch: 1),
            s.request(state: .connected, isSessionOwner: true)
            == .coalescedIntoInFlight(epoch: 1),
            s.request(state: .connected, isSessionOwner: true)
            == .coalescedIntoInFlight(epoch: 1),
            s.isCurrent(epoch: 1, peerMatches: true),
            !s.isCurrent(epoch: 1, peerMatches: false),
            !s.isCurrent(epoch: 2, peerMatches: true)
        else { return false }
        // Recovered: the coalesced follow-up is dropped.
        guard s.finish(epoch: 1, iceReconnected: true,
                       state: .connected, isSessionOwner: true) == nil,
            s.inFlightEpoch == nil
        else { return false }
        // Still down: exactly one follow-up attempt.
        guard s.request(state: .connected, isSessionOwner: true)
            == .startAttempt(epoch: 2),
            s.request(state: .connected, isSessionOwner: true)
            == .coalescedIntoInFlight(epoch: 2),
            s.finish(epoch: 2, iceReconnected: false,
                     state: .connected, isSessionOwner: true)
            == .startAttempt(epoch: 3),
            s.finish(epoch: 2, iceReconnected: false,
                     state: .connected, isSessionOwner: true) == nil
        else { return false }
        return true
    }

    static var sequenceOK: Bool {
        let seq = P.restartSequence
        func before(_ a: P.Step, _ b: P.Step) -> Bool {
            guard let i = seq.firstIndex(of: a), let j = seq.firstIndex(of: b)
            else { return false }
            return i < j
        }
        return seq.count == 14
            && before(.clearStalePendingCandidates, .restartIceBestEffort)
            && before(.createOfferIceRestart, .mungeOpusSdp)
            && before(.mungeOpusSdp, .setLocalDescription)
            && before(.setLocalDescription, .reofferToSignalingCap)
            && before(.validateAnswer, .verifySamePeerStillConnected)
            && before(.verifySamePeerStillConnected, .setRemoteDescription)
            && before(.setRemoteDescription, .restartTrickleFlush)
    }

    static var eligibilityOK: Bool {
        let ok = P.Preconditions(
            state: .connected, remoteDescriptionSet: true,
            viewerSession: "sess", signalingCapUrl: "https://example.invalid/cap")
        var noSession = ok; noSession.viewerSession = "  "
        var noCap = ok; noCap.signalingCapUrl = nil
        var early = ok; early.remoteDescriptionSet = false
        var down = ok; down.state = .failed
        return P.eligibility(ok) == .eligible
            && P.eligibility(noSession) == .escalate(.missingViewerSession)
            && P.eligibility(noCap) == .escalate(.missingSignalingCap)
            && P.eligibility(early) == .remoteDescriptionNotSet
            && P.eligibility(down) == .notConnected
    }

    static var reofferOK: Bool {
        guard let f = P.reofferFields(viewerSession: " sess ", mungedOfferSdp: "v=0")
        else { return false }
        return f.viewerSession == "sess" && f.voiceServerType == "webrtc"
            && f.jsepType == "offer" && f.jsepSdp == "v=0"
            && P.reofferFields(viewerSession: "", mungedOfferSdp: "v=0") == nil
            && P.reofferFields(viewerSession: "s", mungedOfferSdp: " ") == nil
            && P.validateAnswer(type: "answer", sdp: "v=0") == nil
            && P.validateAnswer(type: nil, sdp: "v=0") == nil
            && P.validateAnswer(type: "answer", sdp: " ") == .answerRejectedOrBlank
            && P.validateAnswer(type: "offer", sdp: "v=0") == .answerWrongType("offer")
    }

    static var trickleOK: Bool {
        P.effectiveGatheringTimeoutMs(requested: 0) == 15_000
            && P.effectiveGatheringTimeoutMs(requested: -5) == 15_000
            && P.effectiveGatheringTimeoutMs(requested: 2_000) == 2_000
            && P.trickleOutcome(gatheringComplete: true, elapsedMs: 99_000,
                                requestedTimeoutMs: 15_000) == .gatheringComplete
            && P.trickleOutcome(gatheringComplete: false, elapsedMs: 14_999,
                                requestedTimeoutMs: 15_000) == .keepPolling
            && P.trickleOutcome(gatheringComplete: false, elapsedMs: 15_000,
                                requestedTimeoutMs: 15_000) == .gatheringTimedOut
            && P.trickleOutcome(gatheringComplete: false, elapsedMs: 15_000,
                                requestedTimeoutMs: 0) == .gatheringTimedOut
    }

    static var escalationOK: Bool {
        let user = P.PreservedUserState(
            microphoneMuted: true, pushToTalkEnabled: true,
            listenOnly: false, perPeerVolumes: ["peer-a": 0.5])
        return P.escalation(for: .graceExpired, cancelled: false, preserving: user)
            == .reprovisionPreserving(user)
            && P.escalation(for: .answerRejectedOrBlank, cancelled: true, preserving: user)
            == .propagateCancellation
            && P.escalation(for: nil, cancelled: false, preserving: user) == nil
    }

    static var shellOK: Bool {
        let idle = P.shellSurface(state: .connected, restartInFlight: false, isKeyWindow: true)
        let busy = P.shellSurface(state: .connected, restartInFlight: true, isKeyWindow: true)
        let other = P.shellSurface(state: .connected, restartInFlight: true, isKeyWindow: false)
        let off = P.shellSurface(state: .idle, restartInFlight: false, isKeyWindow: true)
        return idle.menuItemTitle == "Reconnect Voice" && idle.menuItemEnabled
            && idle.statusText == "Voice connected" && !idle.announceOncePerEpisode
            && !busy.menuItemEnabled && busy.statusText == "Voice reconnecting…"
            && busy.announceOncePerEpisode && !other.announceOncePerEpisode
            && !off.menuItemEnabled && off.statusText == "Voice off"
    }

    static var allOK: Bool {
        constantsOK && gridOK && intentOK && preservedWindowOK
            && schedulerOK && sequenceOK && eligibilityOK
            && reofferOK && trickleOK && escalationOK && shellOK
    }
}

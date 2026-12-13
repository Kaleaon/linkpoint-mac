import Foundation

// Mirror cycle 507 (macOS): Android PR #380
// disconnect ordering. Vectors pin kick ordering +
// effects, retained remember, LOCAL auto-reconnect
// credentials, the 45 s reconnect-attempt wait,
// explicit-clear status labels, and refcounted
// activity assertions.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacDisconnectOrdering507TestVectors {
    static func pinnedVectors507() -> [String: Bool] {
        typealias P = MacDisconnectOrdering507
        var out: [String: Bool] = [:]

        out["noticeBeforeTeardown"] =
            P.kickSequence == [.emitNotice, .teardown]
        out["kickReasonBlank"] = P.kickReason("") == P.defaultKickReason
            && P.kickReason("  \n") == P.defaultKickReason
        out["kickReasonKept"] =
            P.kickReason("Region restart") == "Region restart"
        let kick = P.kickEffects()
        out["kickStopsReconnect"] = kick.lastDisconnectWasKick
            && !kick.userWantsConnected && kick.cancelAutoReconnect
            && kick.stopStatusSurface
            && !kick.clearRetainedCredentials

        var retained = P.RetainedLogin507()
        retained.retain(gridKey: "agni", name: "Joe Resident",
                        secret: "s", remember: false)
        out["rememberRetainedFalse"] =
            retained.userWantsConnected && !retained.reconnectRemember
        retained.retain(gridKey: "agni", name: "Joe Resident",
                        secret: "s", remember: true)
        out["rememberRetainedTrue"] = retained.reconnectRemember
        out["clearOnLogout"] = retained.clearOnLogoutOrSwitch()
            && !retained.userWantsConnected
            && retained.secret.isEmpty && !retained.remember
            && retained.gridKey == "agni"
            && retained.name == "Joe Resident"

        out["canReconnectSecret"] = P.canAutoReconnectCredentials(
            gridKey: "agni", name: "Joe", secret: "s",
            hasLocalSecret: false)
        out["canReconnectNoSecret"] = !P.canAutoReconnectCredentials(
            gridKey: "agni", name: "Joe", secret: "",
            hasLocalSecret: false)
        out["canReconnectLocalSecret"] = P.canAutoReconnectCredentials(
            gridKey: "local", name: "Joe", secret: "",
            hasLocalSecret: true)
        out["canReconnectLocalSecretWrongGrid"] =
            !P.canAutoReconnectCredentials(
                gridKey: "agni", name: "Joe", secret: "",
                hasLocalSecret: true)
        out["canReconnectNilGrid"] = !P.canAutoReconnectCredentials(
            gridKey: nil, name: "Joe", secret: "s",
            hasLocalSecret: true)
        out["canReconnectBlankName"] = !P.canAutoReconnectCredentials(
            gridKey: "local", name: "  ", secret: "",
            hasLocalSecret: true)

        func decide(_ state: P.AttemptState, _ ui: P.AttemptLoginUi,
                    _ waited: Int64, _ wants: Bool = true,
                    timeout: Int64 = P.reconnectAttemptTimeoutMs,
                    poll: Int64 = P.reconnectPollIntervalMs
        ) -> P.AttemptDecision {
            P.reconnectAttemptDecision(
                state: state, loginUi: ui, waitedMs: waited,
                userWantsConnected: wants,
                timeoutMs: timeout, pollIntervalMs: poll)
        }
        out["attemptConstants"] = P.reconnectAttemptTimeoutMs == 45_000
            && P.reconnectPollIntervalMs == 500
        out["attemptConnected"] =
            decide(.connected, .working, 0) == .connected
        out["attemptConnectedBeatsTimeout"] =
            decide(.connected, .working, 45_000) == .connected
        out["attemptMfaAborts"] =
            decide(.connecting, .needsMfa, 1_000) == .abortForMfa
        out["attemptMfaBeatsTimeout"] =
            decide(.connecting, .needsMfa, 45_000) == .abortForMfa
        out["attemptFailedRetry"] =
            decide(.disconnected, .failed, 1_000) == .retry
        out["attemptFailedNotDisconnectedWaits"] =
            decide(.connecting, .failed, 1_000) == .keepWaiting
        out["attemptWaits"] =
            decide(.connecting, .working, 44_500) == .keepWaiting
        out["attemptTimeoutCleanup"] =
            decide(.connecting, .working, 45_000) == .retryAfterCleanup
        out["attemptRevokedCleanup"] =
            decide(.connecting, .working, 1_000, false)
                == .retryAfterCleanup
        out["attemptInvalidPollCleanup"] =
            decide(.connecting, .working, 0, true, poll: 0)
                == .retryAfterCleanup
        out["attemptInvalidTimeoutCleanup"] =
            decide(.connecting, .working, 0, true, timeout: 0)
                == .retryAfterCleanup

        let prev = P.StatusLabels(status: "Connected",
                                  nowPlaying: "Song",
                                  voiceCallLabel: "Call")
        out["labelsRetainOnNil"] = P.resolveLabels(
            previous: prev, status: nil, clearStatus: false,
            nowPlaying: nil, clearNowPlaying: false,
            voiceCallLabel: nil, clearVoiceCallLabel: false) == prev
        out["labelsExplicitClear"] = P.resolveLabels(
            previous: prev, status: nil, clearStatus: true,
            nowPlaying: nil, clearNowPlaying: true,
            voiceCallLabel: nil, clearVoiceCallLabel: true)
            == P.StatusLabels()
        out["labelsBlankClears"] = P.resolveLabels(
            previous: prev, status: " ", clearStatus: false,
            nowPlaying: "", clearNowPlaying: false,
            voiceCallLabel: "Call", clearVoiceCallLabel: false)
            == P.StatusLabels(status: nil, nowPlaying: nil,
                              voiceCallLabel: "Call")
        out["labelsReconnectingOverride"] = P.resolveLabels(
            previous: prev, status: P.reconnectingStatus,
            clearStatus: false, nowPlaying: nil,
            clearNowPlaying: true, voiceCallLabel: nil,
            clearVoiceCallLabel: true).status == "Reconnecting…"

        var activity = P.ActivityAssertions()
        out["activityFirstAcquireBegins"] =
            activity.acquire(reason: "session_reconnecting")
            && activity.isHeld
        out["activityOverlapSameReason"] =
            !activity.acquire(reason: "session_reconnecting")
            && activity.activeReasons == ["session_reconnecting"]
        out["activityReleaseOneKeepsHeld"] =
            !activity.release(reason: "session_reconnecting")
            && activity.isHeld
        out["activityLastReleaseEnds"] =
            activity.release(reason: "session_reconnecting")
            && !activity.isHeld
        out["activityUnmatchedReleaseNoOp"] =
            !activity.release(reason: "session_reconnecting")
            && !activity.isHeld
        var blank = P.ActivityAssertions()
        _ = blank.acquire(reason: "  ")
        out["activityBlankReason"] =
            blank.activeReasons == ["handshake"]
            && blank.release(reason: "")

        return out
    }
}

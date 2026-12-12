import Foundation

// Mirror cycle 482 pinned vectors: voice-call
// persistence + incoming calls (Android PR #217;
// PR #199 was tooling-only). Pure Foundation; verified
// on this VM by the python mirror in
// docs/MIRROR-CYCLE-482.md (no Xcode —
// UNVERIFIED-ON-APPLE).

enum MacVoiceCallNotificationPolicyTestVectors {
    static func pinnedVectors482() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacVoiceCallNotificationPolicy
        let sid = UUID(
            uuidString: "00112233-4455-6677-8899-aabbccddeeff")!
        let caller = UUID(
            uuidString: "ffeeddcc-bbaa-9988-7766-554433221100")!

        out["constants"] = P.ringTimeoutMs == 45_000
            && P.acceptInvitationMethod == "accept invitation"
            && P.declineInvitationMethod
                == "decline invitation"
            && P.audioInputEntitlement
                == "com.apple.security.device.audio-input"
            && P.microphoneUsageKey
                == "NSMicrophoneUsageDescription"

        // Label precedences (both Android variants).
        let direct = MacIncomingVoiceCall(
            callId: "c1", sessionId: sid, callerId: caller,
            callerName: "Ada", sessionName: "Ada session")
        out["labelSessionFirst"] =
            direct.label == "Ada session"
        out["titleCallerFirst"] =
            direct.displayTitle == "Ada"
        let group = MacIncomingVoiceCall(
            callId: "c2", sessionId: sid, callerName: "Ada",
            sessionName: "Builders", isGroupCall: true)
        out["groupLabel"] = group.label == "Builders"
            && group.displayTitle == "Builders"
        let placeholder = MacIncomingVoiceCall(
            callId: "c3", sessionId: sid, callerName: "—")
        out["placeholderLabel"] =
            placeholder.label == "Voice Call"
            && placeholder.displayTitle == "Voice Call"
        out["inlinePair"] = !direct.hasInlineChannel
            && MacIncomingVoiceCall(
                callId: "c4", sessionId: sid,
                channelUri: "https://x",
                channelCredentials: "cred").hasInlineChannel
            && !MacIncomingVoiceCall(
                callId: "c5", sessionId: sid,
                channelUri: "https://x").hasInlineChannel

        // Ring gate.
        out["ringGate"] = P.shouldRing(
                voiceFlagged: true, senderIsSelf: false,
                senderIsLinden: false,
                senderVoiceMuted: false,
                groupVoiceMuted: false)
            && !P.shouldRing(
                voiceFlagged: true, senderIsSelf: true,
                senderIsLinden: false,
                senderVoiceMuted: false,
                groupVoiceMuted: false)
            && !P.shouldRing(
                voiceFlagged: false, senderIsSelf: false,
                senderIsLinden: false,
                senderVoiceMuted: false,
                groupVoiceMuted: false)
            && !P.shouldRing(
                voiceFlagged: true, senderIsSelf: false,
                senderIsLinden: false,
                senderVoiceMuted: true,
                groupVoiceMuted: false)
            && P.shouldRing(
                voiceFlagged: true, senderIsSelf: false,
                senderIsLinden: true,
                senderVoiceMuted: true,
                groupVoiceMuted: false)
            && !P.shouldRing(
                voiceFlagged: true, senderIsSelf: false,
                senderIsLinden: true,
                senderVoiceMuted: false,
                groupVoiceMuted: true)
        out["voiceFlagged"] = P.voiceFlagged(
                hasVoiceChannelInfo: false,
                hasVoiceCredentials: false,
                voiceEnabled: true, voiceCall: false,
                channelUri: "")
            && P.voiceFlagged(
                hasVoiceChannelInfo: false,
                hasVoiceCredentials: false,
                voiceEnabled: false, voiceCall: false,
                channelUri: " https://x ")
            && !P.voiceFlagged(
                hasVoiceChannelInfo: false,
                hasVoiceCredentials: false,
                voiceEnabled: false, voiceCall: false,
                channelUri: "  ")
        out["activeLabel"] =
            P.resolvedActiveLabel(explicit: "Ada",
                                  isLocal: false) == "Ada"
            && P.resolvedActiveLabel(explicit: " ",
                                     isLocal: true)
                == "Spatial Voice"
            && P.resolvedActiveLabel(explicit: nil,
                                     isLocal: false)
                == "Voice Call"

        // Lifecycle: invite, replace, timeout once.
        var life = MacIncomingCallLifecycle()
        out["invite"] = life.invite(direct, nowMs: 1_000)
            == [.showIncoming(direct)]
            && life.deadlineMs == 46_000
        out["noEarlyTimeout"] =
            life.tick(nowMs: 45_999).isEmpty
        out["replace"] = life.invite(group, nowMs: 2_000)
            == [.showIncoming(group)]
            && life.ringing == group
            && life.deadlineMs == 47_000
        out["timeout"] = life.tick(nowMs: 47_000)
            == [.dismissIncoming, .timedOut(group)]
            && life.tick(nowMs: 48_000).isEmpty

        // Reject: event + decline POST, id-matched.
        var life2 = MacIncomingCallLifecycle()
        _ = life2.invite(direct, nowMs: 0)
        out["rejectMismatch"] =
            life2.reject(callId: "nope").isEmpty
            && life2.ringing == direct
        out["reject"] = life2.reject(callId: "c1")
            == [.dismissIncoming, .rejected(direct),
                .postDecline(sessionId: sid)]

        // Accept inline: exactly one accept POST + join.
        let inline = MacIncomingVoiceCall(
            callId: "c6", sessionId: sid, callerName: "Ada",
            channelUri: "https://x",
            channelCredentials: "cred")
        var life3 = MacIncomingCallLifecycle()
        _ = life3.invite(inline, nowMs: 0)
        out["acceptInline"] = life3.beginAccept(callId: nil)
            == [.dismissIncoming,
                .postAccept(sessionId: sid),
                .join(channelUri: "https://x",
                      credentials: "cred", label: "Ada")]

        // Accept unresolved: retained, failure restores
        // ringing before deadline, times out after.
        var life4 = MacIncomingCallLifecycle()
        _ = life4.invite(direct, nowMs: 0)
        out["acceptResolve"] =
            life4.beginAccept(callId: "c1")
                == [.dismissIncoming,
                    .resolveCredentials(direct)]
            && life4.resolving == direct
        out["resolveFailRestores"] =
            life4.completeResolve(channelUri: nil,
                                  credentials: nil,
                                  nowMs: 10_000)
                == [.acceptFailedRestored(direct),
                    .showIncoming(direct)]
            && life4.ringing == direct
        _ = life4.beginAccept(callId: nil)
        out["resolveOk"] = life4.completeResolve(
                channelUri: "https://y",
                credentials: "c2", nowMs: 20_000)
            == [.join(channelUri: "https://y",
                      credentials: "c2",
                      label: "Ada")]
        var life5 = MacIncomingCallLifecycle()
        _ = life5.invite(direct, nowMs: 0)
        _ = life5.beginAccept(callId: nil)
        out["resolveFailLate"] = life5.completeResolve(
                channelUri: " ", credentials: nil,
                nowMs: 45_000) == [.timedOut(direct)]

        // Clear silent; disabled timeout never fires.
        var life6 = MacIncomingCallLifecycle()
        _ = life6.invite(direct, nowMs: 0)
        out["clearSilent"] =
            life6.clear() == [.dismissIncoming]
            && life6.ringing == nil
        var life7 = MacIncomingCallLifecycle(
            ringTimeoutMs: 0)
        _ = life7.invite(direct, nowMs: 0)
        out["timeoutDisabled"] = life7.deadlineMs == nil
            && life7.tick(nowMs: 999_999).isEmpty

        // Persistence surface.
        typealias S = MacVoicePersistencePolicy
        let live = S.surface(
            phase: .connected, label: "Ada", muted: false,
            microphone: .authorized,
            entitlementPresent: true,
            usageDescriptionPresent: true,
            notificationsAuthorized: true,
            appActiveWithVisibleWindow: false)
        out["surfaceLive"] = live.holdProcessActivity
            && live.captureAllowed && !live.listenOnly
            && live.postBanner && !live.showInAppCard
            && live.showDockBadge && live.showMenuBarStatus
            && live.muteActionLabel == "Mute"
            && live.title == "Ada" && live.body == "Connected"
        let denied = S.surface(
            phase: .connecting, label: nil, muted: true,
            microphone: .denied,
            entitlementPresent: true,
            usageDescriptionPresent: true,
            notificationsAuthorized: false,
            appActiveWithVisibleWindow: true)
        out["surfaceListenOnly"] = denied.listenOnly
            && !denied.captureAllowed
            && !denied.promptForMicrophone
            && denied.showInAppCard && !denied.postBanner
            && denied.muteActionLabel == "Unmute"
            && denied.title == "Voice call active"
            && denied.body == "Connecting… • Listen-only"
        let noEnt = S.surface(
            phase: .connected, label: "Ada", muted: false,
            microphone: .authorized,
            entitlementPresent: false,
            usageDescriptionPresent: true,
            notificationsAuthorized: true,
            appActiveWithVisibleWindow: false)
        out["surfaceNoEntitlement"] = noEnt.listenOnly
            && !noEnt.captureAllowed
        let prompt = S.surface(
            phase: .connected, label: "Ada", muted: true,
            microphone: .notDetermined,
            entitlementPresent: true,
            usageDescriptionPresent: true,
            notificationsAuthorized: true,
            appActiveWithVisibleWindow: false,
            mediaPlaying: true, nowPlaying: "Song")
        out["surfacePrompt"] = prompt.promptForMicrophone
            && prompt.listenOnly
            && prompt.body
                == "Connected • Listen-only • Song"
        let idle = S.surface(
            phase: .idle, label: "Ada", muted: false,
            microphone: .authorized,
            entitlementPresent: true,
            usageDescriptionPresent: true,
            notificationsAuthorized: true,
            appActiveWithVisibleWindow: false)
        out["surfaceIdle"] = !idle.holdProcessActivity
            && !idle.postBanner && idle.muteActionLabel == nil
        out["captureFallback"] =
            S.captureStartFallback(captureWasAllowed: true)
            && !S.captureStartFallback(
                captureWasAllowed: false)
        let inc = S.incomingSurface(
            notificationsAuthorized: false,
            appActiveWithVisibleWindow: false)
        out["incomingNoNotifAuth"] = !inc.banner
            && !inc.inAppCard && inc.dockBadge && inc.menuBar
        let inc2 = S.incomingSurface(
            notificationsAuthorized: true,
            appActiveWithVisibleWindow: true)
        out["incomingActiveWindow"] = !inc2.banner
            && inc2.inAppCard

        return out
    }
}

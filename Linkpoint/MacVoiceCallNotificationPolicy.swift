import Foundation

// MARK: - Voice call persistence + incoming calls (482)
//
// Android PR #199 is tooling-only (centralize Filament
// matc setup / align CI, publish, hook gates; merge
// 42733e40ce77c8e8287b1cd02b85dd3b50ef9d50) — no viewer
// semantics to mirror. Per the cycle brief this leg
// falls through to PR #217 "feat(voice): add microphone
// FGS persistence and incoming call notifications"
// (merge 7cb87b7900366cfc500d4460e15c60d07f83038a, head
// cba70c3d62aae5b8b71a0df12037d8b67bd7e570; 14 files read
// via PAT gh.py/gh_fetch: VoiceTypes, VoiceController,
// ViewerSession, ViewerService, VoiceCallNotifications,
// VoiceCallActionReceiver, ViewerHost, VoiceUi, tests).
//
// Android semantics mirrored:
//  * IncomingVoiceCall (callId, sessionId, callerId/name,
//    sessionName, channelUri/credentials, isGroupCall,
//    receivedAtMs); channelInfo only when BOTH uri and
//    credentials are non-blank.
//  * Invite detection on ChatterBoxInvitation: voice
//    flagged (voice_channel_info, voice_credentials /
//    voice_info at top level or under session_info,
//    voice_enabled, voice_call, or a bare channel_uri)
//    AND sender is not self AND sender/group not muted
//    for VOICE_CHAT (Linden senders exempt from the
//    sender mute). A new invite replaces the old one.
//  * 45 s ring timeout -> IncomingCallTimedOut, only if
//    the callId still matches; timeout <= 0 disables.
//  * Accept: inline credentials join directly, otherwise
//    resolve via ChatSessionRequest "accept invitation"
//    (voice_channel_info, or voice_credentials /
//    voice_info channel_uri+channel_credentials).
//    Reject: IncomingCallRejected + "decline invitation".
//    Clear (logout/teardown): silent, no event.
//  * Active-call label: explicit non-blank label wins,
//    else "Spatial Voice" (local) / "Voice Call"
//    (multiagent); cleared only on clearSpatialIntent
//    leaves. Accept label prefers group session name,
//    then caller (not the "—" placeholder), then
//    session name, then "Voice Call".
//  * Mic persistence: while voice is connecting or
//    connected, promote capture only with RECORD_AUDIO;
//    listen-only otherwise; a SecurityException on
//    promotion strips the mic type and retries instead
//    of failing. Active-call surface shows label,
//    Connecting…/Connected, Listen-only or Muted, and
//    Mute/Unmute + Hang Up actions; incoming surface is
//    high-priority with Accept/Reject and tap-to-open
//    the voice UI; both dismiss on answer/reject/
//    timeout/logout.
//
// macOS translation, desktop parameters only (never an
// iOS copy, never a fake foreground service): there is
// no FGS on macOS and the app is not killed for being
// inactive — persistence is (a) the sandbox audio-input
// entitlement + NSMicrophoneUsageDescription (both were
// ABSENT in this repo; added this cycle — without them
// a sandboxed Mac app cannot capture at all), (b) TCC
// microphone authorization (denied/restricted =
// listen-only, exactly Android's no-permission branch;
// notDetermined = prompt on first capture attempt, not
// at ring time), (c) a ProcessInfo activity assertion
// (.userInitiated, App Nap prevention) held while a
// call is connecting/connected so an occluded or
// menu-bar-only app keeps its audio IO, and (d)
// UNUserNotificationCenter categories with Accept/
// Reject and Mute/Hang Up actions plus Dock badge /
// menu-bar status, because a Mac user may be in another
// app with every Linkpoint window occluded. When the
// app is active with a visible window the in-app
// Accept/Reject card is the surface and no banner is
// posted (Android posts unconditionally; a desktop
// banner over the ringing window would be noise).
// Notification authorization denied never blocks the
// call: Dock badge + menu-bar + in-app card remain.
// Transport (ChatterBoxInvitation parse, ChatSession-
// Request POST, WebRTC join, TCC/UNUserNotification-
// Center/ProcessInfo calls) is base/host owned; this
// file is the pure shell policy it satisfies.
//
// Android defects noted, NOT copied:
//  * acceptIncomingCall clears the ringing call BEFORE
//    resolving credentials; a failed/blank resolve
//    loses the call silently (no event, no way to
//    retry). Here beginAccept retains the call in a
//    resolving state; a failed resolve restores ringing
//    if the deadline has not passed, else times out.
//  * acceptIncomingVoiceCall posts "accept invitation"
//    fire-and-forget when channelUri is non-blank AND
//    the resolver posts it again when credentials are
//    blank — a duplicate ChatSessionRequest. Here the
//    accept POST is emitted exactly once (inline path
//    or resolve path, never both).
//  * Three different label precedences (VoiceTypes.
//    label: session before caller; notification title
//    and accept label: caller before session). Pinned
//    as two named functions below so the host picks
//    deliberately instead of inheriting drift.
//  * Replacing a ringing invite emits no event for the
//    replaced call; activeCallLabel survives leaves
//    without clearSpatialIntent. Both pinned.

struct MacIncomingVoiceCall: Equatable {
    var callId: String
    var sessionId: UUID
    var callerId: UUID? = nil
    var callerName: String = ""
    var sessionName: String = ""
    var channelUri: String = ""
    var channelCredentials: String = ""
    var isGroupCall: Bool = false
    var receivedAtMs: Int64 = 0

    private func nonBlank(_ s: String) -> Bool {
        !s.trimmingCharacters(in: .whitespaces).isEmpty
    }
    private var callerUsable: Bool {
        nonBlank(callerName) && callerName != "—"
    }

    /// VoiceTypes.label precedence: group session, then
    /// session, then caller, then "Voice Call".
    var label: String {
        if isGroupCall && nonBlank(sessionName) {
            return sessionName
        }
        if nonBlank(sessionName) { return sessionName }
        if callerUsable { return callerName }
        return "Voice Call"
    }

    /// Notification title / accept-label precedence:
    /// group session, then caller, then session.
    var displayTitle: String {
        if isGroupCall && nonBlank(sessionName) {
            return sessionName
        }
        if callerUsable { return callerName }
        if nonBlank(sessionName) { return sessionName }
        return "Voice Call"
    }

    /// Inline credentials usable only as a pair.
    var hasInlineChannel: Bool {
        nonBlank(channelUri) && nonBlank(channelCredentials)
    }
}

enum MacVoiceCallNotificationPolicy {
    static let ringTimeoutMs: Int64 = 45_000
    static let spatialVoiceLabel = "Spatial Voice"
    static let voiceCallLabel = "Voice Call"
    static let acceptInvitationMethod = "accept invitation"
    static let declineInvitationMethod = "decline invitation"
    static let chatSessionRequestCap = "ChatSessionRequest"

    // UNUserNotificationCenter identifiers (host
    // registers the categories once at launch).
    static let incomingCategoryId =
        "app.linkpoint.mac.voice.incoming-call"
    static let activeCategoryId =
        "app.linkpoint.mac.voice.active-call"
    static let acceptActionId =
        "app.linkpoint.mac.voice.accept"
    static let rejectActionId =
        "app.linkpoint.mac.voice.reject"
    static let toggleMuteActionId =
        "app.linkpoint.mac.voice.toggle-mute"
    static let hangUpActionId =
        "app.linkpoint.mac.voice.hang-up"
    static let openVoiceUiActionId =
        "app.linkpoint.mac.voice.open-ui"
    static let incomingNotificationId =
        "app.linkpoint.mac.voice.incoming"
    static let activeNotificationId =
        "app.linkpoint.mac.voice.active"

    // Sandbox/TCC prerequisites, added this cycle.
    static let audioInputEntitlement =
        "com.apple.security.device.audio-input"
    static let microphoneUsageKey =
        "NSMicrophoneUsageDescription"

    /// ChatterBoxInvitation voice-flag derivation.
    static func voiceFlagged(hasVoiceChannelInfo: Bool,
                             hasVoiceCredentials: Bool,
                             voiceEnabled: Bool,
                             voiceCall: Bool,
                             channelUri: String) -> Bool {
        hasVoiceChannelInfo || hasVoiceCredentials
            || voiceEnabled || voiceCall
            || !channelUri.trimmingCharacters(
                in: .whitespaces).isEmpty
    }

    /// Ring gate: flagged, not self, not voice-muted
    /// (Linden senders exempt from the sender mute).
    static func shouldRing(voiceFlagged: Bool,
                           senderIsSelf: Bool,
                           senderIsLinden: Bool,
                           senderVoiceMuted: Bool,
                           groupVoiceMuted: Bool) -> Bool {
        guard voiceFlagged, !senderIsSelf else {
            return false
        }
        if !senderIsLinden && senderVoiceMuted {
            return false
        }
        return !groupVoiceMuted
    }

    /// Join label resolution (VoiceController.join).
    static func resolvedActiveLabel(explicit: String?,
                                    isLocal: Bool) -> String {
        if let explicit,
           !explicit.trimmingCharacters(
               in: .whitespaces).isEmpty {
            return explicit
        }
        return isLocal ? spatialVoiceLabel : voiceCallLabel
    }
}

// MARK: - Incoming-call lifecycle

struct MacIncomingCallLifecycle: Equatable {
    private(set) var ringing: MacIncomingVoiceCall? = nil
    private(set) var resolving: MacIncomingVoiceCall? = nil
    private(set) var deadlineMs: Int64? = nil
    var ringTimeoutMs: Int64 =
        MacVoiceCallNotificationPolicy.ringTimeoutMs

    enum Event: Equatable {
        case showIncoming(MacIncomingVoiceCall)
        case dismissIncoming
        case timedOut(MacIncomingVoiceCall)
        case rejected(MacIncomingVoiceCall)
        /// POST ChatSessionRequest "decline invitation".
        case postDecline(sessionId: UUID)
        /// POST "accept invitation" exactly once, then
        /// join with the inline/resolved channel.
        case postAccept(sessionId: UUID)
        case join(channelUri: String,
                  credentials: String, label: String)
        case resolveCredentials(MacIncomingVoiceCall)
        case acceptFailedRestored(MacIncomingVoiceCall)
    }

    /// New invite replaces any ringing one (Android
    /// semantics; no event for the replaced call).
    mutating func invite(_ call: MacIncomingVoiceCall,
                         nowMs: Int64) -> [Event] {
        ringing = call
        resolving = nil
        deadlineMs = ringTimeoutMs > 0
            ? nowMs + ringTimeoutMs : nil
        return [.showIncoming(call)]
    }

    /// Ring deadline tick; expiry only for the call
    /// still ringing (a replaced/accepted callId never
    /// times out from a stale timer).
    mutating func tick(nowMs: Int64) -> [Event] {
        guard let call = ringing, let deadline = deadlineMs,
              nowMs >= deadline else { return [] }
        ringing = nil
        deadlineMs = nil
        return [.dismissIncoming, .timedOut(call)]
    }

    /// Accept tap (notification action, in-app card, or
    /// menu). Inline pair: one accept POST + join.
    /// Otherwise retain the call and ask the host to
    /// resolve — the Android clear-before-resolve loss
    /// is not copied.
    mutating func beginAccept(callId: String?) -> [Event] {
        guard let call = ringing else { return [] }
        if let callId, callId != call.callId { return [] }
        ringing = nil
        if call.hasInlineChannel {
            deadlineMs = nil
            return [.dismissIncoming,
                    .postAccept(sessionId: call.sessionId),
                    .join(channelUri: call.channelUri,
                          credentials: call.channelCredentials,
                          label: call.displayTitle)]
        }
        resolving = call
        return [.dismissIncoming, .resolveCredentials(call)]
    }

    /// Host finished the ChatSessionRequest resolve.
    /// Success joins (the resolve POST was the one
    /// accept POST). Failure restores ringing while the
    /// original deadline remains, else times out.
    mutating func completeResolve(channelUri: String?,
                                  credentials: String?,
                                  nowMs: Int64) -> [Event] {
        guard let call = resolving else { return [] }
        resolving = nil
        if let channelUri,
           !channelUri.trimmingCharacters(
               in: .whitespaces).isEmpty {
            deadlineMs = nil
            return [.join(channelUri: channelUri,
                          credentials: credentials ?? "",
                          label: call.displayTitle)]
        }
        if let deadline = deadlineMs, nowMs >= deadline {
            deadlineMs = nil
            return [.timedOut(call)]
        }
        ringing = call
        return [.acceptFailedRestored(call),
                .showIncoming(call)]
    }

    mutating func reject(callId: String?) -> [Event] {
        guard let call = ringing else { return [] }
        if let callId, callId != call.callId { return [] }
        ringing = nil
        deadlineMs = nil
        return [.dismissIncoming, .rejected(call),
                .postDecline(sessionId: call.sessionId)]
    }

    /// Logout/teardown: silent clear, no event.
    mutating func clear() -> [Event] {
        let had = ringing != nil || resolving != nil
        ringing = nil
        resolving = nil
        deadlineMs = nil
        return had ? [.dismissIncoming] : []
    }
}

// MARK: - Active-call persistence surface

enum MacMicrophoneAuthorization: Equatable {
    case authorized, denied, restricted, notDetermined
}

enum MacVoiceCallPhase: Equatable {
    case idle, connecting, connected, closing
}

struct MacActiveCallSurface: Equatable {
    var holdProcessActivity = false
    var captureAllowed = false
    var listenOnly = false
    var promptForMicrophone = false
    var showDockBadge = false
    var showMenuBarStatus = false
    var postBanner = false
    var showInAppCard = false
    var muteActionLabel: String? = nil
    var title = ""
    var body = ""
}

enum MacVoicePersistencePolicy {
    /// One decision for the active/incoming surface.
    /// `appActiveWithVisibleWindow` is the multi-window
    /// desktop test (active AND a window visible);
    /// inactive-but-visible still gets a banner, since
    /// the user's focus — and keyboard — is elsewhere.
    static func surface(phase: MacVoiceCallPhase,
                        label: String?,
                        muted: Bool,
                        microphone: MacMicrophoneAuthorization,
                        entitlementPresent: Bool,
                        usageDescriptionPresent: Bool,
                        notificationsAuthorized: Bool,
                        appActiveWithVisibleWindow: Bool,
                        mediaPlaying: Bool = false,
                        nowPlaying: String? = nil)
        -> MacActiveCallSurface {
        var s = MacActiveCallSurface()
        let live = phase == .connecting || phase == .connected
        guard live else { return s }
        s.holdProcessActivity = true
        s.showDockBadge = true
        s.showMenuBarStatus = true
        s.showInAppCard = appActiveWithVisibleWindow
        s.postBanner = notificationsAuthorized
            && !appActiveWithVisibleWindow
        // Capture needs entitlement + usage string + TCC.
        // Missing any one is listen-only, never a crash
        // (Android's stripped-FGS-type retry).
        let capturePrereqs = entitlementPresent
            && usageDescriptionPresent
        s.captureAllowed = capturePrereqs
            && microphone == .authorized
        s.promptForMicrophone = capturePrereqs
            && microphone == .notDetermined
        s.listenOnly = !s.captureAllowed
        s.muteActionLabel = muted ? "Unmute" : "Mute"
        s.title = (label?.trimmingCharacters(
            in: .whitespaces).isEmpty == false)
            ? label! : "Voice call active"
        var parts = [phase == .connecting
            ? "Connecting…" : "Connected"]
        if s.listenOnly {
            parts.append("Listen-only")
        } else if muted {
            parts.append("Muted")
        }
        if mediaPlaying {
            parts.append(nowPlaying ?? "Music playing")
        }
        s.body = parts.joined(separator: " • ")
        return s
    }

    /// Capture-start failure fallback: strip capture,
    /// keep the call listen-only (the macOS analogue of
    /// applyForegroundServiceWithFallback). A failure
    /// with capture already off is not retryable here.
    static func captureStartFallback(
        captureWasAllowed: Bool) -> Bool {
        captureWasAllowed
    }

    /// Incoming banner decision: in-app card when the
    /// user is looking at Linkpoint; banner otherwise
    /// (if authorized); Dock/menu-bar always, so a
    /// denied notification permission never hides a
    /// ringing call entirely.
    static func incomingSurface(
        notificationsAuthorized: Bool,
        appActiveWithVisibleWindow: Bool)
        -> (banner: Bool, inAppCard: Bool,
            dockBadge: Bool, menuBar: Bool) {
        (banner: notificationsAuthorized
            && !appActiveWithVisibleWindow,
         inAppCard: appActiveWithVisibleWindow,
         dockBadge: true, menuBar: true)
    }
}

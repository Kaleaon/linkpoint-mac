// Linkpoint for macOS — one voice channel session (U-10/U-62, mirror cycle 69).
//
// The pure-Swift mirror of the Android trunk's
// `core/voice/VoiceSession.kt` (`VoiceChannelSession`, Linkpoint-Android
// remote main af0f1b4a, sessions 270/271, Dec 2, 2026; ported from
// linkpoint-base U-10 + U-62 at base main f251ca87). One WebRTC voice
// channel session: one engine peer connection, one "SLData" channel,
// one region (or one multiagent channel).
//
// THE LIVE SESSION IS THE CORE'S. The core's `VoiceChannelSession`
// owns the engine peer connection, the provision POST, the trickle
// loop and the 100 ms spatial ticker; the shell never opens a peer
// connection or POSTs a voice cap itself. This file models the
// session's pure decisions — the mandatory negotiation order, the
// state machine, the ICE queue discipline, the spatial single-slot,
// the inbound fold (including the moderator-mute-before-join race),
// the self-mute mic cut, and the moderation verbs' fail-closed cap
// rule — so they can be vector-verified in Swift without a session.
// Every method that would touch the wire or the engine is marked
// CORE-OWNED and lists the exact order the core performs it in.
//
// Negotiation order is the mandatory sequence (official viewer
// `llvoicewebrtc.cpp`): parcel info first for local channels, peer
// connection created, "SLData" created BEFORE createOffer(), Opus-munged
// offer, provision POST, answer applied, only then ICE trickle —
// candidates gathered earlier are queued, never sent early (premature
// trickle without a viewer_session is a known HTTP 400/500 cause).
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-MACOS): see `MacVoiceTypes.swift`.
//
// macOS parameters: this file is platform-neutral (it mirrors the
// core's session decisions, not an iOS copy); what is macOS-specific
// is where the decisions surface — the desktop session window's Voice
// row and the moderation window read the adapter, never a phone-style
// sheet.

import Foundation

/// One voice channel session — the pure decision model.
/// (`VoiceSession.kt:46-535`.)
final class MacVoiceChannelSessionModel {

    // MARK: - State (VoiceSession.kt:68-137)

    private(set) var state: MacVoiceSessionState = .idle
    private(set) var failure: String? = nil
    private(set) var participants: [String: MacVoiceParticipantValue] = [:]
    private(set) var parcelVoice: MacParcelVoiceInfo? = nil
    private(set) var provisionedIceServers: [MacIceServerConfig] = []
    private(set) var isPrimary: Bool = true
    private(set) var microphoneEnabled: Bool = true
    private(set) var isSpatial: Bool = false
    private(set) var moderatorMutedSelf: Bool = false

    /// The join's viewer_session, once provisioned. ICE trickle
    /// must never be sent before this exists.
    private(set) var viewerSession: String? = nil

    /// Candidates gathered before the answer lands; drained by the
    /// flush loop. (`VoiceSession.kt:106-107`.)
    private var pendingIce: [MacVoiceCandidate] = []
    private(set) var iceGatheringComplete: Bool = false
    private(set) var remoteDescriptionSet: Bool = false
    private(set) var joinSent: Bool = false

    /// Moderator-mute flags that arrived before their participant's
    /// join frame (U-62 — the viewer's 1.5 s retry,
    /// `llvoicewebrtc.cpp:3549-3572`: an `"m"` frame can arrive
    /// before the join frame). Keyed by agent id, applied when the
    /// participant joins; a later frame for the same id overwrites.
    /// The gain frame has the same race in theory; the viewer
    /// retries only `"m"`, so this map is mute-only.
    /// (`VoiceSession.kt:124-133`.)
    private var pendingModeratorMute: [String: Bool] = [:]

    /// The local user's id (U-62): needed to recognise a
    /// moderator-mute aimed at us. Nil when the caller does not
    /// know it — self-mute handling is then disabled and `"m"`
    /// frames only fold into the participants map.
    let localAgentId: String?

    /// Latest spatial update awaiting the ticker; single slot,
    /// latest wins (backpressure by construction).
    private var pendingSpatial: SpatialUpdate? = nil
    private var lastSentSpatial: SpatialUpdate? = nil

    struct SpatialUpdate: Equatable {
        let sp: MacSlData.GlobalPos
        let sh: MacSlData.Heading
        let lp: MacSlData.GlobalPos
        let lh: MacSlData.Heading
    }

    /// ICE batching window: candidates trickle in small batches.
    /// (`VoiceSession.kt:531-533`.)
    static let trickleFlushIntervalMs: Int64 = 150

    init(localAgentId: String? = nil) {
        self.localAgentId = localAgentId
    }

    // MARK: - Join: the pure gates (VoiceSession.kt:144-180)

    /// The join's pre-flight decisions, in order. Returns the
    /// failure reason, or nil when the join may proceed to the
    /// parcel check. The gate refusal happens BEFORE anything is
    /// touched: an explicit non-WebRTC answer is a hard refusal;
    /// Unknown proceeds and lets the parcel check (and ultimately
    /// the provision POST) decide, for grids that never answer
    /// SimulatorFeatures. (`VoiceSession.kt:144-152`.)
    static func joinGateFailure(availability: MacVoiceAvailability) -> String? {
        if case .unavailable(let reason) = availability { return reason }
        return nil
    }

    /// The parcel vetoes for a local join, in order. The parcel is
    /// asked first — it can veto voice (empty channel_uri) and
    /// supplies the parcel id. (`VoiceSession.kt:164-180`.)
    static func parcelVeto(info: MacParcelVoiceInfo?) -> String? {
        guard let info = info else { return nil }
        if !info.voiceServerType.isEmpty && info.voiceServerType != MacVoiceServerType.webRTC {
            return "Parcel voice server is \(info.voiceServerType), not WebRTC"
        }
        if info.channelUri.isEmpty {
            return "Voice is disabled on this parcel"
        }
        return nil
    }

    /// The provision channel fields for a join spec, before the
    /// core adds `voice_server_type` + `jsep`.
    /// (`VoiceSession.kt:155-197`.)
    static func channelFields(spec: MacVoiceChannelSpec, parcelLocalId: Int?) -> [String: Any?] {
        switch spec {
        case .local:
            var fields: [String: Any?] = ["channel_type": "local"]
            if let parcelLocalId = parcelLocalId {
                fields["parcel_local_id"] = parcelLocalId
            }
            return fields
        case .multiagent(let channel, let credentials):
            return [
                "channel_type": "multiagent",
                "channel": channel,
                "credentials": credentials,
            ]
        }
    }

    /// The mandatory negotiation order, as the core performs it
    /// (CORE-OWNED — this list is the pin, not an execution):
    /// parcel info → peer connection → apply processing settings
    /// (best-effort) → SLData BEFORE createOffer → mic track →
    /// setMicrophoneEnabled → createOffer → munge → setLocalDescription
    /// → provision POST → record answer ICE servers (for reconnects)
    /// → setRemoteDescription → CONNECTED → join frame → trickle
    /// flush loop + spatial ticker. (`VoiceSession.kt:144-232`.)
    /// PR62 initial ICE servers: cached provisioned (TURN) servers
    /// when non-empty, else grid STUN defaults.
    static func initialIceServers(cached: [MacIceServerConfig], gridKey: String?) -> [MacIceServerConfig] {
        cached.isEmpty ? MacIceServerConfig.defaultStunServers(gridKey: gridKey) : cached
    }

    static let joinOrder: [String] = [
        "parcelVoiceInfo (local only; vetoes: non-WebRTC type, empty channel)",
        "engine.createPeerConnection(cachedIceServers or defaultStunServers(gridKey))",
        "engine.applyVoiceProcessing(settings) (best-effort)",
        "peerConnection.createDataChannel(\"SLData\") BEFORE createOffer",
        "peerConnection.addMicrophoneTrack()",
        "peerConnection.setMicrophoneEnabled(microphoneEnabled)",
        "peerConnection.createOffer()",
        "SdpMunger.mungeSecondLifeOpusSdp(offer)",
        "peerConnection.setLocalDescription(munged)",
        "signaling.provision(provisionUrl, channelFields, munged)",
        "if answer.iceServers non-empty: cache them + peerConnection.updateIceServers(answer.iceServers)",
        "peerConnection.setRemoteDescription(answer.answerSdp)",
        "state = CONNECTED; maybeSendJoin(); startTrickleFlush(); startSpatialTicker()",
    ]

    // MARK: - Join / leave state transitions (pure halves)

    /// Record a successful provision (PR62): returns the ICE
    /// servers the core must cache in the controller AND apply via
    /// `updateIceServers` BEFORE `setRemoteDescription` — empty
    /// when the answer carried none (no cache write, no update).
    func applyProvisionAnswer(_ answer: MacProvisionAnswer) -> [MacIceServerConfig] {
        viewerSession = answer.viewerSession
        let toApply = answer.iceServers.isEmpty ? [] : answer.iceServers
        if !toApply.isEmpty { provisionedIceServers = toApply }
        remoteDescriptionSet = true
        state = .connected
        joinSent = false
        return toApply
    }

    /// Mark the join frame sent. The join frame is sent only once
    /// per CONNECTED session, and re-sent on a primary swap.
    /// (`VoiceSession.kt:370-375`.)
    func markJoinSent() { joinSent = true }

    /// Region-crossing primary swap: a frame, not a renegotiation.
    /// (`VoiceSession.kt:293-298`.)
    func setPrimary(_ primary: Bool) {
        guard isPrimary != primary else { return }
        isPrimary = primary
        joinSent = false
    }

    /// Leave: idempotent. Sends the SLData leave frame and the
    /// logout POST (404 benign), then frees the peer. The CLOSED /
    /// CLOSING early return is the idempotence.
    /// (`VoiceSession.kt:241-267`.)
    func beginLeave() -> Bool {
        if state == .closed || state == .closing { return false }
        state = .closing
        return true
    }

    func finishLeave() {
        state = .closed
        viewerSession = nil
        joinSent = false
        pendingIce.removeAll()
        pendingSpatial = nil
        lastSentSpatial = nil
    }

    /// Record a failure: the failure reason + FAILED state.
    /// (`VoiceSession.kt:269-272`.)
    func fail(_ reason: String) {
        failure = reason
        state = .failed
    }

    // MARK: - Controls (callable from any thread)

    func setMicrophoneEnabled(_ enabled: Bool) {
        microphoneEnabled = enabled
    }

    // MARK: - ICE trickle queue (VoiceSession.kt:396-443)

    /// Enqueue a candidate gathered by the engine. Candidates
    /// gathered before the answer lands are queued, never sent
    /// early. (`VoiceSession.kt:502-504`.)
    func enqueueIceCandidate(_ candidate: MacVoiceCandidate) {
        pendingIce.append(candidate)
    }

    /// Drain the pending queue into one batch (the flush loop's
    /// unit). Returns the batch; the queue is empty afterwards.
    /// (`VoiceSession.kt:426-443`.)
    func drainIceBatch() -> [MacVoiceCandidate] {
        let batch = pendingIce
        pendingIce.removeAll()
        return batch
    }

    var pendingIceCount: Int { pendingIce.count }

    func markIceGatheringComplete() { iceGatheringComplete = true }

    /// The trickle flush loop's terminal step, after the last batch:
    /// the completion sentinel, sent ALONE (never with candidates).
    /// (`VoiceSession.kt:408-424`.)
    static func completionSentinelFields(viewerSession: String) -> [String: Any?]? {
        MacVoiceSignaling.trickleFields(viewerSession: viewerSession, candidates: nil, completed: true)
    }

    // MARK: - Spatial ticker (VoiceSession.kt:348-395)

    /// Offer the latest spatial state. Cheap to call at render
    /// cadence: one single-slot swap; the 100 ms ticker does the
    /// sending and drops intermediate values by design (the viewer
    /// does the same). (`VoiceSession.kt:348-356`.)
    func updateSpatial(sp: MacSlData.GlobalPos, sh: MacSlData.Heading, lp: MacSlData.GlobalPos, lh: MacSlData.Heading) {
        pendingSpatial = SpatialUpdate(sp: sp, sh: sh, lp: lp, lh: lh)
    }

    /// The ticker's one step: send the pending update unless there
    /// is none, or it is unchanged since the last send. Returns the
    /// frame to send, or nil. (`VoiceSession.kt:377-395`.)
    func tickerStep() -> String? {
        guard let update = pendingSpatial else { return nil }
        guard update != lastSentSpatial else { return nil }
        lastSentSpatial = update
        return MacSlData.spatialFrame(sp: update.sp, sh: update.sh, lp: update.lp, lh: update.lh)
    }

    // MARK: - Inbound fold (VoiceSession.kt:446-499)

    /// Fold parsed inbound events into the participants map, the
    /// pending-mute race, and the self-mute rule. Returns the voice
    /// events the fold emits (self-moderator-mute, on change only).
    /// (`VoiceSession.kt:446-499`.)
    func onInbound(_ events: [MacSlData.Inbound]) -> [MacVoiceEvent] {
        var emitted: [MacVoiceEvent] = []
        for event in events {
            switch event {
            case .peerJoined(let agentId, _):
                let pending = pendingModeratorMute.removeValue(forKey: agentId)
                if participants[agentId] == nil {
                    participants[agentId] = MacVoiceParticipantValue(agentId: agentId)
                }
                // A mute that arrived before the join frame (U-62):
                // apply it now that the participant exists.
                if let pending = pending {
                    emitted.append(contentsOf: applyModeratorMute(agentId: agentId, muted: pending))
                }
            case .peerLeft(let agentId):
                participants.removeValue(forKey: agentId)
                pendingModeratorMute.removeValue(forKey: agentId)
            case .peerLevel(let agentId, let level, let speaking):
                var p = participants[agentId] ?? MacVoiceParticipantValue(agentId: agentId)
                p.level = level
                p.speaking = speaking
                participants[agentId] = p
            case .moderatorMute(let agentId, let muted):
                if participants[agentId] != nil {
                    emitted.append(contentsOf: applyModeratorMute(agentId: agentId, muted: muted))
                } else {
                    // No participant yet — hold it for the join frame.
                    pendingModeratorMute[agentId] = muted
                }
            case .moderatorGain(let agentId, let gain):
                var p = participants[agentId] ?? MacVoiceParticipantValue(agentId: agentId)
                p.gain = gain
                participants[agentId] = p
            }
        }
        return emitted
    }

    /// Fold one moderator-mute flag into the participants map, and —
    /// when it targets the local user on the spatial channel (U-62)
    /// — cut the microphone and emit the self-muted event, on change
    /// only. The unmute half never re-enables the microphone: the
    /// user presses push-to-talk again, exactly as the viewer
    /// behaves (`setMutedInfo` + `setUserPTTState(false)`).
    /// (`VoiceSession.kt:475-493`.)
    func applyModeratorMute(agentId: String, muted: Bool) -> [MacVoiceEvent] {
        var p = participants[agentId] ?? MacVoiceParticipantValue(agentId: agentId)
        p.muted = muted
        participants[agentId] = p
        guard isSpatial, agentId == localAgentId else { return [] }
        guard moderatorMutedSelf != muted else { return [] }
        moderatorMutedSelf = muted
        if muted { microphoneEnabled = false }
        return [.selfModeratorMuted(muted: muted)]
    }

    /// The local mute/gain frames the session sends for a peer.
    /// (`VoiceSession.kt:300-309`.)
    static func peerMuteFrame(agentId: String, muted: Bool) -> String {
        MacSlData.muteFrame(agentId: agentId, muted: muted)
    }

    static func peerGainFrame(agentId: String, volume: Float, initialJoin: Bool) -> String {
        MacSlData.gainFrame(agentId: agentId, volume: volume, initialJoin: initialJoin)
    }

    // MARK: - Moderation verbs (U-62, VoiceSession.kt:313-345)

    /// The moderation verbs only POST: each returns false when the
    /// region never granted SpatialVoiceModerationRequest or the POST
    /// itself failed — the viewer likewise only logs the outcome;
    /// the result arrives over SLData as "m" frames. The caller must
    /// have checked eligibility
    /// (`macIsNearbyChatModerator`) first.
    /// (`VoiceSession.kt:330-338`.)
    static func moderateRequiresCap(_ hasCap: Bool) -> Bool { hasCap }

    /// The operand + agent-id pair one verb POSTs.
    /// (`MacVoiceSignaling.moderateFields`.)
    static func moderateFields(operand: MacModerationOperand, agentId: String?) -> [String: Any?] {
        MacVoiceSignaling.moderateFields(operand: operand, agentId: agentId)
    }
}

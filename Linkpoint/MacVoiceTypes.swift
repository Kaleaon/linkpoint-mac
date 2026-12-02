// Linkpoint for macOS — voice types (U-10/U-62, mirror cycle 69).
//
// The pure-Swift mirror of the Android trunk's `core/voice/VoiceTypes.kt`
// (Linkpoint-Android remote main af0f1b4a, sessions 270/271, Dec 2, 2026;
// ported from linkpoint-base U-10 + U-62 at base main f251ca87).
// This file is the value layer only — ICE servers, the provision
// answer, candidates, channel specs, session states and voice
// events. It carries no network, no engine and no session.
//
// WHAT LIVES ELSEWHERE (do not duplicate it here):
// - `MacVoiceAvailability` (+ the gate) lives in `VoiceGate.swift`
//   (cycle 6, base 5569886f) — the same core type, mirrored there.
// - `MacParcelVoiceInfo` lives in `VoiceGate.swift` too (the
//   parcel-voice result) — the session model below reads it, never
//   redefines it.
// - The view row `MacVoiceParticipant` lives in `VoiceModeration.swift`
//   (cycle 18); `MacVoiceParticipantValue` below is the session
//   model's value, and the adapter maps it to rows.
// - The moderation predicate, operands, flags, parcel view, context
//   and processing settings live in `VoiceModeration.swift` (cycle 18)
//   and `VoiceProcessingSettings.swift` — re-verified against this
//   trunk in cycle 69, no drift found.
// - The engine boundary (`MacVoiceEngine` / `MacVoicePeerConnection` /
//   `MacVoiceDataChannel`) is U-32's half — Apple WebRTC /
//   VoiceProcessingIO — and is NOT mirrored here: until an engine
//   is installed, joins fail cleanly with "No voice engine installed"
//   (`MacVoiceControllerModel.joinRefusalWithoutEngine`, trunk
//   `VoiceController.kt:157`).
//
// This file is pure Swift (Foundation only) — it bridges nothing and
// compiles standalone. The live values come from the core, not from
// here: `ViewerSession.voice` (`VoiceController`) is read by
// `LinkpointBaseVoiceAdapter` (`VoiceSessionAdapter.swift`); the
// models below are the parity mirror (and the test-vector target),
// not a second core.
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-MACOS): no Xcode, macOS SDK or simulator exists
// on the Linux VM where this was written. The adapter pins the
// generated spellings (`VoiceController`, `VoiceChannelSession`,
// `VoiceSignaling`, `SdpMunger`, `SlData`, `VoiceModeration`,
// `VoiceProcessingSettings`) against the built framework; this file
// itself needs no framework and is the part that can be checked
// here (brace/paren scan + the doc's test vectors).
//
// macOS parameters: this file is platform-neutral (it mirrors the
// core's value layer, not an iOS copy); what is macOS-specific is
// where the values surface — the desktop session window's Voice row,
// the menu bar's Voice menu, and the moderation window
// (`VoiceSessionAdapter.swift`, `VoiceModerationView.swift`) —
// mouse + keyboard, multi-window, never a phone-style sheet.

import Foundation

/// The only voice server type this core will ever initialise
/// (`VoiceTypes.kt:19`).
enum MacVoiceServerType {
    static let webRTC = "webrtc"
}

// MARK: - ICE servers (VoiceTypes.IceServerConfig, :22-41)

/// One ICE server, as parsed from a provision answer's `ice_servers`.
struct MacIceServerConfig: Equatable {
    let urls: [String]
    let username: String?
    let credential: String?

    init(urls: [String], username: String? = nil, credential: String? = nil) {
        self.urls = urls
        self.username = username
        self.credential = credential
    }

    /// Grid-default STUN servers when provisioning returns no
    /// `ice_servers`: Agni has three hosts, every other Second Life
    /// grid two. `gridKey` is the grid's x-grid-info name ("agni",
    /// "aditi", …); nil or blank yields no defaults (the platform
    /// engine's own defaults, if any, then apply).
    /// (`VoiceTypes.kt:29-40`.)
    static func defaultStunServers(gridKey: String?) -> [MacIceServerConfig] {
        guard let grid = gridKey?.trimmingCharacters(in: .whitespaces).lowercased(),
              !grid.isEmpty else { return [] }
        let hosts = grid == "agni" ? 3 : 2
        return (1...hosts).map { MacIceServerConfig(urls: ["stun:stun\($0).\(grid).secondlife.io:3478"]) }
    }
}

// MARK: - Provision answer (VoiceTypes, :55-62)

/// Result of a successful ProvisionVoiceAccountRequest offer POST.
/// (`VoiceTypes.kt:55-62`.)
struct MacProvisionAnswer: Equatable {
    let viewerSession: String
    let answerSdp: String
    /// Server-provided ICE servers; empty -> grid STUN defaults.
    /// Arrives with the answer, so it configures reconnects, not
    /// the peer connection that made the offer.
    let iceServers: [MacIceServerConfig]
}

// MARK: - Candidates, channel specs, states (VoiceTypes, :63-84)

/// One local ICE candidate, in VoiceSignalingRequest wire shape.
/// (`VoiceTypes.kt:63-69`.)
struct MacVoiceCandidate: Equatable {
    let candidate: String
    let sdpMid: String?
    let sdpMLineIndex: Int
}

/// What kind of voice channel a session joins.
/// (`VoiceTypes.kt:70-81`.)
enum MacVoiceChannelSpec: Equatable {
    /// Spatial region/parcel voice. Nil parcel id = region-wide
    /// channel (the parcel is still asked first; it can veto).
    case local(parcelLocalId: Int? = nil)
    /// Group / conference / P2P call; channel + credentials come
    /// from ChatSessionRequest, which is app/session work above
    /// this layer.
    case multiagent(channel: String, credentials: String)

    /// Whether this is the spatial (proximal) channel — moderation
    /// is spatial-only by construction.
    var isSpatial: Bool {
        if case .local = self { return true }
        return false
    }
}

/// Lifecycle of one voice channel session.
/// (`VoiceTypes.kt:79`.)
enum MacVoiceSessionState: String, Equatable {
    case idle = "IDLE"
    case connecting = "CONNECTING"
    case connected = "CONNECTED"
    case closing = "CLOSING"
    case closed = "CLOSED"
    case failed = "FAILED"
}

// MARK: - Participants (VoiceTypes.VoiceParticipant, :122-132)

/// One participant of the current voice channel, from SLData mixer
/// frames. The session model value; the view consumes
/// `MacVoiceParticipant` (`VoiceModeration.swift`), mapped by the
/// adapter — the adapter never touches `UUID` directly, and the row
/// never invents a name (short-UUID fallback when the names cache
/// has none).
struct MacVoiceParticipantValue: Equatable {
    /// The participant's full id (canonical UUID string).
    let agentId: String
    /// UI level in [0,1] on the official viewer's meter curve.
    var level: Float
    var speaking: Bool
    /// A moderator (or the local user, via the same frame) muted
    /// this participant.
    var muted: Bool
    /// Last per-participant gain the server reported, if any.
    var gain: Int?

    init(agentId: String, level: Float = 0, speaking: Bool = false, muted: Bool = false, gain: Int? = nil) {
        self.agentId = agentId
        self.level = level
        self.speaking = speaking
        self.muted = muted
        self.gain = gain
    }
}

// MARK: - Events (VoiceTypes.VoiceEvent, :134-157)

/// Notable voice happenings an app may want to surface; state flows
/// carry the rest. (`VoiceTypes.kt:134-157`.)
enum MacVoiceEvent: Equatable {
    /// ICE trickle POST failed; the session stays up (the viewer
    /// retries the whole session from its own policy layer).
    case trickleFailed(message: String)
    /// The engine reported an ICE connection failure; the session
    /// has been torn down.
    case iceConnectionFailed
    /// A moderator muted / unmuted the LOCAL user on the spatial
    /// channel (U-62). The shell maps this onto the viewer's two
    /// notifications — `NearbyVoiceMutedByModerator` /
    /// `NearbyVoiceUnmutedByModerator` — which the viewer only shows
    /// in the proximal channel. The session already cut the
    /// microphone on mute; it never re-enables it on unmute — the
    /// user presses push-to-talk again, as in the viewer
    /// (`setMutedInfo` + `setUserPTTState(false)`).
    case selfModeratorMuted(muted: Bool)
}

/// A voice failure that is the caller's to surface, not the engine's.
/// (`VoiceTypes.kt:159`.)
struct MacVoiceError: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}

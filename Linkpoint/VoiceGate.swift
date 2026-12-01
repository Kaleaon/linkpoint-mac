import Foundation

// MARK: - Voice gate (mirror cycle 6)
//
// A framework-free Swift mirror of the base voice gate
// (linkpoint-base remote main 5569886f, "Voice gate: default to
// WebRTC like official viewer 26.5.1"):
//
//   VoiceTypes.kt:17  — WEBRTC_VOICE_SERVER_TYPE = "webrtc"
//   VoiceTypes.kt:78-113 — VoiceAvailability + fromFeatures
//   VoiceSession.kt:113-144 — VoiceChannelSession.join strictness
//   VoiceController.kt:42-44, 82-104 — availability StateFlow,
//     reset to Unknown on region entry / disconnect
//   VoiceController.kt:218-219 (ViewerSession.kt) — session.voice
//
// The rule, exactly as the core states it (VoiceTypes.kt:102-112):
// the official viewer at 26.5.1 removed Vivox entirely, so WebRTC
// is the only voice module — ANY fetched SimulatorFeatures map
// selects WebRTC, whether it says "webrtc", says nothing, or says
// a legacy value like "vivox" (no second stack exists to select).
// Only a region that never answered at all (null features) stays
// Unknown. The features gate NEVER produces Unavailable: that case
// remains only for callers that force voice off, and for the
// per-parcel refusals at join time (see below).
//
// This file is the policy rule only. It builds no voice engine,
// opens no voice session, and never claims a live call — the gate
// decides whether the WebRTC stack MAY initialise, nothing more.
// The engine itself (WebRTC media) is platform work that does not
// exist in this shell yet.
//
// macOS parameters: the gate is platform-neutral (it lives in the
// core and this mirror is a translation of the core rule, not an
// iOS copy); what is macOS-specific is where the result surfaces —
// the desktop session window's Voice row and the menu bar's Voice
// menu (VoiceSessionAdapter.swift) — mouse + keyboard, multi-window,
// never a phone-style sheet.

/// The only voice server type this core will ever initialise.
/// Mirrors base `WEBRTC_VOICE_SERVER_TYPE` (VoiceTypes.kt:17).
let macVoiceServerType = "webrtc"

/// Whether voice may be initialised in the current region.
/// Mirrors base `VoiceAvailability` (VoiceTypes.kt:89-99).
enum MacVoiceAvailability: Equatable {
    /// SimulatorFeatures have not been fetched for this region yet.
    case unknown
    /// The WebRTC stack may initialise.
    case webRTC
    /// Voice is forced off (callers / parcel-level refusals only —
    /// the features gate never produces this).
    case unavailable(reason: String)

    /// One-line status for the session window / menu bar.
    var statusText: String {
        switch self {
        case .unknown:
            return "Voice: unknown"
        case .webRTC:
            return "Voice: WebRTC"
        case .unavailable:
            return "Voice: unavailable"
        }
    }

    /// The honest explanation behind `statusText` — what the user
    /// is actually looking at, and what has NOT happened yet.
    var statusDetail: String {
        switch self {
        case .unknown:
            return "SimulatorFeatures not fetched for this region yet — voice availability is not known. No voice session is open."
        case .webRTC:
            return "This region selects WebRTC (official viewer 26.5.1 has no other voice module). No voice session is open yet — the gate only permits the stack to initialise."
        case .unavailable(let reason):
            return reason
        }
    }
}

/// The gate: any fetched features map selects WebRTC; only a region
/// that never answered at all (nil) stays Unknown. Mirrors base
/// `VoiceAvailability.fromFeatures` (VoiceTypes.kt:110-113).
///
/// Test vectors (base VoiceSignalingTest.kt:136-146,
/// `theGateDefaultsToWebRtcLikeTheViewer`):
///   V1 ["VoiceServerType": "webrtc"] → .webRTC
///   V2 ["VoiceServerType": "vivox"]  → .webRTC (legacy value: no
///      second stack exists to select)
///   V3 ["VoiceServerType": ""]       → .webRTC (empty/absent type)
///   V4 [:]                           → .webRTC (empty map)
///   V5 nil                           → .unknown
func macVoiceAvailability(fromFeatures features: [String: Any?]?) -> MacVoiceAvailability {
    guard features != nil else { return .unknown }
    return .webRTC
}

// MARK: - Per-parcel join strictness (must NOT change)
//
// The gate above is permissive; the strictness lives at JOIN time
// and is deliberately untouched by the gate change. Mirrors base
// `VoiceChannelSession.join` (VoiceSession.kt:113-144) and the
// parcel half of `VoiceController` (VoiceController.kt:120-144 for
// the refresh path):
//   * an Unavailable availability refuses the join at the door
//     (VoiceSession.kt:115-118);
//   * the parcel is asked first — it can veto voice with an empty
//     channel_uri (VoiceSession.kt:142-144, "Voice is disabled on
//     this parcel");
//   * a parcel whose own ParcelVoiceInfo reports a non-WebRTC server
//     type refuses the join there (VoiceSession.kt:137-141) — the
//     comparison is EXACT (`!= WEBRTC_VOICE_SERVER_TYPE`), no case
//     folding, no trimming; an empty type does NOT refuse (the
//     parcel simply did not report one).
// The Pailistia case: a parcel that offered a channel while the
// region advertised no type now opens voice — the gate returns
// WebRTC for the typeless region, and the parcel's channel is
// non-empty with an empty (non-refusing) server type.

/// What voice the current parcel offers. Mirrors base
/// `ParcelVoiceInfo` (VoiceTypes.kt:40-50).
struct MacParcelVoiceInfo: Equatable {
    let parcelLocalId: Int
    let regionName: String
    /// Empty when parcel voice is disabled — spatial local voice
    /// must not join.
    let channelUri: String
    let channelCredentials: String
    /// The parcel's own report of its voice server type; may be
    /// empty (the parcel did not report one — that does NOT refuse
    /// the join; only a non-empty non-WebRTC value does).
    let voiceServerType: String
}

/// The join decision for one parcel, in plain Swift. The shell
/// reads this BEFORE attempting a join; the core re-checks the
/// same rule inside `VoiceChannelSession.join`, so this is a
/// display/early-out mirror, never a second authority.
enum MacParcelVoiceJoinDecision: Equatable {
    /// The join may proceed (the gate's permission + the parcel's
    /// channel both hold).
    case allow
    /// The join must not proceed; `reason` is the core's own
    /// wording where one exists.
    case refuse(reason: String)
}

/// Mirror of the join-time checks in `VoiceChannelSession.join`
/// (VoiceSession.kt:113-144), in the order the core applies them:
/// availability first, then the parcel's server type, then its
/// channel. The Pailistia vector: availability `.webRTC` (region
/// advertised no type) + channel non-empty + server type "" →
/// `.allow`.
func macParcelVoiceJoinDecision(
    parcel: MacParcelVoiceInfo,
    availability: MacVoiceAvailability
) -> MacParcelVoiceJoinDecision {
    if case .unavailable(let reason) = availability {
        return .refuse(reason: reason)
    }
    if !parcel.voiceServerType.isEmpty && parcel.voiceServerType != macVoiceServerType {
        return .refuse(reason: "Parcel voice server is \(parcel.voiceServerType), not WebRTC")
    }
    if parcel.channelUri.isEmpty {
        return .refuse(reason: "Voice is disabled on this parcel")
    }
    return .allow
}

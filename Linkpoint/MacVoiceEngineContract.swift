// Linkpoint for macOS — the voice engine contract for the macOS WebRTC SDK (U-32, mirror cycle 70).
//
// The factory / ADM / APM construction shape the first macOS engine
// build must satisfy, and the framework defaults it stands on.
// Companion to the cycle-69 protocol mirror (`MacVoiceEngine.swift`):
// that file pins the CONTRACT the core relies on (method names, call
// order, the six contract points); this file pins the FRAMEWORK side —
// which factory call applies the APM plan, where the audio device
// module is chosen, and what the macOS WebRTC framework already
// defaults to, so the engine build starts from the framework's own
// words, not from a guess.
//
// NO IMPLEMENTATION EXISTS YET (U-32). Nothing in this file opens a
// peer connection, captures audio, or claims a live call. The engine
// adapter itself is NOT written yet — no WebRTC framework is on disk
// on this VM — so the construction shape below is a contract + TODO
// pins, not code that compiles against the SDK. The first engine
// build resolves the TODOs against the pinned framework version.
//
// ------------------------------------------------------------------
// VERIFIED: the macOS framework's own RTCConfiguration defaults
// (read Dec 2, 2026 from WebRTC main tip-of-tree, UNPINNED — re-pin
// to the built framework's version before freezing the adapter, per
// the design §6 U-32 caveat):
//
// - `sdk/objc/api/peerconnection/RTCConfiguration.mm`, blob
//   `12f5d248857c03dc23549757b20da7ad8bbb5955`: `-init` copies the
//   native `webrtc::PeerConnectionInterface::RTCConfiguration`
//   default constructor and forces ONLY
//   `config.sdp_semantics = kUnifiedPlan` — every other default is
//   the native C++ default, not an ObjC-side choice.
// - `api/peer_connection_interface.h`, blob
//   `6f5b17527d4487b63568d80b0aa0383701aebf90`: the native defaults are
//   `bundle_policy = kBundlePolicyBalanced`,
//   `rtcp_mux_policy = kRtcpMuxPolicyRequire`,
//   `sdp_semantics = SdpSemantics::kUnifiedPlan`.
// - `sdk/objc/api/peerconnection/RTCConfiguration.h`, blob
//   `b75ac6cf9a4e5fee0e5da9fd1e4f068e5ec255e3`: the ObjC enums are
//   `RTCBundlePolicyBalanced / MaxCompat / MaxBundle`,
//   `RTCRtcpMuxPolicyNegotiate / Require`,
//   `RTCSdpSemanticsPlanB / UnifiedPlan`, and the header documents
//   Unified Plan as the default SDP semantics.
//
// So the macOS framework's defaults are BALANCED / REQUIRE /
// UNIFIED_PLAN — the same three defaults as the Java SDK (design §6
// U-32, session 272). The bundle-policy trap DOES transfer to macOS
// in the same form: the boundary requires max-bundle, the framework
// defaults to balanced, so the engine MUST set
// `bundlePolicy = .maxBundle` explicitly at peer-connection creation.
// RTCP mux REQUIRE and SDP semantics UNIFIED_PLAN are already the
// defaults; the engine sets them explicitly anyway, so the boundary
// holds even if a future framework version changes a default.
// ------------------------------------------------------------------
//
// macOS parameters (translation, never an iOS copy): the engine is a
// desktop engine — mouse + keyboard input, multi-window resizable
// desktop UI, menu bar — driven from the session window and the menu
// bar. No touch, no CallKit, no AVAudioSession (that is iOS-only).
// Desktop audio-device selection is a first-engine-build item (see
// TODO 2): the framework's default audio device module uses the
// system default input/output; a Settings-window device picker
// (keyboard-first, in the menu-bar Settings window beside the
// voice-processing pane) is the macOS shape for choosing otherwise.
// The settings file format is unchanged by this file
// (`linkpoint-voice-processing-settings v1` — see
// `VoiceProcessingSettings.swift`).

import Foundation

/// The macOS WebRTC framework boundary contract (U-32). A namespace
/// of pinned values + first-engine-build TODOs — no WebRTC type is
/// imported or referenced as a type, because no framework is on disk
/// here; the enum-case names below are strings, so the file stays
/// compilable in this sandbox while the contract stays checkable.
enum MacVoiceEngineContract {
    /// The bundle policy the boundary requires: max-bundle. The
    /// framework defaults to balanced — the engine MUST set this
    /// explicitly at peer-connection creation (see the header note).
    static let requiredBundlePolicy: String = "maxBundle"
    /// The framework's default bundle policy (balanced) — NOT what
    /// the boundary wants; recorded so the trap stays visible.
    static let defaultBundlePolicy: String = "balanced"
    /// The framework's default RTCP mux policy (require) — already
    /// what the boundary wants; the engine sets it explicitly anyway.
    static let defaultRtcpMuxPolicy: String = "require"
    /// The framework's default SDP semantics (unified plan) — already
    /// what the boundary wants; the engine sets it explicitly anyway.
    static let defaultSdpSemantics: String = "unifiedPlan"

    /// The peer-connection configuration the engine must create, as
    /// policy names. A peer connection satisfies the boundary only
    /// when all three hold — bundle max-bundle, RTCP mux require,
    /// SDP semantics unified plan. The first engine build calls this
    /// with the framework's own enum-case names (as strings) before
    /// the first `createOffer`, so a wrong configuration fails
    /// loudly instead of joining a broken call.
    static func configurationSatisfiesBoundary(
        bundlePolicy: String,
        rtcpMuxPolicy: String,
        sdpSemantics: String
    ) -> Bool {
        bundlePolicy == requiredBundlePolicy
            && rtcpMuxPolicy == defaultRtcpMuxPolicy
            && sdpSemantics == defaultSdpSemantics
    }

    /// Install point (mirrors the trunk / design §6 U-32 install
    /// point, translated to macOS): the app installs the engine on
    /// `ViewerSession.voice.engine` at startup, after the WebRTC
    /// framework loads. Absent → no engine → joins fail cleanly with
    /// "No voice engine installed" (`MacVoiceControllerModel
    /// .joinRefusalWithoutEngine`, trunk `VoiceController.kt:157`).
    /// The engine is installed once per app launch, never per join.
    static let installPoint: String =
        "ViewerSession.voice.engine at startup, after the WebRTC framework loads"

    /// First-engine-build TODOs. Each names one thing the engine
    /// build must resolve against the PINNED framework version — none
    /// of these is verifiable from this VM (no framework on disk), so
    /// none is guessed here. The adapter chunk works this list in
    /// order; a TODO closes only when the framework header it cites
    /// is read at the pinned version.
    static let firstEngineBuildTODOs: [String] = [
        "TODO-1 factory: which RTCPeerConnectionFactory initializer the engine uses, and where the audio processing module / audio device module is supplied to it (the ObjC framework has no AudioProcessingConfig class — same as the Java SDK; the APM plan from MacVoiceApmConfig is applied through the factory's audio-processing hook, whose exact spelling is unpinned until the framework version is pinned).",
        "TODO-2 ADM: which audio device module the macOS framework uses by default (system default CoreAudio input/output) and how desktop audio-device selection is exposed — the Settings-window device picker (keyboard-first, menu-bar Settings window, beside the voice-processing pane) is the macOS shape; the picker itself is a first-engine-build item.",
        "TODO-3 APM application point: where the MacVoiceApmConfig plan is fed into the factory — at factory creation, before the first peer connection, and re-applied on settings change via MacVoiceEngine.applyVoiceProcessing (the core calls it when the peer connection is created and again whenever the app changes the settings).",
        "TODO-4 VoiceProcessingIO: how the OS voice-processing effect is enabled on macOS (the cycle-69 file names Apple VoiceProcessingIO as the OS effect behind the WebRTC APM); the exact enablement call is unpinned until the framework version is pinned.",
        "TODO-5 hardware off: the engine must leave any hardware NS/AGC/AEC flags off — the viewer disables built-in (hardware) NS/AGC/AEC entirely and runs software APM only, with a custom capture post-processor (the trunk follows that line; this plan carries the software-APM values only).",
        "TODO-6 framework pin: the WebRTC framework version / commit the adapter builds against is a first-engine-build item (Joe's call only if it changes the binary source, as with the Android AAR default); the RTCConfiguration defaults above were read at WebRTC main tip-of-tree Dec 2, 2026 (blobs 12f5d248 / 6f5b1752 / b75ac6cf) — re-pin them to the built framework's version before freezing the adapter.",
        "TODO-7 per-participant volume: the ObjC spelling of the per-track setVolume (Java has AudioTrack.setVolume 0–10; the viewer model needs one PeerConnection/AudioTrack per participant for local falloff) is unpinned until the framework version is pinned; the SLData position ticker (100 ms) and the mixer's ug gain maps stay the fallback.",
        "TODO-8 bridging shape: the core's VoiceEngine is a Kotlin interface, so the engine the core actually holds is a Kotlin-side object — decide (Kotlin/Native-side engine written against the core interface, or a Swift class conforming to the exported protocol) and pin it against the built framework (see MacVoiceEngine.swift's BRIDGING NOTE).",
    ]
}

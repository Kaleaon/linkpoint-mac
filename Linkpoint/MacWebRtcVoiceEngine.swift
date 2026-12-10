// Linkpoint for macOS — the concrete WebRTC voice-engine adapter contract (U-32, mirror cycle 73).
//
// The construction sequence the first macOS engine build must execute,
// translated step-by-step from the Android trunk's landed adapter
// `AndroidWebRtcVoiceEngine.kt` (Linkpoint-Android remote main
// `cb2c91d2`, tree `89e769aa`, blob `55dd9ece9a1030adba25d6b537d0b03826087f42`,
// Dec 2, 2026, 12:14 CST) into macOS parameters. Companion to the
// cycle-69 boundary (`MacVoiceEngine.swift` — the contract the core
// relies on) and the cycle-70 framework contract
// (`MacVoiceEngineContract.swift` — the framework defaults + TODOs):
// this file pins the ADAPTER — factory init, ADM choice, the
// listen-only branch, the mic track, the data channel, the SDP
// bridging, and the disposal order — as the trunk adapter does them,
// with the macOS spelling of each step.
//
// NO IMPLEMENTATION EXISTS YET (U-32). No WebRTC type is imported or
// referenced as a type, because no framework is on disk on this VM;
// the values below are strings, so the file stays compilable in this
// sandbox while the contract stays checkable. The engine adapter
// itself is the next chunk once the framework lands — the TODO pins
// at the bottom are its work list, in order. Nothing in this file
// opens a peer connection, captures audio, or claims a live call.
//
// macOS parameters (translation, never an iOS copy): a desktop
// engine — mouse + keyboard input, multi-window resizable desktop
// UI, menu bar — driven from the session window and the menu bar.
// No touch, no CallKit, no AVAudioSession (iOS-only), no
// AudioManager mode (Android-only, see §7 — there is no macOS
// equivalent to save or restore). Desktop audio-device selection
// is a first-engine-build item (TODO-2): the framework's default
// audio device module uses the system default CoreAudio
// input/output; the Settings-window device picker (keyboard-first,
// in the menu-bar Settings window beside the voice-processing
// pane) is the macOS shape for choosing otherwise.
//
// Trunk line pins below cite `AndroidWebRtcVoiceEngine.kt` by line
// number in the blob above (1-based, as read Dec 2, 2026).

import Foundation

/// The concrete adapter construction contract (U-32). A namespace of
/// pinned values + first-engine-build TODOs — no WebRTC type is
/// imported, because no framework is on disk here.
enum MacWebRtcVoiceEngineAdapter {
    // MARK: - §1 Factory: initialise once, synchronised (trunk :64-93)
    //
    // The trunk's `ensureFactory()` is synchronised and memoised:
    // `PeerConnectionFactory.initialize` runs ONCE per process
    // (`initialized` flag, :70-77), then the audio device module is
    // built and the factory is created from it (:78-91). `release()`
    // disposes the factory and releases the ADM under the same lock
    // (:113-121). The macOS engine does the same shape: initialise
    // the `RTCPeerConnectionFactory` once per app launch, memoise it,
    // and dispose it only at app teardown — never per join, never
    // per peer connection. The exact ObjC initializer spelling is
    // TODO-1 (unpinned until the framework version is pinned).

    /// The factory is created once per app launch, never per join.
    static let factoryLifetime: String = "once per app launch, memoised, disposed only at teardown"

    // MARK: - §2 Audio device module (trunk :78-85)
    //
    // The trunk builds a `JavaAudioDeviceModule` with
    // `setUseHardwareAcousticEchoCanceler(processing.echoCancellation)`
    // and `setUseHardwareNoiseSuppressor(noiseSuppressionLevel >
    // NS_NONE)` (:79-83) and hands it to the factory builder (:86-89).
    // macOS has no JavaAudioDeviceModule: the framework's default
    // audio device module is the CoreAudio system default input /
    // output. The hardware flags do NOT transfer — the viewer
    // disables built-in (hardware) NS/AGC/AEC entirely and runs
    // software APM only (cycle-70 TODO-5), so the macOS engine
    // leaves any hardware flags OFF and applies the software APM
    // plan from `MacVoiceApmConfig` instead (see §4).
    static let audioDeviceModule: String = "framework default (CoreAudio system default input/output)"
    /// Hardware AEC/NS/AGC stay OFF on macOS — software APM only.
    static let hardwareProcessingEnabled: Bool = false

    // MARK: - §3 applyVoiceProcessing (trunk :95-98)
    //
    // The trunk stores the new settings (`processing = settings`)
    // and calls `audioDeviceModule?.setMicrophoneMute(false)` — the
    // mute call is the trunk's only ADM side effect here; the APM
    // values themselves are consumed at mic-track creation (§5).
    // macOS: store the settings the same way and re-apply the
    // `MacVoiceApmConfig` plan at the factory's audio-processing
    // hook (cycle-70 TODO-3 — the hook's exact spelling is
    // unpinned). The core calls this when the peer connection is
    // created and again whenever the app changes the settings.
    static let applyVoiceProcessingEffect: String =
        "store settings; re-apply the MacVoiceApmConfig plan at the factory audio-processing hook"

    // MARK: - §4 Peer-connection configuration (trunk :100-112)
    //
    // The trunk maps each `IceServerConfig` to an ICE server
    // (username / credential only when non-empty, :101-106) and
    // builds the configuration with UNIFIED_PLAN, MAXBUNDLE,
    // REQUIRE RTCP mux, and GATHER_CONTINUALLY continual gathering
    // (:107-111). The macOS engine sets the same four values
    // explicitly — including `.maxBundle`, because the framework
    // defaults to BALANCED (cycle-70 header note: the trap
    // transfers to macOS in the same form) — via
    // `MacVoiceEngineContract.configurationSatisfiesBoundary` as
    // the pre-offer check. `continualGatheringPolicy` has no
    // verified ObjC spelling yet (TODO-6); the engine must not
    // guess it — GATHER_CONTINUALLY is the required value, the spelling
    // is pinned at the framework version.
    static let requiredBundlePolicy: String = MacVoiceEngineContract.requiredBundlePolicy
    static let requiredRtcpMuxPolicy: String = MacVoiceEngineContract.defaultRtcpMuxPolicy
    static let requiredSdpSemantics: String = MacVoiceEngineContract.defaultSdpSemantics
    /// The required continual-gathering value; ObjC spelling TODO-6.
    static let requiredContinualGathering: String = "gatherContinually"

    // MARK: - §5 Microphone track (trunk :163-193)
    //
    // Permission gate first (trunk :164-172): the trunk checks
    // `RECORD_AUDIO`; WITHOUT it the engine goes LISTEN-ONLY — it
    // returns from `addMicrophoneTrack` without creating a track,
    // and the offer still negotiates audio receive (§6), so the
    // user hears the call but is not heard. macOS translation:
    // the gate is TCC microphone authorisation
    // (`AVCaptureDevice.authorizationStatus(for: .audio)`), and
    // the listen-only branch is IDENTICAL — no capture track, offer
    // still receives audio. Two macOS-only prerequisites, both
    // first-engine-build items (TODO-2): the app-sandbox
    // `com.apple.security.device.audio-input` entitlement is NOT in `Linkpoint.entitlements` today
    // (verified this cycle — the file has app-sandbox, network.client, network.server, and
    // files.user-selected.read-only only), and without it a
    // sandboxed app cannot capture the mic at all; the TCC prompt
    // follows the entitlement, not the other way round.
    static let microphonePermissionGate: String =
        "TCC microphone authorisation (AVCaptureDevice.authorizationStatus(for: .audio)); denied -> listen-only"
    /// Listen-only when mic authorisation is denied: no capture
    /// track, the offer still receives audio (trunk :167-171).
    static let listenOnlyWithoutMicrophone: Bool = true

    /// The APM media constraints the trunk applies at audio-source
    /// creation (trunk :176-187): echo cancellation, AGC, noise
    /// suppression (on iff level > NS_NONE), high-pass filter
    /// always on. macOS does NOT pass `goog*` constraint strings —
    /// the same four values arrive as the `MacVoiceApmConfig` plan
    /// (48 kHz stereo, `echo_canceller`, `gain_controller2`,
    /// `noise_suppression` level, `high_pass_filter` always on —
    /// see `MacVoiceApmConfig.swift`), applied at the factory hook
    /// (§3). The values are the same; only the spelling changes.
    static let apmConstraintNames: [String] = [
        "googEchoCancellation",
        "googAutoGainControl",
        "googNoiseSuppression",
        "googHighpassFilter",
    ]
    /// High-pass filter is always on (trunk :186).
    static let highpassFilterAlwaysOn: Bool = true

    /// The viewer mic-track / stream ids (trunk :189-191) — viewer
    /// constants, kept verbatim on macOS; they are what the voice
    /// server sees, not a platform choice.
    static let microphoneTrackId: String = "ARDAMSa0"
    static let microphoneStreamId: String = "ARDAMS"

    // MARK: - §6 Offer (trunk :195-214)
    //
    // The trunk creates the offer with `OfferToReceiveAudio = true`
    // and `OfferToReceiveVideo = false` (:196-199). Voice is
    // audio-only on every platform — the macOS engine offers the
    // same pair. `createOffer` suspends until the SDP observer
    // reports success or failure; the Swift engine bridges that
    // callback to `async throws` (§8).
    static let offerToReceiveAudio: Bool = true
    static let offerToReceiveVideo: Bool = false

    // MARK: - §7 Audio mode: NO macOS equivalent (trunk :138-142, :261)
    //
    // The trunk saves the previous `AudioManager` mode in `init`
    // and sets `MODE_IN_COMMUNICATION` (:138-142), then restores
    // the saved mode on `close()` (:261). macOS has no AudioManager
    // and no communication-mode switch — there is nothing to save
    // and nothing to restore. The engine must NOT emulate one
    // (no sample-rate / route hack in the adapter); the OS picks
    // the route from the default CoreAudio device (§2). Recorded
    // here so the absence is a decision, not an oversight.
    static let audioModeSaveRestore: String = "none — no macOS equivalent; do not emulate"

    // MARK: - §8 Data channel + SDP bridging (trunk :144-161, :216-252)
    //
    // The trunk creates the channel ordered, NOT negotiated
    // (:146-149) — the core calls this BEFORE `createOffer`
    // (contract point 2), so "SLData" appears in the offer's SDP.
    // The observer forwards OPEN to `onOpen` (:224-228) and text
    // messages as UTF-8, IGNORING binary frames (:229-234).
    // `isOpen` is closed-flag AND native-state-OPEN (:237-238).
    // SDP crossing is `suspendCancellableCoroutine` in both
    // directions (createOffer :195, setLocalDescription :216,
    // setRemoteDescription :233); the Swift engine bridges the
    // same callbacks to `async throws`, with failures surfacing
    // as `MacVoiceError` (see `MacVoiceTypes.swift`) — never a
    // silent nil, never a crash on an empty offer.
    static let dataChannelOrdered: Bool = true
    static let dataChannelNegotiated: Bool = false
    /// The ordered data-channel label (contract point 2).
    static let dataChannelLabel: String = "SLData"
    /// Binary data-channel frames are ignored; text is UTF-8.
    static let dataChannelBinaryFramesIgnored: Bool = true
    /// SDP bridging shape on macOS: callback -> async throws.
    static let sdpBridging: String = "SdpObserver callbacks bridged to async throws (MacVoiceError on failure)"

    /// The observer mapping the engine must forward (trunk
    /// :122-136): ICE-connection FAILED -> onIceConnectionFailed;
    /// ICE-gathering COMPLETE -> onIceGatheringComplete; each ICE
    /// candidate -> onIceCandidate(sdp, sdpMid, sdpMLineIndex). All
    /// other observer callbacks are no-ops on the trunk — the
    /// macOS engine matches that, and never blocks in a callback
    /// (contract point 5).
    static let observerForwarding: [String] = [
        "onIceConnectionChange FAILED -> onIceConnectionFailed",
        "onIceGatheringChange COMPLETE -> onIceGatheringComplete",
        "onIceCandidate -> onIceCandidate(sdp, sdpMid, sdpMLineIndex)",
    ]

    // MARK: - §9 close(): disposal order, idempotent (trunk :254-264)
    //
    // The trunk's `close()` is guarded by an atomic flag
    // (:255 — repeats are no-ops), clears the listener FIRST
    // (:256), then disposes in order: data channel, audio track
    // (disable + dispose), audio source, peer connection
    // (close + dispose), and finally restores the audio mode
    // (:257-262) — the §7 step that has no macOS counterpart.
    // Every dispose is individually try-caught so one failure
    // cannot mask the rest. The macOS engine follows the same
    // order minus the audio-mode restore, with the same
    // per-step failure isolation and the same idempotence.
    static let closeDisposalOrder: [String] = [
        "listener = nil",
        "data channel close",
        "audio track disable + dispose",
        "audio source dispose",
        "peer connection close + dispose",
    ]
    /// close() is idempotent — repeats are no-ops (trunk :255).
    static let closeIdempotent: Bool = true

    // MARK: - First-engine-build TODOs (the adapter chunk's work list)
    //
    // These extend cycle-70's TODO-1..8 (see
    // `MacVoiceEngineContract.firstEngineBuildTODOs`) with the
    // adapter-specific resolutions the trunk adapter now pins.
    // A TODO closes only when the framework header it cites is
    // read at the pinned framework version.
    static let adapterTODOs: [String] = [
        "TODO-A1 factory spelling: the RTCPeerConnectionFactory initializer the macOS engine uses, and where the audio processing module / audio device module is supplied to it (cycle-70 TODO-1, unchanged — the trunk adapter's ensureFactory shape is §1, the ObjC spelling is still unpinned).",
        "TODO-A2 audio-input entitlement: add com.apple.security.device.audio-input to Linkpoint.entitlements (absent today — verified this cycle) and confirm the TCC microphone prompt appears on first capture; without it the sandboxed app cannot capture at all, and the listen-only branch (§5) would be the only path.",
        "TODO-A3 device picker: the Settings-window audio-device picker (keyboard-first, menu-bar Settings window, beside the voice-processing pane) exposing the framework's CoreAudio device selection — cycle-70 TODO-2, unchanged; the picker is a first-engine-build item, the default device is the system default until it lands.",
        "TODO-A4 APM hook: where the MacVoiceApmConfig plan is fed into the factory — at factory creation, before the first peer connection, re-applied on settings change (cycle-70 TODO-3, unchanged — the trunk's goog* constraints are §5, the macOS hook spelling is still unpinned).",
        "TODO-A5 VoiceProcessingIO: how the OS voice-processing effect is enabled on macOS (cycle-70 TODO-4, unchanged).",
        "TODO-A6 continual gathering: the ObjC spelling of the GATHER_CONTINUALLY continual-gathering policy (§4) — verify it exists on RTCConfiguration at the pinned framework version; do not guess it, do not omit the value.",
        "TODO-A7 SDP bridging: the RTCPeerConnectionDelegate / SdpObserver equivalent the Swift engine bridges to async throws (§8) — pin the delegate method names at the framework version; failures surface as MacVoiceError.",
        "TODO-A8 framework pin: the WebRTC framework version / commit the adapter builds against (cycle-70 TODO-6, unchanged — re-pin the RTCConfiguration defaults BALANCED / REQUIRE / UNIFIED_PLAN to the built framework's version before freezing the adapter).",
        "TODO-A9 bridging shape: the core's VoiceEngine is a Kotlin interface, so the engine the core actually holds is a Kotlin-side object (cycle-70 TODO-8 / MacVoiceEngine.swift BRIDGING NOTE, unchanged — decide Kotlin/Native-side engine vs Swift class conforming to the exported protocol, and pin it against the built framework).",
    ]
}

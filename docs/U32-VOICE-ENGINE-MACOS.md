# U-32 voice media engine — macOS shell side (mirror cycle 70)

## What this is

The macOS shell-side piece of U-32 (design §6), mirrored from the
Android trunk's session-272/273 landing (Linkpoint-Android remote main
`aee881cb`, local `c01934f`, tree `a2f0e987`). The trunk landed the
spec + the pure APM resolver; the `AndroidVoiceEngine` adapter itself
is NOT written yet (no WebRTC AAR on disk). This leg mirrors exactly
that scope on macOS: the spec + the pure-Swift resolver + the
engine-boundary contract for the macOS WebRTC SDK. The macOS engine
adapter is likewise NOT written yet — no WebRTC framework is on disk
on this VM — and this doc records what the first engine build must
resolve, as TODO pins, instead of guessing it.

Base has NO APM plan / no engine half (base remote main `f251ca87`);
nothing in this leg touches base-seed.

## Files

| File | What it is |
| --- | --- |
| `Linkpoint/MacVoiceApmConfig.swift` | Pure-Swift APM-plan resolver mirroring trunk `VoiceApmConfig` |
| `Linkpoint/MacVoiceEngineContract.swift` | Engine-boundary contract for the macOS WebRTC SDK (verified framework defaults + first-engine-build TODOs) |
| `docs/U32-VOICE-ENGINE-MACOS.md` | This spec |
| `docs/MIRROR-CYCLE-70.md` | Cycle record |

## The resolver (`MacVoiceApmConfig`)

`MacVoiceApmConfig.fromSettings(_:)` builds the plan from
`MacVoiceProcessingSettings` (U-62) by the viewer mapping, pinned
from the official viewer's `setAudioConfig`
(`indra/llwebrtc/llwebrtc.cpp:579-612` @ `cf586871`, re-captured @
`a0d172be4421666b61356b1694b04ea036d59f91`, Dec 1, 2026):

| Setting | Native value |
| --- | --- |
| Echo cancellation on/off | `echo_canceller.enabled` |
| (always) | `echo_canceller.mobile_mode` = false — the viewer never enables it |
| AGC on/off | `gain_controller2.enabled` |
| (always) | `gain_controller1.enabled` = false (AGC2 replaces AGC1) |
| (always) | `gain_controller2.adaptive_digital` = true when AGC2 is on |
| NS level 0 (None) | `noise_suppression.enabled` = false, no level applies (nil) |
| NS level 1..4 | `noise_suppression.enabled` = true, level kLow / kModerate / kHigh / kVeryHigh |
| (always) | `high_pass_filter.enabled` = true |
| (always) | `transient_suppression.enabled` = true |
| (always) | pipeline multi-channel render + capture |
| (always) | ProcessingConfig 48,000 Hz, 2 channels (the 48 kHz stereo Opus path) |

No DSP lives in the resolver and no WebRTC type is referenced in it.
Out-of-range noise levels coerce into 0..4 (the trunk coerces the
same way — `VoiceApmConfigTest.outOfRangeLevelCoercesInsteadOfCrashing`:
99 → VeryHigh, −3 → None/disabled). The settings file format is
unchanged (`linkpoint-voice-processing-settings v1`, per-account file
in `~/Library/Application Support/Linkpoint/Voice/<account>/` — see
`VoiceProcessingSettings.swift`).

Trunk-faithful details kept: the nested level enum is
`low/moderate/high/veryHigh` (nil at None — there is no `none` case,
because no level applies when the component is disabled); the
constants are `sampleRateHzConstant = 48000` and `channelsConstant = 2`.

## The engine contract (`MacVoiceEngineContract`)

### Verified: the macOS framework's own RTCConfiguration defaults

Read Dec 2, 2026 from WebRTC main tip-of-tree (UNPINNED — re-pin to
the built framework's version before freezing the adapter):

- `sdk/objc/api/peerconnection/RTCConfiguration.mm` (blob
  `12f5d248857c03dc23549757b20da7ad8bbb5955`): `-init` copies the
  native `webrtc::PeerConnectionInterface::RTCConfiguration` default
  constructor and forces ONLY `config.sdp_semantics = kUnifiedPlan`.
- `api/peer_connection_interface.h` (blob
  `6f5b17527d4487b63568d80b0aa0383701aebf90`): native defaults
  `bundle_policy = kBundlePolicyBalanced`,
  `rtcp_mux_policy = kRtcpMuxPolicyRequire`,
  `sdp_semantics = SdpSemantics::kUnifiedPlan`.
- `sdk/objc/api/peerconnection/RTCConfiguration.h` (blob
  `b75ac6cf9a4e5fee0e5da9fd1e4f068e5ec255e3`): enums
  `RTCBundlePolicyBalanced / MaxCompat / MaxBundle`,
  `RTCRtcpMuxPolicyNegotiate / Require`,
  `RTCSdpSemanticsPlanB / UnifiedPlan`; Unified Plan documented as
  the default SDP semantics.

So the macOS framework defaults are **BALANCED / REQUIRE /
UNIFIED_PLAN** — the same three defaults as the Java SDK (design §6
U-32, session 272). The bundle-policy trap DOES transfer to macOS in
the same form: the boundary requires max-bundle, the framework
defaults to balanced, so the engine MUST set
`bundlePolicy = .maxBundle` explicitly at peer-connection creation.
RTCP mux REQUIRE and SDP semantics UNIFIED_PLAN are already the
defaults; the engine sets them explicitly anyway, so the boundary
holds even if a future framework version changes a default.
`MacVoiceEngineContract.configurationSatisfiesBoundary(bundlePolicy:rtcpMuxPolicy:sdpSemantics:)`
is the pure check the first engine build calls with the framework's
own enum-case names (as strings) before the first `createOffer`.

### NOT transferred from the Java SDK

The Java-SDK-specific trap (the `RTCConfiguration` defaults note in
trunk `VoiceEngine.kt`, session 272) is a Java-SDK note; what
transfers is the underlying native default, verified above from the
framework itself. There is no `AudioProcessingConfig` class in the
WebRTC SDK (verified absent from WebRTC main, session 272 — do not
spec it, on any platform). Each engine applies the plan through its
own factory (Android: custom `AudioProcessingFactory` feeding the
native Config; macOS: TODO-1 below).

### First-engine-build TODOs (unpinned — not guessed)

In `MacVoiceEngineContract.firstEngineBuildTODOs`, in order:

1. **TODO-1 Factory** — which `RTCPeerConnectionFactory` initializer the
   engine uses, and where the audio processing module / audio device
   module is supplied to it.
2. **TODO-2 ADM** — which audio device module the macOS framework uses by
   default (system default CoreAudio input/output) and how desktop
   audio-device selection is exposed (Settings-window device picker,
   keyboard-first, menu-bar Settings window, beside the
   voice-processing pane).
3. **TODO-3 APM application point** — where the `MacVoiceApmConfig` plan is
   fed into the factory: at factory creation, before the first peer
   connection, and re-applied on settings change via
   `MacVoiceEngine.applyVoiceProcessing`.
4. **TODO-4 VoiceProcessingIO** — how the OS voice-processing effect is
   enabled on macOS (the cycle-69 file names Apple VoiceProcessingIO
   as the OS effect behind the WebRTC APM).
5. **TODO-5 Hardware off** — the engine must leave any hardware NS/AGC/AEC
   flags off: the viewer disables built-in (hardware) NS/AGC/AEC
   entirely and runs software APM only, with a custom capture
   post-processor.
6. **TODO-6 Framework pin** — the WebRTC framework version / commit the
   adapter builds against (Joe's call only if it changes the binary
   source, as with the Android AAR default).
7. **TODO-7 Per-participant volume** — the ObjC spelling of per-track
   `setVolume` (Java has `AudioTrack.setVolume` 0–10); the SLData
   position ticker (100 ms) and the mixer's `ug` gain maps stay the
   fallback.
8. **TODO-8 Bridging shape** — the core's `VoiceEngine` is a Kotlin
   interface; decide (Kotlin/Native-side engine vs a Swift class
   conforming to the exported protocol) and pin it against the built
   framework (see `MacVoiceEngine.swift`'s BRIDGING NOTE).

## Install point

The app installs the engine on `ViewerSession.voice.engine` at
startup, after the WebRTC framework loads (recorded as
`MacVoiceEngineContract.installPoint`). Absent → no engine → joins
fail cleanly with "No voice engine installed"
(`MacVoiceControllerModel.joinRefusalWithoutEngine`, trunk
`VoiceController.kt:157`). The engine is installed once per app
launch, never per join. This is the same install point as the trunk;
only the framework-load probe differs per platform (Android probes
`System.loadLibrary("jingle_peerconnection_so")`; the macOS probe is
a TODO-6 item — the framework load check at the pinned version).

## Relation to the cycle-69 piece

- `MacVoiceEngine.swift` (cycle 69) is the protocol mirror — the
  contract the core relies on (method names, call order, six contract
  points). This leg does NOT change it: the contract file references
  it, and the resolver is what the engine's `applyVoiceProcessing`
  feeds the factory.
- `MacVoiceController.applyVoiceProcessing` (cycle 69) stores the
  settings and hands them to the core; the core calls the engine's
  `applyVoiceProcessing` when the peer connection is created and
  again whenever the app changes the settings. The engine applies the
  values where its platform allows and ignores the rest (default
  no-op until an engine exists).
- `VoiceProcessingSettings.swift` (cycle 18 / re-verified cycle 69)
  owns the model + the v1 file format; this leg re-verifies it, no
  drift, and does not change it.
- The SunShadowOptions `FloatArray` `equals()` KDoc note in the
  session-272 capture is trunk-only, NOT a mirror item — not carried
  here.

## macOS parameters (translation, never an iOS copy)

The resolver is platform-neutral — the same values on every shell.
What differs per platform is only how the engine applies it. The
macOS engine is a desktop engine: mouse + keyboard input,
multi-window resizable desktop UI, menu bar, driven from the session
window and the menu bar. No touch, no CallKit, no AVAudioSession
(iOS-only). Desktop audio-device selection is a first-engine-build
item (TODO-2). The voice-processing Settings pane stays the
keyboard-first menu-bar Settings window pane it already is
(`VoiceProcessingSettingsView`).

## Verification

Vectors: `hidden_files/cycle70-macos-voice-engine-vectors.py` —
Python transliteration of all 8 trunk `VoiceApmConfigTest` tests
(R1), trunk pins from the committed remote snapshot at `aee881cb`
(R2), landed-Swift checks incl. the balance scanner over every Swift
file in the tree (R3), pbxproj + tree discipline (R4), OpenSim leg
(R5). Plain run: 56/0/3; `--landed` run: 59/0/0.

No Xcode compile on this VM — Apple proof pending. No live voice leg,
no device, no framework on disk.

## Land order

1. Trunk `aee881cb` (sessions 272/273) — landed, the reference.
2. This leg (macOS shell) — this commit.
3. First engine build (adapter) — resolves the TODOs against the
   pinned framework version; the adapter chunk fetches the framework
   first, disk-gated at the 55 GB floor (disk was 50 GB at this leg —
   below the floor, already reported once, do not re-report).
4. iOS leg this cycle lands its own U-32 piece — translation
   reference only, never copied; this leg was written from the trunk
   semantics directly.

## Still open

- The engine adapter (U-32's remaining half): factory/ADM/APM
  construction per the TODOs, once the WebRTC framework lands.
- First Xcode build (items in the adapter banners).
- Live session attach (`MacViewerSession` has no `connect()` yet).
- U-67 IN PROGRESS (main session); U-68 claim once U-67 lands.
- Vercel ingest function deploy (bug-reporting delivery).

## Cycle 73 — the adapter contract (from the landed trunk adapter)

The Studio landing on Android remote main `cb2c91d2` (Dec 2, 2026,
12:14 CST; tree `89e769aa`) contains the concrete adapter the
cycle-70 TODOs were waiting on: `AndroidWebRtcVoiceEngine.kt`
(blob `55dd9ece9a1030adba25d6b537d0b03826087f42`). This leg lands
its macOS translation as `Linkpoint/MacWebRtcVoiceEngine.swift`
(`MacWebRtcVoiceEngineAdapter` — string pins, no WebRTC type
imported; the engine adapter itself is still the next chunk once
the framework lands).

What the trunk adapter pins, translated (§ numbers are the new
file's):

- §1 Factory: initialise once, synchronised, memoised; disposed
  only at teardown. Same shape on macOS; ObjC spelling TODO-A1.
- §2 ADM: trunk builds `JavaAudioDeviceModule` with hardware
  AEC/NS flags; macOS has no such module — framework default
  CoreAudio ADM, hardware flags OFF (software APM only).
- §3 `applyVoiceProcessing`: store settings, re-apply the
  `MacVoiceApmConfig` plan at the factory hook (TODO-A4).
- §4 Configuration: UNIFIED_PLAN / MAXBUNDLE / REQUIRE /
  GATHER_ONCE, set explicitly — `.maxBundle` because the
  framework defaults to BALANCED (the trap transfers).
  Continual-gathering ObjC spelling TODO-A6 (value pinned,
  spelling not guessed).
- §5 Mic track: permission gate FIRST — trunk `RECORD_AUDIO`,
  macOS TCC microphone authorisation; denied -> LISTEN-ONLY
  (no capture track, offer still receives audio). macOS-only
  prerequisite recorded: `com.apple.security.device.audio-input`
  is NOT in `Linkpoint.entitlements` today (verified this cycle)
  — TODO-A2 adds it; without it the sandboxed app cannot capture
  at all. APM values arrive as the `MacVoiceApmConfig` plan, not
  `goog*` strings. Track/stream ids `ARDAMSa0` / `ARDAMS` kept
  verbatim (viewer constants).
- §6 Offer: `OfferToReceiveAudio` true, `OfferToReceiveVideo`
  false — audio-only on every platform.
- §7 Audio mode: NO macOS equivalent. The trunk saves/restores
  `AudioManager.MODE_IN_COMMUNICATION`; macOS has nothing to
  save or restore, and the engine must NOT emulate one.
- §8 Data channel ordered + not negotiated, "SLData", binary
  frames ignored, text UTF-8; SDP callbacks bridged to
  `async throws` (`MacVoiceError` on failure).
- §9 `close()`: listener nil first, then data channel, audio
  track, audio source, peer connection — each dispose
  individually failure-isolated; idempotent.

TODO-A1..A9 are the adapter chunk's work list, in order. The
compileSdk 36 downgrade + AAR metadata waiver in the same Studio
landing is Android-toolchain-only — NOT copied. No iOS code was
read or copied for this file; it is written from the trunk
semantics directly.

Still open (unchanged): first engine build, first Xcode build,
live session attach, U-67 IN PROGRESS, Vercel ingest deploy.

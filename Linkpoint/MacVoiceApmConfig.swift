// Linkpoint for macOS — the voice APM plan (U-32, mirror cycle 70).
//
// The pure-Swift mirror of the Android trunk's
// `core/voice/VoiceApmConfig.kt` (Linkpoint-Android remote main
// aee881cb, sessions 272/273, Dec 2, 2026): what an engine feeds its
// libwebrtc `webrtc::AudioProcessing::Config`, derived purely from
// `MacVoiceProcessingSettings` (U-62) by the viewer mapping.
//
// The mapping is the official viewer's `setAudioConfig`
// (`indra/llwebrtc/llwebrtc.cpp`, pinned from `llwebrtc.cpp:579-612`
// @ cf586871 and re-captured @ `a0d172be4421666b61356b1694b04ea036d59f91`,
// Dec 1, 2026 — session 272 spec-capture):
// - `mEchoCancellation` → `echo_canceller.enabled`
//   (`mobile_mode` stays false — the viewer never enables it).
// - `mAGC` → `gain_controller2.enabled`; `gain_controller1` is
//   ALWAYS false (AGC2 replaces AGC1) and `adaptive_digital` is
//   ALWAYS true when AGC2 is on.
// - `mNoiseSuppressionLevel` NONE / LOW / MODERATE / HIGH / VERY_HIGH:
//   NONE disables `noise_suppression` (no level applies);
//   1..4 → kLow / kModerate / kHigh / kVeryHigh.
// - `high_pass_filter` and `transient_suppression` are ALWAYS true.
// - The pipeline is ALWAYS multi-channel render + capture, and the
//   ProcessingConfig is ALWAYS 48,000 Hz, 2 channels (input / output /
//   reverse) — the 48 kHz stereo Opus path.
//
// No DSP lives here and no WebRTC type is referenced: there is no
// `AudioProcessingConfig` class in the WebRTC SDK (verified absent
// from WebRTC main, session 272 — do not spec it), so each engine
// applies this plan through its own factory (Android: a custom
// `AudioProcessingFactory` feeding the native Config; macOS: see
// `MacVoiceEngineContract`). The plan is the shared contract so every
// platform's engine applies the same viewer-faithful values.
//
// The viewer also disables built-in (hardware) NS/AGC/AEC entirely and
// runs software APM only, with a custom capture post-processor — the
// trunk follows that line; this plan carries the software-APM values
// only.
//
// macOS parameters: the plan is platform-neutral — the same values on
// every shell. What differs per platform is only how the engine
// applies it (see `MacVoiceEngineContract`); the resolver itself takes
// no platform input and references no Apple framework.

import Foundation

/// The platform-neutral voice APM plan — a Swift mirror of trunk
/// `VoiceApmConfig`, field for field. Build it with
/// `fromSettings(_:)`; never construct one by hand outside a test.
struct MacVoiceApmConfig: Equatable {
    /// `echo_canceller.enabled` — the viewer's
    /// `VoiceEchoCancellation`.
    var echoCancellerEnabled: Bool
    /// `echo_canceller.mobile_mode` — always false (the viewer never
    /// enables it).
    var echoCancellerMobileMode: Bool
    /// `gain_controller1.enabled` — always false (AGC2 replaces AGC1).
    var gainController1Enabled: Bool
    /// `gain_controller2.enabled` — the viewer's
    /// `VoiceAutomaticGainControl`.
    var gainController2Enabled: Bool
    /// `gain_controller2.adaptive_digital.enabled` — always true.
    var gainController2AdaptiveDigital: Bool
    /// `high_pass_filter.enabled` — always true.
    var highPassFilterEnabled: Bool
    /// `transient_suppression.enabled` — always true.
    var transientSuppressionEnabled: Bool
    /// `noise_suppression.enabled` — false only at level None (0).
    var noiseSuppressionEnabled: Bool
    /// `noise_suppression.level` — low / moderate / high / veryHigh
    /// for levels 1..4; nil at None (0), where no level applies
    /// because the component is disabled.
    var noiseSuppressionLevel: NoiseSuppressionLevel?
    /// `pipeline.multi_channel_render` — always true.
    var pipelineMultiChannelRender: Bool
    /// `pipeline.multi_channel_capture` — always true.
    var pipelineMultiChannelCapture: Bool
    /// ProcessingConfig sample rate — always 48,000 Hz.
    var sampleRateHz: Int
    /// ProcessingConfig channels — always 2 (stereo).
    var channels: Int

    /// `webrtc::AudioProcessing::Config::NoiseSuppression::Level`.
    enum NoiseSuppressionLevel: Equatable {
        case low
        case moderate
        case high
        case veryHigh
    }

    /// The viewer's ProcessingConfig: 48,000 Hz, 2 channels.
    static let sampleRateHzConstant: Int = 48000
    /// The viewer's ProcessingConfig channel count.
    static let channelsConstant: Int = 2

    /// Builds the APM plan from the U-62 settings by the viewer
    /// mapping above. Out-of-range noise levels cannot arrive here
    /// (`MacVoiceProcessingSettings.parse` clamps on parse and the
    /// constructor default is in range); a defensive clamp keeps the
    /// resolver total anyway (trunk `fromSettings` coerces the same
    /// way — `VoiceApmConfigTest.outOfRangeLevelCoercesInsteadOfCrashing`).
    static func fromSettings(_ settings: MacVoiceProcessingSettings) -> MacVoiceApmConfig {
        let level = min(max(settings.noiseSuppressionLevel,
                            MacVoiceProcessingSettings.nsNone),
                        MacVoiceProcessingSettings.nsVeryHigh)
        return MacVoiceApmConfig(
            echoCancellerEnabled: settings.echoCancellation,
            echoCancellerMobileMode: false,
            gainController1Enabled: false,
            gainController2Enabled: settings.automaticGainControl,
            gainController2AdaptiveDigital: true,
            highPassFilterEnabled: true,
            transientSuppressionEnabled: true,
            noiseSuppressionEnabled: level != MacVoiceProcessingSettings.nsNone,
            noiseSuppressionLevel: {
                switch level {
                case MacVoiceProcessingSettings.nsLow: return .low
                case MacVoiceProcessingSettings.nsModerate: return .moderate
                case MacVoiceProcessingSettings.nsHigh: return .high
                case MacVoiceProcessingSettings.nsVeryHigh: return .veryHigh
                default: return nil
                }
            }(),
            pipelineMultiChannelRender: true,
            pipelineMultiChannelCapture: true,
            sampleRateHz: sampleRateHzConstant,
            channels: channelsConstant)
    }
}

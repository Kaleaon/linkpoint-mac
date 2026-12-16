import Foundation

// Mirror cycle 664 (macOS) — AVAudioEngine output
// attach, the next bounded subset of G-553-mac-1
// after the c663 lifecycle core (23dd43f3). The
// core was pure and honestly unattached; this
// binds it to a real AVAudioEngine graph without
// claiming per-voice sound exists yet.
//
// Contract (M664):
//  - M664-1 one app-global graph: a single
//    AVAudioMixerNode attached once and connected
//    to the engine's main mixer. Per-voice source
//    nodes / channel feed are NOT here yet.
//  - M664-2 lifecycle is the c663 core's, never a
//    parallel state: start only from stopped,
//    resume only from suspended, suspend only
//    from running. The hardware engine starts
//    first; if it throws, the core is untouched
//    (no half-started state to roll back).
//  - M664-3 an AVAudioEngine configuration
//    change (desktop output device switched /
//    removed) while running suspends via the
//    core, keeping every voice for resume
//    (c663 M663-2); in any other state it is a
//    no-op, never a spurious start.
//  - M664-4 master volume is the clamped,
//    focus-ducked scalar (c663 M663-4/5 factor);
//    non-finite gain yields silence, never NaN
//    reaching the mixer.
//
// macOS parameters, translation not copy: one
// engine for the app following the key window's
// listener, desktop output-route changes via
// engine configuration notifications, no iOS
// audio-session categories (macOS has none).
// No iOS shell copied. UNVERIFIED-ON-APPLE: no
// Xcode/audio hardware on this VM; PHASE spatial
// sources, per-voice channel feed, and graph
// format renegotiation on hot-swap remain
// G-553-mac-1.

/// Pure attach decisions, testable without audio
/// hardware (vectors run these, never the engine).
enum MacSoundOutput664Policy {
    static func canStart(
        state: MacSoundEngine663.State
    ) -> Bool {
        state == .stopped
    }

    static func canResume(
        state: MacSoundEngine663.State
    ) -> Bool {
        state == .suspended
    }

    static func shouldSuspendOnConfigurationChange(
        state: MacSoundEngine663.State
    ) -> Bool {
        state == .running
    }

    /// M664-4: clamped master scalar, ducked by
    /// the c663 factor while voice holds focus.
    static func masterVolume(
        gain: Double, voiceFocusHeld: Bool
    ) -> Double {
        guard gain.isFinite else { return 0 }
        let clamped = min(1, max(0, gain))
        return voiceFocusHeld
            ? clamped * MacSoundEngine663
                .focusDuckFactor
            : clamped
    }
}

#if canImport(AVFoundation)
import AVFoundation

/// AVAudioEngine adapter driving the c663 core.
/// The graph exists from init; sound does not —
/// no source nodes are fed until the channel-feed
/// subset of G-553-mac-1 lands.
final class MacSoundOutput664 {
    private let engine = AVAudioEngine()
    private let mixer = AVAudioMixerNode()
    private var configurationObserver:
        NSObjectProtocol?
    private(set) var core = MacSoundEngine663.Core()
    private(set) var masterGain = 1.0

    var isRunning: Bool { engine.isRunning }

    init() {
        engine.attach(mixer)
        engine.connect(
            mixer, to: engine.mainMixerNode,
            format: nil)
        configurationObserver =
            NotificationCenter.default.addObserver(
                forName:
                    .AVAudioEngineConfigurationChange,
                object: engine, queue: nil
            ) { [weak self] _ in
                self?.handleConfigurationChange()
            }
        applyMasterVolume()
    }

    deinit {
        if let configurationObserver {
            NotificationCenter.default
                .removeObserver(configurationObserver)
        }
        engine.stop()
    }

    /// M664-2: hardware first, core second — a
    /// throwing start leaves the core stopped.
    func start(route: MacSpatialRoute553) -> Bool {
        guard MacSoundOutput664Policy.canStart(
            state: core.state)
        else { return false }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            return false
        }
        guard core.start(route: route) else {
            engine.stop()
            return false
        }
        return true
    }

    func resume(route: MacSpatialRoute553) -> Bool {
        guard MacSoundOutput664Policy.canResume(
            state: core.state)
        else { return false }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            return false
        }
        guard core.resume(route: route) else {
            engine.pause()
            return false
        }
        return true
    }

    /// Route lost: pause hardware, suspend core,
    /// keep every voice (M663-2).
    func suspendForRouteLoss() -> Bool {
        guard core.suspendForRouteLoss() else {
            return false
        }
        engine.pause()
        return true
    }

    /// Route recorded on the core; graph format
    /// renegotiation is still G-553-mac-1.
    func hotSwap(route: MacSpatialRoute553) -> Bool {
        core.hotSwap(route: route)
    }

    func stop() {
        engine.stop()
        core.stop()
    }

    func setVoices(
        _ candidates: [MacSpatialVoiceCandidate553]
    ) {
        core.setVoices(candidates)
    }

    func setVoiceFocusHeld(_ held: Bool) {
        core.setVoiceFocusHeld(held)
        applyMasterVolume()
    }

    func setMasterGain(_ gain: Double) {
        masterGain = gain
        applyMasterVolume()
    }

    private func applyMasterVolume() {
        mixer.outputVolume = Float(
            MacSoundOutput664Policy.masterVolume(
                gain: masterGain,
                voiceFocusHeld: core.voiceFocusHeld))
    }

    private func handleConfigurationChange() {
        guard MacSoundOutput664Policy
            .shouldSuspendOnConfigurationChange(
                state: core.state)
        else { return }
        _ = suspendForRouteLoss()
    }
}
#endif

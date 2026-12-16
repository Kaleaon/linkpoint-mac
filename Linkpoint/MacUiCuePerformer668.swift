import Foundation

// Mirror cycle 668 (macOS) — UI cue performer,
// the queued c667 follow-up. Origin Apple
// 39597f27..08918c75 is s1385 dispatcher-
// remainder CI conformance in Linkpoint-Apple,
// nothing to mirror; this lands the performer
// seam MacUiCuePolicy667 explicitly left open.
//
// Contract (M668):
//  - M668-1 every c667 cue maps to exactly one
//    synthesized tone spec; toggle-on rises,
//    toggle-off and panel-close fall (the c667
//    inverted master-mute direction survives
//    into pitch), tap/tick/tab are short fixed
//    pitches. No bundled audio assets.
//  - M668-2 a plan is sequential and
//    non-overlapping: tones play in policy
//    order, each offset by the prior duration
//    plus a fixed gap, so a single panel-close
//    cue can never stack with a tap (c667).
//  - M668-3 volume is the c667 effectiveVolume
//    verbatim; zero/non-finite volume or an
//    empty cue list yields an empty plan —
//    silence, never a NaN gain. The gate still
//    ignores masterMuted (c667), so the mute
//    cue itself stays audible.
//  - M668-4 the AVFoundation adapter owns one
//    app-global player node, starts its engine
//    lazily on first audible cue, and schedules
//    generated PCM buffers in plan order. A
//    failed engine start drops the cue quietly;
//    UI feedback never blocks the caller.
//
// macOS parameters, translation not copy: one
// performer for the app (key-window cues only,
// decided by c667 policy at the call site), no
// iOS audio-session categories (macOS has
// none), desktop output route follows the
// system default. First call site: the c662
// Sound panel spatial toggle. Panel-close /
// menu / mute call sites and preference-key
// binding remain queued. No iOS shell copied.
// UNVERIFIED-ON-APPLE: no Xcode/audio hardware
// on this VM.

enum MacUiCuePerformer668 {
    struct ToneSpec: Equatable {
        var startFrequency: Double
        var endFrequency: Double
        var duration: Double
    }

    struct PlannedTone: Equatable {
        var cue: MacUiCuePolicy667.Cue
        var spec: ToneSpec
        var offset: Double
        var volume: Double
    }

    /// Fixed silence between sequential tones.
    static let gap = 0.02

    /// M668-1 tone table.
    static func spec(
        for cue: MacUiCuePolicy667.Cue
    ) -> ToneSpec {
        switch cue {
        case .buttonTap:
            return ToneSpec(
                startFrequency: 880,
                endFrequency: 880, duration: 0.05)
        case .selectionTick:
            return ToneSpec(
                startFrequency: 1320,
                endFrequency: 1320, duration: 0.03)
        case .tabSwitch:
            return ToneSpec(
                startFrequency: 990,
                endFrequency: 990, duration: 0.06)
        case .toggleOn:
            return ToneSpec(
                startFrequency: 660,
                endFrequency: 990, duration: 0.09)
        case .toggleOff:
            return ToneSpec(
                startFrequency: 990,
                endFrequency: 660, duration: 0.09)
        case .panelClose:
            return ToneSpec(
                startFrequency: 520,
                endFrequency: 390, duration: 0.08)
        }
    }

    /// M668-2/3 sequential plan at the c667
    /// effective volume; empty when silent.
    static func plan(
        cues: [MacUiCuePolicy667.Cue],
        settings: MacUiCuePolicy667.Settings
    ) -> [PlannedTone] {
        let volume = settings.effectiveVolume
        guard volume > 0, volume.isFinite,
              !cues.isEmpty
        else { return [] }
        var offset = 0.0
        return cues.map { cue in
            let tone = spec(for: cue)
            let planned = PlannedTone(
                cue: cue, spec: tone,
                offset: offset, volume: volume)
            offset += tone.duration + gap
            return planned
        }
    }

    /// Total audible span of a plan, gap after
    /// the final tone excluded.
    static func totalDuration(
        _ plan: [PlannedTone]
    ) -> Double {
        guard let last = plan.last else { return 0 }
        return last.offset + last.spec.duration
    }
}

#if canImport(AVFoundation)
import AVFoundation

/// M668-4 adapter: schedules the pure plan as
/// synthesized sine buffers with a short
/// attack/decay envelope (no clicks).
final class MacUiCuePlayer668 {
    static let shared = MacUiCuePlayer668()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44_100.0

    private init() {
        engine.attach(player)
        engine.connect(
            player, to: engine.mainMixerNode,
            format: nil)
    }

    deinit {
        player.stop()
        engine.stop()
    }

    /// Perform policy cues under c667 settings.
    /// Silent plans never start the engine.
    func perform(
        cues: [MacUiCuePolicy667.Cue],
        settings: MacUiCuePolicy667.Settings =
            MacUiCuePolicy667.Settings()
    ) {
        let plan = MacUiCuePerformer668.plan(
            cues: cues, settings: settings)
        guard !plan.isEmpty else { return }
        if !engine.isRunning {
            engine.prepare()
            do {
                try engine.start()
            } catch {
                return
            }
        }
        for tone in plan {
            guard let buffer = makeBuffer(tone)
            else { continue }
            player.volume = Float(tone.volume)
            player.scheduleBuffer(buffer)
        }
        if !player.isPlaying {
            player.play()
        }
    }

    private func makeBuffer(
        _ tone: MacUiCuePerformer668.PlannedTone
    ) -> AVAudioPCMBuffer? {
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1)
        else { return nil }
        let frames = AVAudioFrameCount(
            tone.spec.duration * sampleRate)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: format,
                  frameCapacity: frames),
              let channel = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = frames
        var phase = 0.0
        for frame in 0..<Int(frames) {
            let t = Double(frame) / Double(frames)
            let frequency = tone.spec.startFrequency
                + (tone.spec.endFrequency
                    - tone.spec.startFrequency) * t
            phase += 2 * Double.pi * frequency
                / sampleRate
            let envelope = min(t / 0.1, 1)
                * min((1 - t) / 0.3, 1)
            channel[frame] = Float(
                sin(phase) * envelope * 0.5)
        }
        return buffer
    }
}
#endif

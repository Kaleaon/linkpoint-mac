// MacBinauralRender560TestVectors.swift
// Golden vectors for mirror cycle 560 (Android PR #542 render state).
// Pure data + a self-check the Xcode test target can call; also mirrored
// by the python replica run at landing time. UNVERIFIED-ON-APPLE.
// Listener at origin facing +X, up +Z (SL Z-up), so right is -Y.

import Foundation

enum MacBinauralRender560TestVectors {
    /// Pinna biquad goldens: (notchHz, notchDb, sampleRate, b0, b1, b2, a1, a2).
    static let pinna: [(Double, Double, Double, Double, Double, Double, Double, Double)] = [
        (7200, -4.5, 44100,
         0.9447452721382732, -0.8951034225340354, 0.7819450341121332,
         -0.8951034225340354, 0.7266903062504065),
        (9800, -7.0, 48000,
         0.9058880054649923, -0.4714159850923121, 0.7539377535402076,
         -0.4714159850923121, 0.6598257590051999),
    ]

    /// Front impulse, target gain 1 ramped over 8 frames at 44.1 kHz,
    /// interleaved stereo (left == right dead ahead).
    static let frontImpulseMix: [Double] = [
        0.09055364209504979, 0.09055364209504979,
        -0.0023968172753117693, -0.0023968172753117693,
        0.006923102673381783, 0.006923102673381783,
        0.009808718026782074, 0.009808718026782074,
        0.0054597908729640925, 0.0054597908729640925,
        -0.0006755080838608307, -0.0006755080838608307,
        -0.003140130247688816, -0.003140130247688816,
        -0.0010096402529891889, -0.0010096402529891889,
    ]

    /// Looping [0.25, -0.25] at steady gain 1, front, 8 frames.
    static let loopMix: [Double] = [
        0.18110728419009958, 0.18110728419009958,
        -0.18590091874072315, -0.18590091874072315,
        0.19974712408748668, 0.19974712408748668,
        -0.18012968803392257, -0.18012968803392257,
        0.19104926977985076, 0.19104926977985076,
        -0.19240028594757236, -0.19240028594757236,
        0.18612002545219483, 0.18612002545219483,
        -0.18813930595817316, -0.18813930595817316,
    ]

    /// PCM16 quantisation goldens: (mix sample, PCM16).
    static let quantised: [(Double, Int16)] = [
        (0, 0), (0.5, 16383), (-0.5, -16383), (0.85, 27851),
        (1.0, 31595), (2.0, 32766), (-2.0, -32766), (100.0, 32767),
    ]

    private static func close(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= 1e-9
    }

    private static func closeAll(_ a: [Double], _ b: [Double]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { close($0, $1) }
    }

    static func selfCheck() -> Bool {
        for (hz, db, rate, b0, b1, b2, a1, a2) in pinna {
            guard let q = MacPinnaBiquad560.make(
                notchHz: hz, notchDb: db, sampleRateHz: rate),
                close(q.b0, b0), close(q.b1, b1), close(q.b2, b2),
                close(q.a1, a1), close(q.a2, a2) else { return false }
        }
        // Notch at/above Nyquist and bad rates are rejected, not clamped
        // into a silently wrong filter.
        guard MacPinnaBiquad560.make(notchHz: 22050, notchDb: -4.5, sampleRateHz: 44100) == nil,
              MacPinnaBiquad560.make(notchHz: 7200, notchDb: -4.5, sampleRateHz: .nan) == nil
        else { return false }

        var impulse = MacSourceRenderer560()
        impulse.resetForStart(channel: 1, loop: false)
        impulse.targetGain = 1
        var mix = [Double](repeating: 0, count: 16)
        let impulseDone = impulse.render(
            pcm: [1, 0, 0, 0, 0, 0, 0, 0], azimuthRad: 0, elevationRad: 0,
            distanceMeters: 2, sampleRateHz: 44100, frameCount: 8, into: &mix)
        guard !impulseDone, closeAll(mix, frontImpulseMix) else { return false }

        var looped = MacSourceRenderer560()
        looped.resetForStart(channel: 2, loop: true)
        looped.targetGain = 1
        looped.currentGain = 1
        var loopOut = [Double](repeating: 0, count: 16)
        let loopDone = looped.render(
            pcm: [0.25, -0.25], azimuthRad: 0, elevationRad: 0,
            distanceMeters: 2, sampleRateHz: 44100, frameCount: 8, into: &loopOut)
        guard !loopDone, looped.playPos == 0, closeAll(loopOut, loopMix) else { return false }

        // One-shot tail drain: 4 PCM frames in a 32-frame block leaves
        // 28 tail frames, not finished; 68 frames drains exactly 64.
        var oneShot = MacSourceRenderer560()
        oneShot.resetForStart(channel: 3, loop: false)
        oneShot.targetGain = 1
        var drainMix = [Double](repeating: 0, count: 64)
        let early = oneShot.render(
            pcm: [0.5, 0.5, 0.5, 0.5], azimuthRad: 0, elevationRad: 0,
            distanceMeters: 2, sampleRateHz: 44100, frameCount: 32, into: &drainMix)
        guard !early, oneShot.tailFramesRendered == 28 else { return false }
        var exact = MacSourceRenderer560()
        exact.resetForStart(channel: 3, loop: false)
        exact.targetGain = 1
        var exactMix = [Double](repeating: 0, count: 136)
        let drained = exact.render(
            pcm: [0.5, 0.5, 0.5, 0.5], azimuthRad: 0, elevationRad: 0,
            distanceMeters: 2, sampleRateHz: 44100, frameCount: 68, into: &exactMix)
        guard drained, exact.tailFramesRendered == 64 else { return false }

        // Non-finite / out-of-range PCM is sanitised, never poisons IIR.
        var dirty = MacSourceRenderer560()
        dirty.resetForStart(channel: 4, loop: false)
        dirty.targetGain = 1
        dirty.currentGain = 1
        var dirtyMix = [Double](repeating: 0, count: 16)
        _ = dirty.render(
            pcm: [.nan, .infinity, 2, -2, 0, 0, 0, 0], azimuthRad: 0,
            elevationRad: 0, distanceMeters: 2, sampleRateHz: 44100,
            frameCount: 8, into: &dirtyMix)
        guard dirtyMix.allSatisfy({ $0.isFinite }),
              dirtyMix[0] == 0, dirtyMix[2] == 0,
              close(dirtyMix[4], 0.7244291367603983) else { return false }

        for (sample, expected) in quantised {
            guard MacBinauralMixer560.quantise([sample]) == [expected] else { return false }
        }

        // Mixer admission: same-channel reuse, steal-quietest, empty PCM
        // rejected, fallback ignored after an explicit pose, status line.
        var mixer = MacBinauralMixer560(maxSources: 2)
        guard mixer.statusSummary == "Spatial audio: idle",
              mixer.startSource(channel: 10, pcmFrameCount: 0, loop: false,
                                fallbackLeft: 1, fallbackRight: 1) == nil,
              mixer.startSource(channel: 10, pcmFrameCount: 100, loop: true,
                                fallbackLeft: 1, fallbackRight: 0) == 0,
              mixer.startSource(channel: 11, pcmFrameCount: 100, loop: true,
                                fallbackLeft: 0, fallbackRight: 0.1) == 1,
              mixer.startSource(channel: 10, pcmFrameCount: 50, loop: false,
                                fallbackLeft: 0, fallbackRight: 1) == 0,
              mixer.activeSourceCount == 2
        else { return false }
        // Channel 11 is quietest (fallback gain ~0.07 vs 0.71), so a
        // third channel steals its slot.
        guard mixer.startSource(channel: 12, pcmFrameCount: 100, loop: true,
                                fallbackLeft: 1, fallbackRight: 1) == 1,
              mixer.slots[1].channel == 12,
              mixer.statusSummary == "Spatial audio: 2 sources"
        else { return false }
        let pose = MacSourcePose559(
            position: MacVec3_559(x: 2, y: 0, z: 0), gain: 0.5,
            distance: 2, azimuthRad: 0, elevationRad: 0)
        mixer.updateSourcePose(channel: 12, pose: pose)
        mixer.updateStereoFallback(channel: 12, left: 0, right: 1)
        guard mixer.slots[1].hasExplicitPose, close(mixer.slots[1].targetGain, 0.5)
        else { return false }

        // Block render + CoreAudio rate switch resets sample-domain
        // state only (play position and channel survive).
        guard let block = mixer.renderBlock(
            frameCount: 8, sampleRateHz: 44100,
            pcmByChannel: [10: [Double](repeating: 0.25, count: 50),
                           12: [Double](repeating: 0.25, count: 100)]),
            block.pcm16.count == 16, block.mixedSources == 2,
            block.finishedChannels.isEmpty,
            mixer.slots[0].playPos == 8
        else { return false }
        guard mixer.renderBlock(frameCount: 0, sampleRateHz: 44100,
                                pcmByChannel: [:]) == nil,
              mixer.renderBlock(frameCount: 8, sampleRateHz: .nan,
                                pcmByChannel: [:]) == nil,
              let switched = mixer.renderBlock(
                frameCount: 8, sampleRateHz: 48000,
                pcmByChannel: [10: [Double](repeating: 0.25, count: 50),
                               12: [Double](repeating: 0.25, count: 100)]),
              switched.mixedSources == 2,
              mixer.slots[0].playPos == 16,
              mixer.lastSampleRateHz == 48000
        else { return false }
        mixer.stopAll()
        return mixer.activeSourceCount == 0
            && MacBinauralMixer560(maxSources: 0).slots.count == 1
            && MacBinauralMixer560(maxSources: 999).slots.count
                == MacBinauralHrtf559.maxSources
    }
}

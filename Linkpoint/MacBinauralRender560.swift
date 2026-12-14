// MacBinauralRender560.swift
// Mirror cycle 560 (macOS) — Android PR #542 binaural HRTF close-out.
//
// Cycle 559 landed the pose/coefficient contract
// (MacBinauralHrtf559: source pose, ITD, head-shadow shelf, ILD, pinna
// notch frequency/depth, rear gain, soft limiter, stereo fallback, slot
// allocation, inverse head rotation). Verified at mac remote head
// 305a20bf against the PR #542 origin (merge 302396f0, 8 files
// +2410/-60): the genuine remaining gap in the mixer itself was the
// render state — per-source fractional-delay ring, head-shadow and
// pinna filter state, per-block gain/delay ramping, PCM play position
// and loop/finish lifecycle, block mixdown and PCM16 quantisation.
// This file is that slice, built on the 559 coefficients, not a copy
// of them. Still catch-up: .ogg decode, head-tracker device input,
// SoundScene/backend dispatch and the live AVAudioEngine callback
// (G-559-mac-1), Xcode/Appetize proof (G-559-mac-2).
//
// Origin semantics preserved: 64-sample delay ring with linear
// fractional interpolation, gain and per-ear delay ramped linearly
// across each block (step applied before the frame), scaled sample =
// raw * gain * rearGain written to the ring before the ear reads,
// Brown-Duda shelf then pinna peaking biquad (Q 3.5, A = 10^(dB/40),
// RBJ form) then ILD, interleaved stereo accumulation, soft limiter
// then *32767 truncated toward zero into PCM16, same-channel reuse /
// first-free / steal-quietest admission, stereo fallback ignored once
// an explicit pose exists, finished channels reported after the block
// (origin: callback strictly outside the mixer lock).
//
// macOS translation (never an iOS/Android copy): one app-global mixer
// value shared across every window — audio is not per-window, and
// menu-bar/keyboard focus changes neither move the listener nor reset
// filter state. Sample rate is explicit per block so a CoreAudio
// device switch (44.1 <-> 48 kHz, output-device change in the menu
// bar / Sound settings) is detected and only the sample-domain state
// (delay ring, filter histories, current delays) resets; play
// position, channel, pose and gain survive. No sandbox/entitlement
// surface. Credited, not duplicated: MacBinauralHrtf559,
// MacSpatialAudio553, MacSpatialAudioStatus556, MacAudioFocus520.
// UNVERIFIED-ON-APPLE (no Xcode/Appetize proof for this head).
//
// Origin defects not copied: non-finite or out-of-range PCM is
// sanitised per sample instead of poisoning both IIR histories for
// the life of the slot; a one-shot source drains its delay/filter
// tail (64 silent frames) before reporting finished instead of being
// cleared at the end of the block in which its PCM ran out; clear()
// resets all DSP state (origin clear left ring/filter histories
// behind); maxSources is validated to 1...16 (origin indexed
// slots[0] when maxSources <= 0 and had no upper bound); frameCount
// and mix-buffer size are validated with a nil result instead of a
// thrown require() on the audio path; near-field azimuth scaling is
// applied once, in the render dispatch (559 sourcePose azimuth is
// not re-scaled — only its position and gain are consumed here).

import Foundation

/// RBJ peaking-biquad coefficients for the pinna notch.
struct MacPinnaBiquad560: Equatable {
    var b0: Double
    var b1: Double
    var b2: Double
    var a1: Double
    var a2: Double

    static let identity = MacPinnaBiquad560(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0)
    static let notchQ = 3.5

    /// Nil for an unusable sample rate or notch frequency.
    static func make(notchHz: Double, notchDb: Double, sampleRateHz: Double) -> MacPinnaBiquad560? {
        guard sampleRateHz.isFinite, sampleRateHz >= 8000,
              notchHz.isFinite, notchHz > 0, notchHz < sampleRateHz * 0.5,
              notchDb.isFinite else { return nil }
        let amp = pow(10.0, notchDb / 40.0)
        let w0 = 2.0 * Double.pi * notchHz / sampleRateHz
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * notchQ)
        let a0Inv = 1.0 / (1.0 + alpha / amp)
        return MacPinnaBiquad560(
            b0: (1.0 + alpha * amp) * a0Inv,
            b1: (-2.0 * cosW0) * a0Inv,
            b2: (1.0 - alpha * amp) * a0Inv,
            a1: (-2.0 * cosW0) * a0Inv,
            a2: (1.0 - alpha / amp) * a0Inv)
    }
}

/// Per-source render state: delay ring, filter histories, play head.
/// A value type so the app-global mixer can be snapshotted for the
/// menu-bar status surface without touching the render path.
struct MacSourceRenderer560: Equatable {
    static let delayRingSize = 64
    static let tailDrainFrames = 64

    var active = false
    var channel = 0
    var loop = false
    var playPos = 0
    var hasExplicitPose = false
    var worldPos = MacVec3_559(x: 0, y: 0, z: 0)
    var targetGain = 0.0
    var currentGain = 0.0
    var fallbackAzimuthRad = 0.0
    /// Silent frames rendered since a one-shot PCM ran out.
    var tailFramesRendered = 0

    var delayLeft = 0.0
    var delayRight = 0.0
    var delayRing: [Double] = [Double](repeating: 0, count: MacSourceRenderer560.delayRingSize)
    var delayWriteIdx = 0
    var hsX1Left = 0.0
    var hsY1Left = 0.0
    var hsX1Right = 0.0
    var hsY1Right = 0.0
    var pinnaX1Left = 0.0
    var pinnaX2Left = 0.0
    var pinnaY1Left = 0.0
    var pinnaY2Left = 0.0
    var pinnaX1Right = 0.0
    var pinnaX2Right = 0.0
    var pinnaY1Right = 0.0
    var pinnaY2Right = 0.0

    mutating func resetForStart(channel: Int, loop: Bool) {
        self = MacSourceRenderer560()
        active = true
        self.channel = channel
        self.loop = loop
    }

    /// Full reset, DSP state included (origin clear() left it behind).
    mutating func clear() {
        self = MacSourceRenderer560()
    }

    /// Sample-domain state only; used on a CoreAudio rate switch.
    mutating func resetSampleDomainState() {
        delayLeft = 0
        delayRight = 0
        delayRing = [Double](repeating: 0, count: Self.delayRingSize)
        delayWriteIdx = 0
        hsX1Left = 0; hsY1Left = 0; hsX1Right = 0; hsY1Right = 0
        pinnaX1Left = 0; pinnaX2Left = 0; pinnaY1Left = 0; pinnaY2Left = 0
        pinnaX1Right = 0; pinnaX2Right = 0; pinnaY1Right = 0; pinnaY2Right = 0
        tailFramesRendered = 0
    }

    mutating func applyPose(_ pose: MacSourcePose559) {
        hasExplicitPose = true
        worldPos = pose.position.isFinite ? pose.position : MacVec3_559(x: 0, y: 0, z: 0)
        targetGain = MacBinauralHrtf559.clampedUnit(pose.gain)
    }

    mutating func applyStereoFallback(left: Double, right: Double) {
        let fallback = MacBinauralHrtf559.stereoFallback(left: left, right: right)
        targetGain = fallback.gain
        fallbackAzimuthRad = fallback.azimuthRad
    }

    static func sanitisedSample(_ sample: Double) -> Double {
        guard sample.isFinite else { return 0 }
        return min(max(sample, -1), 1)
    }

    /// Renders `frameCount` frames of mono PCM, accumulating interleaved
    /// stereo into `mix` (which must hold at least `frameCount * 2`).
    /// Returns true when a non-looping source has finished *and* its
    /// delay/filter tail has drained. Nil coefficients (bad sample
    /// rate) render nothing and report not-finished.
    mutating func render(
        pcm: [Double],
        azimuthRad: Double,
        elevationRad: Double,
        distanceMeters: Double,
        sampleRateHz: Double,
        frameCount: Int,
        into mix: inout [Double]
    ) -> Bool {
        guard active, frameCount >= 1, frameCount <= MacBinauralHrtf559.blockFrames,
              mix.count >= frameCount * 2,
              let coeff = MacBinauralHrtf559.earCoefficients(
                azimuthRad: azimuthRad, elevationRad: elevationRad,
                distanceMeters: distanceMeters, sampleRateHz: sampleRateHz),
              let pinna = MacPinnaBiquad560.make(
                notchHz: coeff.pinnaNotchHz, notchDb: coeff.pinnaNotchDb,
                sampleRateHz: sampleRateHz)
        else { return false }

        let invFrames = 1.0 / Double(frameCount)
        var curGain = currentGain
        let gainStep = (targetGain - curGain) * invFrames
        var curDelayL = delayLeft
        let delayStepL = (coeff.delayLeftSamples - curDelayL) * invFrames
        var curDelayR = delayRight
        let delayStepR = (coeff.delayRightSamples - curDelayR) * invFrames
        let mask = Self.delayRingSize - 1

        for i in 0..<frameCount {
            var raw = 0.0
            if playPos < pcm.count {
                raw = Self.sanitisedSample(pcm[playPos])
                playPos += 1
                if playPos >= pcm.count, loop { playPos = 0 }
            } else if !loop {
                tailFramesRendered += 1
            }

            curGain += gainStep
            curDelayL += delayStepL
            curDelayR += delayStepR

            delayRing[delayWriteIdx] = raw * curGain * coeff.rearGain

            let dIntL = Int(curDelayL)
            let idxL0 = (delayWriteIdx - dIntL) & mask
            let idxL1 = (idxL0 - 1) & mask
            let delayedL = delayRing[idxL0]
                + (delayRing[idxL1] - delayRing[idxL0]) * (curDelayL - Double(dIntL))
            let dIntR = Int(curDelayR)
            let idxR0 = (delayWriteIdx - dIntR) & mask
            let idxR1 = (idxR0 - 1) & mask
            let delayedR = delayRing[idxR0]
                + (delayRing[idxR1] - delayRing[idxR0]) * (curDelayR - Double(dIntR))
            delayWriteIdx = (delayWriteIdx + 1) & mask

            let hsOutL = coeff.shelfB0Left * delayedL
                + coeff.shelfB1Left * hsX1Left - coeff.shelfA1 * hsY1Left
            hsX1Left = delayedL
            hsY1Left = hsOutL
            let hsOutR = coeff.shelfB0Right * delayedR
                + coeff.shelfB1Right * hsX1Right - coeff.shelfA1 * hsY1Right
            hsX1Right = delayedR
            hsY1Right = hsOutR

            let outL = pinna.b0 * hsOutL + pinna.b1 * pinnaX1Left + pinna.b2 * pinnaX2Left
                - pinna.a1 * pinnaY1Left - pinna.a2 * pinnaY2Left
            pinnaX2Left = pinnaX1Left
            pinnaX1Left = hsOutL
            pinnaY2Left = pinnaY1Left
            pinnaY1Left = outL
            let outR = pinna.b0 * hsOutR + pinna.b1 * pinnaX1Right + pinna.b2 * pinnaX2Right
                - pinna.a1 * pinnaY1Right - pinna.a2 * pinnaY2Right
            pinnaX2Right = pinnaX1Right
            pinnaX1Right = hsOutR
            pinnaY2Right = pinnaY1Right
            pinnaY1Right = outR

            mix[i * 2] += outL * coeff.ildLeft
            mix[i * 2 + 1] += outR * coeff.ildRight
        }

        currentGain = targetGain
        delayLeft = coeff.delayLeftSamples
        delayRight = coeff.delayRightSamples
        return !loop && playPos >= pcm.count
            && tailFramesRendered >= Self.tailDrainFrames
    }
}

/// App-global binaural mixer: one instance for the whole app, shared
/// across windows; the menu bar / Sound settings read its status,
/// they do not own a per-window copy.
struct MacBinauralMixer560 {
    private(set) var slots: [MacSourceRenderer560]
    private(set) var lastSampleRateHz = 0.0

    var listenerPos = MacVec3_559(x: 0, y: 0, z: 0)
    private(set) var listenerForward = MacVec3_559(x: 1, y: 0, z: 0)
    private(set) var listenerRight = MacVec3_559(x: 0, y: -1, z: 0)
    private(set) var listenerUp = MacVec3_559(x: 0, y: 0, z: 1)
    private(set) var headQx = 0.0
    private(set) var headQy = 0.0
    private(set) var headQz = 0.0
    private(set) var headQw = 1.0
    private(set) var hasHeadRotation = false

    init(maxSources: Int = MacBinauralHrtf559.maxSources) {
        let count = min(max(maxSources, 1), MacBinauralHrtf559.maxSources)
        slots = [MacSourceRenderer560](repeating: MacSourceRenderer560(), count: count)
    }

    var activeSourceCount: Int { slots.filter { $0.active }.count }

    /// Menu-bar / Sound-settings status line; present-but-quiet at zero.
    var statusSummary: String {
        activeSourceCount == 0
            ? "Spatial audio: idle"
            : "Spatial audio: \(activeSourceCount) source\(activeSourceCount == 1 ? "" : "s")"
    }

    mutating func setListenerPose(position: MacVec3_559, forward: MacVec3_559, up: MacVec3_559) {
        listenerPos = position.isFinite ? position : MacVec3_559(x: 0, y: 0, z: 0)
        let fwd = forward.normalized(or: MacVec3_559(x: 1, y: 0, z: 0))
        let right = fwd.cross(up).normalized(or: MacVec3_559(x: 0, y: -1, z: 0))
        listenerForward = fwd
        listenerRight = right
        listenerUp = right.cross(fwd).normalized(or: MacVec3_559(x: 0, y: 0, z: 1))
    }

    mutating func setHeadTrackingRotation(qx: Double, qy: Double, qz: Double, qw: Double) {
        let norm = (qx * qx + qy * qy + qz * qz + qw * qw).squareRoot()
        guard norm.isFinite, norm >= 1e-6 else { return }
        headQx = qx / norm; headQy = qy / norm; headQz = qz / norm; headQw = qw / norm
        hasHeadRotation = true
    }

    mutating func resetHeadTracking() {
        headQx = 0; headQy = 0; headQz = 0; headQw = 1
        hasHeadRotation = false
    }

    /// Starts or replaces a source. PCM ownership stays with the caller
    /// (decode/cache is G-559-mac-1); the mixer holds no buffers.
    /// Returns the slot index, or nil for empty PCM.
    @discardableResult
    mutating func startSource(
        channel: Int, pcmFrameCount: Int, loop: Bool,
        fallbackLeft: Double, fallbackRight: Double,
        pose: MacSourcePose559? = nil
    ) -> Int? {
        guard pcmFrameCount > 0 else { return nil }
        let states = slots.map {
            MacSlotState559(active: $0.active, channel: $0.channel, targetGain: $0.targetGain)
        }
        guard let index = MacBinauralHrtf559.allocateSlot(slots: states, channel: channel)
        else { return nil }
        slots[index].resetForStart(channel: channel, loop: loop)
        if let pose {
            slots[index].applyPose(pose)
        } else {
            slots[index].applyStereoFallback(left: fallbackLeft, right: fallbackRight)
        }
        return index
    }

    mutating func updateSourcePose(channel: Int, pose: MacSourcePose559) {
        guard let i = slots.firstIndex(where: { $0.active && $0.channel == channel })
        else { return }
        slots[i].applyPose(pose)
    }

    /// Ignored once an explicit pose exists (origin semantics).
    mutating func updateStereoFallback(channel: Int, left: Double, right: Double) {
        guard let i = slots.firstIndex(where: { $0.active && $0.channel == channel }),
              !slots[i].hasExplicitPose else { return }
        slots[i].applyStereoFallback(left: left, right: right)
    }

    mutating func stopSource(channel: Int) {
        guard let i = slots.firstIndex(where: { $0.active && $0.channel == channel })
        else { return }
        slots[i].clear()
    }

    mutating func stopAll() {
        for i in slots.indices { slots[i].clear() }
    }

    /// Listener-relative azimuth/elevation/distance for one slot,
    /// with the inverse head rotation applied in ear space and the
    /// near-field azimuth scaling applied exactly once.
    func slotAngles(_ slot: MacSourceRenderer560)
        -> (azimuthRad: Double, elevationRad: Double, distanceMeters: Double)
    {
        guard slot.hasExplicitPose else {
            return (slot.fallbackAzimuthRad, 0, 1)
        }
        let to = slot.worldPos - listenerPos
        let dist = to.length
        guard dist > 1e-4, dist.isFinite else { return (0, 0, max(dist, 0)) }
        var local = MacVec3_559(
            x: to.dot(listenerRight), y: to.dot(listenerForward), z: to.dot(listenerUp))
        if hasHeadRotation {
            local = MacBinauralHrtf559.applyInverseHeadRotation(
                local, qx: headQx, qy: headQy, qz: headQz, qw: headQw)
        }
        var azimuth = atan2(local.x, local.y)
        if dist < 0.5 { azimuth *= dist / 0.5 }
        return (azimuth, atan2(local.z, hypot(local.x, local.y)), dist)
    }

    /// Renders one block. `pcmByChannel` supplies each active channel's
    /// mono PCM; a missing buffer renders silence for that slot without
    /// finishing it. Returns interleaved PCM16, the number of sources
    /// mixed, and channels that finished (notify after the block, as
    /// the origin does outside its lock). Nil for an invalid block.
    mutating func renderBlock(
        frameCount: Int = MacBinauralHrtf559.blockFrames,
        sampleRateHz: Double,
        pcmByChannel: [Int: [Double]]
    ) -> (pcm16: [Int16], mixedSources: Int, finishedChannels: [Int])? {
        guard frameCount >= 1, frameCount <= MacBinauralHrtf559.blockFrames,
              sampleRateHz.isFinite, sampleRateHz >= 8000 else { return nil }
        if lastSampleRateHz != 0, lastSampleRateHz != sampleRateHz {
            for i in slots.indices where slots[i].active {
                slots[i].resetSampleDomainState()
            }
        }
        lastSampleRateHz = sampleRateHz

        var mix = [Double](repeating: 0, count: frameCount * 2)
        var mixed = 0
        var finished: [Int] = []
        for i in slots.indices where slots[i].active {
            guard let pcm = pcmByChannel[slots[i].channel] else { continue }
            mixed += 1
            let angles = slotAngles(slots[i])
            let done = slots[i].render(
                pcm: pcm, azimuthRad: angles.azimuthRad,
                elevationRad: angles.elevationRad,
                distanceMeters: angles.distanceMeters,
                sampleRateHz: sampleRateHz, frameCount: frameCount, into: &mix)
            if done {
                finished.append(slots[i].channel)
                slots[i].clear()
            }
        }
        return (Self.quantise(mix), mixed, finished)
    }

    /// Soft limiter, then *32767 truncated toward zero (origin form).
    static func quantise(_ mix: [Double]) -> [Int16] {
        mix.map { sample in
            let limited = MacBinauralHrtf559.softLimit(sample)
            return Int16(min(max(Int(limited * 32767), -32768), 32767))
        }
    }
}

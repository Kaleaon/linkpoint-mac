// MacBinauralHrtf559.swift
// Mirror cycle 559 (macOS) — Android PR #542 software binaural HRTF slice.
//
// Origin semantics (Kaleaon/Linkpoint-Android PR #542, merge 302396f0,
// head b704b4e6; 8 files +2410/-60): SpatialAudio.computeSourcePose turns
// listener+source into distance-attenuated gain (1 m reference inverse
// rolloff, cube sound-radius fade over outer 10%, else max-distance fade
// over last 25%, silent below 0.002) plus listener-relative azimuth
// (0 front, +pi/2 right) and elevation. BinauralHrtfMixer renders up to
// 16 mono sources at 44.1 kHz in 256-frame blocks: Woodworth-Schlosberg
// ITD (head radius 0.0875 m, c 343 m/s, fractional delay), Brown-Duda
// KEMAR 1st-order head-shadow shelf per ear + broadband ILD, pinna
// elevation notch biquad (7200+2600*sinEl Hz, -4.5 dB, -2.5 dB more
// behind, Q 3.5), rear presence gain 1-0.16*rearFactor, per-block gain/
// delay ramping, soft limiter (threshold 0.85, tanh knee), slot reuse /
// free / steal-quietest allocation, stereo-fallback pan conversion, and
// optional head-tracking delta quaternion applied inversely in ear space.
//
// macOS translation (never an iOS/Android copy): one pure stateless DSP
// coefficient/pose contract shared app-globally across every window
// (audio is not per-window on macOS; menu-bar/keyboard focus changes do
// not move the listener), sample rate is an explicit validated input so
// CoreAudio device rates (44.1/48 kHz) both work, no sandbox/entitlement
// surface. Credited, not duplicated: MacSpatialAudio553 (channel spatial
// state, 5.1 panning, voice routing), MacSpatialAudioStatus556 (route/
// status contract), MacAudioFocus520. Live wiring (AVAudioEngine render
// callback, .ogg decode via AVFoundation, device-rate conversion) is
// G-559-mac-1. UNVERIFIED-ON-APPLE (no Xcode here).
//
// Origin defects not copied: NaN/infinite gain, pose, quaternion and
// sample-rate inputs are sanitised/rejected (origin coerceIn passes NaN
// through into the mixer); sample rate is validated and the pinna notch
// clamped below Nyquist (origin fixed 44.1 kHz assumption could place
// the notch above Nyquist at low rates); maxSources <= 0 yields no slot
// instead of indexing slots[0]; near-field azimuth scaling is applied
// once, in sourcePose (origin scaled in computeSourcePose at <1 m and
// again in the mixer at <0.5 m from a recomputed azimuth, discarding
// the pose azimuth/elevation it had just computed).

import Foundation

struct MacVec3_559: Equatable {
    var x: Double
    var y: Double
    var z: Double
    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    var length: Double { (x * x + y * y + z * z).squareRoot() }
    func dot(_ o: MacVec3_559) -> Double { x * o.x + y * o.y + z * o.z }
    func cross(_ o: MacVec3_559) -> MacVec3_559 {
        MacVec3_559(x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x)
    }
    static func - (a: MacVec3_559, b: MacVec3_559) -> MacVec3_559 {
        MacVec3_559(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }
    func normalized(or fallback: MacVec3_559) -> MacVec3_559 {
        let len = length
        guard isFinite, len > 1e-6 else { return fallback }
        return MacVec3_559(x: x / len, y: y / len, z: z / len)
    }
}

struct MacSourcePose559: Equatable {
    var position: MacVec3_559
    var gain: Double
    var distance: Double
    var azimuthRad: Double
    var elevationRad: Double
}

/// Per-ear DSP coefficients for one source in one render block.
struct MacEarCoefficients559: Equatable {
    var delayLeftSamples: Double
    var delayRightSamples: Double
    var headShadowAlphaLeft: Double
    var headShadowAlphaRight: Double
    var shelfB0Left: Double
    var shelfB1Left: Double
    var shelfB0Right: Double
    var shelfB1Right: Double
    var shelfA1: Double
    var ildLeft: Double
    var ildRight: Double
    var pinnaNotchHz: Double
    var pinnaNotchDb: Double
    var rearGain: Double
}

struct MacSlotState559: Equatable {
    var active: Bool
    var channel: Int
    var targetGain: Double
}

enum MacBinauralHrtf559 {
    static let maxSources = 16
    static let blockFrames = 256
    static let referenceDistance = 1.0
    static let defaultMaxDistance = 96.0
    static let silentBelow = 0.002
    static let headRadiusM = 0.0875
    static let speedOfSoundMps = 343.0
    static let maxDelaySamples = 48.0
    static let limiterThreshold = 0.85

    static func clampedUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    /// Origin computeSourcePose, sanitised. Nil when silent/out of range.
    static func sourcePose(
        listenerPosition: MacVec3_559,
        listenerForward: MacVec3_559,
        listenerUp: MacVec3_559,
        source: MacVec3_559,
        gain: Double,
        radius: Double = 0,
        maxDistance: Double = defaultMaxDistance,
        masterVolume: Double = 1
    ) -> MacSourcePose559? {
        guard listenerPosition.isFinite, source.isFinite else { return nil }
        let to = source - listenerPosition
        let dist = to.length
        let g = clampedUnit(gain) * clampedUnit(masterVolume)
        guard g > 0 else { return nil }
        var fade = 1.0
        if radius.isFinite, radius > 0 {
            let edge = max(abs(to.x), max(abs(to.y), abs(to.z)))
            if edge >= radius { return nil }
            let start = radius * 0.9
            if edge > start { fade = (radius - edge) / (radius - start) }
        } else {
            let limit = (maxDistance.isFinite && maxDistance > 0) ? maxDistance : defaultMaxDistance
            if dist >= limit { return nil }
            let start = limit * 0.75
            if dist > start { fade = (limit - dist) / (limit - start) }
        }
        let level = g * (referenceDistance / max(dist, referenceDistance)) * fade
        guard level >= silentBelow else { return nil }
        let fwd = listenerForward.normalized(or: MacVec3_559(x: 1, y: 0, z: 0))
        let right = fwd.cross(listenerUp).normalized(or: MacVec3_559(x: 0, y: -1, z: 0))
        let trueUp = right.cross(fwd).normalized(or: MacVec3_559(x: 0, y: 0, z: 1))
        var azimuth = 0.0
        var elevation = 0.0
        if dist > 1e-4 {
            let localX = to.dot(right)
            let localY = to.dot(fwd)
            let localZ = to.dot(trueUp)
            azimuth = atan2(localX, localY)
            if dist < referenceDistance { azimuth *= dist / referenceDistance }
            elevation = atan2(localZ, hypot(localX, localY))
        }
        return MacSourcePose559(
            position: source, gain: clampedUnit(level), distance: dist,
            azimuthRad: azimuth, elevationRad: elevation)
    }

    /// Brown-Duda head-shadow alpha for an ear; cosIncidence +1 = source
    /// on that ear's side, -1 = opposite ear.
    static func headShadowAlpha(cosIncidenceToEar: Double) -> Double {
        let theta = acos(min(max(cosIncidenceToEar.isFinite ? cosIncidenceToEar : 0, -1), 1))
        let thetaMin = 150.0 * Double.pi / 180.0
        let clamped = min(theta, thetaMin)
        let halfMin = 0.1 * 0.5
        return (1 + halfMin) + (1 - halfMin) * cos(clamped * (Double.pi / thetaMin))
    }

    /// All per-block coefficients. Nil for an unusable sample rate.
    static func earCoefficients(
        azimuthRad: Double,
        elevationRad: Double,
        distanceMeters: Double,
        sampleRateHz: Double
    ) -> MacEarCoefficients559? {
        guard sampleRateHz.isFinite, sampleRateHz >= 8000 else { return nil }
        let az = azimuthRad.isFinite ? azimuthRad : 0
        let el = elevationRad.isFinite ? min(max(elevationRad, -Double.pi / 2), Double.pi / 2) : 0
        let dist = distanceMeters.isFinite ? max(distanceMeters, 0) : 1
        let sinAz = sin(az)
        let cosAz = cos(az)
        let cosEl = cos(el)
        let sinEl = sin(el)
        let latSin = min(max(sinAz * cosEl, -1), 1)
        let latAngle = asin(latSin)
        let nearScale = dist < 0.5 ? dist / 0.5 : 1.0
        let itd = min(max(
            (headRadiusM / speedOfSoundMps) * (latAngle + latSin) * sampleRateHz * nearScale,
            -maxDelaySamples), maxDelaySamples)
        let k = (speedOfSoundMps / headRadiusM) / (2 * sampleRateHz)
        let invOnePlusK = 1 / (1 + k)
        let alphaL = headShadowAlpha(cosIncidenceToEar: -latSin)
        let alphaR = headShadowAlpha(cosIncidenceToEar: latSin)
        let ildPan = min(max(latSin * nearScale, -1), 1)
        let rearFactor = cosAz < 0 ? -cosAz : 0
        let notch = min(max(7200 + 2600 * sinEl, 5500), min(10500, sampleRateHz * 0.45))
        return MacEarCoefficients559(
            delayLeftSamples: itd > 0 ? itd : 0,
            delayRightSamples: itd < 0 ? -itd : 0,
            headShadowAlphaLeft: alphaL,
            headShadowAlphaRight: alphaR,
            shelfB0Left: (alphaL + k) * invOnePlusK,
            shelfB1Left: (k - alphaL) * invOnePlusK,
            shelfB0Right: (alphaR + k) * invOnePlusK,
            shelfB1Right: (k - alphaR) * invOnePlusK,
            shelfA1: (k - 1) * invOnePlusK,
            ildLeft: (0.5 * (1 - ildPan * 0.72)).squareRoot() * (2.0).squareRoot(),
            ildRight: (0.5 * (1 + ildPan * 0.72)).squareRoot() * (2.0).squareRoot(),
            pinnaNotchHz: notch,
            pinnaNotchDb: -4.5 - 2.5 * rearFactor,
            rearGain: 1 - 0.16 * rearFactor)
    }

    /// Origin soft limiter: linear to 0.85, tanh knee asymptoting to 1.
    static func softLimit(_ x: Double) -> Double {
        guard x.isFinite else { return 0 }
        let ax = abs(x)
        if ax <= limiterThreshold { return x }
        let excess = (ax - limiterThreshold) / (1 - limiterThreshold)
        let compressed = limiterThreshold + (1 - limiterThreshold) * tanh(excess)
        return x >= 0 ? compressed : -compressed
    }

    /// Stereo fallback (no explicit pose) -> target gain + azimuth.
    static func stereoFallback(left: Double, right: Double) -> (gain: Double, azimuthRad: Double) {
        let l = clampedUnit(left)
        let r = clampedUnit(right)
        let sum = l + r
        guard sum > 1e-6 else { return (0, 0) }
        let gain = clampedUnit((0.5 * (l * l + r * r)).squareRoot())
        let pan = min(max((r - l) / sum, -1), 1)
        return (gain, pan * Double.pi / 2)
    }

    /// Slot allocation: same channel, else first free, else quietest.
    /// Nil when there are no slots at all (origin indexed slots[0]).
    static func allocateSlot(slots: [MacSlotState559], channel: Int) -> Int? {
        guard !slots.isEmpty else { return nil }
        if let i = slots.firstIndex(where: { $0.active && $0.channel == channel }) { return i }
        if let i = slots.firstIndex(where: { !$0.active }) { return i }
        var quietest = 0
        for i in slots.indices where slots[i].targetGain < slots[quietest].targetGain {
            quietest = i
        }
        return quietest
    }

    /// Inverse head-tracking delta quaternion applied to an ear-space
    /// vector (right, forward, up). Non-finite/zero quaternion = identity.
    static func applyInverseHeadRotation(
        _ v: MacVec3_559, qx: Double, qy: Double, qz: Double, qw: Double
    ) -> MacVec3_559 {
        let norm = (qx * qx + qy * qy + qz * qz + qw * qw).squareRoot()
        guard norm.isFinite, norm >= 1e-6, v.isFinite else { return v }
        let rx = -qx / norm
        let ry = -qy / norm
        let rz = -qz / norm
        let w = qw / norm
        let tx = 2 * (ry * v.z - rz * v.y)
        let ty = 2 * (rz * v.x - rx * v.z)
        let tz = 2 * (rx * v.y - ry * v.x)
        return MacVec3_559(
            x: v.x + w * tx + (ry * tz - rz * ty),
            y: v.y + w * ty + (rz * tx - rx * tz),
            z: v.z + w * tz + (rx * ty - ry * tx))
    }
}

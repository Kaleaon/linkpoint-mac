// MacBinauralHrtf559TestVectors.swift
// Golden vectors for mirror cycle 559 (Android PR #542 binaural HRTF).
// Pure data + a self-check the Xcode test target can call; also mirrored
// by the python replica run at landing time. UNVERIFIED-ON-APPLE.
// Listener at origin facing +X, up +Z (SL Z-up), so right is -Y.

import Foundation

enum MacBinauralHrtf559TestVectors {
    struct PoseVector {
        let name: String
        let source: MacVec3_559
        let gain: Double
        let radius: Double
        let expectedGain: Double? // nil = silent / out of range
        let expectedAzimuth: Double
        let expectedElevation: Double
    }

    static let poses: [PoseVector] = [
        .init(name: "front-2m", source: .init(x: 2, y: 0, z: 0), gain: 1, radius: 0,
              expectedGain: 0.5, expectedAzimuth: 0, expectedElevation: 0),
        .init(name: "right-2m", source: .init(x: 0, y: -2, z: 0), gain: 1, radius: 0,
              expectedGain: 0.5, expectedAzimuth: 1.5707963267948966, expectedElevation: 0),
        .init(name: "left-2m", source: .init(x: 0, y: 2, z: 0), gain: 1, radius: 0,
              expectedGain: 0.5, expectedAzimuth: -1.5707963267948966, expectedElevation: 0),
        .init(name: "back-2m", source: .init(x: -2, y: 0, z: 0), gain: 1, radius: 0,
              expectedGain: 0.5, expectedAzimuth: 3.141592653589793, expectedElevation: 0),
        .init(name: "up-2m", source: .init(x: 0, y: 0, z: 2), gain: 1, radius: 0,
              expectedGain: 0.5, expectedAzimuth: 0, expectedElevation: 1.5707963267948966),
        .init(name: "near-right-centred", source: .init(x: 0, y: -0.5, z: 0), gain: 1, radius: 0,
              expectedGain: 1.0, expectedAzimuth: 0.7853981633974483, expectedElevation: 0),
        .init(name: "radius-edge-fade", source: .init(x: 9.5, y: 0, z: 0), gain: 1, radius: 10,
              expectedGain: 0.05263157894736842, expectedAzimuth: 0, expectedElevation: 0),
        .init(name: "radius-outside-silent", source: .init(x: 10, y: 0, z: 0), gain: 1, radius: 10,
              expectedGain: nil, expectedAzimuth: 0, expectedElevation: 0),
        .init(name: "max-distance-fade", source: .init(x: 84, y: 0, z: 0), gain: 1, radius: 0,
              expectedGain: 0.005952380952380952, expectedAzimuth: 0, expectedElevation: 0),
        .init(name: "nan-gain-silent", source: .init(x: 2, y: 0, z: 0), gain: .nan, radius: 0,
              expectedGain: nil, expectedAzimuth: 0, expectedElevation: 0),
    ]

    struct EarVector {
        let name: String
        let azimuth: Double
        let elevation: Double
        let distance: Double
        let sampleRate: Double
        let delayLeft: Double
        let delayRight: Double
        let ildLeft: Double
        let ildRight: Double
        let notchHz: Double
        let notchDb: Double
        let rearGain: Double
    }

    static let ears: [EarVector] = [
        .init(name: "front", azimuth: 0, elevation: 0, distance: 2, sampleRate: 44100,
              delayLeft: 0, delayRight: 0, ildLeft: 1.0, ildRight: 1.0,
              notchHz: 7200, notchDb: -4.5, rearGain: 1.0),
        .init(name: "right", azimuth: 1.5707963267948966, elevation: 0, distance: 2, sampleRate: 44100,
              delayLeft: 28.92145867644258, delayRight: 0,
              ildLeft: 0.5291502622129182, ildRight: 1.3114877048604001,
              notchHz: 7200, notchDb: -4.5, rearGain: 1.0),
        .init(name: "left", azimuth: -1.5707963267948966, elevation: 0, distance: 2, sampleRate: 44100,
              delayLeft: 0, delayRight: 28.92145867644258,
              ildLeft: 1.3114877048604001, ildRight: 0.5291502622129182,
              notchHz: 7200, notchDb: -4.5, rearGain: 1.0),
        .init(name: "back", azimuth: 3.141592653589793, elevation: 0, distance: 2, sampleRate: 44100,
              delayLeft: 0, delayRight: 0, ildLeft: 1.0, ildRight: 1.0,
              notchHz: 7200, notchDb: -7.0, rearGain: 0.84),
        .init(name: "up-notch-rises", azimuth: 0, elevation: 1.5707963267948966, distance: 2, sampleRate: 44100,
              delayLeft: 0, delayRight: 0, ildLeft: 1.0, ildRight: 1.0,
              notchHz: 9800, notchDb: -4.5, rearGain: 1.0),
        .init(name: "right-nearfield-halved", azimuth: 1.5707963267948966, elevation: 0, distance: 0.25, sampleRate: 44100,
              delayLeft: 14.46072933822129, delayRight: 0,
              ildLeft: 0.8, ildRight: 1.16619037896906,
              notchHz: 7200, notchDb: -4.5, rearGain: 1.0),
        .init(name: "right-48k", azimuth: 1.5707963267948966, elevation: 0, distance: 2, sampleRate: 48000,
              delayLeft: 31.479138695447705, delayRight: 0,
              ildLeft: 0.5291502622129182, ildRight: 1.3114877048604001,
              notchHz: 7200, notchDb: -4.5, rearGain: 1.0),
    ]

    /// Returns the names of failing vectors; empty means all pass.
    static func failures() -> [String] {
        var failed: [String] = []
        func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
        for v in poses {
            let pose = MacBinauralHrtf559.sourcePose(
                listenerPosition: .init(x: 0, y: 0, z: 0),
                listenerForward: .init(x: 1, y: 0, z: 0),
                listenerUp: .init(x: 0, y: 0, z: 1),
                source: v.source, gain: v.gain, radius: v.radius)
            switch (pose, v.expectedGain) {
            case (nil, nil):
                continue
            case let (pose?, expected?):
                if !close(pose.gain, expected)
                    || !close(pose.azimuthRad, v.expectedAzimuth)
                    || !close(pose.elevationRad, v.expectedElevation) {
                    failed.append(v.name)
                }
            default:
                failed.append(v.name)
            }
        }
        for v in ears {
            guard let c = MacBinauralHrtf559.earCoefficients(
                azimuthRad: v.azimuth, elevationRad: v.elevation,
                distanceMeters: v.distance, sampleRateHz: v.sampleRate) else {
                failed.append(v.name)
                continue
            }
            if !close(c.delayLeftSamples, v.delayLeft)
                || !close(c.delayRightSamples, v.delayRight)
                || !close(c.ildLeft, v.ildLeft)
                || !close(c.ildRight, v.ildRight)
                || !close(c.pinnaNotchHz, v.notchHz)
                || !close(c.pinnaNotchDb, v.notchDb)
                || !close(c.rearGain, v.rearGain) {
                failed.append(v.name)
            }
        }
        // Limiter + fallback + allocation + head-rotation checks.
        if !close(MacBinauralHrtf559.softLimit(0.5), 0.5) { failed.append("limiter-linear") }
        if !close(MacBinauralHrtf559.softLimit(1.0), 0.9642391233933647) { failed.append("limiter-knee") }
        if MacBinauralHrtf559.softLimit(.nan) != 0 { failed.append("limiter-nan") }
        let fb = MacBinauralHrtf559.stereoFallback(left: 0, right: 1)
        if !close(fb.gain, 0.7071067811865476)
            || !close(fb.azimuthRad, 1.5707963267948966) { failed.append("fallback-right") }
        let slots = [
            MacSlotState559(active: true, channel: 3, targetGain: 0.9),
            MacSlotState559(active: true, channel: 4, targetGain: 0.1),
        ]
        if MacBinauralHrtf559.allocateSlot(slots: slots, channel: 4) != 1 { failed.append("slot-reuse") }
        if MacBinauralHrtf559.allocateSlot(slots: slots, channel: 9) != 1 { failed.append("slot-steal-quietest") }
        if MacBinauralHrtf559.allocateSlot(slots: [], channel: 1) != nil { failed.append("slot-empty") }
        let rotated = MacBinauralHrtf559.applyInverseHeadRotation(
            .init(x: 0, y: 1, z: 0), qx: 0, qy: 0, qz: 0, qw: 1)
        if !close(rotated.y, 1) { failed.append("head-identity") }
        if MacBinauralHrtf559.earCoefficients(
            azimuthRad: 0, elevationRad: 0, distanceMeters: 2, sampleRateHz: 4000) != nil {
            failed.append("sample-rate-rejected")
        }
        return failed
    }
}

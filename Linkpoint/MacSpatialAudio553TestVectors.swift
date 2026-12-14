import Foundation

// Mirror cycle 553 (macOS) test vectors for MacSpatialAudio553
// (Android PR #568). Pure goldens; run from a debug harness or
// XCTest once Xcode proof lands (G-553-mac-2).
// UNVERIFIED-ON-APPLE.

public enum MacSpatialAudio553TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

        let listener = MacListenerPose553(
            position: MacVec3_553(x: 0, y: 0, z: 0),
            forward: MacVec3_553(x: 0, y: 1, z: 0),
            up: MacVec3_553(x: 0, y: 0, z: 1))

        // Listener-local basis: front, right, above, behind.
        let front = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: 10, z: 0),
            attenuation: 0.8)!
        check("frontForward", near(front.relativeForward, 10))
        check("frontRightZero", near(front.relativeRight, 0))
        check("frontDistanceComputed", near(front.distanceMeters, 10))
        check("frontAttenuation", near(front.attenuation, 0.8))
        let right = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 10, y: 0, z: 0),
            attenuation: 1)!
        check("rightPositive", near(right.relativeRight, 10))
        check("rightForwardZero", near(right.relativeForward, 0))
        let above = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: 0, z: 5),
            attenuation: 1)!
        check("abovePositive", near(above.relativeUp, 5))
        // Facing +X, right hand points -Y (Z-up region space).
        let east = MacListenerPose553(
            position: MacVec3_553(x: 0, y: 0, z: 0),
            forward: MacVec3_553(x: 1, y: 0, z: 0),
            up: MacVec3_553(x: 0, y: 0, z: 1))
        let south = MacSpatialAudio553.channelSpatialState(
            listener: east, source: MacVec3_553(x: 0, y: -3, z: 0),
            attenuation: 1)!
        check("eastFacingRightIsSouth", near(south.relativeRight, 3))

        // Defect not copied: up parallel to forward derives a
        // fallback basis instead of zeroing local coordinates.
        let vertical = MacListenerPose553(
            position: MacVec3_553(x: 0, y: 0, z: 0),
            forward: MacVec3_553(x: 0, y: 0, z: 1),
            up: MacVec3_553(x: 0, y: 0, z: 1))
        let vState = MacSpatialAudio553.channelSpatialState(
            listener: vertical, source: MacVec3_553(x: 4, y: 0, z: 0),
            attenuation: 1)
        check("parallelUpFallback", vState != nil
            && near(abs(vState!.relativeRight), 4))
        // Defect not copied: non-finite input rejected, not NaN.
        check("nanSourceRejected", MacSpatialAudio553.channelSpatialState(
            listener: listener,
            source: MacVec3_553(x: .nan, y: 0, z: 0),
            attenuation: 1) == nil)
        check("nanAttenuationRejected",
              MacSpatialAudio553.channelSpatialState(
                listener: listener, source: MacVec3_553(x: 0, y: 1, z: 0),
                attenuation: .nan) == nil)
        check("zeroForwardRejected", MacSpatialAudio553.channelSpatialState(
            listener: MacListenerPose553(
                position: MacVec3_553(x: 0, y: 0, z: 0),
                forward: MacVec3_553(x: 0, y: 0, z: 0),
                up: MacVec3_553(x: 0, y: 0, z: 1)),
            source: MacVec3_553(x: 0, y: 1, z: 0),
            attenuation: 1) == nil)
        // Attenuation clamps to the 0...1 scalar contract.
        check("attenuationClamped", near(
            MacSpatialAudio553.channelSpatialState(
                listener: listener, source: MacVec3_553(x: 0, y: 1, z: 0),
                attenuation: 2)!.attenuation, 1))

        // 5.1 panning goldens.
        let frontGains = MacSpatial51Panning553.gains(for: front)
        check("frontCenterOnly", near(frontGains.fc, 0.8)
            && near(frontGains.fl, 0) && near(frontGains.fr, 0)
            && near(frontGains.lfe, 0))
        let rightGains = MacSpatial51Panning553.gains(for: right)
        // Azimuth 90: FR/BR pair, t = 2/3, cos/sin of 60 degrees.
        check("rightPair", near(rightGains.fr, 0.5)
            && near(rightGains.br, 0.8660254037844386))
        check("rightEnergy", near(rightGains.energy, 1))
        let behind = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: -10, z: 0),
            attenuation: 1)!
        let behindGains = MacSpatial51Panning553.gains(for: behind)
        check("behindPair", near(behindGains.bl, 0.7071067811865476)
            && near(behindGains.br, 0.7071067811865476))
        // At the listener: omnidirectional, energy = attenuation.
        let atEar = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: 0, z: 0),
            attenuation: 1)!
        let omni = MacSpatial51Panning553.gains(for: atEar)
        check("omniAtListener", near(omni.fl, MacSpatial51Panning553.omniGain)
            && near(omni.fc, MacSpatial51Panning553.omniGain)
            && near(omni.energy, 1) && near(omni.lfe, 0))
        // Close-range blend keeps total energy (Android dipped).
        let close = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: 0.5, z: 0),
            attenuation: 0.6)!
        let closeGains = MacSpatial51Panning553.gains(for: close)
        check("closeBlendEnergy", near(closeGains.energy, 0.6))
        check("closeBlendFrontLeads", closeGains.fc > closeGains.fl
            && closeGains.fl > 0)
        // Defect not copied: elevation fades directionality.
        let elevated = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: 1, z: 10),
            attenuation: 1)!
        let elevatedGains = MacSpatial51Panning553.gains(for: elevated)
        check("elevatedNearOmni", elevatedGains.fc > elevatedGains.fl
            && elevatedGains.fl > 0.4 && near(elevatedGains.energy, 1))
        // Silent channel stays silent.
        let silent = MacSpatialAudio553.channelSpatialState(
            listener: listener, source: MacVec3_553(x: 0, y: 5, z: 0),
            attenuation: 0)!
        check("silentZero", near(
            MacSpatial51Panning553.gains(for: silent).energy, 0))

        // Status gate: every condition required, preference
        // defaults on, stereo route never active.
        var status = MacSpatialStatus553()
        check("defaultPreferenceOn", status.userPreferenceEnabled
            && MacSpatialSettings553.defaultEnabled)
        check("inactiveByDefault", !status.isActive)
        status.osSupportsSpatial = true
        status.routeAvailable = true
        status.systemEnabled = true
        status.headTrackerAvailable = true
        status.canSpatializeMultichannel = true
        status.route = .headTrackedHeadphones
        check("activeWhenAllHold", status.isActive)
        status.userPreferenceEnabled = false
        check("preferenceOffInactive", !status.isActive)
        status.userPreferenceEnabled = true
        status.route = .stereo
        check("stereoRouteInactive", !status.isActive)
        status.route = .multichannel51
        status.headTrackerAvailable = false
        check("noHeadTrackerInactive", !status.isActive)

        // Routing: cap 8 spatial, loudest first, rest stereo;
        // inactive status sends everything to stereo (fallback),
        // and a hot-swap re-route drops/doubles nothing.
        status.headTrackerAvailable = true
        let candidates = (0..<10).map {
            MacSpatialVoiceCandidate553(
                channel: $0, attenuation: Double(10 - $0) / 10,
                distanceMeters: Double($0))
        }
        let routed = MacSpatialRouting553.route(
            candidates: candidates, status: status)
        check("voiceCap", routed.spatial.count == 8
            && routed.stereo == [8, 9])
        check("loudestSpatial", routed.spatial.contains(0))
        var off = status
        off.userPreferenceEnabled = false
        let fallback = MacSpatialRouting553.route(
            candidates: candidates, status: off)
        check("fallbackAllStereo", fallback.spatial.isEmpty
            && fallback.stereo.count == 10)
        check("hotSwapConservesChannels",
              Set(routed.spatial + routed.stereo)
                == Set(fallback.stereo))
        // Invalid candidates never occupy a spatial voice.
        let dirty = MacSpatialRouting553.route(
            candidates: [
                MacSpatialVoiceCandidate553(
                    channel: 1, attenuation: .nan, distanceMeters: 1),
                MacSpatialVoiceCandidate553(
                    channel: 2, attenuation: 0.5, distanceMeters: 1),
            ], status: status)
        check("invalidCandidateDropped", dirty.spatial == [2]
            && dirty.stereo.isEmpty)

        // Settings surface descriptors.
        check("preferenceKey",
              MacSpatialSettings553.preferenceKey
                == "headTrackedSpatialAudio")
        check("shortcut", MacSpatialSettings553.shortcutKeyEquivalent == "s"
            && MacSpatialSettings553.shortcutModifiers
                == ["command", "option"])

        return failures
    }
}

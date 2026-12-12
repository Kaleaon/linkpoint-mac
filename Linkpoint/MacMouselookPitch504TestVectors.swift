import Foundation

// Mirror cycle 504 (macOS): Android PR #324 mouselook
// pitch normalisation. Vectors pin the boundary
// negation + asymmetric clamps (incl. the lossy
// round-trips), signed orbit in both families,
// unified drag, orbit-space capture, raw restore,
// and the non-finite sanitisation Android lacks.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacMouselookPitch504TestVectors {
    static func pinnedVectors504() -> [String: Bool] {
        typealias P = MacMouselookPitch504
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) <= 1e-5
        }
        var out: [String: Bool] = [:]

        // Boundary negation preserves look direction.
        out["enterNegates"] = near(
            P.transitionPitch(from: .follow, to: .mouselook,
                              pitch: 0.32), -0.32)
        out["leaveNegates"] = near(
            P.transitionPitch(from: .mouselook, to: .follow,
                              pitch: -0.32), 0.32)
        out["leaveToPanNegates"] = near(
            P.transitionPitch(from: .mouselook, to: .cameraPan,
                              pitch: -0.32), 0.32)
        out["leaveToFreeOrbitNegates"] = near(
            P.transitionPitch(from: .mouselook, to: .freeOrbit,
                              pitch: -0.32), 0.32)
        out["enterFromPanNegates"] = near(
            P.transitionPitch(from: .cameraPan, to: .mouselook,
                              pitch: 0.32), -0.32)
        // Same mode / same family: untouched (idempotent
        // force-mouselook, follow<->freeOrbit<->pan).
        out["sameModeIdempotent"] = near(
            P.transitionPitch(from: .mouselook, to: .mouselook,
                              pitch: -0.32), -0.32)
        out["orbitFamilyUntouched"] =
            near(P.transitionPitch(from: .follow,
                                   to: .freeOrbit, pitch: 0.9), 0.9)
            && near(P.transitionPitch(from: .freeOrbit,
                                      to: .cameraPan,
                                      pitch: -0.4), -0.4)
        // Asymmetric entry/exit clamps, lossy round-trip.
        out["entryClamp"] = near(
            P.transitionPitch(from: .follow, to: .mouselook,
                              pitch: 1.4), -1.2)
        out["entryClampNegative"] = near(
            P.transitionPitch(from: .follow, to: .mouselook,
                              pitch: -0.45), 0.45)
        out["exitClamp"] = near(
            P.transitionPitch(from: .mouselook, to: .follow,
                              pitch: 0.9), -0.45)
        out["exitClampHigh"] = near(
            P.transitionPitch(from: .mouselook, to: .follow,
                              pitch: -1.42), 1.42)
        out["lossyRoundTrip"] = near(
            P.transitionPitch(
                from: .mouselook, to: .follow,
                pitch: P.transitionPitch(from: .follow,
                                         to: .mouselook,
                                         pitch: 1.4)), 1.2)

        // Signed orbit: +deltaPitch tilts up everywhere.
        out["orbitMouselookAdds"] = near(
            P.orbitPitch(mouselook: true, pitch: 0,
                         deltaPitch: 0.2), 0.2)
        out["orbitFollowSubtracts"] = near(
            P.orbitPitch(mouselook: false, pitch: 0,
                         deltaPitch: 0.2), -0.2)
        out["orbitMouselookClamps"] =
            near(P.orbitPitch(mouselook: true, pitch: 0,
                              deltaPitch: 5), 1.42)
            && near(P.orbitPitch(mouselook: true, pitch: 0,
                                 deltaPitch: -5), -1.42)
        out["orbitFollowClamps"] =
            near(P.orbitPitch(mouselook: false, pitch: 0,
                              deltaPitch: 5), -0.45)
            && near(P.orbitPitch(mouselook: false, pitch: 0,
                                 deltaPitch: -5), 1.42)

        // Unified drag: -dy*0.004, -dx*0.006, all modes.
        out["dragPitchUnified"] =
            near(P.mouseDragPitchDelta(deltaYPoints: 50), -0.2)
            && near(P.mouseDragPitchDelta(deltaYPoints: -50), 0.2)
        out["dragYaw"] =
            near(P.mouseDragYawDelta(deltaXPoints: 50), -0.3)
        // Drag net effect: follow pitch rises with +dy,
        // mouselook pitch falls (Android drag feel).
        out["dragNetFollow"] = near(
            P.orbitPitch(mouselook: false, pitch: 0,
                         deltaPitch: P.mouseDragPitchDelta(
                            deltaYPoints: 50)), 0.2)
        out["dragNetMouselook"] = near(
            P.orbitPitch(mouselook: true, pitch: 0,
                         deltaPitch: P.mouseDragPitchDelta(
                            deltaYPoints: 50)), -0.2)

        // Capture stores orbit-space pitch.
        out["captureMouselookNegates"] = near(
            P.capturePitch(mouselook: true, pitch: -0.32), 0.32)
        out["captureOrbitKeeps"] = near(
            P.capturePitch(mouselook: false, pitch: 0.55), 0.55)
        out["captureClamps"] =
            near(P.capturePitch(mouselook: true, pitch: 0.9),
                 -0.45)
            && near(P.capturePitch(mouselook: false, pitch: 9),
                    1.42)

        // Raw restore never flips.
        out["rawRestoreKeeps"] =
            near(P.rawRestorePitch(pitch: -0.32), -0.32)
            && near(P.rawRestorePitch(pitch: 1.42), 1.42)

        // Non-finite sanitisation (Android defect).
        out["nanPitchSanitised"] =
            near(P.transitionPitch(from: .follow,
                                   to: .mouselook,
                                   pitch: .nan), -0.32)
            && near(P.rawRestorePitch(pitch: .infinity), 0.32)
        out["nanDeltaNoOp"] =
            near(P.orbitPitch(mouselook: true, pitch: 0.1,
                              deltaPitch: .nan), 0.1)
            && P.mouseDragPitchDelta(deltaYPoints: .nan) == 0
            && P.mouseDragYawDelta(deltaXPoints: .infinity) == 0

        // Rig integration: didSet conversion, no
        // double-negation through helpers, zoom exit.
        var rig = MacCameraRigState()
        rig.pitch = 0.32
        rig.mode = .mouselook
        out["rigDirectModeFlips"] = near(rig.pitch, -0.32)
        rig.mode = .mouselook
        out["rigSameModeNoFlip"] = near(rig.pitch, -0.32)
        rig.toggleMouselook()
        out["rigToggleBackFlipsOnce"] =
            rig.mode == .follow && near(rig.pitch, 0.32)
        rig.toggleMouselook()
        out["rigToggleInFlipsOnce"] =
            rig.mode == .mouselook && near(rig.pitch, -0.32)
        rig.enterCameraOnlyPan()
        out["rigPanFlipsOnce"] =
            rig.mode == .cameraPan && near(rig.pitch, 0.32)
        rig.cycleMode()
        out["rigCycleToMouselookFlips"] =
            rig.mode == .mouselook && near(rig.pitch, -0.32)
        rig.cycleMode(avatarYaw: 0)
        out["rigCycleToFollowFlips"] =
            rig.mode == .follow && near(rig.pitch, 0.32)
        // Cumulative zoom-out: two 0.15 steps exit,
        // a zoom-in resets the accumulator.
        rig.mode = .mouselook
        rig.zoom(deltaMeters: 0.15)
        let stayedIn = rig.mode == .mouselook
        rig.zoom(deltaMeters: -0.1)
        rig.zoom(deltaMeters: 0.15)
        out["rigZoomAccumResets"] =
            stayedIn && rig.mode == .mouselook
        rig.zoom(deltaMeters: 0.15)
        out["rigZoomAccumExits"] =
            rig.mode == .follow && near(rig.distance, 2.5)
            && near(rig.pitch, 0.32)
        // Capture from mouselook, snap back in follow.
        rig.mode = .mouselook
        let captured = rig.captureCustomAngle(avatarYaw: 0)
        out["rigCaptureOrbitSpace"] = near(captured.pitchRad,
                                           0.32)
        // Raw restore bypasses the flip.
        rig.restoreRaw(mode: .mouselook, pitch: -0.32)
        out["rigRestoreRawNoFlip"] =
            rig.mode == .mouselook && near(rig.pitch, -0.32)
        rig.restoreRaw(mode: .follow, pitch: 0.32)
        out["rigRestoreRawOrbit"] =
            rig.mode == .follow && near(rig.pitch, 0.32)

        // Quick-prefs rig toggle flips too (cycle 344).
        var quick = MacQuickCameraRig()
        quick.toggleMouselook()
        out["quickToggleFlips"] =
            quick.mode == .mouselook && near(quick.pitch, -0.32)
        quick.toggleMouselook()
        out["quickToggleBackFlips"] =
            quick.mode == .orbit && near(quick.pitch, 0.32)
        return out
    }
}

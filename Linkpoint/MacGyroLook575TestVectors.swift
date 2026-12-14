import Foundation

// Golden vectors for mirror cycle 575 (Linkpoint-Apple 8983e4a3,
// Android PR #487 gyro look owed on macOS). Pure self-check;
// mirrored by the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

enum MacGyroLook575TestVectors {
    static func selfCheck() -> [String] {
        var failed: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failed.append(name) }
        }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

        // Sensitivity validation: finite-only, clamped.
        check("sens-nan", MacGyroLook575.validatedSensitivity(.nan) == 1.0)
        check("sens-inf", MacGyroLook575.validatedSensitivity(.infinity) == 1.0)
        check("sens-low", MacGyroLook575.validatedSensitivity(0.01) == 0.25)
        check("sens-high", MacGyroLook575.validatedSensitivity(9) == 2.0)
        check("sens-mid", MacGyroLook575.validatedSensitivity(1.5) == 1.5)

        // Source gate: no source, no tracking, menu disabled w/ reason.
        check("track-no-source", !MacGyroLook575.shouldTrack(
            source: .unavailable, enabled: true, isActive: true,
            stereoEnabled: false, appActive: true, isKeyWindow: true))
        check("track-ok", MacGyroLook575.shouldTrack(
            source: .externalMotionDevice, enabled: true, isActive: true,
            stereoEnabled: false, appActive: true, isKeyWindow: true))
        check("track-nonkey", !MacGyroLook575.shouldTrack(
            source: .externalMotionDevice, enabled: true, isActive: true,
            stereoEnabled: false, appActive: true, isKeyWindow: false))
        check("track-stereo", !MacGyroLook575.shouldTrack(
            source: .externalMotionDevice, enabled: true, isActive: true,
            stereoEnabled: true, appActive: true, isKeyWindow: true))
        let noSource = MacGyroLook575.recenterPresentation(
            source: .unavailable, enabled: true, stereoEnabled: false,
            phototoolsGyroActive: false)
        check("menu-no-source", !noSource.chipVisible && !noSource.menuEnabled
              && noSource.disabledReasonKey == "shell_gyro_unavailable_no_source")
        let ready = MacGyroLook575.recenterPresentation(
            source: .externalMotionDevice, enabled: true,
            stereoEnabled: false, phototoolsGyroActive: false)
        check("menu-ready", ready.chipVisible && ready.menuEnabled
              && ready.disabledReasonKey == nil)

        // Chip is pointer-sized and font-scaled (origin defect:
        // raw unscaled footnote on a 44 pt touch chip).
        check("chip-pointer", MacGyroLook575.chipMinHeightPt == 28)
        check("chip-scaled", MacGyroLook575.chipUsesUiFontScale)
        check("escape", !MacGyroLook575.escapeClosesWindow)

        // State machine: baseline, deadzone, smoothing, recenter.
        var w = MacGyroLookWindowState575(windowID: "main")
        check("start-no-source", !w.start(source: .unavailable) && !w.isTracking)
        check("start", w.start(source: .externalMotionDevice) && w.isTracking)
        check("baseline-nil", w.process(yawRad: 0, pitchRad: 0,
                                        horizontalMagnitude: 1) == nil)
        check("deadzone-nil", w.process(yawRad: 0.001, pitchRad: 0,
                                        horizontalMagnitude: 1) == nil)
        // raw yaw step 0.1 from 0.001: smoothed = .35*(0.099-~0)
        // after deadzone sample smoothed yaw = .35*(0-0)=0.
        let d = w.process(yawRad: 0.101, pitchRad: 0, horizontalMagnitude: 1)
        check("smoothed", d != nil && near(d!.deltaYaw, 0.35 * 0.1)
              && d!.deltaPitch == 0)
        // Non-finite sample does not poison the baseline.
        check("nan-nil", w.process(yawRad: .nan, pitchRad: 0,
                                   horizontalMagnitude: 1) == nil)
        let d2 = w.process(yawRad: 0.101, pitchRad: 0, horizontalMagnitude: 1)
        check("after-nan", d2 != nil && near(d2!.deltaYaw, 0.65 * 0.35 * 0.1))
        // Recenter: next sample re-baselines, no jump.
        w.recenter()
        check("recenter-pose", w.isAtReferencePose)
        check("recenter-baseline", w.process(yawRad: 2.0, pitchRad: 0.5,
                                             horizontalMagnitude: 1) == nil)
        // Zenith: yaw freezes, pitch still moves.
        let dz = w.process(yawRad: 2.5, pitchRad: 0.6, horizontalMagnitude: 0.01)
        check("zenith", dz != nil && dz!.deltaYaw == 0
              && near(dz!.deltaPitch, 0.35 * 0.1))
        // Per-window isolation.
        var other = MacGyroLookWindowState575(windowID: "alt")
        check("per-window", !other.isTracking && other.isAtReferencePose)
        other.setSensitivity(100)
        check("per-window-sens", other.sensitivity == 2.0
              && w.sensitivity == 1.0)
        w.stop()
        check("stop", !w.isTracking
              && w.process(yawRad: 0, pitchRad: 0,
                           horizontalMagnitude: 1) == nil)

        // Clamp: huge step saturates at maxStep after smoothing.
        var c = MacGyroLookWindowState575(windowID: "clamp")
        _ = c.start(source: .externalMotionDevice)
        c.setSensitivity(2.0)
        _ = c.process(yawRad: 0, pitchRad: 0, horizontalMagnitude: 1)
        let big = c.process(yawRad: 3.0, pitchRad: 0, horizontalMagnitude: 1)
        check("clamp", big != nil && big!.deltaYaw == MacGyroLook575.maxStepRad)

        // Rig: pitch limits by mode, sit clear, finite guard.
        var rig = MacGyroRigState575()
        check("rig-zero", !rig.applyDelta(deltaYaw: 0, deltaPitch: 0)
              && rig.sitCameraClearCount == 0)
        check("rig-nan", !rig.applyDelta(deltaYaw: .nan, deltaPitch: 0))
        check("rig-orbit", rig.applyDelta(deltaYaw: 0.1, deltaPitch: 0.2)
              && near(rig.yaw, 0.1) && near(rig.pitch, -0.2)
              && rig.sitCameraClearCount == 1)
        rig.isMouselook = true
        _ = rig.applyDelta(deltaYaw: 0, deltaPitch: -5)
        check("rig-pitch-floor", rig.pitch == -1.42)
        _ = rig.applyDelta(deltaYaw: 0, deltaPitch: 10)
        check("rig-pitch-ceil", rig.pitch == 1.42)

        // Preference defaults: off, sensitivity 1, mac keys.
        let prefs = MacGyroLookPreferences575()
        check("prefs-default", !prefs.enabled && prefs.sensitivity == 1.0)
        check("prefs-keys", MacGyroLookPreferences575.enabledKey
              == "linkpoint.macMotionLook.enabled")
        return failed
    }
}

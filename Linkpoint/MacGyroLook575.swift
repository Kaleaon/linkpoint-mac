import Foundation

// MARK: - Motion (gyro) look, macOS translation (mirror cycle 575)
//
// Origin: Linkpoint-Apple 8983e4a3 (parent 1eaece17) fixed the
// SwiftPM runtime layer: (1) GyroRecenterChipView used a raw
// .font(.footnote), bypassing UI font scaling — now
// .linkpointFont(.footnote); (2) a retired-skybox test expectation
// (destroyed on destroyRetired/second update, not immediately);
// (3) a Lighting header indent expectation in a test. Items (2)
// and (3) are test-expectation fixes with no macOS behaviour to
// mirror: MacReflectionsManager already carries the
// retired-not-destroyed-until-consumers-switch contract, and mac
// has no MotionAndShadowSharedControlsPolicyTests indent pin.
//
// The substantive gap is the one behind item (1): Android PR #487
// handheld gyro look (iOS mirror cycle 561) was still owed on
// macOS. macOS translation, never an iOS copy: a Mac has no
// handheld device-motion sensor and no interface-orientation
// remap, no 44 pt touch chip, no scene lifecycle. Motion look on
// macOS is therefore source-gated — it can only track when an
// external motion source actually reports samples; with no
// source the View-menu item is present but disabled with a
// reason, and mouse/trackpad orbit + keyboard remain the camera
// path (never a fake sensor). State is per window, tracking only
// in the key window of the active app, recenter is a View-menu
// item (Cmd-Opt-G) plus a pointer-sized status chip whose label
// goes through MacUiFontScale (the origin defect was a raw,
// unscaled font). No protocol behaviour is invented; deltas feed
// the existing camera rig at wiring time (G-575-mac-1).
// UNVERIFIED-ON-APPLE (no Xcode here).

/// Where motion samples could come from on a desktop Mac.
/// `.unavailable` is the honest default: no built-in handheld
/// gyro is assumed, ever.
enum MacMotionSource575: String, Equatable {
    case unavailable
    case externalMotionDevice

    var canReportSamples: Bool { self == .externalMotionDevice }
}

enum MacGyroLook575 {
    // Behaviour constants pinned from Android PR #487 / iOS 561.
    static let deadzoneRad = 0.0015
    static let smoothingAlpha = 0.35
    static let settleEpsilonRad = 1e-4
    static let maxStepRad = 0.35
    static let zenithHorizontalEpsilon = 0.08
    static let defaultSensitivity = 1.0
    static let minSensitivity = 0.25
    static let maxSensitivity = 2.0

    // macOS parameters (not iOS): pointer target, menu shortcut,
    // chip label routed through UI font scaling.
    static let chipMinHeightPt = 28.0
    static let chipBaseFontPt = 11.0
    static let chipUsesUiFontScale = true
    static let recenterMenuTitleKey = "shell_gyro_recenter"
    static let toggleMenuTitleKey = "shell_gyro_look_toggle"
    static let recenterShortcut = "cmd-opt-g"
    static let escapeClosesWindow = false

    static func validatedSensitivity(_ raw: Double) -> Double {
        guard raw.isFinite else { return defaultSensitivity }
        return min(max(raw, minSensitivity), maxSensitivity)
    }

    /// Track only with a real source, preference on, world
    /// active, no stereo/XR, app active, and this window key.
    /// A non-key window never consumes motion samples.
    static func shouldTrack(source: MacMotionSource575, enabled: Bool,
                            isActive: Bool, stereoEnabled: Bool,
                            appActive: Bool, isKeyWindow: Bool) -> Bool {
        source.canReportSamples && enabled && isActive
            && !stereoEnabled && appActive && isKeyWindow
    }

    /// Recenter chip + menu item enablement. Unlike iOS the
    /// menu item stays visible when unavailable (desktop menu
    /// convention) but disabled, with the reason named.
    static func recenterPresentation(source: MacMotionSource575,
                                     enabled: Bool, stereoEnabled: Bool,
                                     phototoolsGyroActive: Bool)
        -> (chipVisible: Bool, menuEnabled: Bool, disabledReasonKey: String?) {
        if !source.canReportSamples {
            return (false, false, "shell_gyro_unavailable_no_source")
        }
        if stereoEnabled {
            return (false, false, "shell_gyro_unavailable_stereo")
        }
        if phototoolsGyroActive {
            return (false, false, "shell_gyro_unavailable_phototools")
        }
        if !enabled {
            return (false, false, "shell_gyro_unavailable_disabled")
        }
        return (true, true, nil)
    }

    static func wrapAngleRad(_ angle: Double) -> Double {
        var a = angle
        while a > Double.pi { a -= 2 * Double.pi }
        while a < -Double.pi { a += 2 * Double.pi }
        return a
    }
}

/// Per-window motion-look state. Two windows never share a
/// baseline; closing one window cannot recenter another.
struct MacGyroLookWindowState575: Equatable {
    let windowID: String
    private(set) var isTracking = false
    private(set) var sensitivity = MacGyroLook575.defaultSensitivity
    private(set) var isAtReferencePose = true

    private var lastYaw: Double?
    private var lastPitch: Double?
    private var smoothedDeltaYaw = 0.0
    private var smoothedDeltaPitch = 0.0

    init(windowID: String) { self.windowID = windowID }

    mutating func setSensitivity(_ raw: Double) {
        sensitivity = MacGyroLook575.validatedSensitivity(raw)
    }

    /// Idempotent; an unavailable source never starts tracking.
    @discardableResult
    mutating func start(source: MacMotionSource575) -> Bool {
        guard source.canReportSamples, !isTracking else { return isTracking }
        resetBaseline()
        isTracking = true
        return true
    }

    mutating func stop() {
        guard isTracking else { return }
        isTracking = false
        resetBaseline()
    }

    /// Zero the reference pose; next sample re-baselines, no jump.
    mutating func recenter() {
        isAtReferencePose = true
        lastYaw = nil
        lastPitch = nil
        smoothedDeltaYaw = 0
        smoothedDeltaPitch = 0
    }

    private mutating func resetBaseline() { recenter() }

    /// Feed one yaw/pitch sample (radians, SL Z-up convention as
    /// iOS 561). No orientation remap on desktop. Returns the
    /// smoothed, sensitivity-scaled, clamped delta, or nil for
    /// baseline/deadzone/non-finite samples. A non-finite sample
    /// never poisons the baseline.
    mutating func process(yawRad: Double, pitchRad: Double,
                          horizontalMagnitude: Double)
        -> (deltaYaw: Double, deltaPitch: Double)? {
        guard isTracking else { return nil }
        guard yawRad.isFinite, pitchRad.isFinite,
              horizontalMagnitude.isFinite else { return nil }
        let prevYaw = lastYaw
        let prevPitch = lastPitch
        lastYaw = yawRad
        lastPitch = pitchRad
        guard let prevYaw, let prevPitch else { return nil }

        let rawYaw = horizontalMagnitude
            < MacGyroLook575.zenithHorizontalEpsilon
            ? 0 : MacGyroLook575.wrapAngleRad(yawRad - prevYaw)
        let rawPitch = pitchRad - prevPitch
        let dzYaw = abs(rawYaw) < MacGyroLook575.deadzoneRad ? 0 : rawYaw
        let dzPitch = abs(rawPitch) < MacGyroLook575.deadzoneRad ? 0 : rawPitch

        smoothedDeltaYaw += MacGyroLook575.smoothingAlpha
            * (dzYaw - smoothedDeltaYaw)
        smoothedDeltaPitch += MacGyroLook575.smoothingAlpha
            * (dzPitch - smoothedDeltaPitch)
        if abs(smoothedDeltaYaw) < MacGyroLook575.settleEpsilonRad {
            smoothedDeltaYaw = 0
        }
        if abs(smoothedDeltaPitch) < MacGyroLook575.settleEpsilonRad {
            smoothedDeltaPitch = 0
        }
        isAtReferencePose = smoothedDeltaYaw == 0 && smoothedDeltaPitch == 0

        let clampedYaw = min(max(smoothedDeltaYaw * sensitivity,
                                 -MacGyroLook575.maxStepRad),
                             MacGyroLook575.maxStepRad)
        let clampedPitch = min(max(smoothedDeltaPitch * sensitivity,
                                   -MacGyroLook575.maxStepRad),
                               MacGyroLook575.maxStepRad)
        guard clampedYaw != 0 || clampedPitch != 0 else { return nil }
        return (clampedYaw, clampedPitch)
    }
}

/// Camera-rig delta contract (Android applyGyroDelta via iOS
/// 561): finite-guarded, mode-aware pitch limits, a nonzero
/// delta clears any sit-camera override (reported to the rig).
struct MacGyroRigState575: Equatable {
    var yaw = 0.0
    var pitch = 0.0
    var isMouselook = false
    private(set) var sitCameraClearCount = 0

    @discardableResult
    mutating func applyDelta(deltaYaw: Double, deltaPitch: Double) -> Bool {
        guard deltaYaw.isFinite, deltaPitch.isFinite else { return false }
        guard deltaYaw != 0 || deltaPitch != 0 else { return false }
        sitCameraClearCount += 1
        yaw = MacGyroLook575.wrapAngleRad(yaw + deltaYaw)
        let signedPitch = isMouselook ? deltaPitch : -deltaPitch
        let minPitch = isMouselook ? -1.42 : -0.45
        pitch = min(max(pitch + signedPitch, minPitch), 1.42)
        return true
    }
}

/// Persisted preference: motion look default off, validated
/// sensitivity. Keys are mac-specific; the iOS handheld keys
/// are not reused (different parameter, different shell).
struct MacGyroLookPreferences575: Equatable {
    var enabled = false
    var sensitivity = MacGyroLook575.defaultSensitivity

    static let enabledKey = "linkpoint.macMotionLook.enabled"
    static let sensitivityKey = "linkpoint.macMotionLook.sensitivity"

    static func load(from defaults: UserDefaults = .standard)
        -> MacGyroLookPreferences575 {
        var prefs = MacGyroLookPreferences575()
        prefs.enabled = defaults.bool(forKey: enabledKey)
        if defaults.object(forKey: sensitivityKey) != nil {
            prefs.sensitivity = MacGyroLook575.validatedSensitivity(
                defaults.double(forKey: sensitivityKey))
        }
        return prefs
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: Self.enabledKey)
        defaults.set(MacGyroLook575.validatedSensitivity(sensitivity),
                     forKey: Self.sensitivityKey)
    }
}

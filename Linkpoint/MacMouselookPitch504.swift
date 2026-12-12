import Foundation

// Mirror cycle 504 (macOS) — Android PR #324
// "Normalize camera pitch input and MOUSELOOK
// transitions in CameraRig": merge fad2e07f, feature
// b81f166e (parent 9173f6b6, in delta
// 8707335d..30a0456e; CameraRig.kt +62/-50 plus 3 test
// files), read exactly via PAT gh_compare/gh_file
// (GH_LIMIT=1000000, uppercase GET). The rest of the
// delta (#384 voice, #375 shell registry, #362
// Phototools dismiss, #358 overlay semantics) is
// outside this bounded chunk.
//
// Exact Android semantics:
//  - Pitch sign convention differs by mode family:
//    orbit-family pitch 0.32 looks DOWN, mouselook
//    pitch -0.32 looks down. Crossing the MOUSELOOK
//    boundary therefore negates pitch to preserve
//    look direction.
//  - The negation is centralised in the `mode`
//    setter: leaving MOUSELOOK for any other mode
//    sets pitch = clamp(-pitch, -0.45, 1.42);
//    entering MOUSELOOK from any other mode sets
//    pitch = clamp(-pitch, -1.2, 1.2); non-mouselook
//    to non-mouselook and same-mode assignment leave
//    pitch untouched. Any actual mode change also
//    resets the mouselook zoom-out accumulator.
//    The scattered per-helper flips (zoom, pan,
//    focusOn, enter*, toggle, cycle) are removed —
//    helpers just assign mode, so no double-negation.
//    Re-asserting MOUSELOOK (applySitCamera
//    forceMouselook) is idempotent.
//  - orbit(deltaYaw, deltaPitch): positive
//    deltaPitch now tilts the look UP in every mode:
//    pitch += deltaPitch in MOUSELOOK, pitch -=
//    deltaPitch otherwise; clamped to [-1.42, 1.42]
//    in MOUSELOOK, [-0.45, 1.42] otherwise.
//  - handleTouchDrag unifies to orbit(deltaYaw:
//    -dx*0.006, deltaPitch: -dy*0.004) for every
//    non-pan mode (drag feel unchanged; the sign
//    lives in orbit now, not the drag site).
//  - captureCustomAngle stores orbit-space pitch:
//    in MOUSELOOK it negates before clamping to
//    [-0.45, 1.42], so a captured angle snapped back
//    in ORBIT/FOCUS reproduces the same look.
//  - copyFrom / applyBookmark bypass the setter
//    (_mode direct): raw mode+pitch restore never
//    flips. snap/reset assign mode then overwrite
//    pitch, so the transient flip is discarded.
//
// macOS PARAMETERS (translation, never an iOS/Android
// copy): mouse drag in points in the world window
// (menu-bar/keyboard mode commands, multi-window;
// no touch/safe-area/iOS lifecycle parameters).
// Credited, fixed in place rather than duplicated:
// MacCameraRigState (cycle 415 coupling translation
// in CameraPresets.swift) gains the centralised
// didSet conversion, signed orbit, unified drag,
// orbit-space capture and the cumulative zoom-out
// accumulator its simplified zoom lacked;
// MacQuickCameraRig (cycle 344) toggle now flips
// instead of clamp-only. MacCameraBookmark494 codec
// (cycle 494) already clamps stored pitch
// [-1.42, 1.42]; applying it must use restoreRaw.
//
// Defects recorded, not copied: Android pitch is a
// public unclamped var — a non-finite pitch or orbit
// delta propagates NaN through coerceIn and poisons
// the rig; here non-finite pitch sanitises to the
// 0.32 default and a non-finite delta is a no-op.
// The boundary clamps are lossy by design (orbit
// 1.4 -> mouselook -1.2 -> orbit 1.2; mouselook
// 0.9 -> orbit -0.45): kept verbatim, pinned in
// vectors, not "fixed" into a wider range Android
// does not have.
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacMouselookPitch504 {
    static let orbitMinPitch: Float = -0.45
    static let orbitMaxPitch: Float = 1.42
    static let mouselookMinPitch: Float = -1.42
    static let mouselookEntryLimit: Float = 1.2
    static let defaultPitch: Float = 0.32
    static let dragYawPerPoint: Float = 0.006
    static let dragPitchPerPoint: Float = 0.004
    /// Cumulative zoom-out past this exits mouselook.
    static let zoomOutExitMeters: Float = 0.2

    static func clamp(_ value: Float, _ lo: Float,
                      _ hi: Float) -> Float {
        min(max(value, lo), hi)
    }

    /// Non-finite pitch never enters the rig (Android
    /// propagates NaN — defect not copied).
    static func sanitized(_ pitch: Float) -> Float {
        pitch.isFinite ? pitch : defaultPitch
    }

    /// Centralised mode-setter conversion. Same-family
    /// transitions (including same mode) keep pitch.
    static func transitionPitch(fromMouselook: Bool,
                                toMouselook: Bool,
                                pitch: Float) -> Float {
        let p = sanitized(pitch)
        if fromMouselook && !toMouselook {
            return clamp(-p, orbitMinPitch, orbitMaxPitch)
        }
        if toMouselook && !fromMouselook {
            return clamp(-p, -mouselookEntryLimit,
                         mouselookEntryLimit)
        }
        return p
    }

    static func transitionPitch(from: MacCameraRigMode,
                                to: MacCameraRigMode,
                                pitch: Float) -> Float {
        transitionPitch(fromMouselook: from == .mouselook,
                        toMouselook: to == .mouselook,
                        pitch: pitch)
    }

    /// Signed orbit: positive deltaPitch tilts up in
    /// every mode. Non-finite delta is a no-op.
    static func orbitPitch(mouselook: Bool, pitch: Float,
                           deltaPitch: Float) -> Float {
        let p = sanitized(pitch)
        guard deltaPitch.isFinite else { return p }
        let signed = mouselook ? deltaPitch : -deltaPitch
        let lo = mouselook ? mouselookMinPitch : orbitMinPitch
        return clamp(p + signed, lo, orbitMaxPitch)
    }

    /// Unified mouse-drag pitch delta (all non-pan
    /// modes); the mode sign lives in orbitPitch.
    static func mouseDragPitchDelta(
        deltaYPoints: Float
    ) -> Float {
        deltaYPoints.isFinite
            ? -deltaYPoints * dragPitchPerPoint : 0
    }

    static func mouseDragYawDelta(
        deltaXPoints: Float
    ) -> Float {
        deltaXPoints.isFinite
            ? -deltaXPoints * dragYawPerPoint : 0
    }

    /// Orbit-space pitch for a captured snap angle.
    static func capturePitch(mouselook: Bool,
                             pitch: Float) -> Float {
        let p = sanitized(pitch)
        return clamp(mouselook ? -p : p,
                     orbitMinPitch, orbitMaxPitch)
    }

    /// Raw restore (copyFrom / applyBookmark): the
    /// stored mode+pitch pair is already in its own
    /// sign convention — never flip, only sanitise.
    static func rawRestorePitch(pitch: Float) -> Float {
        sanitized(pitch)
    }
}

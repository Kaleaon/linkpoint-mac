import Foundation

// Mirror cycle 549 (macOS): Android PR #403 "Clear sit
// camera on mode, preset, custom angle, and bookmark
// transitions" (substantive 5b657651, merge dfc728a0,
// Android head 518cac30; CameraRig.kt +9, coupling test
// +151). Newest substantive user-facing landing since
// cycle 548 closed (~16:31 CST Dec 13 2026): the rest
// of aaf71c41...518cac30 is CI/Dependabot/OpenSim-test
// tooling, and the base be4b4163 wave is shared-core
// already landed in linkpoint-base (U-67), not a shell
// slice. Fallback #279 therefore does not preempt.
//
// Android semantics mirrored exactly:
//  1. clearSitCamera() runs FIRST, before the mode /
//     preset / angle / bookmark mutation, in all nine
//     transitions: focusOn, enterMovementFollow,
//     enterCameraOnlyOrbit, enterCameraOnlyPan,
//     toggleMouselook, cycleMode, snapToPreset,
//     snapToCustomAngle, applyBookmark.
//  2. Clearing nils ALL FOUR sit fields together:
//     sitEyeOffset, sitAtOffset, sitFrameOrigin,
//     sitFrameRotation. No partial clear: a later
//     return to ORBIT resolves the fresh orbit pose,
//     never a stale seat-frame pose.
//  3. Clearing is unconditional, including transitions
//     that turn out to be mode no-ops (enterCameraOnlyPan
//     while already FREE_PAN clears before its guard)
//     and both directions of toggleMouselook (enter
//     and direct exit with sit offsets still present).
//  4. cycleMode order ORBIT -> FOCUS -> FREE_PAN ->
//     MOUSELOOK -> ORBIT, clear on every step, still
//     clear when it lands back on ORBIT.
//  5. Preset (coupled BEHIND/SHOULDER and decoupled
//     FRONT), custom angle (coupled and decoupled),
//     and bookmark (any bookmark mode) all clear;
//     coupling/decoupling never preserves the seat
//     camera.
//
// macOS translation (own parameters, never an iOS
// copy): transitions arrive by mouse (viewport drag /
// context menu), keyboard shortcut, or the View/Camera
// menu bar; the source never changes whether the sit
// camera clears, and menu checkmarks are derived from
// the resulting mode, not a second machine. Multi-
// window: exactly one world window owns the session
// camera; a transition requested from a non-owning
// window (or a menu item while another window is key)
// routes to the owner and applies once there. Merely
// switching the key window, resizing, minimizing, or
// hiding the app (Cmd-H) is NOT a transition and never
// clears the sit camera. No touch targets, no sheet,
// no safe-area behaviour. No entitlement change.
//
// Defect recorded, not copied: Android still allows a
// raw `mode =` assignment to bypass clearing entirely
// (its own test flips mode directly after focusOn).
// Here every host mode change must route through
// `apply`; there is no public raw-mode setter in this
// contract, so a menu/keyboard/mouse path cannot
// resurrect the seat pose by assigning mode alone.
//
// Credited, not duplicated: MacSitLatch535 (sit/stand
// latch timing; its .clearSitCamera effect is the
// sit-command side, this is the camera-transition
// side), MacCameraBookmark494 (bookmark codec/store),
// CameraPresets.swift (preset/custom-angle values).
//
// Policy only: no CameraRig/session wiring faked.
// Live wiring is catch-up. UNVERIFIED-ON-APPLE
// (no Xcode on this VM).

enum MacSitCameraClear549 {

    enum Mode: Equatable {
        case orbit
        case focus
        case freePan
        case mouselook
    }

    /// The nine Android transitions that clear first.
    enum Transition: Equatable {
        case focusOn
        case enterMovementFollow
        case enterCameraOnlyOrbit
        case enterCameraOnlyPan
        case toggleMouselook
        case cycleMode
        case snapPreset
        case snapCustomAngle
        case applyBookmark(bookmarkMode: Mode)

        var clearsSitCameraFirst: Bool { true }
    }

    /// How the transition reached the camera. Recorded
    /// for host diagnostics/menu state only; it never
    /// alters clearing (mouse/keyboard/menu parity).
    enum Source: Equatable {
        case mouse
        case keyboardShortcut
        case menuBar
        case programmatic
    }

    struct Vec3: Equatable {
        var x: Double
        var y: Double
        var z: Double
    }

    struct Quat: Equatable {
        var x: Double
        var y: Double
        var z: Double
        var w: Double
    }

    /// The four sit-camera fields, cleared together
    /// or not at all.
    struct SitCamera: Equatable {
        var eyeOffset: Vec3?
        var atOffset: Vec3?
        var frameOrigin: Vec3?
        var frameRotation: Quat?

        var isActive: Bool {
            eyeOffset != nil || atOffset != nil
                || frameOrigin != nil
                || frameRotation != nil
        }

        var isFullyClear: Bool { !isActive }

        static let clear = SitCamera(
            eyeOffset: nil, atOffset: nil,
            frameOrigin: nil, frameRotation: nil)
    }

    /// Where the resolved pose comes from after a
    /// transition. `.sitCamera` is deliberately not a
    /// case: no transition may resolve through the
    /// seat frame afterwards.
    enum PoseSource: Equatable {
        case freshOrbit
        case focus
        case freePan
        case mouselook
    }

    struct Result: Equatable {
        var mode: Mode
        var sitCamera: SitCamera
        /// True when a live sit camera was discarded
        /// (host may refresh sit chrome); clearing an
        /// already-clear camera is a silent no-op.
        var discardedSitCamera: Bool
        var poseSource: PoseSource
        /// Apply in the owning world window; a request
        /// from any other window routes there first.
        var routeToOwningWindow: Bool
    }

    static func resultingMode(
        from mode: Mode, transition: Transition
    ) -> Mode {
        switch transition {
        case .focusOn, .enterCameraOnlyOrbit:
            return .focus
        case .enterMovementFollow, .snapPreset,
             .snapCustomAngle:
            return .orbit
        case .enterCameraOnlyPan:
            return .freePan
        case .toggleMouselook:
            return mode == .mouselook ? .orbit : .mouselook
        case .cycleMode:
            switch mode {
            case .orbit: return .focus
            case .focus: return .freePan
            case .freePan: return .mouselook
            case .mouselook: return .orbit
            }
        case .applyBookmark(let bookmarkMode):
            return bookmarkMode
        }
    }

    static func poseSource(for mode: Mode) -> PoseSource {
        switch mode {
        case .orbit: return .freshOrbit
        case .focus: return .focus
        case .freePan: return .freePan
        case .mouselook: return .mouselook
        }
    }

    /// The one entry point. Clears all four sit fields
    /// before computing the resulting mode, for every
    /// transition, every source, including mode
    /// no-ops. `requestingWindowOwnsCamera` is false
    /// for a non-owning window / menu request while
    /// another window is key: the result is identical,
    /// only the routing flag differs.
    static func apply(
        mode: Mode,
        sitCamera: SitCamera,
        transition: Transition,
        source: Source,
        requestingWindowOwnsCamera: Bool = true
    ) -> Result {
        _ = source
        let next = resultingMode(
            from: mode, transition: transition)
        return Result(
            mode: next,
            sitCamera: .clear,
            discardedSitCamera: sitCamera.isActive,
            poseSource: poseSource(for: next),
            routeToOwningWindow:
                !requestingWindowOwnsCamera)
    }

    /// Key-window switches, resizes, minimize, and
    /// app-hide are not transitions: sit camera and
    /// mode survive them untouched.
    static func windowEventPreservesSitCamera(
        sitCamera: SitCamera
    ) -> SitCamera {
        sitCamera
    }

    /// Camera-menu derivation: exactly one mode item
    /// is checked, matching the resulting mode.
    static func menuCheckmark(
        itemMode: Mode, currentMode: Mode
    ) -> Bool {
        itemMode == currentMode
    }

    /// Android focusOn distance clamp, preserved.
    static func clampedFocusDistance(
        _ distance: Double
    ) -> Double {
        min(max(distance, 1.2), 48.0)
    }
}

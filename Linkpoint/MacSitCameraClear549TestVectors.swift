import Foundation

// Mirror cycle 549 (macOS) vectors for
// MacSitCameraClear549 — pure values, no session.
// Goldens mirror Android PR #403's
// modePresetCustomAngleAndBookmarkTransitionsClearSitCamera
// test (5b657651): seated rig eye (0,10,4), at (0,2,1),
// seat origin (140,132,26), seat rotation about Z by
// pi/2; every transition leaves all four sit fields
// nil and resolves a fresh (non-sit) pose.

enum MacSitCameraClear549TestVectors {

    typealias P = MacSitCameraClear549

    static let seated = P.SitCamera(
        eyeOffset: P.Vec3(x: 0, y: 10, z: 4),
        atOffset: P.Vec3(x: 0, y: 2, z: 1),
        frameOrigin: P.Vec3(x: 140, y: 132, z: 26),
        frameRotation: P.Quat(
            x: 0, y: 0,
            z: 0.7071067811865476,
            w: 0.7071067811865476))

    /// (transition, from, expected mode, pose source)
    static let goldens: [(
        P.Transition, P.Mode, P.Mode, P.PoseSource
    )] = [
        (.focusOn, .orbit, .focus, .focus),
        (.enterMovementFollow, .orbit, .orbit,
         .freshOrbit),
        (.enterCameraOnlyOrbit, .orbit, .focus, .focus),
        (.enterCameraOnlyPan, .orbit, .freePan,
         .freePan),
        // Pan no-op still clears (Android clears
        // before its FREE_PAN guard).
        (.enterCameraOnlyPan, .freePan, .freePan,
         .freePan),
        (.toggleMouselook, .orbit, .mouselook,
         .mouselook),
        // Direct exit with sit offsets present.
        (.toggleMouselook, .mouselook, .orbit,
         .freshOrbit),
        (.cycleMode, .orbit, .focus, .focus),
        (.cycleMode, .focus, .freePan, .freePan),
        (.cycleMode, .freePan, .mouselook, .mouselook),
        (.cycleMode, .mouselook, .orbit, .freshOrbit),
        // Coupled and decoupled presets/angles share
        // the same transition and the same clearing.
        (.snapPreset, .orbit, .orbit, .freshOrbit),
        (.snapCustomAngle, .orbit, .orbit, .freshOrbit),
        (.applyBookmark(bookmarkMode: .orbit), .orbit,
         .orbit, .freshOrbit),
        (.applyBookmark(bookmarkMode: .focus), .orbit,
         .focus, .focus),
        (.applyBookmark(bookmarkMode: .freePan),
         .orbit, .freePan, .freePan),
        (.applyBookmark(bookmarkMode: .mouselook),
         .orbit, .mouselook, .mouselook),
    ]

    static let sources: [P.Source] = [
        .mouse, .keyboardShortcut, .menuBar,
        .programmatic,
    ]

    static func runAll() -> Bool {
        for (transition, from, mode, pose) in goldens {
            for source in sources {
                let r = P.apply(
                    mode: from, sitCamera: seated,
                    transition: transition,
                    source: source)
                guard r.mode == mode,
                      r.sitCamera.isFullyClear,
                      r.sitCamera.eyeOffset == nil,
                      r.sitCamera.atOffset == nil,
                      r.sitCamera.frameOrigin == nil,
                      r.sitCamera.frameRotation == nil,
                      r.discardedSitCamera,
                      r.poseSource == pose,
                      !r.routeToOwningWindow
                else { return false }
            }
        }
        // Already-clear camera: silent no-op discard.
        let clean = P.apply(
            mode: .orbit, sitCamera: .clear,
            transition: .cycleMode, source: .menuBar)
        guard clean.mode == .focus,
              clean.sitCamera.isFullyClear,
              !clean.discardedSitCamera
        else { return false }
        // Partial sit state is still active and clears
        // wholly (no field survives alone).
        let partial = P.SitCamera(
            eyeOffset: nil, atOffset: nil,
            frameOrigin: P.Vec3(x: 140, y: 132, z: 26),
            frameRotation: nil)
        let pr = P.apply(
            mode: .orbit, sitCamera: partial,
            transition: .snapPreset, source: .mouse)
        guard partial.isActive, pr.discardedSitCamera,
              pr.sitCamera.isFullyClear
        else { return false }
        // Non-owning window: identical result, routed.
        let routed = P.apply(
            mode: .orbit, sitCamera: seated,
            transition: .applyBookmark(
                bookmarkMode: .orbit),
            source: .menuBar,
            requestingWindowOwnsCamera: false)
        guard routed.routeToOwningWindow,
              routed.sitCamera.isFullyClear,
              routed.poseSource == .freshOrbit
        else { return false }
        // Window events never clear.
        guard P.windowEventPreservesSitCamera(
            sitCamera: seated) == seated
        else { return false }
        // Menu checkmark: exactly the current mode.
        for item in [P.Mode.orbit, .focus, .freePan,
                     .mouselook] {
            guard P.menuCheckmark(
                itemMode: item, currentMode: .focus)
                == (item == .focus)
            else { return false }
        }
        // Focus distance clamp 1.2...48 (Android).
        guard P.clampedFocusDistance(0.5) == 1.2,
              P.clampedFocusDistance(5.0) == 5.0,
              P.clampedFocusDistance(99.0) == 48.0
        else { return false }
        return true
    }
}

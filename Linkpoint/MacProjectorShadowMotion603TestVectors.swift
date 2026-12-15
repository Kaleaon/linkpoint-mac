// Golden checks for mirror cycle 603 (Android 7f491180
// projector-shadow motion invalidation, gated form as iOS
// cycle 602 e0aa532b, macOS parameters).
// Pure data + self-check; mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacProjectorShadowMotion603TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacProjectorShadowMotion603
        func pose(
            id: Int64 = 7,
            origin: [Double] = [0, 0, 10],
            axis: [Double] = [0, 0, -1],
            up: [Double] = [0, 1, 0],
            tan: Double = 0.5,
            aspect: Double = 1,
            near: Double = 1,
            far: Double = 50
        ) -> P.Pose {
            P.Pose(localId: id, origin: origin, axis: axis,
                   up: up, tanHalfFov: tan, aspect: aspect,
                   near: near, far: far)
        }
        // A tracker that has redrawn once with `pose()`.
        func settled() -> P.Tracker {
            var t = P.Tracker()
            t.recordFrame(projectorActive: true, redrew: true,
                          currentPose: pose())
            return t
        }
        func redraw(
            _ t: P.Tracker,
            visible: Bool = true,
            key: Bool = true,
            valid: Bool = true,
            structural: Bool = false,
            current: P.Pose? = nil,
            load: Bool = false
        ) -> Bool {
            t.shouldRedraw(windowVisible: visible,
                           isKeyWindow: key,
                           hasValidTarget: valid,
                           structuralVersionChanged: structural,
                           currentPose: current ?? pose(),
                           moderateLoad: load)
        }

        // Gated marking: the 7f491180 defect (unconditional
        // mark) is not copied.
        var t = settled()
        check(!t.markMotion(kind: .scene, transformChanged: true,
                            previousInFrustum: nil,
                            currentInFrustum: nil),
              "no-projector-marks-nothing")
        check(!t.markMotion(kind: .scene, transformChanged: true,
                            previousInFrustum: false,
                            currentInFrustum: false),
              "out-of-cone-both-poses-marks-nothing")
        check(!t.markMotion(kind: .scene, transformChanged: false,
                            previousInFrustum: true,
                            currentInFrustum: true),
              "unchanged-transform-marks-nothing")
        check(!t.sceneMotionDirty && !t.avatarMoved,
              "gated-out-leaves-flags-clear")
        check(t.markMotion(kind: .scene, transformChanged: true,
                           previousInFrustum: true,
                           currentInFrustum: false),
              "leaving-cone-marks")
        check(t.sceneMotionDirty && !t.avatarMoved,
              "scene-flag-only")
        var a = settled()
        check(a.markMotion(kind: .avatar, transformChanged: true,
                           previousInFrustum: false,
                           currentInFrustum: true),
              "entering-cone-avatar-marks")
        check(a.avatarMoved && !a.sceneMotionDirty,
              "avatar-flag-only")
        var u = settled()
        u.markUnenumeratedSceneMotion()
        check(u.sceneMotionDirty, "unenumerated-marks-scene")

        // Bound-radius floors.
        check(P.boundRadius(halfExtents: [0.1, 0.1, 0.1],
                            isAvatarOrAnimesh: false) == 0.5,
              "prim-radius-floor")
        check(P.boundRadius(halfExtents: [0.1, 0.1, 0.1],
                            isAvatarOrAnimesh: true) == 2.5,
              "avatar-radius-floor")
        check(abs(P.boundRadius(halfExtents: [3, 4, 0],
                                isAvatarOrAnimesh: false) - 5) < 1e-9,
              "radius-is-half-diagonal")
        check(P.boundRadius(halfExtents: [.nan, 1, 1],
                            isAvatarOrAnimesh: false) == 0.5,
              "nonfinite-extents-floor")
        check(P.boundRadius(halfExtents: [1, 1],
                            isAvatarOrAnimesh: true) == 2.5,
              "short-extents-floor")

        // Pose-change epsilons; photometrics absent by type.
        check(!P.poseChanged(previous: pose(), current: pose()),
              "identical-pose-unchanged")
        check(P.poseChanged(previous: pose(), current: pose(id: 8)),
              "new-projector-changed")
        check(!P.poseChanged(previous: pose(),
                             current: pose(origin: [0.009, 0, 10])),
              "sub-epsilon-origin-unchanged")
        check(P.poseChanged(previous: pose(),
                            current: pose(origin: [0.01, 0, 10])),
              "epsilon-origin-changed")
        check(P.poseChanged(previous: pose(),
                            current: pose(axis: [0.02, 0, -1])),
              "axis-swing-changed")
        check(!P.poseChanged(previous: pose(),
                             current: pose(tan: 0.50005)),
              "sub-epsilon-frustum-unchanged")
        check(P.poseChanged(previous: pose(),
                            current: pose(far: 50.001)),
              "far-change-changed")
        check(P.poseChanged(previous: pose(),
                            current: pose(origin: [.nan, 0, 10])),
              "nonfinite-pose-changed")

        // Immediate redraws.
        check(redraw(P.Tracker()), "first-active-redraws")
        check(redraw(settled(), valid: false),
              "invalid-target-redraws")
        check(redraw(settled(), structural: true),
              "structural-redraws")
        check(redraw(settled(), current: pose(id: 9)),
              "pose-change-redraws")
        check(!redraw(settled()), "still-scene-waits")

        // Motion cadence 3, moderate load 6.
        var m = settled()
        m.markMotion(kind: .scene, transformChanged: true,
                     previousInFrustum: true, currentInFrustum: true)
        for _ in 0..<2 {
            check(!redraw(m), "cadence-waits")
            m.recordFrame(projectorActive: true, redrew: false,
                          currentPose: pose())
        }
        check(!redraw(m, load: true), "moderate-load-waits-at-3")
        m.recordFrame(projectorActive: true, redrew: false,
                      currentPose: pose())
        check(redraw(m), "cadence-3-redraws")
        check(!redraw(m, load: true), "moderate-load-waits-past-3")
        for _ in 0..<3 {
            m.recordFrame(projectorActive: true, redrew: false,
                          currentPose: pose())
        }
        check(redraw(m, load: true), "moderate-load-6-redraws")
        m.recordFrame(projectorActive: true, redrew: true,
                      currentPose: pose())
        check(!m.sceneMotionDirty && m.framesSinceRedraw == 0,
              "redraw-clears-flags-and-counter")

        // 30-frame stale ceiling on a still scene.
        var s = settled()
        for _ in 0..<29 {
            s.recordFrame(projectorActive: true, redrew: false,
                          currentPose: pose())
        }
        check(!redraw(s), "stale-29-waits")
        s.recordFrame(projectorActive: true, redrew: false,
                      currentPose: pose())
        check(redraw(s), "stale-30-redraws")

        // macOS parameters: occlusion defers whole and retains
        // dirty; key-window status never gates; windows are
        // independent.
        var w = settled()
        w.markMotion(kind: .scene, transformChanged: true,
                     previousInFrustum: true, currentInFrustum: true)
        for _ in 0..<3 {
            w.recordFrame(projectorActive: true, redrew: false,
                          currentPose: pose())
        }
        check(!redraw(w, visible: false), "occluded-defers")
        check(w.sceneMotionDirty, "occluded-retains-dirty")
        check(redraw(w, key: false), "non-key-visible-redraws")
        check(redraw(w, key: true), "key-visible-redraws")
        var other = settled()
        check(!other.sceneMotionDirty && !redraw(other),
              "second-window-independent")
        w.recordFrame(projectorActive: true, redrew: true,
                      currentPose: pose())
        check(!w.sceneMotionDirty && !other.sceneMotionDirty,
              "redraw-clears-own-window-only")

        // Projector-inactive frame retains dirty, resets
        // activeness so the next active frame redraws.
        var i = settled()
        i.markMotion(kind: .avatar, transformChanged: true,
                     previousInFrustum: true, currentInFrustum: true)
        i.recordFrame(projectorActive: false, redrew: false,
                      currentPose: nil)
        check(i.avatarMoved && i.lastPose == nil
              && !i.wasActivePreviousFrame,
              "inactive-retains-dirty")
        check(redraw(i), "reactivation-redraws")
        return failed
    }
}

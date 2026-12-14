// Golden checks for mirror cycle 588 (Android PR #694
// static-instancing bounds + kinematic exclusion).
// Pure data + self-check; mirrored by the python
// replica run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacStaticInstancing588TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 0.0001
        }
        typealias S = MacStaticInstancing588
        typealias V = S.Vec

        // Eligibility: static prim in, each exclusion out.
        check(S.isEligible(S.Candidate()), "eligible-static")
        var c = S.Candidate()
        c.velocity = V(x: 1.5, y: 0, z: 0)
        check(!S.isEligible(c), "excl-velocity")
        c = S.Candidate()
        c.acceleration = V(x: 0, y: -9.8, z: 0)
        check(!S.isEligible(c), "excl-acceleration")
        c = S.Candidate()
        c.angularVelocity = V(x: 0, y: 0, z: 0.5)
        check(!S.isEligible(c), "excl-angular")
        c = S.Candidate()
        c.velocity = V(x: .nan, y: 0, z: 0)
        check(!S.isEligible(c), "excl-nan-velocity")
        c = S.Candidate()
        c.velocity = V(x: -0.0, y: 0, z: 0)
        check(S.isEligible(c), "eligible-neg-zero")
        c = S.Candidate()
        c.isAvatar = true
        check(!S.isEligible(c), "excl-avatar")
        c = S.Candidate()
        c.isPrim = false
        check(!S.isEligible(c), "excl-nonprim")
        c = S.Candidate()
        c.hasOwnerAvatar = true
        check(!S.isEligible(c), "excl-owner-avatar")
        c = S.Candidate()
        c.hasAttachRoot = true
        check(!S.isEligible(c), "excl-attach-root")
        c = S.Candidate()
        c.isFlexible = true
        check(!S.isEligible(c), "excl-flexible")
        c = S.Candidate()
        c.isAnimesh = true
        check(!S.isEligible(c), "excl-animesh")
        c = S.Candidate()
        c.isWaterHidden = true
        check(!S.isEligible(c), "excl-water-hidden")
        c = S.Candidate()
        c.textureAnimEnabled = true
        check(!S.isEligible(c), "excl-texture-anim")
        c = S.Candidate()
        c.hasMediaTexture = true
        check(!S.isEligible(c), "excl-media")

        // Bound radius: Android test numbers.
        let half = V(x: 0.5, y: 0.5, z: 0.5)
        let r0 = S.boundRadius(scale: V(x: 1, y: 1, z: 1),
                               localHalfExtents: half) ?? -1
        let r1 = S.boundRadius(scale: V(x: 2, y: 2, z: 2),
                               localHalfExtents: half) ?? -1
        check(near(r0, 0.8660254), "radius-scale1")
        check(near(r1, 1.7320508), "radius-scale2")
        check(S.boundRadius(scale: V(x: -1, y: 1, z: 1),
                            localHalfExtents: half) == r0,
              "radius-abs-scale")
        check(S.boundRadius(scale: .zero,
                            localHalfExtents: half) == 0.05,
              "radius-floor")
        check(S.boundRadius(scale: V(x: .nan, y: 1, z: 1),
                            localHalfExtents: half) == nil,
              "radius-nan-nil")
        check(S.boundRadius(scale: V(x: .infinity, y: 1, z: 1),
                            localHalfExtents: half) == nil,
              "radius-inf-nil")

        // Union bounds: Android positions, then member
        // 1 moves far away and the box expands.
        let p0 = V(x: 10, y: 20, z: 30)
        let p1 = V(x: 14, y: 20, z: 30)
        let initial = S.unionBounds(positions: [p0, p1],
                                    radii: [r0, r1])
        check(initial != nil, "union-non-nil")
        if let b = initial {
            let minX = min(10 - r0, 14 - r1)
            let maxX = max(10 + r0, 14 + r1)
            check(near(b.center.x, (minX + maxX) * 0.5),
                  "union-center-x")
            check(near(b.halfExtents.x, (maxX - minX) * 0.5),
                  "union-half-x")
            check(near(b.center.y, 20), "union-center-y")
            check(near(b.halfExtents.y, r1), "union-half-y")
        }
        let moved = S.unionBounds(
            positions: [p0, V(x: 110, y: 20, z: 30)],
            radii: [r0, r1])
        if let b = moved {
            check(b.center.x + b.halfExtents.x >= 110 + r1 - 0.0001,
                  "union-moved-encloses")
            check(near(b.center.x,
                       (min(10 - r0, 110 - r1)
                        + max(10 + r0, 110 + r1)) * 0.5),
                  "union-moved-center")
        } else {
            check(false, "union-moved-non-nil")
        }
        // Guards (defects not copied).
        check(S.unionBounds(positions: [], radii: []) == nil,
              "union-empty-nil")
        check(S.unionBounds(positions: [p0], radii: [r0, r1]) == nil,
              "union-mismatch-nil")
        check(S.unionBounds(positions: [V(x: .nan, y: 0, z: 0)],
                            radii: [r0]) == nil,
              "union-nan-pos-nil")
        check(S.unionBounds(positions: [p0], radii: [.nan]) == nil,
              "union-nan-radius-nil")
        check(S.unionBounds(positions: [p0], radii: [-1]) == nil,
              "union-negative-radius-nil")
        let single = S.unionBounds(positions: [p0], radii: [0])
        check(single?.halfExtents.x == 0.05, "union-half-floor")

        // Refresh decisions.
        check(S.boundsRefresh(transformsChanged: false,
                              boundsDirty: false,
                              renderableReady: true) == .none,
              "refresh-none")
        check(S.boundsRefresh(transformsChanged: true,
                              boundsDirty: false,
                              renderableReady: true) == .refreshNow,
              "refresh-changed")
        check(S.boundsRefresh(transformsChanged: false,
                              boundsDirty: true,
                              renderableReady: true) == .refreshNow,
              "refresh-pending-dirty")
        check(S.boundsRefresh(transformsChanged: true,
                              boundsDirty: true,
                              renderableReady: false)
                == .deferredUntilRenderableReady,
              "refresh-deferred")

        // Member update / eviction (defect not copied:
        // kinematics onset evicts at once).
        check(S.memberUpdate(hasNonZeroKinematics: true,
                             transformChanged: true,
                             renderableReady: true)
                == .evictToSingleton, "member-evict")
        check(S.memberUpdate(hasNonZeroKinematics: true,
                             transformChanged: false,
                             renderableReady: false)
                == .evictToSingleton, "member-evict-idle")
        check(S.memberUpdate(hasNonZeroKinematics: false,
                             transformChanged: false,
                             renderableReady: true) == .unchanged,
              "member-unchanged")
        check(S.memberUpdate(hasNonZeroKinematics: false,
                             transformChanged: true,
                             renderableReady: true) == .refreshBounds,
              "member-refresh")
        check(S.memberUpdate(hasNonZeroKinematics: false,
                             transformChanged: true,
                             renderableReady: false)
                == .deferredUntilRenderableReady,
              "member-deferred")

        check(S.shadowMotionDirty(transformsChanged: true,
                                  memberMoved: false),
              "shadow-sync-dirty")
        check(S.shadowMotionDirty(transformsChanged: false,
                                  memberMoved: true),
              "shadow-member-dirty")
        check(!S.shadowMotionDirty(transformsChanged: false,
                                   memberMoved: false),
              "shadow-clean")
        check(!S.windowResizeInvalidatesBounds,
              "macos-resize-keeps-bounds")
        check(S.minInstancesPerBatch == 2
              && S.maxInstancesPerBatch == 64, "batch-limits")

        return failed
    }
}

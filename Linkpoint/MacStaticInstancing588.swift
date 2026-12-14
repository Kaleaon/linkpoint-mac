// Mirror cycle 588 (macOS) — static-instancing bounds
// refresh + kinematic exclusion (Android PR #694).
//
// Origin: Android merge a2f1efe7, head 88bcb89f
// "Refresh instanced batch bounds and exclude kinematic
// prims" (WorldRenderer.kt +116/-49, tests +89). The
// newest Android tip 2ece76dc (PR #756) only relocates
// test HTTP/AIS transports out of production sources —
// no shell behaviour to mirror — so this cycle takes
// the queued fallback #694. Merged, not shipped in a
// release verified here.
//
// Contract mirrored:
// - A prim with any non-zero kinematics (velocity,
//   acceleration, or angular velocity) is NOT eligible
//   for static hardware instancing, on top of the
//   existing exclusions (avatar / non-prim, owner-avatar
//   or attach root, flexible, animesh, water-hidden,
//   enabled texture animation, media faces).
// - Each batch member carries a bound radius
//   sqrt((sx*hx)^2 + (sy*hy)^2 + (sz*hz)^2), floored
//   at 0.05, from absolute scale and the shared local
//   half extents (rotation-invariant, conservative).
// - The batch axis-aligned bounding box is the union
//   of member spheres (position +/- radius), centre +
//   half extents, half extents floored at 0.05.
// - When a reused batch's member transforms change, or
//   a member transform updates in place, the union box
//   is recomputed and re-applied and shadow-scene
//   motion is marked dirty; if the renderable is not
//   ready yet the refresh stays pending (boundsDirty)
//   instead of being dropped.
//
// Credited, not duplicated: MacSharedSceneCuller.swift
// (visibility/culling), MacFilamentRenderPolicy.swift
// (Filament/Metal render plans). Batch partitioning
// (min 2 / max 64) predates #694 and is not re-landed.
//
// macOS parameters (translation, not copy): each
// window's renderer owns its own batch pool — bounds
// are world-space, so a resizable-window resize changes
// only the frustum and never invalidates a union box,
// and one window's batch never culls another window's
// scene. No menu-bar, keyboard, or mouse surface is
// added (render policy only); sandbox needs no file
// access. Filament-on-Metal applies the box through
// the same setAxisAlignedBoundingBox seam Android
// uses on Vulkan.
//
// Defects not copied:
// - Android eligibility is only re-checked when batches
//   re-form; a prim that gains kinematics while already
//   batched keeps updating inside the batch until the
//   next re-partition. Here a kinematics onset on a
//   batched member decides evict-to-singleton at once.
// - Android bound math propagates NaN (scale, position,
//   or radius) into a NaN union box, which silently
//   breaks culling. Here non-finite inputs yield no
//   box (caller disables culling / rebuilds), and
//   empty or count-mismatched inputs are rejected
//   instead of throwing / indexing past the arrays.
// - Non-finite kinematics count as moving (excluded),
//   never as static. UNVERIFIED-ON-APPLE.

import Foundation

enum MacStaticInstancing588 {
    static let minInstancesPerBatch = 2
    static let maxInstancesPerBatch = 64
    static let minimumBound: Float = 0.05

    struct Vec: Equatable {
        var x: Float
        var y: Float
        var z: Float
        static let zero = Vec(x: 0, y: 0, z: 0)
        var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
        var hasNonZeroComponent: Bool {
            !isFinite || x != 0 || y != 0 || z != 0
        }
    }

    struct Candidate {
        var isAvatar = false
        var isPrim = true
        var hasOwnerAvatar = false
        var hasAttachRoot = false
        var isFlexible = false
        var isAnimesh = false
        var velocity = Vec.zero
        var acceleration = Vec.zero
        var angularVelocity = Vec.zero
        var isWaterHidden = false
        var textureAnimEnabled = false
        var hasMediaTexture = false
    }

    static func hasNonZeroKinematics(_ c: Candidate) -> Bool {
        c.velocity.hasNonZeroComponent
            || c.acceleration.hasNonZeroComponent
            || c.angularVelocity.hasNonZeroComponent
    }

    static func isEligible(_ c: Candidate) -> Bool {
        if c.isAvatar || !c.isPrim { return false }
        if c.hasOwnerAvatar || c.hasAttachRoot { return false }
        if c.isFlexible || c.isAnimesh { return false }
        if hasNonZeroKinematics(c) { return false }
        if c.isWaterHidden { return false }
        if c.textureAnimEnabled { return false }
        if c.hasMediaTexture { return false }
        return true
    }

    /// nil when any input is non-finite (no safe radius).
    static func boundRadius(scale: Vec, localHalfExtents: Vec) -> Float? {
        guard scale.isFinite, localHalfExtents.isFinite else { return nil }
        let hx = abs(scale.x) * abs(localHalfExtents.x)
        let hy = abs(scale.y) * abs(localHalfExtents.y)
        let hz = abs(scale.z) * abs(localHalfExtents.z)
        let r = (hx * hx + hy * hy + hz * hz).squareRoot()
        guard r.isFinite else { return nil }
        return max(r, minimumBound)
    }

    struct UnionBounds: Equatable {
        var center: Vec
        var halfExtents: Vec
    }

    /// nil for empty/mismatched/non-finite input: the
    /// caller must not apply a box (disable culling or
    /// rebuild) rather than cull against NaN.
    static func unionBounds(positions: [Vec], radii: [Float]) -> UnionBounds? {
        guard !positions.isEmpty, positions.count == radii.count else {
            return nil
        }
        var lo = Vec(x: .greatestFiniteMagnitude,
                     y: .greatestFiniteMagnitude,
                     z: .greatestFiniteMagnitude)
        var hi = Vec(x: -.greatestFiniteMagnitude,
                     y: -.greatestFiniteMagnitude,
                     z: -.greatestFiniteMagnitude)
        for (p, r) in zip(positions, radii) {
            guard p.isFinite, r.isFinite, r >= 0 else { return nil }
            lo.x = min(lo.x, p.x - r)
            lo.y = min(lo.y, p.y - r)
            lo.z = min(lo.z, p.z - r)
            hi.x = max(hi.x, p.x + r)
            hi.y = max(hi.y, p.y + r)
            hi.z = max(hi.z, p.z + r)
        }
        let center = Vec(x: (lo.x + hi.x) * 0.5,
                         y: (lo.y + hi.y) * 0.5,
                         z: (lo.z + hi.z) * 0.5)
        let half = Vec(x: max((hi.x - lo.x) * 0.5, minimumBound),
                       y: max((hi.y - lo.y) * 0.5, minimumBound),
                       z: max((hi.z - lo.z) * 0.5, minimumBound))
        guard center.isFinite, half.isFinite else { return nil }
        return UnionBounds(center: center, halfExtents: half)
    }

    enum BoundsRefresh: Equatable {
        case none
        case refreshNow
        case deferredUntilRenderableReady
    }

    /// Reused-batch sync: refresh when transforms changed
    /// or a previous refresh is still pending; a missing
    /// renderable defers, never drops, the refresh.
    static func boundsRefresh(transformsChanged: Bool,
                              boundsDirty: Bool,
                              renderableReady: Bool) -> BoundsRefresh {
        guard transformsChanged || boundsDirty else { return .none }
        return renderableReady ? .refreshNow
            : .deferredUntilRenderableReady
    }

    enum MemberUpdate: Equatable {
        case unchanged
        case refreshBounds
        case deferredUntilRenderableReady
        case evictToSingleton
    }

    /// In-place member update. Kinematics onset evicts
    /// immediately (Android waits for re-partition);
    /// otherwise a changed transform refreshes bounds,
    /// deferred while the renderable is not ready.
    static func memberUpdate(hasNonZeroKinematics: Bool,
                             transformChanged: Bool,
                             renderableReady: Bool) -> MemberUpdate {
        if hasNonZeroKinematics { return .evictToSingleton }
        guard transformChanged else { return .unchanged }
        return renderableReady ? .refreshBounds
            : .deferredUntilRenderableReady
    }

    /// Any applied member motion dirties shadow-scene
    /// motion (projector shadows re-render).
    static func shadowMotionDirty(transformsChanged: Bool,
                                  memberMoved: Bool) -> Bool {
        transformsChanged || memberMoved
    }

    /// macOS: union bounds are world-space; resizing a
    /// window changes the frustum only.
    static let windowResizeInvalidatesBounds = false
}

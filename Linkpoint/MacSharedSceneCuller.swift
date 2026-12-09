import Foundation
import simd

// MARK: - Shared scene culler (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `SharedSceneCuller`
// (`viewer/world/shared/SharedSceneCuller.kt` at
// Android trunk `c6c98df0`, 444 lines) — the unified
// 2-pass visibility culler and streaming-priority sorter.
// Same passes, same guards, same sort, translated to
// macOS parameters:
//
// - The cycle-177 shell (`MacSceneCulling` in
//   `MacRenderBackend.swift`) carried only the
//   near-guard constants and the candidate ordering,
//   explicitly NOT the full sweep (D177-6: no
//   `SimObject` / `SceneStore` / `FrustumCuller` types
//   existed then). Those types exist now —
//   `MacSceneObject`, `MacSceneIndex`,
//   `MacFrustumCuller` — so this cycle lands the full
//   sweep. The constants are NOT duplicated here: the
//   culler reads `MacSceneCulling.nearGuardDistSq` /
//   `.avatarFrustumRadius` and sorts with
//   `MacSceneCulling.candidateOrder` (tier, distance,
//   local-id tie-break — the D177-6 recorded
//   difference from the trunk's stable sort).
// - The trunk's `LocalLightBudgeter` is NOT duplicated
//   either: `MacLocalLightBudgeter`
//   (`MacRenderBackend.swift`) already mirrors it, and
//   this file's doc points there.
// - The trunk's `RenderDebugFilter`
//   (`core/diagnostics/SceneDiagnostics.kt`) becomes
//   `MacRenderDebugFilter` here, ported whole —
//   including `showTerrain` / `showWater` / `showSky`,
//   which the culler does not read (the renderer does;
//   the filter is one value, not one per consumer).
// - Candidates carry `simd_float3` positions and
//   `simd_quatf` rotations (the `MacVec3` / `MacQuat`
//   triple-definition break, D177-6 — see
//   `MacSpatialOctree.swift`). The world transform
//   comes from `MacSceneIndex.worldTransform`.
// - `MacSceneObject` has no rotation-independent
//   sculpt kind beyond `sculptIsMesh`: mesh =
//   `sculptIsMesh`, sculpt = `sculptAssetId != nil &&
//   !sculptIsMesh`, prim = neither (the trunk's
//   `SculptKind.MESH` / `SCULPT` / prim trichotomy).
// - Apple proof pending — no Xcode compile on this VM.

/// Live non-destructive layer and per-object visibility
/// filter controlled by the 3D Diagnostics Inspector
/// (trunk `RenderDebugFilter`).
struct MacRenderDebugFilter: Equatable {
    var showSelfAvatar: Bool = true
    var hideSelfInMouselook: Bool = true
    var showSelfAttachments: Bool = true
    var showOtherAvatars: Bool = true
    var showOtherAttachments: Bool = true
    var showMeshes: Bool = true
    var showSculpts: Bool = true
    var showPrims: Bool = true
    var showParticles: Bool = true
    var showTerrain: Bool = true
    var showWater: Bool = true
    var showSky: Bool = true
    /// Cloud + star environment layers (trunk
    /// `RenderDebugFilter.showCloudsAndStars`, cycle 369,
    /// Android `853f4c00`): when false the cloud and star
    /// entities leave the scene with the sky layer, while
    /// the aurora dome and god rays follow `showSky` alone.
    /// No macOS consumer reads this yet — no cloud/star
    /// entity management exists on macOS (O369-3); the
    /// field is the filter-side half, and the world view
    /// wires it when the layers land.
    var showCloudsAndStars: Bool = true
    /// Sky-aurora curtain toggle (trunk
    /// `RenderDebugFilter.showSkyAurora`, cycle 369).
    var showSkyAurora: Bool = true
    /// Sun/moon god-ray toggle (trunk
    /// `RenderDebugFilter.showGodRays`, cycle 369).
    var showGodRays: Bool = true
    /// Filament bloom toggle (trunk
    /// `RenderDebugFilter.showFilamentBloom`, cycle 369).
    var showFilamentBloom: Bool = true
    /// Filament built-in Y-up View.FogOptions (off by
    /// default for Z-up world space; trunk
    /// `RenderDebugFilter.showFilamentViewFog`, cycle 369).
    var showFilamentViewFog: Bool = false
    /// Dynamic resolution toggle (trunk
    /// `RenderDebugFilter.enableDynamicResolution`,
    /// cycle 369).
    var enableDynamicResolution: Bool = true
    var hiddenLocalIds: Set<Int64> = []
    var isolatedLocalId: Int64? = nil

    var hasActiveOverrides: Bool {
        !showSelfAvatar ||
            !showSelfAttachments ||
            !showOtherAvatars ||
            !showOtherAttachments ||
            !showMeshes ||
            !showSculpts ||
            !showPrims ||
            !showParticles ||
            !showTerrain ||
            !showWater ||
            !showSky ||
            !showCloudsAndStars ||
            !showSkyAurora ||
            !showGodRays ||
            !showFilamentBloom ||
            showFilamentViewFog ||
            !enableDynamicResolution ||
            !hiddenLocalIds.isEmpty ||
            isolatedLocalId != nil
    }

    func shouldDrawObject(
        localId: Int64,
        isAvatar: Bool,
        isSelfAvatar: Bool,
        isAttachment: Bool,
        isSelfAttachment: Bool,
        isMesh: Bool,
        isSculpt: Bool,
        isPrim: Bool,
        isMouselook: Bool
    ) -> Bool {
        if let isolated = isolatedLocalId { return localId == isolated }
        if hiddenLocalIds.contains(localId) { return false }
        if isAvatar {
            if isSelfAvatar {
                if !showSelfAvatar { return false }
                if hideSelfInMouselook && isMouselook { return false }
            } else if !showOtherAvatars {
                return false
            }
            return true
        }
        if isAttachment {
            if isSelfAttachment {
                if !showSelfAttachments { return false }
                if hideSelfInMouselook && isMouselook { return false }
            } else if !showOtherAttachments {
                return false
            }
        }
        if isMesh && !showMeshes { return false }
        if isSculpt && !showSculpts { return false }
        if isPrim && !showPrims { return false }
        return true
    }
}

/// Prioritized visible draw candidate produced by
/// `MacSharedSceneCuller` (trunk `SceneDrawCandidate`).
struct MacSceneDrawCandidate: Equatable {
    var obj: MacSceneObject
    var pos: simd_float3
    var rot: simd_quatf
    var distSq: Float
    var priorityTier: Int
    var ownerAvatar: MacSceneObject? = nil
    var attachRoot: MacSceneObject? = nil
}

/// Output of a single backend-agnostic visibility,
/// frustum-culling, and streaming-priority pass (trunk
/// `SceneCullingResult`).
struct MacSceneCullingResult: Equatable {
    var candidates: [MacSceneDrawCandidate]
    var avatarsCount: Int
    var attachmentsCount: Int
    var culledCount: Int
    var culledAvatarIds: Set<Int64>
}

/// Unified 2-pass visibility culler and
/// streaming-priority sorter (trunk `SharedSceneCuller`).
///
/// - Pass 1 evaluates avatars against draw distance,
///   frustum bounds (beyond an 8 m near-camera guard),
///   and `MacRenderDebugFilter`, recording culled avatar
///   IDs so their attachments are skipped cheaply.
/// - Pass 2 evaluates non-HUD body attachments (skipping
///   JellyDolled or culled owners) and world
///   prims/meshes/sculpts (excluding water-hidden prims),
///   then sorts by `avatarStreamingPriorityTier`
///   followed by ascending distance squared.
enum MacSharedSceneCuller {
    /// Flat-list entry point (trunk `collectCandidates`
    /// overload 1): sweeps `all` in two passes.
    static func collectCandidates(
        all: [MacSceneObject],
        index: MacSceneIndex,
        cam: simd_float3,
        drawDistanceMeters: Float,
        culler: MacFrustumCuller?,
        filter: MacRenderDebugFilter,
        selfLocalId: Int64?,
        isMouselook: Bool,
        waterHiddenLocalIds: Set<Int64>,
        isJellyDolled: (Int64) -> Bool
    ) -> MacSceneCullingResult {
        let maxDistSq = drawDistanceMeters * drawDistanceMeters
        var candidates: [MacSceneDrawCandidate] = []
        candidates.reserveCapacity(min(all.count, 2048))
        var culledAvatarIds: Set<Int64> = []
        var avatars = 0
        var attachments = 0
        var culled = 0

        // Pass 1: avatars
        for o in all where o.isAvatar {
            guard let wt = index.worldTransform(o) else { continue }
            avatars += 1
            let d = wt.position - cam
            let d2 = d.x * d.x + d.y * d.y + d.z * d.z
            let isIsolated = filter.isolatedLocalId == o.localId
            if !isIsolated && d2 > maxDistSq {
                culledAvatarIds.insert(o.localId)
                continue
            }
            if !isIsolated && o.localId != selfLocalId && culler != nil && d2 > MacSceneCulling.nearGuardDistSq &&
                !culler!.intersectsSphere(wt.position, radius: MacSceneCulling.avatarFrustumRadius) {
                culledAvatarIds.insert(o.localId)
                culled += 1
                continue
            }
            let isSelfAv = o.localId == selfLocalId
            if !filter.shouldDrawObject(
                localId: o.localId,
                isAvatar: true,
                isSelfAvatar: isSelfAv,
                isAttachment: false,
                isSelfAttachment: false,
                isMesh: false,
                isSculpt: false,
                isPrim: false,
                isMouselook: isMouselook
            ) {
                continue
            }
            let tier = MacWorldRenderOptimization.avatarStreamingPriorityTier(
                isAvatar: true,
                isSelfAvatar: isSelfAv,
                isBodyAttachment: false,
                isSelfAttachment: false,
                distSq: d2
            )
            candidates.append(MacSceneDrawCandidate(obj: o, pos: wt.position, rot: wt.rotation, distSq: d2, priorityTier: tier))
        }

        // Pass 2: body attachments and world prims/meshes/sculpts
        for o in all where !o.isAvatar {
            if waterHiddenLocalIds.contains(o.localId) && filter.isolatedLocalId != o.localId { continue }
            let attachRoot = index.attachmentRoot(o)
            let isMeshObj = o.sculptIsMesh
            let isSculptObj = o.sculptAssetId != nil && !o.sculptIsMesh
            let isPrimObj = !isMeshObj && !isSculptObj
            let isIsolated = filter.isolatedLocalId == o.localId

            if let attachRoot {
                if attachRoot.attachmentPointIsHud { continue }
                guard let ownerAvatar = attachRoot.parentId.flatMap({ index.get($0) }), ownerAvatar.isAvatar else { continue }
                if !isIsolated && isJellyDolled(ownerAvatar.localId) { continue }
                if !isIsolated && culledAvatarIds.contains(ownerAvatar.localId) {
                    culled += 1
                    continue
                }
                guard let avatarWt = index.worldTransform(ownerAvatar) else { continue }
                attachments += 1
                let d = avatarWt.position - cam
                let d2 = d.x * d.x + d.y * d.y + d.z * d.z
                if !isIsolated && d2 > maxDistSq { continue }
                let isSelfAtt = ownerAvatar.localId == selfLocalId
                if !filter.shouldDrawObject(
                    localId: o.localId,
                    isAvatar: false,
                    isSelfAvatar: false,
                    isAttachment: true,
                    isSelfAttachment: isSelfAtt,
                    isMesh: isMeshObj,
                    isSculpt: isSculptObj,
                    isPrim: isPrimObj,
                    isMouselook: isMouselook
                ) {
                    continue
                }
                let tier = MacWorldRenderOptimization.avatarStreamingPriorityTier(
                    isAvatar: false,
                    isSelfAvatar: false,
                    isBodyAttachment: true,
                    isSelfAttachment: isSelfAtt,
                    distSq: d2
                )
                candidates.append(MacSceneDrawCandidate(
                    obj: o,
                    pos: avatarWt.position,
                    rot: avatarWt.rotation,
                    distSq: d2,
                    priorityTier: tier,
                    ownerAvatar: ownerAvatar,
                    attachRoot: attachRoot
                ))
                continue
            }

            guard let wt = index.worldTransform(o) else { continue }
            let d = wt.position - cam
            let d2 = d.x * d.x + d.y * d.y + d.z * d.z
            if !isIsolated && d2 > maxDistSq { continue }
            let radius = max(0.5 * o.scale.length, 1)
            if !isIsolated && culler != nil && d2 > MacSceneCulling.nearGuardDistSq &&
                !culler!.intersectsSphere(wt.position, radius: radius) {
                culled += 1
                continue
            }
            if !filter.shouldDrawObject(
                localId: o.localId,
                isAvatar: false,
                isSelfAvatar: false,
                isAttachment: false,
                isSelfAttachment: false,
                isMesh: isMeshObj,
                isSculpt: isSculptObj,
                isPrim: isPrimObj,
                isMouselook: isMouselook
            ) {
                continue
            }
            candidates.append(MacSceneDrawCandidate(obj: o, pos: wt.position, rot: wt.rotation, distSq: d2, priorityTier: 2))
        }

        candidates.sort {
            MacSceneCulling.candidateOrder(
                tierA: $0.priorityTier, distSqA: $0.distSq, localIdA: $0.obj.localId,
                tierB: $1.priorityTier, distSqB: $1.distSq, localIdB: $1.obj.localId
            )
        }
        return MacSceneCullingResult(
            candidates: candidates,
            avatarsCount: avatars,
            attachmentsCount: attachments,
            culledCount: culled,
            culledAvatarIds: culledAvatarIds
        )
    }

    /// Indexed O(log N + visible) entry point powered by
    /// `MacSceneIndex`'s incremental octree and maintained
    /// avatar/attachment buckets (trunk
    /// `collectCandidates` overload 2).
    static func collectCandidates(
        index: MacSceneIndex,
        cam: simd_float3,
        drawDistanceMeters: Float,
        culler: MacFrustumCuller?,
        filter: MacRenderDebugFilter,
        selfLocalId: Int64?,
        isMouselook: Bool,
        waterHiddenLocalIds: Set<Int64>,
        isJellyDolled: (Int64) -> Bool
    ) -> MacSceneCullingResult {
        let maxDistSq = drawDistanceMeters * drawDistanceMeters
        if let isolatedId = filter.isolatedLocalId {
            guard let single = index.get(isolatedId) else {
                return MacSceneCullingResult(candidates: [], avatarsCount: 0, attachmentsCount: 0, culledCount: 0, culledAvatarIds: [])
            }
            let attachRoot = index.attachmentRoot(single)
            let ownerAv = attachRoot?.parentId.flatMap({ index.get($0) }).flatMap({ $0.isAvatar ? $0 : nil })
            let wt: (position: simd_float3, rotation: simd_quatf)?
            if let ownerAv {
                wt = index.worldTransform(ownerAv)
            } else {
                wt = index.worldTransform(single)
            }
            guard let wt else {
                return MacSceneCullingResult(candidates: [], avatarsCount: 0, attachmentsCount: 0, culledCount: 0, culledAvatarIds: [])
            }
            let d = wt.position - cam
            let d2 = d.x * d.x + d.y * d.y + d.z * d.z
            let tier = MacWorldRenderOptimization.avatarStreamingPriorityTier(
                isAvatar: single.isAvatar,
                isSelfAvatar: single.isAvatar && single.localId == selfLocalId,
                isBodyAttachment: attachRoot != nil && !(attachRoot!.attachmentPointIsHud),
                isSelfAttachment: ownerAv?.localId == selfLocalId,
                distSq: d2
            )
            return MacSceneCullingResult(
                candidates: [MacSceneDrawCandidate(obj: single, pos: wt.position, rot: wt.rotation, distSq: d2, priorityTier: tier, ownerAvatar: ownerAv, attachRoot: attachRoot)],
                avatarsCount: single.isAvatar ? 1 : 0,
                attachmentsCount: ownerAv != nil ? 1 : 0,
                culledCount: 0,
                culledAvatarIds: []
            )
        }

        var candidates: [MacSceneDrawCandidate] = []
        candidates.reserveCapacity(512)
        var culledAvatarIds: Set<Int64> = []
        var avatars = 0
        var attachments = 0
        var culled = 0

        // Pass 1: avatars + their non-HUD body attachments
        // (O(avatars + visible attachments)).
        for av in index.avatars() {
            guard let wt = index.worldTransform(av) else { continue }
            avatars += 1
            let d = wt.position - cam
            let d2 = d.x * d.x + d.y * d.y + d.z * d.z
            if d2 > maxDistSq {
                culledAvatarIds.insert(av.localId)
                continue
            }
            if av.localId != selfLocalId && culler != nil && d2 > MacSceneCulling.nearGuardDistSq &&
                !culler!.intersectsSphere(wt.position, radius: MacSceneCulling.avatarFrustumRadius) {
                culledAvatarIds.insert(av.localId)
                culled += 1
                culled += index.bodyAttachmentsOf(av.localId).count
                continue
            }
            let isSelfAv = av.localId == selfLocalId
            if filter.shouldDrawObject(
                localId: av.localId,
                isAvatar: true,
                isSelfAvatar: isSelfAv,
                isAttachment: false,
                isSelfAttachment: false,
                isMesh: false,
                isSculpt: false,
                isPrim: false,
                isMouselook: isMouselook
            ) {
                let avTier = MacWorldRenderOptimization.avatarStreamingPriorityTier(
                    isAvatar: true,
                    isSelfAvatar: isSelfAv,
                    isBodyAttachment: false,
                    isSelfAttachment: false,
                    distSq: d2
                )
                candidates.append(MacSceneDrawCandidate(obj: av, pos: wt.position, rot: wt.rotation, distSq: d2, priorityTier: avTier))
            }

            let bodyAtts = index.bodyAttachmentsOf(av.localId)
            let jelly = isJellyDolled(av.localId)
            for attObj in bodyAtts {
                if waterHiddenLocalIds.contains(attObj.localId) { continue }
                attachments += 1
                if jelly { continue }
                guard let attachRoot = index.attachmentRoot(attObj) else { continue }
                let isMeshObj = attObj.sculptIsMesh
                let isSculptObj = attObj.sculptAssetId != nil && !attObj.sculptIsMesh
                let isPrimObj = !isMeshObj && !isSculptObj
                if !filter.shouldDrawObject(
                    localId: attObj.localId,
                    isAvatar: false,
                    isSelfAvatar: false,
                    isAttachment: true,
                    isSelfAttachment: isSelfAv,
                    isMesh: isMeshObj,
                    isSculpt: isSculptObj,
                    isPrim: isPrimObj,
                    isMouselook: isMouselook
                ) {
                    continue
                }
                let tier = MacWorldRenderOptimization.avatarStreamingPriorityTier(
                    isAvatar: false,
                    isSelfAvatar: false,
                    isBodyAttachment: true,
                    isSelfAttachment: isSelfAv,
                    distSq: d2
                )
                candidates.append(MacSceneDrawCandidate(
                    obj: attObj,
                    pos: wt.position,
                    rot: wt.rotation,
                    distSq: d2,
                    priorityTier: tier,
                    ownerAvatar: av,
                    attachRoot: attachRoot
                ))
            }
        }

        // Pass 2: spatial octree query over world
        // prims/meshes/sculpts (O(log N + visible)).
        var visibleWorld: [MacSceneObject] = []
        visibleWorld.reserveCapacity(512)
        index.queryVisibleWorldObjects(
            cam: cam,
            maxDistanceMeters: drawDistanceMeters,
            culler: culler,
            outObjects: &visibleWorld,
            onCulled: { count in culled += count }
        )
        for o in visibleWorld {
            if waterHiddenLocalIds.contains(o.localId) { continue }
            guard let wt = index.worldTransform(o) else { continue }
            let d = wt.position - cam
            let d2 = d.x * d.x + d.y * d.y + d.z * d.z
            if d2 > maxDistSq { continue }
            let isMeshObj = o.sculptIsMesh
            let isSculptObj = o.sculptAssetId != nil && !o.sculptIsMesh
            let isPrimObj = !isMeshObj && !isSculptObj
            if !filter.shouldDrawObject(
                localId: o.localId,
                isAvatar: false,
                isSelfAvatar: false,
                isAttachment: false,
                isSelfAttachment: false,
                isMesh: isMeshObj,
                isSculpt: isSculptObj,
                isPrim: isPrimObj,
                isMouselook: isMouselook
            ) {
                continue
            }
            candidates.append(MacSceneDrawCandidate(obj: o, pos: wt.position, rot: wt.rotation, distSq: d2, priorityTier: 2))
        }

        candidates.sort {
            MacSceneCulling.candidateOrder(
                tierA: $0.priorityTier, distSqA: $0.distSq, localIdA: $0.obj.localId,
                tierB: $1.priorityTier, distSqB: $1.distSq, localIdB: $1.obj.localId
            )
        }
        return MacSceneCullingResult(
            candidates: candidates,
            avatarsCount: avatars,
            attachmentsCount: attachments,
            culledCount: culled,
            culledAvatarIds: culledAvatarIds
        )
    }
}

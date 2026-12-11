import Foundation
import simd

// MARK: - Scene index (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `SceneStore` index surface
// (`core/scene/SceneStore.kt` at Android trunk
// `c6c98df0`, the +325 index hunk) — the O(1) UUID
// lookup, typed buckets, attachment subtrees, and
// spatial-octree queries the indexed culler runs on.
// Same buckets, same rules, translated to macOS
// parameters:
//
// - The store holds `MacSceneObject` (the shell's
//   reduced `SimObject`, `MacPredictiveTexturePreloader.swift`).
//   The index needs four fields that type did not carry
//   — rotation, light, particles, Animesh — so this
//   cycle extends it additively in its own file
//   (`rotation: simd_quatf` default identity,
//   `light: MacSceneLight?`, `hasParticles`,
//   `isAnimesh`, all defaulted): no existing call site
//   changes.
// - Positions are converted to `simd_float3` at
//   ingestion (the `MacVec3` triple-definition break,
//   D177-6 — this file names no `MacVec3`/`MacQuat`);
//   rotations are `simd_quatf` (`*` is the Hamilton
//   product, `.act(_:)` rotates a vector — the trunk's
//   `Quat.times` / `Quat.rotate`).
// - The trunk's `ConcurrentHashMap`s become one
//   `NSLock`-guarded set of dictionaries. `version` is
//   the monotonic mutation counter the prep worker polls
//   (bumped on every put / remove / update / clear).
// - Only world objects enter the octree: avatars and
//   attachments are removed from it on every reindex
//   (trunk `updateSingleSpatialAndAnimesh`), with radius
//   `max(0.5 * scale.length, 1)` — the same radius the
//   flat culler uses for its frustum sphere. The
//   Animesh bucket holds mesh-sculpt Animesh objects
//   only (`isAnimesh && sculptIsMesh`).
// - This is the index surface only: object ingestion
//   from the circuit (ObjectUpdate / KillObject /
//   AvatarAppearance) does not exist on macOS yet, so
//   `put` / `updateObjectLocal` / `remove` are the
//   ingestion seam the session cycle will call when it
//   lands (O185-4). `putForTest` is the trunk's test
//   entry point, kept under the same name.
// - Apple proof pending — no Xcode compile on this VM.

/// The scene-object index: O(1) lookup by local id and
/// full id, typed buckets (avatars / lights / particles /
/// Animesh), parent/child maps, and the incremental
/// spatial octree over world objects (trunk `SceneStore`
/// index surface).
/// Motion-dirty consumers (cycle 443, Android PR66
/// `MotionConsumer`): Android's FILAMENT + GLES pair
/// translated to macOS — the Filament-Metal frame loop and
/// the background prep worker. Each owns an independent
/// bounded queue; draining one never starves the other.
enum MacMotionConsumer: CaseIterable {
    case filament
    case backgroundPrep
}

/// One drained motion batch: moved local ids, or
/// `overflowed` (cap exceeded — caller must full-sync).
struct MacMotionDirtyBatch: Equatable {
    var localIds: [Int64]
    var overflowed: Bool
    static let empty = MacMotionDirtyBatch(localIds: [], overflowed: false)
    static let overflow = MacMotionDirtyBatch(localIds: [], overflowed: true)
}

final class MacSceneIndex {
    private let lock = NSLock()
    private var objects: [Int64: MacSceneObject] = [:]
    private var fullIdToLocalId: [UUID: Int64] = [:]
    private var avatarIds: Set<Int64> = []
    private var lightIds: Set<Int64> = []
    private var particleIds: Set<Int64> = []
    private var animeshIds: Set<Int64> = []
    private var childrenByParent: [Int64: Set<Int64>] = [:]
    private let worldSpatialIndex = MacSpatialOctree()
    private var versionValue: Int64 = 0
    private var structuralVersionValue: Int64 = 0
    private var dirtyMediaLocalIds: Set<Int64> = []
    private var dirtyWaterLocalIds: Set<Int64> = []
    private var killedFullIds: Set<UUID> = []
    private var motionQueues: [MacMotionConsumer: (ids: Set<Int64>, overflowed: Bool)] =
        Dictionary(uniqueKeysWithValues: MacMotionConsumer.allCases.map { ($0, (Set<Int64>(), false)) })

    /// Monotonic scene version (the prep worker polls it).
    var version: Int64 {
        lock.lock(); defer { lock.unlock() }
        return versionValue
    }

    /// Structural version (cycle 443, PR66): topology,
    /// appearance, media, override, or texture-bearing
    /// updates only — texture-free motion bumps `version`
    /// alone, so structural consumers skip motion frames.
    var structuralVersion: Int64 {
        lock.lock(); defer { lock.unlock() }
        return structuralVersionValue
    }

    // MARK: - Dirty scans (cycle 443, PR66)

    func drainDirtyMediaObjects() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return drainDirtyLocked(&dirtyMediaLocalIds)
    }

    func requeueDirtyMedia(_ localId: Int64) {
        lock.lock(); defer { lock.unlock() }
        if objects[localId] != nil { dirtyMediaLocalIds.insert(localId) }
    }

    /// Mark every loaded media-bearing object dirty (e.g.
    /// when the ObjectMedia cap arrives).
    func markAllMediaDirty() {
        lock.lock(); defer { lock.unlock() }
        for obj in objects.values where obj.mediaVersion != nil {
            dirtyMediaLocalIds.insert(obj.localId)
        }
    }

    func drainDirtyWaterObjects() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return drainDirtyLocked(&dirtyWaterLocalIds)
    }

    func requeueDirtyWater(_ localId: Int64) {
        lock.lock(); defer { lock.unlock() }
        if objects[localId] != nil { dirtyWaterLocalIds.insert(localId) }
    }

    func drainKilledFullIds() -> Set<UUID> {
        lock.lock(); defer { lock.unlock() }
        let out = killedFullIds
        killedFullIds.removeAll()
        return out
    }

    func drainMotionDirty(_ consumer: MacMotionConsumer) -> MacMotionDirtyBatch {
        lock.lock(); defer { lock.unlock() }
        guard let q = motionQueues[consumer] else { return .empty }
        motionQueues[consumer] = (Set<Int64>(), false)
        if q.overflowed { return .overflow }
        if q.ids.isEmpty { return .empty }
        return MacMotionDirtyBatch(localIds: Array(q.ids), overflowed: false)
    }

    func clearMotionDirty(_ consumer: MacMotionConsumer) {
        lock.lock(); defer { lock.unlock() }
        motionQueues[consumer] = (Set<Int64>(), false)
    }

    /// Texture-free (or texture-bearing) motion update:
    /// bumps `version`, queues root + descendants (depth < 8)
    /// for both motion consumers, and bumps
    /// `structuralVersion` only when textures rode along.
    /// Returns false for an unknown object (caller requests
    /// it in full, trunk `need`).
    @discardableResult
    func applyMotion(
        _ localId: Int64,
        texturesChanged: Bool,
        transform: (MacSceneObject) -> MacSceneObject
    ) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let prev = objects[localId] else { return false }
        let next = transform(prev)
        objects[localId] = next
        onObjectReplacedLocked(prev: prev, next: next)
        var moved: [Int64] = [localId]
        var frontier = Array(childrenByParent[localId] ?? [])
        var depth = 0
        while !frontier.isEmpty && depth < MacSceneDirtyPolicy.linksetExpansionDepth {
            var nextFrontier: [Int64] = []
            for cid in frontier {
                guard objects[cid] != nil else { continue }
                moved.append(cid)
                if let grand = childrenByParent[cid] { nextFrontier.append(contentsOf: grand) }
            }
            frontier = nextFrontier
            depth += 1
        }
        for consumer in MacMotionConsumer.allCases {
            guard var q = motionQueues[consumer], !q.overflowed else { continue }
            for id in moved {
                q.ids.insert(id)
                if q.ids.count > MacSceneDirtyPolicy.maxDirtyMotionIds {
                    q.ids.removeAll()
                    q.overflowed = true
                    break
                }
            }
            motionQueues[consumer] = q
        }
        if texturesChanged { structuralVersionValue += 1 }
        versionValue += 1
        return true
    }

    private func drainDirtyLocked(_ ids: inout Set<Int64>) -> [MacSceneObject] {
        if ids.isEmpty { return [] }
        var out: [MacSceneObject] = []
        for id in ids {
            if let obj = objects[id] { out.append(obj) }
        }
        ids.removeAll()
        return out
    }

    /// Record media/water dirtiness for a full/update
    /// replacement (trunk `recordMediaAndWaterDirty`).
    private func recordMediaAndWaterDirtyLocked(prev: MacSceneObject?, next: MacSceneObject) {
        if let prev, prev.fullId != next.fullId {
            killedFullIds.insert(prev.fullId)
        }
        let mediaChanged: Bool
        if let prev {
            mediaChanged = prev.mediaVersion != next.mediaVersion
                || (prev.fullId != next.fullId && next.mediaVersion != nil)
        } else {
            mediaChanged = next.mediaVersion != nil
        }
        if mediaChanged { dirtyMediaLocalIds.insert(next.localId) }
        let attachmentLinkChanged = prev != nil && (
            prev!.parentId != next.parentId
                || prev!.attachmentPointId != next.attachmentPointId
                || prev!.isAvatar != next.isAvatar)
        let waterChanged: Bool
        if let prev {
            waterChanged = prev.text != next.text || attachmentLinkChanged
                || prev.fullId != next.fullId
        } else {
            waterChanged = next.text != nil
        }
        if waterChanged { dirtyWaterLocalIds.insert(next.localId) }
        if attachmentLinkChanged {
            var frontier = Array(childrenByParent[next.localId] ?? [])
            var depth = 0
            while !frontier.isEmpty && depth < MacSceneDirtyPolicy.linksetExpansionDepth {
                depth += 1
                var nextFrontier: [Int64] = []
                for cid in frontier {
                    guard let child = objects[cid] else { continue }
                    if child.text != nil { dirtyWaterLocalIds.insert(cid) }
                    if let grand = childrenByParent[cid] { nextFrontier.append(contentsOf: grand) }
                }
                frontier = nextFrontier
            }
        }
    }

    var size: Int {
        lock.lock(); defer { lock.unlock() }
        return objects.count
    }

    func get(_ localId: Int64) -> MacSceneObject? {
        lock.lock(); defer { lock.unlock() }
        return objects[localId]
    }

    func snapshot() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return Array(objects.values)
    }

    /// The object with this full id (e.g. our own avatar),
    /// in O(1) without scanning the whole scene.
    func findByFullId(_ id: UUID) -> MacSceneObject? {
        lock.lock(); defer { lock.unlock() }
        guard let localId = fullIdToLocalId[id] else { return nil }
        return objects[localId]
    }

    func avatars() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return collectBucket(avatarIds)
    }

    func lightObjects() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return collectBucket(lightIds)
    }

    func particleObjects() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return collectBucket(particleIds)
    }

    func animeshObjects() -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        return collectBucket(animeshIds)
    }

    /// The HUD attachment roots worn by `ownerLocalId`.
    func wornHudCandidates(_ ownerLocalId: Int64) -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        guard let childIds = childrenByParent[ownerLocalId] else { return [] }
        var out: [MacSceneObject] = []
        for cid in childIds {
            guard let child = objects[cid] else { continue }
            if child.attachmentPointIsHud { out.append(child) }
        }
        return out
    }

    /// Every object in the avatar's body-attachment
    /// linksets: each non-HUD root plus all its
    /// descendants, root first.
    func bodyAttachmentsOf(_ avatarLocalId: Int64) -> [MacSceneObject] {
        lock.lock(); defer { lock.unlock() }
        guard let roots = childrenByParent[avatarLocalId] else { return [] }
        var out: [MacSceneObject] = []
        for rid in roots {
            guard let root = objects[rid] else { continue }
            if root.attachmentPointIsHud { continue }
            collectLinksetSubtree(root, out: &out)
        }
        return out
    }

    /// The attachment root of an attached object (nil
    /// when the object is not attached): walk up until a
    /// parent that is an avatar, and return the child
    /// directly under it.
    func attachmentRoot(_ o: MacSceneObject) -> MacSceneObject? {
        lock.lock(); defer { lock.unlock() }
        guard o.parentId != nil else { return nil }
        var cur = o
        var depth = 0
        while let parentId = cur.parentId {
            guard let parent = objects[parentId] else { return nil }
            if parent.isAvatar { return cur }
            cur = parent
            depth += 1
            if depth > 8 { return nil }
        }
        return nil
    }

    /// World position + rotation, composed up the parent
    /// chain (trunk `SceneStore.worldTransform`). Nil
    /// when a parent in the chain is unknown or the chain
    /// is deeper than 8.
    func worldTransform(_ o: MacSceneObject) -> (position: simd_float3, rotation: simd_quatf)? {
        lock.lock(); defer { lock.unlock() }
        var pos = simd_float3(o.position.x, o.position.y, o.position.z)
        var rot = o.rotation
        var cur = o
        var depth = 0
        while let parentId = cur.parentId {
            guard let p = objects[parentId] else { return nil }
            pos = simd_float3(p.position.x, p.position.y, p.position.z) + p.rotation.act(pos)
            rot = p.rotation * rot
            cur = p
            depth += 1
            if depth > 8 { return nil }
        }
        return (pos, rot)
    }

    /// Spatial query over world objects only (avatars and
    /// attachments never enter the octree): the visible
    /// world objects inside the frustum / draw distance.
    /// (Trunk `SceneStore.queryVisibleWorldObjects`.)
    func queryVisibleWorldObjects(
        cam: simd_float3,
        maxDistanceMeters: Float,
        culler: MacFrustumCuller?,
        outObjects: inout [MacSceneObject],
        onCulled: (Int) -> Void = { _ in }
    ) {
        var visibleIds: [Int64] = []
        visibleIds.reserveCapacity(512)
        // The octree has its own lock; do not hold the
        // index lock across the query.
        worldSpatialIndex.query(
            cam: cam,
            maxDistanceMeters: maxDistanceMeters,
            culler: culler,
            outIds: &visibleIds,
            onCulled: onCulled
        )
        lock.lock(); defer { lock.unlock() }
        for id in visibleIds {
            if let obj = objects[id] { outObjects.append(obj) }
        }
    }

    func spatialIndexSize() -> Int {
        worldSpatialIndex.size
    }

    /// Insert or replace an object, maintaining every
    /// bucket, the parent map, and the spatial index
    /// (trunk `onObjectReplaced` + reindex).
    func put(_ obj: MacSceneObject) {
        lock.lock(); defer { lock.unlock() }
        let prev = objects[obj.localId]
        // Into the map FIRST: the reindex below walks
        // descendants' parent chains through this object
        // (the trunk's `objects.put` precedes its
        // `onObjectReplaced` the same way).
        objects[obj.localId] = obj
        onObjectReplacedLocked(prev: prev, next: obj)
        recordMediaAndWaterDirtyLocked(prev: prev, next: obj)
        structuralVersionValue += 1
        versionValue += 1
    }

    /// Test entry point (trunk `putForTest`).
    func putForTest(_ obj: MacSceneObject) {
        put(obj)
    }

    /// Replace an object in place with a transformed copy
    /// (trunk `updateObjectLocal`).
    func updateObjectLocal(_ localId: Int64, transform: (MacSceneObject) -> MacSceneObject) {
        lock.lock(); defer { lock.unlock() }
        guard let prev = objects[localId] else { return }
        let next = transform(prev)
        objects[localId] = next
        onObjectReplacedLocked(prev: prev, next: next)
        recordMediaAndWaterDirtyLocked(prev: prev, next: next)
        structuralVersionValue += 1
        versionValue += 1
    }

    func remove(_ localId: Int64) {
        lock.lock(); defer { lock.unlock() }
        guard let removed = objects.removeValue(forKey: localId) else { return }
        onObjectRemovedLocked(removed)
        dirtyMediaLocalIds.remove(removed.localId)
        dirtyWaterLocalIds.remove(removed.localId)
        killedFullIds.insert(removed.fullId)
        structuralVersionValue += 1
        versionValue += 1
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        objects.removeAll()
        fullIdToLocalId.removeAll()
        avatarIds.removeAll()
        lightIds.removeAll()
        particleIds.removeAll()
        animeshIds.removeAll()
        childrenByParent.removeAll()
        dirtyMediaLocalIds.removeAll()
        dirtyWaterLocalIds.removeAll()
        killedFullIds.removeAll()
        for consumer in MacMotionConsumer.allCases {
            motionQueues[consumer] = (Set<Int64>(), false)
        }
        structuralVersionValue += 1
        versionValue += 1
        // The octree has its own lock; clear it outside
        // the index lock is impossible here (we hold it),
        // so clear it last — it never calls back.
        worldSpatialIndex.clear()
    }

    // MARK: - Private

    private func collectBucket(_ ids: Set<Int64>) -> [MacSceneObject] {
        var out: [MacSceneObject] = []
        out.reserveCapacity(ids.count)
        for id in ids {
            if let obj = objects[id] { out.append(obj) }
        }
        return out
    }

    /// Every object in `root`'s linkset: the root itself
    /// plus all descendants, root first (trunk
    /// `collectLinksetSubtree`, breadth-first, depth cap 8).
    private func collectLinksetSubtree(_ root: MacSceneObject, out: inout [MacSceneObject]) {
        out.append(root)
        var frontier = [root.localId]
        var depth = 0
        while !frontier.isEmpty && depth <= 8 {
            var next: [Int64]? = nil
            for pid in frontier {
                guard let children = childrenByParent[pid] else { continue }
                for cid in children {
                    guard let child = objects[cid] else { continue }
                    out.append(child)
                    if next == nil { next = [] }
                    next?.append(child.localId)
                }
            }
            frontier = next ?? []
            depth += 1
        }
    }

    private func onObjectReplacedLocked(prev: MacSceneObject?, next: MacSceneObject) {
        if let prev {
            if next.fullId != prev.fullId {
                fullIdToLocalId.removeValue(forKey: prev.fullId)
            }
            if let prevParent = prev.parentId, prevParent != next.parentId {
                childrenByParent[prevParent]?.remove(prev.localId)
            }
        }
        fullIdToLocalId[next.fullId] = next.localId
        if let parentId = next.parentId {
            childrenByParent[parentId, default: []].insert(next.localId)
        }
        if next.isAvatar { avatarIds.insert(next.localId) } else { avatarIds.remove(next.localId) }
        if next.light != nil { lightIds.insert(next.localId) } else { lightIds.remove(next.localId) }
        if next.hasParticles { particleIds.insert(next.localId) } else { particleIds.remove(next.localId) }
        reindexSingleAndDescendantsLocked(next)
    }

    private func onObjectRemovedLocked(_ removed: MacSceneObject) {
        fullIdToLocalId.removeValue(forKey: removed.fullId)
        if let parentId = removed.parentId {
            childrenByParent[parentId]?.remove(removed.localId)
        }
        avatarIds.remove(removed.localId)
        lightIds.remove(removed.localId)
        particleIds.remove(removed.localId)
        animeshIds.remove(removed.localId)
        worldSpatialIndex.remove(id: removed.localId)
        // Orphaned children keep their parent id (their
        // world transform resolves to nil until the parent
        // reappears — the trunk's behaviour, since its
        // `objects[parentId]` lookup fails the same way).
    }

    private func reindexSingleAndDescendantsLocked(_ rootObj: MacSceneObject) {
        updateSingleSpatialAndAnimeshLocked(rootObj)
        var frontier = Array(childrenByParent[rootObj.localId] ?? [])
        var depth = 0
        while !frontier.isEmpty && depth < 8 {
            var next: [Int64] = []
            for cid in frontier {
                guard let child = objects[cid] else { continue }
                updateSingleSpatialAndAnimeshLocked(child)
                if let grand = childrenByParent[cid] { next.append(contentsOf: grand) }
            }
            frontier = next
            depth += 1
        }
    }

    private func updateSingleSpatialAndAnimeshLocked(_ obj: MacSceneObject) {
        if obj.isAvatar {
            worldSpatialIndex.remove(id: obj.localId)
            animeshIds.remove(obj.localId)
            return
        }
        if attachmentRootLocked(obj) != nil {
            worldSpatialIndex.remove(id: obj.localId)
            animeshIds.remove(obj.localId)
            return
        }
        if obj.isAnimesh && obj.sculptIsMesh {
            animeshIds.insert(obj.localId)
        } else {
            animeshIds.remove(obj.localId)
        }
        if let wt = worldTransformLocked(obj) {
            let radius = max(0.5 * obj.scale.length, 1)
            worldSpatialIndex.upsert(id: obj.localId, cx: wt.position.x, cy: wt.position.y, cz: wt.position.z, radius: radius)
        } else {
            worldSpatialIndex.remove(id: obj.localId)
        }
    }

    /// `attachmentRoot` without taking the lock (the
    /// caller already holds it).
    private func attachmentRootLocked(_ o: MacSceneObject) -> MacSceneObject? {
        guard o.parentId != nil else { return nil }
        var cur = o
        var depth = 0
        while let parentId = cur.parentId {
            guard let parent = objects[parentId] else { return nil }
            if parent.isAvatar { return cur }
            cur = parent
            depth += 1
            if depth > 8 { return nil }
        }
        return nil
    }

    /// `worldTransform` without taking the lock (the
    /// caller already holds it).
    private func worldTransformLocked(_ o: MacSceneObject) -> (position: simd_float3, rotation: simd_quatf)? {
        var pos = simd_float3(o.position.x, o.position.y, o.position.z)
        var rot = o.rotation
        var cur = o
        var depth = 0
        while let parentId = cur.parentId {
            guard let p = objects[parentId] else { return nil }
            pos = simd_float3(p.position.x, p.position.y, p.position.z) + p.rotation.act(pos)
            rot = p.rotation * rot
            cur = p
            depth += 1
            if depth > 8 { return nil }
        }
        return (pos, rot)
    }
}


// Cycle 435 (PR77): indexed predictive scene conformance.
extension MacSceneIndex: MacPredictiveScene {
    func attachmentRoot(for object: MacSceneObject) -> MacSceneObject? { attachmentRoot(object) }
    func object(localId: Int64) -> MacSceneObject? { get(localId) }
    func worldTransform(for object: MacSceneObject) -> MacVec3? {
        guard let wt = worldTransform(object) else { return nil }
        return MacVec3(wt.position.x, wt.position.y, wt.position.z)
    }
    func avatarAppearance(for avatarId: UUID) -> MacAvatarAppearanceSnapshot? {
        findByFullId(avatarId)?.appearance
    }
    func predictiveAvatars() -> [MacSceneObject]? { avatars() }
    func predictiveBodyAttachments(avatarLocalId: Int64) -> [MacSceneObject]? {
        bodyAttachmentsOf(avatarLocalId)
    }
    func predictiveWorldObjects(eye: MacVec3, maxDistanceMeters: Float, culler: MacFrustumCuller?) -> [MacSceneObject]? {
        var out: [MacSceneObject] = []
        queryVisibleWorldObjects(
            cam: simd_float3(eye.x, eye.y, eye.z),
            maxDistanceMeters: maxDistanceMeters, culler: culler, outObjects: &out)
        return out
    }
}

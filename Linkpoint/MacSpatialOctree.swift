import Foundation
import simd

// MARK: - Spatial octree (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `SpatialOctree`
// (`core/scene/SpatialOctree.kt` at Android trunk
// `c6c98df0`, 328 lines) — the incremental region octree
// behind the pipeline's indexed scene culling. Same
// shape, same constants, same rules, translated to
// macOS parameters:
//
// - Points are `simd_float3` (region space, Z-up). The
//   shell's `MacVec3` is defined three times
//   (CameraPresets.swift:64, Poser.swift:108,
//   MacPredictiveTexturePreloader.swift:55 — the
//   pre-existing break the mac loop owns, D177-6), so
//   this file names no `MacVec3` and no `MacQuat`: the
//   pipeline's math lives on `simd` types until that
//   unification lands. The scene index converts
//   `MacSceneObject.position` at ingestion
//   (`MacSceneIndex.swift`).
// - Threading: the trunk guards the tree with a
//   `ReentrantReadWriteLock` (concurrent readers). Swift
//   has no reader/writer lock in the standard library, so
//   this port uses one `NSLock` for every public
//   operation — same correctness, less read parallelism.
//   `NSLock` is non-reentrant: `onCulled` must not call
//   back into the tree (the trunk's callers only bump a
//   counter there, and this port's callers do the same).
// - The frustum culler is the shell's `MacFrustumCuller`
//   (`MacPredictiveTexturePreloader.swift`); the trunk's
//   new `intersectsAabb` (this same commit) lands there
//   as a `simd_float3` overload alongside it.
// - Region bounds are the trunk's: X/Y -128..384,
//   Z -64..4096 — one Second Life region plus the sky
//   column above it. Entries outside the root box go to
//   the overflow bucket (high skyboxes, mega-prims).
// - No renderer consumes this yet and no 3D view exists
//   on macOS yet: the index is built by `MacSceneIndex`
//   and read by `MacSharedSceneCuller`; the Metal world
//   view wires it when it lands (O185-1). Apple proof
//   pending — no Xcode compile on this VM.

/// Thread-safe incremental region octree for O(log N + K)
/// frustum and draw-distance pruning over thousands of
/// world prims, sculpts, and meshes (trunk
/// `SpatialOctree`, Lumiya `SpatialTree` lineage).
///
/// Each entry lives in at most one node — the deepest
/// octant that completely encloses its bounding sphere —
/// with an overflow bucket for extreme out-of-region
/// coordinates. Updates and removals locate the owning
/// node in O(1) via `nodeById`.
final class MacSpatialOctree {
    private final class Entry {
        let id: Int64
        var cx: Float
        var cy: Float
        var cz: Float
        var radius: Float
        var ownerNode: Node?

        init(id: Int64, cx: Float, cy: Float, cz: Float, radius: Float, ownerNode: Node? = nil) {
            self.id = id
            self.cx = cx
            self.cy = cy
            self.cz = cz
            self.radius = radius
            self.ownerNode = ownerNode
        }
    }

    private final class Node {
        let minX: Float
        let minY: Float
        let minZ: Float
        let maxX: Float
        let maxY: Float
        let maxZ: Float
        let depth: Int
        let parent: Node?

        var midX: Float { (minX + maxX) * 0.5 }
        var midY: Float { (minY + maxY) * 0.5 }
        var midZ: Float { (minZ + maxZ) * 0.5 }
        var entries: [Entry] = []
        var children: [Node?]? = nil
        var totalCount: Int = 0

        init(minX: Float, minY: Float, minZ: Float, maxX: Float, maxY: Float, maxZ: Float, depth: Int, parent: Node? = nil) {
            self.minX = minX
            self.minY = minY
            self.minZ = minZ
            self.maxX = maxX
            self.maxY = maxY
            self.maxZ = maxZ
            self.depth = depth
            self.parent = parent
        }

        func containsSphere(cx: Float, cy: Float, cz: Float, r: Float) -> Bool {
            cx - r >= minX && cx + r <= maxX &&
                cy - r >= minY && cy + r <= maxY &&
                cz - r >= minZ && cz + r <= maxZ
        }

        func minDistSqToPoint(_ p: simd_float3) -> Float {
            let dx: Float
            if p.x < minX { dx = minX - p.x } else if p.x > maxX { dx = p.x - maxX } else { dx = 0 }
            let dy: Float
            if p.y < minY { dy = minY - p.y } else if p.y > maxY { dy = p.y - maxY } else { dy = 0 }
            let dz: Float
            if p.z < minZ { dz = minZ - p.z } else if p.z > maxZ { dz = p.z - maxZ } else { dz = 0 }
            return dx * dx + dy * dy + dz * dz
        }

        /// The child octant that completely encloses the
        /// sphere, or -1 when it straddles a mid-plane
        /// (trunk `childIndexFor`: bit 0 = +X, bit 1 = +Y,
        /// bit 2 = +Z).
        func childIndexFor(cx: Float, cy: Float, cz: Float, r: Float) -> Int {
            let left = cx + r <= midX
            let right = cx - r >= midX
            if !left && !right { return -1 }
            let downY = cy + r <= midY
            let upY = cy - r >= midY
            if !downY && !upY { return -1 }
            let downZ = cz + r <= midZ
            let upZ = cz - r >= midZ
            if !downZ && !upZ { return -1 }
            let bx = right ? 1 : 0
            let by = upY ? 2 : 0
            let bz = upZ ? 4 : 0
            return bx | by | bz
        }

        func getOrCreateChild(_ idx: Int) -> Node {
            if children == nil { children = [Node?](repeating: nil, count: 8) }
            if let existing = children![idx] { return existing }
            let cMinX: Float = (idx & 1) != 0 ? midX : minX
            let cMaxX: Float = (idx & 1) != 0 ? maxX : midX
            let cMinY: Float = (idx & 2) != 0 ? midY : minY
            let cMaxY: Float = (idx & 2) != 0 ? maxY : midY
            let cMinZ: Float = (idx & 4) != 0 ? midZ : minZ
            let cMaxZ: Float = (idx & 4) != 0 ? maxZ : midZ
            let child = Node(minX: cMinX, minY: cMinY, minZ: cMinZ, maxX: cMaxX, maxY: cMaxY, maxZ: cMaxZ, depth: depth + 1, parent: self)
            children![idx] = child
            return child
        }
    }

    private let lock = NSLock()
    private let root: Node
    private var overflow: [Entry] = []
    private var byId: [Int64: Entry] = [:]

    init(
        minCoord: Float = Self.defaultMinCoord,
        maxCoord: Float = Self.defaultMaxCoord,
        minZ: Float = Self.defaultMinZ,
        maxZ: Float = Self.defaultMaxZ
    ) {
        root = Node(minX: minCoord, minY: minCoord, minZ: minZ, maxX: maxCoord, maxY: maxCoord, maxZ: maxZ, depth: 0)
        byId.reserveCapacity(256)
    }

    var size: Int {
        lock.lock(); defer { lock.unlock() }
        return byId.count
    }

    func upsert(id: Int64, cx: Float, cy: Float, cz: Float, radius: Float) {
        guard cx.isFinite && cy.isFinite && cz.isFinite else { return }
        let safeRadius = max(abs(radius), Self.minRadius)
        lock.lock(); defer { lock.unlock() }
        if let existing = byId[id] {
            if abs(existing.cx - cx) < Self.epsilon &&
                abs(existing.cy - cy) < Self.epsilon &&
                abs(existing.cz - cz) < Self.epsilon &&
                abs(existing.radius - safeRadius) < Self.epsilon {
                return
            }
            let owner = existing.ownerNode
            existing.cx = cx
            existing.cy = cy
            existing.cz = cz
            existing.radius = safeRadius
            // Fast path: the entry still belongs to the same
            // node and does not need relocation.
            if let owner, owner.containsSphere(cx: cx, cy: cy, cz: cz, r: safeRadius) {
                let deeperIdx: Int
                if owner.depth < Self.maxDepth && owner.children != nil {
                    deeperIdx = owner.childIndexFor(cx: cx, cy: cy, cz: cz, r: safeRadius)
                } else {
                    deeperIdx = -1
                }
                if deeperIdx < 0 { return }
            }
            detachLocked(existing)
            insertLocked(existing)
            return
        }
        let entry = Entry(id: id, cx: cx, cy: cy, cz: cz, radius: safeRadius)
        byId[id] = entry
        insertLocked(entry)
    }

    func remove(id: Int64) {
        lock.lock(); defer { lock.unlock() }
        guard let existing = byId.removeValue(forKey: id) else { return }
        detachLocked(existing)
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        byId.removeAll()
        overflow.removeAll()
        root.entries.removeAll()
        root.children = nil
        root.totalCount = 0
    }

    /// Collect IDs of indexed objects whose bounding sphere
    /// lies within `maxDistanceMeters` of the camera and
    /// intersects `culler` (except within
    /// `nearGuardDistSq`).
    func query(
        cam: simd_float3,
        maxDistanceMeters: Float,
        culler: MacFrustumCuller?,
        nearGuardDistSq: Float = Self.defaultNearGuardDistSq,
        outIds: inout [Int64],
        onCulled: (Int) -> Void = { _ in }
    ) {
        let maxDistSq = maxDistanceMeters * maxDistanceMeters
        lock.lock(); defer { lock.unlock() }
        for e in overflow {
            testAndEmit(e, cam: cam, maxDistSq: maxDistSq, maxDistanceMeters: maxDistanceMeters, culler: culler, nearGuardDistSq: nearGuardDistSq, outIds: &outIds, onCulled: onCulled)
        }
        if root.totalCount > 0 {
            queryNodeLocked(root, cam: cam, maxDistSq: maxDistSq, maxDistanceMeters: maxDistanceMeters, culler: culler, nearGuardDistSq: nearGuardDistSq, outIds: &outIds, onCulled: onCulled)
        }
    }

    private func queryNodeLocked(
        _ node: Node,
        cam: simd_float3,
        maxDistSq: Float,
        maxDistanceMeters: Float,
        culler: MacFrustumCuller?,
        nearGuardDistSq: Float,
        outIds: inout [Int64],
        onCulled: (Int) -> Void
    ) {
        if node.totalCount <= 0 { return }
        if node.minDistSqToPoint(cam) > maxDistSq { return }
        if let culler, !culler.intersectsAabb(min: simd_float3(node.minX, node.minY, node.minZ), max: simd_float3(node.maxX, node.maxY, node.maxZ)) {
            onCulled(node.totalCount)
            return
        }
        for e in node.entries {
            testAndEmit(e, cam: cam, maxDistSq: maxDistSq, maxDistanceMeters: maxDistanceMeters, culler: culler, nearGuardDistSq: nearGuardDistSq, outIds: &outIds, onCulled: onCulled)
        }
        guard let kids = node.children else { return }
        for k in 0..<8 {
            guard let child = kids[k], child.totalCount > 0 else { continue }
            queryNodeLocked(child, cam: cam, maxDistSq: maxDistSq, maxDistanceMeters: maxDistanceMeters, culler: culler, nearGuardDistSq: nearGuardDistSq, outIds: &outIds, onCulled: onCulled)
        }
    }

    private func testAndEmit(
        _ e: Entry,
        cam: simd_float3,
        maxDistSq: Float,
        maxDistanceMeters: Float,
        culler: MacFrustumCuller?,
        nearGuardDistSq: Float,
        outIds: inout [Int64],
        onCulled: (Int) -> Void
    ) {
        let dx = e.cx - cam.x
        let dy = e.cy - cam.y
        let dz = e.cz - cam.z
        let d2 = dx * dx + dy * dy + dz * dz
        // Allow large meshes/prims whose center is slightly
        // beyond draw distance if their radius reaches inside.
        if d2 > maxDistSq {
            let maxReach = maxDistanceMeters + e.radius // cycle 435: no per-entry sqrt
            if d2 > maxReach * maxReach { return }
        }
        if let culler, d2 > nearGuardDistSq, !culler.intersectsSphere(simd_float3(e.cx, e.cy, e.cz), radius: e.radius) {
            onCulled(1)
            return
        }
        outIds.append(e.id)
    }

    private func insertLocked(_ entry: Entry) {
        if !root.containsSphere(cx: entry.cx, cy: entry.cy, cz: entry.cz, r: entry.radius) {
            entry.ownerNode = nil
            overflow.append(entry)
            return
        }
        var cur = root
        cur.totalCount += 1
        while cur.depth < Self.maxDepth {
            let spanX = cur.maxX - cur.minX
            if spanX * 0.5 < Self.minNodeSpan { break }
            let idx = cur.childIndexFor(cx: entry.cx, cy: entry.cy, cz: entry.cz, r: entry.radius)
            if idx < 0 { break }
            let canDescend = cur.children != nil || cur.entries.count >= Self.maxNodeEntries
            if !canDescend { break }
            let child = cur.getOrCreateChild(idx)
            cur = child
            cur.totalCount += 1
        }
        cur.entries.append(entry)
        entry.ownerNode = cur
        if cur.depth < Self.maxDepth && cur.entries.count > Self.maxNodeEntries && (cur.maxX - cur.minX) * 0.5 >= Self.minNodeSpan {
            splitLocked(cur)
        }
    }

    private func splitLocked(_ node: Node) {
        var i = node.entries.count - 1
        while i >= 0 {
            let e = node.entries[i]
            let idx = node.childIndexFor(cx: e.cx, cy: e.cy, cz: e.cz, r: e.radius)
            if idx >= 0 {
                swapRemove(&node.entries, i)
                let child = node.getOrCreateChild(idx)
                child.totalCount += 1
                child.entries.append(e)
                e.ownerNode = child
            }
            i -= 1
        }
    }

    private func detachLocked(_ entry: Entry) {
        guard let owner = entry.ownerNode else {
            if let idx = overflow.firstIndex(where: { $0 === entry }) {
                swapRemove(&overflow, idx)
            }
            return
        }
        if let idx = owner.entries.firstIndex(where: { $0 === entry }) {
            swapRemove(&owner.entries, idx)
            var p: Node? = owner
            while let node = p {
                node.totalCount = max(node.totalCount - 1, 0)
                p = node.parent
            }
        }
        entry.ownerNode = nil
    }

    private func swapRemove<T>(_ list: inout [T], _ index: Int) {
        let lastIdx = list.count - 1
        if index != lastIdx { list[index] = list[lastIdx] }
        list.remove(at: lastIdx)
    }

    // Trunk `SpatialOctree.Companion`, verbatim.
    static let defaultMinCoord: Float = -128
    static let defaultMaxCoord: Float = 384
    static let defaultMinZ: Float = -64
    static let defaultMaxZ: Float = 4096
    static let maxDepth = 6
    static let maxNodeEntries = 16
    static let minNodeSpan: Float = 4
    static let minRadius: Float = 0.25
    static let epsilon: Float = 0.05
    static let defaultNearGuardDistSq: Float = 64
}

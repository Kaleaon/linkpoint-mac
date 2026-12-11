import Foundation

// MARK: - Shared render resource pool (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `SharedRenderResourcePool`
// (`viewer/world/shared/SharedRenderResourcePool.kt` at
// Android trunk `c6c98df0`, 569 lines) — the
// session-scoped, thread-safe, byte-bounded LRU pool of
// decoded textures, tessellated/mirrored CPU geometry,
// pre-packed Filament direct buffer slabs, and reusable
// staging buffers. Same budgets, same eviction rules,
// same counters, translated to macOS parameters:
//
// - `ByteBuffer` becomes `Data`. The trunk's
//   "always `.duplicate()` before upload so shared
//   cursors stay untouched" is `Data`'s copy-on-write:
//   a copied `Data` shares storage until written, and
//   reads never move a cursor.
// - The trunk's `LinkedHashMap(accessOrder = true)`
//   becomes a small ordered map below (dictionary +
//   insertion-ordered key array; a hit moves the key to
//   the end, eviction drops from the front).
// - The trunk's `ReentrantReadWriteLock`-free
//   `synchronized(lock)` blocks become one `NSLock` per
//   map, same as the rest of this pipeline.
// - GLES half omitted, deliberately: macOS has no GLES
//   backend (Filament on Metal only), so there is no
//   `PackedGlesMeshFace`, no `attachGlesPacked`, and no
//   `glesPackedBytes` — the Filament packed half is the
//   whole packed story here (D185-3).
// - `SharedGeometryKey.Prim` carries a params *digest*
//   string, not the trunk's `PrimParams` value: macOS
//   has no `PrimParams` type yet (the prim-volume mirror
//   is a later cycle's work), and the pool only needs a
//   stable key — the digest is what the tessellator will
//   compute from the params when it lands (O185-3).
// - `textureStreamer` is `lazy`: the streamer holds the
//   pool weakly (the pool owns the streamer; a strong
//   back-reference would be a session-long retain cycle).
//   First access happens on the session setup path, like
//   the trunk's constructor-time creation.
// - `MacNativeBufferPool` is the trunk's
//   `NativeBufferPool` (`viewer/world/NativeBufferPool.kt`)
//   with `Data` slabs: power-of-two buckets from
//   `minSlabBytes`, largest-bucket eviction under the
//   total-retained cap.
// - No renderer consumes this yet and no 3D view exists
//   on macOS yet: the pool is owned by the session
//   adapter (`MacAdaptiveOptimizationSettings.swift`) and
//   wired to the Metal world view when it lands
//   (O185-1). Apple proof pending — no Xcode compile on
//   this VM.

/// Backend-agnostic lookup key for tessellated/decoded
/// geometry shared across backends (trunk
/// `SharedGeometryKey`).
enum MacSharedGeometryKey: Hashable {
    case prim(paramsDigest: String, mirrorMask: Int)
    case mesh(assetId: UUID, lod: String, mirrorMask: Int)
    case sculpt(assetId: UUID, type: Int, mirrorMask: Int)
    // PR73 (cycle 429): maxBonesLimit joins the key (default
    // 255) so geometry compacted for different bone caps
    // never collides in the shared pool.
    case riggedMesh(assetId: UUID, lod: String, maxBoneIndex: Int, maxBonesLimit: Int = 255)
}

/// Geometry for one face of a prim, in the prim's unit
/// space (multiply by the object scale to place it).
/// Trunk `MeshFace` (`core/scene/PrimVolume.kt`).
struct MacMeshFace: Equatable {
    var faceIndex: Int
    var positions: [Float]
    var normals: [Float]
    var uvs: [Float]
    var indices: [Int]
    /// Rigged meshes only: four joint indices per vertex
    /// (unused slots are 0 with weight 0).
    var skinJoints: [Int]? = nil
    /// Rigged meshes only: four weights per vertex,
    /// normalised to sum to 1 (all zero for a vertex with
    /// no influence).
    var skinWeights: [Float]? = nil

    var vertexCount: Int { positions.count / 3 }
    var isRigged: Bool { skinJoints != nil && skinWeights != nil }
}

/// Pre-packed Filament vertex (+ tangent quaternion),
/// optional skinning stream, and index buffers stored as
/// `Data` slabs so the Metal/Filament world view uploads
/// directly without re-running `SurfaceOrientation` or
/// re-packing vertex attributes (trunk
/// `PackedFilamentMeshFace`).
///
/// NORMAL-TRANSFORM RULE (R185-6): wherever the
/// packed-geometry path transforms normals it applies
/// the rule that already lives in
/// `MacAuroraNormalTransform.transformedLength`
/// (cycle 184, from the c1c850b5 aurora fix + the
/// 7c1b7849 test pin): inverse-transpose of the model
/// matrix, normalized, with a `transformedLength >
/// 1e-5` guard — at or below 1e-5 yields the zero
/// vector instead of a NaN. The 7c1b7849 delta's rename
/// half landed in cycle 186 (Android d6a4cc1c, in
/// `MacAuroraNormalTransform.transformNormal`); this
/// is the pipeline's obligation to the existing rule,
/// not a second copy of it. (No `transformedLength`
/// symbol exists in trunk `c6c98df0` itself — verified
/// by grep over the commit and trunk HEAD; the rule's
/// trunk source is c1c850b5/7c1b7849, F185-4.)
final class MacPackedFilamentMeshFace {
    let faceIndex: Int
    let vertexCount: Int
    let indexCount: Int
    let isGpuSkinned: Bool
    let useUintIndices: Bool
    let vertexBuffer: Data
    let skinBuffer: Data?
    let indexBuffer: Data
    let boundsCenter: [Float]
    let boundsHalfExtents: [Float]

    var byteSize: Int64 {
        Int64(vertexBuffer.count) + Int64(skinBuffer?.count ?? 0) + Int64(indexBuffer.count) + Self.packedObjectOverheadBytes
    }

    init(
        faceIndex: Int,
        vertexCount: Int,
        indexCount: Int,
        isGpuSkinned: Bool,
        useUintIndices: Bool,
        vertexBuffer: Data,
        skinBuffer: Data?,
        indexBuffer: Data,
        boundsCenter: [Float],
        boundsHalfExtents: [Float]
    ) {
        self.faceIndex = faceIndex
        self.vertexCount = vertexCount
        self.indexCount = indexCount
        self.isGpuSkinned = isGpuSkinned
        self.useUintIndices = useUintIndices
        self.vertexBuffer = vertexBuffer
        self.skinBuffer = skinBuffer
        self.indexBuffer = indexBuffer
        self.boundsCenter = boundsCenter
        self.boundsHalfExtents = boundsHalfExtents
    }

    private static let packedObjectOverheadBytes: Int64 = 112
}

/// Pooled decoded texture entry shared across backends
/// (trunk `SharedTextureEntry`).
final class MacSharedTextureEntry {
    let id: UUID
    let data: MacTextureData
    let dataBytes: Int64
    var filamentTopDownLevel0: Data?

    var totalBytes: Int64 {
        dataBytes + Int64(filamentTopDownLevel0?.count ?? 0)
    }

    init(id: UUID, data: MacTextureData, dataBytes: Int64, filamentTopDownLevel0: Data? = nil) {
        self.id = id
        self.data = data
        self.dataBytes = dataBytes
        self.filamentTopDownLevel0 = filamentTopDownLevel0
    }

    /// An independent copy of the cached Filament
    /// top-down level-0 slab, if present (`Data` copy —
    /// the trunk's `.duplicate()` cursor independence).
    func duplicateFilamentTopDownLevel0() -> Data? {
        guard let slab = filamentTopDownLevel0 else { return nil }
        return Data(slab)
    }
}

/// Pooled geometry + optional pre-packed Filament buffer
/// slabs (trunk `SharedGeometryEntry`).
final class MacSharedGeometryEntry {
    let key: MacSharedGeometryKey
    let faces: [MacMeshFace]
    let cpuBytes: Int64
    var filamentPacked: [MacPackedFilamentMeshFace]?

    var filamentPackedBytes: Int64 = 0

    var totalBytes: Int64 { cpuBytes + filamentPackedBytes }

    init(key: MacSharedGeometryKey, faces: [MacMeshFace], cpuBytes: Int64, filamentPacked: [MacPackedFilamentMeshFace]? = nil) {
        self.key = key
        self.faces = faces
        self.cpuBytes = cpuBytes
        self.filamentPacked = filamentPacked
        self.filamentPackedBytes = filamentPacked?.reduce(0) { $0 + $1.byteSize } ?? 0
    }

    func currentFilamentPacked() -> [MacPackedFilamentMeshFace]? { filamentPacked }
}

/// Snapshot of shared pool residency and hit/miss
/// counters for diagnostics & tests (trunk
/// `SharedRenderPoolStats`).
struct MacSharedRenderPoolStats: Equatable {
    var textureEntries: Int
    var texturePoolBytes: Int64
    var textureBudgetBytes: Int64
    var textureHits: Int64
    var textureMisses: Int64
    var geometryEntries: Int
    var geometryPoolBytes: Int64
    var geometryBudgetBytes: Int64
    var geometryHits: Int64
    var geometryMisses: Int64
    var packedHits: Int64
    var streamingQueued: Int = 0
    var streamingActive: Int = 0
    var readyForGpuCount: Int = 0
    var readyForGpuBytes: Int64 = 0
    var asyncStreamsCompleted: Int64 = 0
    var asyncPrefetchesCompleted: Int64 = 0
    var failedStreams: Int64 = 0
}

/// Access-ordered map: a dictionary plus an
/// insertion-ordered key array. A hit moves the key to
/// the end; eviction drops from the front (the trunk's
/// `LinkedHashMap(accessOrder = true)`).
private final class OrderedMap<Key: Hashable, Value> {
    private var dict: [Key: Value] = [:]
    private var order: [Key] = []

    var count: Int { dict.count }
    var keysInOrder: [Key] { order }
    var valuesInOrder: [Value] { order.compactMap { dict[$0] } }

    subscript(key: Key) -> Value? {
        get { dict[key] }
        set {
            if let value = newValue {
                // A put moves the key to the
                // most-recently-used end — the trunk's
                // `LinkedHashMap(accessOrder = true)` does
                // the same on `put`.
                order.removeAll { $0 == key }
                order.append(key)
                dict[key] = value
            } else {
                dict.removeValue(forKey: key)
                order.removeAll { $0 == key }
            }
        }
    }

    /// Touch without replacing: move the key to the
    /// most-recently-used end. Returns the value.
    func touch(_ key: Key) -> Value? {
        guard let value = dict[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return value
    }

    func removeAll() {
        dict.removeAll()
        order.removeAll()
    }
}

/// Reusable `Data` slab pool (trunk `NativeBufferPool`).
/// Buckets are power-of-two capacities from
/// `minSlabBytes`; release keeps a slab only while it
/// fits the per-slab and total-retained caps, evicting
/// the largest retained bucket first when over budget.
final class MacNativeBufferPool {
    private let lock = NSLock()
    private let minSlabBytes: Int
    private let maxRetainedSlabBytes: Int
    private let maxTotalRetainedBytes: Int64
    private var buckets: [Int: [Data]] = [:]
    private var totalRetainedBytes: Int64 = 0

    init(
        minSlabBytes: Int = Self.defaultMinSlabBytes,
        maxRetainedSlabBytes: Int = Self.defaultMaxRetainedSlabBytes,
        maxTotalRetainedBytes: Int64 = Self.defaultMaxTotalRetainedBytes
    ) {
        self.minSlabBytes = minSlabBytes
        self.maxRetainedSlabBytes = maxRetainedSlabBytes
        self.maxTotalRetainedBytes = maxTotalRetainedBytes
    }

    func acquire(minBytes: Int) -> Data {
        let needed = max(minBytes, 1)
        let bucketSize = bucketCapacityFor(needed)
        lock.lock()
        var reused: Data? = nil
        if var deque = buckets[bucketSize], !deque.isEmpty {
            reused = deque.removeLast()
            buckets[bucketSize] = deque
            totalRetainedBytes = max(totalRetainedBytes - Int64(bucketSize), 0)
        }
        lock.unlock()
        if let slab = reused { return slab }
        return Data(count: bucketSize)
    }

    func release(_ buffer: Data?) {
        guard let buffer else { return }
        let cap = buffer.count
        guard cap <= maxRetainedSlabBytes else { return }
        lock.lock(); defer { lock.unlock() }
        if totalRetainedBytes + Int64(cap) > maxTotalRetainedBytes {
            evictLargestLocked(bytesNeeded: Int64(cap))
            if totalRetainedBytes + Int64(cap) > maxTotalRetainedBytes { return }
        }
        buckets[cap, default: []].append(buffer)
        totalRetainedBytes += Int64(cap)
    }

    func withScratch<R>(minBytes: Int, block: (Data) -> R) -> R {
        let buf = acquire(minBytes: minBytes)
        defer { release(buf) }
        return block(buf)
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        buckets.removeAll()
        totalRetainedBytes = 0
    }

    private func bucketCapacityFor(_ minBytes: Int) -> Int {
        var cap = max(minSlabBytes, 64)
        while cap < minBytes && cap < (1 << 30) { cap <<= 1 }
        return cap
    }

    private func evictLargestLocked(bytesNeeded: Int64) {
        while totalRetainedBytes + bytesNeeded > maxTotalRetainedBytes {
            guard let largestKey = buckets.filter({ !$0.value.isEmpty }).max(by: { $0.key < $1.key })?.key else { break }
            if var deque = buckets[largestKey], !deque.isEmpty {
                deque.removeLast()
                buckets[largestKey] = deque
                totalRetainedBytes = max(totalRetainedBytes - Int64(largestKey), 0)
            } else {
                break
            }
        }
    }

    static let defaultMinSlabBytes = 4 * 1024
    static let defaultMaxRetainedSlabBytes = 4 * 1024 * 1024
    static let defaultMaxTotalRetainedBytes: Int64 = 16 * 1024 * 1024
}

/// Session-scoped, thread-safe, byte-bounded LRU pool of
/// decoded textures, tessellated/mirrored CPU geometry,
/// pre-packed Filament buffer slabs, and reusable native
/// staging buffers (trunk `SharedRenderResourcePool`).
///
/// Persisted across render-engine restarts so a backend
/// swap rebuilds the active 3D scene straight from RAM
/// without hitting disk caches, re-decoding JPEG2000
/// codestreams, re-parsing meshes, re-tessellating
/// prims/sculpts, or re-packing vertex attributes.
final class MacSharedRenderResourcePool {
    private let textureLock = NSLock()
    private let geometryLock = NSLock()

    private(set) var maxTexturePoolBytes: Int64
    private(set) var maxGeometryPoolBytes: Int64
    /// Cycle 442 (PR60): retained CPU faces for rigged
    /// meshes needing CPU fallback skinning stay bounded
    /// to this cap (default 24 MiB) after packed slabs go.
    private(set) var maxRiggedGeometryPoolBytes: Int64
    private let backendSwapPinLock = NSLock()
    private var backendSwapPinDepth = 0

    /// True while an explicit backend swap pin is active
    /// and uploaded CPU/packed entries must stay resident
    /// (PR60 `isBackendSwapPinned`).
    var isBackendSwapPinned: Bool {
        backendSwapPinLock.lock(); defer { backendSwapPinLock.unlock() }
        return backendSwapPinDepth > 0
    }

    /// Pin decoded textures + packed geometry in RAM
    /// across an explicit backend swap (PR60). Refcounted.
    func beginBackendSwapPin() {
        backendSwapPinLock.lock(); backendSwapPinDepth += 1; backendSwapPinLock.unlock()
    }

    /// Release one backend swap pin; floors at zero.
    func endBackendSwapPin() {
        backendSwapPinLock.lock()
        backendSwapPinDepth = max(backendSwapPinDepth - 1, 0)
        backendSwapPinLock.unlock()
    }

    private var textureLru = OrderedMap<UUID, MacSharedTextureEntry>()
    private var texturePoolBytesValue: Int64 = 0

    private var geometryLru = OrderedMap<MacSharedGeometryKey, MacSharedGeometryEntry>()
    private var geometryPoolBytesValue: Int64 = 0

    private var textureHitsValue: Int64 = 0
    private var textureMissesValue: Int64 = 0
    private var geometryHitsValue: Int64 = 0
    private var geometryMissesValue: Int64 = 0
    private var packedHitsValue: Int64 = 0

    /// Shared staging pool for texture uploads.
    let textureStagingPool = MacNativeBufferPool(
        minSlabBytes: 4 * 1024,
        maxRetainedSlabBytes: 4 * 1024 * 1024,
        maxTotalRetainedBytes: 12 * 1024 * 1024
    )

    /// Shared scratch pool for tangent packing & vertex
    /// staging.
    let geometryScratchPool = MacNativeBufferPool(
        minSlabBytes: 4 * 1024,
        maxRetainedSlabBytes: 2 * 1024 * 1024,
        maxTotalRetainedBytes: 8 * 1024 * 1024
    )

    /// Asynchronous texture streaming & priority
    /// pre-fetching coordinator (the pool owns it; it
    /// holds the pool weakly).
    lazy var textureStreamer: MacSharedTextureStreamer = MacSharedTextureStreamer(pool: self)

    init(
        maxTexturePoolBytes: Int64 = Self.defaultMaxTexturePoolBytes,
        maxGeometryPoolBytes: Int64 = Self.defaultMaxGeometryPoolBytes,
        maxRiggedGeometryPoolBytes: Int64 = Self.defaultMaxRiggedGeometryPoolBytes
    ) {
        self.maxTexturePoolBytes = max(maxTexturePoolBytes, Self.minPoolBytes)
        self.maxGeometryPoolBytes = max(maxGeometryPoolBytes, Self.minPoolBytes)
        self.maxRiggedGeometryPoolBytes = max(maxRiggedGeometryPoolBytes, Self.minPoolBytes)
    }

    var textureCount: Int {
        textureLock.lock(); defer { textureLock.unlock() }
        return textureLru.count
    }

    var texturePoolBytes: Int64 {
        textureLock.lock(); defer { textureLock.unlock() }
        return texturePoolBytesValue
    }

    var geometryCount: Int {
        geometryLock.lock(); defer { geometryLock.unlock() }
        return geometryLru.count
    }

    var geometryPoolBytes: Int64 {
        geometryLock.lock(); defer { geometryLock.unlock() }
        return geometryPoolBytesValue
    }

    var textureHits: Int64 {
        textureLock.lock(); defer { textureLock.unlock() }
        return textureHitsValue
    }

    var textureMisses: Int64 {
        textureLock.lock(); defer { textureLock.unlock() }
        return textureMissesValue
    }

    var geometryHits: Int64 {
        geometryLock.lock(); defer { geometryLock.unlock() }
        return geometryHitsValue
    }

    var geometryMisses: Int64 {
        geometryLock.lock(); defer { geometryLock.unlock() }
        return geometryMissesValue
    }

    var packedHits: Int64 {
        geometryLock.lock(); defer { geometryLock.unlock() }
        return packedHitsValue
    }

    /// Update shared texture & geometry RAM budgets
    /// proportionally to Settings -> VRAM Budget.
    func updateVramBudgetMb(
        _ vramBudgetMb: Int,
        memoryBasisBytes: Int64 = Int64(ProcessInfo.processInfo.physicalMemory)
    ) {
        // Cycle 427 (Android e2584fd5 B, #37/#44/#50): cap at
        // 40% of the memory basis (unified-memory physical RAM
        // by default; discrete-GPU callers pass the Metal
        // recommendedMaxWorkingSetSize). See MacRendererSafety427.
        let clampedMb = Int64(MacRendererSafety427.effectiveVramBudgetMb(
            requestedMb: vramBudgetMb, memoryBasisBytes: memoryBasisBytes))
        let nextTexCap = min(max(clampedMb / 2, 32), 256) * 1024 * 1024
        let nextGeomCap = min(max(clampedMb / 3, 32), 192) * 1024 * 1024
        maxTexturePoolBytes = nextTexCap
        maxGeometryPoolBytes = nextGeomCap
        textureLock.lock()
        evictTexturesToBudgetLocked(nextTexCap)
        textureLock.unlock()
        geometryLock.lock()
        evictGeometryToBudgetLocked(nextGeomCap)
        geometryLock.unlock()
    }

    /// Retrieve a pooled decoded texture without
    /// re-decoding or hitting disk.
    func getTexture(_ id: UUID) -> MacSharedTextureEntry? {
        textureLock.lock(); defer { textureLock.unlock() }
        if let entry = textureLru.touch(id) {
            textureHitsValue += 1
            return entry
        }
        textureMissesValue += 1
        return nil
    }

    /// Peek without mutating hit/miss stats (useful for
    /// preload checks). Does NOT move the entry in LRU
    /// order — the trunk's `LinkedHashMap.get` would, but
    /// a peek that reorders is a lie; the trunk's own
    /// `peekTexture` reads the map without touching it.
    func peekTexture(_ id: UUID) -> MacSharedTextureEntry? {
        textureLock.lock(); defer { textureLock.unlock() }
        return textureLru[id]
    }

    /// Store decoded `MacTextureData` in the LRU pool.
    ///
    /// Full-resolution entries are never downgraded back
    /// to preview mipmaps; conversely, uploading a
    /// full-resolution texture replaces any prior
    /// preview-mip entry in place.
    @discardableResult
    func putTexture(_ id: UUID, data: MacTextureData, filamentTopDownLevel0: Data? = nil) -> MacSharedTextureEntry {
        let dataBytes = Self.estimateTextureBytes(data)
        textureLock.lock(); defer { textureLock.unlock() }
        if let existing = textureLru[id], !existing.data.isPreviewMip && data.isPreviewMip {
            if let slab = filamentTopDownLevel0, existing.filamentTopDownLevel0 == nil {
                let addBytes = Int64(slab.count)
                if existing.totalBytes + addBytes <= maxTexturePoolBytes {
                    existing.filamentTopDownLevel0 = slab
                    texturePoolBytesValue += addBytes
                    evictTexturesToBudgetLocked(maxTexturePoolBytes, protectKey: id)
                }
            }
            return existing
        }
        let topDownCap = Int64(filamentTopDownLevel0?.count ?? 0)
        let candidate = MacSharedTextureEntry(
            id: id,
            data: data,
            dataBytes: dataBytes,
            filamentTopDownLevel0: dataBytes + topDownCap <= maxTexturePoolBytes ? filamentTopDownLevel0 : nil
        )
        let entryBytes = candidate.totalBytes
        if entryBytes > maxTexturePoolBytes {
            // Too large for the configured pool budget; do
            // not wipe the rest of the cache.
            return candidate
        }
        if let existing = textureLru[id] {
            texturePoolBytesValue = max(texturePoolBytesValue - existing.totalBytes, 0)
        }
        textureLru[id] = candidate
        texturePoolBytesValue += entryBytes
        evictTexturesToBudgetLocked(maxTexturePoolBytes, protectKey: id)
        return candidate
    }

    /// Attach a top-down RGBA level-0 slab produced during
    /// a Filament upload so future Filament swaps reuse it
    /// via a copy without re-allocating or row-flipping.
    func attachFilamentTopDownLevel0(id: UUID, expectedData: MacTextureData, buffer: Data) {
        let bufBytes = Int64(buffer.count)
        textureLock.lock(); defer { textureLock.unlock() }
        guard let existing = textureLru[id] else { return }
        guard existing.data == expectedData else { return }
        guard existing.filamentTopDownLevel0 == nil else { return }
        guard existing.totalBytes + bufBytes <= maxTexturePoolBytes else { return }
        existing.filamentTopDownLevel0 = buffer
        texturePoolBytesValue += bufBytes
        evictTexturesToBudgetLocked(maxTexturePoolBytes, protectKey: id)
    }

    /// Request an asynchronous texture stream into the
    /// shared pool at `priorityTier`.
    func requestTextureAsync(
        fetcher: MacTextureFetcher,
        id: UUID,
        priorityTier: Int,
        distanceSq: Float,
        targetMaxDimension: Int? = nil,
        highPriority: Bool? = nil,
        prepareTopDownSlab: Bool = false,
        enqueueGpuUploadIfPooled: Bool = false
    ) -> MacSharedTextureEntry? {
        textureStreamer.requestStreamAsync(
            fetcher: fetcher,
            id: id,
            priorityTier: priorityTier,
            distanceSq: distanceSq,
            targetMaxDimension: targetMaxDimension ?? fetcher.maxDimension,
            highPriority: highPriority ?? (priorityTier <= MacPriorityTextureLoadQueue.tierOtherAvatarOrHud),
            prepareTopDownSlab: prepareTopDownSlab,
            enqueueGpuUploadIfPooled: enqueueGpuUploadIfPooled
        )
    }

    /// Enqueue a lower-priority predictive mip pre-fetch
    /// into the shared pool.
    func prefetchTextureMipAsync(
        fetcher: MacTextureFetcher,
        id: UUID,
        targetMaxDimension: Int = MacTextureFetcherLimits.defaultPreloadMipDim,
        priorityScore: Float = 0,
        prepareTopDownSlab: Bool = false
    ) -> Bool {
        textureStreamer.prefetchMipAsync(
            fetcher: fetcher,
            id: id,
            targetMaxDimension: targetMaxDimension,
            priorityScore: priorityScore,
            prepareTopDownSlab: prepareTopDownSlab
        )
    }

    /// Dispatch queued async decodes in priority order
    /// (visible objects strictly preempt pre-fetches).
    @discardableResult
    func pumpAsyncStreams(
        fetcher: MacTextureFetcher,
        maxDispatches: Int = MacSharedTextureStreamer.defaultMaxDispatches,
        maxConcurrentPrefetchActive: Int = MacSharedTextureStreamer.defaultMaxConcurrentPrefetchActive,
        prepareTopDownSlab: Bool = false
    ) -> Int {
        textureStreamer.pumpAsyncStreams(
            fetcher: fetcher,
            maxDispatches: maxDispatches,
            maxConcurrentPrefetchActive: maxConcurrentPrefetchActive,
            prepareTopDownSlab: prepareTopDownSlab
        )
    }

    func enqueueReadyForGpuIfPooled(
        id: UUID,
        priorityTier: Int,
        distanceSq: Float,
        highPriority: Bool? = nil
    ) -> Bool {
        textureStreamer.enqueueReadyForGpuIfPooled(
            id: id,
            priorityTier: priorityTier,
            distanceSq: distanceSq,
            highPriority: highPriority ?? (priorityTier <= MacPriorityTextureLoadQueue.tierOtherAvatarOrHud)
        )
    }

    func streamState(_ id: UUID) -> MacTextureStreamState? {
        textureStreamer.streamState(id)
    }

    /// Look up a cached geometry entry and update LRU order.
    func getGeometry(_ key: MacSharedGeometryKey) -> MacSharedGeometryEntry? {
        geometryLock.lock(); defer { geometryLock.unlock() }
        if let entry = geometryLru.touch(key) {
            geometryHitsValue += 1
            return entry
        }
        geometryMissesValue += 1
        return nil
    }

    /// Fetch or build shared tessellated/mirrored CPU
    /// `MacMeshFace`s for `key`.
    func getOrPutFaces(_ key: MacSharedGeometryKey, builder: () -> [MacMeshFace]?) -> [MacMeshFace]? {
        if let hit = getGeometry(key) { return hit.faces }
        guard let built = builder() else { return nil }
        return putGeometry(key, faces: built).faces
    }

    /// Store (or retrieve existing) geometry entry with
    /// optional pre-packed Filament slabs.
    @discardableResult
    func putGeometry(
        _ key: MacSharedGeometryKey,
        faces: [MacMeshFace],
        filamentPacked: [MacPackedFilamentMeshFace]? = nil
    ) -> MacSharedGeometryEntry {
        let cpuBytes = Self.estimateGeometryBytes(faces)
        geometryLock.lock(); defer { geometryLock.unlock() }
        if let existing = geometryLru[key] {
            if let packed = filamentPacked, existing.filamentPacked == nil {
                let addBytes = packed.reduce(0) { $0 + $1.byteSize }
                if existing.totalBytes + addBytes <= maxGeometryPoolBytes {
                    existing.filamentPacked = packed
                    existing.filamentPackedBytes = addBytes
                    geometryPoolBytesValue += addBytes
                }
            }
            evictGeometryToBudgetLocked(maxGeometryPoolBytes, protectKey: key)
            return existing
        }
        let candidate = MacSharedGeometryEntry(key: key, faces: faces, cpuBytes: cpuBytes, filamentPacked: filamentPacked)
        if candidate.totalBytes > maxGeometryPoolBytes {
            let minimal = MacSharedGeometryEntry(key: key, faces: faces, cpuBytes: cpuBytes)
            if minimal.totalBytes > maxGeometryPoolBytes { return candidate }
            geometryLru[key] = minimal
            geometryPoolBytesValue += minimal.totalBytes
            evictGeometryToBudgetLocked(maxGeometryPoolBytes, protectKey: key)
            return minimal
        }
        geometryLru[key] = candidate
        geometryPoolBytesValue += candidate.totalBytes
        evictGeometryToBudgetLocked(maxGeometryPoolBytes, protectKey: key)
        return candidate
    }

    func recordPackedHit() {
        geometryLock.lock(); defer { geometryLock.unlock() }
        packedHitsValue += 1
    }

    func attachFilamentPacked(_ key: MacSharedGeometryKey, faces: [MacMeshFace], packed: [MacPackedFilamentMeshFace]) {
        _ = putGeometry(key, faces: faces, filamentPacked: packed)
    }

    /// Cycle 442 (PR60 `consumeAfterGpuUpload`): evict a
    /// decoded texture's CPU copy once uploaded to the
    /// active GPU backend, unless a backend swap pin is
    /// active. Also drops it from the streamer's
    /// ready-for-GPU queue/byte accounting. Preview mips
    /// are the caller's call (PR60 consumes full-res only).
    @discardableResult
    func consumeAfterGpuUpload(id: UUID) -> Bool {
        if isBackendSwapPinned { return false }
        textureLock.lock()
        var removed = false
        if let entry = textureLru[id] {
            texturePoolBytesValue = max(texturePoolBytesValue - entry.totalBytes, 0)
            textureLru[id] = nil
            removed = true
        }
        textureLock.unlock()
        textureStreamer.onTextureConsumed(id: id)
        return removed
    }

    /// Cycle 442 (PR60 `evictUnpinnedTexture`): evict an
    /// unread texture when the streamer trims its
    /// ready-for-GPU queue over the byte cap.
    @discardableResult
    func evictUnpinnedTexture(id: UUID) -> Bool {
        if isBackendSwapPinned { return false }
        textureLock.lock(); defer { textureLock.unlock() }
        guard let entry = textureLru[id] else { return false }
        texturePoolBytesValue = max(texturePoolBytesValue - entry.totalBytes, 0)
        textureLru[id] = nil
        return true
    }

    /// Cycle 442 (PR60 `consumeGeometryAfterGpuUpload`):
    /// evict duplicate packed slabs (and static CPU faces)
    /// after GPU upload, unless pinned. With
    /// `keepCpuFacesForSkinning` (rigged, CPU fallback
    /// skinning) packed slabs still go; retained faces are
    /// bounded to min(geometry cap, rigged cap 24 MiB) —
    /// an entry alone over the rigged cap is dropped whole.
    @discardableResult
    func consumeGeometryAfterGpuUpload(key: MacSharedGeometryKey, keepCpuFacesForSkinning: Bool = false) -> Bool {
        if isBackendSwapPinned { return false }
        geometryLock.lock(); defer { geometryLock.unlock() }
        guard let existing = geometryLru[key] else { return false }
        if keepCpuFacesForSkinning {
            let packedBytes = existing.filamentPackedBytes
            if packedBytes > 0 {
                existing.filamentPacked = nil
                existing.filamentPackedBytes = 0
                geometryPoolBytesValue = max(geometryPoolBytesValue - packedBytes, 0)
            }
            let riggedCap = min(maxGeometryPoolBytes, maxRiggedGeometryPoolBytes)
            if existing.totalBytes > riggedCap {
                geometryLru[key] = nil
                geometryPoolBytesValue = max(geometryPoolBytesValue - existing.totalBytes, 0)
            } else {
                evictGeometryToBudgetLocked(riggedCap, protectKey: key)
            }
            return true
        }
        geometryLru[key] = nil
        geometryPoolBytesValue = max(geometryPoolBytesValue - existing.totalBytes, 0)
        return true
    }

    /// Release staging/scratch slabs and trim pooled
    /// entries under OS memory pressure.
    func trimMemory(aggressive: Bool) {
        textureStagingPool.clear()
        geometryScratchPool.clear()
        if aggressive {
            textureStreamer.clear()
            textureLock.lock()
            textureLru.removeAll()
            texturePoolBytesValue = 0
            textureLock.unlock()
            geometryLock.lock()
            geometryLru.removeAll()
            geometryPoolBytesValue = 0
            geometryLock.unlock()
        } else {
            textureLock.lock()
            // Drop extra top-down duplicates first before
            // evicting decoded RGBA pixels.
            for entry in textureLru.valuesInOrder {
                if let buf = entry.filamentTopDownLevel0 {
                    texturePoolBytesValue = max(texturePoolBytesValue - Int64(buf.count), 0)
                    entry.filamentTopDownLevel0 = nil
                }
            }
            evictTexturesToBudgetLocked(maxTexturePoolBytes / 2)
            textureLock.unlock()
            geometryLock.lock()
            evictGeometryToBudgetLocked(maxGeometryPoolBytes / 2)
            geometryLock.unlock()
        }
    }

    /// Clear all cached textures, geometry, packed
    /// buffers, streaming queues, and scratch pools (e.g.
    /// on disconnect).
    func clear() {
        textureStreamer.clear()
        textureStagingPool.clear()
        geometryScratchPool.clear()
        textureLock.lock()
        textureLru.removeAll()
        texturePoolBytesValue = 0
        textureLock.unlock()
        geometryLock.lock()
        geometryLru.removeAll()
        geometryPoolBytesValue = 0
        geometryLock.unlock()
    }

    /// Shut down background streaming worker threads
    /// cleanly.
    func shutdown() {
        textureStreamer.shutdown()
        clear()
    }

    func stats() -> MacSharedRenderPoolStats {
        textureLock.lock()
        let texEntries = textureLru.count
        let texBytes = texturePoolBytesValue
        let texHits = textureHitsValue
        let texMisses = textureMissesValue
        textureLock.unlock()
        geometryLock.lock()
        let geomEntries = geometryLru.count
        let geomBytes = geometryPoolBytesValue
        let geomHits = geometryHitsValue
        let geomMisses = geometryMissesValue
        let pHits = packedHitsValue
        geometryLock.unlock()
        let streamStats = textureStreamer.stats()
        return MacSharedRenderPoolStats(
            textureEntries: texEntries,
            texturePoolBytes: texBytes,
            textureBudgetBytes: maxTexturePoolBytes,
            textureHits: texHits,
            textureMisses: texMisses,
            geometryEntries: geomEntries,
            geometryPoolBytes: geomBytes,
            geometryBudgetBytes: maxGeometryPoolBytes,
            geometryHits: geomHits,
            geometryMisses: geomMisses,
            packedHits: pHits,
            streamingQueued: streamStats.queuedCount,
            streamingActive: streamStats.activeCount,
            readyForGpuCount: streamStats.readyForGpuCount,
            readyForGpuBytes: streamStats.readyForGpuBytes,
            asyncStreamsCompleted: streamStats.asyncStreamsCompleted,
            asyncPrefetchesCompleted: streamStats.asyncPrefetchesCompleted,
            failedStreams: streamStats.failedStreams
        )
    }

    private func evictTexturesToBudgetLocked(_ targetBytes: Int64, protectKey: UUID? = nil) {
        guard texturePoolBytesValue > targetBytes else { return }
        for key in textureLru.keysInOrder {
            if texturePoolBytesValue <= targetBytes { break }
            if key == protectKey { continue }
            if let victim = textureLru[key] {
                texturePoolBytesValue = max(texturePoolBytesValue - victim.totalBytes, 0)
                textureLru[key] = nil
            }
        }
    }

    private func evictGeometryToBudgetLocked(_ targetBytes: Int64, protectKey: MacSharedGeometryKey? = nil) {
        guard geometryPoolBytesValue > targetBytes else { return }
        for key in geometryLru.keysInOrder {
            if geometryPoolBytesValue <= targetBytes { break }
            if key == protectKey { continue }
            if let victim = geometryLru[key] {
                geometryPoolBytesValue = max(geometryPoolBytesValue - victim.totalBytes, 0)
                geometryLru[key] = nil
            }
        }
    }

    static let minPoolBytes: Int64 = 1024
    static let defaultMaxTexturePoolBytes: Int64 = 128 * 1024 * 1024
    static let defaultMaxGeometryPoolBytes: Int64 = 96 * 1024 * 1024
    static let defaultMaxRiggedGeometryPoolBytes: Int64 = 24 * 1024 * 1024
    private static let textureObjectOverheadBytes: Int64 = 128

    static func estimateTextureBytes(_ data: MacTextureData) -> Int64 {
        textureObjectOverheadBytes + data.levels.reduce(0) { $0 + Int64($1.count) }
    }

    static func estimateGeometryBytes(_ faces: [MacMeshFace]) -> Int64 {
        var sum: Int64 = 64
        for f in faces {
            sum += 64
            sum += Int64(f.positions.count) * 4
            sum += Int64(f.normals.count) * 4
            sum += Int64(f.uvs.count) * 4
            sum += Int64(f.indices.count) * 4
            sum += Int64(f.skinJoints?.count ?? 0) * 4
            sum += Int64(f.skinWeights?.count ?? 0) * 4
        }
        return sum
    }
}


// MARK: - Per-face joint compaction + dynamic VB pair (mirror cycle 429, Android PR73 bc125f74)
//
// Core AvatarRig.compactFaceJoints/flattenCompactedPalette
// (+109, base-candidate — U-67 in flight, base untouched;
// this is the macOS shell copy until base lands it) and
// Geometry.nextDynamicVertexBuffer, translated: Data slabs
// instead of direct ByteBuffers, Metal upload instead of
// Filament setBufferAt. GLES compaction use (56 ES3 / 24
// ES2 caps) does not apply on macOS; the cap here is the
// 255-bone Filament limit.

struct MacCompactedRiggedFace {
    var face: MacMeshFace
    var activeJointIndices: [Int]
    var boneCount: Int { activeJointIndices.count }
}

/// Compact a face's weighted joints into a contiguous
/// 0..<N local palette. Nil if unrigged, maxBones <= 0,
/// skinJointCount <= 0, short joint/weight arrays, or the
/// face references more than maxBones distinct weighted
/// joints (that face stays CPU-skinned). Weights <= 1e-6
/// and out-of-range joints are ignored; a face with no
/// active joint compacts to palette [0].
func macCompactFaceJoints(
    _ face: MacMeshFace, skinJointCount: Int, maxBones: Int
) -> MacCompactedRiggedFace? {
    guard let joints = face.skinJoints,
          let weights = face.skinWeights,
          skinJointCount > 0, maxBones > 0,
          face.vertexCount > 0 else { return nil }
    let n = face.vertexCount
    guard joints.count >= n * 4, weights.count >= n * 4 else { return nil }
    var oldToNew = [Int](repeating: -1, count: skinJointCount)
    var active: [Int] = []
    for v in 0..<n {
        for k in 0..<4 {
            if weights[v * 4 + k] <= 1e-6 { continue }
            let orig = joints[v * 4 + k]
            if orig < 0 || orig >= skinJointCount { continue }
            if oldToNew[orig] < 0 {
                if active.count >= maxBones { return nil }
                oldToNew[orig] = active.count
                active.append(orig)
            }
        }
    }
    if active.isEmpty {
        oldToNew[0] = 0
        active = [0]
    }
    var remapped = [Int](repeating: 0, count: joints.count)
    for v in 0..<n {
        for k in 0..<4 {
            let i = v * 4 + k
            if weights[i] > 1e-6 {
                let orig = joints[i]
                remapped[i] = (orig >= 0 && orig < skinJointCount
                    && oldToNew[orig] >= 0) ? oldToNew[orig] : 0
            }
        }
    }
    var compacted = face
    compacted.skinJoints = remapped
    return MacCompactedRiggedFace(face: compacted, activeJointIndices: active)
}

/// Gather only the active joints from a full palette into a
/// contiguous column-major array (count * 16 floats),
/// reusing `out` when it is large enough.
func macFlattenCompactedPalette(
    fullPalette: [[Float]], activeJointIndices: [Int],
    out: [Float]? = nil
) -> [Float] {
    let needed = activeJointIndices.count * 16
    var dst = (out != nil && out!.count >= needed)
        ? out! : [Float](repeating: 0, count: needed)
    for (i, srcIdx) in activeJointIndices.enumerated()
    where srcIdx >= 0 && srcIdx < fullPalette.count {
        for j in 0..<16 { dst[i * 16 + j] = fullPalette[srcIdx][j] }
    }
    return dst
}

/// PR73 dynamic-VB churn elimination: two persistent slabs
/// alternated per update so an async Metal upload never
/// races the next frame's CPU write; steady state performs
/// zero allocations (slabs only grow, never shrink).
final class MacDynamicVertexBufferPair {
    private var slabs: [Data]? = nil
    private var nextIndex = 0
    func next(byteCount: Int) -> Data {
        if slabs == nil || slabs![0].count < byteCount {
            slabs = [Data(count: byteCount), Data(count: byteCount)]
            nextIndex = 0
        }
        let buf = slabs![nextIndex]
        nextIndex ^= 1
        return buf.prefix(byteCount)
    }
    func release() { slabs = nil }
}

enum MacJointCompaction429TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        // 2 verts in a 90-joint Bento rig, joints 80/5 weighted.
        var face = MacMeshFace(
            faceIndex: 0,
            positions: [0, 0, 0, 1, 0, 0],
            normals: [0, 0, 1, 0, 0, 1],
            uvs: [0, 0, 1, 0], indices: [0, 1, 0])
        face.skinJoints = [80, 5, 0, 0, 5, 80, 99, 0]
        face.skinWeights = [0.5, 0.5, 0, 0, 0.25, 0.75, 0, 0]
        let c = macCompactFaceJoints(face, skinJointCount: 90, maxBones: 255)
        check("compact-active", c?.activeJointIndices == [80, 5])
        check("compact-remap", c?.face.skinJoints == [0, 1, 0, 0, 1, 0, 0, 0])
        check("compact-over-cap-nil",
            macCompactFaceJoints(face, skinJointCount: 90, maxBones: 1) == nil)
        check("compact-zero-cap-nil",
            macCompactFaceJoints(face, skinJointCount: 90, maxBones: 0) == nil)
        var unrigged = face; unrigged.skinJoints = nil
        check("compact-unrigged-nil",
            macCompactFaceJoints(unrigged, skinJointCount: 90, maxBones: 255) == nil)
        let palette = (0..<90).map { [Float](repeating: Float($0), count: 16) }
        let flat = macFlattenCompactedPalette(
            fullPalette: palette, activeJointIndices: [80, 5])
        check("flatten", flat.count == 32 && flat[0] == 80 && flat[16] == 5)
        let pair = MacDynamicVertexBufferPair()
        check("vb-alternates-size",
            pair.next(byteCount: 28).count == 28
            && pair.next(byteCount: 28).count == 28
            && pair.next(byteCount: 56).count == 56)
        return failures
    }
}

import CryptoKit
import Foundation
import Observation

// MARK: - Background asset cache (mirror cycle 120)
//
// Swift mirror of the trunk's `BackgroundAssetCacheEngine`
// (core/cache/BackgroundAssetCache.kt at Android trunk
// `6bb511b5`): background write-behind, disk-space
// auto-purge sweeps, avatar-asset prefetching, and the
// glTF conversion disk cache.
//
// DIVERGENCES (recorded, not resolved — D-UPL-* in
// `docs/ASSET-UPLOAD-MACOS.md`):
// - D-UPL-14 Kotlin coroutines become Dispatch queues: a
//   serial writer queue (the writer job), a
//   `DispatchSourceTimer` monitor (the 45 s sweep loop),
//   and a second timer for the avatar prefetcher (the
//   1500 ms poll). `suspend` functions become
//   synchronous-with-callback or plain synchronous calls
//   on the engine queue; `flushPendingWrites` polls the
//   pending map on the calling thread with the trunk's
//   5 ms interval.
// - D-UPL-15 the write queue is a bounded array (cap 128,
//   the trunk's `MAX_PENDING_WRITE_QUEUE`): when it is
//   full `enqueueWrite` returns false and the caller falls
//   back to a synchronous write — the trunk's channel
//   `SUSPEND`s, which has no Dispatch equivalent without
//   blocking the caller.
// - The engine reads the scene through the shared
//   `MacPredictiveScene` protocol (see
//   `MacPredictiveTexturePreloader.swift`): the macOS
//   shell has no `SceneStore` / `SimObject` yet, so the
//   scene surface is the same minimal protocol the
//   preloader uses, and the live binding is O-UPL-3.
// - `AvatarPrefetchHooks.peekMaterial` returns the
//   lightweight `MacGltfMaterialLite` (the PBR channel
//   texture map) instead of the full `GltfMaterial` —
//   the prefetcher only reads `textures.values`.

/// Live telemetry emitted by the engine for diagnostics
/// and Settings UI (trunk `BackgroundCacheTelemetry`,
/// unchanged).
public struct MacBackgroundCacheTelemetry: Equatable {
    public var running: Bool = false
    public var pendingWrites: Int = 0
    public var completedWrites: Int64 = 0
    public var bytesWrittenInBackground: Int64 = 0
    public var avatarAssetsPrefetched: Int64 = 0
    public var gltfAssetsCached: Int64 = 0
    public var lastSweepMs: Int64 = 0
    public var lastPurge: MacAutoPurgeSummary = MacAutoPurgeSummary()
}

/// Hooks allowing the engine to proactively warm avatar
/// meshes, glTF PBR materials, textures, sculpts, and
/// animations in the background (trunk
/// `AvatarPrefetchHooks`, unchanged).
public struct MacAvatarPrefetchHooks {
    public var requestMesh: (UUID) -> Void = { _ in }
    public var requestMaterial: (UUID) -> Void = { _ in }
    public var peekMaterial: (UUID) -> MacGltfMaterialLite? = { _ in nil }
    public var requestTexture: (UUID) -> Void = { _ in }
    /// Prefer a lower-resolution texture mipmap for an
    /// off-screen avatar texture (cycle 136, Android
    /// `a3349b9a` — `ViewerHost` routes the avatar
    /// prefetch `requestTexture` through
    /// `textures.requestMip(it,
    /// TextureFetcher.AVATAR_PRELOAD_MIP_DIM)` = 128 px,
    /// so off-screen avatars warm raw J2K + a lightweight
    /// 128 px preview instead of decoding full 512 px
    /// RGBA8 bitmaps into heap). Nil until the session /
    /// world-view wiring binds it to the progressive
    /// store's `requestMip` — nil means `warmTexture`
    /// falls back to `requestTexture` (full), never
    /// silently drops the request.
    public var requestTextureMip: ((UUID, Int) -> Void)? = nil
    public var requestSculpt: (UUID) -> Void = { _ in }
    public var requestAnim: (UUID) -> Void = { _ in }

    public init(
        requestMesh: @escaping (UUID) -> Void = { _ in },
        requestMaterial: @escaping (UUID) -> Void = { _ in },
        peekMaterial: @escaping (UUID) -> MacGltfMaterialLite? = { _ in nil },
        requestTexture: @escaping (UUID) -> Void = { _ in },
        requestTextureMip: ((UUID, Int) -> Void)? = nil,
        requestSculpt: @escaping (UUID) -> Void = { _ in },
        requestAnim: @escaping (UUID) -> Void = { _ in }
    ) {
        self.requestMesh = requestMesh
        self.requestMaterial = requestMaterial
        self.peekMaterial = peekMaterial
        self.requestTexture = requestTexture
        self.requestTextureMip = requestTextureMip
        self.requestSculpt = requestSculpt
        self.requestAnim = requestAnim
    }
}

/// Background caching, disk-space auto-purging, and
/// avatar-asset warming engine for glTF PBR assets, rigged
/// meshes, animations, textures, and general assets (trunk
/// `BackgroundAssetCacheEngine`, translated to Dispatch —
/// see D-UPL-14).
@Observable
public final class MacBackgroundAssetCacheEngine {
    public static let defaultSweepIntervalMs: Int64 = 45_000
    public static let defaultPrefetchPollMs: Int64 = 1_500
    public static let defaultWritePurgeThresholdBytes: Int64 = 8 * 1024 * 1024
    public static let maxPendingWriteQueue: Int = 128
    public static let defaultPrefetchMaxAvatars: Int = 24

    /// The 11 baked slots the prefetcher warms (trunk
    /// `BAKED_SLOTS_TO_PREFETCH`, unchanged).
    public static let bakedSlotsToPrefetch: [Int] = [
        MacAvatarTextureSlots.headBaked,
        MacAvatarTextureSlots.upperBaked,
        MacAvatarTextureSlots.lowerBaked,
        MacAvatarTextureSlots.eyesBaked,
        MacAvatarTextureSlots.hairBaked,
        MacAvatarTextureSlots.skirtBaked,
        MacAvatarTextureSlots.leftArmBaked,
        MacAvatarTextureSlots.leftLegBaked,
        MacAvatarTextureSlots.aux1Baked,
        MacAvatarTextureSlots.aux2Baked,
        MacAvatarTextureSlots.aux3Baked,
    ]

    /// Compute a deterministic SHA-256 hex cache key for
    /// local glTF / Collada inputs and options (trunk
    /// `contentHashKey`, unchanged): the salt bytes, then
    /// one zero byte, then the payload.
    public static func contentHashKey(payload: Data, salt: String = "") -> String {
        var input = Data()
        if !salt.isEmpty {
            input.append(Data(salt.utf8))
            input.append(0)
        }
        input.append(payload)
        let digest = SHA256.hash(data: input)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public private(set) var telemetry = MacBackgroundCacheTelemetry()

    @ObservationIgnored private let cacheManager: MacAssetCacheManager
    @ObservationIgnored private let sweepIntervalMs: Int64
    @ObservationIgnored private let writePurgeThresholdBytes: Int64
    @ObservationIgnored private let onOverviewChanged: ((MacCacheOverview) -> Void)?

    @ObservationIgnored private let queue = DispatchQueue(label: "linkpoint.background-asset-cache")
    @ObservationIgnored private var pendingWrites: [String: Data] = [:]
    @ObservationIgnored private var writeQueue: [(bucket: MacCacheBucket, cache: MacDiskCache, key: String, data: Data, timestampMs: Int64)] = []
    @ObservationIgnored private var bytesSinceLastSweep: Int64 = 0
    @ObservationIgnored private var completedWrites: Int64 = 0
    @ObservationIgnored private var bytesWrittenTotal: Int64 = 0
    @ObservationIgnored private var avatarPrefetchedTotal: Int64 = 0
    @ObservationIgnored private var gltfCachedTotal: Int64 = 0

    @ObservationIgnored private var writerRunning = false
    @ObservationIgnored private var monitorTimer: DispatchSourceTimer?
    @ObservationIgnored private var prefetchTimer: DispatchSourceTimer?
    @ObservationIgnored private var sweepSignalled = false

    public init(
        cacheManager: MacAssetCacheManager,
        sweepIntervalMs: Int64 = defaultSweepIntervalMs,
        writePurgeThresholdBytes: Int64 = defaultWritePurgeThresholdBytes,
        onOverviewChanged: ((MacCacheOverview) -> Void)? = nil
    ) {
        self.cacheManager = cacheManager
        self.sweepIntervalMs = sweepIntervalMs
        self.writePurgeThresholdBytes = writePurgeThresholdBytes
        self.onOverviewChanged = onOverviewChanged
    }

    /// Attach non-blocking write-behind hooks to every
    /// managed `MacDiskCache` and start the background
    /// writer and periodic disk-space auto-purge monitor
    /// (trunk `start`, unchanged — idempotent).
    public func start() {
        queue.async {
            guard !self.writerRunning else { return }
            self.writerRunning = true
            self.attachCacheHooks()
            self.scheduleMonitor(initialSweep: true)
            self.publishTelemetryLocked()
        }
    }

    /// Start a low-priority background loop watching the
    /// scene provider for avatar/attachment arrivals and
    /// warming own avatar + nearby avatars' meshes, glTF
    /// materials, textures, and animations (trunk
    /// `startAvatarPrefetcher`, unchanged): a poll every
    /// `pollIntervalMs` that runs a pass only when the
    /// scene version moved.
    public func startAvatarPrefetcher(
        sceneProvider: @escaping () -> (any MacPredictiveScene)?,
        selfIdProvider: @escaping () -> UUID?,
        hooks: MacAvatarPrefetchHooks,
        pollIntervalMs: Int64 = defaultPrefetchPollMs
    ) {
        queue.async {
            self.prefetchTimer?.cancel()
            self.prefetchTimer = nil
            var lastVersion: Int64 = -1
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(Int(pollIntervalMs)))
            timer.setEventHandler {
                guard let scene = sceneProvider() else { return }
                // Cycle 443 (PR66): prefetch polls structural
                // version only — motion alone warms nothing new.
                let version = scene.structuralVersion
                guard version != lastVersion else { return }
                lastVersion = version
                _ = self.prefetchAvatarAssets(scene: scene, selfId: selfIdProvider(), hooks: hooks)
            }
            timer.resume()
            self.prefetchTimer = timer
        }
    }

    /// Proactively request assets for own avatar first and
    /// nearby avatars next (trunk `prefetchAvatarAssets`,
    /// unchanged). Returns the number of distinct asset
    /// requests issued during this pass.
    @discardableResult
    public func prefetchAvatarAssets(
        scene: any MacPredictiveScene,
        selfId: UUID?,
        hooks: MacAvatarPrefetchHooks,
        maxAvatars: Int = defaultPrefetchMaxAvatars
    ) -> Int {
        // Walk the live scene without allocating a
        // snapshot list copy (cycle 136, Android
        // `a3349b9a` — `SceneStore.forEachObject`; the
        // same class of allocation behind Joe's OOM bug
        // report in that commit, and this poll runs
        // every 1.5 s). The empty-scene case is covered
        // by the `avatars.isEmpty` guard below, so no
        // snapshot is needed to test for it.
        var avatars: [MacSceneObject] = []
        var bodyAttachments: [Int64: [MacSceneObject]] = [:]
        scene.forEachObject { object in
            if object.isAvatar {
                avatars.append(object)
            } else {
                guard let root = scene.attachmentRoot(for: object) else { return }
                guard !root.attachmentPointIsHud else { return }
                guard let owner = root.parentId.flatMap({ scene.object(localId: $0) }),
                      owner.isAvatar else { return }
                bodyAttachments[owner.localId, default: []].append(object)
            }
        }
        guard !avatars.isEmpty else { return 0 }

        let selfObj = selfId.flatMap { id in avatars.first { $0.fullId == id } }
        let anchorPos = selfObj.flatMap { scene.worldTransform(for: $0) } ?? MacVec3.zero

        // Own avatar always goes first; nearby avatars
        // sorted closest-first.
        let prioritized = avatars.sorted {
            let selfA = selfId != nil && $0.fullId == selfId
            let selfB = selfId != nil && $1.fullId == selfId
            if selfA != selfB { return selfA }
            let pa = scene.worldTransform(for: $0) ?? MacVec3.zero
            let pb = scene.worldTransform(for: $1) ?? MacVec3.zero
            return pa.distanceSquared(to: anchorPos) < pb.distanceSquared(to: anchorPos)
        }.prefix(maxAvatars)

        var seenMeshes = Set<UUID>()
        var seenMaterials = Set<UUID>()
        var seenTextures = Set<UUID>()
        var seenSculpts = Set<UUID>()
        var seenAnims = Set<UUID>()

        func warmTexture(_ id: UUID?) {
            guard let id,
                  id != MacAvatarTextureSlots.nullId,
                  id != MacAvatarTextureSlots.blankId,
                  id != MacAvatarTextureSlots.imgInvisible,
                  id != MacAvatarTextureSlots.imgDefaultAvatar else { return }
            if seenTextures.insert(id).inserted {
                // Off-screen avatar textures warm as a
                // 128 px preview mip when the session
                // wiring bound `requestTextureMip`
                // (cycle 136, Android `a3349b9a` —
                // `AVATAR_PRELOAD_MIP_DIM` = 128, the
                // same constant the preloader already
                // uses for near avatars in
                // `selectTargetMipDimension`); without
                // that binding, fall back to the full
                // request — never drop the warm.
                if let requestMip = hooks.requestTextureMip {
                    requestMip(id, MacProgressiveTextureStore.avatarPreloadMipDim)
                } else {
                    hooks.requestTexture(id)
                }
            }
        }

        for avatar in prioritized {
            let appearance = scene.avatarAppearance(for: avatar.fullId)

            // 1. Classic & BoM baked texture slots.
            for slot in Self.bakedSlotsToPrefetch {
                let baked = MacAvatarTextureResolver.bakedTextureFor(
                    slot, appearance: appearance, objectTextures: avatar.textureEntry)
                warmTexture(baked)
            }

            // 2. Active `.anim` tracks driving this avatar.
            if let appearance {
                for animId in appearance.animations where animId != MacAvatarTextureSlots.nullId {
                    if seenAnims.insert(animId).inserted {
                        hooks.requestAnim(animId)
                    }
                }
            }

            // 3. Body attachments: rigged meshes, sculpts,
            // glTF PBR materials, and face/PBR textures.
            for attachment in bodyAttachments[avatar.localId] ?? [] {
                if let sculptId = attachment.sculptAssetId,
                   sculptId != MacAvatarTextureSlots.nullId {
                    if attachment.sculptIsMesh {
                        if seenMeshes.insert(sculptId).inserted { hooks.requestMesh(sculptId) }
                    } else {
                        if seenSculpts.insert(sculptId).inserted { hooks.requestSculpt(sculptId) }
                    }
                }

                for matId in attachment.materialIds {
                    guard matId != MacAvatarTextureSlots.nullId else { continue }
                    if seenMaterials.insert(matId).inserted {
                        hooks.requestMaterial(matId)
                    }
                    if let mat = hooks.peekMaterial(matId) {
                        for texId in mat.textures.values {
                            warmTexture(texId)
                        }
                    }
                }

                if let te = attachment.textureEntry {
                    var rawIds = Set<UUID>()
                    if te.defaultHasTexture { rawIds.insert(te.defaultTextureId) }
                    for faceId in te.faceTextures.values {
                        rawIds.insert(faceId)
                    }
                    for rawId in rawIds {
                        let resolved = MacAvatarTextureResolver.resolveTexture(
                            rawId, appearance: appearance, objectTextures: avatar.textureEntry)
                        if !resolved.isInvisible {
                            warmTexture(resolved.textureId)
                        }
                    }
                }
            }
        }

        let totalRequested = seenMeshes.count + seenMaterials.count + seenTextures.count
            + seenSculpts.count + seenAnims.count
        if totalRequested > 0 {
            queue.async {
                self.avatarPrefetchedTotal += Int64(totalRequested)
                self.publishTelemetryLocked()
            }
        }
        return totalRequested
    }

    /// Store a converted or downloaded glTF/GLB binary
    /// asset in the `gltfAssets` bucket using non-blocking
    /// background persistence (trunk `cacheGltfAsset`,
    /// unchanged). Empty payloads are ignored.
    public func cacheGltfAsset(assetKey: String, payloadBytes: Data) {
        guard !payloadBytes.isEmpty else { return }
        cacheManager.gltfAssets.put("gltf_asset_\(assetKey)", data: payloadBytes)
    }

    /// Retrieve a previously cached glTF/GLB binary asset
    /// from memory write-behind or disk (trunk
    /// `getCachedGltfAsset`, unchanged).
    public func getCachedGltfAsset(assetKey: String) -> Data? {
        cacheManager.gltfAssets.get("gltf_asset_\(assetKey)")
    }

    /// Trigger an immediate background disk-space /
    /// high-water purge sweep (trunk `runMaintenanceNow`,
    /// unchanged — `forceSweep` defaults true).
    public func runMaintenanceNow(forceSweep: Bool = true) -> MacAutoPurgeSummary {
        runSweepInternal(force: forceSweep)
    }

    /// Wait until all currently queued background writes
    /// have finished flushing to disk (trunk
    /// `flushPendingWrites`, unchanged — polls every 5 ms).
    public func flushPendingWrites() {
        while true {
            var pending = false
            queue.sync { pending = !self.pendingWrites.isEmpty || !self.writeQueue.isEmpty }
            guard pending else { return }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// Detach hooks and cancel background work cleanly
    /// (trunk `stop`, unchanged).
    public func stop() {
        queue.async {
            self.detachCacheHooks()
            self.prefetchTimer?.cancel()
            self.prefetchTimer = nil
            self.monitorTimer?.cancel()
            self.monitorTimer = nil
            self.writerRunning = false
            self.pendingWrites.removeAll()
            self.writeQueue.removeAll()
            // c639: tracked write lands on main (was written
            // on the engine queue, bypassing the publish hop).
            let snapshot = MacBackgroundCacheTelemetry(
                running: false, pendingWrites: 0,
                completedWrites: self.completedWrites,
                bytesWrittenInBackground: self.bytesWrittenTotal,
                avatarAssetsPrefetched: self.avatarPrefetchedTotal,
                gltfAssetsCached: self.gltfCachedTotal,
                lastSweepMs: self.telemetry.lastSweepMs,
                lastPurge: self.telemetry.lastPurge)
            DispatchQueue.main.async {
                if self.telemetry != snapshot {
                    self.telemetry = snapshot
                }
            }
        }
    }

    // MARK: - Private

    private func attachCacheHooks() {
        for (bucket, cache) in cacheManager.allDiskCaches() {
            cache.pendingReader = { [weak self] key in
                self?.pendingWrite(bucket: bucket, key: key)
            }
            cache.backgroundWriter = { [weak self] key, data, timestampMs in
                self?.enqueueWrite(bucket: bucket, cache: cache, key: key, data: data, timestampMs: timestampMs) ?? false
            }
        }
    }

    private func detachCacheHooks() {
        for (_, cache) in cacheManager.allDiskCaches() {
            cache.pendingReader = nil
            cache.backgroundWriter = nil
        }
    }

    private func pendingWrite(bucket: MacCacheBucket, key: String) -> Data? {
        queue.sync { pendingWrites["\(bucket.rawValue):\(key)"] }
    }

    private func enqueueWrite(
        bucket: MacCacheBucket,
        cache: MacDiskCache,
        key: String,
        data: Data,
        timestampMs: Int64
    ) -> Bool {
        guard writerRunning else { return false }
        let limit = cache.maxBytes()
        guard limit > 0, Int64(data.count) <= limit else { return false }
        var accepted = false
        queue.sync {
            guard self.writeQueue.count < Self.maxPendingWriteQueue else { return }
            let copy = Data(data)
            self.pendingWrites["\(bucket.rawValue):\(key)"] = copy
            self.writeQueue.append((bucket: bucket, cache: cache, key: key, data: copy, timestampMs: timestampMs))
            accepted = true
            self.publishTelemetryLocked()
            self.drainWriteQueueLocked()
        }
        if !accepted {
            queue.sync { self.pendingWrites.removeValue(forKey: "\(bucket.rawValue):\(key)") }
        }
        return accepted
    }

    private func drainWriteQueueLocked() {
        // Runs on the engine queue: take one request at a
        // time, write it synchronously, then continue.
        // (The trunk's writer coroutine loops over the
        // channel; the Dispatch equivalent is this
        // self-pumping drain.)
        while !writeQueue.isEmpty {
            let req = writeQueue.removeFirst()
            req.cache.putImmediate(req.key, data: req.data, timestampMs: req.timestampMs)
            completedWrites += 1
            bytesWrittenTotal += Int64(req.data.count)
            if req.bucket == .gltfAssets {
                gltfCachedTotal += 1
            }
            if bytesSinceLastSweep + Int64(req.data.count) >= writePurgeThresholdBytes {
                bytesSinceLastSweep = 0
                sweepSignalled = true
                scheduleMonitor(initialSweep: false)
            } else {
                bytesSinceLastSweep += Int64(req.data.count)
            }
            pendingWrites.removeValue(forKey: "\(req.bucket.rawValue):\(req.key)")
            publishTelemetryLocked()
        }
    }

    private func scheduleMonitor(initialSweep: Bool) {
        monitorTimer?.cancel()
        monitorTimer = nil
        if initialSweep {
            _ = runSweepInternal(force: false)
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .milliseconds(Int(sweepIntervalMs)),
                       repeating: .milliseconds(Int(sweepIntervalMs)))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let force = self.sweepSignalled
            self.sweepSignalled = false
            _ = self.runSweepInternal(force: force)
        }
        timer.resume()
        monitorTimer = timer
    }

    private func runSweepInternal(force: Bool) -> MacAutoPurgeSummary {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let summary = cacheManager.autoPurgeIfNeeded(nowMs: now, forceSweep: force)
        queue.async {
            var telemetry = self.telemetry
            telemetry.pendingWrites = self.pendingWrites.count
            telemetry.completedWrites = self.completedWrites
            telemetry.bytesWrittenInBackground = self.bytesWrittenTotal
            telemetry.avatarAssetsPrefetched = self.avatarPrefetchedTotal
            telemetry.gltfAssetsCached = self.gltfCachedTotal
            telemetry.lastSweepMs = now
            if summary.filesRemoved > 0 || summary.diskPressureActive != telemetry.lastPurge.diskPressureActive {
                telemetry.lastPurge = summary
            }
            // c639: tracked write lands on main (see stop()).
            DispatchQueue.main.async {
                if self.telemetry != telemetry {
                    self.telemetry = telemetry
                }
            }
            self.onOverviewChanged?(self.cacheManager.overview())
        }
        return summary
    }

    private func publishTelemetryLocked() {
        // Called on the engine queue; hops to the main
        // queue for the tracked write (c639: suppressed
        // when equal).
        let snapshot = MacBackgroundCacheTelemetry(
            running: writerRunning,
            pendingWrites: pendingWrites.count,
            completedWrites: completedWrites,
            bytesWrittenInBackground: bytesWrittenTotal,
            avatarAssetsPrefetched: avatarPrefetchedTotal,
            gltfAssetsCached: gltfCachedTotal,
            lastSweepMs: telemetry.lastSweepMs,
            lastPurge: telemetry.lastPurge)
        DispatchQueue.main.async {
            if self.telemetry != snapshot {
                self.telemetry = snapshot
            }
        }
    }
}

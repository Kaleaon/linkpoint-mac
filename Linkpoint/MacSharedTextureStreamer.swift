import Foundation

// MARK: - Shared texture streamer (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `SharedTextureStreamer`
// (`viewer/world/shared/SharedTextureStreamer.kt` at
// Android trunk `c6c98df0`, 459 lines) — the coordinator
// for asynchronous background texture decoding,
// off-thread pixel buffer preparation, and
// priority-based pre-fetching for
// `MacSharedRenderResourcePool`. Same ordering, same
// state machine, same counters, translated to macOS
// parameters:
//
// - The trunk's single-thread `ExecutorService` becomes
//   a serial `DispatchQueue` ("linkpoint.shared-tex-stream");
//   `submitOffThread` runs the task inline when the
//   worker is shut down, exactly like the trunk.
// - The trunk's `ConcurrentHashMap` tracks and
//   `AtomicLong` counters become one `NSLock`-guarded
//   dictionary / counters. The two
//   `PriorityTextureLoadQueue`s are self-locking.
// - `ByteBuffer` top-down slabs become `Data`: the row
//   flip (bottom-up decoded RGBA8 -> top-row-first for
//   Filament) is the same loop, on bytes.
// - The fetcher is a protocol seam, `MacTextureFetcher`
//   (the trunk's `TextureFetcher` public surface:
//   `peek` / `peekMip` / `hasAny` / `release` /
//   `releaseMip` / `observeMipAsync` /
//   `observeFullAsync` / `maxDimension`). No fetcher
//   exists on macOS yet — no J2K decoder, no GetTexture
//   capability client — so the streamer coordinates
//   against the protocol and the binding is pending
//   (O185-2). Nothing here opens a socket or decodes.
// - The pool owns the streamer and the streamer holds
//   the pool weakly (no session-long retain cycle).
// - Apple proof pending — no Xcode compile on this VM.

/// Lifecycle state of a texture managed by
/// `MacSharedTextureStreamer` (trunk
/// `TextureStreamState`).
enum MacTextureStreamState {
    case queued
    case streaming
    case pooledPreview
    case pooledFull
    case failed
}

/// The fetcher constants (trunk
/// `TextureFetcher.Companion`).
enum MacTextureFetcherLimits {
    static let minPreloadMipDim = 32
    static let defaultPreloadMipDim = 64
    static let avatarPreloadMipDim = 128
}

/// The texture-fetching seam the streamer coordinates
/// against (trunk `TextureFetcher` public surface). The
/// real implementation — GetTexture capability fetch +
/// JPEG 2000 decode, two-tier progressive
/// (`requestMip`/`peekMip` preview, `request`/`peek`
/// full-res, zero duplicate HTTP fetches) — does not
/// exist on macOS yet (O185-2).
protocol MacTextureFetcher: AnyObject {
    var maxDimension: Int { get }
    func peek(_ id: UUID) -> MacTextureData?
    func peekMip(_ id: UUID) -> MacTextureData?
    func hasAny(_ id: UUID) -> Bool
    func release(_ id: UUID)
    func releaseMip(_ id: UUID)
    /// Start (or join) an async preview-mip decode;
    /// returns false when the request could not start.
    /// `onReady` fires on the fetcher's completion path.
    @discardableResult
    func observeMipAsync(
        id: UUID,
        targetMaxDimension: Int,
        onReady: @escaping (MacTextureData) -> Void,
        onFailed: @escaping (Error) -> Void
    ) -> Bool
    /// Start (or join) an async full-res decode; returns
    /// false when the request could not start.
    @discardableResult
    func observeFullAsync(
        id: UUID,
        targetMaxDimension: Int,
        highPriority: Bool,
        onReady: @escaping (MacTextureData) -> Void,
        onFailed: @escaping (Error) -> Void
    ) -> Bool
}

/// Snapshot of async streaming & priority pre-fetch
/// activity across the shared texture pool (trunk
/// `SharedTextureStreamerStats`).
struct MacSharedTextureStreamerStats: Equatable {
    var queuedCount: Int
    var activeCount: Int
    var readyForGpuCount: Int
    var readyForGpuBytes: Int64
    var asyncStreamsCompleted: Int64
    var asyncPrefetchesCompleted: Int64
    var failedStreams: Int64
}

/// Coordinates asynchronous background texture decoding,
/// off-thread pixel buffer preparation, and priority-based
/// pre-fetching for `MacSharedRenderResourcePool`.
///
/// Strictly orders visible viewport textures
/// (`tierSelfAvatar` -> `tierOtherAvatarOrHud` ->
/// `tierWorldNear` -> `tierWorldDistant`) ahead of
/// outer-frustum predictive pre-fetches
/// (`tierPreviewMip`), and stages decoded entries into
/// a priority ready-for-GPU queue so the Metal world view
/// uploads visible textures into GPU memory before
/// drawing.
final class MacSharedTextureStreamer {
    private final class StreamTrack {
        let id: UUID
        var priorityTier: Int
        var distanceSq: Float
        var targetMaxDimension: Int
        var highPriority: Bool
        var prepareTopDownSlab: Bool
        var isPrefetchOnly: Bool
        var status: MacTextureStreamState
        var activeDispatchedDim: Int = 0

        init(
            id: UUID,
            priorityTier: Int,
            distanceSq: Float,
            targetMaxDimension: Int,
            highPriority: Bool,
            prepareTopDownSlab: Bool,
            isPrefetchOnly: Bool,
            status: MacTextureStreamState
        ) {
            self.id = id
            self.priorityTier = priorityTier
            self.distanceSq = distanceSq
            self.targetMaxDimension = targetMaxDimension
            self.highPriority = highPriority
            self.prepareTopDownSlab = prepareTopDownSlab
            self.isPrefetchOnly = isPrefetchOnly
            self.status = status
        }
    }

    private weak var pool: MacSharedRenderResourcePool?
    private let worker = DispatchQueue(label: "linkpoint.shared-tex-stream", qos: .utility)
    private let lock = NSLock()
    private var closed = false

    private let pendingQueue = MacPriorityTextureLoadQueue()
    private let readyForGpuQueue = MacPriorityTextureLoadQueue()
    // Cycle 442 (PR60): byte accounting for decoded
    // textures waiting unread in the ready-for-GPU queue.
    private let readyBytesLock = NSLock()
    private var readyEntryBytes: [UUID: Int64] = [:]
    private var readyForGpuBytesValue: Int64 = 0
    /// Cap on unread ready-for-GPU decoded bytes
    /// (PR60 `maxReadyForGpuBytes`, default 32 MiB).
    var maxReadyForGpuBytes: Int64 = MacSharedTextureStreamer.defaultMaxReadyForGpuBytes

    /// Current bytes waiting in the ready-for-GPU queue.
    var readyForGpuBytes: Int64 {
        readyBytesLock.lock(); defer { readyBytesLock.unlock() }
        return readyForGpuBytesValue
    }
    private var tracks: [UUID: StreamTrack] = [:]
    private var activeIds: Set<UUID> = []

    private var completedStreams: Int64 = 0
    private var completedPrefetches: Int64 = 0
    private var failedCount: Int64 = 0

    /// Called on the worker queue whenever a texture lands
    /// in the pool. Set once at session setup; the trunk
    /// marks it `@Volatile` for the same late-binding
    /// reason.
    var onTexturePooled: ((UUID, MacSharedTextureEntry) -> Void)?

    init(pool: MacSharedRenderResourcePool) {
        self.pool = pool
    }

    func streamState(_ id: UUID) -> MacTextureStreamState? {
        lock.lock(); defer { lock.unlock() }
        return tracks[id]?.status
    }

    /// Request a texture stream for a visible (or
    /// soon-to-be-drawn) object.
    ///
    /// Returns an already-pooled `MacSharedTextureEntry`
    /// immediately if present (which may be a
    /// lower-resolution preview mip while a
    /// higher-resolution decode continues asynchronously).
    @discardableResult
    func requestStreamAsync(
        fetcher: MacTextureFetcher,
        id: UUID,
        priorityTier: Int,
        distanceSq: Float,
        targetMaxDimension: Int? = nil,
        highPriority: Bool? = nil,
        prepareTopDownSlab: Bool = false,
        enqueueGpuUploadIfPooled: Bool = false
    ) -> MacSharedTextureEntry? {
        guard let pool else { return nil }
        let safeTarget = (targetMaxDimension ?? fetcher.maxDimension)
            .clamped(to: min(MacTextureFetcherLimits.minPreloadMipDim, fetcher.maxDimension)...max(fetcher.maxDimension, 1))
        let safeDistSq: Float = distanceSq.isFinite && distanceSq >= 0 ? distanceSq : 0
        let high = highPriority ?? (priorityTier <= MacPriorityTextureLoadQueue.tierOtherAvatarOrHud)
        var currentPooled = pool.peekTexture(id)
        if let pooled = currentPooled, !pooled.data.isPreviewMip && pooled.data.targetMaxDimension >= safeTarget {
            if prepareTopDownSlab && pooled.filamentTopDownLevel0 == nil {
                scheduleTopDownPreparation(id, data: pooled.data)
            }
            if enqueueGpuUploadIfPooled {
                enqueueReadyForGpuBounded(id: id, priorityTier: priorityTier, distanceSq: safeDistSq, targetMaxDimension: pooled.data.targetMaxDimension, highPriority: high, entryBytes: pooled.totalBytes)
            }
            setTrackStatus(id, .pooledFull)
            return pool.getTexture(id)
        }

        // Non-blocking check if the fetcher already finished
        // decoding in memory.
        if let alreadyFull = fetcher.peek(id), !alreadyFull.isPreviewMip && alreadyFull.targetMaxDimension >= safeTarget {
            let topDown = prepareTopDownSlab ? Self.createFilamentTopDownLevel0Data(alreadyFull) : nil
            let stored = pool.putTexture(id, data: alreadyFull, filamentTopDownLevel0: topDown)
            if pool.peekTexture(id)?.data == alreadyFull {
                fetcher.release(id)
            }
            setTrackStatus(id, .pooledFull)
            if enqueueGpuUploadIfPooled {
                enqueueReadyForGpuBounded(id: id, priorityTier: priorityTier, distanceSq: safeDistSq, targetMaxDimension: alreadyFull.targetMaxDimension, highPriority: high, entryBytes: stored.totalBytes)
            }
            lock.lock(); completedStreams += 1; lock.unlock()
            return stored
        }

        if currentPooled != nil && enqueueGpuUploadIfPooled {
            enqueueReadyForGpuBounded(id: id, priorityTier: priorityTier, distanceSq: safeDistSq, targetMaxDimension: currentPooled!.data.targetMaxDimension, highPriority: high, entryBytes: currentPooled!.totalBytes)
        } else if currentPooled == nil {
            if let mip = fetcher.peekMip(id) {
                let mipTopDown = prepareTopDownSlab ? Self.createFilamentTopDownLevel0Data(mip) : nil
                let storedMip = pool.putTexture(id, data: mip, filamentTopDownLevel0: mipTopDown)
                if pool.peekTexture(id)?.data == mip {
                    fetcher.releaseMip(id)
                }
                if enqueueGpuUploadIfPooled {
                    enqueueReadyForGpuBounded(id: id, priorityTier: priorityTier, distanceSq: safeDistSq, targetMaxDimension: mip.targetMaxDimension, highPriority: high, entryBytes: storedMip.totalBytes)
                }
                currentPooled = storedMip
            }
        }

        lock.lock()
        if let existingTrack = tracks[id] {
            if existingTrack.status == .failed {
                lock.unlock()
                return currentPooled
            }
            let upgradedNeed = safeTarget > existingTrack.targetMaxDimension ||
                priorityTier < existingTrack.priorityTier ||
                existingTrack.isPrefetchOnly
            existingTrack.priorityTier = min(existingTrack.priorityTier, priorityTier)
            existingTrack.distanceSq = min(existingTrack.distanceSq, safeDistSq)
            existingTrack.targetMaxDimension = max(existingTrack.targetMaxDimension, safeTarget)
            existingTrack.highPriority = existingTrack.highPriority || high
            existingTrack.prepareTopDownSlab = existingTrack.prepareTopDownSlab || prepareTopDownSlab
            existingTrack.isPrefetchOnly = false
            if !upgradedNeed && existingTrack.status == .streaming && existingTrack.activeDispatchedDim >= safeTarget {
                lock.unlock()
                return currentPooled
            }
            if existingTrack.status == .streaming && existingTrack.activeDispatchedDim >= existingTrack.targetMaxDimension {
                lock.unlock()
                return currentPooled
            }
            existingTrack.status = .queued
        } else {
            tracks[id] = StreamTrack(
                id: id,
                priorityTier: priorityTier,
                distanceSq: safeDistSq,
                targetMaxDimension: safeTarget,
                highPriority: high,
                prepareTopDownSlab: prepareTopDownSlab,
                isPrefetchOnly: false,
                status: currentPooled?.data.isPreviewMip == true ? .pooledPreview : .queued
            )
        }
        lock.unlock()
        pendingQueue.enqueue(id, priorityTier: priorityTier, distanceSq: safeDistSq, targetMaxDimension: safeTarget, highPriority: high)
        return currentPooled
    }

    /// Enqueue a lower-priority predictive mip pre-fetch
    /// for an object approaching the viewport. Returns
    /// `true` if newly queued (never duplicates
    /// active/pooled entries or preempts visible textures).
    @discardableResult
    func prefetchMipAsync(
        fetcher: MacTextureFetcher,
        id: UUID,
        targetMaxDimension: Int = MacTextureFetcherLimits.defaultPreloadMipDim,
        priorityScore: Float = 0,
        prepareTopDownSlab: Bool = false
    ) -> Bool {
        guard let pool else { return false }
        if pool.peekTexture(id) != nil { return false }
        lock.lock()
        if tracks[id] != nil {
            lock.unlock()
            return false
        }
        lock.unlock()
        if fetcher.hasAny(id) { return false }
        let safeTarget = targetMaxDimension
            .clamped(to: min(MacTextureFetcherLimits.minPreloadMipDim, fetcher.maxDimension)...max(fetcher.maxDimension, 1))
        let safeScore: Float = priorityScore.isFinite && priorityScore >= 0 ? priorityScore : 0
        lock.lock()
        tracks[id] = StreamTrack(
            id: id,
            priorityTier: MacPriorityTextureLoadQueue.tierPreviewMip,
            distanceSq: safeScore,
            targetMaxDimension: safeTarget,
            highPriority: false,
            prepareTopDownSlab: prepareTopDownSlab,
            isPrefetchOnly: true,
            status: .queued
        )
        lock.unlock()
        pendingQueue.enqueue(
            id: id,
            priorityTier: MacPriorityTextureLoadQueue.tierPreviewMip,
            distanceSq: safeScore,
            targetMaxDimension: safeTarget,
            highPriority: false
        )
        return true
    }

    /// Dispatch queued async texture decodes in strict
    /// priority order.
    ///
    /// Visible requirements (tier <=
    /// `tierWorldDistant`) always dispatch ahead of
    /// predictive pre-fetches; outer-frustum pre-fetches
    /// pause when `maxConcurrentPrefetchActive` streams
    /// are already in flight so viewport textures never
    /// contend with background preloads.
    @discardableResult
    func pumpAsyncStreams(
        fetcher: MacTextureFetcher,
        maxDispatches: Int = Self.defaultMaxDispatches,
        maxConcurrentPrefetchActive: Int = Self.defaultMaxConcurrentPrefetchActive,
        prepareTopDownSlab: Bool = false
    ) -> Int {
        guard pool != nil else { return 0 }
        if maxDispatches <= 0 { return 0 }
        // PR60: stop dispatching new decodes while unread
        // ready-for-GPU bytes sit at/over the cap.
        if readyForGpuBytes >= maxReadyForGpuBytes { return 0 }
        var dispatched = 0
        while dispatched < maxDispatches {
            if readyForGpuBytes >= maxReadyForGpuBytes { break }
            guard let req = pendingQueue.pollNext() else { break }
            let isPrefetchTier = req.priorityTier >= MacPriorityTextureLoadQueue.tierPreviewMip
            lock.lock()
            let activePrefetchCount = activeIds.count
            lock.unlock()
            if isPrefetchTier && activePrefetchCount >= maxConcurrentPrefetchActive {
                pendingQueue.enqueue(req.id, priorityTier: req.priorityTier, distanceSq: req.distanceSq, targetMaxDimension: req.targetMaxDimension, highPriority: req.highPriority)
                break
            }
            lock.lock()
            let track = tracks[req.id]
            lock.unlock()
            let wantTopDown = prepareTopDownSlab || (track?.prepareTopDownSlab == true)
            let pooled = pool?.peekTexture(req.id)
            if let pooled, !pooled.data.isPreviewMip && pooled.data.targetMaxDimension >= req.targetMaxDimension {
                setTrackStatus(req.id, .pooledFull)
                if wantTopDown && pooled.filamentTopDownLevel0 == nil {
                    scheduleTopDownPreparation(req.id, data: pooled.data)
                }
                enqueueReadyForGpuBounded(id: req.id, priorityTier: req.priorityTier, distanceSq: req.distanceSq, targetMaxDimension: pooled.data.targetMaxDimension, highPriority: req.highPriority, entryBytes: pooled.totalBytes)
                continue
            }
            if isPrefetchTier && pooled != nil {
                setTrackStatus(req.id, pooled!.data.isPreviewMip ? .pooledPreview : .pooledFull)
                continue
            }
            if let track, track.status == .streaming && track.activeDispatchedDim >= req.targetMaxDimension {
                continue
            }

            if let track {
                lock.lock()
                track.status = .streaming
                track.activeDispatchedDim = req.targetMaxDimension
                track.prepareTopDownSlab = wantTopDown
                lock.unlock()
            }
            lock.lock(); activeIds.insert(req.id); lock.unlock()

            let started: Bool
            if isPrefetchTier {
                started = fetcher.observeMipAsync(
                    id: req.id,
                    targetMaxDimension: req.targetMaxDimension,
                    onReady: { [weak self] decoded in self?.onDecodedReady(fetcher: fetcher, req: req, decoded: decoded, wantTopDown: wantTopDown, isPrefetch: true) },
                    onFailed: { [weak self] _ in self?.onStreamFailed(req.id) }
                )
            } else {
                if req.highPriority && pooled == nil && !fetcher.hasAny(req.id) {
                    _ = fetcher.observeMipAsync(
                        id: req.id,
                        targetMaxDimension: min(MacTextureFetcherLimits.avatarPreloadMipDim, req.targetMaxDimension),
                        onReady: { [weak self] mipDecoded in self?.onDecodedReady(fetcher: fetcher, req: req, decoded: mipDecoded, wantTopDown: wantTopDown, isPrefetch: false) },
                        onFailed: { _ in }
                    )
                }
                started = fetcher.observeFullAsync(
                    id: req.id,
                    targetMaxDimension: req.targetMaxDimension,
                    highPriority: req.highPriority,
                    onReady: { [weak self] decoded in self?.onDecodedReady(fetcher: fetcher, req: req, decoded: decoded, wantTopDown: wantTopDown, isPrefetch: false) },
                    onFailed: { [weak self] _ in self?.onStreamFailed(req.id) }
                )
            }
            if started {
                dispatched += 1
            } else {
                lock.lock()
                activeIds.remove(req.id)
                tracks[req.id]?.status = .queued
                lock.unlock()
            }
        }
        return dispatched
    }

    /// Promote an already-pooled texture into the GPU
    /// upload queue if present in RAM.
    @discardableResult
    func enqueueReadyForGpuIfPooled(
        id: UUID,
        priorityTier: Int,
        distanceSq: Float,
        highPriority: Bool? = nil
    ) -> Bool {
        guard let pool, let entry = pool.peekTexture(id) else { return false }
        let high = highPriority ?? (priorityTier <= MacPriorityTextureLoadQueue.tierOtherAvatarOrHud)
        enqueueReadyForGpuBounded(id: id, priorityTier: priorityTier, distanceSq: distanceSq, targetMaxDimension: entry.data.targetMaxDimension, highPriority: high, entryBytes: entry.totalBytes)
        return true
    }

    /// Drain decoded pooled textures waiting for GPU
    /// upload in strict (priorityTier, distanceSq) order
    /// within the caller's budget. Runs `consumer`
    /// outside locks on the Metal thread.
    @discardableResult
    func drainReadyForGpu(
        maxItems: Int,
        maxPriorityTier: Int = MacPriorityTextureLoadQueue.tierPreviewMip,
        shouldContinue: () -> Bool,
        consumer: (MacPriorityTextureLoadQueue.Request, MacSharedTextureEntry) -> Bool
    ) -> Int {
        if maxItems <= 0 { return 0 }
        var uploaded = 0
        while uploaded < maxItems && shouldContinue() {
            guard let req = pollNextReadyForGpu(maxPriorityTier: maxPriorityTier) else { break }
            guard let entry = peekReadyEntry(req.id) else { continue }
            uploaded += 1
            if !consumer(req, entry) { break }
        }
        return uploaded
    }

    func pollNextReadyForGpu(maxPriorityTier: Int = MacPriorityTextureLoadQueue.tierPreviewMip) -> MacPriorityTextureLoadQueue.Request? {
        guard let req = readyForGpuQueue.pollNext(maxPriorityTier: maxPriorityTier) else { return nil }
        untrackReadyBytes(id: req.id)
        return req
    }

    func requeueReadyForGpu(_ req: MacPriorityTextureLoadQueue.Request) {
        enqueueReadyForGpuBounded(
            id: req.id,
            priorityTier: req.priorityTier,
            distanceSq: req.distanceSq,
            targetMaxDimension: req.targetMaxDimension,
            highPriority: req.highPriority,
            entryBytes: pool?.peekTexture(req.id)?.totalBytes ?? 0
        )
    }

    /// Cycle 442 (PR60 `onTextureConsumed`): drop a
    /// consumed texture from the ready queue + byte
    /// accounting; forget its track unless still streaming.
    func onTextureConsumed(id: UUID) {
        readyForGpuQueue.remove(id: id)
        untrackReadyBytes(id: id)
        lock.lock()
        if !activeIds.contains(id) { tracks.removeValue(forKey: id) }
        lock.unlock()
    }

    /// Cycle 442 (PR60 `enqueueReadyForGpuBounded`):
    /// enqueue, then while unread ready bytes exceed the
    /// cap (floored at the pool minimum), evict the
    /// lowest-priority other entry from queue AND pool.
    private func enqueueReadyForGpuBounded(
        id: UUID,
        priorityTier: Int,
        distanceSq: Float,
        targetMaxDimension: Int,
        highPriority: Bool,
        entryBytes: Int64
    ) {
        let safeBytes = max(entryBytes, 0)
        readyForGpuQueue.enqueue(id, priorityTier: priorityTier, distanceSq: distanceSq, targetMaxDimension: targetMaxDimension, highPriority: highPriority)
        var evictedIds: [UUID] = []
        readyBytesLock.lock()
        let prev = readyEntryBytes[id] ?? 0
        readyEntryBytes[id] = safeBytes
        readyForGpuBytesValue = max(readyForGpuBytesValue - prev + safeBytes, 0)
        let cap = max(maxReadyForGpuBytes, MacSharedRenderResourcePool.minPoolBytes)
        while readyForGpuBytesValue > cap {
            guard let victim = readyForGpuQueue.pollLowestPriority(excludeId: id) else { break }
            let victimBytes = readyEntryBytes.removeValue(forKey: victim.id) ?? 0
            readyForGpuBytesValue = max(readyForGpuBytesValue - victimBytes, 0)
            evictedIds.append(victim.id)
        }
        readyBytesLock.unlock()
        for victimId in evictedIds {
            pool?.evictUnpinnedTexture(id: victimId)
            lock.lock()
            if !activeIds.contains(victimId) { tracks.removeValue(forKey: victimId) }
            lock.unlock()
        }
    }

    private func untrackReadyBytes(id: UUID) {
        readyBytesLock.lock(); defer { readyBytesLock.unlock() }
        let removed = readyEntryBytes.removeValue(forKey: id) ?? 0
        if removed > 0 {
            readyForGpuBytesValue = max(readyForGpuBytesValue - removed, 0)
        }
    }

    func isVisibleTrack(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return tracks[id].map { !$0.isPrefetchOnly } ?? false
    }

    func peekReadyEntry(_ id: UUID) -> MacSharedTextureEntry? {
        pool?.peekTexture(id)
    }

    private func onDecodedReady(
        fetcher: MacTextureFetcher,
        req: MacPriorityTextureLoadQueue.Request,
        decoded: MacTextureData,
        wantTopDown: Bool,
        isPrefetch: Bool
    ) {
        submitOffThread { [weak self] in
            guard let self, let pool = self.pool else { return }
            let topDown = wantTopDown ? Self.createFilamentTopDownLevel0Data(decoded) : nil
            let stored = pool.putTexture(req.id, data: decoded, filamentTopDownLevel0: topDown)
            if pool.peekTexture(req.id)?.data == decoded {
                if decoded.isPreviewMip { fetcher.releaseMip(req.id) } else { fetcher.release(req.id) }
            }
            self.lock.lock()
            if let t = self.tracks[req.id] {
                let latestFull = !stored.data.isPreviewMip
                t.status = latestFull ? .pooledFull : .pooledPreview
                if !decoded.isPreviewMip {
                    self.activeIds.remove(req.id)
                }
            } else {
                if !decoded.isPreviewMip {
                    self.activeIds.remove(req.id)
                }
            }
            if isPrefetch {
                self.activeIds.remove(req.id)
                self.completedPrefetches += 1
            } else {
                self.completedStreams += 1
            }
            // Snapshot the effective values under the lock:
            // the track can be re-prioritised concurrently
            // by a new request for the same id.
            let currentTrack = self.tracks[req.id]
            let effectiveTier = currentTrack?.priorityTier ?? req.priorityTier
            let effectiveDistSq = currentTrack?.distanceSq ?? req.distanceSq
            let effectiveHighPrio = currentTrack?.highPriority ?? req.highPriority
            self.lock.unlock()
            self.enqueueReadyForGpuBounded(
                id: req.id,
                priorityTier: effectiveTier,
                distanceSq: effectiveDistSq,
                targetMaxDimension: decoded.targetMaxDimension,
                highPriority: effectiveHighPrio,
                entryBytes: stored.totalBytes
            )
            self.onTexturePooled?(req.id, stored)
        }
    }

    private func onStreamFailed(_ id: UUID) {
        lock.lock(); defer { lock.unlock() }
        activeIds.remove(id)
        tracks[id]?.status = .failed
        failedCount += 1
    }

    private func scheduleTopDownPreparation(_ id: UUID, data: MacTextureData) {
        submitOffThread { [weak self] in
            guard let self, let pool = self.pool else { return }
            guard let existing = pool.peekTexture(id) else { return }
            guard existing.data == data && existing.filamentTopDownLevel0 == nil else { return }
            let buf = Self.createFilamentTopDownLevel0Data(data)
            pool.attachFilamentTopDownLevel0(id: id, expectedData: data, buffer: buf)
        }
    }

    private func submitOffThread(_ task: @escaping () -> Void) {
        lock.lock()
        let isClosed = closed
        lock.unlock()
        if isClosed {
            task()
            return
        }
        worker.async(execute: task)
    }

    private func setTrackStatus(_ id: UUID, _ status: MacTextureStreamState) {
        lock.lock(); defer { lock.unlock() }
        tracks[id]?.status = status
    }

    func clear() {
        pendingQueue.clear()
        readyForGpuQueue.clear()
        readyBytesLock.lock()
        readyEntryBytes.removeAll()
        readyForGpuBytesValue = 0
        readyBytesLock.unlock()
        lock.lock()
        tracks.removeAll()
        activeIds.removeAll()
        lock.unlock()
    }

    func shutdown() {
        clear()
        lock.lock()
        closed = true
        lock.unlock()
    }

    func stats() -> MacSharedTextureStreamerStats {
        lock.lock(); defer { lock.unlock() }
        return MacSharedTextureStreamerStats(
            queuedCount: pendingQueue.pendingCount,
            activeCount: activeIds.count,
            readyForGpuCount: readyForGpuQueue.pendingCount,
            readyForGpuBytes: readyForGpuBytes,
            asyncStreamsCompleted: completedStreams,
            asyncPrefetchesCompleted: completedPrefetches,
            failedStreams: failedCount
        )
    }

    static let defaultMaxDispatches = 16
    static let defaultMaxConcurrentPrefetchActive = 6
    static let defaultMaxReadyForGpuBytes: Int64 = 32 * 1024 * 1024

    /// Build a top-row-first RGBA8 level-0 `Data` slab for
    /// Filament from a bottom-up decoded
    /// `MacTextureData`. Safe to call from background
    /// streaming threads (trunk
    /// `createFilamentTopDownLevel0Buffer`).
    static func createFilamentTopDownLevel0Data(_ d: MacTextureData) -> Data {
        guard let base = d.levels.first else { return Data() }
        let rowBytes = d.width * 4
        if d.height > 1 && base.count == rowBytes * d.height {
            var out = Data(count: base.count)
            out.withUnsafeMutableBytes { dst in
                base.withUnsafeBytes { src in
                    guard let s = src.baseAddress, let t = dst.baseAddress else { return }
                    let sp = s.assumingMemoryBound(to: UInt8.self)
                    let dp = t.assumingMemoryBound(to: UInt8.self)
                    for y in (0..<d.height).reversed() {
                        let destRow = d.height - 1 - y
                        dp.advanced(by: destRow * rowBytes).update(from: sp.advanced(by: y * rowBytes), count: rowBytes)
                    }
                }
            }
            return out
        }
        return Data(base)
    }
}

private extension Comparable {
    /// Clamp to a closed range (the trunk's `coerceIn`).
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

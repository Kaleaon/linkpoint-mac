import Foundation

// MARK: - Mesh asset fetcher: download once, decode per LOD
// (design §6, mirror cycle 13)
//
// Swift mirror of the Android trunk `MeshFetcher` landed in
// Kaleaon/Linkpoint-Android remote main `122e8a05` (local
// `040245d`, tree `aa2d4d28`; Android sessions 234/235):
// `AssetFetcher.kt`
// (`core/src/main/kotlin/app/linkpoint/core/scene/AssetFetcher.kt`).
// One asset carries all four LOD blocks, so the raw asset
// downloads once per id while the decode is per LOD: `peek`
// takes the distance-appropriate LOD (design §6 — `MacMeshLod`)
// and decodes it on first use into a per-(id, LOD) cache.
//
// The trunk's decode is `LlMesh.decode(bytes, preferredLod)`
// (preferred-first order: a missing LOD falls back to the next
// available one, a cut-off or corrupt block is skipped in
// favour of the next, and the first failure is rethrown only
// when no LOD decodes). The macOS shell has no `LlMesh` decode
// yet — the base `LlMesh` export is the open item — so the
// decode is an injected closure (`Decoder`): the session cycle
// plugs the base decode in once it lands, and this class owns
// only the download-once / decode-per-LOD cache shape. The
// download is likewise an injected starter (`DownloadStarter`):
// the session cycle plugs the region's GetMesh2/GetMesh
// capability call in; this class owns only the once-per-id
// guard and the completion bookkeeping.
//
// DISK CACHE (mirror cycle 75 — the trunk's `AssetFetcher.kt`
// cache integration at remote `5de41303`, blob
// `befcb29ea4fae10fdf62c45f8fd0e34f59ae24f1`): the fetcher
// takes an optional `MacDiskCache` (the manager's
// `meshesAssets` bucket). `request(id)` serves `mesh_<id>`
// from disk with zero downloads when the bytes are cached —
// even with no capability yet — and stores fresh bytes after
// a download. `clear()` drops the in-memory maps only; the
// disk entries are the manager's job (`clearBucket` /
// `clearAll`). A corrupt disk entry is dropped on read by
// `MacDiskCache.get`, so a bad `.dat` file reads as a miss,
// never as a failed mesh.
//
// Threading: a plain final class guarded by one `NSLock`. The
// download completion arrives on the downloader's thread, and
// `peek` may be called from the world view's frame callback —
// neither is the main actor, so a lock (not `@MainActor`) is
// the honest shape here. The decode runs under the lock in
// `peek` and in the download completion: the decode is a
// one-off per (id, LOD) and the maps must not change under it.
// If profiling ever shows the lock held too long, move the
// decode out of the lock and re-check the maps after — do not
// silently drop the lock.
//
// macOS parameters: no iOS code; the fetcher has no UI surface
// and no platform API surface of its own.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending):
//   * The base `LlMesh.Decoded` export spelling — the
//     `MacDecodedMesh` shape below (LOD actually decoded +
//     face count) is the shell-side placeholder for it; the
//     faces list + skin land with the Filament mesh-upload
//     chunk, which replaces this placeholder with the real
//     decoded type instead of growing it in place.
//   * `DownloadStarter`'s call shape — confirm the GetMesh2
//     capability URL + `mesh_id` query + the
//     `application/vnd.ll.mesh` accept header the trunk uses
//     (`AssetFetcher.kt:download`) when the session cycle
//     wires the real starter.

/// One decoded mesh LOD, as the macOS shell sees it. The
/// shell-side placeholder for the base `LlMesh.Decoded` export
/// (`lod` + faces): `lod` is the LOD header key actually
/// decoded — the preferred-first fallback may return a
/// different LOD than the one requested — and `faceCount` is
/// the only geometry fact the shell needs before the Filament
/// mesh-upload chunk lands. It carries no vertex data on
/// purpose: the upload chunk replaces this type with the real
/// decoded mesh instead of growing it.
struct MacDecodedMesh: Equatable {
    /// The LOD header key actually decoded (`lowest_lod` /
    /// `low_lod` / `medium_lod` / `high_lod`).
    var lod: String
    /// Faces in the decoded LOD.
    var faceCount: Int
}

/// The per-(id, LOD) decode cache key. `lod == nil` means the
/// default: highest available first (the trunk's `request(id)`
/// decode). Mirrors the trunk's `Pair<UUID, String?>` key.
struct MacMeshCacheKey: Hashable {
    var id: UUID
    /// The requested LOD header key, or nil for highest-first.
    var lod: String?
}

/// Downloads mesh assets once per id and decodes them per LOD.
/// Results (including failures) are remembered so an object is
/// requested once. Direct mirror of Android `MeshFetcher`.
final class MacMeshFetcher {
    /// Starts the raw-asset download for `id` and calls the
    /// completion with the bytes (or the download error) when it
    /// lands. Called at most once per id — the fetcher guards
    /// it; a second `request` joins the in-flight download.
    /// The session cycle supplies the GetMesh2/GetMesh call.
    typealias DownloadStarter = (UUID, @escaping (Result<Data, Error>) -> Void) -> Void
    /// Decodes `data` at the requested LOD (nil = highest
    /// available first), with the trunk's preferred-first
    /// fallback. The session cycle supplies the base decode.
    typealias Decoder = (Data, String?) throws -> MacDecodedMesh

    private enum DownloadState {
        case inFlight
        case done(Result<Data, Error>)
    }

    private let startDownload: DownloadStarter
    private let decode: Decoder
    /// The optional persistent disk cache (the manager's
    /// `meshesAssets` bucket). Nil until the session cycle
    /// wires it — the fetcher works memory-only without it,
    /// exactly as before.
    private let diskCache: MacDiskCache?
    private let lock = NSLock()
    /// Raw asset bytes, downloaded once per id.
    private var downloads: [UUID: DownloadState] = [:]
    /// Decoded meshes, one entry per (id, requested LOD); a nil
    /// LOD means highest available.
    private var decoded: [MacMeshCacheKey: Result<MacDecodedMesh, Error>] = [:]
    private var _downloadStartCount = 0

    init(startDownload: @escaping DownloadStarter, decode: @escaping Decoder, diskCache: MacDiskCache? = nil) {
        self.startDownload = startDownload
        self.decode = decode
        self.diskCache = diskCache
    }

    /// The disk cache key for an asset id (trunk
    /// `AssetFetcher`: `mesh_<id>`).
    static func diskCacheKey(for id: UUID) -> String {
        "mesh_\(id.uuidString)"
    }

    /// Downloads started so far — the download-once diagnostic
    /// (two `request`s for one id start one download).
    var downloadStartCount: Int {
        lock.lock(); defer { lock.unlock() }
        return _downloadStartCount
    }

    /// Decoded entries currently cached, per (id, LOD).
    var decodedEntryCount: Int {
        lock.lock(); defer { lock.unlock() }
        return decoded.count
    }

    /// The decoded mesh at the requested LOD if it has arrived,
    /// nil while pending, failed or unavailable. Mirrors the
    /// trunk's `peek(id, preferredLod)`: a cached decode is
    /// returned; with no decode job yet and the bytes already
    /// landed, the requested LOD is decoded synchronously
    /// (one-off per LOD) and cached.
    func peek(id: UUID, preferredLod: String? = nil) -> MacDecodedMesh? {
        lock.lock(); defer { lock.unlock() }
        let key = MacMeshCacheKey(id: id, lod: preferredLod)
        if let done = decoded[key] {
            return try? done.get()
        }
        guard case let .done(raw) = downloads[id] else { return nil }
        guard let bytes = try? raw.get() else { return nil }
        let result = Result { try decode(bytes, preferredLod) }
        decoded[key] = result
        return try? result.get()
    }

    /// Start (or join) the download. Call every frame for
    /// visible meshes; it is cheap once started. Mirrors the
    /// trunk's `request(id)`: starts the download once, and on
    /// completion eagerly decodes the default (highest-first)
    /// LOD — the same decode the trunk's `request` job runs —
    /// so `peek(id)` returns the decoded mesh as soon as the
    /// bytes land. Returns false when no download starter can
    /// serve this id (no capability yet — the trunk returns
    /// null in the same case).
    ///
    /// DISK CACHE (cycle 75): when the bytes for `id` are
    /// already on disk, they are stored as done WITHOUT
    /// starting a download (`downloadStartCount` does not
    /// move) — a cached mesh costs zero HTTP calls even with
    /// no capability yet, the trunk's
    /// `cap == null && diskCache.contains` rule. Fresh bytes
    /// are stored to disk on download completion.
    @discardableResult
    func request(id: UUID) -> Bool {
        lock.lock()
        if downloads[id] != nil {
            lock.unlock()
            return true
        }
        if let cached = diskCache?.get(Self.diskCacheKey(for: id)) {
            downloads[id] = .done(.success(cached))
            let key = MacMeshCacheKey(id: id, lod: nil)
            if decoded[key] == nil {
                decoded[key] = Result { try decode(cached, nil) }
            }
            lock.unlock()
            return true
        }
        downloads[id] = .inFlight
        _downloadStartCount += 1
        lock.unlock()
        startDownload(id) { [weak self] result in
            guard let self else { return }
            self.lock.lock()
            self.downloads[id] = .done(result)
            // Eager default decode, mirroring the trunk's
            // `request` job (`download.await().mapCatching {
            // LlMesh.decode(it) }`). A failed download stores
            // nothing in `decoded` — `failure(id)` reports it
            // from `downloads` instead.
            if let bytes = try? result.get() {
                self.diskCache?.put(Self.diskCacheKey(for: id), data: bytes)
                let key = MacMeshCacheKey(id: id, lod: nil)
                if self.decoded[key] == nil {
                    self.decoded[key] = Result { try self.decode(bytes, nil) }
                }
            }
            self.lock.unlock()
        }
        return true
    }

    /// The first failure for `id`, if any: a per-LOD decode
    /// failure first (any cached failed decode for the id),
    /// else the download failure. Mirrors the trunk's
    /// `failure(id)`, which also reports per-LOD decode
    /// failures — a decode that failed for one LOD must not
    /// read as "still pending" to the caller.
    func failure(id: UUID) -> Error? {
        lock.lock(); defer { lock.unlock() }
        for (key, result) in decoded where key.id == id {
            if case let .failure(error) = result { return error }
        }
        guard case let .done(raw) = downloads[id] else { return nil }
        if case let .failure(error) = raw { return error }
        return nil
    }

    /// Drop everything — logout / session teardown. Mirrors the
    /// trunk's `clear()`.
    func clear() {
        lock.lock(); defer { lock.unlock() }
        downloads.removeAll()
        decoded.removeAll()
    }
}

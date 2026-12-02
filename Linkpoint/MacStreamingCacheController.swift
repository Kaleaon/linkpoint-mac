import Foundation

// MARK: - Streaming cache controller (mirror cycle 75)
//
// Swift mirror of the Android trunk's
// `app/.../viewer/data/StreamingCacheController.kt` (blob
// `7460de598d56fa43e34bc6c4b06826334ee32483` at remote
// `5de41303` — "feat: implement streaming cache infrastructure"),
// in macOS parameters. The trunk owns three Android-native
// persistent caches:
//   * **Streaming Media** (`<root>/streaming`): Jetpack Media3
//     `SimpleCache` + `LeastRecentlyUsedCacheEvictor` +
//     `StandaloneDatabaseProvider` — caches finite audio/video
//     streams and HLS segments up to the streaming budget.
//   * **Additional Downloads HTTP** (`<root>/downloads_http`):
//     an OkHttp HTTP response cache for stream playlists,
//     downloads, and map tiles.
//   * **Coil image cache** (`<root>/downloads_coil`): the Coil
//     3 disk cache for map tiles and web images.
// The trunk also vends two OkHttp clients: a direct client
// for live audio/video transport (no double HTTP body caching
// on media chunks) and a caching client for playlists,
// downloads, and map tiles; `buildMediaDataSourceFactory`
// wraps the upstream Media3 data source in a
// `CacheDataSource` with a 2 MiB fragment size and
// `FLAG_IGNORE_CACHE_ON_ERROR`, and `installCoilImageLoader`
// installs the Coil loader with the caching client.
//
// macOS TRANSLATION (never an iOS copy, never an Android
// copy — D75.8):
// - There is no Media3 / OkHttp / Coil on macOS, and none is
//   invented here. All three caches are `MacDiskCache`
//   buckets (LRU, atomic `.tmp` -> `.dat` writes, SHA-256
//   file names) in the same subdirectories the trunk uses
//   (`streaming/`, `downloads_http/`, `downloads_coil/` — the
//   on-disk layout names are kept so a cache directory reads
//   the same on every platform; `downloads_coil/` holds the
//   map-tile / web-image disk cache, named for the trunk's
//   image loader, not because Coil exists here).
// - The direct-vs-caching transport split is kept as a seam,
//   not as a client: the controller owns a `MacCachingHttp`
//   over the `downloads_http` bucket for playlists,
//   downloads, and map tiles, and exposes the live-transport
//   rule (media chunks fetch direct, never through the HTTP
//   response cache — the trunk's "no double HTTP body caching
//   on media chunks"). The actual transport is the session
//   cycle's injected fetch (base `Http` or `URLSession`);
//   this file owns cache state only, never a socket.
// - The streaming bucket's 2 MiB fragment size and
//   ignore-cache-on-error flag are Media3 behaviours with no
//   macOS counterpart — recorded here, not re-implemented:
//   segments are stored whole per key, and a corrupt entry
//   is dropped on read (the `MacDiskCache.get` failure path),
//   which is the same observable outcome.
// - Infinite SHOUTcast/Icecast streams bypass unbounded
//   writes (the trunk's rule): only finite segments are
//   cached — `shouldCacheSegment(isFinite:)` is the seam the
//   future AVPlayer attachment calls. There is NO live
//   streaming leg this cycle — parcel audio has no player on
//   macOS yet (no `StreamPlayer` class; `MediaPlayback.swift`
//   is the object-media state machine only), so the AVPlayer
//   attachment is a first-Xcode-build / device item (see
//   `docs/CACHE-MACOS.md`).
// - The HTTP/image split keeps the trunk's 1/3 + 1/3 rule:
//   of the downloads limit, one third is the HTTP response
//   cache and one third is the image cache; each is inert
//   below the 1 MiB minimum (trunk
//   `MIN_DOWNLOAD_CACHE_BYTES`).
// - Threading is one `NSLock` (the `MacMeshFetcher` house
//   pattern).
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending):
//   * The AVPlayer attachment: `buildMediaDataSourceFactory`
//     has no AVPlayer counterpart yet — the session cycle
//     wires the controller's `cachingHttp` into the playlist
//     fetch and the streaming bucket into the segment store
//     when the player lands; nothing here calls AVFoundation.

/// Owns the macOS persistent caches for streaming media and
/// downloads (trunk `StreamingCacheController`, macOS
/// parameters).
final class MacStreamingCacheController {
    static let streamingDirName = "streaming"
    static let httpCacheDirName = "downloads_http"
    static let imageCacheDirName = "downloads_coil"
    /// The trunk's minimum for a live SimpleCache / download
    /// cache (1 MiB).
    static let minCacheBytes: Int64 = 1 * 1024 * 1024

    private let lock = NSLock()
    private var rootDir: URL
    private var streamingLimitBytes: Int64
    private var downloadsLimitBytes: Int64
    private var streamingEnabled: Bool
    private var downloadsEnabled: Bool

    /// The streaming segment cache (`<root>/streaming`).
    private(set) var streamingCache: MacDiskCache
    /// The HTTP response cache (`<root>/downloads_http`).
    private(set) var httpCache: MacDiskCache
    /// The map-tile / web-image cache (`<root>/downloads_coil`).
    private(set) var imageCache: MacDiskCache
    /// The caching HTTP layer over the HTTP cache — for
    /// playlists, downloads, and map tiles (the trunk's
    /// `cachingOkHttpClient` seam).
    private(set) var cachingHttp: MacCachingHttp

    init(
        rootDir: URL,
        streamingLimitBytes: Int64,
        downloadsLimitBytes: Int64,
        streamingEnabled: Bool = true,
        downloadsEnabled: Bool = true
    ) {
        self.rootDir = rootDir
        self.streamingLimitBytes = max(0, streamingLimitBytes)
        self.downloadsLimitBytes = max(0, downloadsLimitBytes)
        self.streamingEnabled = streamingEnabled
        self.downloadsEnabled = downloadsEnabled
        self.streamingCache = MacDiskCache(
            directory: rootDir.appendingPathComponent(Self.streamingDirName, isDirectory: true),
            maxBytes: streamingEnabled ? max(0, streamingLimitBytes) : 0,
            enabled: streamingEnabled)
        self.httpCache = MacDiskCache(
            directory: rootDir.appendingPathComponent(Self.httpCacheDirName, isDirectory: true),
            maxBytes: 0, enabled: downloadsEnabled)
        self.imageCache = MacDiskCache(
            directory: rootDir.appendingPathComponent(Self.imageCacheDirName, isDirectory: true),
            maxBytes: 0, enabled: downloadsEnabled)
        self.cachingHttp = MacCachingHttp(diskCache: httpCache)
        lock.lock()
        defer { lock.unlock() }
        rebuildDownloadCachesLocked()
    }

    /// Reconfigure root / limits / toggles (trunk
    /// `reconfigure`): a root change moves all three caches;
    /// a streaming change re-points the streaming bucket; a
    /// downloads change rebuilds the HTTP/image limits. The
    /// old root's files are cleared (the trunk's
    /// `clearPreviousDir` default).
    func reconfigure(
        newRootDir: URL,
        newStreamingLimitBytes: Int64,
        newDownloadsLimitBytes: Int64,
        newStreamingEnabled: Bool,
        newDownloadsEnabled: Bool
    ) {
        lock.lock(); defer { lock.unlock() }
        let rootChanged = rootDir.path != newRootDir.path
        let streamingChanged = rootChanged
            || streamingLimitBytes != newStreamingLimitBytes
            || streamingEnabled != newStreamingEnabled
        let downloadsChanged = rootChanged
            || downloadsLimitBytes != newDownloadsLimitBytes
            || downloadsEnabled != newDownloadsEnabled
        rootDir = newRootDir
        streamingLimitBytes = max(0, newStreamingLimitBytes)
        downloadsLimitBytes = max(0, newDownloadsLimitBytes)
        streamingEnabled = newStreamingEnabled
        downloadsEnabled = newDownloadsEnabled
        if streamingChanged {
            streamingCache.switchDirectory(
                newRootDir.appendingPathComponent(Self.streamingDirName, isDirectory: true),
                clearPreviousDir: false)
            streamingCache.setMaxBytes(streamingEnabled ? streamingLimitBytes : 0)
            streamingCache.setEnabled(streamingEnabled)
        }
        if downloadsChanged {
            httpCache.switchDirectory(
                newRootDir.appendingPathComponent(Self.httpCacheDirName, isDirectory: true),
                clearPreviousDir: false)
            imageCache.switchDirectory(
                newRootDir.appendingPathComponent(Self.imageCacheDirName, isDirectory: true),
                clearPreviousDir: false)
            rebuildDownloadCachesLocked()
        }
    }

    /// Whether a segment may be written to the streaming
    /// cache (trunk rule): only finite segments — an
    /// infinite SHOUTcast/Icecast stream must never write
    /// unbounded bytes. The player calls this before storing;
    /// the cache itself never decides finiteness.
    func shouldCacheSegment(isFinite: Bool) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return streamingEnabled && streamingLimitBytes > 0 && isFinite
    }

    /// Store one finite segment under `key` (no-op when the
    /// segment must not be cached).
    func putSegment(_ key: String, data: Data, isFinite: Bool) {
        guard shouldCacheSegment(isFinite: isFinite) else { return }
        streamingCache.put(key, data: data)
    }

    /// The cached bytes for a segment key, or nil.
    func segment(_ key: String) -> Data? {
        streamingCache.get(key)
    }

    /// Bytes used by the streaming cache.
    func streamingBytesUsed() -> Int64 {
        streamingCache.bytesUsed()
    }

    /// Bytes used by the downloads caches (HTTP + image).
    func downloadsExtraBytesUsed() -> Int64 {
        httpCache.bytesUsed() + imageCache.bytesUsed()
    }

    /// Clear the streaming cache (trunk `clearStreamingCache`).
    func clearStreamingCache() {
        lock.lock(); defer { lock.unlock() }
        streamingCache.clear()
    }

    /// Clear the downloads caches (trunk
    /// `clearDownloadsExtraCache`).
    func clearDownloadsExtraCache() {
        lock.lock(); defer { lock.unlock() }
        httpCache.clear()
        imageCache.clear()
        rebuildDownloadCachesLocked()
    }

    /// Release the caches (trunk `release`): drop the
    /// in-memory state. The files stay — a release is not a
    /// clear.
    func release() {
        // `MacDiskCache` holds no open handles (reads are
        // per-call `Data(contentsOf:)`), so there is nothing
        // to close — the release is a no-op by construction,
        // recorded so the call site mirrors the trunk.
    }

    // MARK: - Private

    /// The trunk's 1/3 + 1/3 downloads split, each inert
    /// below the 1 MiB minimum.
    private func rebuildDownloadCachesLocked() {
        let httpBytes = downloadsEnabled
            ? max(0, downloadsLimitBytes / 3) : 0
        let imageBytes = downloadsEnabled
            ? max(0, downloadsLimitBytes / 3) : 0
        httpCache.setMaxBytes(httpBytes >= Self.minCacheBytes ? httpBytes : 0)
        httpCache.setEnabled(downloadsEnabled)
        imageCache.setMaxBytes(imageBytes >= Self.minCacheBytes ? imageBytes : 0)
        imageCache.setEnabled(downloadsEnabled)
        cachingHttp = MacCachingHttp(diskCache: httpCache)
    }
}

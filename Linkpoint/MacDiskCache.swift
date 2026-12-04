import CryptoKit
import Foundation

// MARK: - Streaming-cache disk layer (mirror cycle 75)
//
// Swift mirror of the Android trunk's streaming-cache
// infrastructure landed in Kaleaon/Linkpoint-Android remote main
// `5de41303` (2026-12-02T20:00:31Z, parent `4917ec97`, tree
// `d08e7ac7bb9aa3ccaa54d99bafe6a410260e466c` — "feat: implement
// streaming cache infrastructure"):
//   * `core/cache/CachingHttp.kt` (blob
//     `1e0033cb7486c2e4ef0fcef51283ba382c9d4092`)
//   * `core/cache/DiskByteCache.kt` (blob
//     `0ae170833c200305af9f8d3477d3a0a13a421f20`) — the
//     `DiskByteCache` + `AssetCacheManager` + `CacheBucket`
//     surface in this file
//   * the cache integration in `core/audio/SoundFetcher.kt`
//     (blob `e5aa0b0de22ec480007f6142fc742024ba5a5030`),
//     `core/scene/AssetFetcher.kt` (blob
//     `befcb29ea4fae10fdf62c45f8fd0e34f59ae24f1`),
//     `core/image/TextureData.kt` (blob
//     `a8387c1b0dbc682dc1c5c25118d87036a5bf5309`) and
//     `core/ViewerSession.kt` (blob
//     `94beecbdad7217d8008284b65e368795cffcfd32`, gesture +
//     notecard hooks only — see D75.6)
//   * the cache test vectors in
//     `core/test/CacheAndCredentialsTest.kt` (blob
//     `61f1d1d80771c638f6703ef519e29868e792f642`, cache tests
//     only — the password-storage test is custom-grids scope,
//     not cache; see D75.5)
//
// macOS PARAMETERS (translation, never an iOS copy):
// - Mouse + keyboard input, multi-window resizable desktop UI,
//   menu bar, macOS entitlements/sandbox and file-access
//   conventions. The cache root is the macOS Caches directory
//   (`~/Library/Caches/Linkpoint/`, per-account subdirectories)
//   — the App Sandbox permits the app's own Caches directory
//   without a new entitlement; no file-access entitlement is
//   added by this file (TODO(first-Xcode-build): confirm the
//   sandbox profile allows the write; if the app ever runs
//   sandboxed with a custom container, the root moves to the
//   container's Caches directory and this path helper is the
//   one place that changes).
// - No iOS code, no touch assumptions, no Android storage
//   concept: Android's "app-private external storage" toggle
//   has NO macOS equivalent and is NOT mirrored — the root is
//   always the Caches directory; the Settings pane shows the
//   path instead of a location switch (D75.4).
// - Threading is one `NSLock` per cache / manager (the
//   `MacMeshFetcher` house pattern) — `NSLock`, not
//   `@MainActor`, because fetches complete on downloader
//   threads and `peek` may be called from the world view's
//   frame callback.
//
// CACHE DIRECTORY + SIZE DEFAULTS + EVICTION RULE (recorded
// here and in `docs/CACHE-MACOS.md`):
// - Root: `~/Library/Caches/Linkpoint/<account>/` where
//   `<account>` is the sanitized `grid-firstname.lastname`
//   (see `MacCachePaths`); the default root before any login
//   is `~/Library/Caches/Linkpoint/default/`.
// - Buckets (trunk weights, rebalanced by the asset-upload
//   commit — mirror cycle 120): sounds 8%, streaming 20%,
//   textures 30%, meshes+assets 20%, downloads 7%, glTF
//   assets 15%. Each bucket is a subdirectory of the root
//   (`sounds/`, `streaming/`, `textures/`, `meshes_assets/`,
//   `downloads/`, `gltf_assets/`); the streaming controller
//   keeps its own `downloads_http/` + `downloads_coil/`
//   subdirectories for the HTTP response cache and the
//   map-tile/web-image cache (see
//   `MacStreamingCacheController`).
// - Purge priority (lower is purged first): downloads 0,
//   sounds 1, streaming 2, meshes+assets 3, textures 4,
//   glTF assets 5 — avatar-critical glTF + textures are
//   protected longest. `MacDiskSpacePolicy` (min free 512
//   MiB, high-water 0.90, low-water 0.75, max age 14 days,
//   auto-purge on) drives `autoPurgeIfNeeded` (stale-age
//   sweep, then low-disk, then high-water; LOW_DISK_SPACE
//   wins over high-water).
// - Total default 2 GiB (2048 MiB), minimum 256 MiB, maximum
//   100 GiB (102400 MiB = 107,374,182,400 bytes). 64-bit
//   arithmetic throughout — Swift `Int64`, the trunk's `Long`.
// - Eviction is LRU, oldest-accessed first, per bucket:
//   entries are ordered by last access; a `put` makes room
//   for the incoming entry first, then trims to the bucket
//   limit; a `get` refreshes recency (in-memory order and a
//   best-effort file-modification-time touch, so a restart
//   restores approximate recency). Files are `<sha256>.dat`
//   (SHA-256 of the cache key, lowercase hex); writes are
//   atomic (`.tmp` then rename, copy fallback); stray `.tmp`
//   files are deleted on scan; non-`.dat` files are ignored.
// - `put` takes a background writer hook (the background
//   asset cache engine's queue) and falls back to a
//   synchronous `putImmediate`; `get`/`contains` read
//   through the pending reader first so in-flight
//   background writes are visible before they hit disk.
// - Disabling a bucket reallocates its weight to the enabled
//   buckets (same formula as the trunk); a disabled bucket's
//   limit is 0 and its entries are NOT deleted by the toggle
//   (only `clearBucket` deletes).
// - CREDENTIALS ARE NEVER CACHED: the cache stores asset
//   bytes only (sounds, textures, meshes, materials,
//   animations, notecards, gestures, streaming segments,
//   map tiles, playlists, web images), keyed by hashed keys.
//   No password, password hash, MFA hash, session key,
//   circuit code, or bearer token ever passes through this
//   file. Credentials live only in the macOS Keychain
//   (`MacKeychainStore`, design B.3) — the Settings pane's
//   credentials panel counts Keychain items, never cache
//   entries.
//
// DIVERGENCES (recorded, not resolved — D75.x in
// `docs/CACHE-MACOS.md`):
// - D75.1 CryptoKit SHA-256 replaces `java.security`
//   `MessageDigest` (same hex, same `.dat` suffix —
//   filenames are interchangeable across platforms).
// - D75.2 Swift has no access-ordered `LinkedHashMap`: the
//   LRU order is an explicit `[String]` (oldest first) kept
//   beside the `[String: Entry]` map; the observable
//   behaviour (eviction order, persistence, stats) is the
//   trunk's.
// - D75.3 The trunk's `AssetCacheManager` takes external
//   providers for the streaming bucket (Media3's SimpleCache
//   lives outside `DiskByteCache`); the macOS manager takes
//   the same provider closures — the streaming controller
//   supplies them when the session cycle wires it.
// - D75.4 No external-storage location toggle (see above).
// - D75.5 The trunk's `CacheAndCredentialsTest` password test
//   (`passwordStorageKeysScopeCustomGridsAndMatchMfaRules`) is
//   custom-grids scope (PR #1), NOT cache — not mirrored.
// - D75.6 The trunk's `ViewerSession.kt` diff in `5de41303`
//   also carries object-inspect / group-profile / group-notice
//   / appearance spillover (non-cache, later cycles) — only
//   the `assetDiskCache` gesture (`gesture_<id>`) and
//   notecard (`notecard_<id>`) hooks are cache, and they live
//   in the trunk's own `ViewerSession`, NOT in base
//   `ViewerSession` (base `f251ca87` has no such hooks) — the
//   base follow-up owns them (see `docs/CACHE-MACOS.md`).
// - D75.7 `NotecardParser.kt` (blob
//   `0f007bd17ab12a1304d5346e3d1fc12336a7cd79`) and
//   `ParityProtocolAndNotecardTest.kt` (blob
//   `c90c4719d8f06a345883efca3e2cffdefd755eaf`) ride in the
//   same commit but are NOT cache — notecard parsing and
//   protocol parity, inventoried only, not mirrored.
//
// BASE FOLLOW-UP (recorded, not claimed — U-67 is in flight
// in base-seed and the Windows-loop Session 2 flag blocks
// base-seed ops): base `commonMain` has NO `core/cache`
// package (checked this cycle — no such directory at base
// `f251ca87`). When the cache lands in base, `DiskByteCache`
// + `CachingHttp` + the bucket manager belong there as the
// shared surface, the fetchers' `diskCache` parameters
// (`SoundFetcher`, `TextureData`, `AssetFetcher`,
// `ViewerSession` gesture/notecard) move with them, and the
// shell files here become thin wrappers. Until then this
// file is the shell-local cache surface.
//
// - D120.1 (mirror cycle 120) The trunk's asset-upload
//   commit rebalanced the bucket weights (sounds 0.10 ->
//   0.08, streaming 0.25 -> 0.20, textures 0.35 -> 0.30,
//   downloads 0.10 -> 0.07) and added the `GLTF_ASSETS`
//   bucket (weight 0.15, purge priority 5) plus the
//   `DiskSpacePolicy` / auto-purge surface — all mirrored
//   here. The trunk manager's `allDiskCaches()` order
//   (downloads, sounds, meshesAssets, textures, gltfAssets)
//   is kept; the macOS streaming bucket stays external-only
//   (no `MacDiskCache`, same as the trunk — the streaming
//   controller supplies the external providers).
// - D120.2 The trunk's `DiskByteCache.put` takes an explicit
//   `timestampMs`; the macOS `put` keeps its two-argument
//   call sites (`put(key, data:)`) and adds the timestamp as
//   a defaulted parameter — same bytes, same names.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending):
//   * CryptoKit import — standard since macOS 10.15, no extra
//     framework link; confirm the target's deployment target
//     covers it.
//   * The Caches-directory sandbox write (see above).

/// The cache buckets (trunk `CacheBucket`, weights and
/// descriptions unchanged).
enum MacCacheBucket: String, CaseIterable, Equatable {
    case sounds
    case streaming
    case textures
    case meshesAssets
    case downloads
    case gltfAssets

    /// The bucket's subdirectory name under the cache root.
    var dirName: String {
        switch self {
        case .sounds: return "sounds"
        case .streaming: return "streaming"
        case .textures: return "textures"
        case .meshesAssets: return "meshes_assets"
        case .downloads: return "downloads"
        case .gltfAssets: return "gltf_assets"
        }
    }

    /// The Settings pane label (trunk `label`, unchanged).
    var label: String {
        switch self {
        case .sounds: return "Local Sounds"
        case .streaming: return "Streaming Media"
        case .textures: return "Textures"
        case .meshesAssets: return "Meshes, Anims & Assets"
        case .downloads: return "Additional Downloads"
        case .gltfAssets: return "glTF & PBR Assets"
        }
    }

    /// The Settings pane description (trunk `description`).
    var description: String {
        switch self {
        case .sounds: return "Ogg Vorbis 3D object, gesture, trigger & ambient loop sounds"
        case .streaming: return "Parcel audio/video streams, HLS segments & media buffers"
        case .textures: return "Compressed J2C/JP2 scene, avatar, sky & UI textures"
        case .meshesAssets: return "Meshes, sculpt maps, PBR materials, animations, notecards & gestures"
        case .downloads: return "Map tiles, playlists, web images & general HTTP asset downloads"
        case .gltfAssets: return "glTF 2.0 PBR materials, converted .glb/.gltf models & avatar PBR data"
        }
    }

    /// The bucket's share of the total limit (trunk `weight`
    /// — rebalanced by the asset-upload commit, cycle 120).
    var weight: Double {
        switch self {
        case .sounds: return 0.08
        case .streaming: return 0.20
        case .textures: return 0.30
        case .meshesAssets: return 0.20
        case .downloads: return 0.07
        case .gltfAssets: return 0.15
        }
    }

    /// The purge priority (trunk `purgePriority`): lower is
    /// purged first — avatar-critical glTF + textures are
    /// protected longest.
    var purgePriority: Int {
        switch self {
        case .downloads: return 0
        case .sounds: return 1
        case .streaming: return 2
        case .meshesAssets: return 3
        case .textures: return 4
        case .gltfAssets: return 5
        }
    }
}

/// The result of a purge (trunk `PurgeResult`): how many
/// files were removed and how many bytes were freed.
struct MacPurgeResult: Equatable {
    var filesRemoved: Int = 0
    var bytesFreed: Int64 = 0

    static func + (lhs: MacPurgeResult, rhs: MacPurgeResult) -> MacPurgeResult {
        MacPurgeResult(
            filesRemoved: lhs.filesRemoved + rhs.filesRemoved,
            bytesFreed: lhs.bytesFreed + rhs.bytesFreed)
    }
}

/// Why a purge ran (trunk `PurgeReason`).
enum MacPurgeReason: String, Equatable {
    case none = "NONE"
    case lowDiskSpace = "LOW_DISK_SPACE"
    case cacheHighWater = "CACHE_HIGH_WATER"
    case staleAge = "STALE_AGE"
    case manualMaintenance = "MANUAL_MAINTENANCE"
}

/// Threshold policy controlling automatic background
/// eviction of older cached assets (trunk
/// `DiskSpacePolicy`).
struct MacDiskSpacePolicy: Equatable {
    static let minFreeDiskMb: Int = 128
    static let defaultMinFreeDiskMb: Int = 512
    static let maxFreeDiskMb: Int = 4096
    static let defaultMaxAssetAgeMs: Int64 = 14 * 24 * 60 * 60 * 1000 // 14 days

    /// Minimum free disk headroom to preserve; dropping
    /// below triggers automatic oldest-first purging.
    var minFreeDiskBytes: Int64 = Int64(defaultMinFreeDiskMb) * MacAssetCacheManager.bytesPerMiB
    /// Cache utilization ratio (0..1) that triggers
    /// proactive trimming down to `lowWaterRatio`.
    var highWaterRatio: Float = 0.90
    /// Target utilization ratio (0..1) after a high-water
    /// purge sweep.
    var lowWaterRatio: Float = 0.75
    /// Maximum untouched age before an asset becomes
    /// eligible for periodic stale eviction (0 disables).
    var maxAssetAgeMs: Int64 = defaultMaxAssetAgeMs
    /// Master switch for automatic threshold-based purging.
    var autoPurgeEnabled: Bool = true
}

/// The summary of one `autoPurgeIfNeeded` run (trunk
/// `AutoPurgeSummary`).
struct MacAutoPurgeSummary: Equatable {
    var filesRemoved: Int = 0
    var bytesFreed: Int64 = 0
    var reason: MacPurgeReason = .none
    var timestampMs: Int64 = 0
    var diskPressureActive: Bool = false
}

/// One bucket's stats (trunk `BucketStats`).
struct MacBucketStats: Equatable {
    var bucket: MacCacheBucket
    var bytesUsed: Int64
    var limitBytes: Int64
    var entryCount: Int
    var hits: Int64
    var misses: Int64
    var enabled: Bool
}

/// The whole-cache overview (trunk `CacheOverview`).
struct MacCacheOverview: Equatable {
    var totalBytesUsed: Int64
    var totalLimitBytes: Int64
    var freeDiskBytes: Int64
    var externalLocation: Bool
    var rootPath: String
    var buckets: [MacBucketStats]
    var minFreeDiskBytes: Int64 = 0
    var autoPurgeEnabled: Bool = true
    var diskPressureActive: Bool = false
    var totalAutoPurgedFiles: Int = 0
    var totalAutoPurgedBytes: Int64 = 0
    var lastAutoPurgeMs: Int64 = 0
    var lastPurgeReason: MacPurgeReason = .none
}

/// The cache root paths (macOS parameters — Caches
/// directory, per-account subdirectories).
enum MacCachePaths {
    /// The app's cache root for `account` (sanitized
    /// `grid-firstname.lastname`; nil/blank = `"default"`).
    /// The root itself is created on first use by the
    /// manager/controller, never by this helper.
    static func rootDirectory(forAccount account: String?) -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Caches", isDirectory: true)
        let leaf = sanitizedAccountLeaf(account ?? "")
        return base.appendingPathComponent("Linkpoint", isDirectory: true)
            .appendingPathComponent(leaf, isDirectory: true)
    }

    /// The default root (no account yet — before login).
    static func defaultRootDirectory() -> URL {
        rootDirectory(forAccount: nil)
    }

    /// Sanitize an account leaf for a directory name:
    /// lowercase, runs of anything but `[a-z0-9._-]` become
    /// one `-`, empty becomes `"default"`. The leaf never
    /// contains a credential — it is a display name, and the
    /// cache beneath it holds asset bytes only.
    static func sanitizedAccountLeaf(_ account: String) -> String {
        let lower = account.lowercased()
        var out = ""
        var lastWasDash = false
        for ch in lower {
            if ch.isLetter || ch.isNumber || ch == "." || ch == "_" || ch == "-" {
                out.append(ch)
                lastWasDash = false
            } else if !lastWasDash {
                out.append("-")
                lastWasDash = true
            }
        }
        let trimmed = out.trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return trimmed.isEmpty ? "default" : trimmed
    }
}

/// Thread-safe persistent LRU disk cache backed by atomic
/// `.tmp` -> `.dat` file writes (trunk `DiskByteCache`).
final class MacDiskCache {
    /// One entry: the file name, its size, and its last
    /// access time (milliseconds since epoch).
    private struct Entry {
        var fileName: String
        var sizeBytes: Int64
        var lastAccessMs: Int64
    }

    /// A stats snapshot (trunk `StatsSnapshot`).
    struct StatsSnapshot: Equatable {
        var bytesUsed: Int64
        var limitBytes: Int64
        var entryCount: Int
        var hits: Int64
        var misses: Int64
        var enabled: Bool
    }

    private let lock = NSLock()
    private var dir: URL
    private var maxBytes: Int64
    private var bytesUsed: Int64 = 0
    private var hits: Int64 = 0
    private var misses: Int64 = 0
    /// LRU order, oldest first — the explicit form of the
    /// trunk's access-ordered `LinkedHashMap` (D75.2).
    private var order: [String] = []
    private var entries: [String: Entry] = [:]
    /// Whether the cache serves/stores at all (trunk
    /// `@Volatile enabled`).
    private(set) var enabled: Bool

    /// Hook for in-flight background writes: when set, `get`
    /// / `contains` check it first so a write queued by the
    /// background engine is visible before it hits disk
    /// (trunk `pendingReader`). Set by the background asset
    /// cache engine while it runs; nil otherwise.
    var pendingReader: ((String) -> Data?)?
    /// Hook for background writes: when set, `put` offers the
    /// write to it first; a `true` return means the engine
    /// accepted the write (trunk `backgroundWriter`).
    var backgroundWriter: ((String, Data, Int64) -> Bool)?
    /// Called with the byte count after a synchronous write
    /// lands (trunk `onBytesWritten`).
    var onBytesWritten: ((Int64) -> Void)?

    init(directory: URL, maxBytes: Int64, enabled: Bool = true) {
        self.dir = directory
        self.maxBytes = max(0, maxBytes)
        self.enabled = enabled
        lock.lock()
        defer { lock.unlock() }
        scanDirectoryLocked()
        _ = trimToSizeLocked(self.maxBytes)
    }

    /// The directory this cache writes to.
    func directory() -> URL {
        lock.lock(); defer { lock.unlock() }
        return dir
    }

    /// The current byte limit.
    func maxBytes() -> Int64 {
        lock.lock(); defer { lock.unlock() }
        return maxBytes
    }

    /// Bytes currently used.
    func bytesUsed() -> Int64 {
        lock.lock(); defer { lock.unlock() }
        return bytesUsed
    }

    /// Entries currently held.
    func entryCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return entries.count
    }

    /// A stats snapshot.
    func statsSnapshot() -> StatsSnapshot {
        lock.lock(); defer { lock.unlock() }
        return StatsSnapshot(
            bytesUsed: bytesUsed, limitBytes: maxBytes,
            entryCount: entries.count, hits: hits, misses: misses,
            enabled: enabled)
    }

    /// Change the byte limit (trims immediately).
    func setMaxBytes(_ newMaxBytes: Int64) {
        lock.lock(); defer { lock.unlock() }
        maxBytes = max(0, newMaxBytes)
        _ = trimToSizeLocked(maxBytes)
    }

    /// Enable or disable serving/storing (the bucket toggle).
    /// Disabling does NOT delete entries — only `clear()`
    /// deletes.
    func setEnabled(_ newEnabled: Bool) {
        lock.lock(); defer { lock.unlock() }
        enabled = newEnabled
    }

    /// Move to a new directory (per-account switch), clearing
    /// the previous directory first when asked. The entry map
    /// is rebuilt from the new directory.
    func switchDirectory(_ newDir: URL, clearPreviousDir: Bool = true) {
        lock.lock(); defer { lock.unlock() }
        if dir.path == newDir.path { return }
        let oldDir = dir
        if clearPreviousDir {
            Self.deleteDirectoryContents(oldDir)
        }
        dir = newDir
        entries.removeAll()
        order.removeAll()
        bytesUsed = 0
        scanDirectoryLocked()
        _ = trimToSizeLocked(maxBytes)
    }

    /// The cached bytes for `key`, or nil on a miss / when
    /// disabled / when the file vanished. A hit refreshes
    /// recency (in-memory order + best-effort mtime touch).
    /// In-flight background writes are served first via
    /// `pendingReader` (trunk `get`).
    func get(_ key: String) -> Data? {
        guard enabled else { return nil }
        if let pending = pendingReader?(key) {
            lock.lock(); defer { lock.unlock() }
            hits += 1
            return pending
        }
        let fileName = Self.hashedFileName(key)
        lock.lock(); defer { lock.unlock() }
        guard var entry = entries[fileName] else {
            misses += 1
            return nil
        }
        let file = dir.appendingPathComponent(fileName)
        guard FileManager.default.isReadableFile(atPath: file.path) else {
            removeLocked(fileName)
            misses += 1
            return nil
        }
        do {
            let data = try Data(contentsOf: file)
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            entry.lastAccessMs = now
            entries[fileName] = entry
            moveToMostRecentLocked(fileName)
            try? FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: Double(now) / 1000)],
                ofItemAtPath: file.path)
            hits += 1
            return data
        } catch {
            removeLocked(fileName)
            try? FileManager.default.removeItem(at: file)
            misses += 1
            return nil
        }
    }

    /// True when `key` is cached and its file exists (or an
    /// in-flight background write holds it).
    func contains(_ key: String) -> Bool {
        guard enabled else { return false }
        if pendingReader?(key) != nil { return true }
        let fileName = Self.hashedFileName(key)
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[fileName] else { return false }
        let file = dir.appendingPathComponent(entry.fileName)
        if !FileManager.default.isReadableFile(atPath: file.path) {
            removeLocked(fileName)
            return false
        }
        return true
    }

    /// Store `data` under `key` (no-op when disabled, empty,
    /// over the limit, or when the directory cannot be made).
    /// Offers the write to `backgroundWriter` first — when
    /// the background engine accepts it, the write happens
    /// off this thread and this call returns immediately
    /// (trunk `put`); otherwise it falls back to a
    /// synchronous `putImmediate`.
    func put(_ key: String, data: Data, timestampMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        guard enabled, !data.isEmpty else { return }
        if let writer = backgroundWriter, writer(key, data, timestampMs) {
            return
        }
        putImmediate(key, data: data, timestampMs: timestampMs)
    }

    /// Store `data` under `key` synchronously: makes room
    /// first, writes atomically (`.tmp` then rename, copy
    /// fallback), then trims to the limit (trunk
    /// `putImmediate`).
    func putImmediate(_ key: String, data: Data, timestampMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        guard enabled, !data.isEmpty else { return }
        let size = Int64(data.count)
        let fileName = Self.hashedFileName(key)
        lock.lock(); defer { lock.unlock() }
        guard maxBytes > 0, size <= maxBytes else { return }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            return
        }
        if let old = entries.removeValue(forKey: fileName) {
            bytesUsed = max(0, bytesUsed - old.sizeBytes)
            order.removeAll { $0 == fileName }
        }
        _ = trimToSizeLocked(max(0, maxBytes - size))
        let target = dir.appendingPathComponent(fileName)
        let tmp = dir.appendingPathComponent(fileName + ".tmp")
        do {
            try data.write(to: tmp, options: [.atomic])
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            do {
                try FileManager.default.moveItem(at: tmp, to: target)
            } catch {
                try FileManager.default.copyItem(at: tmp, to: target)
                try? FileManager.default.removeItem(at: tmp)
            }
            try? FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: Double(timestampMs) / 1000)],
                ofItemAtPath: target.path)
            entries[fileName] = Entry(fileName: fileName, sizeBytes: size, lastAccessMs: timestampMs)
            order.append(fileName)
            bytesUsed += size
            _ = trimToSizeLocked(maxBytes)
            onBytesWritten?(size)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
        }
    }

    /// Trim to `targetBytes` (LRU first); returns what was
    /// removed (trunk `trimToSize`).
    @discardableResult
    func trimToSize(_ targetBytes: Int64) -> MacPurgeResult {
        lock.lock(); defer { lock.unlock() }
        return trimToSizeLocked(max(0, targetBytes))
    }

    /// Evict the least-recently-used entries until at least
    /// `bytesToFree` bytes have been reclaimed (trunk
    /// `evictOldest`).
    @discardableResult
    func evictOldest(_ bytesToFree: Int64) -> MacPurgeResult {
        if bytesToFree <= 0 { return MacPurgeResult() }
        lock.lock(); defer { lock.unlock() }
        let target = max(0, bytesUsed - bytesToFree)
        return trimToSizeLocked(target)
    }

    /// Purge entries whose last-access timestamp is strictly
    /// older than `cutoffEpochMs` (trunk `purgeOlderThan`).
    @discardableResult
    func purgeOlderThan(_ cutoffEpochMs: Int64) -> MacPurgeResult {
        if cutoffEpochMs <= 0 { return MacPurgeResult() }
        lock.lock(); defer { lock.unlock() }
        var removed = 0
        var freed: Int64 = 0
        var index = 0
        while index < order.count {
            let fileName = order[index]
            guard let entry = entries[fileName] else {
                order.remove(at: index)
                continue
            }
            if entry.lastAccessMs < cutoffEpochMs {
                let file = dir.appendingPathComponent(entry.fileName)
                try? FileManager.default.removeItem(at: file)
                freed += entry.sizeBytes
                removed += 1
                bytesUsed = max(0, bytesUsed - entry.sizeBytes)
                entries.removeValue(forKey: fileName)
                order.remove(at: index)
            } else {
                index += 1
            }
        }
        return MacPurgeResult(filesRemoved: removed, bytesFreed: freed)
    }

    /// Delete every entry and reset the counters.
    func clear() {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll()
        order.removeAll()
        bytesUsed = 0
        hits = 0
        misses = 0
        Self.deleteDirectoryContents(dir)
    }

    // MARK: - Private

    /// Rebuild the entry map from the directory: delete stray
    /// `.tmp` files, ignore non-`.dat` files, insert oldest
    /// last-modified first so the order evicts oldest first.
    private func scanDirectoryLocked() {
        entries.removeAll()
        order.removeAll()
        bytesUsed = 0
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            return
        }
        guard let urls = try? fm.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return
        }
        var scanned: [Entry] = []
        for url in urls {
            let name = url.lastPathComponent
            if name.hasSuffix(".tmp") {
                try? fm.removeItem(at: url)
                continue
            }
            guard name.hasSuffix(".dat") else { continue }
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  let size = values.fileSize,
                  let modified = values.contentModificationDate else { continue }
            scanned.append(Entry(
                fileName: name, sizeBytes: max(0, Int64(size)),
                lastAccessMs: Int64(modified.timeIntervalSince1970 * 1000)))
        }
        scanned.sort { $0.lastAccessMs < $1.lastAccessMs }
        for entry in scanned {
            entries[entry.fileName] = entry
            order.append(entry.fileName)
            bytesUsed += entry.sizeBytes
        }
    }

    /// Evict oldest-first until `bytesUsed <= limit`;
    /// returns what was removed.
    private func trimToSizeLocked(_ limit: Int64) -> MacPurgeResult {
        var removed = 0
        var freed: Int64 = 0
        while bytesUsed > limit, let oldest = order.first {
            guard let entry = entries[oldest] else {
                order.removeFirst()
                continue
            }
            let file = dir.appendingPathComponent(entry.fileName)
            try? FileManager.default.removeItem(at: file)
            freed += entry.sizeBytes
            removed += 1
            bytesUsed = max(0, bytesUsed - entry.sizeBytes)
            entries.removeValue(forKey: oldest)
            order.removeFirst()
        }
        return MacPurgeResult(filesRemoved: removed, bytesFreed: freed)
    }

    /// Drop one entry from the map + order + accounting.
    private func removeLocked(_ fileName: String) {
        if let entry = entries.removeValue(forKey: fileName) {
            bytesUsed = max(0, bytesUsed - entry.sizeBytes)
        }
        order.removeAll { $0 == fileName }
    }

    /// Move `fileName` to the most-recent end of the order.
    private func moveToMostRecentLocked(_ fileName: String) {
        order.removeAll { $0 == fileName }
        order.append(fileName)
    }

    /// The file name for `key`: SHA-256 hex + `.dat` (trunk
    /// `hashedFileName` — same bytes, same names across
    /// platforms).
    static func hashedFileName(_ key: String) -> String {
        let digest = SHA256.hash(data: Data(key.utf8))
        var hex = ""
        hex.reserveCapacity(68)
        for byte in digest {
            hex += String(format: "%02x", byte)
        }
        return hex + ".dat"
    }

    /// Delete every child of `dir` (files and subdirectories),
    /// best-effort, never the directory itself.
    static func deleteDirectoryContents(_ dir: URL) {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        for child in children {
            try? fm.removeItem(at: child)
        }
    }
}

/// Coordinates all persistent disk cache buckets (up to 100
/// GiB total) — trunk `AssetCacheManager`.
final class MacAssetCacheManager {
    static let bytesPerMiB: Int64 = 1024 * 1024
    static let bytesPerGiB: Int64 = 1024 * 1024 * 1024
    static let minTotalCacheMb: Int = 256
    static let defaultTotalCacheMb: Int = 2048 // 2 GiB
    static let maxTotalCacheMb: Int = 100 * 1024 // 100 GiB = 102,400 MiB
    static let maxTotalCacheBytes: Int64 = 100 * bytesPerGiB // 107,374,182,400 bytes

    /// Human-readable bytes (trunk `formatBytes`).
    static func formatBytes(_ bytes: Int64) -> String {
        let v = max(0, bytes)
        if v >= bytesPerGiB {
            return String(format: "%.2f GB", Double(v) / Double(bytesPerGiB))
        }
        if v >= bytesPerMiB {
            return String(format: "%.1f MB", Double(v) / Double(bytesPerMiB))
        }
        if v >= 1024 {
            return String(format: "%.0f KB", Double(v) / 1024.0)
        }
        return "\(v) B"
    }

    /// Human-readable MiB budget (trunk `formatMbBudget`).
    static func formatMbBudget(_ mb: Int) -> String {
        if mb >= 1024 && mb % 1024 == 0 {
            return "\(mb / 1024) GB"
        }
        if mb >= 1024 {
            return String(format: "%.1f GB", Double(mb) / 1024.0)
        }
        return "\(mb) MB"
    }

    private let lock = NSLock()
    private var rootDir: URL
    /// macOS has no external-storage location (D75.4) — the
    /// root is always the Caches directory, so this stays
    /// false; the field exists so the overview shape matches
    /// the trunk's.
    private var externalLocation: Bool = false
    private var totalLimitBytes: Int64
    private var policy: MacDiskSpacePolicy = MacDiskSpacePolicy()
    private var bucketEnabled: [MacCacheBucket: Bool] = [:]
    private let externalBytesProvider: (MacCacheBucket) -> Int64
    private let externalEntryCountProvider: (MacCacheBucket) -> Int
    private let externalClearer: (MacCacheBucket) -> Void
    private let freeSpaceProvider: (URL) -> Int64
    private var totalAutoPurgedFiles: Int = 0
    private var totalAutoPurgedBytes: Int64 = 0
    private var lastAutoPurgeMs: Int64 = 0
    private var lastPurgeReason: MacPurgeReason = .none

    /// The sounds bucket (its own `MacDiskCache`).
    let sounds: MacDiskCache
    /// The textures bucket.
    let textures: MacDiskCache
    /// The meshes/assets bucket.
    let meshesAssets: MacDiskCache
    /// The glTF & PBR assets bucket (cycle 120).
    let gltfAssets: MacDiskCache
    /// The downloads bucket.
    let downloads: MacDiskCache

    init(
        rootDir: URL,
        totalLimitBytes: Int64 = Int64(defaultTotalCacheMb) * bytesPerMiB,
        externalBytesProvider: @escaping (MacCacheBucket) -> Int64 = { _ in 0 },
        externalEntryCountProvider: @escaping (MacCacheBucket) -> Int = { _ in 0 },
        externalClearer: @escaping (MacCacheBucket) -> Void = { _ in },
        freeSpaceProvider: @escaping (URL) -> Int64 = { dir in
            var probe: URL? = dir
            while let p = probe, !FileManager.default.fileExists(atPath: p.path) {
                probe = p.deletingLastPathComponent()
                if probe?.path == p.path { break }
            }
            guard let target = probe,
                  let values = try? target.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
                  let free = values.volumeAvailableCapacityForImportantUsage else {
                return 0
            }
            return max(0, free)
        }
    ) {
        self.rootDir = rootDir
        self.totalLimitBytes = min(max(0, totalLimitBytes), Self.maxTotalCacheBytes)
        self.externalBytesProvider = externalBytesProvider
        self.externalEntryCountProvider = externalEntryCountProvider
        self.externalClearer = externalClearer
        self.freeSpaceProvider = freeSpaceProvider
        for bucket in MacCacheBucket.allCases {
            bucketEnabled[bucket] = true
        }
        try? FileManager.default.createDirectory(at: rootDir, withIntermediateDirectories: true)
        self.sounds = MacDiskCache(directory: rootDir.appendingPathComponent(MacCacheBucket.sounds.dirName, isDirectory: true), maxBytes: 1)
        self.textures = MacDiskCache(directory: rootDir.appendingPathComponent(MacCacheBucket.textures.dirName, isDirectory: true), maxBytes: 1)
        self.meshesAssets = MacDiskCache(directory: rootDir.appendingPathComponent(MacCacheBucket.meshesAssets.dirName, isDirectory: true), maxBytes: 1)
        self.gltfAssets = MacDiskCache(directory: rootDir.appendingPathComponent(MacCacheBucket.gltfAssets.dirName, isDirectory: true), maxBytes: 1)
        self.downloads = MacDiskCache(directory: rootDir.appendingPathComponent(MacCacheBucket.downloads.dirName, isDirectory: true), maxBytes: 1)
        lock.lock()
        defer { lock.unlock() }
        recomputeLimitsLocked()
    }

    /// The disk-backed buckets in the trunk's
    /// `allDiskCaches()` order (downloads, sounds,
    /// meshesAssets, textures, gltfAssets — the streaming
    /// bucket is external-only and is not listed).
    func allDiskCaches() -> [(MacCacheBucket, MacDiskCache)] {
        [
            (.downloads, downloads),
            (.sounds, sounds),
            (.meshesAssets, meshesAssets),
            (.textures, textures),
            (.gltfAssets, gltfAssets),
        ]
    }

    /// The cache root directory.
    func rootDirectory() -> URL {
        lock.lock(); defer { lock.unlock() }
        return rootDir
    }

    /// The total byte limit.
    func totalLimitBytes() -> Int64 {
        lock.lock(); defer { lock.unlock() }
        return totalLimitBytes
    }

    /// The current disk-space policy.
    func diskSpacePolicy() -> MacDiskSpacePolicy {
        lock.lock(); defer { lock.unlock() }
        return policy
    }

    /// Replace the disk-space policy, clamping the ratios
    /// the way the trunk does: high-water 0.50..0.99,
    /// low-water 0.25..high-water (clamped), min-free and
    /// max-age at least 0 (trunk `setDiskSpacePolicy`).
    func setDiskSpacePolicy(_ newPolicy: MacDiskSpacePolicy) {
        lock.lock(); defer { lock.unlock() }
        let highWater = min(max(newPolicy.highWaterRatio, 0.50), 0.99)
        let lowWater = min(max(newPolicy.lowWaterRatio, 0.25), highWater)
        policy = MacDiskSpacePolicy(
            minFreeDiskBytes: max(0, newPolicy.minFreeDiskBytes),
            highWaterRatio: highWater,
            lowWaterRatio: lowWater,
            maxAssetAgeMs: max(0, newPolicy.maxAssetAgeMs),
            autoPurgeEnabled: newPolicy.autoPurgeEnabled)
    }

    /// Set the total limit in MiB (clamped to the trunk's
    /// 0...102400 range).
    func setTotalLimitMb(_ limitMb: Int) {
        setTotalLimitBytes(Int64(min(max(0, limitMb), Self.maxTotalCacheMb)) * Self.bytesPerMiB)
    }

    /// Set the total limit in bytes (clamped to 0...100 GiB).
    func setTotalLimitBytes(_ bytes: Int64) {
        lock.lock(); defer { lock.unlock() }
        totalLimitBytes = min(max(0, bytes), Self.maxTotalCacheBytes)
        recomputeLimitsLocked()
    }

    /// Whether `bucket` is enabled.
    func isBucketEnabled(_ bucket: MacCacheBucket) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return bucketEnabled[bucket] ?? true
    }

    /// Enable/disable a bucket (reallocates its weight; a
    /// disabled bucket's limit becomes 0 and its disk cache
    /// stops serving — entries are NOT deleted).
    func setBucketEnabled(_ bucket: MacCacheBucket, enabled: Bool) {
        lock.lock(); defer { lock.unlock() }
        bucketEnabled[bucket] = enabled
        diskCacheFor(bucket)?.setEnabled(enabled)
        recomputeLimitsLocked()
    }

    /// Move to a new root (per-account switch), clearing the
    /// old root first when asked. macOS has no external
    /// location — `isExternal` is accepted for shape parity
    /// with the trunk and ignored.
    func configureLocation(newRootDir: URL, isExternal: Bool, clearOldLocation: Bool = true) {
        lock.lock(); defer { lock.unlock() }
        externalLocation = false
        if rootDir.path == newRootDir.path { return }
        try? FileManager.default.createDirectory(at: newRootDir, withIntermediateDirectories: true)
        let oldRoot = rootDir
        rootDir = newRootDir
        sounds.switchDirectory(newRootDir.appendingPathComponent(MacCacheBucket.sounds.dirName, isDirectory: true), clearPreviousDir: clearOldLocation)
        textures.switchDirectory(newRootDir.appendingPathComponent(MacCacheBucket.textures.dirName, isDirectory: true), clearPreviousDir: clearOldLocation)
        meshesAssets.switchDirectory(newRootDir.appendingPathComponent(MacCacheBucket.meshesAssets.dirName, isDirectory: true), clearPreviousDir: clearOldLocation)
        gltfAssets.switchDirectory(newRootDir.appendingPathComponent(MacCacheBucket.gltfAssets.dirName, isDirectory: true), clearPreviousDir: clearOldLocation)
        downloads.switchDirectory(newRootDir.appendingPathComponent(MacCacheBucket.downloads.dirName, isDirectory: true), clearPreviousDir: clearOldLocation)
        if clearOldLocation {
            try? FileManager.default.removeItem(at: oldRoot)
        }
        recomputeLimitsLocked()
    }

    /// The byte limit for one bucket (weight share of the
    /// total, reallocated over enabled buckets; 0 when the
    /// bucket is disabled or the total is 0).
    func bucketLimitBytes(_ bucket: MacCacheBucket) -> Int64 {
        lock.lock(); defer { lock.unlock() }
        return bucketLimitBytesLocked(bucket)
    }

    /// Delete one bucket's entries (disk + external).
    func clearBucket(_ bucket: MacCacheBucket) {
        lock.lock(); defer { lock.unlock() }
        diskCacheFor(bucket)?.clear()
        externalClearer(bucket)
        recomputeLimitsLocked()
    }

    /// Delete every bucket's entries (disk + external).
    func clearAll() {
        lock.lock(); defer { lock.unlock() }
        sounds.clear()
        textures.clear()
        meshesAssets.clear()
        gltfAssets.clear()
        downloads.clear()
        for bucket in MacCacheBucket.allCases {
            externalClearer(bucket)
        }
        recomputeLimitsLocked()
    }

    /// The whole-cache overview (per-bucket stats + totals).
    func overview() -> MacCacheOverview {
        lock.lock(); defer { lock.unlock() }
        let buckets = MacCacheBucket.allCases.map { bucket -> MacBucketStats in
            let disk = diskCacheFor(bucket)?.statsSnapshot()
            let extBytes = max(0, externalBytesProvider(bucket))
            let extCount = max(0, externalEntryCountProvider(bucket))
            return MacBucketStats(
                bucket: bucket,
                bytesUsed: (disk?.bytesUsed ?? 0) + extBytes,
                limitBytes: bucketLimitBytesLocked(bucket),
                entryCount: (disk?.entryCount ?? 0) + extCount,
                hits: disk?.hits ?? 0,
                misses: disk?.misses ?? 0,
                enabled: bucketEnabled[bucket] ?? true)
        }
        let totalUsed = buckets.reduce(0) { $0 + $1.bytesUsed }
        let freeDisk = queryFreeDiskBytesLocked()
        let diskPressure = policy.minFreeDiskBytes > 0 && freeDisk < policy.minFreeDiskBytes
        return MacCacheOverview(
            totalBytesUsed: totalUsed,
            totalLimitBytes: totalLimitBytes,
            freeDiskBytes: freeDisk,
            externalLocation: externalLocation,
            rootPath: rootDir.path,
            buckets: buckets,
            minFreeDiskBytes: policy.minFreeDiskBytes,
            autoPurgeEnabled: policy.autoPurgeEnabled,
            diskPressureActive: diskPressure,
            totalAutoPurgedFiles: totalAutoPurgedFiles,
            totalAutoPurgedBytes: totalAutoPurgedBytes,
            lastAutoPurgeMs: lastAutoPurgeMs,
            lastPurgeReason: lastPurgeReason)
    }

    /// Evaluate disk space headroom, the global cache
    /// high-water threshold, and max asset age, purging the
    /// oldest assets in avatar-preserving priority order
    /// when any threshold is crossed (trunk
    /// `autoPurgeIfNeeded`).
    ///
    /// Eviction order preserves avatar-critical caches
    /// (`gltfAssets` and `textures`) longest, reclaiming
    /// `downloads`, `sounds`, and older `meshesAssets`
    /// first. `LOW_DISK_SPACE` wins over high-water as the
    /// reported reason.
    func autoPurgeIfNeeded(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000), forceSweep: Bool = false) -> MacAutoPurgeSummary {
        lock.lock(); defer { lock.unlock() }
        let currentPolicy = policy
        let freeDisk = queryFreeDiskBytesLocked()
        let diskPressure = currentPolicy.minFreeDiskBytes > 0 && freeDisk < currentPolicy.minFreeDiskBytes
        if !currentPolicy.autoPurgeEnabled && !forceSweep {
            return MacAutoPurgeSummary(diskPressureActive: diskPressure)
        }

        var reclaimed = MacPurgeResult()
        var reason: MacPurgeReason = .none

        // 1. Stale age sweep: evict untouched assets older
        // than maxAssetAgeMs across all buckets.
        if currentPolicy.maxAssetAgeMs > 0 {
            let cutoff = nowMs - currentPolicy.maxAssetAgeMs
            if cutoff > 0 {
                for (_, cache) in allDiskCaches() {
                    reclaimed = reclaimed + cache.purgeOlderThan(cutoff)
                }
                if reclaimed.filesRemoved > 0 {
                    reason = .staleAge
                }
            }
        }

        // 2. Low free disk space threshold: reclaim enough
        // bytes to restore minFreeDiskBytes + a safety
        // headroom (minFree/6, at most 128 MiB).
        let afterAgeFreeDisk = queryFreeDiskBytesLocked()
        let liveFreeDisk = max(afterAgeFreeDisk, freeDisk + reclaimed.bytesFreed)
        if currentPolicy.minFreeDiskBytes > 0 && liveFreeDisk < currentPolicy.minFreeDiskBytes {
            let safetyHeadroom = min(currentPolicy.minFreeDiskBytes / 6, 128 * Self.bytesPerMiB)
            let bytesNeeded = max(0, currentPolicy.minFreeDiskBytes + safetyHeadroom - liveFreeDisk)
            let freedForDisk = purgeOldestAcrossBucketsLocked(bytesNeeded)
            reclaimed = reclaimed + freedForDisk
            if freedForDisk.filesRemoved > 0 {
                reason = .lowDiskSpace
            }
        }

        // 3. Cache budget high-water mark: when total usage
        // reaches highWaterRatio (or forceSweep), trim oldest
        // assets down to lowWaterRatio so subsequent avatar
        // bursts never stall.
        let totalUsedNow = totalBytesUsedLocked()
        let highWaterBytes = Int64((Double(totalLimitBytes) * Double(currentPolicy.highWaterRatio)).rounded())
        let lowWaterBytes = Int64((Double(totalLimitBytes) * Double(currentPolicy.lowWaterRatio)).rounded())
        if totalLimitBytes > 0 && (totalUsedNow > highWaterBytes || (forceSweep && totalUsedNow > lowWaterBytes)) {
            let overflow = max(0, totalUsedNow - lowWaterBytes)
            let freedForBudget = purgeOldestAcrossBucketsLocked(overflow)
            reclaimed = reclaimed + freedForBudget
            if freedForBudget.filesRemoved > 0 && reason != .lowDiskSpace {
                reason = (forceSweep && totalUsedNow <= highWaterBytes)
                    ? .manualMaintenance
                    : .cacheHighWater
            }
        }

        if reclaimed.filesRemoved > 0 {
            totalAutoPurgedFiles += reclaimed.filesRemoved
            totalAutoPurgedBytes += reclaimed.bytesFreed
            lastAutoPurgeMs = nowMs
            lastPurgeReason = reason
        }

        let finalFree = max(queryFreeDiskBytesLocked(), freeDisk + reclaimed.bytesFreed)
        return MacAutoPurgeSummary(
            filesRemoved: reclaimed.filesRemoved,
            bytesFreed: reclaimed.bytesFreed,
            reason: reason,
            timestampMs: reclaimed.filesRemoved > 0 ? nowMs : 0,
            diskPressureActive: currentPolicy.minFreeDiskBytes > 0 && finalFree < currentPolicy.minFreeDiskBytes)
    }

    /// Enforce the global budget: recompute limits, then
    /// purge oldest-first in avatar-preserving priority
    /// order until the global usage fits (trunk
    /// `enforceGlobalBudget`).
    func enforceGlobalBudget() {
        lock.lock(); defer { lock.unlock() }
        recomputeLimitsLocked()
        let overflow = max(0, totalBytesUsedLocked() - totalLimitBytes)
        if overflow <= 0 { return }
        _ = purgeOldestAcrossBucketsLocked(overflow)
    }

    // MARK: - Private

    /// Reclaim `bytesToFree` across the disk buckets in
    /// purge-priority order (downloads first, glTF last).
    private func purgeOldestAcrossBucketsLocked(_ bytesToFree: Int64) -> MacPurgeResult {
        if bytesToFree <= 0 { return MacPurgeResult() }
        var remaining = bytesToFree
        var total = MacPurgeResult()
        let ordered = allDiskCaches().sorted { $0.0.purgePriority < $1.0.purgePriority }
        for (_, cache) in ordered {
            if remaining <= 0 { break }
            let used = cache.bytesUsed()
            if used <= 0 { continue }
            let take = min(used, remaining)
            let res = cache.evictOldest(take)
            total = total + res
            remaining = max(0, remaining - res.bytesFreed)
        }
        return total
    }

    private func totalBytesUsedLocked() -> Int64 {
        MacCacheBucket.allCases.reduce(0 as Int64) { total, bucket in
            let diskUsed = diskCacheFor(bucket)?.bytesUsed() ?? 0
            return total + diskUsed + max(0, externalBytesProvider(bucket))
        }
    }

    private func queryFreeDiskBytesLocked() -> Int64 {
        max(0, freeSpaceProvider(rootDir))
    }

    private func recomputeLimitsLocked() {
        sounds.setMaxBytes(bucketLimitBytesLocked(.sounds))
        textures.setMaxBytes(bucketLimitBytesLocked(.textures))
        meshesAssets.setMaxBytes(bucketLimitBytesLocked(.meshesAssets))
        gltfAssets.setMaxBytes(bucketLimitBytesLocked(.gltfAssets))
        downloads.setMaxBytes(bucketLimitBytesLocked(.downloads))
    }

    private func bucketLimitBytesLocked(_ bucket: MacCacheBucket) -> Int64 {
        if bucketEnabled[bucket] == false || totalLimitBytes <= 0 { return 0 }
        let activeWeight = MacCacheBucket.allCases
            .filter { bucketEnabled[$0] != false }
            .reduce(0.0) { $0 + $1.weight }
        if activeWeight <= 0 { return 0 }
        let raw = (Double(totalLimitBytes) * bucket.weight) / activeWeight
        return min(max(0, Int64(raw.rounded())), totalLimitBytes)
    }

    private func diskCacheFor(_ bucket: MacCacheBucket) -> MacDiskCache? {
        switch bucket {
        case .sounds: return sounds
        case .textures: return textures
        case .meshesAssets: return meshesAssets
        case .gltfAssets: return gltfAssets
        case .downloads: return downloads
        case .streaming: return nil
        }
    }
}

/// A caching HTTP layer backed by a `MacDiskCache` for
/// idempotent `GET` downloads (trunk `CachingHttp`).
///
/// Stateful/real-time endpoints (login, EventQueueGet
/// long-polls, ExtEnvironment parcel weather, voice
/// signaling, and any `POST` call) explicitly bypass the
/// cache so live simulator state is never served stale.
/// The transport is an injected async closure — the session
/// cycle supplies the base `Http` call (or a `URLSession`
/// fetch); this type owns only the cache decision, never the
/// socket.
struct MacCachingHttp {
    /// One fetched response: the HTTP status + body. `ok`
    /// is 200..<300, the trunk's `HttpResponse.ok`.
    struct Response: Equatable {
        var status: Int
        var body: Data
        var ok: Bool { (200..<300).contains(status) }
    }

    /// The injected transport: (method, url, headers, body,
    /// timeoutMs) -> response. `body` is nil for GET. Throws
    /// on transport failure.
    typealias Fetch = (String, String, [String: String], Data?, Int) async throws -> Response

    private let diskCache: MacDiskCache
    private let keyPrefix: String
    private let maxCacheableEntryBytes: Int

    init(
        diskCache: MacDiskCache,
        keyPrefix: String = "http_get:",
        maxCacheableEntryBytes: Int = 32 * 1024 * 1024
    ) {
        self.diskCache = diskCache
        self.keyPrefix = keyPrefix
        self.maxCacheableEntryBytes = maxCacheableEntryBytes
    }

    /// `GET` with the cache in front: a cacheable GET serves
    /// from disk when present, stores a fresh 200 response
    /// when it is non-empty and under the per-entry cap.
    func get(
        _ url: String,
        headers: [String: String] = [:],
        timeoutMs: Int,
        fetch: Fetch
    ) async throws -> Response {
        let cacheable = Self.isCacheableGet(url, headers: headers)
        let cacheKey = keyPrefix + url
        if cacheable, let cached = diskCache.get(cacheKey) {
            return Response(status: 200, body: cached)
        }
        let response = try await fetch("GET", url, headers, nil, timeoutMs)
        if cacheable && response.ok && !response.body.isEmpty
            && response.body.count <= maxCacheableEntryBytes {
            diskCache.put(cacheKey, data: response.body)
        }
        return response
    }

    /// `POST` always bypasses the cache (trunk `post`) — the
    /// body + content type pass straight through to the
    /// transport.
    func post(
        _ url: String,
        body: Data,
        contentType: String,
        headers: [String: String] = [:],
        timeoutMs: Int,
        fetch: Fetch
    ) async throws -> Response {
        var merged = headers
        merged["Content-Type"] = contentType
        return try await fetch("POST", url, merged, body, timeoutMs)
    }

    /// The cacheability rule (trunk `isCacheableGet`,
    /// unchanged): `Cache-Control: no-store` opts out;
    /// only `http(s)` URLs; live grid RPCs, event queues,
    /// parcel weather, search-adjacent `get_grid_info`, and
    /// voice provision/signal/moderation never cache.
    static func isCacheableGet(_ url: String, headers: [String: String]) -> Bool {
        if let control = headers["Cache-Control"],
           control.localizedCaseInsensitiveContains("no-store") {
            return false
        }
        let lower = url.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") { return false }
        if lower.contains("eventqueue") { return false }
        if lower.contains("extenvironment") { return false }
        if lower.contains("parcel_id=") && lower.contains("environment") { return false }
        if lower.contains("get_grid_info") { return false }
        if lower.contains("voice")
            && (lower.contains("provision") || lower.contains("signal") || lower.contains("moderation")) {
            return false
        }
        return true
    }
}

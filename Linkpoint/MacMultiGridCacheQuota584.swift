// Mirror cycle 584 — global multi-grid cache quota and
// tiered purge, macOS translation of the newest
// substantive Android landing in 764e98e0..3bce7eca:
// merge 3bce7eca, PR #677 "global multi-grid quota
// tiered purge" (7 files +802/-44). Merged to Android
// main; no shipped-build claim is made here. PR #619
// (login draft / language a11y) remains owed its own
// cycle; it is not folded into this chunk.
//
// Android semantics, exactly: the total cache limit is
// a GLOBAL budget across every per-grid namespace
// (<base>/grids/<gridKey>), not a per-grid allowance.
// The overview reports activeGridKey, allGridsBytesUsed
// (active managed+external bytes plus every inactive
// grid directory) and cachedGridCount (populated
// grids, floored at 1). autoPurgeIfNeeded runs, in
// order: (1) stale-age sweep — inactive-grid files
// then active buckets, mtime strictly older than
// now-maxAssetAgeMs (default 14 d, 0 disables);
// (2) low-disk reclaim — when free space is below
// minFreeDiskBytes (default 512 MiB), reclaim enough
// to restore it plus a safety headroom of
// min(minFree/6, 128 MiB); (3) global high-water —
// when all-grids usage exceeds highWaterRatio (0.90)
// of the limit, or a forced sweep finds it above
// lowWaterRatio (0.75), trim down to low water.
// enforceGlobalBudget trims any all-grids overflow
// above the limit itself. Reclaim is 3-tier: tier 1
// oldest files of INACTIVE grids first (least-
// recently-modified grid first, then bucket purge
// priority downloads 0 < sounds 1 < streaming 2 <
// meshes 3 < textures 4 < glTF 5, oldest file first
// inside a bucket, unknown dirs/files last); tier 2
// active-grid external caches (downloads_http/coil,
// streaming) in purge-priority order; tier 3 active
// managed buckets in purge-priority order. Avatar-
// critical textures/glTF survive longest. Reason
// precedence: lowDiskSpace > cacheHighWater /
// manualMaintenance (forced, at/below high water) >
// staleAge. Auto-purge totals/last-run are recorded
// only when files were actually removed.
//
// Credited, not redone: MacDiskCache.swift already
// carries MacCacheBucket (weights + purge priorities),
// MacDiskSpacePolicy, MacPurgeResult/Reason/Summary
// and a single-root MacAssetCacheManager with its own
// autoPurgeIfNeeded/enforceGlobalBudget;
// MacStreamingCacheController owns the external
// streaming/downloads caches; MacCacheSettings owns
// the Settings pane. What macOS lacked is the
// multi-grid part: all-grids accounting, inactive-
// grid tier-1 reclaim, and high-water measured
// across grids. This file is that policy only; live
// wiring into the manager is catch-up G-584-mac-1.
//
// macOS parameters (mouse + keyboard, multi-window
// resizable, menu bar; Swift + SwiftUI, Filament/
// Metal; never an iOS/Android copy): macOS can hold
// several windows, so protection is a SET of grid
// keys open in any window — a grid another window is
// using is never tier-1 prey, where Android protects
// only its one active grid. Cache lives in the app
// sandbox Caches container; free space is the volume
// value (URLResourceValues), not Android storage
// stats. The Settings window shows the all-grids
// total + grid count and offers the forced sweep as
// a menu command; sweeps run at utility QoS and
// never block a window. No touch, no safe area.
//
// Defects not copied: Android's switchGrid does not
// take the purge lock, so a grid can become active
// mid-purge and still be deleted as "inactive" —
// here the plan snapshots the protected set and a
// generation, and execution must abort tier 1 if
// either changed. Android walks whole inactive trees
// repeatedly (size, mtime, file order) and follows
// whatever it finds — here candidates are regular
// files only, symlinks are refused, and every path
// must stay under the grids root. Android sorts
// same-mtime files unstably; here ties break by path
// so plans are deterministic. No Xcode here —
// UNVERIFIED-ON-APPLE.

import Foundation

/// One candidate file in a grid namespace. `bucket`
/// is nil for unknown dirs/files, which purge last.
struct MacCacheCandidate584: Equatable {
    var gridKey: String
    var relativePath: String
    var bucket: MacCacheBucket?
    var sizeBytes: Int64
    var modifiedMs: Int64
    var isRegularFile: Bool = true
    var isSymlink: Bool = false

    var purgePriority: Int { bucket?.purgePriority ?? Int.max }
}

/// One grid namespace as scanned under `grids/`.
struct MacGridCacheSnapshot584: Equatable {
    var gridKey: String
    /// Latest file mtime; the grid directory's own
    /// mtime when empty (Android's rule).
    var lastModifiedMs: Int64
    var files: [MacCacheCandidate584]

    var bytesUsed: Int64 {
        files.reduce(Int64(0)) { $0 + max(0, $1.sizeBytes) }
    }
    var isPopulated: Bool { bytesUsed > 0 }
}

enum MacCachePurgeTier584: Int, Equatable {
    case inactiveGrids = 1
    case activeExternal = 2
    case activeManaged = 3
}

struct MacCachePurgeStep584: Equatable {
    var tier: MacCachePurgeTier584
    var candidate: MacCacheCandidate584
}

struct MacMultiGridQuotaPlan584: Equatable {
    var allGridsBytesUsed: Int64
    var cachedGridCount: Int
    var bytesToReclaim: Int64
    var reason: MacPurgeReason
    var steps: [MacCachePurgeStep584]
    /// Protected-set generation the plan was made
    /// against; execution aborts tier 1 if it moved.
    var generation: Int64

    var projectedBytesFreed: Int64 {
        steps.reduce(Int64(0)) { $0 + max(0, $1.candidate.sizeBytes) }
    }
}

enum MacMultiGridCacheQuota584 {
    static let gridsDirName = "grids"
    static let bytesPerMiB: Int64 = 1024 * 1024
    static let maxSafetyHeadroomBytes: Int64 = 128 * bytesPerMiB

    /// All-grids accounting (Android overview fields):
    /// every grid's bytes; populated-grid count floored
    /// at 1 even when the cache is empty.
    static func accounting(
        grids: [MacGridCacheSnapshot584]
    ) -> (allGridsBytesUsed: Int64, cachedGridCount: Int) {
        let total = grids.reduce(Int64(0)) { $0 + $1.bytesUsed }
        let populated = grids.filter(\.isPopulated).count
        return (total, max(1, populated))
    }

    /// Safety headroom for the low-disk trigger:
    /// min(minFree/6, 128 MiB).
    static func safetyHeadroom(minFreeDiskBytes: Int64) -> Int64 {
        min(max(0, minFreeDiskBytes) / 6, maxSafetyHeadroomBytes)
    }

    /// Bytes the three triggers ask to reclaim, with
    /// Android's reason precedence. Stale-age files
    /// are selected separately by `staleSteps`; this
    /// covers the byte-target triggers (low disk,
    /// high water / forced sweep, hard overflow).
    static func byteTarget(
        allGridsBytesUsed: Int64,
        totalLimitBytes: Int64,
        freeDiskBytes: Int64,
        policy: MacDiskSpacePolicy,
        forceSweep: Bool,
        enforceHardLimit: Bool = false
    ) -> (bytes: Int64, reason: MacPurgeReason) {
        if enforceHardLimit {
            let overflow = allGridsBytesUsed - totalLimitBytes
            return overflow > 0 && totalLimitBytes > 0
                ? (overflow, .cacheHighWater) : (0, .none)
        }
        if policy.minFreeDiskBytes > 0,
           freeDiskBytes < policy.minFreeDiskBytes {
            let need = policy.minFreeDiskBytes
                + safetyHeadroom(minFreeDiskBytes: policy.minFreeDiskBytes)
                - freeDiskBytes
            return (max(0, need), .lowDiskSpace)
        }
        guard totalLimitBytes > 0 else { return (0, .none) }
        let high = Int64((Double(totalLimitBytes)
            * Double(policy.highWaterRatio)).rounded())
        let low = Int64((Double(totalLimitBytes)
            * Double(policy.lowWaterRatio)).rounded())
        if allGridsBytesUsed > high {
            return (allGridsBytesUsed - low, .cacheHighWater)
        }
        if forceSweep, allGridsBytesUsed > low {
            return (allGridsBytesUsed - low, .manualMaintenance)
        }
        return (0, .none)
    }

    /// Stale-age selection: inactive grids first, then
    /// protected (open-window) grids, mtime strictly
    /// older than the cutoff. Disabled at maxAge 0 or
    /// a non-positive cutoff, as on Android.
    static func staleSteps(
        grids: [MacGridCacheSnapshot584],
        protectedGridKeys: Set<String>,
        nowMs: Int64,
        policy: MacDiskSpacePolicy
    ) -> [MacCachePurgeStep584] {
        guard policy.maxAssetAgeMs > 0 else { return [] }
        let cutoff = nowMs - policy.maxAssetAgeMs
        guard cutoff > 0 else { return [] }
        let ordered = grids.sorted {
            let aProtected = protectedGridKeys.contains($0.gridKey)
            let bProtected = protectedGridKeys.contains($1.gridKey)
            if aProtected != bProtected { return !aProtected }
            if $0.lastModifiedMs != $1.lastModifiedMs {
                return $0.lastModifiedMs < $1.lastModifiedMs
            }
            return $0.gridKey < $1.gridKey
        }
        var steps: [MacCachePurgeStep584] = []
        for grid in ordered {
            let tier: MacCachePurgeTier584 =
                protectedGridKeys.contains(grid.gridKey)
                ? .activeManaged : .inactiveGrids
            for file in orderedFiles(grid.files)
            where file.modifiedMs < cutoff && isSafe(file) {
                steps.append(MacCachePurgeStep584(
                    tier: tier, candidate: file))
            }
        }
        return steps
    }

    /// The 3-tier byte-target plan. Tier 1: inactive
    /// grids, least-recently-modified first. Tier 2:
    /// caller-supplied active external candidates in
    /// purge-priority order. Tier 3: protected grids'
    /// managed files in purge-priority order. Selection
    /// stops as soon as the target is met; the last
    /// file may overshoot, as on Android.
    static func plan(
        grids: [MacGridCacheSnapshot584],
        protectedGridKeys: Set<String>,
        activeExternal: [MacCacheCandidate584],
        bytesToReclaim: Int64,
        reason: MacPurgeReason,
        generation: Int64
    ) -> MacMultiGridQuotaPlan584 {
        let acct = accounting(grids: grids)
        var steps: [MacCachePurgeStep584] = []
        var remaining = bytesToReclaim
        func take(_ tier: MacCachePurgeTier584,
                  _ files: [MacCacheCandidate584]) {
            for file in files where remaining > 0 && isSafe(file) {
                steps.append(MacCachePurgeStep584(
                    tier: tier, candidate: file))
                remaining -= max(0, file.sizeBytes)
            }
        }
        if remaining > 0 {
            let inactive = grids
                .filter { !protectedGridKeys.contains($0.gridKey) }
                .sorted {
                    if $0.lastModifiedMs != $1.lastModifiedMs {
                        return $0.lastModifiedMs < $1.lastModifiedMs
                    }
                    return $0.gridKey < $1.gridKey
                }
            for grid in inactive where remaining > 0 {
                take(.inactiveGrids, orderedFiles(grid.files))
            }
        }
        if remaining > 0 {
            take(.activeExternal, orderedFiles(activeExternal))
        }
        if remaining > 0 {
            let activeFiles = grids
                .filter { protectedGridKeys.contains($0.gridKey) }
                .flatMap(\.files)
            take(.activeManaged, orderedFiles(activeFiles))
        }
        return MacMultiGridQuotaPlan584(
            allGridsBytesUsed: acct.allGridsBytesUsed,
            cachedGridCount: acct.cachedGridCount,
            bytesToReclaim: max(0, bytesToReclaim),
            reason: bytesToReclaim > 0 ? reason : .none,
            steps: steps,
            generation: generation)
    }

    /// Execution guard for the switch-mid-purge race:
    /// tier 1 may run only if the protected set and
    /// generation are exactly what the plan assumed.
    static func tierOneStillValid(
        plan: MacMultiGridQuotaPlan584,
        currentProtectedGridKeys: Set<String>,
        plannedProtectedGridKeys: Set<String>,
        currentGeneration: Int64
    ) -> Bool {
        currentGeneration == plan.generation
            && currentProtectedGridKeys == plannedProtectedGridKeys
    }

    /// Bucket purge-priority, then oldest first, then
    /// path — deterministic where Android is not.
    static func orderedFiles(
        _ files: [MacCacheCandidate584]
    ) -> [MacCacheCandidate584] {
        files.sorted {
            if $0.purgePriority != $1.purgePriority {
                return $0.purgePriority < $1.purgePriority
            }
            if $0.modifiedMs != $1.modifiedMs {
                return $0.modifiedMs < $1.modifiedMs
            }
            return $0.relativePath < $1.relativePath
        }
    }

    /// Regular files only, no symlinks, no path escape
    /// out of the grids root.
    static func isSafe(_ file: MacCacheCandidate584) -> Bool {
        guard file.isRegularFile, !file.isSymlink else { return false }
        let path = file.relativePath
        return !path.hasPrefix("/")
            && !path.split(separator: "/").contains("..")
    }

    /// Settings-window overview line (menu-bar /
    /// Settings parameters, not a touch list row).
    static func overviewLine(
        plan: MacMultiGridQuotaPlan584,
        totalLimitBytes: Int64
    ) -> String {
        let used = MacDiskCache.formatBytes(plan.allGridsBytesUsed)
        let limit = MacDiskCache.formatBytes(totalLimitBytes)
        let grids = plan.cachedGridCount == 1
            ? "1 grid" : "\(plan.cachedGridCount) grids"
        return "\(used) of \(limit) across \(grids)"
    }
}

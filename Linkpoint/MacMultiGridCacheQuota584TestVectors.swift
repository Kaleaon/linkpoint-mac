// Golden checks for mirror cycle 584 (Android PR
// #677 global multi-grid cache quota, merge 3bce7eca).
// Pure data + self-check; mirrored by the python
// replica run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacMultiGridCacheQuota584TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias Q = MacMultiGridCacheQuota584
        func file(_ grid: String, _ path: String,
                  _ bucket: MacCacheBucket?, _ size: Int64,
                  _ mtime: Int64) -> MacCacheCandidate584 {
            MacCacheCandidate584(gridKey: grid,
                                 relativePath: path,
                                 bucket: bucket,
                                 sizeBytes: size,
                                 modifiedMs: mtime)
        }
        let mib = Q.bytesPerMiB
        let policy = MacDiskSpacePolicy()

        // Accounting: all grids summed, count floored.
        let empty = Q.accounting(grids: [])
        check(empty.allGridsBytesUsed == 0
              && empty.cachedGridCount == 1, "acct-empty")
        let active = MacGridCacheSnapshot584(
            gridKey: "agni", lastModifiedMs: 900,
            files: [file("agni", "textures/a.dat",
                         .textures, 100, 900)])
        let old = MacGridCacheSnapshot584(
            gridKey: "osgrid", lastModifiedMs: 100,
            files: [
                file("osgrid", "gltf_assets/g.dat",
                     .gltfAssets, 50, 90),
                file("osgrid", "downloads/d.dat",
                     .downloads, 40, 80),
                file("osgrid", "mystery/x.dat", nil, 10, 70),
            ])
        let newer = MacGridCacheSnapshot584(
            gridKey: "kitely", lastModifiedMs: 500,
            files: [file("kitely", "sounds/s.dat",
                         .sounds, 30, 500)])
        let acct = Q.accounting(grids: [active, old, newer])
        check(acct.allGridsBytesUsed == 230
              && acct.cachedGridCount == 3, "acct-sum")

        // Safety headroom: min(minFree/6, 128 MiB).
        check(Q.safetyHeadroom(minFreeDiskBytes: 512 * mib)
              == 512 * mib / 6, "headroom-sixth")
        check(Q.safetyHeadroom(minFreeDiskBytes: 4096 * mib)
              == 128 * mib, "headroom-cap")

        // Byte targets: low disk beats high water.
        let limit: Int64 = 1000
        var target = Q.byteTarget(
            allGridsBytesUsed: 950, totalLimitBytes: limit,
            freeDiskBytes: 100 * mib, policy: policy,
            forceSweep: false)
        check(target.reason == .lowDiskSpace
              && target.bytes == 512 * mib
                  + 512 * mib / 6 - 100 * mib, "target-lowdisk")
        target = Q.byteTarget(
            allGridsBytesUsed: 950, totalLimitBytes: limit,
            freeDiskBytes: 4096 * mib, policy: policy,
            forceSweep: false)
        check(target.reason == .cacheHighWater
              && target.bytes == 200, "target-highwater")
        target = Q.byteTarget(
            allGridsBytesUsed: 800, totalLimitBytes: limit,
            freeDiskBytes: 4096 * mib, policy: policy,
            forceSweep: false)
        check(target.bytes == 0 && target.reason == .none,
              "target-none")
        target = Q.byteTarget(
            allGridsBytesUsed: 800, totalLimitBytes: limit,
            freeDiskBytes: 4096 * mib, policy: policy,
            forceSweep: true)
        check(target.reason == .manualMaintenance
              && target.bytes == 50, "target-manual")
        target = Q.byteTarget(
            allGridsBytesUsed: 1200, totalLimitBytes: limit,
            freeDiskBytes: 4096 * mib, policy: policy,
            forceSweep: false, enforceHardLimit: true)
        check(target.bytes == 200, "target-hard")

        // Tier 1 first: oldest inactive grid, bucket
        // priority inside it, unknown last; protected
        // (open-window) grids are never tier 1.
        let external = [file("agni", "streaming/e.dat",
                             .streaming, 25, 850)]
        var plan = Q.plan(
            grids: [active, old, newer],
            protectedGridKeys: ["agni"],
            activeExternal: external,
            bytesToReclaim: 45, reason: .cacheHighWater,
            generation: 7)
        check(plan.steps.map(\.candidate.relativePath)
              == ["downloads/d.dat", "gltf_assets/g.dat"],
              "tier1-order")
        check(plan.steps.allSatisfy { $0.tier == .inactiveGrids },
              "tier1-only")
        check(plan.projectedBytesFreed == 90, "tier1-overshoot")

        // A second open window protects its grid too.
        plan = Q.plan(
            grids: [active, old, newer],
            protectedGridKeys: ["agni", "osgrid"],
            activeExternal: external,
            bytesToReclaim: 30, reason: .cacheHighWater,
            generation: 7)
        check(plan.steps.map(\.candidate.gridKey) == ["kitely"],
              "multiwindow-protect")

        // Tiers 2 then 3 when inactive grids run out.
        plan = Q.plan(
            grids: [active, old, newer],
            protectedGridKeys: ["agni"],
            activeExternal: external,
            bytesToReclaim: 10_000, reason: .lowDiskSpace,
            generation: 7)
        let tiers = plan.steps.map(\.tier.rawValue)
        check(tiers == tiers.sorted(), "tier-sequence")
        check(plan.steps.last?.candidate.relativePath
              == "textures/a.dat", "tier3-last")

        // Symlinks / escapes / non-regular are refused.
        var bad = file("osgrid", "../escape.dat",
                       .downloads, 999, 1)
        check(!Q.isSafe(bad), "safe-escape")
        bad = file("osgrid", "downloads/link.dat",
                   .downloads, 999, 1)
        bad.isSymlink = true
        check(!Q.isSafe(bad), "safe-symlink")

        // Stale sweep: strictly older than cutoff,
        // inactive before protected.
        let now: Int64 = 100 * 24 * 60 * 60 * 1000
        let stale = Q.staleSteps(
            grids: [active, old],
            protectedGridKeys: ["agni"],
            nowMs: now, policy: policy)
        check(stale.count == 3
              && stale.allSatisfy { $0.tier == .inactiveGrids },
              "stale-inactive")
        var noAge = policy
        noAge.maxAssetAgeMs = 0
        check(Q.staleSteps(grids: [old],
                           protectedGridKeys: [],
                           nowMs: now, policy: noAge).isEmpty,
              "stale-disabled")

        // Generation guard for the switch-mid-purge race.
        check(Q.tierOneStillValid(
            plan: plan, currentProtectedGridKeys: ["agni"],
            plannedProtectedGridKeys: ["agni"],
            currentGeneration: 7), "gen-valid")
        check(!Q.tierOneStillValid(
            plan: plan, currentProtectedGridKeys: ["agni", "osgrid"],
            plannedProtectedGridKeys: ["agni"],
            currentGeneration: 7), "gen-moved")
        check(!Q.tierOneStillValid(
            plan: plan, currentProtectedGridKeys: ["agni"],
            plannedProtectedGridKeys: ["agni"],
            currentGeneration: 8), "gen-stale")

        return failed
    }
}

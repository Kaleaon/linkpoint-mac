# Mirror cycle 584 (macOS) — global multi-grid cache quota + tiered purge

Android source: merge `3bce7eca`, PR #677 "global
multi-grid quota tiered purge" — the newest substantive
landing in `764e98e0..3bce7eca` (161 commits, mostly
Stitch merges; the tip merge is the newest substantive
one). Merged to Android main; no shipped-build claim.
PR #619 (login draft / language a11y) remains owed its
own cycle.

## Semantics mirrored

- The total cache limit is a global budget across every
  per-grid namespace (`grids/<gridKey>`), not per-grid.
- Overview accounting: `allGridsBytesUsed`,
  `cachedGridCount` (populated, floored at 1),
  active grid key.
- Triggers in order: stale-age sweep (14 d default,
  inactive first), low-disk reclaim (512 MiB floor +
  min(minFree/6, 128 MiB) headroom), global high-water
  0.90 → trim to low-water 0.75; forced sweep above
  low water = manual maintenance; hard overflow trim.
- 3-tier reclaim: inactive grids (least-recently-
  modified first, bucket purge priority inside) →
  active external caches → active managed buckets.
  Textures/glTF (avatar-critical) survive longest.

## macOS translation

Multi-window: protection is the set of grids open in
any window, not one active grid. Sandbox Caches
container, volume free-space value, Settings-window
overview line + menu-command forced sweep, utility-QoS
sweeps. Credited: `MacDiskCache.swift` (buckets,
policy, single-root manager), `MacStreamingCacheController`,
`MacCacheSettings` — not duplicated.

## Defects not copied

Android `switchGrid` does not take the purge lock, so a
grid becoming active mid-purge can still be deleted as
inactive — here plans snapshot the protected set +
generation and tier 1 aborts if either moved. Repeated
whole-tree walks and symlink/escape exposure — here
regular files only, symlinks refused, paths confined.
Unstable same-mtime ordering — deterministic path ties.

## Verification

`swift_balance` ([], 0) on both new files via
`vectors.py` import; python replica of headroom /
water-mark / tier-order math PASS. No Xcode on this
VM — **UNVERIFIED-ON-APPLE**.

Catch-up: G-584-mac-1 live wiring (manager scan of
`grids/`, protected-set from open windows, Settings
overview + sweep command, execution of plans);
G-584-mac-2 Xcode/Appetize. PR #619 still owed.

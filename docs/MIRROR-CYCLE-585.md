# Mirror cycle 585 (macOS) — bounded session caches

Android source: merge `73d869cb`, PR #676 "bound anim
cache, session maps, texture hints" — the newest
landing on Android main. Merged; no shipped-build
claim. PR #619 remains owed its own cycle.

## Semantics mirrored

- Session maps become access-ordered LRU collections
  with hard caps: object properties / owners /
  group-owned 4096 each, requested object props 8192,
  landmark assets 512, known / requested names 8192,
  group / requested group names 2048. Reads refresh
  recency; snapshots are taken under the mutation lock.
  Region change resets object metadata + requested
  props, known names survive.
- Animation cache byte bound: 8 MiB default, estimator
  128 + 2*emote chars; per joint 64 + 2*name chars +
  48/rotation + 48/position key; per constraint
  128 + 2*(source+target chars).
- Texture hints prune once every hinted colour space
  is resident-full (media counts), only on non-deferred
  frames; evicting the last non-media resident drops
  the hints.

## macOS translation

Per-window session state (multi-window: aggregate
bound is windows x cap, closing a window releases its
set, no cross-window eviction); per-window renderer
hints. Credited: `MacViewerSession`, `MacDiskCache`
+ cycle-584 multi-grid quota, `MacSharedTextureStreamer`,
`TextureEviction` — not duplicated.

## Defects not copied

Android's reset clears published known names but not
the backing map (group names never clear) — here
backing and published state reset together. Non-
positive caps clamp to 1; the estimator saturates
instead of overflowing; an animation larger than the
whole budget is refused rather than flushing the cache.

## Verification

`swift_balance` ([], 0) on both new files via
`vectors.py` import; python replica of LRU order /
estimator / eviction-plan / hint-prune math PASS.
No Xcode on this VM — **UNVERIFIED-ON-APPLE**.

Catch-up: G-585-mac-1 live wiring (session maps,
anim cache admission, hint pruning in the texture
coordinator); G-585-mac-2 Xcode/Appetize. PR #619
still owed; #487 gyro already closed cycle 575.

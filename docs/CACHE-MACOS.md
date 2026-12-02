# Streaming cache — macOS

Mirror cycle 75 (Dec 2, 2026). Swift mirror of the Android
trunk's streaming-cache infrastructure landed in
Kaleaon/Linkpoint-Android remote main `5de41303`
(2026-12-02T20:00:31Z, parent `4917ec97`, tree
`d08e7ac7bb9aa3ccaa54d99bafe6a410260e466c` — "feat:
implement streaming cache infrastructure").

## What landed

| Trunk source | Blob | macOS mirror |
|---|---|---|
| `core/cache/DiskByteCache.kt` | `0ae17083…` | `Linkpoint/MacDiskCache.swift` — `MacDiskCache` + `MacAssetCacheManager` + `MacCacheBucket` + `MacCachePaths` |
| `core/cache/CachingHttp.kt` | `1e0033cb…` | `MacCachingHttp` in `MacDiskCache.swift` |
| `app/.../data/StreamingCacheController.kt` | `7460de59…` | `Linkpoint/MacStreamingCacheController.swift` |
| `app/.../ui/CacheSettingsSection.kt` | `0c2370d5…` | `Linkpoint/MacCacheSettings.swift` — store + CACHE pane |
| `AssetFetcher.kt` mesh cache hook | `befcb29e…` | `MacMeshFetcher` optional `diskCache` (`mesh_<id>`) |
| `SoundFetcher.kt` / `TextureData.kt` / `ViewerSession.kt` cache hooks | `e5aa0b0d…` / `a8387c1b…` / `94beecbd…` | Base follow-up (see below) — no macOS fetcher classes exist for them |
| `StreamPlayer.kt` cache hook | `99872fe4…` | Controller seam + rule (see below) — no macOS stream player yet |

## Cache directory + size defaults + eviction rule

- **Root:** `~/Library/Caches/Linkpoint/<account>/`, where
  `<account>` is the sanitized `grid-firstname.lastname`
  (`MacCachePaths.sanitizedAccountLeaf` — lowercase, runs of
  anything but `[a-z0-9._-]` become one `-`, empty becomes
  `default`). Before any login the default root is
  `~/Library/Caches/Linkpoint/default/`. The App Sandbox
  permits the app's own Caches directory without a new
  entitlement (TODO(first-Xcode-build): confirm the sandbox
  profile allows the write).
- **Buckets** (trunk weights, unchanged): sounds 10%
  (`sounds/`), streaming 25% (`streaming/`), textures 35%
  (`textures/`), meshes+assets 20% (`meshes_assets/`),
  downloads 10% (`downloads/`). The streaming controller
  keeps its own `downloads_http/` (HTTP response cache) and
  `downloads_coil/` (map-tile / web-image cache) directories
  under the same root.
- **Total:** default 2 GiB (2048 MiB), minimum 256 MiB,
  maximum 100 GiB (102400 MiB = 107,374,182,400 bytes).
  64-bit arithmetic throughout (`Int64`, the trunk's
  `Long`).
- **Eviction:** LRU, oldest-accessed first, per bucket. A
  `put` makes room for the incoming entry first, then trims
  to the bucket limit; a `get` refreshes recency (in-memory
  order + best-effort file-modification-time touch, so a
  restart restores approximate recency). Files are
  `<sha256>.dat` (SHA-256 of the cache key, lowercase hex —
  same names across platforms); writes are atomic (`.tmp`
  then rename, copy fallback); stray `.tmp` files are
  deleted on scan; non-`.dat` files are ignored.
- **Disabling a bucket** reallocates its weight to the
  enabled buckets (same formula as the trunk); a disabled
  bucket's limit is 0 and its entries are NOT deleted by
  the toggle (only `clearBucket` deletes).
- **Credentials are never cached.** The cache stores asset
  bytes only. No password, password hash, MFA hash, session
  key, circuit code, or bearer token ever passes through
  `MacDiskCache`. Credentials live only in the macOS
  Keychain (`MacKeychainStore`, design B.3).

## Caching HTTP rules (trunk `isCacheableGet`, unchanged)

Cacheable GETs only: `Cache-Control: no-store` opts out;
only `http(s)` URLs; never `eventqueue`, `extenvironment`,
parcel-environment URLs, `get_grid_info`, or voice
provision/signal/moderation URLs. POST always bypasses.
Per-entry cap 32 MiB. The transport is injected (the
session cycle supplies the base `Http` call); the type owns
only the cache decision, never a socket.

## Streaming controller (macOS parameters)

No Media3 / OkHttp / Coil on macOS, and none is invented.
All three trunk caches are `MacDiskCache` buckets in the
same subdirectories (`streaming/`, `downloads_http/`,
`downloads_coil/`). The HTTP/image split keeps the trunk's
1/3 + 1/3 rule, each inert below the 1 MiB minimum.
Infinite SHOUTcast/Icecast streams bypass unbounded writes
(`shouldCacheSegment(isFinite:)` — the player calls it;
the cache never decides finiteness). Media chunks fetch
direct, never through the HTTP response cache (the trunk's
"no double HTTP body caching on media chunks").

## Settings pane

The CACHE tab of the Settings window (⌘,): total-budget
slider (2.2 curve, trunk snapping: 64 MiB steps below
4 GiB, 512 MiB above), presets 512 MB / 2 GB / 10 GB /
25 GB / 50 GB / 100 GB, per-bucket toggles + Clear,
Clear All Caches (with confirmation), free-space note,
fixed Caches root path, and the Keychain saved-passwords
panel (count + Clear All Saved Passwords — hashes only,
profiles stay). Settings are per-machine UserDefaults
(`linkpoint.cache.*`); cache DATA is per-account by root
directory. The Network pane's Disk Cache Capacity row shows
the stored budget (read-only; the budget is set on the
CACHE pane).

## Divergences (D75.x — recorded, not resolved)

- **D75.1** CryptoKit SHA-256 replaces `java.security`
  `MessageDigest` (same hex, same `.dat` suffix).
- **D75.2** Swift has no access-ordered `LinkedHashMap`:
  the LRU order is an explicit `[String]` (oldest first)
  beside the `[String: Entry]` map; observable behaviour is
  the trunk's.
- **D75.3** The manager takes the trunk's external-provider
  closures for the streaming bucket; the controller supplies
  them (wired in `LinkpointApp.init`).
- **D75.4** No external-storage location toggle: Android's
  "app-private external storage" has no macOS equivalent.
  The pane shows the fixed Caches path instead.
- **D75.5** The trunk's `CacheAndCredentialsTest`
  password-storage test is custom-grids scope (PR #1), NOT
  cache — not mirrored.
- **D75.6** The trunk's `ViewerSession.kt` diff also carries
  object-inspect / group-profile / group-notice / appearance
  spillover (non-cache, later cycles). Only the
  `assetDiskCache` gesture (`gesture_<id>`) and notecard
  (`notecard_<id>`) hooks are cache — and they live in the
  trunk's own `ViewerSession`, NOT in base `ViewerSession`
  (base `f251ca87` has no such hooks). Base follow-up.
- **D75.7** `NotecardParser.kt` and
  `ParityProtocolAndNotecardTest.kt` ride in the same commit
  but are NOT cache — notecard parsing + protocol parity,
  inventoried only, not mirrored.
- **D75.8** The streaming controller has no Media3
  counterpart: segments are stored whole per key (no 2 MiB
  fragmenting, no `FLAG_IGNORE_CACHE_ON_ERROR` — a corrupt
  entry is dropped on read, the same observable outcome),
  and there is no `buildMediaDataSourceFactory` / AVPlayer
  attachment yet.

## Inventory — NOT mirrored this cycle (scope guard)

- `NotecardParser.kt` (blob
  `0f007bd17ab12a1304d5346e3d1fc12336a7cd79`) — Linden
  text v2 notecard parser + SLurl extraction. Separate
  spillover; a later cycle's target, not cache.
- `ParityProtocolAndNotecardTest.kt` (blob
  `c90c4719d8f06a345883efca3e2cffdefd755eaf`) — notecard
  test + ObjectSelect/ObjectBuy/ObjectName,
  AgentSetAppearance/AgentIsNowWearing, ActivateGroup /
  GroupProfile / GroupNotices / LeaveGroup codec tests.
  Protocol parity, not cache.
- `CacheAndCredentialsTest.passwordStorageKeysScopeCustomGridsAndMatchMfaRules`
  — custom-grids password-storage keys (PR #1 scope).
- `Prefs.kt` cache prefs (`cache_total_limit_mb`,
  `cache_location_external`, per-bucket flags) — mirrored
  as `MacCacheSettings` (total + buckets); the
  `cache_location_external` flag has no macOS equivalent
  (D75.4). The `savePassword` / `savedPassword` prefs are
  custom-grids scope — not mirrored (macOS keeps the
  Keychain hash flow it already has).
- `StreamPlayer.kt` (blob `99872fe4…`), `SoundFetcher.kt`
  (blob `e5aa0b0d…`), `TextureData.kt` (blob `a8387c1b…`)
  cache hunks — see base follow-up below.
- The `4917ec97` stream-reliability work and the PR #1
  custom-grids / PR #2 mute-list-sync work overlapping this
  diff — later cycles' targets, not this one.

## Base follow-up (recorded, not claimed)

Base `commonMain` has NO `core/cache` package (checked
this cycle at base `f251ca87` — no such directory; U-67 is
still in flight there and base-seed is read-only this
cycle). When the cache lands in base:

1. `DiskByteCache` + `CachingHttp` + the bucket manager
   belong in `commonMain` as the shared surface; the shell
   files here become thin wrappers.
2. The fetchers' `diskCache` parameters move with them:
   base `SoundFetcher`, `TextureData`, `AssetFetcher`
   (mesh / material / sculpt), and the `ViewerSession`
   gesture/notecard hooks (`gesture_<id>`,
   `notecard_<id>`).
3. No macOS `SoundFetcher` / `TextureFetcher` /
   `MaterialFetcher` / `SculptFetcher` / `AnimFetcher` /
   `GestureFetcher` Swift classes exist (base fetchers are
   unwired on macOS, K-U69-1) — the shell hooks land when
   the base fetchers are wired.

## Open items (session cycle / first Xcode build)

- Per-account root reconfigure on login (`configureLocation`
  on the manager + `reconfigure` on the controller, from
  `MacCachePaths.rootDirectory(forAccount:)`).
- AVPlayer attachment: wire the controller's `cachingHttp`
  into the playlist fetch and the streaming bucket into the
  segment store when the parcel-audio player lands. No live
  streaming leg — streaming needs a live session + parcel
  media; vectors only.
- `MacStreamingCapabilities.persistentCache` stays `false`
  (milestone-true rule): the cache types are live, but no
  fetcher reads the disk cache in a running session yet.
  The session cycle flips it when the first fetcher is
  wired with the disk cache.
- Image loader: no macOS image loader exists (no Coil
  equivalent) — the controller's image disk cache and
  `MacCachingHttp` cover map tiles / web images when the
  loader lands.
- First Xcode build: CryptoKit availability (macOS 10.15+,
  no extra link expected) and the Caches-directory sandbox
  write.

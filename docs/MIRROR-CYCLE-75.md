# Mirror cycle 75 — macOS leg: streaming cache infrastructure

## Target

Linkpoint-Android remote main `5de41303`
(2026-12-02T20:00:31Z; parent `4917ec97`, tree
`d08e7ac7bb9aa3ccaa54d99bafe6a410260e466c` — "feat:
implement streaming cache infrastructure"). Chain
`9fc18230` → `da320b7f` → `5d46e3ea` → `4917ec97` →
`5de41303` verified by the coordinator. All thirteen focal
blob SHAs re-fetched from the committed remote and
SHA-verified by recomputation (see R2).

Remote heads at leg start (~14:16 CST Dec 2, 2026): base
`f251ca87` (U-67 still in flight, NOT landed), Android
`5de41303` (the target), pc `656e1f23` (cycle-74 Windows
leg LANDED), Apple `8db785d1` (cycle-74 iOS record), mac
`3aadc6d3` (cycle-74 follow-up — LANDED, local HEAD
`436f53d`), linux `e5ae8c06` (cycle-75 Linux leg already
landed — "Streaming cache infrastructure contracts").

Lock: shared Apple STATE.md session 466 carries a
completion line? — NO: session 466 started ~14:10 CST and
is IN PROGRESS (gate re-verification, VERIFY-ONLY — no repo
tree written, no push). The cycle-74 macOS leg is LANDED
(local HEAD `436f53d`, remote `3aadc6d3`); the mac-seed
tree holds no in-flight leg work (only the six
pre-existing untracked cycle docs). Per the brief, this
leg does NOT edit the shared Apple STATE.md (append race
with the parallel iOS leg) — this file is the cycle
record. Disk: 54 GB free at leg start (BELOW the 55 GB
floor; source-only, no downloads; already reported once —
do not re-report).

## Scope guard (enforced)

`5de41303`'s diff overlaps the unmirrored PR #1
custom-grids / PR #2 mute-list-sync work (Prefs, Login,
AccountKey, Messages, Models, Wire, ViewerSession) and
the `4917ec97` stream-reliability work. Mirrored ONLY
the streaming-cache surface: `CachingHttp` +
`DiskByteCache` + `StreamingCacheController` +
`CacheSettingsSection` + their cache integration (stream
player / sound fetcher / asset fetcher / image loader
cache hooks) + cache test vectors. NOT mirrored:
custom-grid content, mute-list sync/blocking, `4917ec97`
stream reliability, `NotecardParser` + notecard/protocol
parity tests, the password-storage test — inventoried in
`docs/CACHE-MACOS.md` (§ Inventory), later cycles'
targets.

## What landed

### 1. Disk cache layer — `Linkpoint/MacDiskCache.swift` (new)

Trunk `DiskByteCache.kt` (blob
`0ae170833c200305af9f8d3477d3a0a13a421f20`) +
`CachingHttp.kt` (blob
`1e0033cb7486c2e4ef0fcef51283ba382c9d4092`):

- `MacCacheBucket` — sounds 10% / streaming 25% /
  textures 35% / meshes+assets 20% / downloads 10%
  (trunk weights, labels, descriptions, dir names).
- `MacDiskCache` — LRU disk cache: SHA-256
  `<hex>.dat` file names (CryptoKit, D75.1), atomic
  `.tmp` → `.dat` writes, scan/rebuild on init, trim,
  clear, stats (hits/misses/entry count), enabled flag.
  LRU order is an explicit `[String]` (D75.2 — Swift has
  no access-ordered `LinkedHashMap`).
- `MacAssetCacheManager` — the four disk buckets +
  external-provider seam for streaming (the controller
  supplies it); total default 2048 MiB, min 256 MiB, max
  102400 MiB / 100 GiB (107,374,182,400 bytes, 64-bit
  arithmetic); weight reallocation on disable;
  `enforceGlobalBudget` (largest-first trim);
  `formatBytes` / `formatMbBudget`.
- `MacCachePaths` — root
  `~/Library/Caches/Linkpoint/<account>/`, default
  `.../default/`; sanitized account leaf.
- `MacCachingHttp` — cacheable-GET rules identical to the
  trunk (`no-store` opts out; `http(s)` only; never
  `eventqueue` / `extenvironment` / parcel-environment /
  `get_grid_info` / voice provision|signal|moderation;
  POST bypasses; 32 MiB per-entry cap). Transport is an
  injected async closure — the session cycle supplies the
  base `Http` call.
- **Credentials are never cached** — asset bytes only;
  Keychain is the only credential store.

### 2. Streaming controller — `Linkpoint/MacStreamingCacheController.swift` (new)

Trunk `StreamingCacheController.kt` (blob
`7460de598d56fa43e34bc6c4b06826334ee32483`), macOS
parameters (D75.8): no Media3/OkHttp/Coil invented — all
three caches are `MacDiskCache` buckets in the same
subdirectories (`streaming/`, `downloads_http/`,
`downloads_coil/`); 1/3 + 1/3 downloads split, each inert
below 1 MiB; `shouldCacheSegment(isFinite:)` — infinite
SHOUTcast/Icecast streams bypass unbounded writes;
`reconfigure` / `putSegment` / `segment` /
`streamingBytesUsed` / `downloadsExtraBytesUsed` /
`clearStreamingCache` / `clearDownloadsExtraCache` /
`release`. No AVPlayer attachment yet — no live streaming
leg (streaming needs a live session + parcel media).

### 3. Cache settings pane — `Linkpoint/MacCacheSettings.swift` (new)

Trunk `CacheSettingsSection.kt` (blob
`0c2370d55a29970a13cc76b34faa2b68a9b58918`):
`MacCacheSettings` (total limit + per-bucket flags, 2.2
slider curve + snapping, presets 512 MB–100 GB),
`MacCacheSettingsStore` (UserDefaults `linkpoint.cache.*`,
per-machine — the O-LOD-UI-4 class), `CacheSettingsView`
(CACHE tab: budget slider + presets, per-bucket toggles +
Clear, Clear All with confirmation, free-space note,
fixed Caches root path, Keychain saved-passwords panel —
count + Clear All Saved Passwords, hashes only, profiles
stay). No external-storage switch (D75.4 — no macOS
equivalent).

### 4. Mesh fetcher disk hook — `Linkpoint/MacMeshFetcher.swift` (+~50)

Trunk `AssetFetcher.kt` mesh hook (blob
`befcb29ea4fae10fdf62c45f8fd0e34f59ae24f1`): optional
`diskCache: MacDiskCache?` (default nil — memory-only
without it); `request(id)` serves `mesh_<id>` from disk
with zero downloads when cached, even with no capability
yet; fresh bytes stored on download completion. `clear()`
drops in-memory maps only (disk is the manager's job).

### 5. App wiring — `Linkpoint/LinkpointApp.swift` (+~55)

App-level `cacheSettingsStore` (@StateObject) +
`cacheManager` + `streamingCacheController` (constructed
in `init()` from the STORED settings — constructing at
the default 2 GiB and applying later would trim a larger
stored cache on launch); manager's streaming bucket wired
to the controller via the external-provider seam; CACHE
tab after Network; saved-password count/clear closures
from the login view model (Keychain hashes only).

### 6. Network pane — `Linkpoint/AssetStreamingSessionAdapter.swift` (NetworkSettingsView)

The Disk Cache Capacity row now shows the stored budget
(read-only from the cache store) instead of "—" — the
U-69 pointer closes: "the row shows the budget when the
persistent-cache claim lands". Maximum Bandwidth stays
DISABLED (no base throttle). The pane still writes no
file.

### 7. Docs

- `docs/CACHE-MACOS.md` (new) — directory, defaults,
  eviction rule, CachingHttp rules, controller, pane,
  D75.1–D75.8, inventory of non-mirrored spillover, base
  follow-up, open items.
- `docs/MIRROR-CYCLE-75.md` (this file).

pbxproj ids claimed this leg: build files + file refs
`...E5` (MacDiskCache.swift), `...E6`
(MacStreamingCacheController.swift), `...E7`
(MacCacheSettings.swift). Live max before the leg: build
file + file ref `...E3`, Info.plist ref `...E4`. Tree:
137 → 140 Swift files.

## Shas

- Code commit: `c2256990bee748d3edb4af8cd14e48f8ae47af1d`
  (remote), local
  `66a71efb8e10f7d62ac69e781419f0b3e28b3347`, tree
  `b1e8551cc412dfe861f8834e5606fd0db33b646f`, parent =
  remote head `3aadc6d313a8ac64c6d27d4378f18472b200ee4e`
  re-read fresh immediately before pushing; remote head
  tree `929a8d86fe29d23926347f2b3a6d1700e9058113` == local
  parent tree.
- Record commit (fill landed counts): this commit, on main
  directly after `c2256990bee748d3edb4af8cd14e48f8ae47af1d`.

## Trunk blobs (all thirteen, from committed remote `5de41303`)

- `1e0033cb7486c2e4ef0fcef51283ba382c9d4092` CachingHttp.kt
- `0ae170833c200305af9f8d3477d3a0a13a421f20` DiskByteCache.kt
- `0f007bd17ab12a1304d5346e3d1fc12336a7cd79` NotecardParser.kt (inventoried, NOT mirrored)
- `7460de598d56fa43e34bc6c4b06826334ee32483` StreamingCacheController.kt
- `0c2370d55a29970a13cc76b34faa2b68a9b58918` CacheSettingsSection.kt
- `61f1d1d80771c638f6703ef519e29868e792f642` CacheAndCredentialsTest.kt (cache tests only)
- `c90c4719d8f06a345883efca3e2cffdefd755eaf` ParityProtocolAndNotecardTest.kt (inventoried, NOT mirrored)
- `99872fe43a112264f1ddf1b1d9ada6ac4e6296d4` StreamPlayer.kt (cache hunks only)
- `e5aa0b0de22ec480007f6142fc742024ba5a5030` SoundFetcher.kt (cache hunks only)
- `befcb29ea4fae10fdf62c45f8fd0e34f59ae24f1` AssetFetcher.kt (cache hunks only)
- `a8387c1b0dbc682dc1c5c25118d87036a5bf5309` TextureData.kt (cache hunks only)
- `94beecbdad7217d8008284b65e368795cffcfd32` ViewerSession.kt (gesture + notecard cache hooks only)
- `dbdf331c88b7837c6159e7d22f0215cf8d36caf8` Prefs.kt (cache prefs only)

## Verification

- Vectors `hidden_files/cycle74-macos-vectors.py`
  (contents rewritten for cycle 75 — the file name is
  reused, no new script file: the fixed `vectors.py`
  currently holds iOS cycle-73 content and the parallel
  iOS leg may use it; clobbering it would race. Flagged
  for the coordinator to resolve the shared-vectors.py
  question): plain **92 passed, 0 failed, 4 pending**
  (the 4 pends are the --landed checks); `--landed`
  **95 passed, 0 failed, 1 pending** (1 pending is R2.7
  — the leg-start head pin, superseded by the push;
  remote head `62c3aafc5cf85eac837ac74f3ff5e82b17ae16d4`,
  local `03e1185ab520775c106222a9e30afe094a49951a`, tree
  `c4e24ee4c79557397a74416928c611556745b64a`, verified
  after the record push).
- R1: Python mirrors of the Swift cache semantics (LRU
  eviction, hashed filenames, bucket weights, 100 GiB
  scaling, CachingHttp bypass rules, slider curve,
  formatBytes) + pins on the Swift logic.
- R2: all thirteen trunk blob SHAs from committed remote
  `5de41303` (7 new + 6 modified, cache hunks pinned).
- R3: balance scanner over all 140 Swift files (raw-string
  fix carried from cycle 73).
- R4: pbxproj/tree/git status.
- R5: OpenSim HTTP 404.
- R6: remote tree holds the landed files.
- No Xcode compile — Apple proof pending.
- No live streaming leg — vectors only.

## Findings

- F75.1 Base has NO `core/cache` package (checked
  read-only at base `f251ca87`) — the cache belongs in
  base `commonMain` eventually; recorded as a base
  follow-up, NOT claimed (U-67 in flight; base-seed is read-only this cycle).
- F75.2 No macOS `SoundFetcher` / `TextureFetcher` /
  `MaterialFetcher` / `SculptFetcher` / `AnimFetcher` /
  `GestureFetcher` Swift classes exist (base fetchers
  unwired on macOS, K-U69-1) — their trunk cache hooks
  are base follow-ups, not shell work.
- F75.3 No macOS stream player exists (`MediaPlayback.swift`
  is the object-media state machine only) — the stream
  player hook is the controller seam + the finite-segment
  rule; the AVPlayer attachment is a first-Xcode-build /
  device item.
- F75.4 No macOS image loader exists (no Coil equivalent)
  — the controller's image disk cache + `MacCachingHttp`
  cover map tiles / web images when the loader lands.
- F75.5 `MacKeychainStore` has no count-all API — the pane
  counts saved accounts holding a Keychain hash via the
  login view model (injected provider closure).
- F75.6 `MacStreamingCapabilities.persistentCache` stays
  `false` (milestone-true rule): the cache types are live,
  but no fetcher reads the disk cache in a running session
  yet. The session cycle flips it when the first fetcher
  is wired with the disk cache.

## Still open

- Per-account root reconfigure on login (session cycle).
- AVPlayer attachment (first Xcode build / device).
- Image loader (no macOS loader yet).
- Base cache claim (`DiskByteCache` + `CachingHttp` +
  bucket manager in `commonMain`; fetcher `diskCache`
  params; gesture/notecard hooks) — U-67 first.
- `NotecardParser` + protocol parity tests — later cycles.
- First Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing ConnectedView);
  O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel ingest function
  deploy (bug-reporting delivery); base-seed refresh
  (voice-gate `5569886f`) owed to the main session.
- Disk: 54 GB free at close (BELOW the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).
- The shared `vectors.py` question: the fixed Apple script
  currently holds iOS cycle-73 content while both legs
  are told to use it — the two parallel legs cannot share
  one vectors file with different contents. This leg reused
  its existing `cycle74-macos-vectors.py` invocation
  (contents rewritten for cycle 75) — no new file, no new
  approval card, no race. Coordinator to rule.

## Gate note for the 20-min loop

Remote mac head is now `62c3aafc5cf85eac837ac74f3ff5e82b17ae16d4`
(cycle-75 record); the amended record (this commit)
follows directly after it. Code
`c2256990bee748d3edb4af8cd14e48f8ae47af1d`; remote
Android head `5de41303` (the cycle-75 target); remote
base head `f251ca87` (U-67 still IN PROGRESS, NOT
landed). Re-read remote heads before any push, per the
push-race rule. The working mac tree is
`~/workspace/linkpoint-repos-work/mac-seed` (140 Swift
files, pbxproj live max `...E7`, next claim block from
`...E8`).

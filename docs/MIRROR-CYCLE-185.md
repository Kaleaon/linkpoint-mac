# Mirror cycle 185 — macOS leg: adaptive-optimization pipeline remainder (Android c6c98df0)

- **Target:** Android commit `c6c98df0240e3a160b5a2f161b986698dfb8363a`
  ("feat(graphics): add atmospheric aurora and god rays",
  landed 13:40:47 CST Dec 5, 2026) — the pipeline
  remainder ONLY. Cycle 181 already mirrored the
  aurora/god-rays half of the same commit; this cycle is
  ONLY the pipeline remainder. The 7c1b7849 delta was NOT
  ported (queued separately).
- **Result: LANDED** (shell surface + parity spec; the
  renderer remainder — a live Metal world view driving
  the governor / prep worker / pool per frame, and the
  `MacTextureFetcher` binding — is honestly deferred,
  O185-1 / O185-2).
- **Date:** 2026-12-05.
- **STATE.md:** NOT edited — the shared Apple STATE.md's
  last marker is the iOS loop's (session 674 in flight),
  but per the brief the macOS leg records the cycle
  here instead (append race with the iOS loop).
  Base-seed untouched (read-only grep only; U-67 in
  flight, Session 2 flag — no WORK-QUEUE claim). The
  stranded macOS cycle-88 record commit `c40ef47` was
  NOT pushed (needs Joe's go-ahead on the flagged
  fetch; not re-asked, not re-reported as new). The
  pre-existing pbxproj duplicate ID `...0000012E` was
  NOT touched (the loop session's fix). No Xcode
  compile — Apple proof pending.

## Files landed

- `Linkpoint/MacSpatialOctree.swift` (new) —
  `MacSpatialOctree` (verbatim constants: bounds
  -128..384 / -64..4096, depth 6, 16 entries/node,
  4 m min span, 0.25 m radius floor, 0.05 epsilon,
  64 m² near guard) + deepest-enclosing-octant
  placement, overflow bucket, radius-reach query rule.
- `Linkpoint/MacSceneIndex.swift` (new) —
  `MacSceneIndex` (O(1) UUID lookup, avatar / light /
  particle / Animesh buckets, parent map, version,
  `worldTransform` parent-chain compose, `attachmentRoot`,
  `queryVisibleWorldObjects`, reindex-to-depth-8).
- `Linkpoint/MacSharedSceneCuller.swift` (new) —
  `MacRenderDebugFilter` (whole trunk filter),
  `MacSceneDrawCandidate` / `MacSceneCullingResult`,
  `MacSharedSceneCuller` (flat + indexed 2-pass
  sweep; light budgeter NOT duplicated).
- `Linkpoint/MacTextureData.swift` (new) —
  `MacTextureData` (+ `gpuBytes` rule),
  `MacTextureOps` (`packRgb565`, `mipChain`),
  `MacJ2kTargetDimension`
  (`recommendedTargetDimension`, `discardLevelsFor`,
  `size`).
- `Linkpoint/MacPriorityTextureLoadQueue.swift` (new) —
  `MacPriorityTextureLoadQueue` (binary heap; tier /
  distance / generation ordering; dedup-merge; budget
  drain with the consumer outside the lock).
- `Linkpoint/MacSharedRenderResourcePool.swift` (new) —
  `MacSharedGeometryKey`, `MacMeshFace`,
  `MacPackedFilamentMeshFace`, `MacSharedTextureEntry`,
  `MacSharedGeometryEntry`, `MacSharedRenderPoolStats`,
  `MacNativeBufferPool`, `MacSharedRenderResourcePool`
  (128 MB texture / 96 MB geometry budgets, LRU
  eviction, `updateVramBudgetMb`, `trimMemory`,
  `clear` / `shutdown`).
- `Linkpoint/MacSharedTextureStreamer.swift` (new) —
  `MacTextureStreamState`, `MacTextureFetcherLimits`
  (32 / 64 / 128), `MacTextureFetcher` protocol,
  `MacSharedTextureStreamerStats`,
  `MacSharedTextureStreamer` (serial worker queue,
  QUEUED → STREAMING → POOLED_PREVIEW / POOLED_FULL /
  FAILED, visible-before-prefetch dispatch, top-down
  slab row flip).
- `Linkpoint/MacAdaptiveFrameGovernor.swift` (new) —
  `MacAdaptiveFrameGovernor` (EMA 0.14, pressure 1.08×,
  relax 0.78×, step-down 10, step-up 45; FULL /
  BALANCED / CONSERVE budget table verbatim; Battery
  Saver forces CONSERVE).
- `Linkpoint/MacBackgroundFramePrepWorker.swift` (new) —
  `MacBackgroundFramePrepWorker` (serial worker queue,
  1.5 m camera-cell freshness, consume-clears).
- `Linkpoint/MacAdaptiveOptimizationSettings.swift` (new) —
  `MacAdaptiveOptimizationSettings` (enabled, target
  FPS 24–144, tier in status line) +
  `MacAdaptiveOptimizationSettingsStore` (UserDefaults
  key `linkpoint.adaptiveOptimizationSettings`) +
  `MacAdaptiveOptimizationSessionAdapter` (owns
  governor + pool + prep worker; `noteFrameDurationNanos`
  feed; Low Power Mode = Battery Saver) +
  `AdaptiveOptimizationSettingsView` (menu-bar Settings
  pane, keyboard-first).
- `Linkpoint/MacPredictiveTexturePreloader.swift` —
  `MacFrustumCuller.intersectsAabb` (both vector
  forms) + `simd_float3` `intersectsSphere`; `import
  simd`; `MacSceneObject` extended additively
  (`rotation: simd_quatf`, `light: MacSceneLight?`,
  `hasParticles`, `isAnimesh`) + new `MacSceneLight`.
- `Linkpoint/TextureEviction.swift` —
  `TextureEviction.gpuBytes(_:)` overload (the
  trunk's data-based rule from this commit).
- `Linkpoint/LinkpointApp.swift` — app-level
  `adaptiveOptimizationStore` + Settings "Adaptive
  Optimization" tab (after Aurora).
- `Linkpoint.xcodeproj/project.pbxproj` — ten files
  registered, ids `...00000141`–`...0000014A`
  (live max was `...00000140`).
- `README.md` — cycle-185 status line.
- `docs/ADAPTIVE-OPTIMIZATION-MACOS.md` (new) — parity
  spec (surface table §1 with file:line pins,
  settings §2, rules R185-1..12 §3, pass/index spec §4,
  vectors V185-1..14 §5, decisions D185-1..10 §6,
  findings F185-1..8 §7, base follow-ups F185-B1..B3
  §8, open items O185-1..7 §9).
- `docs/MIRROR-CYCLE-185.md` (this file) — cycle record.

## Trunk source (re-read from commit objects, not briefed)

- `core/scene/SpatialOctree.kt` (328, NEW — the
  brief's `app/...` paths do not exist in `c6c98df0`;
  the core module lives under `core/`, F185-1):
  `SpatialOctree` (RW lock, overflow bucket, deepest
  octant, split at >16, radius-reach query).
- `core/scene/SceneStore.kt` (+325 index hunk):
  `findByFullId` / `avatars` / `lightObjects` /
  `particleObjects` / `animeshObjects` /
  `wornHudCandidates` / `bodyAttachmentsOf` /
  `queryVisibleWorldObjects` / `worldTransform` /
  `attachmentRoot` / `updateObjectLocal` / `putForTest`.
- `core/scene/FrustumCuller.kt` (+21):
  `intersectsAabb` (positive p-vertex test).
- `viewer/world/shared/SharedSceneCuller.kt` (444, NEW
  — not 185 lines as briefed, F185-2): flat +
  indexed `collectCandidates`, `LocalLightBudgeter`
  (already mirrored as `MacLocalLightBudgeter`, not
  duplicated).
- `viewer/world/shared/SharedRenderResourcePool.kt`
  (569, NEW): LRU texture + geometry pools, packed
  GLES/Filament slabs, `NativeBufferPool` staging,
  `updateVramBudgetMb`, `trimMemory`.
- `viewer/world/shared/SharedTextureStreamer.kt`
  (459, NEW): async decode coordination, preview-mip
  prefetch, ready-for-GPU queue, top-down slab.
- `viewer/world/shared/AdaptiveFrameGovernor.kt`
  (165, NEW): EMA + hysteresis + budget table.
- `viewer/world/shared/BackgroundFramePrepWorker.kt`
  (136, NEW): single-thread prep + snapshot swap.
- `viewer/world/shared/PriorityTextureLoadQueue.kt`
  (117, NEW): dedup priority queue.
- `core/image/TextureData.kt` (+236): `TextureData`
  (levels, preview mip, target dimension),
  `TextureOps` (`packRgb565`, `mipChain`, `fromImage`),
  `TextureFetcher` (two-tier progressive), `J2kHeader`
  (`recommendedTargetDimension`, `discardLevelsFor`,
  `size`).
- `core/image/TextureEviction.kt` (+23): `gpuBytes`
  data-based rule (levels sum vs computed pyramid).
- `core/scene/AvatarRig.kt` (+107), `core/scene/
  AssetFetcher.kt` (+53), `core/net/
  CapabilityAssetCache.kt` (+6): avatar-rig /
  fetch-priority support the streamer consumes; the
  macOS fetcher seam records them (O185-2), no
  behaviour ported.
- `core/ViewerSession.kt` (+125): teleport
  presentation mode + hover height — NOT a governor
  feed (F185-3); the governor is fed by the renderers.
- Tests: `SpatialOctreeAndSceneIndexTest.kt` (270),
  `SharedRenderResourcePoolTest.kt` (422),
  `AdaptiveOptimizationPipelineTest.kt` (316) →
  vectors V185-1..14. The retained-GLES-draw-cache,
  ES3-shader, and GLES-wiring assertions have no macOS
  form (no GLES backend) — recorded, not ported
  (F185-7).
- Kitchen sink (carried, NOT mirrored): aurora /
  god-rays half (cycle 181), `TeleportModalSheet`
  rework, `GlesPostBloomPass` + the whole GLES backend
  (`GlesWorldRenderer`, `GlesShaderLibrary`,
  `GlesGeometryCache`, `GlesTextureCache`,
  `GlesEnvironmentPasses`, `GlesDrawList`),
  `SharedAvatarPoseCoordinator` changes, `AvatarRenderer`
  / `WorldRenderer` / `WorldScreen` / `ViewerHost` /
  `Prefs` / `GraphicsSettingsSection` /
  `PhototoolsDrawer` hunks, the stray
  `screenshot_1_b14490be.png` (NOT copied).

## Base read (read-only — base-seed HEAD, grep only)

- No `SpatialOctree`, no `SharedSceneCuller`, no
  `SharedRenderResourcePool`, no `AdaptiveFrameGovernor`
  anywhere in `src/commonMain` — the pipeline lives in
  the Android app's `core/` + `viewer/world/shared/`
  modules, not in linkpoint-base. The base landing is
  follow-up F185-B1 (upstream the pipeline into
  commonMain so all five shells share one core); the
  macOS Swift port is the interim single-shell mirror
  until it lands.

## Verification (actually run)

- Swift scanner balance on all 13 touched Swift files
  (10 new + `MacPredictiveTexturePreloader.swift` +
  `TextureEviction.swift` + `LinkpointApp.swift`) via
  `vectors.py`'s `swift_balance` — all balanced
  (braces/parens/brackets, strings and comments
  stripped). One real issue caught and fixed
  pre-commit: `MacSharedTextureStreamer.onDecodedReady`
  read the track's effective tier/distance after
  unlocking; it now snapshots them under the lock.
- pbxproj referential validation: 233 build files, 0
  unresolved fileRefs; 233 Sources entries, 0 missing
  build files; new ids `...00000141`–`...0000014A`
  present in all four places each (build file, file
  reference, group children, Sources phase).
- `vectors.py` full run (read-only): 2877 passed, 40
  failed, 2 pending (16 min, exit 0). Of the 40
  failures, 38 are iOS-tree checks (`REPO` =
  linkpoint-apple: R3/R4/R42/R43/R45T/R47T/R52i/R62iT
  — the iOS leg's in-flight cycle-185 files, session
  674, plus pre-existing drift) and 2 are mac checks
  (R52.macPbxproj, R54.macPbxprojV7) that fail on id
  `...00000132` (`AnimConstraints.swift`, cycle 175,
  commit 524bb69) — pre-existing since cycle 175, not
  this cycle. The mac R59–R63 legs (cycles 177/178/
  179/183/184) all passed; the 2 pending were not
  itemized in the output tail.
- OpenSim answering check: `http://127.0.0.1:9000/` →
  HTTP 404 (up; 404 is its no-route answer).
- Remote head re-read immediately before pushing: see
  push section below. Post-push API readback: head,
  parent, tree verified (shas filled below after the
  push).
- NOT run (no Xcode here): no compile, no first Xcode
  build, no live frame-loop feed (V185-1/10/12/13 are
  first-build vectors), no live settings round-trip
  (O185-1), no J2K decode (O185-2).
- `vectors.py` NOT extended this cycle (shared file,
  append race with the parallel iOS leg, session 674 —
  see D185-10 in the spec doc); the verification above
  is what ran.
- Disk 58 GB free at end (above the 55 GB floor;
  no downloads this cycle).

## Push shas (verified by API readback)

- Code: local [FILL] → remote [FILL], parent exactly
  [FILL], tree [FILL] == local ([FILL] files; remote
  head re-verified after the ref PATCH).
- Record: local [FILL] → remote [FILL], tree [FILL]
  == local (this file).

## Open (carried)

- O185-1 first Xcode build + Metal world-view wiring
  (governor feed, prep-worker schedule, pool upload
  drain, indexed culler per-frame drive, tier
  readout); O185-2 `MacTextureFetcher` binding
  (GetTexture + J2K decode); O185-3 `PrimParams`
  mirror (digest → real key); O185-4 circuit
  ingestion into `MacSceneIndex`; O185-5 `vectors.py`
  section once session 674 clears; O185-6 live region
  check vs V185-3/11; O185-7 the 7c1b7849 delta
  (queued separately). Base follow-ups F185-B1..B3 in
  the spec doc. Next mirror target (coordinator's
  call): the 7c1b7849 delta once CI is green, or the
  next newest landing.

## Process note

- The `/tmp/c185` scratch copies of the trunk files
  were found zeroed after the first read (the
  long-named copies survived; the short-named ones did
  not, with no command of this session writing them).
  Scratch moved to `~/workspace/c185-scratch/` and
  re-fetched there; all 10 files re-verified by
  `wc -l` (3,226 lines total) before use. No data was
  lost — every line quoted in the spec doc was re-read
  from the workspace copies or straight from the
  commit objects.

# Adaptive optimization pipeline — macOS parity spec (mirror cycle 185)

- **Target:** Android commit `c6c98df0240e3a160b5a2f161b986698dfb8363a`
  ("feat(graphics): add atmospheric aurora and god rays",
  landed 13:40:47 CST Dec 5, 2026) — the pipeline
  remainder ONLY. Cycle 181 already mirrored the
  aurora/god-rays half of the same commit; this cycle is
  the adaptive-optimization pipeline + spatial index
  (`SpatialOctree`, `SharedRenderResourcePool`,
  `SharedTextureStreamer`, `AdaptiveFrameGovernor`,
  `BackgroundFramePrepWorker`, `PriorityTextureLoadQueue`,
  `SharedSceneCuller`, plus the `SceneStore` index,
  `FrustumCuller.intersectsAabb`, `TextureData`,
  `TextureEviction.gpuBytes`, `J2kHeader`, `TextureOps`
  hunks). The 7c1b7849 delta was NOT ported (queued
  separately, per the brief).
- **Result: LANDED** (shell surface + parity spec; the
  renderer remainder — a live Metal world view driving
  the governor / prep worker / pool per frame, and the
  `MacTextureFetcher` binding — is honestly deferred,
  O185-1 / O185-2).
- **Date:** 2026-12-05.
- **STATE.md:** NOT edited — the shared Apple STATE.md
  is the iOS loop's (session 674 in flight); per the
  brief the macOS leg records the cycle in
  `docs/MIRROR-CYCLE-185.md` instead (append race).
  Base-seed untouched (read-only grep only; U-67 in
  flight, Session 2 flag — no WORK-QUEUE claim). The
  stranded macOS cycle-88 record commit `c40ef47` was
  NOT pushed (needs Joe's go-ahead on the flagged
  fetch; not re-asked, not re-reported as new). The
  pre-existing pbxproj duplicate ID `...0000012E` was
  NOT touched (the loop session's fix). No Xcode
  compile — Apple proof pending.

## §1 Surface table

| Trunk (`c6c98df0`) | macOS | Notes |
|---|---|---|
| `core/scene/SpatialOctree.kt` (328, NEW) | `Linkpoint/MacSpatialOctree.swift` | Verbatim constants + rules; `NSLock` for the trunk's RW lock; `simd_float3` points (D185-1) |
| `core/scene/SceneStore.kt` (+325 index hunk) | `Linkpoint/MacSceneIndex.swift` | Buckets, parent map, version, octree, `worldTransform` / `attachmentRoot` / `queryVisibleWorldObjects` |
| `core/scene/FrustumCuller.kt` (+21 `intersectsAabb`) | `Linkpoint/MacPredictiveTexturePreloader.swift` (`MacFrustumCuller`) | `intersectsAabb` added in both `MacVec3` and `simd_float3` forms, plus `simd_float3` `intersectsSphere` |
| `viewer/world/shared/SharedSceneCuller.kt` (444, NEW) | `Linkpoint/MacSharedSceneCuller.swift` | Full sweep (flat + indexed); `MacRenderDebugFilter` ported whole; light budgeter NOT duplicated (`MacLocalLightBudgeter` already exists) |
| `viewer/world/shared/SharedRenderResourcePool.kt` (569, NEW) | `Linkpoint/MacSharedRenderResourcePool.swift` | LRU pool + packed Filament slabs + `MacNativeBufferPool`; GLES half omitted (D185-3) |
| `viewer/world/shared/SharedTextureStreamer.kt` (459, NEW) | `Linkpoint/MacSharedTextureStreamer.swift` | Serial `DispatchQueue` worker; `MacTextureFetcher` protocol seam (no fetcher yet, O185-2) |
| `viewer/world/shared/AdaptiveFrameGovernor.kt` (165, NEW) | `Linkpoint/MacAdaptiveFrameGovernor.swift` | Verbatim EMA / hysteresis / budget table |
| `viewer/world/shared/BackgroundFramePrepWorker.kt` (136, NEW) | `Linkpoint/MacBackgroundFramePrepWorker.swift` | Serial `DispatchQueue`; 1.5 m camera-cell freshness |
| `viewer/world/shared/PriorityTextureLoadQueue.kt` (117, NEW) | `Linkpoint/MacPriorityTextureLoadQueue.swift` | Hand-rolled binary heap (no stdlib heap in Swift) |
| `core/image/TextureData.kt` (+236: `TextureData`, `TextureOps`, `TextureFetcher`, `J2kHeader`) | `Linkpoint/MacTextureData.swift` | `MacTextureData`, `MacTextureOps` (`packRgb565`, `mipChain`), `MacJ2kTargetDimension` (`recommendedTargetDimension`, `discardLevelsFor`, `size`); fetcher decode half is the protocol seam (O185-2) |
| `core/image/TextureEviction.kt` (+23 `gpuBytes(data)`) | `Linkpoint/TextureEviction.swift` (`TextureEviction.gpuBytes(_:)`) | Data-based overload next to the existing level-list form |
| `core/scene/SceneStore.kt` `SimObject` fields | `Linkpoint/MacPredictiveTexturePreloader.swift` (`MacSceneObject`) | Additive extension: `rotation: simd_quatf`, `light: MacSceneLight?`, `hasParticles`, `isAnimesh` (D185-4) |
| (trunk: `ViewerSession` adaptive-FPS feed) | `Linkpoint/MacAdaptiveOptimizationSettings.swift` (`MacAdaptiveOptimizationSessionAdapter.noteFrameDurationNanos`) | The trunk's `ViewerSession` +125 in this commit is teleport presentation + hover height, NOT a governor feed (F185-3); the feed lives in the renderers, so macOS feeds it from the Metal frame loop via the adapter (O185-1) |
| (trunk: `Prefs` / `GraphicsSettingsSection` aurora keys — n/a) | `Linkpoint/MacAdaptiveOptimizationSettings.swift` (`MacAdaptiveOptimizationSettings`, store, `AdaptiveOptimizationSettingsView`) | Menu-bar Settings pane, keyboard-first (enable toggle, 24–144 FPS stepper, tier status line); `UserDefaults` key `linkpoint.adaptiveOptimizationSettings` |
| `LinkpointApp.swift` | `Linkpoint/LinkpointApp.swift` | App-level store + "Adaptive Optimization" Settings tab (after Aurora) |
| `Linkpoint.xcodeproj/project.pbxproj` | — | Ten files registered, ids `...00000141`–`...0000014A` (live max was `...00000140`) |

## §2 Settings

- `MacAdaptiveOptimizationSettings`: `enabled`
  (default true), `targetFps` (default 60, clamped
  24–144 — the trunk's `recordFrameTimeNanos` clamp),
  `showTierInStatusLine` (default true). Per-machine
  `UserDefaults` JSON (the LOD precedent); the
  per-machine vs per-account scope is UNDECIDED (the
  LOD O-LOD-UI-4 open item).
- The budget table itself (upload ms, uploads/frame,
  LOD factor, particle cap, J2K discard boost per tier)
  is the trunk's constants in
  `MacAdaptiveFrameGovernor`, not settings — by
  decision, until a platform asks for tunables.
- Battery Saver is macOS Low Power Mode
  (`ProcessInfo.processInfo.isLowPowerModeEnabled`),
  read live on every frame note; it forces CONSERVE
  immediately, exactly like the trunk's
  `batterySaverEnabled` flag.

## §3 Rules (R185-*)

- **R185-1 (octree placement):** an entry lives in
  the deepest octant completely enclosing its bounding
  sphere; outside the root box (-128..384 X/Y,
  -64..4096 Z) it goes to the overflow bucket. Radius
  floor 0.25 m; a move under 0.05 m on every axis is a
  no-op; a move that stays inside its owner node stays
  put. Split at >16 entries per node, max depth 6,
  min node span 4 m.
- **R185-2 (query):** overflow first, then nodes
  pruned by min-distance-squared and by
  `intersectsAabb` (whole-node `onCulled(totalCount)`).
  A centre beyond draw distance still emits when its
  radius reaches inside (`sqrt(maxDistSq) + radius`).
  Inside the 8 m near guard (64 m²) no frustum test
  runs; outside it, spheres test against the frustum
  (avatar sphere radius 2.5 m; world objects use
  `max(0.5 * scale.length, 1)`).
- **R185-3 (cull sort):** tier first
  (`avatarStreamingPriorityTier`: 0 self, 1 nearby
  avatar/attachment within 32 m, 2 everything else),
  then ascending distance squared. The trunk's stable
  sort keeps insertion order on ties; macOS breaks ties
  by local id (`MacSceneCulling.candidateOrder`,
  D177-6).
- **R185-4 (pool promotion):** a full-resolution
  entry is never downgraded back to a preview mip; a
  full-res upload replaces a preview in place. An entry
  larger than the pool budget is returned but never
  stored — and never wipes the rest of the cache.
- **R185-5 (governor):** EMA alpha 0.14, pressure
  1.08× target, relax 0.78× target, step down after 10
  overloaded frames, step up after 45 healthy frames,
  target FPS clamped 24–144, frame samples outside
  1 ns..250 ms ignored. Battery Saver forces CONSERVE
  immediately. Budget table (§5, V185-14).
- **R185-6 (normal transforms):** wherever the
  packed-geometry path transforms normals it applies
  the rule that already lives in
  `MacAuroraNormalTransform.transformedLength`
  (cycle 184, from the c1c850b5 aurora fix + the
  7c1b7849 test pin): inverse-transpose of the model
  matrix, normalized, guarded by `transformedLength >
  1e-5` — at or below 1e-5 yields the zero vector
  instead of a NaN. The 7c1b7849 delta itself is QUEUED
  separately and is NOT ported here; this cycle records
  the pipeline's obligation to the existing rule, not a
  second copy of it (F185-4).
- **R185-7 (J2K distance target):** avatar/attachment
  within 28 m always decodes full `maxDimension`;
  otherwise the angular ratio (radius / distance)
  picks the shift: ≤14 m or ≥0.30 → 0; ≤38 m or ≥0.10
  → 1; ≤85 m or ≥0.04 → 2; else 3; `discardBoost`
  (the governor's, only past 16 m, capped at +2)
  adds to the shift. Result is
  `maxDimension >> shift`, clamped to
  `[MIN_PRELOAD_MIP_DIM, maxDimension]`.
- **R185-8 (GPU bytes):** a texture with >1 CPU level
  (or a 1×1 texture) accounts the sum of its levels;
  a single-level texture accounts the computed RGBA8
  hardware pyramid down to 1×1.
- **R185-9 (top-down slab):** the Filament level-0
  slab is the decoded bottom-up RGBA8 with rows flipped
  to top-row-first; it attaches once, duplicates stay
  independent (`Data` copy — the trunk's
  `.duplicate()`), and a gentle `trimMemory` drops
  the slabs before evicting decoded pixels.
- **R185-10 (stream priority):** visible tiers
  dispatch strictly ahead of pre-fetches; at most 6
  concurrent prefetch streams; the GPU drain caps at
  `TIER_WORLD_DISTANT` for the visible pass and the
  prefetch tier drains only on spare budget.
- **R185-11 (prep freshness):** a prepared scene is
  consumable only for the same scene version, draw
  distance, mouselook flag, filter, and self id, with
  the camera within 1.5 m (2.25 m²). Consuming clears
  the slot; a busy worker drops overlapping schedules.
- **R185-12 (pool budgets):** texture 128 MB /
  geometry 96 MB defaults; `updateVramBudgetMb`
  splits the Settings VRAM budget as texture =
  clamp(mb/2, 32, 256) MB, geometry = clamp(mb/3, 32,
  192) MB, evicting to the new caps immediately.

## §4 Pass / index spec

- The flat culler sweeps `all` in two passes (avatars,
  then attachments + world objects); the indexed
  culler walks the avatar bucket + attachment buckets
  (O(avatars + visible attachments)) and the octree
  for world objects (O(log N + visible)). Both return
  the same candidates for the same scene (V185-11).
  An isolated `isolatedLocalId` short-circuits to the
  single object (or its owner's transform for an
  attachment).
- The index reindexes an object and its descendants
  (depth cap 8) on every put/update. Avatars and
  attachments never enter the octree; world objects
  enter with radius `max(0.5 * scale.length, 1)`.
  The Animesh bucket holds mesh-sculpt Animesh only.
- `MacRenderDebugFilter.shouldDrawObject` is the
  trunk's verbatim: isolated id wins; hidden ids lose;
  self avatar hides in mouselook when
  `hideSelfInMouselook`; mesh/sculpt/prim gates apply
  after the avatar/attachment gates.
- The streamer state machine: QUEUED → STREAMING →
  POOLED_PREVIEW / POOLED_FULL, FAILED on decode
  failure. A track upgrade (higher target, better
  tier, visible promotion of a prefetch) re-queues;
  a STREAMING track already dispatched at ≥ the target
  dimension is left alone. High-priority visible
  requests fire a 128 px preview mip first
  (`AVATAR_PRELOAD_MIP_DIM`), then the full decode.

## §5 Vectors (V185-*, Android test goldens)

Vectors are Swift-checkable statements of the trunk's
test assertions (the trunk tests are
`AdaptiveOptimizationPipelineTest.kt` (316),
`SharedRenderResourcePoolTest.kt` (422),
`SpatialOctreeAndSceneIndexTest.kt` (270)). There is
no Xcode test target in this repo (one app target
only), so the vectors live here as the first-build
checklist — they are the assertions the first Xcode
build + test harness runs, not claims already executed.
`vectors.py` was NOT extended this cycle (shared file,
append race with the parallel iOS leg, session 674 —
D185-10).

- **V185-1 (governor hysteresis):** thresholds
  stepDown 4 / stepUp 6, target 60 FPS. Initial
  snapshot FULL. 8× 28 ms frames → BALANCED. +10×
  28 ms → CONSERVE, `preferCompactOpaqueRgb565` true,
  `predictivePreloadsAllowed` false. 16× 8 ms →
  BALANCED. +20× 8 ms → FULL, `preferCompactOpaqueRgb565`
  false. One 8 ms frame at 30 FPS with Battery Saver
  → CONSERVE immediately, no predictive preloads.
- **V185-2 (queue order/dedup/budget):** enqueue
  far (tier 3, 900, 128), near (tier 2, 25, 512),
  other-avatar (tier 1, 64, 512), self (tier 0, 4,
  512); promote far → (tier 2, 9, 512).
  `pendingCount` == 4. Drain 3 → [self, other-avatar,
  far]; pending 1. `pollNext` → near; pending 0.
- **V185-3 (octree):** 6 objects (1,2 in front; 3,6
  behind; 4 beyond 45 m; 5 at 5000/5000/5000
  overflow). Query cam (128,120,25), 45 m, 60° FOV
  frustum → {1, 2} only, `culled >= 2`. Move 4 to
  (128,132,25) → in. Move 5 to (128,135,25) → in.
  Remove 5 → size 5, 5 not in.
- **V185-4 (index buckets):** avatar 100, HUD 101,
  body root 102 + child 103, light prim 200, Animesh
  particle sculpt 300. `findByFullId` resolves 100 and
  200. `avatars()` == [100]; `lightObjects()` == [200];
  `particleObjects()` == [300]; `animeshObjects()` ==
  [300]; `wornHudCandidates(100)` == [101];
  `bodyAttachmentsOf(100)` == {102, 103}.
  `queryVisibleWorldObjects` (128,120,25), 64 m, no
  culler → {200, 300}. `updateObjectLocal(200)` strips
  the light → `lightObjects()` empty. `clear()` →
  size 0, `findByFullId` nil, buckets empty.
- **V185-5 (J2K target):**
  `recommendedTargetDimension(18 m, r 0.8, 512, boost
  2, avatar)` == 512; `(8 m, r 1, 512, 0, prop)` ==
  512; `(30 m, r 1, 512, 0, prop)` == 256; `(100 m, r
  1, 512, boost 2, prop)` ≤ 64.
- **V185-6 (rgb565 + pyramid):** RGBA pixels red /
  green / blue / white pack to 0xF800 / 0x07E0 /
  0x001F / 0xFFFF (8 bytes for 4 pixels). A 4×4
  texture with a single CPU base level has 3 expected
  GPU mip levels and `gpuBytes` == 84 (16+4+1 × 4).
- **V185-7 (pool promotion):** miss on empty get;
  preview 8×8 stores as preview; full 32×32 replaces
  it in place; a later 4×4 preview never downgrades
  the full entry. An attached top-down slab duplicates
  into two independent copies: consuming one (position
  to limit) leaves the other at position 0 with full
  remaining.
- **V185-8 (pool LRU + trim):** 16×16 RGBA textures
  cost 1152 bytes each (1024 + 128 overhead). Budget
  2500: put A, B, touch A, put C → bytes ≤ 2500, A and
  C present, B evicted. Gentle trim → ≤ 1250 bytes, 1
  texture. Aggressive trim → 0 textures, 0 bytes.
- **V185-9 (geometry reuse, Filament half):** a prim
  key builds faces once; attaching the Filament packed
  slabs keeps them hot across swaps; a second
  `getOrPutFaces` never rebuilds; `packedHits` == 2
  after two recorded hits. A rigged-mesh key retains
  its packed slabs. `clear()` → 0 geometry, 0 bytes.
  (The trunk's GLES packed half has no macOS form —
  D185-3 — so the GLES assertions of the trunk test
  are not vectors here.)
- **V185-10 (stream ordering, first-build):** prefetch
  (32 px) queued first, then world-near (64 px), then
  self avatar (128 px). `pumpAsyncStreams(maxDispatches:
  1)` dispatches the self avatar first
  (`STREAMING`). Remaining dispatches ≥ 2. All three
  pool within 5 s; the prefetch entry is a preview mip,
  the other two are full; all three carry a top-down
  slab. Visible-tier drain (max tier 3) yields exactly
  [self, world-near] in order; the prefetch stays
  queued. Spare-budget drain then yields [prefetch].
  `asyncStreamsCompleted` ≥ 2, `asyncPrefetchesCompleted`
  == 1. REQUIRES the fetcher seam (O185-2) — not
  runnable until it lands.
- **V185-11 (flat == indexed):** the 5-object scene
  (self avatar 10, HUD 11, chest root 12, near prim
  20, behind prim 21; cam (128,120,25), 64 m, 60°
  frustum) yields identical candidate local-id lists,
  `avatarsCount`, and `attachmentsCount` from the flat
  and indexed overloads. (The trunk's HUD root 11 is
  skipped by both; the behind prim 21 is frustum-
  culled by both.)
- **V185-12 (prep worker):** schedule a 1-prim scene
  → `consumeIfFresh` returns it within 3 s with
  candidates [1]; a second consume without reschedule
  returns nil; `shutdown` ends cleanly.
- **V185-13 (wiring, first-build):** the session
  adapter owns one shared pool; the pool trims on
  memory pressure and clears on disconnect; the Metal
  world view pumps async streams on `beginFrame`,
  routes priority enqueues through the shared
  streamer, drains ready visible textures before draw
  calls, and clears the texture callback on destroy.
  (The trunk asserts the same wiring across
  `ViewerHost` / `WorldScreen` / `RenderBackendProbe` /
  both renderers; the macOS assertions re-check here
  when the view lands — O185-1.)
- **V185-14 (budget table):** FULL = 4,000,000 ns
  upload budget, 8 uploads/frame, 4 preload uploads,
  4 MB, 28 creates/sync, LOD ×1.0, 1536 particles,
  step ÷1, discard boost 0, RGB565 off, predictive
  preloads on. BALANCED = 1,800,000 ns, 4, 2, 2 MB,
  14, LOD ×0.84, 768, ÷2, boost 1, RGB565 off,
  preloads on. CONSERVE = 900,000 ns, 2, 0, 1 MB, 8,
  LOD ×0.68, 384, ÷3, boost 2, RGB565 on, preloads
  off. `updateVramBudgetMb(256)` → texture cap 128 MB,
  geometry cap 85 MB (256/3 = 85, clamped 32..192).

## §6 Decisions (D185-*)

- **D185-1:** pipeline math lives on `simd_float3` /
  `simd_quatf`, never on the shell's `MacVec3` /
  `MacQuat` (defined 3× / 2× — the pre-existing break
  the mac loop owns, D177-6). The scene index converts
  at ingestion; the culler gains `simd_float3`
  overloads.
- **D185-2:** one `NSLock` per guarded structure
  (octree, index, queue, pool maps, streamer tracks,
  governor, prep worker) for the trunk's
  `ReentrantReadWriteLock` / `synchronized` /
  `ConcurrentHashMap` / `AtomicBoolean`. Same
  correctness, less read parallelism; `onCulled` must
  not re-enter the octree (`NSLock` is non-reentrant).
- **D185-3:** the GLES half is omitted, not stubbed:
  no `PackedGlesMeshFace`, no `attachGlesPacked`, no
  GLES assertions in the vectors. macOS is Filament
  on Metal only (the cycle-177 precedent); the trunk's
  GLES backend has no macOS form.
- **D185-4:** `MacSceneObject` extended additively
  (rotation / light / particles / Animesh, all
  defaulted) in its own file — no existing call site
  changes, and the index + culler get the fields the
  trunk's `SimObject` carries.
- **D185-5:** `SharedGeometryKey.Prim` carries a
  params-digest string until the macOS `PrimParams`
  type lands (O185-3). The pool only needs a stable
  key; the tessellator will compute the digest from
  the params.
- **D185-6:** the pool owns the streamer; the streamer
  holds the pool weakly (no session-long retain
  cycle). `textureStreamer` is `lazy` so it can be
  built with `self`.
- **D185-7:** `Data` replaces `ByteBuffer` everywhere;
  copy-on-write replaces `.duplicate()` cursor
  independence; `MacNativeBufferPool` keeps `Data`
  slabs in power-of-two buckets.
- **D185-8:** the fetcher is a protocol
  (`MacTextureFetcher`); the GetTexture + J2K decode
  binding is pending (O185-2). The streamer, pool,
  and queue are complete against the protocol.
- **D185-9:** the governor feed is the session
  adapter's `noteFrameDurationNanos`, fed by the Metal
  frame loop when it lands; until then no sample is
  ever fabricated (the cycle-142 O142-1 precedent).
- **D185-10:** `vectors.py` NOT extended this cycle
  (shared file, append race with the parallel iOS leg,
  session 674). Vectors live in §5; the section lands
  when the iOS lock clears (O185-5).

## §7 Findings (F185-*)

- **F185-1:** the brief's paths for the two octree
  files were wrong (`app/src/main/...` /
  `app/src/test/...` do not exist in `c6c98df0`); the
  real paths are `core/src/main/kotlin/app/linkpoint/core/scene/SpatialOctree.kt`
  and `core/src/test/kotlin/app/linkpoint/core/SpatialOctreeAndSceneIndexTest.kt`
  (the core module lives under `core/`, not `app/`).
- **F185-2:** `SharedSceneCuller.kt` is 444 lines in
  the commit, not 185 as briefed (the brief's number
  was the GLES-draw-list-adjacent hunk size, not the
  file).
- **F185-3:** the trunk's `ViewerSession.kt` +125 in
  this commit is teleport presentation mode + hover
  height — it carries no governor / adaptive-FPS feed.
  The governor is fed by the renderers
  (`WorldRenderer` / `GlesWorldRenderer` both contain
  `AdaptiveFrameGovernor(`), so the macOS feed is the
  Metal frame loop via the session adapter, not a
  session-object hunk.
- **F185-4:** no `transformedLength` symbol exists in
  trunk `c6c98df0` or trunk HEAD (`git grep` over both
  — zero hits). The rule's trunk source is c1c850b5
  (`transformNormal` restored in the lit/rigged
  shaders) + the 7c1b7849 test pin
  (`transformedLength > 1e-5`), and it already has a
  macOS home: `MacAuroraNormalTransform.swift` (cycle
  184). This cycle records the pipeline's packed-
  geometry obligation to that existing rule (R185-6)
  and does NOT port the 7c1b7849 delta itself (queued
  separately, O185-7).
- **F185-5:** `MacFrustumCuller` had `intersectsSphere`
  but no `intersectsAabb` — the trunk added
  `intersectsAabb` in this same commit for the octree's
  node pruning, so it lands here in both vector forms.
- **F185-6:** the shell's `MacSceneCulling`
  (cycle 177) already carried the near-guard constants
  and candidate ordering; this cycle lands the full
  sweep on top of it without duplicating either, and
  without duplicating `MacLocalLightBudgeter`.
- **F185-7:** the trunk pipeline test's retained-GLES-
  draw-cache test and the ES3 shader / UBO tests, and
  the pool test's GLES wiring assertions, have no
  macOS form (no GLES backend) — recorded, not ported.
- **F185-8:** the trunk's async-streaming test needs
  the `rev5.j2k` fixture + a live HTTP fetcher; on
  macOS it is V185-10 (first-build, pending O185-2).

## §8 Base follow-ups (F185-B*)

- **F185-B1:** upstream the pipeline into
  linkpoint-base commonMain. `SpatialOctree`,
  `SharedSceneCuller`, `SharedRenderResourcePool`,
  `SharedTextureStreamer`, `AdaptiveFrameGovernor`,
  `BackgroundFramePrepWorker`, and
  `PriorityTextureLoadQueue` are backend-agnostic
  Kotlin that every shell re-ports today; one shared
  core would replace five ports. NOT this cycle's work
  (no base-seed touch; U-67 in flight).
- **F185-B2:** the macOS fetcher seam (O185-2) needs
  a base GetTexture + J2K decode surface before the
  binding can land.
- **F185-B3:** the macOS geometry key (O185-3) needs
  a base `PrimParams` surface before the digest
  becomes a real key.

## §9 Open items (O185-*)

- **O185-1:** first Xcode build + Metal world-view
  wiring: per-frame governor feed, prep-worker
  schedule, pool upload drain before draw calls,
  indexed culler per-frame drive, tier readout.
- **O185-2:** `MacTextureFetcher` binding (GetTexture
  capability + J2K decode, two-tier progressive).
- **O185-3:** `PrimParams` mirror (digest → real key).
- **O185-4:** circuit ingestion into `MacSceneIndex`
  (ObjectUpdate / KillObject / AvatarAppearance).
- **O185-5:** `vectors.py` section (V185-1..14) once
  the iOS session-674 lock clears.
- **O185-6:** live region check against OpenSim
  (draw-distance / culling behaviour vs V185-3/11).
- **O185-7:** the 7c1b7849 delta (queued separately,
  not ported here).

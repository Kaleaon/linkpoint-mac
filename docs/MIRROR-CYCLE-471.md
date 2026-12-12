# Mirror cycle 471 (macOS) — async material preload / staged renderer init

Target: Android PR #295 merge
`fbc7976cd05bc816a5fb1b6bd09f411a126312a3` (head
`3b31ef6e0d08d3e5273809a0c03c684da5be0313`, base
`1cf86c091fa79ee770cbce799b2a791463962d47`, 8 commits,
11 files +1478/-286, read exactly via PAT gh.py
GH_LIMIT=1000000, STATUS 200). Disk 66 GB. Base
untouched (U-67 in flight).

## Contract (PR #295, exact)

- `MobileMaterialCompiler`: payload preparation split
  from main-thread `Material.Builder` creation;
  asset/cache I/O on IO dispatcher, `.mat` compile on
  Default; atomic temp-file-and-rename cache writes
  (`<cache>.tmp`), corrupted-cache retry preserved.
- `StagedMaterialPreloader.initializeAndStageOptional`:
  preload 13 core payloads off-main → create engine on
  main → publish → prepare+attach 7 optional
  incrementally; cancellation checked before preload,
  engine creation, and each optional prepare/attach.
  `WorldScreen` LaunchedEffect keyed by backend: rapid
  backend switch / leaving cancels in-flight work.
- `Materials`: `CORE_MATERIAL_NAMES` (13: prim,
  prim_blend, prim_lit, prim_lit_mask, particle,
  particle_add, flat, terrain, sky, water, underwater,
  clouds, stars) / `OPTIONAL_MATERIAL_NAMES` (7:
  beacon, prim_lit_skinned, prim_lit_skinned_mask,
  prim_unlit_skinned, aurora_sky, god_rays,
  weather_precip); `attachOptionalMaterial` destroyed /
  unknown / already-loaded guards; lazy aurora/god-rays
  instances; skinned re-sync `forceSync`; beacon
  fallback upgrade.
- Deferred GPU allocation: WeatherRenderer buffers only
  when precipitation active && weather_precip attached;
  stereo RefractionPass only when stereo preview &&
  viewportWidth >= 2.
- GLES: `compileCore()` (4 programs) replaces eager
  `compileAll()`; `beginFrame(2)` / `warmUpNext(1)`
  budgets, lazy demand compile with failure
  memoization for the remaining 8.
- `AsyncMaterialPreloadAndStagedInitTest` (+513).

## Landed (macOS translation)

- `MacStagedMaterialPreload.swift`: exact 13/7
  partition (union == cycle-466 canonical 20, credited),
  prepared-payload type (bundle/diskCache/compiled),
  staged plan with Android cancellation checkpoints,
  optional attach registry (guard order preserved),
  frame compile budget 2 / warm-up 1 with failure
  memoization (Metal pipeline warm-up form of the GLES
  budget — no GLSL copied), deferred weather/stereo
  gates (stereo width per-window, desktop multi-window
  parameter), atomic cache-write policy with macOS
  Application Support `filamat_cache` convention.
- `MacRenderBackend.swift`: `MacRenderBackendStore`
  owns the registry; `setBackend` resets staging
  (rapid-switch cancellation form), attach/destroy
  entry points for the future renderer host.
- `MacStagedMaterialPreloadTestVectors.swift`:
  `pinnedVectors471()` — partition, plan shape, attach
  guards, budget/memoization, gates, cache steps.
- pbxproj IDs …228/…229.

Credited overlap: cycle-435 predictive *texture*
preload (different preload; untouched), cycle-466
canonical catalog + Metal `.filamat` bytes.

## Verification

- swift_balance via vectors.py import on touched Swift.
- Python mirror of pinned vectors.
- Duplicate-definition audit.
- No Xcode on this VM — UNVERIFIED-ON-APPLE, Xcode
  proof pending; no live Filament/Metal world renderer
  exists in this shell yet, so payload I/O / material
  build / pipeline warm-up execution is host-owed.

## Gaps

- G-471-1: renderer host must drive the plan (bundle
  payload reads off-main, main-thread material build,
  per-frame beginFrame/warmUpNext) when the Metal world
  view lands; base staged-init contract is U-67.
- G-471-2: first Xcode run must execute
  pinnedVectors471().

Landed: remote c849a271c57fb45c4e2a2c98b5fb5b2aff2dab0f
(parent ef662e23, tree c032bd3ee4eefda0432843bcfcb8de0e097247ca
== local, PATCH 200, head readback verified).

# Mirror cycle 369 (macOS) — Filament render policy + sky-dome depth culling

Target: Android 2.0.5 landing `853f4c00`
(`853f4c00de4f3b547d96b8634549550af847167a`, parent
`d7557524`, 2026-12-09T19:39:31Z, "feat(materials):
enable depth culling and correct sky dome clipping") —
MATERIALS/RENDERER half only. The UI-shell half
(ClassicAppShells / LiquidGlassShaders /
SkinNativeControls + UI deltas) is cycle 370 — NOT
touched here.

Remote macOS head at cycle start: `2df267d6` (full
`2df267d6fd043fe99bcd87eb4798bd3925ddeb7f`, tree
`c1962237420140181bfd6a244f64fcb4b1367843`,
"Mirror cycle 358 (macOS): record-fill — remote sha
9108c1ac, tree dacdf66c"), verified fresh via
`gh_head.py` + the branches API at cycle start.
Local mac-seed HEAD is `ad1cb06` (same message; the
API-recreated twin of the same content).

## Android source (verified this cycle, not trusted from the brief)

- Commit read via `gh.py` (`GH_LIMIT=1000000`):
  43 files, parents `['d7557524…']`, message matches
  the brief. The 14 materials/renderer files in
  `c369-materials-patches.txt` are the full materials
  half; the two test files (`FilamentRenderPolicyTest.kt`,
  248 lines; `FilamentAtmosphereMaterialsTest.kt`, 96
  lines) were fetched by blob at `853f4c00` this cycle.
- `FilamentRenderPolicy.kt` pins (blob-fetched):
  constants :62/:65/:68/:71/:74, `resolvePostProcess`
  :80-129, `resolveViewFog` :131-174,
  `resolveDynamicResolutionEnabled` :176-180,
  `resolveGodRaysStrength` :182-191,
  `resolveSkyAuroraStrength` :193-201.
- `SceneDiagnostics.kt` pins: filter fields :33-39,
  `hasActiveOverrides` :55-60, `RenderPipelineTelemetry`
  :212-228, snapshot field :255, formatter section
  :682-695.
- Material pins (blob-fetched): `aurora_sky.mat`
  `depthCulling` :8, dome :27, discard :38;
  `clouds.mat` :12/:47/:66/:144/:157;
  `god_rays.mat` :8/:28-29/:37/:50-53/:55;
  `stars.mat` :10/:36/:53; source-tree
  `materials/clouds.mat` :25/:61/:79/:186/:189,
  `materials/stars.mat` :24/:63/:85.
- Glow inputs re-verified against the local Android
  tree (`Glow.kt`): `GLOW_RESOLUTION_POW_DEFAULT = 9`,
  `GLOW_FILAMENT_LEVELS_MIN = 3`,
  `GLOW_ITERATIONS_DEFAULT = 2`,
  `resolveGlowBloom` strength coerce 0..1, resolution
  `glowBufferResolution(pow)` = 512 at pow 9, levels
  `iterations * 2` clamped 3..12.

## What landed (macOS, this cycle)

- `Linkpoint/MacFilamentRenderPolicy.swift` (new) —
  pure-Swift `FilamentRenderPolicy` mirror:
  `MacFilamentPostProcessPlan` /
  `MacFilamentViewFogPlan` + the five resolvers +
  constants (`reversedZFarPlaneNDC` 0.0,
  `maxBloomHighlightClamp` 4.0,
  `maxFilamentBloomStrength` 0.28,
  `safeFilamentBloomLevels` 3,
  `maxFilamentGodRaysStrength` 0.45) +
  `skyDomeRadiusMeters` 1050 (< `macSunCameraFar`
  1100).
- `Linkpoint/MacRenderPipelineTelemetry.swift` (new)
  — `MacRenderPipelineTelemetry` (15 fields, verbatim)
  + `MacRenderPipelineTelemetryFormatter.markdownLines`
  (trunk section, same order/wording).
- `Linkpoint/MacFilamentRenderPolicyTestVectors.swift`
  (new) — `checkAll() -> [String]`, six golden cases
  V1–V6 mirroring `FilamentRenderPolicyTest.kt`
  (V6 backend label "Filament (Metal)" — the one
  translation; the trunk's "Filament (OpenGL ES)" has
  no macOS analogue).
- `Linkpoint/MacSharedSceneCuller.swift` —
  `MacRenderDebugFilter` gains the six toggles +
  `hasActiveOverrides` additions (defaults match the
  trunk: `showFilamentViewFog = false`, the rest true).
- `Linkpoint/AuroraPass.swift` — `updateAurora`
  gains `effectiveAuroraStrength` /
  `effectiveGodRaysStrength` (default = frame values)
  + `lastAppliedGodRaysStrength` /
  `activeGodRaysStrength`; `hideAll()` zeroes the
  tracked strength.
- `Linkpoint/Diagnostics.swift` —
  `MacDiagnosticsSummary.lines` takes an optional
  `pipelineTelemetry` and appends the formatter
  section.
- `Linkpoint.xcodeproj/project.pbxproj` — the three
  new files added (IDs 168/169/16A, next free after
  167; the pre-existing ...12E shared-ID defect is
  untouched).
- `docs/FILAMENT-RENDER-POLICY-MACOS.md` (new) —
  parity spec: surface table pinned file:line,
  sky-dome/depth-culling spec for Filament on Metal,
  material-source vs compiled-override decision
  recorded as TODO(first-Xcode-build), golden
  vectors, honest gaps O369-1..O369-5.

## Verification (actually run)

- Swift balance scanner (`vectors.py`
  `swift_balance`, the fixed Apple script, imported
  and called directly): 0 errors on all six touched
  Swift files.
- Golden numbers recomputed from the formulas in
  Python: V3 strength 0.28 / resolution 384, V2
  maxOpacity 0.45 / density 0.012, V4 god-rays 0.45 —
  all reproduce.
- pbxproj referential validation: each new file
  exactly once as PBXBuildFile, PBXFileReference,
  group child, and Sources entry; braces/parens
  balanced; 265/265 Swift files on disk referenced.
  The ...12E shared-ID defect (AdaptiveQuality.swift
  + ChatModernisationSessionAdapter.swift) is
  pre-existing and unchanged.
- Local OpenSim check: `http://127.0.0.1:9000/`
  answers HTTP 404 = grid listening (record only —
  no live leg claimed; renderer policy is
  unit-testable).
- No live-socket MockGrid tests. No Xcode here —
  Apple proof pending.
- No forward/back dispatch touched; no movement
  state read or written.

## Honest gaps (carried, not hidden)

- O369-1 — No live call site resolves a
  post-process / view-fog plan yet (world view not
  built). Policy consumed by `MacAuroraPass` +
  diagnostics formatter only.
- O369-2 — No macOS scene-diagnostics snapshot, so
  no snapshot `pipelineTelemetry` field yet;
  `MacDiagnosticsSummary.lines` carries it instead.
- O369-3 — No cloud/star entity management on macOS;
  `showCloudsAndStars` is filter-model only.
- O369-4 — Material-source vs compiled-override
  decision: TODO(first-Xcode-build).
- O369-5 — No Settings-window pane for the new
  toggles: no store owns the filter, no 3D
  Diagnostics Inspector view exists yet. Model +
  adapter only.

## Push

- Remote head re-read fresh immediately before the
  push: `2df267d6fd043fe99bcd87eb4798bd3925ddeb7f`
  (tree `c1962237420140181bfd6a244f64fcb4b1367843`);
  local parent tree verified == remote tree before
  pushing; ref PATCHed for the existing branch (422 on
  create is normal, expected).
- Remote sha: `e65ce05916251e826c9d233eb1c1f1379c78a2b2`
- Remote tree verification: remote tree
  `a9af27eb3ee375b8c61e2472870c6efd2158baad` == local
  tree; parent `2df267d6…` == prior remote head;
  remote commit file list read back: the 9 files
  above, no extras. LANDED.

## Next target

Cycle 370: the UI-shell half of `853f4c00`
(ClassicAppShells / LiquidGlassShaders /
SkinNativeControls + UI deltas).

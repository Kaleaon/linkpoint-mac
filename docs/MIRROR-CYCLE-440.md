# Mirror cycle 440 (macOS) — shared WaterMaterialDriver

Target: Android PR61 merge
`cd40b9cb1656423855ad607c738889000666d9db` (parents
46ea14d6+2c319446, 9 files +521/-553, read exactly via PAT
gh.py GH_LIMIT=1000000, STATUS 200). Disk 67 GB. Base
untouched (U-67; shell-only dedupe).

## Contract (PR61, exact bounded chunk)

- New `WaterMaterialDriver.kt` (+319): one driver per water
  plane owning water.mat + underwater.mat instances, all
  sampler bindings (uNormalMap/uNormalMap2/uEnvironmentMap/
  uRefractionMap), every shared uniform write, and the
  underwater material swap. `WaterSurfaceParams` carries the
  per-sync contract (normalMapNext defaults to current,
  waterBlend/turbulence/caustics 0, dynamicWaves true,
  volumetric false, refraction mode/depth/dispersion nil).
- Init writes wave tables + placeholders + explicit matc
  defaults (uDynamicWaves 1, uTurbulence/uCaustics/
  uDisplacerCount 0, underwater uLightDir (0,0,1),
  uVolumetric 0), then seeds initial env/refraction binds
  for instances created mid-session.
- EnvironmentRenderer (+44/-268) and WaterPrimRenderer
  (+54/-220) delegate: region forwards EEP values with
  displacerTarget REGION + cross-fade normal maps; prims
  forward description values (turbulence ?: 0,
  dynamicWaves != false, caustics ?: 0,
  volumetric == true) with target PRIMS. Prim renderer
  keeps renderer-level applied env/refraction textures to
  seed new prim drivers and fan binds out per prim.
- WorldRenderer (+14/-6): bindWaterEnvironmentMap forwards
  to both renderers; unbind before reflections uninstall.
- Five guard tests repoint at the driver (caustics,
  dynamic waves, refraction incl. clampLinear-only sampler,
  volumetric, texture lifecycle ordering).

## Landed (macOS translation)

No live Filament Metal world view exists in the mac shell
yet, so this lands the shared driver as the pure state
machine + ordered write plan behind a backend protocol,
translated to macOS parameters, never copied:

- `MacWaterMaterialDriver.swift`: MacWaterSurfaceParams
  (exact fields/defaults + primOptionals forwarding),
  MacWaterMaterialDriver (init plan 25 writes, identity-
  gated env/refraction binds via the existing
  resolveEnvironmentMapBind, update() in Android write
  order incl. atmosphere first, displacers via existing
  cutsForLevel, normal-bind resolver, glint roughness/
  probe LOD/specular via MacWaterGlint, refraction plan via
  MacWaterRefractionContract, all 9 underwater uniforms
  per sync, swap-on-change with invalid-instance state
  flip, onBeforeDestroyTexture, destroy), and
  MacWaterMaterialDriverGuard mirroring the five guard
  tests. macOS-specific: session-level driver shared by
  all windows (multi-window views apply the same plan; no
  per-window driver), no menu-bar/Settings surface, input
  untouched, in-memory handles only. Existing
  MacEnvironmentRenderer/MacWaterPrimRenderer bind machines
  stay until the world view adopts the driver.
- `MacWaterMaterialDriverTestVectors.swift`:
  pinnedVectors440 — defaults, prim forwarding, init plan,
  seeded binds, identity gates, normal-bind truth table,
  update order + 9 underwater writes, swap semantics,
  destroy-texture path, guard clean/dirty.
- pbxproj: both files registered (fresh IDs …174/…175;
  only pre-existing duplicate fileRef …12E remains).

## Verification

- swift_balance ([], 0) x2 via vectors.py import.
- Python mirror of init/bind/normal/swap counts: pass.
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (world-view landing)

- Adopt the driver in MacEnvironmentRenderer /
  MacWaterPrimRenderer over real Filament Metal material
  instances (retiring their duplicated bind machines),
  fan env/refraction binds out per prim, wire
  bindWaterEnvironmentMap + unbind-before-uninstall in the
  world renderer, Xcode compile + on-device run.

Landed: remote `a1c2794085cca72c4af0eca91380996a4c14acc5`
(parent `60ad21377e5ed2866f87d9315c0a2cbe83c3b225`, tree
`f5e34fe18cafe78ea897370c13fad4a30cc69498` == local tree),
verified by commit readback (4 files).

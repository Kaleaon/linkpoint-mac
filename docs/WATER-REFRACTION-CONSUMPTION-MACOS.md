# Screen-space refraction consumption — macOS parity spec (mirror cycle 118)

Cycle 118, 2026-12-03 ~19:35 CST. Target: Android `11b5e5d2`
— "feat(water): screen-space refraction — water.mat
samples the RefractionPass texture (R/D/P)" (parent
`9ec76b87`, tree `1d34a3b9`, committed
2026-12-04T00:52:51Z = 18:52:51 CST; 9 files +422/−23:
`materials/water.mat` +64/−1, `app/src/main/assets/
materials/water.filamat` (binary, recompiled),
`app/src/main/kotlin/app/linkpoint/viewer/world/
EnvironmentRenderer.kt` +57/−0, `.../world/
WaterPrimRenderer.kt` +64/−1, `.../world/
WorldRenderer.kt` +11/−0, new `app/src/test/kotlin/
app/linkpoint/viewer/world/
WaterRefractionMaterialTest.kt` +195, `core/src/main/
kotlin/app/linkpoint/core/scene/
WaterPrimRefraction.kt` +16/−17, `.../scene/
WaterPrimRender.kt` +5/−4, `core/src/test/kotlin/
app/linkpoint/core/WaterPrimRefractionTest.kt`
+10/−0), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs
in `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c118-ref-android/`
(commit JSON `commit-11b5e5d2.json`,
`water.mat` blob `5570e66d` (27,281 B),
`WaterPrimRenderer.kt` blob `3148b86f` (33,284 B),
`EnvironmentRenderer.kt` blob `b150854e` (49,325 B),
`WorldRenderer.kt` blob `69e63ee2` (144,562 B),
`WaterPrimRefraction.kt` blob `5504fd3a` (4,810 B),
`WaterPrimRender.kt` blob `3e8e7061` (26,281 B),
`WaterRefractionMaterialTest.kt` blob `df332104`
(10,823 B), `WaterPrimRefractionTest.kt` blob
`61c94cd6` (4,574 B), `water.filamat` blob `40ab81a6`
(33,157 B) — all nine blob SHAs recomputed and
matching the API-reported file list; the parent blobs
proving the bind + uniform hunks are new are in the
same dir (`parent-WaterPrimRenderer.kt` `16cc7327`
(29,622 B), `parent-EnvironmentRenderer.kt`
`befb9893` (46,069 B), `parent-WorldRenderer.kt`
`80a62181` (143,756 B), `parent-WaterPrimRefraction.kt`
`a255a7eb` (4,769 B), `parent-WaterPrimRender.kt`
`90851560` (26,174 B), `parent-WaterPrimRefractionTest.kt`
`88f27b1e` (4,056 B) — also SHA-verified; none of the
six carries a `bindRefractionMap` / `uRefractionMap` /
`uUseRefraction` reference, so the bind + the uniform
contract are entirely new in this commit).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the
SCREEN-SPACE REFRACTION CONSUMPTION PORT: the
`uRefraction*` uniform contract + `bindRefractionMap`
(identity-gated, cubemap-bind pattern) for region water
+ prim-water surfaces, per-sync plan resolution with
eye-side-aware eta, and the `uUseRefraction`
0-until-first-bind guard. It does NOT touch base-seed
(U-67 in flight there; Session 2 flag stands) and makes
NO WORK-QUEUE claim — no base work (trunk `core/`, not
base commonMain).

## What landed

- `Linkpoint/MacWaterRefractionContract.swift` —
  the eye-side-aware eta: `resolve` now returns
  `eyeBelowWater ? ior : 1 / ior` for IOR mode
  (1.33 below the surface, 1/1.33 above it — the
  resolver, not the shader, owns the side, because the
  shader's `refract()` takes the plan's eta straight),
  nil for SIMPLE; the scope note now records that the
  screen sample EXISTS on the trunk and the macOS seam
  consumes the plan per sync + bind; the
  `screenSamplePassExists` / `surfaceConsumesRefraction`
  flags flip to true (the shell-side seam consumes the
  plan — the Metal material file itself is still pending,
  O87-1); `underwaterConsumesRefraction` stays false
  (underwater.mat has no surface to refract through).
- `Linkpoint/MacWaterPrimRenderer.swift` — the
  prim-water half: `MacWaterPrimUniforms.refractionPlan`
  (resolved in `make` every sync from the prim's
  already-resolved params + the camera-vs-level eye
  test, the same test as `isEyeInsideVolume`), the
  backend's `applyWaterPrimUniforms` doc now maps the
  plan onto `uRefractionOffset` / `uRefractionEta` /
  `uRefractionDispersion` / `uRefractionDepth`,
  `bindRefractionMap` (identity gate, loops the live
  prims through `applyRefractionMapBind`, create-time
  bind in `sync` so a prim created after the pass
  produced its first texture starts bound) +
  `MacWaterPrimRendererBackend.applyRefractionMapBind`
  (non-nil texture → `uRefractionMap` + flag 1; nil →
  white placeholder + flag 0).
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  region-water half: `bindRefractionMap` (identity gate
  + `refractionMapEnabled` flag, flipping only on a
  real bind/unbind, never per sync — the trunk's
  `EnvironmentRenderer.bindRefractionMap` verbatim) +
  `MacRegionWaterEnvironmentBackend.
  applyRegionRefractionMap(texture:useRefraction:)` +
  `applyRegionRefractionPlan(_:)` +
  `refractionPlan(eep:cameraHeight:waterHeight:)` (pure:
  the EEP water's a/b scales with the SIMPLE defaults
  — mode nil, depth nil → 1.0 m, dispersion null → 0;
  the eye side from the camera below the region level)
  + `syncRefractionPlan` (resolves + forwards every
  environment sync).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `syncRefractionMaps(refractionTexture:regionWater:
  primRenderer:)` driving BOTH water binds from the
  world view's `MacRefractionPass` texture on the
  environment cadence, beside the cubemap binds (the
  trunk's `WorldRenderer.syncEnvironment` refraction
  hunk, region first, then prim). No session state for
  the texture (no `currentRefractionMap`): the pass is
  one per world-view window (D117-4), so the texture is
  per-window, not per-session — the caller passes its
  window's pass texture each sync and the identity
  gates make the re-drive a no-op.
- `Linkpoint/MacWaterPrimMaterialContract.swift` —
  the material-side consumer contract: the six
  `uRefraction*` uniform names + types + defaults
  (`uRefractionMap` sampler2d, binding 4 in the
  recompiled water.filamat; `uUseRefraction` float
  default 0.0, gate `> 0.5`, read in exactly one place;
  `uRefractionOffset` / `uRefractionEta` / `uRefractionDispersion`
  float default 0.0; `uRefractionDepth` float default
  1.0), the fog-path constant 0.6, the IOR eta floor
  0.001, the TIR guard 0.0001, and the pure helpers
  `refractionFogFactor(fogDensity:depthMeters:)` (`1 -
  exp(-fogDensity * 0.6 * D)`) +
  `refractionSampleOffset(offsetDirection:offsetScale:
  channelScale:)` — the trunk's `water.mat` block
  verbatim, including its ordering (after the analytic
  refracted colour, before the caustics modulation)
  and its known-unverified points.
- `docs/WATER-PRIMS-MACOS.md` — the cycle-118 section
  (decisions D118-1–D118-7, divergences D-118-1–D-118-5,
  findings F118.1–F118.10, base follow-up BF-118-1).
- `docs/MIRROR-CYCLE-118.md` (the record).

## What was NOT mirrored (honest scope)

- No base work: `WaterPrimRefraction` / `WaterPrimRender`
  are trunk `core/`, NOT linkpoint-base commonMain;
  whether they port to base first is a base decision,
  not this leg's (BF-118-1 recorded only; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).
- No `.mat` / `.filamat` change: mac-seed holds no
  `.mat` / `.filamat` — the trunk recompiled
  water.filamat with matc 1.81 (v81 unlit, new uniforms
  + sampler binding 4 in the binary); the macOS
  material arrives with the world view (O87-1), and
  the contract above is the spec it must satisfy.
  The trunk's `WaterRefractionMaterialTest` is pinned
  as source text + transliterated in Python (Part AI),
  not run — no JVM here, and the macOS side has no
  Xcode compile either (O85-1).
- No live caller drives a bind or applies a uniform yet
  (O118.4): no world view — the bind methods +
  `syncRefractionMaps` + `syncRefractionPlan` are the
  spec the world view must satisfy when it lands
  (create with the view, resize on window size change,
  render before the main view, destroy on teardown;
  bind both waters + resolve the region plan on the
  environment sync).
- No stereo / cubemap per-eye pass: the trunk's mono
  path only renders the pass and samples the last
  mono-pass texture in the stereoscopic preview; macOS
  has no stereo preview or 360° capture either
  (O118.3).
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live refraction leg on screen
  yet.

## Decisions (cycle 118)

- D118-1: no new files — the whole chunk lands in the
  five existing files (contract, prim renderer,
  environment renderer, session adapter, material
  contract), following the one-contract-per-key pattern
  (cycle 109 C / cycle 111 V / cycle 112 R/D/P / cycle
  117 layers): the resolver change lives in the
  contract file, the bind + per-sync feed live in the
  two renderer files, the call-site driver lives in
  the session adapter, the material side lives in the
  material contract. No pbxproj change (no new files,
  ids `...118`/`...119` still the live max).
- D118-2: the trunk's `WaterPrimRenderer.bindRefractionMap`
  is mirrored as a Swift method with the trunk's own
  shape (identity gate, loop over live prims, applied
  state) — NOT refactored onto the cycle-91
  `resolveEnvironmentMapBind` resolver: the trunk never
  refactored it either, and the two binds differ (the
  cubemap bind resolves a null-vs-non-null policy with
  a `changed` verdict; the refraction bind is a plain
  identity gate + per-instance apply). Two shapes of one
  policy exist on the trunk, and they exist here too,
  verbatim (the D-93-3 precedent).
- D118-3: the region bind keeps its own
  `appliedRefractionMap` / `refractionMapEnabled` flag
  and its own inline policy, mirroring the trunk's
  region bind verbatim (the cycle-93 precedent: the
  region water never went through the resolver, and the
  base follow-up is to unify them in base, not to paper
  over the trunk's shape in the shell).
- D118-4: the per-sync plan rides the per-sync
  uniforms struct (`MacWaterPrimUniforms.refractionPlan`,
  resolved in `make`) for prim water — NOT a separate
  per-sync call — because the trunk sets the four
  uniforms in `updateUniforms` beside the other water
  uniforms; the region water takes the same plan
  through `syncRefractionPlan` because the region water
  has no per-sync uniforms struct on macOS yet (no
  sky-sample surface, BF-87-3) — the two call shapes
  differ for the same reason the trunk's two call
  sites differ (prim `updateUniforms` vs region water
  block).
- D118-5: `syncRefractionMaps` holds NO session state
  (no `currentRefractionMap`): the cubemap's session
  state exists because the cubemap is one per session;
  the refraction texture is one per world-view window
  (D117-4), so session state would be wrong — the
  caller passes its window's pass texture each sync.
  The method still exists (rather than leaving the
  call site as a doc note) per the cycle-93 D91-3
  precedent: the pinned call-site contract is a real
  method.
- D118-6: the three cycle-112 non-pins flip to true
  (`screenSamplePassExists`, `surfaceConsumesRefraction`)
  with the macOS meaning documented on the flag:
  the pass + shader consumption exist on the trunk and
  the macOS seam (pass class + bind + per-sync uniforms)
  exists; no live world view renders the pass yet
  (O117.3), so no pixel changes on macOS. The
  cycle-112 vectors' AE4b/AE4c checks are updated in
  place with SUPERSEDED notes (the cycle-117 AG6f
  precedent), not left asserting the stale state.
- D118-7: the trunk's `WaterRefractionMaterialTest`
  is pinned as source text + transliterated in Python
  (Part AI), not run — no JVM here, and the macOS side
  has no Xcode compile either (O85-1). The vectors
  transliterate the 11 test contracts against the
  fetched `.mat` + renderer blobs and the Swift seam;
  they are not a substitute for the trunk's run, and
  the trunk's own commit message labels the chunk
  unverified until a device/CI run proves it.

## Divergences (macOS vs trunk)

- D-118-1: no `.mat` / `.filamat` on macOS — the
  trunk recompiled water.filamat with matc 1.81 (v81
  unlit, new uniforms + sampler binding 4); mac-seed
  holds no material file, so the material side is the
  contract (`MacWaterPrimMaterialContract` — names,
  types, defaults, the fragment recipe verbatim, the
  pure fog-factor + sample-offset helpers) until the
  world view brings a material (O87-1). The uniform
  contract is identical; only the file is absent.
- D-118-2: the trunk's `refract(-viewDir, normal, eta)`
  / `getNormalizedViewportCoord()` / `texture()` calls
  live in the `.mat` fragment, which macOS does not
  have — the Swift side pins the recipe (screen UV,
  SIMPLE wave-normal / IOR Snell offset, dispersion
  spread, depth fog, gate) as the contract the future
  Metal material must satisfy verbatim. No GLSL is
  invented here and none is needed: the recipe is the
  trunk's text.
- D-118-3: macOS `MacWaterPrimRenderer.bindRefractionMap`
  takes `AnyObject?` (the opaque Filament Metal
  texture handle) where the trunk takes `Texture?` —
  the same opacity the cubemap bind uses (the backend
  casts to its Filament Metal texture type). The
  identity gate is Swift `===` on the opaque handle,
  the trunk's `===` on the Texture.
- D-118-4: Swift `Float` is 32-bit, the trunk's `Float`
  is 32-bit — no width divergence at these constants;
  the fog factor `1 - exp(-fogDensity * 0.6 * D)` uses
  Swift `exp` on `Float` (the vectors pin the 0.6
  constant and the shape, not the last bit).
- D-118-5: the trunk binds in `WorldRenderer.
  syncEnvironment` (every sync, beside the cubemap
  bind); macOS binds in `MacWaterPrimSessionAdapter.
  syncRefractionMaps` (every environment sync, beside
  `syncEnvironmentMaps`) — the same call site in the
  macOS shape (the world view's environment sync is
  the macOS `syncEnvironment`), and the same order
  (region first, then prim). The pass renders every
  frame; the bind only moves on resize, so the
  environment cadence loses nothing (the analytic path
  holds for <1 s after a resize, the same tolerance
  the cubemap bind already accepts).

## Findings (cycle 118)

- F118.1: trunk target SHA-verified — commit
  `11b5e5d2`, parent exactly `9ec76b87`, tree
  `1d34a3b9`, committed 2026-12-04T00:52:51Z
  (18:52:51 CST); 9 files +422/−23. All nine blobs
  recomputed from the fetched content and matching
  the API-reported file list (`water.mat` `5570e66d`,
  27,281 B; `WaterPrimRenderer.kt` `3148b86f`,
  33,284 B; `EnvironmentRenderer.kt` `b150854e`,
  49,325 B; `WorldRenderer.kt` `69e63ee2`, 144,562 B;
  `WaterPrimRefraction.kt` `5504fd3a`, 4,810 B;
  `WaterPrimRender.kt` `3e8e7061`, 26,281 B;
  `WaterRefractionMaterialTest.kt` `df332104`,
  10,823 B; `WaterPrimRefractionTest.kt` `61c94cd6`,
  4,574 B; `water.filamat` `40ab81a6`, 33,157 B).
  The six parent blobs are SHA-verified too
  (`16cc7327` / `befb9893` / `80a62181` / `a255a7eb` /
  `90851560` / `88f27b1e`) and carry no
  `bindRefractionMap` / `uRefractionMap` /
  `uUseRefraction` reference — the bind + the uniform
  contract are entirely new in this commit.
- F118.2: CI on `11b5e5d2` — 4/4 check runs completed
  success (Attest & Publish GitHub Release; Test, Lint
  & Build Release APK; Android App Unit Tests, Lint &
  Debug APK; Core & MockGrid JVM Tests — read from the
  check-runs API by this leg). The commit message's
  verify-plan.sh line — 176 core + 61 material tests,
  WORLD COMPILE OK — is taken from the message, not
  re-run (no JVM/Gradle here). The test files carry
  exactly 11 `@Test` methods each (`WaterRefractionMaterialTest`
  11, `WaterPrimRefractionTest` 11 — the parent had 10),
  matching the message's "11/11" claims (counted from
  the fetched blobs).
- F118.3: the trunk's `.mat` rules, pinned line by
  line from the fetched `water.mat`: six new uniforms
  (`uRefractionMap` sampler2d, `uUseRefraction` /
  `uRefractionOffset` / `uRefractionEta` /
  `uRefractionDispersion` float default 0.0,
  `uRefractionDepth` float default 1.0); the block
  gated on `uUseRefraction > 0.5` with
  `uUseRefraction` read in exactly one place (the
  gate — counted from the fetched blob: 1);
  `refractUv = getNormalizedViewportCoord().xy`;
  `offsetDir = normal.xy`, IOR via
  `refract(-viewDir, normal, eta)` with the
  `dot(refr, refr) > 0.0001` fallback to the wave
  normal; per-channel spread `(1+P, 1, 1−P)`;
  `refractFog = 1 - exp(-uFogDensity * 0.6 *
  uRefractionDepth)`; `refracted = mix(sampled,
  refracted, refractFog)`; the block sits after the
  analytic refracted colour and before the caustics
  modulation (ordering asserted by the trunk test).
- F118.4: the trunk's resolver change, pinned from the
  fetched `WaterPrimRefraction.kt`: one line — `eta =
  if (resolvedMode == RefractionMode.IOR) (if
  (eyeBelowWater) IOR else 1f / IOR) else null` — plus
  the KDoc scope rewrite (the screen sample now
  exists). The new test `iorEtaInvertsBelowWater`
  asserts 1.33 below / 1/1.33 above.
- F118.5: the trunk's bind hunks, pinned from the
  diffs against the parent blobs: prim renderer gains
  `appliedRefractionMap` + `bindRefractionMap` +
  `applyRefractionMapBind` + the create-time bind in
  `create` + the per-sync plan resolution in
  `updateUniforms` (4 `bindRefractionMap` mentions in
  the new blob, 0 in the parent); region renderer gains
  `appliedRefractionMap` + `refractionMapEnabled` +
  `bindRefractionMap` + the create-time white
  placeholder + `uUseRefraction` 0 + the per-sync plan
  resolution in the water block (3 mentions, 0 in the
  parent); `WorldRenderer` gains the two
  `bindRefractionMap(refractionPass.texture)` lines in
  `syncEnvironment` beside the cubemap bind (2
  mentions, 0 in the parent), outside the IBL if/else.
- F118.6: the trunk's `WaterPrimRender.kt` hunk is a
  KDoc-only change (+5/−4 — the "has no consumer"
  sentence becomes "samples the RefractionPass texture
  with the resolved offset"); no code change there —
  the plan shape is unchanged, only its consumer
  arrived.
- F118.7: the macOS seam has exactly two call sites
  for the bind (one per water kind) and one driver
  (`syncRefractionMaps`) — the same shape as the
  trunk's two `syncEnvironment` lines; the region
  plan has one resolver (`refractionPlan(eep:
  cameraHeight:waterHeight:)`) and one driver
  (`syncRefractionPlan`); the prim plan has one
  resolver (`macWaterPrimRefractionPlan`, via
  `MacWaterRefractionContract.refractionPlan`) and
  rides the existing per-sync uniforms. No other
  construction site of `MacWaterPrimUniforms` exists
  (one site, in `make`), and no concrete backend
  conformance exists in the tree — the two new
  protocol methods break no implementer.
- F118.8: the three known-unverified points are
  carried verbatim from the trunk's `.mat` comment
  (O118.1–O118.3) — they are the trunk's own labels,
  not this leg's invention, and no fix is attempted
  for them here.
- F118.9: no base-seed touch (U-67 in flight), no
  WORK-QUEUE claim; disk 53 GB free at cycle start —
  BELOW the 55 GB floor (source-only, no downloads;
  already reported once — do not re-report).
- F118.10: the stranded cycle-88 record commit
  `c40ef47` (branch `stranded-c88-record`) is
  untouched; s287 honoured (PR #6 never fetched).
  Local mac-seed HEAD at cycle start `600c34d`
  (tree `37e9ea0a` == remote head `e18f4b3e`'s tree —
  the local chain recreates the remote chain's
  content; the cycle-117 close's "still owed" line on
  render settings is superseded — `b1bbc3ed` IS on
  remote main, verified by the coordinator).

## Base follow-ups (cycle 118, not landed)

- BF-118-1: `WaterPrimRefraction` / `WaterPrimRender`
  belong in linkpoint-base commonMain with the rest
  of the water-prims core when they land there (the
  resolver + the plan shape, now with the eye-side-aware
  eta and the shader consumer; the trunk's
  `WaterPrimRefraction` is the shape to port;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).

## Open items

- O118.1: possible double tone-mapping of the sample
  (trunk `.mat` comment): the refraction texture is
  sampled raw — if the refraction View tone-maps its
  target, the sample is double-tone-mapped through the
  main view.
- O118.2: the transparent-blend ghost at low opacity
  (trunk `.mat` comment): the transparent blend still
  composites the live framebuffer behind the surface
  under the sampled colour, so a faint un-offset ghost
  remains at low opacity.
- O118.3: stereo samples the last mono-pass texture
  (trunk `.mat` comment): the stereoscopic preview has
  no refraction pass — a per-eye pass is a follow-up.
- O118.4: live caller — the world view must drive
  `syncRefractionMaps` + `syncRefractionPlan` on the
  environment sync, resolve the prim plans per sync
  (already in the uniforms), and bind both waters;
  the main View must opt into the water layer
  (`setLayerEnabled(WATER_LAYER, true)`, O117.3).
- O117.2: per-eye pass for stereo preview / 360°
  capture (trunk follow-up; macOS has neither yet).
- O87-1: Filament world-view wiring — the refraction
  consumption is the pending home's newest piece:
  implement `MacWaterPrimRendererBackend` +
  `MacRefractionPassBackend` + the region-water
  backend, drive `MacWaterPrimRenderer.sync` on the
  object-sync cadence, drive `syncRefractionMaps` +
  `syncRefractionPlan` on the environment sync, and
  apply the plan to the sampled scene behind the water.
- O85-1 (first Xcode build) and O85-3–O85-5 still
  stand, unchanged.

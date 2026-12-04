# Render-target pass scaffold — macOS parity spec (mirror cycle 117)

Cycle 117, 2026-12-03 ~18:27 CST. Target: Android `9ec76b87`
— "feat(water): render-target pass scaffold — water layer +
second View + offscreen target" (parent `738b1860`, tree
`a36a4d0c`, committed 2026-12-03T22:59:31Z = 16:59:31 CST;
6 files +288/−3: new
`core/src/main/kotlin/app/linkpoint/core/scene/WaterRenderLayers.kt`
+69, new
`core/src/test/kotlin/app/linkpoint/core/WaterRenderLayersTest.kt`
+60, new
`app/src/main/kotlin/app/linkpoint/viewer/world/RefractionPass.kt`
+122, `app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt`
+20/−0, `app/src/main/kotlin/app/linkpoint/viewer/world/WaterPrimRenderer.kt`
+11/−2, `app/src/main/kotlin/app/linkpoint/viewer/world/EnvironmentRenderer.kt`
+6/−1), read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c117-ref-android/`
(commit JSON `commit-9ec76b87.json`,
`WaterRenderLayers.kt` blob `e2912daa` (2,947 B),
`WaterRenderLayersTest.kt` blob `6e9c7e9c` (2,122 B),
`RefractionPass.kt` blob `09b1d311` (5,052 B),
`WorldRenderer.kt` blob `80a62181` (143,756 B),
`WaterPrimRenderer.kt` blob `16cc7327` (29,622 B),
`EnvironmentRenderer.kt` blob `befb9893` (46,069 B)
— all six blob SHAs recomputed and matching the
API-reported file list; the parent blobs proving the old
builder lines are in the same dir
(`parent-WorldRenderer.kt` blob `390573c0` (142,507 B),
`parent-WaterPrimRenderer.kt` blob `6bf64893` (29,013 B),
`parent-EnvironmentRenderer.kt` blob `cff4f24a`
(45,733 B) — also SHA-verified; none of the three
carries a `WaterRenderLayers` / `setLayerEnabled` /
`layerMask` reference, so the layer assignment is
entirely new in this commit).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the
RENDER-TARGET-PASS SCAFFOLD PORT: the water layer
(bit 1) + the second-View / half-res offscreen-target
shape. It does NOT port a screen-sample readback — it
does not exist yet (the next chunk, O117.1) — and it
does NOT claim refraction from the scaffold alone. It
does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE claim.

## What landed

- `Linkpoint/MacWaterRenderLayers.swift` (new) — the pure
  Swift mirror of the trunk's `WaterRenderLayers`:
  water layer bit 1, masks (water 0x02, default 0x01,
  main view 0x03, refraction view 0x01, select 0x03,
  values 0x02), `waterOnlyLayerMask` (bits 0–1 replaced,
  higher bits kept), `isOnWaterLayer`,
  `waterVisible`.
- `Linkpoint/MacRefractionPass.swift` (new) — the macOS
  shape of the trunk's `RefractionPass`: the half-res
  target-size computation (`MacRefractionTargetSize`),
  the lifecycle state (`MacRefractionPassState` — the
  resize no-op rule, `isReady`, destroy), the Filament
  Metal backend protocol (`MacRefractionPassBackend` —
  create the second View on the same Scene/Camera with
  the water layer deselected, (re)create the colour +
  depth textures + RenderTarget, render before the main
  view, destroy target-then-view), and the pass class
  (`MacRefractionPass` — create / resize / render /
  destroy, one per world-view window).
- `Linkpoint/MacWaterPrimRenderer.swift` — the layer
  seam: `createWaterPrim` / `createWallPrim` build the
  entity on the water layer only (`.layerMask(
  WATER_LAYER_SELECT, WATER_LAYER_VALUES)`); the header
  records the cycle-117 landing.
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  region-water creation-time rule: the backend builds
  the region water entity with layer mask water-only
  when it creates the instance.
- `Linkpoint.xcodeproj/project.pbxproj` — the new files
  wired in (ids `...118` / `...119`, next after cycle
  116's `...116` / `...117`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-117 section
  (decisions D117-1–D117-7, divergences D-117-1–D-117-5,
  findings F117.1–F117.12, base follow-up BF-117-1).
- `docs/MIRROR-CYCLE-117.md` (the record).

## What was NOT mirrored (honest scope)

- No base work: `WaterRenderLayers` belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when it lands there (BF-117-1
  recorded only; base-seed untouched, U-67 in flight,
  NO WORK-QUEUE claim). `WaterRenderLayers.kt` is
  trunk `core/`, NOT linkpoint-base commonMain; whether
  it ports to base first is a base decision, not this
  leg's.
- No screen-sample readback, no shader consumption:
  the trunk has none and macOS has none — the pass
  texture is unconsumed on both sides (O117.1). No
  pixel changes on either side from this chunk.
- No `.mat` / `.filamat` change: the trunk's chunk also
  changes no `.mat`, so there is nothing to translate.
- No stereo / cubemap per-eye pass: the trunk's mono
  path only renders the pass; macOS has no stereo
  preview or 360° capture either (O117.2).
- No live caller creates a pass yet (O117.3): no world
  view — the pass class + backend protocol are the spec
  the world view must satisfy when it lands (create
  with the view, resize on window size change, render
  before the main view, destroy on teardown; main View
  opts into the water layer).
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live refraction leg on screen
  yet.

## Decisions (cycle 117)

- D117-1: two new files, following the one-contract-per-key
  pattern (cycle 109 C / cycle 111 V / cycle 112 R/D/P):
  `MacWaterRenderLayers` (pure constants + helpers, no
  Filament/Metal) and `MacRefractionPass` (the pass shape
  — target size + lifecycle state + backend protocol +
  pass class).
- D117-2: the trunk's `WaterRenderLayers` object is
  mirrored as a Swift enum with lowerCamelCase statics
  (the `MacWaterRefractionContract` pattern), the three
  functions transliterated line-for-line; the Kotlin
  `WATER_LAYER_SELECT.inv()` becomes Swift
  `~waterLayerSelect` (F117.4).
- D117-3: the pass's GPU handles live behind
  `MacRefractionPassBackend` (the
  `MacWaterPrimRendererBackend` precedent) — the pure
  half (target size + lifecycle state) is data the
  vectors pin without a GPU; the backend owns the View,
  the textures, and the RenderTarget. The trunk's class
  holds them directly; macOS splits them because the
  shell has no Filament world view yet (D-117-3).
- D117-4: one pass per world-view window (one per
  surface): each window has its own viewport + camera,
  so its own half-res target; the session shares the
  R/D/P plans (`macWaterPrimRefractionPlan`, per prim
  per sync), not the target.
- D117-5: resize has no `surfaceChanged` on macOS — the
  world view resizes the pass on its window's size
  change (the NSView frame / window resize in the world
  view's layout pass), at the same cadence the driving
  camera's projection is recomputed.
- D117-6: the trunk's `WaterRenderLayersTest` is pinned
  as source text + transliterated in Python (Part AH),
  not run — no JVM here, and the macOS side has no
  Xcode compile either (O85-1). The vectors
  transliterate `waterOnlyLayerMask` / `isOnWaterLayer`
  / `waterVisible` against the Swift helpers; they are
  not a substitute for the trunk's run, and the trunk's
  own commit message labels the chunk unverified until a
  device/CI run proves it.
- D117-7: the view-layer contract lives in the pass file
  (main View 0x03, refraction View 0x01) and the
  entity-layer contract lives at the creation sites
  (prim renderer backend + region-water creation-time
  rule) — the trunk splits the same way (the
  `WorldRenderer` init + `RefractionPass` init hunks vs
  the three builder hunks).

## Divergences (macOS vs trunk)

- D-117-1: no screen-sample consumption on macOS — the
  trunk has none either, so this is a shared absence,
  not a divergence in behaviour: both sides hold the
  scaffold + the layer assignment and nothing else.
  When either side lands the shader consumption, the
  other mirrors it; the pass shape is the shared form.
- D-117-2: no `.mat` on macOS — the trunk's chunk also
  changes no `.mat` (no `.mat` file in `9ec76b87`),
  so there is nothing to translate; the
  `surfaceConsumesRefraction = false` /
  `underwaterConsumesRefraction = false` pins from
  cycle 112 still stand.
- D-117-3: macOS `MacRefractionPassState` splits the
  trunk's `RefractionPass` into pure state + backend
  protocol; the trunk's class holds the View/textures
  directly. Same observable behaviour (resize no-op
  rule, render no-op before resize, destroy order
  target-then-view) — the vectors pin all three.
- D-117-4: Swift `Int` is 64-bit; the trunk's `Int` is
  32-bit — the masks are small constants (0x00–0xFF),
  so no overflow divergence at these widths;
  `waterOnlyLayerMask(0xFF)` is 0xFE on both. The
  vectors pin the 0xFF case explicitly.
- D-117-5: the trunk creates the pass in the
  `WorldRenderer` constructor (field init) and resizes
  in `surfaceChanged`; macOS creates it with the world
  view and resizes on window size change — same
  lifecycle, different call sites (no surface on
  macOS).

## Findings (cycle 117)

- F117.1: trunk target SHA-verified — commit
  `9ec76b87`, parent exactly `738b1860`, tree
  `a36a4d0c`, committed 2026-12-03T22:59:31Z
  (16:59:31 CST — the committer date; the author date
  is 22:59:21Z, 10 s earlier, and the first AH1d run
  caught the author-date read); 6 files +288/−3. All
  six blobs
  recomputed from the fetched content and matching
  the API-reported file list (`WaterRenderLayers.kt`
  `e2912daa`, 2,947 B; `WaterRenderLayersTest.kt`
  `6e9c7e9c`, 2,122 B; `RefractionPass.kt` `09b1d311`,
  5,052 B; `WorldRenderer.kt` `80a62181`, 143,756 B;
  `WaterPrimRenderer.kt` `16cc7327`, 29,622 B;
  `EnvironmentRenderer.kt` `befb9893`, 46,069 B).
  The three parent blobs are SHA-verified too
  (`390573c0` / `6bf64893` / `cff4f24a`) and carry no
  `WaterRenderLayers` / `setLayerEnabled` / `layerMask`
  reference — the layer assignment is entirely new in
  this commit.
- F117.2: CI #56 + Publish #77 both completed/success
  on `9ec76b87`; release v2.0.0.77 live with APK +
  SHA-256 (verified via the Actions + Releases APIs).
- F117.3: the commit message's verify-plan.sh line —
  175 core incl. `WaterRenderLayersTest` 10/10 + 50
  material tests, WORLD COMPILE OK — is taken from
  the message, not re-run (no JVM/Gradle here). The
  test file carries exactly 10 `@Test` methods, matching
  the "10/10" claim (counted from the fetched blob).
- F117.4: the trunk's layer rules, pinned line by line
  from the fetched `WaterRenderLayers.kt`: water layer
  bit 1 (mask 0x02), default mask 0x01, main view 0x03,
  refraction view 0x01, select 0x03 / values 0x02,
  `waterOnlyLayerMask` = `(mask & ~select) | values`,
  `isOnWaterLayer` / `waterVisible` = bit tests. The
  Swift enum is a line-for-line transliteration; the
  vectors pin every rule.
- F117.5: the trunk's pass rules, pinned from the
  fetched `RefractionPass.kt`: half-res target
  (`(w / 2).coerceAtLeast(1)` — integer division, odd
  viewports lose the half pixel), colour RGBA8
  SAMPLEABLE + depth DEPTH24, levels 1, viewport
  (0, 0, w, h), resize no-op when unchanged, render
  between beginFrame/endFrame before the main view,
  mono only, destroy target-then-view. The Swift state
  + backend protocol pin the same rules.
- F117.6: the three builder hunks + the two View hunks,
  pinned from the diffs against the parent blobs:
  walls + surface + region water each get
  `.layerMask(SELECT, VALUES)` (2 + 1 occurrences, 0
  in the parents); `WorldRenderer` gains the
  `refractionPass` field (4 mentions), the main-View
  `setLayerEnabled(WATER_LAYER, true)`, the
  `surfaceChanged` resize, the `doFrame` render before
  the main view, and the `destroy` call.
- F117.7: `WorldRenderer.kt` needs no new import — the
  wildcard `import app.linkpoint.core.scene.*` (:13)
  already covers `WaterRenderLayers`; the other two
  modified files add the explicit import
  (`WaterPrimRenderer.kt` :14,
  `EnvironmentRenderer.kt` :17, `RefractionPass.kt`
  :3). No import hunk is missing — the compile passed
  (F117.3).
- F117.8: the trunk's 10 new test contracts, all
  transliterated in Part AH:
  `waterLayerIsBitOne`, `defaultLayerIsBitZero`,
  `mainViewShowsDefaultPlusWater`,
  `refractionViewShowsDefaultOnly`,
  `layerMaskSelectAndValues`,
  `defaultRenderableMovesToWaterOnly`,
  `waterOnlyKeepsHigherBits`, `waterOnlyIsIdempotent`,
  `isOnWaterLayer`, `waterVisiblePredicate`. Defaults:
  water bit 1 / 0x02, default 0x01, main 0x03,
  refraction 0x01, select 0x03 / values 0x02;
  0x01 → 0x02, 0xFF → 0xFE, 0x02 → 0x02.
- F117.9: no base-seed touch (U-67 in flight), no
  WORK-QUEUE claim; disk 53 GB free at cycle start —
  BELOW the 55 GB floor (source-only, no downloads;
  already reported once — do not re-report).
- F117.10: the stranded cycle-88 record commit `c40ef47`
  (branch `stranded-c88-record`) is untouched; s287
  honoured (PR #6 never fetched).
- F117.11: the shared Apple STATE.md on disk ends at
  mirror cycle 76 (Dec 2, 15:20 CST) — the cycle-116
  record's "session 548 (gate re-verification, complete
  ~17:17 CST)" marker is not in this file (624 markers
  total, last line 1339). The iOS leg owns the file;
  flagged here, not reconciled here. The lock does not
  apply (last marker complete) and this cycle does NOT
  edit the file, per brief.
- F117.12: the parent `WorldRenderer.kt` is blob
  `390573c0` — the same blob cycle 116 recorded
  (142,507 B) — so this cycle's trunk diff sits on top
  of the cycle-116 render-settings half (the
  `HapticEffect` / `LinkpointHaptics` imports the
  commit message mentions as the world-compile harness
  fix are Joe's Studio push `6bb511b5`).

## Base follow-ups (cycle 117, not landed)

- BF-117-1: `WaterRenderLayers` belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when it lands there (the layer
  constants + the pass shape; the trunk's
  `WaterRenderLayers` is the shape to port;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).

## Open items

- O117.1: shader consumption — water.mat samples the
  pass texture with the resolved R/D/P offset (the
  trunk's next chunk; macOS mirrors it when it lands).
  Until then the texture is unconsumed on both sides
  and R/D/P still change no pixel.
- O117.2: per-eye pass for stereo preview / 360°
  capture — the PER-EYE half CLOSED in cycle 119
  (trunk `e5839404`, macOS `MacStereoRefractionPasses`
  + the adapter's per-eye bind drivers); the 360°
  capture half stays open by design (neither side
  has a per-eye pass there — the capture samples the
  mono texture). macOS has no stereo preview yet
  (O87-1), so the per-eye half is contract + bind
  wiring + doc until the world view lands.
- O117.3: live caller — the world view must create the
  pass, resize on window size change, render before
  the main view, destroy on teardown; the main View
  must opt into the water layer (`setLayerEnabled(
  WATER_LAYER, true)`).
- O87-1: Filament world-view wiring — the pass is the
  pending home's newest piece: implement
  `MacWaterPrimRendererBackend` + the region-water
  backend + `MacRefractionPassBackend`, drive
  `MacWaterPrimRenderer.sync` on the object-sync
  cadence, and call `macWaterPrimRefractionPlan`
  every sync beside the underwater params, applying
  the plan to the sampled scene behind the water.
- O85-1 (first Xcode build) and O85-3–O85-5 still
  stand, unchanged.

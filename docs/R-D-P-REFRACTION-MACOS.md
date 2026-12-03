# R/D/P refraction resolution — macOS parity spec (mirror cycle 112)

Cycle 112, 2026-12-03 ~14:55 CST. Target: Android `d7fb4747`
— "feat(water): R/D/P refraction resolution — :core contract
for the screen-sample pass" (parent `09a2beda`, tree
`da2c1c12`, committed 2026-12-03T20:41:11Z = 14:41:11 CST;
3 files +210/−2: new
`core/src/main/kotlin/app/linkpoint/core/scene/WaterPrimRefraction.kt`
+99, `core/src/main/kotlin/app/linkpoint/core/scene/WaterPrimRender.kt`
+4/−2, new
`core/src/test/kotlin/app/linkpoint/core/WaterPrimRefractionTest.kt`
+107), read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c112-ref-android/`
(commit JSON `commit-d7fb4747.json`,
`WaterPrimRefraction.kt` blob `a255a7eb` (4,769 B),
`WaterPrimRender.kt` blob `90851560` (26,174 B),
`WaterPrimRefractionTest.kt` blob `88f27b1e` (4,056 B)
— all three blob SHAs recomputed and matching the
API-reported file list; the parent blob proving the old
KDoc lines is the cycle-111 blob already in
`c111-ref-android/` (`WaterPrimRender.kt` `1a7fa384`,
26,045 B — copied to `c112-ref-android/` as
`parent-WaterPrimRender.kt` and SHA-verified there)).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the R/D/P
REFRACTION-RESOLUTION PORT: the description's R/D/P keys
plus the refraction scales a/b are resolved into the
plan the future screen-sample pass will consume. It does
NOT touch base-seed (U-67 in flight there; Session 2
flag stands) and makes NO WORK-QUEUE claim.

## What landed

- `Linkpoint/MacWaterRefractionContract.swift` (new) —
  the pure Swift mirror of the trunk's
  `WaterPrimRefraction`: IOR 1.33 (eta 1/1.33 in IOR
  mode, nil in SIMPLE), default depth 1.0 m, EEP scales
  0.0299 above / 0.2 below, ranges a/b 0–3, D 0.1–50 m,
  P 0–1, channel scales (1+P, 1, 1−P), the `resolve`
  function (mode default SIMPLE, eye side picks the
  active scale, all values coerced to the spec ranges),
  and the per-sync feed shape
  `refractionPlan(for:eyeBelowWater:)` from a prim's
  already-resolved params.
- `Linkpoint/MacWaterPrimRenderer.swift` — the per-sync
  feed seam `macWaterPrimRefractionPlan(entry:eyeBelowWater:)`
  (nil unless the entry's plan is `.water`; the caller
  supplies the eye side from the camera-vs-level test,
  the same test as `MacWaterPrimRender.isEyeInsideVolume`);
  the header records the cycle-112 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says R/D/P/a/b are
  RESOLVED by `MacWaterRefractionContract` into the
  refraction plan the screen-sample pass will consume
  (contract-only — water.mat has no consumer for them
  yet, no screen sample on macOS either); the old
  "R/D/P pass through as-is" line is gone (D112-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...115`, next after cycle 111's
  `...114`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-112 section
  (decisions D112-1–D112-5, divergences D-112-1–D-112-3,
  findings F112-1–F112-9, base follow-up BF-112-1;
  O87-1 updated in place).
- `docs/MIRROR-CYCLE-112.md` (the record).

## What was NOT mirrored (honest scope)

- No base work: R/D/P belongs in linkpoint-base
  commonMain with the rest of the water-prims core when
  it lands there (BF-112-1 recorded only; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).
- No screen-sample pass, no render-target path: the
  trunk has none and macOS has none — the resolver is
  the contract the pass will implement, never faked as
  a live refraction (D-112-1, O87-1).
- No `.mat` / `.filamat` change: water.mat and
  underwater.mat have no R/D/P/a/b consumer on either
  side (D-112-2). The surface half of this cycle is the
  absence of a change, recorded explicitly.
- No region-water rule for R/D/P: the trunk sets
  nothing at region creation, so macOS records the
  non-pin explicitly rather than inventing one (D112-2).
- No live caller resolves a plan yet (O87-1, O94.4):
  no world view feeding supplies, no reconcile calling
  `macWaterPrimRefractionPlan` with a real eye side —
  the contract + seam are the spec both must satisfy
  when they land.
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live refraction leg on screen
  yet.

## Decisions (cycle 112)

- D112-1: R/D/P gets its own contract file, following
  the cycle-109 C / cycle-111 V pattern (one contract
  per key, pure Swift, no Filament/Metal/AppKit) — the
  resolver and the per-sync feed shape live in
  `MacWaterRefractionContract`, the seam in
  `macWaterPrimRefractionPlan`.
- D112-2: no region-water rule for R/D/P — the trunk
  sets nothing at region creation, so macOS records
  the non-pin explicitly (`screenSamplePassExists =
  false`, `surfaceConsumesRefraction = false`,
  `underwaterConsumesRefraction = false`) rather than
  inventing a creation-time set.
- D112-3: the cycle-111 "R/D/P pass through as-is" line
  in `MacWaterPrimRender.swift` is updated in place
  (R/D/P/a/b RESOLVED by `MacWaterRefractionContract`;
  contract-only) — the same doc the trunk's
  `WaterPrimRender.kt` updated in `d7fb4747`, so the
  two comments cannot drift apart. The wording is
  exact: RESOLVED, not CONSUMED — no `.mat` reads the
  plan today.
- D112-4: the trunk's `WaterPrimRefractionTest` is
  pinned as source text + transliterated in Python
  (Part AE), not run — no JVM here, and the macOS
  side has no Xcode compile either (O85-1). The
  vectors transliterate `resolve` against the Swift
  helpers; they are not a substitute for the trunk's
  run, and the trunk's own commit message labels the
  chunk unverified on screen until a device/CI run
  proves it.
- D112-5: the per-sync feed resolves from the
  ALREADY-resolved params (`MacResolvedWaterParams` —
  description over EEP, `planFor`), never re-parsing
  the description — the same shape as the V feed
  (`feedValue(p.volumetricLighting)`). The eye side is
  the caller's job (camera vs water level), because
  only the caller holds the camera; the contract takes
  it as a Bool, exactly as the trunk's `resolve` takes
  `eyeBelowWater`.

## Divergences (macOS vs trunk)

- D-112-1: no screen-sample pass on macOS — the trunk
  has none either, so this is a shared absence, not a
  divergence in behaviour: both sides hold the resolver
  + the KDoc and nothing else. When either side lands
  the pass, the other mirrors it; the plan struct is
  the shared shape.
- D-112-2: no `.mat` on macOS — the trunk's chunk also
  changes no `.mat` (no `.mat` file in `d7fb4747`),
  so there is nothing to translate; the
  `surfaceConsumesRefraction = false` /
  `underwaterConsumesRefraction = false` pins record
  the absence on both sides.
- D-112-3: macOS `channelScales` is a `[Float]`, the
  trunk's a `FloatArray` — the same three values
  (1+P, 1, 1−P) in the same order; the Swift
  `Equatable` struct carries them as an array because
  Swift has no fixed-size float array literal type.
  The vectors pin the values, not the container.

## Findings (cycle 112)

- F112-1: trunk target SHA-verified — commit
  `d7fb4747`, parent exactly `09a2beda`, tree
  `da2c1c12`, committed 2026-12-03T20:41:11Z
  (14:41:11 CST); compare `09a2beda...d7fb4747`
  exactly 1 commit ahead / 0 behind; 3 files
  +210/−2. All three blobs recomputed from the
  fetched content and matching the API-reported file
  list (`WaterPrimRefraction.kt` `a255a7eb`, 4,769 B;
  `WaterPrimRender.kt` `90851560`, 26,174 B;
  `WaterPrimRefractionTest.kt` `88f27b1e`, 4,056 B).
- F112-2: the parent blob proves the old KDoc lines —
  `parent-WaterPrimRender.kt` is blob `1a7fa384`
  (26,045 B), the same blob cycle 111 recorded, and
  carries "R/D/P pass through as-is — water.mat has no
  consumer for them yet" at :88–90. The new file
  replaces exactly those two lines with the
  resolution wording (+4/−2).
- F112-3: the trunk's resolver rules, pinned line by
  line from the fetched `WaterPrimRefraction.kt`:
  IOR 1.33, default depth 1.0 m, mode default SIMPLE,
  eta 1/1.33 in IOR mode and nil in SIMPLE, offset
  scale by eye side coerced 0–3, depth coerced
  0.1–50, dispersion coerced 0–1, channel scales
  (1+P, 1, 1−P). The Swift `resolve` is a line-for-line
  transliteration; the vectors pin every rule.
- F112-4: the R/D/P parse + passthrough predate this
  cycle — `case "R"` / `case "D"` / `case "P"` in
  `MacWaterPrim.swift` (with the spec clamps at
  parse) and `refractionMode` / `refractionDepth` /
  `dispersion` / `refractionAbove` / `refractionBelow`
  in `ResolvedWaterParams` landed in cycle 85 — so
  this cycle's Swift delta is the resolution half only
  (contract + feed seam + render-doc line). No new
  parse work was needed.
- F112-5: the trunk's 10 new test contracts, all
  transliterated in Part AE:
  `defaultsAreSimpleWithEepScales`,
  `eyeSideSwitchesScale`,
  `descriptionScalesWinOverEep`,
  `scaleClampedToSpecRange`, `iorModeCarriesEta`,
  `simpleModeExplicitHasNoEta`, `depthPassthrough`,
  `depthClampedToSpecRange`,
  `dispersionSpreadsChannels`,
  `dispersionClampedToSpecRange`. Defaults: SIMPLE,
  EEP scales, depth 1.0, P 0, eta nil, channels
  (1, 1, 1); eye side switches the scale; description
  scales win over EEP; all three ranges clamp.
- F112-6: the spec example values (a 0.04, b 0.2)
  resolve exactly as the trunk test pins them —
  above-eye 0.04, below-eye 0.2 — and the EEP
  defaults (0.0299 / 0.2) are the no-key plan.
  P = 0.5 gives channels (1.5, 1, 0.5); P = 1 gives
  (2, 1, 0); P = 2 clamps to 1.
- F112-7: no base-seed touch (U-67 in flight), no
  WORK-QUEUE claim; disk 53 GB free at cycle start —
  BELOW the 55 GB floor (source-only, no downloads;
  already reported once — do not re-report).
- F112-8: the FIXED vectors file still cannot run
  end-to-end in this environment (F111-8 stands): its
  Parts A–D and I read trunk refs from
  `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part AE was verified
  standalone — the exact Part AE code, run through a
  throwaway harness that supplies the file's own
  shared helpers — see the record doc for counts.
- F112-9: the stranded cycle-88 record commit `c40ef47`
  (branch `stranded-c88-record`) is untouched; s287
  honoured (PR #6 never fetched).

## Base follow-ups (cycle 112, not landed)

- BF-112-1: R/D/P belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (the resolver + the per-sync plan feed; the
  trunk's `WaterPrimRefraction` is the shape to port;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).

## Open items

- O87-1: Filament world-view wiring — the screen-sample
  pass is the pending home: implement
  `MacWaterPrimRendererBackend` (entities, footprint
  buffers, water material instance, texture cache +
  normal-map gate + the environment-map bind, plus the
  per-prim underwater instance), drive
  `MacWaterPrimRenderer.sync` on the object-sync
  cadence, and call `macWaterPrimRefractionPlan`
  every sync beside the underwater params, applying
  the plan to the sampled scene behind the water
  (offset by the wave normal, per-channel scales
  (1+P, 1, 1−P), IOR bend when mode is IOR).
- O94.4: no live caller feeds a real R/D/P key yet —
  no world view feeding supplies, no reconcile calling
  the plan feed with a real eye side.
- O85-1 (first Xcode build) and O85-3–O85-5 still
  stand, unchanged.

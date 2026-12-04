# Mirror cycle 118 — macOS — Screen-space refraction consumption (water.mat samples the RefractionPass texture)

Cycle 118, 2026-12-03 ~19:35 CST. Target: Android `11b5e5d2`
— "feat(water): screen-space refraction — water.mat
samples the RefractionPass texture (R/D/P)" (parent
`9ec76b87`, tree `1d34a3b9`, committed
2026-12-04T00:52:51Z = 18:52:51 CST; 9 files +422/−23),
read in full from the GitHub API by the macOS leg itself
— never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c118-ref-android/`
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
`88f27b1e` (4,056 B) — also SHA-verified; none carries
a `bindRefractionMap` / `uRefractionMap` /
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
0-until-first-bind guard. This chunk IS the cycle-117
record's named next chunk (O117.1). It does NOT touch
base-seed (U-67 in flight there; Session 2 flag stands)
and makes NO WORK-QUEUE claim — no base work (trunk
`core/`, not base commonMain).

Starting head: local mac-seed HEAD `600c34d` (tree
`37e9ea0a` == remote head `e18f4b3e`'s tree — the local
chain recreates the remote chain's content).

## What landed

- `Linkpoint/MacWaterRefractionContract.swift` —
  eye-side-aware eta (`eyeBelowWater ? ior : 1 / ior`
  for IOR, nil for SIMPLE) + the scope note now records
  the screen sample existing on the trunk + the macOS
  seam consuming the plan + the
  `screenSamplePassExists` / `surfaceConsumesRefraction`
  flags flipped to true (the Metal material file itself
  still pending, O87-1).
- `Linkpoint/MacWaterPrimRenderer.swift` —
  `MacWaterPrimUniforms.refractionPlan` (resolved in
  `make` every sync) + `bindRefractionMap` +
  `applyRefractionMapBind` (+ the backend protocol
  method) + the create-time bind in `sync`.
- `Linkpoint/MacEnvironmentRenderer.swift` —
  `bindRefractionMap` + `refractionMapEnabled` flag +
  `applyRegionRefractionMap` / `applyRegionRefractionPlan`
  (+ the backend protocol methods) +
  `refractionPlan(eep:cameraHeight:waterHeight:)` +
  `syncRefractionPlan`.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `syncRefractionMaps(refractionTexture:regionWater:
  primRenderer:)` driving both binds beside the cubemap
  binds (no session state for the per-window texture).
- `Linkpoint/MacWaterPrimMaterialContract.swift` —
  the six `uRefraction*` uniform pins + the fragment
  recipe verbatim + `refractionFogFactor` +
  `refractionSampleOffset` pure helpers.
- `docs/WATER-REFRACTION-CONSUMPTION-MACOS.md` (new) —
  the parity spec (decisions D118-1–D118-7,
  divergences D-118-1–D-118-5, findings F118.1–F118.10,
  base follow-up BF-118-1, open items O118.1–O118.4).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-118 section.
- README — the cycle-118 sentence.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py`
  extended in place with Part AI (cycle 118) — no
  per-cycle vectors file created. Run standalone (the
  exact Part AI code, through a throwaway harness
  supplying the file's own shared helpers — the full
  file still cannot run end-to-end, F112-8): **107
  passed, 0 failed**.
- Balance: the 5 touched Swift files are
  brace/paren/bracket-balanced by the
  strip-comments-and-strings scanner (AI6).
- No Xcode compile — Apple proof pending.
- OpenSim probe: grid answering HTTP 404 on
  127.0.0.1:9000 (AI8).
- CI on the trunk target `11b5e5d2`: 4/4 check runs
  completed success (read from the check-runs API).
- Disk: 53 GB free at cycle start and end — BELOW the
  55 GB floor (source-only, no downloads; already
  reported once — do not re-report).

## Push

- Code commit sha: 4e433a46dc6e3c21cb8703d5da47c1222df03ddc
- Record commit sha: 334f3573c00c93655d8e3d946cfef8a650cc96f9

## Open items

- O118.1: possible double tone-mapping of the sample
  (trunk `.mat` comment — carried, not fixed).
- O118.2: the transparent-blend ghost at low opacity
  (trunk `.mat` comment — carried, not fixed).
- O118.3: stereo samples the last mono-pass texture
  (trunk `.mat` comment — per-eye pass is a follow-up).
- O118.4: live caller — the world view must drive
  `syncRefractionMaps` + `syncRefractionPlan` on the
  environment sync (O87-1).
- O117.2: per-eye pass for stereo preview / 360°
  capture (trunk follow-up; macOS has neither yet).
- O87-1: Filament world-view wiring (first Xcode
  build, Simulator/device login, renderer remainder).
- macOS cycle-88 record `c40ef47` still stranded
  locally, recovery conditional on Joe's go-ahead.

# Mirror cycle 95 — macOS — Killer Frost water prims (W/O consumer: Filament material consumer spec)

Cycle 95, 2026-12-03 ~03:45 CST. Target: Android `1e424b26`
(the same trunk commit as cycle 94 — "feat(app): Killer
Frost water prims — S/W/O renderer keys on prim water",
parent `84017d51`, tree `976bd7b6`, committed
2026-12-03T08:31:45Z = 02:31:45 CST; 4 files +220/−12),
read in full from the GitHub API by the macOS leg itself —
never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c95-ref-android/`
(commit JSON, `water.mat` blob `293ad0ba` (17,743 B),
`underwater.mat` blob `dabd483f` (4,380 B),
`WaterPrimWind.kt` blob `53acbf22` (4,153 B),
`WaterPrimWindTest.kt` blob `52510f2c` (4,616 B),
`WaterPrimRender.kt` blob `a1b151fe` (24,866 B),
`WaterPrimRenderer.kt` blob `f2664418` (26,296 B) — all six
blob SHAs recomputed with `git hash-object` and matching the
commit tree JSON exactly; the parent tree `993924d9` was read
the same way to prove `water.mat` unchanged in `1e424b26`).
Design source: format §3 + the trunk `water.mat`. This cycle
is the W/O CONSUMER (C94-1): the material-side contract the
future Filament water material must satisfy. It does NOT fold
in the O87-1 world-view wiring — that stays a separate chunk.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched.

## Lock

Shared Apple STATE.md last marker session 503 (gate
re-verification, verify-only, complete ~03:42 CST) — clear.
The shared Apple STATE.md was NOT edited this cycle (the iOS
leg owns it this cycle, per precedent — avoids an append
race). Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/branches/main`):
`a9560eaf3daa9ab2d6d435e8c09d309eb915af68`, tree
`bbf166bc7f16f76354fdb8fbeffa7910186c9bc0` (the cycle-94
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `08b5f959a5207b27f3dbb58853483f3a7dcb56a4`
("Mirror cycle 94: fill record commit sha"), whose tree is
`bbf166bc7f16f76354fdb8fbeffa7910186c9bc0` — identical to the
remote head tree, verified by local `git rev-parse` against
the fresh API readback. The local sha differs from the remote
sha (a recreated commit with the same tree and message); the
tree is what the gate checks, and it matches, so no sync
commit was needed and the work below is built on the synced
tree. Working tree was clean except the known untracked
`docs/MIRROR-CYCLE-*.md` files (cycle 38/40/41/49/65/68/79
— pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it.

## What landed

The macOS W/O consumer half: the Filament material consumer
contract for the S/W/O renderer keys, in pure Swift (spec in
`docs/WATER-PRIMS-MACOS.md`, cycle-95 section). Files (1 new
Swift + 1 modified Swift + pbxproj + 2 docs + README, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterPrimMaterialContract.swift` (new) — the
  pure-model consumer contract: uniform names + types
  (`uTime` float, `uWaveDir1` / `uWaveDir2` float2,
  `uNormalMap` / `uNormalMap2` sampler2d, `uWaterBlend` /
  `uUseNormalMap` float, `uNormalScaleMap` float3), the
  normal-map scroll computation (`t = uTime * 0.5`; bigWave
  `uWaveDir1 * t * 0.055`, littleA `uWaveDir2 * t * 0.13`,
  littleB `uWaveDir1 * t * 0.1`; combination
  `(wave1 + wave2 * 0.4 + wave3 * 0.6) * 0.5`; gate
  `uUseNormalMap > 0.5`; `uWaterBlend` stays 0), the
  analytic-fallback boundary
  (`analyticFallbackUsesWindKeys = false`), and the pure
  `scrollCoordinates(worldXY:timeSeconds:waveDirection1:waveDirection2:)`
  + `scrollOffset(direction:timeSeconds:coefficient:)`.
  No Filament, no Metal — no live surface touched.
- `Linkpoint/MacWaterPrimRenderer.swift` — doc-only: the
  header, the `waveDirection1/2` field comment, and the
  backend-protocol normal-map gate paragraph now cite the
  contract (trunk `water.mat` blob `293ad0ba`); no behaviour
  changed — the per-sync supply (`MacWaterPrimUniforms.make`
  resolving the wind once per sync, cycle 94) is unchanged.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...106`, next after cycle 94's `...105`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-95 section
  (decisions D95-1–D95-5, divergences D-95-1–D-95-4,
  findings F95-1–F95-8, base follow-up BF-95-1, open items
  O95-1–O95-2).
- `docs/MIRROR-CYCLE-95.md` (this file).
- `README.md` — cycle-95 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the material consumer contract belongs in
  linkpoint-base commonMain when the Filament water material
  lands there (BF-95-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No `.mat` / `.filamat` in mac-seed: the trunk's commit
  changes no shader (proven: `water.mat` unchanged in
  `1e424b26`, F95-1), and macOS has no water.mat — the
  contract exists as the uniform-name + value + scroll
  contract until the world view brings a material (O87-1),
  never faked as a live material (D95-2).
- No region-water change: the trunk's commit touches only
  the prim-water renderer (D94-4 stands).
- No O87-1 world-view wiring: no Filament entity, no world
  view, no live caller for real S/W/O keys (D-95-1, D-95-2)
  — that chunk stays separate.
- No live rendering leg: no Filament world view, no Metal
  texture, no water on screen (O87-1, O85-1).

## Base follow-ups recorded (not landed)

BF-95-1 (the material consumer contract in base commonMain
when the Filament water material lands there). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part W (cycle 95) — no per-cycle vectors file
  created. Run standalone (the exact Part W code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F95-8):
  **58 passed, 0 failed** (Part W adds 58 checks:
  trunk pins incl. the parent-tree water.mat-unchanged
  proof + the `.mat` recipe verbatim, the Python mirror of
  the scroll computation against the five consumer vectors
  + coefficient goldens, the Swift contract / seam pins,
  the pbxproj 106 claim, balance, and the OpenSim leg).
  Note: Part V's V5c ("no id ...106 claimed yet") is stale
  by design now that this cycle claims ...106 — Part W's W5c
  supersedes it (no ...107 yet).
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (W4).
- pbxproj: the new file in all four spots (id `...106`);
  Sources count == Swift files on disk (171); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `49b1d74a85a8c24d9dc1e675b0f03170f14e6763`, remote `aec3b146112ea2520a1aed44cdd9f5a577995ac0`, tree
  `20cd6457b1ab38d72458833af73fc2770274bb1c` (parent = local HEAD `08b5f959`, whose tree
  `bbf166bc` == remote head tree; remote head `a9560eaf`
  re-read fresh immediately before pushing; remote commit read
  back after the PATCH: parent `a9560eaf`, tree `20cd6457`,
  5 files +437/−3).
- Record: local `a083bb233388fd65770c92c192a62a7f07ab540f`, remote `c5b9df0602e0b502856bcc8c0bbbbb0371fa865f`,
  tree `6c710d6cc4876dc80d450e3fa8b1cc1971cf2067` (parent = code `aec3b146`;
  remote head re-read fresh immediately before pushing; remote
  commit read back after the PATCH: parent `aec3b146`,
  tree `6c710d6c`, 1 file).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the
  environment-map bind + the per-prim underwater instance
  + the S/W/O uniforms `uTime` / `uWaveDir1` / `uWaveDir2`
  on the water material instance, pushed every sync, and
  the cycle-95 scroll contract — `uWaveDir * t * coeff`
  with `t = uTime * 0.5` (0.055 / 0.13 / 0.1) — applied by
  the material when it samples the bound normal map),
  `MacReflectionsManagerBackend` (R11F_G11F_B10F cubemap
  texture build + per-face upload, cubemap/flat skybox build,
  scene-skybox install) + `MacRegionWaterEnvironmentBackend`,
  drive `MacWaterPrimRenderer.sync` on the object-sync cadence,
  drive the environment sync on the ~1/s cadence (manager
  `update` from the resolved sky sample, then the adapter's
  `syncEnvironmentMaps` — teardown-null AND rebuild, region
  first then prim — then `destroyRetired`), apply
  `hiddenLocalIds` through the INVISIBLE_APPEARANCE path (with
  the `pbrFp` re-apply sentinel), and own the avatar/sculpt/
  attachment guards + linkset transform resolution.
- **O95-1 — Filament water material landing.** The future
  `water.mat` (or its `.filamat`) on macOS must satisfy
  `MacWaterPrimMaterialContract` verbatim (uniform names +
  types, the three scroll coefficients, `t = uTime * 0.5`,
  the `uUseNormalMap > 0.5` gate, `uWaterBlend` 0, and the
  analytic-fallback boundary).
- **O95-2 — `uNormalScaleMap` packing.** The exact packing
  of the description's wavelet normal scale onto the
  `.mat`'s float3 `uNormalScaleMap` is the backend's
  decision when the material lands.
- **O87.2 — CLOSED.** All four trunk follow-ups are done on
  both sides (walls 88, displacers 89, cubemap bind 91,
  underwater 92); the cubemap source (93) is the source half
  of the cycle-91 bind, also done on both sides now; the
  S/W/O keys (94) are the renderer-keys half, also done on
  both sides now; the W/O consumer (95) is the material
  contract half, also done on both sides now (spec-side).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

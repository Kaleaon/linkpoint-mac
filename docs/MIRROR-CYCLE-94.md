# Mirror cycle 94 — macOS — Killer Frost water prims (S/W/O renderer keys)

Cycle 94, 2026-12-03 ~03:10 CST. Target: Android `1e424b26`
("feat(app): Killer Frost water prims — S/W/O renderer keys
on prim water", parent `84017d51`, tree `976bd7b6`,
committed 2026-12-03T08:31:45Z = 02:31:45 CST; 4 files
+220/−12), read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c94-ref-android/`
(commit + compare JSONs, `WaterPrimWind.kt` blob `53acbf22`
(4,153 B), `WaterPrimWindTest.kt` blob `52510f2c` (4,616 B),
`WaterPrimRender.kt` blob `a1b151fe` (24,866 B),
`WaterPrimRenderer.kt` blob `f2664418` (26,296 B) — all four
blob SHAs recomputed with `git hash-object` and matching the
commit tree JSON exactly; the two modified files were diffed
against their `84017d51` parents, fetched the same way).
Design source: format §3. RESTRICTION (s287): PR #6's merge
`9d206282` was NOT fetched, checked out, read, or mirrored in
any form; the XR push is untouched.

COUNT CORRECTION (F94-2): the trunk commit message says
"WaterPrimWindTest 11/11", but the file at `1e424b26`
carries exactly 10 `@Test` methods (counted from the
SHA-verified blob, not the message) — the message overcounts
by one. Part V transliterates all 10 `@Test` contracts that
exist; no eleventh test was invented or assumed.

## Lock

Shared Apple STATE.md last marker session 501 (verify-only,
~02:50–03:00 CST) — clear. The shared Apple STATE.md was NOT
edited this cycle (the iOS leg owns it this cycle, per
precedent — avoids an append race). Remote mac head re-read
fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/branches/main`):
`1d6cdbb40ee3d91f83d243b83ecbb405b01c18e4`, tree
`7807aa9bbe83c9e4aed3b587c757ed1424da8f10` (the cycle-93
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `518e920dbccb9ed0f167b2256fe86cd5e41af36d`
("Mirror cycle 93: fill record commit sha"), whose tree is
`7807aa9bbe83c9e4aed3b587c757ed1424da8f10` — identical to the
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

The macOS shell-side S/W/O renderer-keys half, mirroring
trunk `1e424b26` in pure Swift behind backend protocols
(spec in `docs/WATER-PRIMS-MACOS.md`, cycle-94 section).
Files (1 new + 2 modified Swift + pbxproj + 2 docs + README,
all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterPrimWind.swift` (new) — the pure
  resolver, a verbatim port of the trunk's `:core`
  `WaterPrimWind.kt`: `MacWaterPrimWind` (`resolve` — W
  clamped 0.1–50, O in degrees, S clamped 0–4, nil =
  default; `scaledTime`; the private `windDirection`
  chain: prim-local → world via the prim yaw, then rotated
  by the wind angle, then scaled by the wind speed; only
  x/y survive) + `Resolved` (`largeDirection` /
  `smallDirection` as `SIMD2<Float>`, `timeScale`).
  Missing keys reproduce today's values exactly.
- `Linkpoint/MacWaterPrimRenderer.swift` — the per-sync
  application (trunk `WaterPrimRenderer.updateUniforms`):
  `MacWaterPrimUniforms.make` resolves the wind once per
  sync and sets `timeSeconds` to the S-scaled time and
  `waveDirection1/2` to the resolved directions, replacing
  the yaw-only rotation; field + header comments record
  the landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` comment now says S/W/O are consumed
  via `MacWaterPrimWind` (trunk `WaterPrimRender.kt`'s +5/−3
  half); R/D/P/T/C/V/Y still pass through as-is.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...105`, next after cycle 93's `...104`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-94 section
  (decisions D94-1–D94-5, divergences D-94-1–D-94-4,
  findings F94-1–F94-8, base follow-up BF-94-1).
- `docs/MIRROR-CYCLE-94.md` (this file).
- `README.md` — cycle-94 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the `WaterPrimWind` resolver belongs in
  linkpoint-base commonMain (BF-94-1 recorded only;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE claim).
- No `.mat` / `.filamat` in mac-seed: the trunk's commit
  changes no shader, and macOS has no water.mat — the
  uTime/uWaveDir contract exists as the uniform-name +
  value contract until the world view brings a material
  (O87-1), never faked as a live material (D94-3).
- No region-water change: the trunk's commit touches only
  the prim-water renderer (D94-4).
- No live rendering leg: no Filament world view, no Metal
  texture, no water on screen (O87-1, O85-1).

## Base follow-ups recorded (not landed)

BF-94-1 (the `WaterPrimWind` resolver in base commonMain
with the rest of the water-prims core). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part V (cycle 94) — no per-cycle vectors file
  created. Run standalone (the exact Part V code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F94-8):
  **79 passed, 0 failed** (Part V adds 79 checks:
  trunk pins for all 4 blobs + the two parent blobs, the
  Python mirror of `MacWaterPrimWind` against all 10
  `WaterPrimWindTest` contracts + the reversed-chain
  order pin, the Swift pins, the pbxproj 105 claim,
  balance, and the OpenSim leg).
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (V4).
- pbxproj: the new file in all four spots (id `...105`);
  Sources count == Swift files on disk (170); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `2bbf88cbedbd32b3e1afbe64a5edb8e5fb3d5ad6`, remote `4139c011b8c30792c9fdfeb0fd9393a80b93a60a`, tree
  `3c7c6ff1d3fe9f51ba8c28d8dba254e49cfc8814` (parent = local HEAD `518e920d`, whose tree
  `7807aa9b` == remote head tree; remote head `1d6cdbb4`
  re-read fresh immediately before pushing; remote commit read
  back after the PATCH: parent `1d6cdbb4`, tree `3c7c6ff1`,
  6 files +341/−15).
- Record: local `39bc4ebaaf16448e0fd025498375f109fde93ece`, remote `c5277b0c1ddb7f62ae90dfa17a6114b9d460033d`,
  tree `5c5c41178afb79a3fe47c7b44f7b9b2593725b18` (parent = code `4139c011`; remote head re-read fresh immediately before
  pushing; remote commit read back after the PATCH: parent `4139c011`,
  tree `5c5c4117`, 1 file).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the
  environment-map bind + the per-prim underwater instance
  + the S/W/O uniforms `uTime` / `uWaveDir1` / `uWaveDir2`
  on the water material instance, pushed every sync),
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
- **O87.2 — CLOSED.** All four trunk follow-ups are done on
  both sides (walls 88, displacers 89, cubemap bind 91,
  underwater 92); the cubemap source (93) is the source half
  of the cycle-91 bind, also done on both sides now; the
  S/W/O keys (94) are the renderer-keys half, also done on
  both sides now.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

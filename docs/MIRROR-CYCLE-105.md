# Mirror cycle 105 — macOS — Killer Frost water prims (Y dynamic waves: the wave-time gate)

Cycle 105, 2026-12-03 ~10:06 CST. Target: Android `e32ae6d3`
— "feat(app): Killer Frost water prims — Y dynamic waves
freeze the wave field" (parent `3b0b7c70`, tree
`7984769a`, committed 2026-12-03T15:22:38Z = 09:22:38 CST;
7 files +167/−10), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs
in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c105-ref-android/`
(commit JSON, `water.mat` blob `781e1434` (21,397 B),
`EnvironmentRenderer.kt` blob `cff4f24a` (45,733 B),
`WaterPrimRenderer.kt` blob `275644ab` (27,386 B),
`WaterPrimRender.kt` blob `34a5df4e` (25,769 B),
`WaterDynamicWavesMaterialTest.kt` blob `7ef32320`
(5,558 B), `WaterNormalMapTest.kt` blob `d717c4a3`
(6,032 B), plus the parent `water.mat` blob `8f354694`
(19,686 B, the cycle-96 blob) proving the old lines —
blob SHAs recomputed with `git hash-object` and matching
the API-reported file list; the commit was re-read a second
time through the coordinator's copy in the same ref dir and
agrees on sha / parent / tree / files / stats).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched. This cycle is the Y GATE PORT: the description's
Y key freezes the wave field — the wave time in BOTH
water.mat paths is gated by `uDynamicWaves`, so Y = 0 holds
a static snapshot of the wave pattern while the displacer
wake keeps animating (it reads raw uTime). It does NOT fold
in the O87-1 world-view wiring — that stays a separate chunk.

## Lock

Shared Apple STATE.md last marker session 521 (gate
re-verification, verify-only, complete ~10:02 CST) — the
lock does not apply; this cycle proceeds and does NOT edit
the shared Apple STATE.md (the iOS leg owns it this cycle,
per precedent — avoids an append race). Remote mac head
re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`ae35c4dc`, tree `0c6176dd` (the cycle-104 follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `eb8fe0c` ("Mirror cycle 104: fill
record commit sha"), whose tree is
`0c6176dd` — identical to the remote head tree, verified by
local `git rev-parse` against the fresh API readback.
Working tree was clean except the known untracked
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

The macOS Y dynamic-waves gate port: the Filament
material-side consumer contract for `uDynamicWaves` in pure
Swift (spec in `docs/WATER-PRIMS-MACOS.md`, cycle-105
section). Files (1 new Swift + 3 modified Swift +
pbxproj + 2 docs + README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterDynamicWavesContract.swift` (new) —
  the consumer contract: the uniform declaration
  (`{ type : float, name : uDynamicWaves, default : 1.0 }`),
  the normal-mapped wave-time gate
  (`t = uTime * 0.5 * uDynamicWaves`), the analytic phase
  gate (`arg = ... + uTime * uDynamicWaves * phase[i]`),
  the wake exclusion (call sites pass raw uTime), the
  region-water pin (instance sets 1 explicitly at
  creation), the underwater/walls exclusions, the Y = 1
  identity, and the pure helpers (`gatedWaveTime`,
  `gatedPhase`, `feedValue`).
- `Linkpoint/MacWaterPrimRenderer.swift` —
  `MacWaterPrimUniforms` gains `dynamicWaves: Float`, fed
  per sync in `make` as
  `p.dynamicWaves == false ? 0 : 1` (the macOS shape of
  the trunk's `if (p.dynamicWaves == false) 0f else 1f`);
  the backend protocol's `applyWaterPrimUniforms` doc now
  says `uniforms.dynamicWaves` goes onto `uDynamicWaves`
  every sync; the header records the cycle-105 landing.
- `Linkpoint/MacWaterPrimMaterialContract.swift` — the
  cycle-95 scroll computation now carries the gate: the
  doc says `t = uTime * 0.5 * uDynamicWaves`, and
  `scrollOffset` / `scrollCoordinates` take
  `dynamicWaves: Float = 1` (default 1 = today's scroll).
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  region-water creation-time rule: the backend sets
  `uDynamicWaves` to 1 explicitly when it creates the
  region water instance
  (`MacWaterDynamicWavesContract.regionWaterDynamicWaves`).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...110`, next after cycle 104's `...109`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-105 section
  (decisions D105-1–D105-5, divergences D-105-1–D-105-4,
  findings F105-1–F105-10, base follow-up BF-105-1;
  O95-1 updated to carry the gate).
- `docs/MIRROR-CYCLE-105.md` (this file).
- `README.md` — cycle-105 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the Y gate belongs in linkpoint-base
  commonMain with the rest of the water-prims core when it
  lands there (BF-105-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No `water.mat` / `.filamat` on macOS: the gate exists as
  the contract + the per-sync uniform feed, never faked as
  a live material (D-105-1, O87-1).
- No region-water creation site in Swift: the region pin is
  a backend creation-time rule (D105-2) — macOS has no
  region-water material-instance creation seam in Swift yet.
- No live caller drives the gate yet (O87-1, O94.4): no
  world view feeding supplies, no reconcile calling `sync`
  with a real Y key — the contract + seam are the spec both
  must satisfy when they land.
- No live rendering leg: no Filament world view, no Metal
  texture, no water on screen (O87-1, O85-1).
- No O87-1 world-view wiring: no Filament entity, no world
  view — that chunk stays separate.

## Base follow-ups recorded (not landed)

BF-105-1 (the Y gate in base commonMain with the rest of
the water-prims core when it lands there — the
material-side gate + the per-sync feed; the trunk's
`ResolvedWaterParams.dynamicWaves` passthrough is the
shape to port). Full text in `docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AA (cycle 105) — no per-cycle vectors file
  created. Run standalone (the exact Part AA code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F105-9):
  **65 passed, 0 failed** (Part AA adds 65 checks: trunk pins
  incl. the commit JSON + the six blob SHAs + the parent
  blob proving the old lines + the gate lines verbatim +
  the five new test names, the Python mirror of the gated
  wave time + the gated analytic phase + the wake exclusion
  against the five new trunk test contracts, the Swift
  contract / seam pins, the pbxproj 110 claim, balance, and
  the OpenSim leg). Note: Part Z's Z5c ("no id ...110
  claimed yet") is stale by design now that this cycle
  claims ...110 — Part AA's AA5c supersedes it (no ...111
  yet).
- Balance: the 4 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (AA4).
- pbxproj: the new file in all four spots (id `...110`);
  Sources count == Swift files on disk (175); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `ca3ead205f8fa2dc0ba7d0f5e0b740b79c17160e`, remote `8298e2c7752562cdec972137fd236cb053eed5d8`, tree
  `b76df23d0efd0509f278a55bd29135d2c9e6c7b3` (parent = local HEAD `eb8fe0c`, whose tree
  `0c6176dd` == remote head tree; remote head `ae35c4dc`
  re-read fresh immediately before pushing; remote commit read
  back after the push: parent `ae35c4dc`, tree `b76df23d`,
  5 files +290/−14).
- Record: local `f68a6b03e6453947eb70483e0d6badeafd2d03c2`, remote `5c67b24535cdc580e2c3deae6ab5ba3149ebcb9c`,
  tree `ce72e1e6caa79f009a1933d6874e6c65927321f7` (parent = code `8298e2c7752562cdec972137fd236cb053eed5d8`;
  remote head re-read fresh immediately before pushing; remote commit read
  back after the push: parent `8298e2c7752562cdec972137fd236cb053eed5d8`, tree `ce72e1e6caa79f009a1933d6874e6c65927321f7`,
  3 files +413/−3).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** (Unchanged —
  see `docs/WATER-PRIMS-MACOS.md`.) The reconcile must now
  also drive the per-sync `dynamicWaves` feed on the
  object-sync cadence (the uniforms already carry it —
  `MacWaterPrimUniforms.make` feeds it every sync), and the
  region-water backend must set `uDynamicWaves` to 1 when
  it creates the region instance (the creation-time rule
  recorded in `MacEnvironmentRenderer.swift`).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

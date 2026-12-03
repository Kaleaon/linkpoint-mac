# Mirror cycle 96 — macOS — Killer Frost water prims (T turbulence consumer: Filament material consumer spec + per-sync feed)

Cycle 96, 2026-12-03 ~04:30 CST. Target: Android `20ed5243`
("feat(app): Killer Frost water prims — T turbulence on prim
water", parent `1e424b26`, tree `5f55d3f4`, committed
2026-12-03T09:45:26Z = 03:45:26 CST; 5 files +131/−7),
read in full from the GitHub API by the macOS leg itself —
never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c96-ref-android/`
(commit JSON, `water.mat` blob `8f354694` (19,686 B),
`WaterPrimRenderer.kt` blob `165842ea` (26,760 B),
`WaterPrimRender.kt` blob `4baba386` (24,945 B),
`WaterTurbulenceMaterialTest.kt` blob `a87a1325` (4,402 B,
new) — all four blob SHAs recomputed with
`git hash-object` and matching the API-reported SHAs
exactly; the parent tree `976bd7b6` was read the same way
to prove `water.mat` CHANGED, `293ad0ba` (17,743 B) →
`8f354694`). Design source: format §3 + the trunk
`water.mat`. This cycle is the T CONSUMER: the
material-side contract the future Filament water material
must satisfy, PLUS the per-sync feed through the cycle-94
seam. It does NOT fold in the O87-1 world-view wiring —
that stays a separate chunk. CI NOTE (session 314): BOTH
CI run #42 and Publish run #65 FAILED on `20ed5243` — no
v2.0.0.65; latest release still v2.0.0.64. Recorded here;
NOT diagnosed or re-landed by this cycle.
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
`736a79bd27ddd2d59a1f461e767f0dd01dd0b54a`, tree
`c7a6b5d3f1235a8c32d7286689855db462ece7be` (the cycle-95
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `08b01be25e26221dc5d79385021df130f36e1420`
("Mirror cycle 95: fill record commit sha"), whose tree is
`c7a6b5d3f1235a8c32d7286689855db462ece7be` — identical to the
remote head tree, verified by local `git rev-parse` against
the fresh API readback (`gh_commit.py` on the remote head:
parent `c5b9df06`, tree `c7a6b5d3`). The local sha differs
from the remote sha (a recreated commit with the same tree
and message); the tree is what the gate checks, and it
matches, so no sync commit was needed and the work below
is built on the synced tree. Working tree was clean except
the known untracked `docs/MIRROR-CYCLE-*.md` files (cycle
38/40/41/49/65/68/79 — pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it.

## What landed

The macOS T turbulence consumer half: the Filament material
consumer contract for the T key, plus the per-sync feed
through the cycle-94 seam, in pure Swift (spec in
`docs/WATER-PRIMS-MACOS.md`, cycle-96 section). Files (1 new
Swift + 1 modified Swift + pbxproj + 2 docs + README, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterTurbulenceContract.swift` (new) — the
  pure-model consumer contract: uniform name + type + range
  + default (`uTurbulence` float, 0-1, default 0), the
  (1 + T) boost on the 0.4/0.6 small-wave weights in the
  normal-mapped path (`wavef = (wave1 + wave2 * 0.4 * (1 + T)
  + wave3 * 0.6 * (1 + T)) * 0.5`), the (1 + T) analytic
  slope in the fallback (`slope *= 1.0 + uTurbulence`,
  before the normal is built), the T = 0 identity pin
  (today's surface exactly, both paths), the exclusions
  (region water never sets it, underwater.mat and the
  walls do not consume it; the per-layer fresnel reads raw
  layers and does not move with T), and the pure
  `boostFactor(turbulence:)` + `smallWaveWeights(turbulence:)`
  + `combinedField(wave1:wave2:wave3:turbulence:)`
  + `scaledSlope(_:turbulence:)` + `feedValue(turbulence:)`.
  No Filament, no Metal — no live surface touched.
- `Linkpoint/MacWaterPrimRenderer.swift` — the seam now
  carries T: `MacWaterPrimUniforms.turbulence: Float` (new
  field), set in `make()` as `turbulence: p.turbulence ?? 0`
  (the macOS shape of the trunk's `p.turbulence ?: 0f`),
  plus doc-only notes (header, field comment,
  backend-protocol `applyWaterPrimUniforms` paragraph)
  citing the contract (trunk `water.mat` blob `8f354694`).
  The parse already clamped T 0...1 (`MacWaterPrim.swift`,
  `case "T"`) and the params already carried it
  (`MacWaterPrimRender.swift`, `turbulence: Float?` +
  passthrough); the seam was the only missing hop.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...107`, next after cycle 95's `...106`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-96 section
  (decisions D96-1–D96-5, divergences D-96-1–D-96-4,
  findings F96-1–F96-9, base follow-up BF-96-1, open item
  O96-1).
- `docs/MIRROR-CYCLE-96.md` (this file).
- `README.md` — cycle-96 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the T consumer contract belongs in
  linkpoint-base commonMain when the Filament water material
  lands there (BF-96-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No `.mat` / `.filamat` in mac-seed: the trunk's commit
  changes the shader (proven: `water.mat` CHANGED in
  `20ed5243`, F96-1), but macOS has no water.mat — the
  contract exists as the uniform-name + value + formula
  contract until the world view brings a material (O87-1),
  never faked as a live material (D96-3). The trunk's
  `water.filamat` (binary) was not fetched or verified
  (D-96-4).
- No region-water change: the trunk's commit touches only
  the prim-water renderer + the shared `water.mat`; the
  region instance never sets `uTurbulence` (D96-5).
- No O87-1 world-view wiring: no Filament entity, no world
  view, no live caller for a real T key (D-96-2) — that
  chunk stays separate.
- No live rendering leg: no Filament world view, no Metal
  texture, no water on screen (O87-1, O85-1).
- No CI diagnosis: CI #42 + Publish #65 failed on
  `20ed5243` (F96-6) — recorded, not diagnosed.

## Base follow-ups recorded (not landed)

BF-96-1 (the T consumer contract in base commonMain when
the Filament water material lands there). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part X (cycle 96) — no per-cycle vectors file
  created. Run standalone (the exact Part X code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F96-9):
  **53 passed, 0 failed** (Part X adds 53 checks:
  trunk pins incl. the parent-tree water.mat-CHANGED
  proof + the `.mat` recipe verbatim + the 3-read count,
  the Python mirror of the (1 + T) boost against the six
  consumer vectors + goldens, the Swift contract / seam
  pins, the pbxproj 107 claim, balance, and the OpenSim
  leg). Note: Part W's W5c ("no id ...107 claimed yet") is
  stale by design now that this cycle claims ...107 — Part
  X's X5c supersedes it (no ...108 yet).
- Balance: the 2 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (X4).
- pbxproj: the new file in all four spots (id `...107`);
  Sources count == Swift files on disk (172); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `1fa91b3f8ff528918cabb902ccc13c0d2b7eda46`, remote `09ad7f92b336379a456a96c564fe15bb39e41508`, tree
  `ecd15319f770ec87ca607c977de4b2dd086efeb9` (parent = local HEAD `08b01be2`, whose tree
  `c7a6b5d3` == remote head tree; remote head `736a79bd`
  re-read fresh immediately before pushing; remote commit read
  back after the PATCH: parent `736a79bd`, tree `ecd15319`,
  3 files +260/−1). First push attempt failed on a transport
  disconnect (`RemoteDisconnected`, no response) — the ref was
  verified still at `736a79bd` before retrying; the retry
  succeeded (same trees, new remote commit sha as above).
- Record: local `50e0b7a2ee57b1d0c086aa8700ac24f3520aff71`, remote `3725918f83fec41fab6582543e5a3c7333e91c94`,
  tree `e0aaa9d436224808c84accd24ceff3ddf1bbc309` (parent = code `09ad7f92`;
  remote head re-read fresh immediately before pushing; remote
  commit read back after the PATCH: parent `09ad7f92`,
  tree `e0aaa9d4`, 3 files +449/−0).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the
  environment-map bind + the per-prim underwater instance
  + the S/W/O uniforms `uTime` / `uWaveDir1` / `uWaveDir2`
  and the cycle-96 `uTurbulence` uniform on the water
  material instance, pushed every sync, and the cycle-95
  scroll contract — `uWaveDir * t * coeff` with
  `t = uTime * 0.5` (0.055 / 0.13 / 0.1) — applied by the
  material when it samples the bound normal map, plus the
  cycle-96 (1 + T) small-wave boost and analytic slope),
  `MacReflectionsManagerBackend` (R11F_G11F_B10F cubemap
  texture build + per-face upload, cubemap/flat skybox build,
  scene-skybox install) + `MacRegionWaterEnvironmentBackend`,
  drive `MacWaterPrimRenderer.sync` on the object-sync cadence,
  drive the environment sync on the ~1/s cadence (manager
  `update` from the resolved sky sample, then the adapter's
  `syncEnvironmentMaps` — teardown-null AND rebuild, region
  first then prim — then `destroyRetired`), apply
  `hiddenLocalIds` through the INVISIBLE_APPEARANCE path (with
  the `pbrFp` re-apply sentinel, F87-4), and own the avatar/sculpt/
  attachment guards + linkset transform resolution.
- **O96-1 — Filament water material landing.** The future
  `water.mat` (or its `.filamat`) on macOS must satisfy
  `MacWaterTurbulenceContract` verbatim (uniform name +
  type + range + default, the (1 + T) small-wave boost, the
  (1 + T) analytic slope, the T = 0 identity, and the
  exclusions), alongside `MacWaterPrimMaterialContract`.
- **O95-1 / O95-2 — still open.** The future material must
  satisfy `MacWaterPrimMaterialContract` verbatim; the
  `uNormalScaleMap` packing is the backend's decision when
  the material lands.
- **O87.2 — CLOSED.** All four trunk follow-ups are done on
  both sides (walls 88, displacers 89, cubemap bind 91,
  underwater 92); the cubemap source (93) is the source half
  of the cycle-91 bind, also done on both sides now; the
  S/W/O keys (94) are the renderer-keys half, also done on
  both sides now; the W/O consumer (95) is the material
  contract half, also done on both sides now (spec-side);
  the T consumer (96) is the turbulence half, also done on
  both sides now (contract + per-sync feed, spec-side).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

# Mirror cycle 111 — macOS — Killer Frost water prims (V volumetric lighting)

Cycle 111, 2026-12-03 ~14:12 CST. Target: Android `09a2beda`
— "feat(water): V volumetric lighting — sun-direction
brightening of the underwater fog" (parent `7d63ca88`,
tree `b5f4218f`, committed 2026-12-03T19:51:15Z =
13:51:15 CST; 6 files +169/−5), read in full from the
GitHub API by the macOS leg itself — never briefed from
a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c111-ref-android/`
(commit JSON, `underwater.mat` blob `b04a2dce` (6,247 B),
`WaterPrimRender.kt` blob `1a7fa384` (26,045 B),
`WaterPrimRenderer.kt` blob `6bf64893` (29,013 B),
`WaterUnderwaterMaterialTest.kt` blob `d3a15785`
(4,745 B), `WaterVolumetricMaterialTest.kt` blob
`076d04f8` (5,995 B) — all five blob SHAs recomputed
and matching the API-reported file list; the binary
`underwater.filamat` blob `74fd4929` was NOT fetched —
disk sits below the 55 GB floor, and macOS holds no
`.filamat` anyway; the parent blobs proving the old
lines are the cycle-109 blobs already in
`c109-ref-android/` plus the local Android tree at
`7d63ca88` (`underwater.mat` `dabd483f`, 4,380 B,
`WaterUnderwaterMaterialTest.kt` `639725ce`, 4,400 B —
copied to `c111-ref-android/` as `parent-*` and
SHA-verified there).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the V
VOLUMETRIC PORT: the description's V key brightens the
underwater fog where the eye looks toward the sun. It
does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE claim.

## Lock

Shared Apple STATE.md last marker session 536 (mirror
cycle 110 iOS leg, complete ~14:05 CST) — the lock
does not apply; this cycle proceeds and does NOT edit
the shared Apple STATE.md (the iOS leg owns it this
cycle, per precedent — avoids an append race).
Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`2c38f2fa`, tree `216f511d` (the cycle-110 follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `85fde26` ("Mirror cycle 110:
fill record commit sha"), whose tree is `216f511d` —
identical to the remote head tree, verified by local
`git rev-parse` against the fresh API readback.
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

The macOS V volumetric port: the Filament material-side
consumer contract for `uLightDir` + `uVolumetric` in pure
Swift (spec in `docs/WATER-PRIMS-MACOS.md`, cycle-111
section). Files (1 new Swift + 3 modified Swift + pbxproj
+ 3 docs + README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterVolumetricContract.swift` (new) —
  the consumer contract: the uniform declarations
  (`{ type : float3, name : uLightDir }` with no default,
  `{ type : float,  name : uVolumetric, default : 0.0 }`,
  declared after `uLightColor`, last in the block),
  the volumetric term (`pow(max(dot(view, normalize
  (lightDir)), 0.0), 2.0)` — 1 looking straight at the
  sun, 0 at 90° and beyond, squared for a soft falloff),
  the fog-only modulation (`color = color * fogD +
  fogLinear * fogL * (1.0 + uVolumetric * volumetric)` —
  the refracted tint is never touched), the `V > 0.5`
  gate (the normalize only ever runs on a real sun
  direction), the region-water non-pin (never sets
  either uniform — unlike Y), the surface/walls
  exclusions, the V = 0 identity, and the pure helpers
  (`volumetricTerm`, `fogScale`, `modulatedFog`,
  `feedValue`).
- `Linkpoint/WaterUnderwater.swift` —
  `MacWaterUnderwaterParams` gains `lightDirection:
  SIMD3<Float>` + `volumetric: Float` (nine uniforms
  now, was seven); the region builder passes the live
  light direction and volumetric 0; the per-fragment
  reference applies the gated volumetric modulation
  to the fog term only, via the contract helpers.
- `Linkpoint/MacWaterPrimRenderer.swift` — the prim
  underwater builder feeds both per sync
  (`lightDirection: light.lightDirection`,
  `volumetric: feedValue(p.volumetricLighting)` — the
  macOS shape of the trunk's `if (p.volumetricLighting
  == true) 1f else 0f` beside the `uLightDir` set); the
  backend protocol doc now says both go onto the prim's
  underwater instance every sync; the header records the
  cycle-111 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says V is consumed as
  `uVolumetric`; R/D/P pass through as-is (D111-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...114`, next after cycle 110's
  `...113`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-111 section
  (decisions D111-1–D111-6, divergences D-111-1–D-111-5,
  findings F111-1–F111-9, base follow-up BF-111-1;
  O87-1 updated seven → nine uniforms in place).
- `docs/MIRROR-CYCLE-111.md` (this file).
- `README.md` — cycle-111 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: V belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (BF-111-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No `underwater.mat` / `.filamat` on macOS: the
  brightening exists as the contract + the per-sync
  underwater feed + the per-fragment Swift reference,
  never faked as a live material (D-111-1, O87-1).
- No surface feed for V: `MacWaterPrimUniforms` gains
  no V field — `water.mat` has no fog term and does
  not consume V (D111-5). The surface half of this
  cycle is the absence of a change, recorded
  explicitly.
- No region-water rule for V: the trunk sets nothing
  at region creation, so macOS records the non-pin
  explicitly rather than inventing one (D111-2).
- No live caller drives the brightening yet (O87-1,
  O94.4): no world view feeding supplies, no reconcile
  calling `sync` with a real V key — the contract +
  seam are the spec both must satisfy when they land.
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live V-volumetric leg on screen
  yet.
- No O87-1 world-view wiring: no Filament entity, no
  world view — that chunk stays separate.

## Base follow-ups recorded (not landed)

BF-111-1 (V in base commonMain with the rest of the
water-prims core when it lands there — the
material-side brightening + the per-sync feed; the
trunk's `ResolvedWaterParams.volumetricLighting`
passthrough is the shape to port). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AD (cycle 111) — no per-cycle vectors file
  created. Run standalone (the exact Part AD code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F111-8):
  **70 passed, 0 failed** (Part AD adds 70 checks: trunk pins incl. the commit JSON +
  the five blob SHAs + the parent blobs proving the old
  lines + the volumetric lines verbatim + the five new
  test names, the Python mirror of the volumetric term +
  the fog scale + the feed value against the five new
  trunk test contracts, the Swift contract / seam pins,
  the pbxproj 114 claim, balance, and the OpenSim leg).
  Note: Part AC's AC5d ("no id ...114 claimed yet") is stale
  by design now that this cycle claims ...114 — Part AD's
  AD6b supersedes it (no ...115 yet).
- Balance: the 4 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (AD5).
- pbxproj: the new file in all four spots (id `...114`);
  Sources count == Swift files on disk (179); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `e72e59e4320e125954431746edcce0b7c7840fc8`, remote `217b9d0a272948183bb7a7216d232377e6a580c2`, tree
  `ccece439ae56d1b68fea173f807ea7d367443631` (parent = local HEAD `85fde26`, whose tree
  `216f511d` == remote head tree; remote head `2c38f2fa`
  re-read fresh immediately before pushing; remote commit read
  back after the push: parent `2c38f2fa`, tree `ccece439`,
  5 files +366/−18).
- Record: this commit (docs/MIRROR-CYCLE-111.md +
  docs/WATER-PRIMS-MACOS.md + README cycle-111 sentence) —
  sha filled below after its push.
- Record commit sha: 8009765185607132eb06f9b36911e8c8ae9b15d5

## Open items

- **O87.1 — Filament world-view wiring.** (Unchanged —
  see `docs/WATER-PRIMS-MACOS.md`.) The reconcile must now
  also drive the per-sync `uLightDir` + `uVolumetric`
  feed on the prim's underwater instance on the
  object-sync cadence (the params already carry both —
  `macWaterPrimUnderwaterParams` feeds them every sync),
  and the region-water backend must NOT set either
  uniform at creation (the non-pin recorded in
  `MacWaterVolumetricContract.regionWaterSetsVolumetric`
  / `.regionWaterSetsLightDir`).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

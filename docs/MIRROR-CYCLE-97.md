# Mirror cycle 97 — macOS — Killer Frost water prims (analytic four-wave fallback port: Filament material contract)

Cycle 97, 2026-12-03 ~05:20 CST. Target: Android `20ed5243`
— the SAME trunk commit as cycle 96 ("feat(app): Killer
Frost water prims — T turbulence on prim water", parent
`1e424b26`, tree `5f55d3f4`, committed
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
exactly; the parent tree `976bd7b6` was read the same
way to prove `water.mat` CHANGED, `293ad0ba` (17,743 B)
→ `8f354694`). This cycle is the D96-3 ANALYTIC
FALLBACK PORT: the Windows bridge has NO analytic
fallback at all (cycle-96 finding D96-3), so this cycle
pins the fallback's contract on the macOS side — the
four-wave tables + the slope loop + the footprint fade +
the analytic fresnel, around the cycle-96 (1 + T)
factor — for the `uUseNormalMap <= 0.5` path. It does
NOT fold in the O87-1 world-view wiring — that stays a
separate chunk.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched.

## Lock

Shared Apple STATE.md last marker session 503 (gate
re-verification, verify-only, complete ~03:42 CST) — clear.
The shared Apple STATE.md was NOT edited this cycle (the iOS
leg owns it this cycle, per precedent — avoids an append
race). Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`18b2c75d3685de1ce1792e8d6552faa88e4b4c94`, tree
`58ffb3b24b472f4c4fcd261469485811b96772cb` (the cycle-96
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `a2d6c1542fcbedc5fbc50ad770012d5c874ed5eb`
("Mirror cycle 96: fill record commit sha"), whose tree is
`58ffb3b24b472f4c4fcd261469485811b96772cb` — identical to the
remote head tree, verified by local `git rev-parse` against
the fresh API readback (the remote commit JSON: parent
`3725918f`, tree `58ffb3b2`). The local sha differs from
the remote sha (a recreated commit with the same tree and
message); the tree is what the gate checks, and it matches,
so no sync commit was needed and the work below is built on
the synced tree. Working tree was clean except the known
untracked `docs/MIRROR-CYCLE-*.md` files (cycle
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

The macOS analytic four-wave fallback port: the Filament
material contract for the `uUseNormalMap <= 0.5` path, in
pure Swift (spec in `docs/WATER-PRIMS-MACOS.md`, cycle-97
section). Files (1 new Swift + 1 modified Swift + pbxproj +
2 docs + README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterAnalyticFallbackContract.swift` (new) —
  the pure-model fallback contract: uniform names + types
  (`uFrequency` / `uPhase` / `uAmplitude` / `uDirection01` /
  `uDirection23` float4, `uTime` / `uPixelAngle` /
  `uNormalScale` / `uFresnelScale` / `uFresnelOffset`
  float), the wave tables (the same constants
  `MacWaterPrimUniforms` already carries — the vectors
  check the two copies are equal), the footprint formula
  (`distanceToCamera * uPixelAngle / max(viewDir.z, 0.1)`),
  the per-wave fade (`clamp(1 - footprint * frequency /
  3.14159, 0, 1)`), the slope loop (`arg =
  dot(direction, vWorld.xy) * frequency + uTime * phase`,
  `slope += direction * amplitude * frequency * cos(arg)
  * weight`), the (1 + T) factor (via the cycle-96
  `MacWaterTurbulenceContract.scaledSlope`, not
  re-spelled), the surface normal
  (`normalize(vec3(-slope * uNormalScale, 1.0))`,
  `normalIbl = normal`), the analytic fresnel (`cosV`,
  `f1`, `reflectance = clamp(f1 * f1 * 4, 0, 1)`,
  `radianceScale = 1.0`), and the wake exclusion
  (`applyWakeSlope`, after both branches, NEVER scaled
  by T). Pure functions + constants — no Filament, no
  Metal, no live surface touched.
- `Linkpoint/MacWaterPrimRenderer.swift` — doc-only notes
  (header paragraph + wave-table comment) citing the new
  contract (trunk `water.mat` blob `8f354694`); no
  behaviour change — the uniforms already carried the
  tables since cycle 87.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...108`, next after cycle 96's `...107`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-97 section
  (decisions D97-1–D97-5, divergences D-97-1–D-97-4,
  findings F97-1–F97-8, base follow-up BF-97-1, open item
  O97-1).
- `docs/MIRROR-CYCLE-97.md` (this file).
- `README.md` — cycle-97 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the fallback contract belongs in
  linkpoint-base commonMain when the Filament water material
  lands there (BF-97-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No `.mat` / `.filamat` in mac-seed: the trunk's commit
  changes the shader (proven in cycle 96: `water.mat`
  CHANGED in `20ed5243`, F96-1), but macOS has no water.mat
  — the contract exists as the uniform-name + value +
  formula contract until the world view brings a material
  (O87-1), never faked as a live material (D97-5). The
  trunk's `water.filamat` (binary) was not fetched or
  verified (D-97-4).
- No region-water change: the trunk's commit touches only
  the prim-water renderer + the shared `water.mat`; the
  fallback tables are the same constants the region water
  already sets (F97-2), so the region instance needs no
  new call.
- No O87-1 world-view wiring: no Filament entity, no world
  view, no live caller for a real fallback path (D-97-2) —
  that chunk stays separate.
- No live rendering leg: no Filament world view, no Metal
  texture, no water on screen (O87-1, O85-1).

## Base follow-ups recorded (not landed)

BF-97-1 (the analytic fallback contract in base commonMain
when the Filament water material lands there). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part Y (cycle 97) — no per-cycle vectors file
  created. Run standalone (the exact Part Y code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F97-7):
  **59 passed, 0 failed** (Part Y adds 59 checks: trunk pins incl. the
  fallback-branch verbatim lines + the wave-table
  setParameter lines + the wake ordering, the Python
  mirror of the footprint fade + slope loop + analytic
  fresnel + wake exclusion against the fallback vectors
  + goldens, the Swift contract / renderer pins, the
  pbxproj 108 claim, balance, and the OpenSim leg).
  Note: Part X's X5c ("no id ...108 claimed yet") is
  stale by design now that this cycle claims ...108 — Part
  Y's Y5c supersedes it (no ...109 yet).
- Balance: the 2 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (Y4).
- pbxproj: the new file in all four spots (id `...108`);
  Sources count == Swift files on disk (173); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `ed95e8f53c1d3aa00249fd5cca964db8ebe2cfcf`, remote `f06327e0249c9e14016ff09b452ebea989291316`, tree
  `9227659807afaede2fbacea3cc3aee3b1295949b` (parent = local HEAD `a2d6c15`, whose tree
  `58ffb3b2` == remote head tree; remote head `18b2c75d`
  re-read fresh immediately before pushing; remote commit read
  back after the push: parent `18b2c75d`, tree `92276598`,
  3 files +338/−1).
- Record: local `887a4459df69e8c5bde51320adc8d56e62cf4f8f`, remote `bf9f29a4515dd98ec498b745d1c9960098da9560`,
  tree `8c5b00f68f5e1932c10f797e1ff09cda23d35ad7` (parent = code `f06327e0`;
  remote head re-read fresh immediately before pushing; first
  push attempt failed on a transport disconnect
  (`RemoteDisconnected`, no response) — the ref was verified
  still at `f06327e0` before retrying; the retry succeeded;
  remote commit read back after the push: parent `f06327e0`,
  tree `8c5b00f6`, 3 files +461/−0).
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
  cycle-96 (1 + T) small-wave boost and analytic slope,
  plus the cycle-97 fallback tables `uFrequency` /
  `uPhase` / `uAmplitude` / `uDirection01` /
  `uDirection23` bound once at creation and the
  `uPixelAngle` / `uNormalScale` / `uFresnelScale` /
  `uFresnelOffset` uniforms applied per sync),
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
- **O97-1 — Filament water material landing.** The future
  `water.mat` (or its `.filamat`) on macOS must satisfy
  `MacWaterAnalyticFallbackContract` verbatim (uniform
  names + types, the wave tables, the footprint fade,
  the slope loop, the (1 + T) factor, the analytic
  fresnel, and the wake exclusion), alongside
  `MacWaterPrimMaterialContract` and
  `MacWaterTurbulenceContract`.
- **O96-1 / O95-1 / O95-2 — still open.** The future material
  must satisfy `MacWaterTurbulenceContract` and
  `MacWaterPrimMaterialContract` verbatim; the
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
  both sides now (contract + per-sync feed, spec-side);
  the analytic fallback port (97) is the fallback half,
  also done on both sides now (contract, spec-side).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

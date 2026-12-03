# Mirror cycle 92 — macOS — Killer Frost water prims (underwater variant)

Cycle 92, 2026-12-03 ~01:40 CST. Target: Android `84017d51`
("feat(app): Killer Frost water prims — underwater variant
when the eye drops below a prim's level", parent `0985e441`,
tree `993924d9`, committed 2026-12-03T07:34:27Z = 01:34:27
CST; 4 files +189/−20; new tests 6/6, `WaterPrimRenderTest`
now 35/35), read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c92-ref-android-mac/`
(commit + compare JSONs, `WaterPrimRender.kt` blob
`be15f30e`, `WaterPrimRenderer.kt` blob `1b8a4ec1`,
`WorldRenderer.kt` blob `8691321d`,
`WaterPrimRenderTest.kt` blob `ffb0a184` — all four blob SHAs
recomputed with `git hash-object` and matching the commit
JSON exactly; the compare JSON verifies ahead 1 / behind 0,
merge base `0985e441`). Design source: format doc §4.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched.

This closes O87-2's fourth and last clause: the underwater
variant the cycle-87/88/89/91 commits left as a follow-up is
now landed on the trunk AND mirrored here. O87-2 is CLOSED
on the trunk side — all four follow-ups (walls, displacer
cuts, cubemap bind, underwater variant) are done on both
sides.

## Lock

Shared Apple STATE.md last marker session 495 COMPLETE
~00:56 CST — clear (no iOS-leg marker seen since; the
coordinator's cycle-92 run started ~01:40 CST). The shared
Apple STATE.md was NOT edited this cycle (the iOS leg owns it
this cycle, per precedent — avoids an append race). Remote
mac head re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`98834b96adfe80f10685641f1bf43874edc579ff`, tree
`07397dd0ee19b2647b5671c518149469d077838f` (the cycle-91
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `8ef86349ad5946029e0c2798ee0358d55ccb9f21`
("Mirror cycle 91: fill record commit sha"), whose tree is
`07397dd0ee19b2647b5671c518149469d077838f` — identical to the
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

The macOS shell-side underwater-variant half, mirroring
`84017d51` in pure Swift behind a backend protocol (spec in
`docs/WATER-PRIMS-MACOS.md`, cycle-92 section). Files (0 new
+ 3 modified Swift + 2 docs + README, all in
Kaleaon/linkpoint-mac only — no new file, so no pbxproj
change):

- `Linkpoint/MacWaterPrimRender.swift` — the core resolver:
  `isEyeInsideVolume(mesh:eye:waterLevel:worldPosition:
  worldRotation:scale:)` + `rayHitsTriangle` +
  `worldVertex`, a verbatim port of the trunk's new `:core`
  functions — ray parity along the fixed tilted ray
  `(1, 0.317, 0.113)` normalised (Möller–Trumbore
  crossings, odd means inside) plus below the water level;
  the eye at or above the level is never inside; a hollow
  core reads as outside, a yawed box is tested by parity
  not its AABB. Header comments updated (the "Camera
  inside" paragraph now says computed).
- `Linkpoint/MacWaterPrimRenderer.swift` — the renderer half:
  `Entry.underwater: Bool = false` (the plan-time flag) +
  `isUnderwaterEffect` (the flag, unless the description
  sets `U0`); `macWaterPrimUnderwaterParams(entry:light:
  camera:)` (the seven `underwater.mat` uniforms as the
  region water's `MacWaterUnderwaterParams`: face-0 colour,
  clarity density modified by the `u` fog modifier — always
  the underwater branch — `uFogKS`, the plan's level, the
  live camera, the raised ambient, the light colour);
  `syncUnderwater` (params ride EVERY sync, the entity
  swaps material instances only on a crossing — the region
  water's swap, per prim); the backend protocol gains
  `applyWaterPrimUnderwater(handle:params:)` +
  `setWaterPrimUnderwater(handle:underwater:)` and
  `destroyWaterPrim` now destroys BOTH material instances;
  `underwaterPrimCount` reads the shown state.
  `MacWaterPrimWallFog.make` now takes the `u`-modified fog
  density while the eye is inside (raw density above water,
  so the above-water look is identical); the finite-box
  walls keep drawing while underwater. Header's "NOT done
  here" paragraph now says done.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the
  plan-time seam: `isEyeInsideVolume(for:mesh:eye:
  worldPosition:worldRotation:scale:)` returns the flag for
  a cached `.water` plan (nil otherwise); the caller carries
  it onto the `MacWaterPrimRendererEntry`, re-evaluated on
  the object-sync cadence with the live eye.
- `docs/WATER-PRIMS-MACOS.md` — the cycle-92 section
  (decisions D92-1–D92-5, divergences D-92-1–D-92-4,
  findings F92-1–F92-7, base follow-ups BF-92-1–BF-92-2,
  open items O87-1/O87-2 updated — O87-2 CLOSED).
- `docs/MIRROR-CYCLE-92.md` (this file).
- `README.md` — cycle-92 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the resolver + swap live in the Android
  trunk core, not base commonMain (BF-92-1/BF-92-2 recorded
  only; base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).
- No `.mat` / `.filamat` in mac-seed: the underwater swap
  exists as the slot/pack contract + parity spec until the
  world view brings a material (O87-1), never faked as a
  live material (D92-5).
- The region water's underwater variant is NOT this cycle:
  the region half already exists on macOS
  (`MacWaterUnderwaterMaterials`, cycle 32); this cycle is
  the PER-PRIM half only.

## Base follow-ups recorded (not landed)

BF-92-1 (water-prims core half in base, incl.
`isEyeInsideVolume` + the per-prim underwater swap),
BF-92-2 (the `underwater.mat` surface in base, per prim).
Full text in `docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part T (cycle 92) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` →
  **83 passed, 0 failed** (Part T adds 83 checks: trunk
  pins, the Python mirror of `isEyeInsideVolume` against
  all 6 new trunk test contracts, the `U0` /
  `isUnderwaterEffect` matrix, the wall-fog density rule,
  the swap state machine, the per-prim underwater params,
  the adapter seam, the Swift pins, balance, and the
  OpenSim leg). NOTE (F92-7): the full file cannot run
  end-to-end right now — `/tmp/c80-ref` and `/tmp/c81-ref`
  (Parts A–D, I) were wiped from the tmpfs, so the file
  fails at Part A line 128 before any later part executes;
  Part T was run standalone through a throwaway harness
  (`/tmp/c92-partT-harness.py`) that supplies the file's own
  shared helpers and executes the exact Part T code — the
  83/0 above is that run. The durable fix (move the c80/c81
  refs into `hidden_files/`) belongs to the Apple loop.
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (T7).
- No pbxproj change this cycle (no new file); Sources count
  == Swift files on disk (unchanged).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `5acb1ff30eefbe1f7f336558bf7e87e68d958224`, remote
  `bf90b5b6290224393bd14f60997fa94cae75e571`, tree
  `9cbcd9f081b410716d0f5ae733c680af60f5fa6e` (parent = local
  HEAD `8ef86349`, whose tree `07397dd0` == remote head tree;
  remote head `98834b96` re-read fresh immediately before
  pushing; remote commit read back after the PATCH: parent
  `98834b96`, tree `9cbcd9f0`, 6 files).
- Record: local `779e2360db42abda0cd384303b83a1aa82b316b6`, remote
  `67094e349aa0fc183a8cab016f3591df865e90d6`, tree
  `597588396246776305891f898d9535feb61a5bcf` (parent = code
  `bf90b5b6`; remote head re-read fresh immediately before
  pushing; remote commit read back after the PATCH: parent
  `bf90b5b6`, tree `59758839`, 1 file).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the per-prim
  underwater instance: `applyWaterPrimUnderwater` +
  `setWaterPrimUnderwater` + destroying both instances),
  drive `MacWaterPrimRenderer.sync` on the object-sync
  cadence (carrying the plan-time eye-inside flag from the
  adapter's `isEyeInsideVolume(for:)` onto each entry),
  drive `bindEnvironmentMap` from the adapter's
  `currentEnvironmentMap` on the environment cadence
  (teardown-null AND rebuild, beside the region water's
  bind), apply `hiddenLocalIds` through the
  INVISIBLE_APPEARANCE path (with the `pbrFp` re-apply
  sentinel), and own the avatar/sculpt/attachment guards +
  linkset transform resolution.
- **O87.2 — CLOSED.** All four trunk follow-ups are done on
  both sides (walls 88, displacers 89, cubemap bind 91,
  underwater 92). No trunk follow-up remains in the
  water-prims stack.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

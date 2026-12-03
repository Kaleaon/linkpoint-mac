# Mirror cycle 87 — macOS — Killer Frost water prims (draw half)

Cycle 87, 2026-12-02 ~22:42 CST. Target: Android `7e523fd1`
("feat(app): Killer Frost water prims — draw surface water,
hide marked prim faces", parent `36ff94f7`, tree `49d47df3`,
committed 2026-12-03T04:05:29Z; 5 files +453/−21), read in
full from the GitHub API by the macOS leg itself — never
briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c87-ref-android/`
(commit + compare JSONs, `WaterPrimRenderer.kt` blob
`18e66eca`, `WaterPrimRender.kt` blob `d1707145`,
`WaterPrimRenderTest.kt` blob `96518a16`, patches for
`EnvironmentRenderer.kt` + `WorldRenderer.kt` — all three
blob SHAs recomputed with `git hash-object` and matching the
compare JSON exactly). Draw-half content: NEW
`WaterPrimRenderer.kt` +260 (the water draw itself);
`WorldRenderer.kt` +74 (integration — draw surface water,
hide marked prim faces); `EnvironmentRenderer.kt` +24/−16
(`setAtmosphereUniforms` lifted to shared); core
`WaterPrimRender.kt` +42/−5 (`surfaceFootprint` + the
any-sculpt gate); `WaterPrimRenderTest.kt` +53 (4 new tests).
Context: cycle 85 mirrored the render-decision half
(`0fb524a8`); this cycle mirrors only the DRAW-half DELTA
against the cycle-85 macOS pieces. Design source:
`~/workspace/user/files/water-prims-format.md` §4.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; PR #12 and PR #19
were NOT mirrored this cycle.

## Lock

Apple loop session 488 COMPLETE ~22:17 CST — clear. The
shared Apple STATE.md was NOT edited this cycle (the iOS leg
owns it this cycle). Remote mac head re-read fresh at cycle
start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`da20936c0dd32d8b10123d7d80ca8a822d2c6b64`, tree
`afd9886966aae8e6984d400730d7f38db0e02362` — identical to the
local HEAD `5729805` tree `afd98869` (same tree, same
message; the remote sha differs only because the API push
recreated the commit), so no sync commit was needed.
Re-read again fresh before pushing (see below).

## What landed

The macOS shell-side draw half, mirroring `7e523fd1` in pure
Swift behind a backend protocol (spec in
`docs/WATER-PRIMS-MACOS.md`, cycle-87 section). Files (1 new
+ 3 modified + pbxproj + 2 docs + README, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterPrimRenderer.swift` (new) — the renderer
  half: `Entry` (plan + footprint + world rotation),
  `MacWaterPrimUniforms` (the pure computation half of the
  trunk's `updateUniforms`: face-0 fog colour/density,
  fresnel, light dir/colour, raised sun/moon ambient, camera,
  time, pixel angle, `uWaterHeight` = plan level, yaw-rotated
  wave dirs, normal scale, glint roughness / probe lod /
  specular via `MacWaterGlint`, the description's normal map
  id), the analytic wave tables (verbatim), `MacWaterPrim-
  Atmosphere` (the 13 shared atmosphere uniforms, carried as
  a value type — no mac feed exists yet), the
  `MacWaterPrimRendererBackend` protocol (create / rebuild /
  apply-uniforms / destroy), and `MacWaterPrimRenderer`
  (reconcile on the object-sync cadence: skip nil-id / empty /
  >65535-vertex footprints, create-or-rebuild, uniforms every
  sync, destroy stale; `waterPrimCount`; `hiddenLocalIds`).
- `Linkpoint/MacWaterPrimRender.swift` — the core draw-half
  delta: `surfaceFootprint` + `MacWaterPrimSurfaceGeometry`
  (verbatim port: de-indexed triangle soup, world XY at
  z = 0, vertex-order fallback); the sculpt gate widens from
  type-5-only (`isMesh`) to ANY sculpt (`hasSculpt`, types
  1–5 — F85-3 CLOSED); `MacWaterPrimMeshFace` gains
  `indices: [Int] = []`; the `box()` / `cylinder()` fixtures
  triangulate their quads `[0,1,2, 0,2,3]`.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `drawnObjectIds` + `surfaceFootprint(for:mesh:...)` (the seam
  the future world view's reconcile reads).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file, id
  `…FF`; live max now FF, next claim from 100.
- `docs/WATER-PRIMS-MACOS.md` — the cycle-87 section (decisions
  D87-1–D87-5, divergences D-87-1–D-87-4, findings F87-1–F87-5,
  base follow-ups BF-87-1–BF-87-4, open items O87-1–O87-2).
- `docs/MIRROR-CYCLE-87.md` (this file).
- `README.md` — cycle-87 sentence in the Status section.

## What was NOT mirrored (honest scope)

- **Finite-box side walls are NOT in `7e523fd1`** — the commit
  message excludes them by design ("water.mat flattens z —
  they need their own material"). The brief's "finite-box side
  walls" deliverable is therefore NOT landed here, on any
  platform; it is a trunk follow-up (O87-2 / BF-87-4), not a
  macOS gap. The macOS mirror does not claim them.
- Displacer cuts, the reflections cubemap bind
  (`uUseEnvironmentMap` stays 0), and the underwater variant
  are likewise trunk follow-ups, excluded by the same design
  note — recorded, not silently dropped.
- The trunk's `setAtmosphereUniforms` lift has no macOS
  equivalent call site: the shell has no sky-sample surface
  (no `blueHorizon` anywhere in the shell) and no
  region-water material instance — the block is carried as
  `MacWaterPrimAtmosphere` data until the feed lands (BF-87-3).

## Base follow-ups recorded (not landed)

BF-87-1 (draw-half core half in base — `surfaceFootprint` +
`SurfaceGeometry` + the any-sculpt gate, with BF-85-1),
BF-87-2 (the `WaterPrimRenderer` backend surface — water
material instance + footprint buffers + the normal-map
texture feed), BF-87-3 (the base sky-sample feed for the
atmosphere block), BF-87-4 (side walls / displacer cuts /
cubemap bind / underwater — trunk follow-ups first). Full
text in `docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part O (cycle 87) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` →
  **13340 passed, 0 failed** (baseline: cycle-86 run
  13256/0; Part O adds 84 checks). Part O mirrors the 4
  new trunk tests (box footprint shape, yaw-90° footprint,
  sculpt-type-1 NotWater, mesh-type-5 NotWater) in Python
  against the trunk test contract, plus the wave-table
  constants, the uniform computation (yaw-rotated wave dirs,
  glint roughness/lod/specular, fog colour/density), the
  reconcile rules (skip empty / >65535 / nil-id, rebuild on
  geometry change, destroy stale), the adapter seam, the
  pbxproj FF wiring, balance, and the OpenSim leg.
- Balance: the 1 new + 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (O5a–c).
- pbxproj referentially validated: FF in all four spots, ids
  unique, Sources count == Swift files on disk (164).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world view
  + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do not
  re-report).

## Push

- Code commit: local `0e54cf5`, remote `56ba587e` (parent
  `da20936c` re-read fresh before pushing; tree `05541e12` ==
  local; ref PATCHed; head + tree re-verified after by
  re-reading the ref + commit: head `56ba587e`, parent
  `da20936c`, tree `05541e12`).
- Record commit (this file): local `972fd10`, remote
  `f6af2deb` (parent `56ba587e`; tree `05a61c0c` == local;
  ref PATCHed; remote head re-verified after as
  `f6af2deb`).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend`, drive
  `MacWaterPrimRenderer.sync` on the object-sync cadence,
  apply `hiddenLocalIds` through the INVISIBLE_APPEARANCE
  path (with the `pbrFp` re-apply sentinel), and own the
  avatar/sculpt/attachment guards + linkset transform
  resolution.
- **O87.2 — the four trunk follow-ups** (finite-box side
  walls with their own material, displacer cuts, reflections
  cubemap bind, underwater variant) — mirror when the trunk
  lands them.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged; O85-2 is partly closed by this cycle (see the
  parity doc).

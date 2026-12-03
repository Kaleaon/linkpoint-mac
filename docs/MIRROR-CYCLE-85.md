# Mirror cycle 85 — macOS — Killer Frost water prims (render decision)

Cycle 85, 2026-12-02 ~21:22 CST. Target: Android `0fb524a8`
("Killer Frost water prims — render-decision half", parent
`474f28cf`, tree `2e574e9c`, committed 2026-12-03T02:46:33Z;
2 files +443/−0: `WaterPrimRender.kt` +254 (blob
`25b95048834809fa9a4f62c6737adf11ead38f1a`),
`WaterPrimRenderTest.kt` +189 (blob
`95ff7ed248f7035b6221f45d1e912315211d6964`);
`WaterPrimRenderTest` 13/13). The marker/parser half
(v2.0.0.53, `d24b2cb3`: `WaterPrim.kt` +280 (blob
`8dac669a3417b14fde715f2759ba6e24cbab8c81`),
`WaterPrimTest.kt` +254 (blob
`4c5abdd19fbcda38dc0e3b1864401f28978d7130`)) was read via
the GitHub API too, since `planFor` consumes
`WaterPrimSettings` from it. `Env.DEFAULT_WATER` verified
from `Environment.kt` (`3eddda3d`, `Water` fields
`Environment.kt:60-68`, defaults `:135-144`); `PrimParams`
defaults from `Objects.kt:6-19`; `Vec3`/`Quat` from
`Math.kt:5-44`; `PrimMesh.bounds` / `MeshFace` from
`PrimVolume.kt:12-34`; `SculptKind` from `Objects.kt:21-26`.
RESTRICTION (s287): PR #6's merge `9d206282` is a FLAGGED
fetch — no PR #6 content was fetched, checked out, built,
or mirrored (vectors M6k pins the absence).

## Lock

Apple loop session 485 COMPLETE ~21:17 CST; cycle-84 iOS
leg COMPLETE ~21:11 CST; cycle-84 macOS leg LANDED
(remote `2c6d0ec8`, local HEAD `c62b5b0`, tree
`98d4a4c5` == remote tree — verified at cycle start, so no
sync commit was needed). The shared Apple STATE.md was NOT
edited this cycle (the iOS leg owns the STATE.md entry, per
prior-cycle practice).

## Remote head

Re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`2c6d0ec8841dd4016d5be4e65f7bf7e1706d8651`, tree
`98d4a4c54571ccf2a90a7472729b1283773b1078` — matches the
local HEAD `c62b5b0` (tree `98d4a4c5`). Re-read again fresh
before pushing (see below).

## What landed

The macOS shell-side render-decision piece, mirroring
`planFor` in pure Swift (spec in
`docs/WATER-PRIMS-MACOS.md`). Files (3 new + 2 modified +
pbxproj + 2 docs + README, all in Kaleaon/linkpoint-mac
only):

- `Linkpoint/MacWaterPrim.swift` (new) — marker, parser,
  colour/clarity formulas, fetch tracker; self-contained
  `MacWaterVec3` / `MacWaterQuat` / `MacWaterPrimParams`.
- `Linkpoint/MacWaterPrimRender.swift` (new) — `planFor`,
  surface faces, water level, finite-box test + world AABB,
  displacer plan, description-over-EEP resolution,
  `MacEepWater.defaultWater`.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` (new) — plan
  cache per live session + tracker feed point, `clear()` on
  disconnect.
- `Linkpoint/MacViewerSession.swift` — owns
  `waterPrimAdapter`; `logout()` + `disconnect()` call
  `clear()`.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new
  files, ids `…FC`/`…FD`/`…FE`; live max now FE, next claim
  from FF.
- `docs/WATER-PRIMS-MACOS.md` (new) — the parity spec:
  delta, macOS parameters, decisions D85-1–D85-7,
  divergences D-85-1–D-85-5, findings F85-1–F85-5, base
  follow-ups BF-85-1–BF-85-4, open items O85-1–O85-5.
- `docs/MIRROR-CYCLE-85.md` (this file).
- `README.md` — cycle-85 sentence in the Status section.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part M (cycle 85) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` →
  **13148 passed, 0 failed** (baseline: cycle-84 run 13052/0;
  Part M adds 96 checks; the four older live-max pins I9i/J7b/
  K7b/L7b were re-pinned FB → FE, the cycle-84 precedent). Part M mirrors all 13 render
  vectors + all 23 parser vectors in Python against the
  trunk test contracts.
- Balance: the 3 new + 2 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (M8a–c).
- pbxproj referentially validated: FC/FD/FE in all four
  spots each, ids unique, Sources count == Swift files on
  disk (163).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs a live marked prim +
  the renderer draw — Joe-gated, O85-2).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do not
  re-report).

## Push

- Code commit: local `be796ae`, remote `e1677bcc` (parent
  `2c6d0ec8` re-read fresh before pushing; tree `74b8a487` ==
  local; ref PATCHed; head + tree re-verified after).
- Record commit (this file): local `e21a7e3`, remote `14664371`.

## Base follow-ups recorded (not landed)

BF-85-1 (water-prim core half in base — `WaterPrim` /
`WaterPrimRender` + `ViewerSession` tracker hook +
`PrimMesh` / face-0 feed), BF-85-2 (LlMesh→PrimMesh
conversion), BF-85-3 (base EEP water feed), BF-85-4
(camera-inside / per-prim underwater path). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Divergences found (recorded, not papered over)

- D-85-1: shell carries its own `MacWaterPrimParams` /
  `MacWaterVec3` / `MacWaterQuat` value types instead of base
  types (no base surface yet).
- D-85-2: the adapter takes mesh/settings/face-0 as
  parameters; the trunk's `planFor` takes the core-owned
  `SimObject` + `PrimMesh`.
- D-85-3: `MacEepWater.defaultWater` is a pinned literal of
  `Env.DEFAULT_WATER`.
- D-85-4: tracker events are plain Swift enum cases, not a
  sealed interface.
- D-85-5: no `ViewerSession` tracker hook yet (trunk `d`
  half, `ViewerSession.kt` +61).

## Findings

- F85-1: mac-seed has TWO top-level `struct MacVec3`
  definitions (`CameraPresets.swift:64`,
  `Poser.swift:108`) — a latent duplicate-definition
  first-Xcode-build failure, pre-existing, recorded not
  fixed here. This chunk adds no third claimant.
- F85-2: `NEW-VERSION-DESIGN.md` carries no water-prims
  treatment; the format doc is the authority and matches
  the trunk files field-for-field.
- F85-3: trunk comment says "Mesh/sculpt prims are
  NotWater" but the code gates only `SculptKind.MESH`
  (sculpt type 5); sculpt-map prims (types 1–4) are planned.
  The Swift mirror follows the code.
- F85-4: trunk tests mirrored in full — 13 render + 23
  parser, none dropped.
- F85-5: disk 53 GB (below the 55 GB floor; source-only;
  already reported once — do not re-report).

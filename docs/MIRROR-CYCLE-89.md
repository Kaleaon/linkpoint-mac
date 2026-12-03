# Mirror cycle 89 — macOS — Killer Frost water prims (displacer cuts)

Cycle 89, 2026-12-02 ~23:55 CST. Target: Android `dedb0723`
("feat(app): Killer Frost water prims — displacer cuts of
region + prim water", parent `b8e4fb27`, tree `fa77115e`,
committed 2026-12-03T05:49:32Z; 9 files +415/−17), read in full
from the GitHub API by the macOS leg itself — never briefed from
a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c89-ref-android-mac/`
(commit + compare JSONs, `WaterPrimRender.kt` blob `2a993d44`,
`WaterPrimRenderTest.kt` blob `fcddbefc`,
`WaterDisplacerMaterialTest.kt` blob `d7f8b29d` (new),
`water.mat` blob `293ad0ba` — all four blob SHAs recomputed
with `git hash-object` and matching the commit JSON exactly;
the remaining four Kotlin files (`Materials.kt` blob
`4fa84b62`, `WaterPrimRenderer.kt` blob `b08fef`,
`EnvironmentRenderer.kt` blob `c58130bc`, `WorldRenderer.kt`
blob `b51281d0`) were fetched whole and SHA-verified the same
way, and the binary `water.filamat` blob `65e37e07` was
verified by recomputing its git blob SHA-1 from the blobs API
content — all nine blobs match the commit JSON exactly;
patches for `Materials.kt` / `WaterPrimRenderer.kt` /
`EnvironmentRenderer.kt` / `WorldRenderer.kt` from the compare
JSON, which verified ahead 1 / behind 0, merge base
`b8e4fb27`). The `Materials.kt` / `WorldRenderer.kt` full files
were NOT re-fetched (the compare patches carry the whole
displacer delta for those two files; the core + test + material
files were fetched whole). RESTRICTION (s287): PR #6's merge
`9d206282` was NOT fetched, checked out, read, or mirrored in
any form; PR #12 and PR #19 were NOT mirrored this cycle.

This closes O87-2's second clause: the displacer cuts the
cycle-88 commit left as a follow-up are now landed on the trunk
AND mirrored here. Context: cycle 85 mirrored the
render-decision half (`0fb524a8`); cycle 87 mirrored the draw
half (`7e523fd1`); cycle 88 mirrored the finite-box side walls
(`b8e4fb27`); this cycle mirrors only the DISPLACER-CUTS DELTA
against the cycle-88 macOS pieces. Design source:
`~/workspace/user/files/water-prims-format.md` §3 (`d`/`x`/`k`)
+ §4.

## Lock

Shared Apple STATE.md last marker session 493 COMPLETE
~23:58 CST — clear. The shared Apple STATE.md was NOT edited
this cycle (the iOS leg owns it this cycle, per precedent —
avoids an append race). Remote mac head re-read fresh at
cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/branches/main`):
`bc7eb0864cd6c3a24d3561b909606e58b9155ff6`, tree
`2f1071ed24fc3a184cfa14d978716bd771acae05` — identical to the
worktree HEAD `bc7eb08` tree `2f1071ed` (the cycle-88 CODE
landing), so no sync commit was needed. Re-read again fresh
before pushing (see below).

## Stranded record (NOT touched this cycle)

mac-seed's main checkout still holds the cycle-88 record commit
`c40ef47` (parent `8927ad6`, tree `142c8661`) as its local HEAD —
local only, its push BLOCKED by a security check (exact wording
unrecovered), recovery awaiting Joe's go-ahead (already flagged
to Joe; Android session 301's stand-down check at 23:50 CST
confirms no reply through 23:50). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT rebase onto
it: the work below was built in a clean worktree
(`~/workspace/linkpoint-repos-work/mac-c89`, detached at
`bc7eb086`) on the remote head, and `c40ef47` is left exactly
where it was. Consequence recorded honestly: the cycle-88
parity section lives ONLY in `c40ef47`, so this cycle's
`WATER-PRIMS-MACOS.md` carries the cycle-89 section directly
after the cycle-87 section — the cycle-88 section slots in
ahead of it when the record lands (F89-6).

## What landed

The macOS shell-side displacer-cut half, mirroring `dedb0723`
in pure Swift behind a backend protocol (spec in
`docs/WATER-PRIMS-MACOS.md`, cycle-89 section). Files (0 new
+ 3 modified Swift + 2 docs + README, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterPrimRender.swift` — the core
  displacer-cut delta: `maxDisplacers` = 4 (trunk
  `MAX_DISPLACERS`); `MacWaterDisplacerCutGeometry` (rect +
  zMin/zMax + cut + wakeStrength, `area` for the ordering);
  `displacerCut(object:settings:mesh:...)` (verbatim port:
  rect = world AABB XY, Z range = AABB Z, cut = the
  description's `x`, wake = the description's `k`, 0 when
  absent; nil when the mesh has no usable bounds);
  `cutsForLevel(_:waterLevel:want:max:)` (verbatim port: kind
  filter — REGION takes REGION/BOTH, PRIMS takes PRIMS/BOTH,
  BOTH/NONE as `want` match nothing — then the strict Z
  straddle `zMin < L < zMax`, largest footprint area first,
  capped at `max`). No plan change: the `.displacer` plan
  case already existed since cycle 85.
- `Linkpoint/MacWaterPrimRenderer.swift` — the renderer half:
  `MacWaterDisplacerSlots` (`count` + 4 rects + 4 wakes;
  `pack(cuts:)` is the pure half of the trunk's
  `Materials.applyDisplacers` — first `maxDisplacers` cuts in
  order, missing slots zeroed, `count` gates every slot);
  `MacWaterPrimUniforms` gains `displacerSlots` (default
  `.empty`) and `make` gains a defaulted `displacers`
  parameter (each prim water instance takes the PRIMS/BOTH
  cuts straddling its own level); `MacWaterPrimRenderer.sync`
  gains the same defaulted `displacers` parameter and passes
  it through, unconditionally every sync.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `displacerObjectIds` (cached `.displacer` plans — a cut
  source, never a hide set) + `displacerCut(for:mesh:...)`
  (the cut geometry for a cached displacer plan; settings
  rebuilt from the cached plan) + `regionDisplacers` /
  `setRegionWaterDisplacers(_:)` /
  `regionDisplacerSlots(waterLevel:)` (the trunk's
  `EnvironmentRenderer.setRegionWaterDisplacers` + the
  update-time REGION filter — the stored list is re-filtered
  against the live level every sync, never applied stale);
  `clear()` drops the stored list with the plan cache.
- `docs/WATER-PRIMS-MACOS.md` — the cycle-89 section
  (decisions D89-1–D89-5, divergences D-89-1–D-89-4,
  findings F89-1–F89-7, base follow-ups BF-89-1–BF-89-3,
  open items O87-2 narrowed to the two remaining
  follow-ups).
- `docs/MIRROR-CYCLE-89.md` (this file).
- `README.md` — cycle-89 sentence in the Status section.

## What was NOT mirrored (honest scope)

- The reflections cubemap bind (`uUseEnvironmentMap` stays 0)
  and the underwater variant are still trunk follow-ups,
  excluded by the same design note — recorded, not silently
  dropped (O87-2, now two items instead of four).
- The trunk's `water.mat` displacer block (9 uniforms,
  discard-before-normal-fetch, 1 m wake band perturbing both
  normals) has no macOS counterpart yet: mac-seed holds no
  `.mat` or `.filamat` file, so the material half is the slot
  pack + the pinned wake formula (D89-5/D-89-2) until the
  world view brings a material. The wake formula is a trunk
  choice with no spec source (F89-3) — mirrored, not
  re-decided.
- Sculpt displacers are skipped with the other sculpt prims on
  the trunk (`syncWaterPrims` continues before the plan call);
  the macOS `planFor` still plans a sculpt displacer as
  `.displacer` (the trunk's `planFor` does the same), so the
  caller must apply the skip at reconcile time (F89-5).
- No base work: the displacer-cut logic lives in the Android
  trunk core, not base commonMain (BF-89-1/BF-89-2 recorded
  only; base-seed untouched, U-67 in flight).

## Base follow-ups recorded (not landed)

BF-89-1 (displacer-cut core half in base — `displacerCut` +
`cutsForLevel` + `DisplacerCutGeometry` + `MAX_DISPLACERS`,
with BF-85-1/BF-87-1/BF-88-1), BF-89-2 (the water-material
surface in base — displacer uniforms, discard block, 1 m wake
band), BF-89-3 (BF-87-4 narrows to reflections bind +
underwater variant). Full text in `docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part Q (cycle 89) — no per-cycle vectors file
  created. Run (against the `mac-c89` worktree — see the note
  below): `python3 cycle74-macos-vectors.py` →
  **13504 passed, 0 failed** (baseline: cycle-88 run 13423/0;
  Part Q adds 81 checks). Part Q mirrors all 7 new trunk
  `WaterPrimRenderTest` vectors + all 5 new
  `WaterDisplacerMaterialTest` vectors in Python against the
  trunk test contracts, plus the slot pack (count, ordered
  rects/wakes, zeroed spares, over-cap truncation), the
  region/prims routing through the adapter seam, the
  displacer-stays-pickable invariant, the sculpt-displacer
  caller-skip pin, the pbxproj no-new-file pins, balance, and
  the OpenSim leg.
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (Q5a–c).
- pbxproj untouched by this cycle (no new Swift file):
  Sources count == Swift files on disk (164), ids unique,
  live max still FF.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).
- Vectors note: the fixed file's `MAC` still points at
  `~/workspace/linkpoint-repos-work/mac-seed`, whose HEAD is
  the stranded `c40ef47` record — so the authoritative Part Q
  run used a temp copy with `MAC` repointed at the `mac-c89`
  worktree (same file, one line changed, copy in /tmp, never
  committed). The fixed file itself is unchanged except for
  the Part Q addition.

## Push

- Code commit: local `f9b2485`, remote `af3e15e4` (parent
  `bc7eb086` re-read fresh before pushing; tree `2e7e3309`
  == local; ref PATCHed; head + tree re-verified after by
  re-reading the ref + commit: head `af3e15e4`, parent
  `bc7eb086`, tree `2e7e3309`).
- Record commit (this file + parity doc + README): local
  `LOCAL_RECORD_SHA`, remote `REMOTE_RECORD_SHA` (parent
  `CODE_REMOTE_SHA`; tree `RECORD_TREE` == local; ref PATCHed;
  remote head re-verified after).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the displacer
  slot binds `uDisplacerCount` / `uDisplacerRect0..3` /
  `uDisplacerWake0..3` on the water material instance, plus
  the 1 m wake band with the 0.15 slope at k = 10 on both
  normals), drive `MacWaterPrimRenderer.sync` on the
  object-sync cadence (now with the region's displacer list),
  apply `hiddenLocalIds` through the INVISIBLE_APPEARANCE path
  (with the `pbrFp` re-apply sentinel), and own the
  avatar/sculpt/attachment guards + linkset transform
  resolution — including the sculpt-displacer skip (F89-5).
- **O87.2 — the two remaining trunk follow-ups**
  (reflections cubemap bind, underwater variant) — mirror
  when the trunk lands them. The finite-box side walls and
  the displacer cuts are DONE on macOS as of this cycle.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged; O85-2 is now closed except for O87-1 (see the
  parity doc).

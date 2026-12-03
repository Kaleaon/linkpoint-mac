# Mirror cycle 104 — macOS — Killer Frost water prims (mesh/sculpt prim supply: LlMesh→PrimMesh)

Cycle 104, 2026-12-03 ~09:00 CST. Target: Android `3b0b7c70`
— "feat(app): Killer Frost water prims — mesh/sculpt prim
supply (LlMesh→PrimMesh)" (parent `1e778827`, tree
`53e2d24d`, committed 2026-12-03T14:15:41Z = 08:15:41 CST;
4 files +200/−34), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs
in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c104-ref-android/`
(commit JSON, `WorldRenderer.kt` blob `3ed79322`
(118,067 B), `PrimVolume.kt` blob `60d059b5` (21,214 B),
`WaterPrimRender.kt` blob `66ffb182` (25,650 B),
`WaterPrimRenderTest.kt` blob `cd79d4a9` (27,883 B) — all
four blob SHAs recomputed with `git hash-object` and
matching the API-reported file list; the commit was re-read
a second time through `gh_commit.py` and agrees on sha /
parent / tree / files / stats; the parent→trunk unified
diffs are kept beside them as `*.patch` files, content
verified equivalent to fresh `diff -u` output).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched. This cycle is the MESH/SCULPT SUPPLY PORT:
sculpt-map and mesh prims stop returning NotWater — the app
resolves the prim's asset through the cached, request-once
fetchers and hands `planFor` the triangulated mesh, so the
per-face surface test works per triangle. It does NOT fold
in the O87-1 world-view wiring — that stays a separate chunk.

## Lock

Shared Apple STATE.md last marker session 517 (gate
re-verification, verify-only, in progress ~08:50 CST) —
verify-only, no repo tree written, no push, so it does not
lock mac-seed files; this cycle proceeds and does NOT edit
the shared Apple STATE.md (the iOS leg owns it this cycle,
per precedent — avoids an append race). Remote mac head
re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`3da9b262`, tree `9a402309` (the cycle-97 follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `41abdd2` ("Mirror cycle 97: fill
record commit sha"), whose tree is
`9a40230921bedea03281f70183637fbca126cb2d` — identical to
the remote head tree, verified by local `git rev-parse`
against the fresh API readback. Working tree was clean
except the known untracked `docs/MIRROR-CYCLE-*.md` files
(cycle 38/40/41/49/65/68/79 — pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it.

## What landed

The macOS mesh/sculpt prim supply port: the LlMesh→PrimMesh
supply in pure Swift (spec in `docs/WATER-PRIMS-MACOS.md`,
cycle-104 section). Files (1 new Swift + 2 modified Swift +
pbxproj + 2 docs + README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterPrimRender.swift` — `MacWaterPrimMesh.
  triangulated()` (one face per triangle, fresh sequential
  triangle ids, out-of-range triangles dropped, degenerate
  kept, skin dropped, uvs dropped — D104-1/D-104-2);
  the cycle-87 sculpt guard GONE from `planFor` (only the
  finite-box rule stays parametric:
  `!hasSculpt && isUntorturedBox && isYawOnly`); the
  `.notWater` / `.water` docs now say triangle ids for the
  triangulated supply; `MacWaterPrimObject` gains
  `sculptAssetId` / `sculptType` (trunk `SculptInfo`).
- `Linkpoint/MacWaterPrimMeshSupply.swift` (new) — the
  supply seam: the trunk's `cpuFacesForPick` +
  `syncWaterPrims` mesh-selection branch, translated.
  Mesh prims (type 5) resolve through the cached,
  request-once `MacMeshFetcher` at the
  distance-appropriate LOD (`MacMeshLod.selectLodName`,
  radius `0.5 * scale.length()` — trunk `meshRadius`,
  verbatim); sculpt-map prims (types 1–4) resolve through
  the cached single grid face under `"assetId:type"`
  (cap 64). Both paths triangulate; nil while the asset
  downloads (plan on a later sync). The two decode steps
  are injected closures (D104-2) — the base `LlMesh`
  decode / `Sculpt.build` plugs.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `meshSupply` (nil until wired) +
  `planWithSupply(for:settings:parametricMesh:distance:)`
  (nil = plan on a later sync; caches nothing, bumps no
  version) + `clear()` dropping the supply's sculpt-face
  cache with the plan cache.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...109`, next after cycle 97's `...108`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-104 section
  (decisions D104-1–D104-6, divergences D-104-1–D-104-4,
  findings F104-1–F104-10, base follow-ups BF-104-1–
  BF-104-2, open item O104-1).
- `docs/MIRROR-CYCLE-104.md` (this file).
- `README.md` — cycle-104 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the supply belongs in linkpoint-base
  commonMain when the asset fetchers land there
  (BF-104-1 recorded only; base-seed untouched, U-67 in
  flight, NO WORK-QUEUE claim).
- No `LlMesh` decode / `SculptFetcher` on macOS: the
  supply's two providers are plugs the session cycle
  supplies when the base export / K-U69-1 lands
  (BF-104-2, D-104-1). Until then a sculpt prim plans on
  a later sync, never as parametric water.
- No live caller drives the supply yet (O87-1, O104-1):
  no world view feeding supplies, no reconcile calling
  `planWithSupply` — the supply + adapter seam are the
  spec both must satisfy when they land.
- No live rendering leg: no Filament world view, no Metal
  texture, no water on screen (O87-1, O85-1).
- No O87-1 world-view wiring: no Filament entity, no world
  view, no live caller for a real supply path (D-104-3) —
  that chunk stays separate.

## Base follow-ups recorded (not landed)

BF-104-1 (the mesh/sculpt supply in base commonMain when
the asset fetchers land there) and BF-104-2
(`MacDecodedMesh` needs faces — the base `LlMesh.Decoded`
export must carry the face list). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part Z (cycle 104) — no per-cycle vectors file
  created. Run standalone (the exact Part Z code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F104-9):
  **57 passed, 0 failed** (Part Z adds 57 checks: trunk pins
  incl. the commit JSON + the four blob SHAs + the
  triangulated / guard-drop / supply-branch verbatim lines
  + the six new test names, the Python mirror of
  `triangulated()` + the plan decision + the supply branch
  (meshRadius + all four LODs) against the six new trunk
  test contracts, the Swift supply / decision / adapter
  pins, the pbxproj 109 claim, balance, and the OpenSim
  leg). Note: Part Y's Y5c ("no id ...109 claimed yet") is
  stale by design now that this cycle claims ...109 — Part
  Z's Z5c supersedes it (no ...110 yet).
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (Z4).
- pbxproj: the new file in all four spots (id `...109`);
  Sources count == Swift files on disk (174); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `c124a0a0579135eb8977aa3b5faf86fe84740a80`, remote `0022c8db07af560a095a7cdaa09fbc78474bd54e`, tree
  `57948b8139f2144a4ca9bd8f77a51ad0f82fd7b9` (parent = local HEAD `41abdd2`, whose tree
  `9a402309` == remote head tree; remote head `3da9b262`
  re-read fresh immediately before pushing; remote commit read
  back after the push: parent `3da9b262`, tree `57948b81`,
  4 files +371/−29).
- Record: local `fbd1561438250f115fb5fe1905293b82dd4dafea`, remote `5ebfa1bb971cd753af4ff70f81a0e002fe061aaf`,
  tree `cdc35eb4691daff16c68e9cf6b21903c590495e5` (parent = code `0022c8db`;
  remote head re-read fresh immediately before pushing; remote commit read
  back after the push: parent `0022c8db`, tree `cdc35eb4`,
  3 files +461/−0).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** (Unchanged —
  see `docs/WATER-PRIMS-MACOS.md`.) The reconcile must now
  also drive `planWithSupply` on the object-sync cadence
  (re-invoking every sync so a downloading asset plans
  when it lands) and hand `displacerCut(for:mesh:...)`
  the same triangulated mesh (O104-1).
- **O104-1 — Plug the supply + drive it.** The session cycle
  plugs the base `LlMesh` decode / `Sculpt.build` into
  `MacWaterPrimMeshSupply`'s providers, wires the supply
  onto `MacWaterPrimSessionAdapter.meshSupply`, and drives
  `planWithSupply` from the world view's reconcile on the
  object-sync cadence; the displacer path hands
  `displacerCut(for:mesh:...)` the same triangulated mesh.
  Until then sculpt prims plan on a later sync, never as
  parametric water.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

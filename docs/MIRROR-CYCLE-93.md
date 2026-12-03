# Mirror cycle 93 — macOS — Killer Frost water prims (reflections cubemap source)

Cycle 93, 2026-12-03 ~02:30 CST. Target: Android `84017d51`
(the cycle-92 trunk commit itself — the cubemap SOURCE files
live at that tree, `993924d9`, committed 2026-12-03T07:34:27Z
= 01:34:27 CST; there is NO new trunk commit this cycle),
read in full from the GitHub API by the macOS leg itself —
never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c93-ref-android-mac/`
(commit + tree JSONs, `DynamicCubemap.kt` blob `8cf2fe1c`
(12,818 B), `ReflectionsManager.kt` blob `d0709bbf`
(9,275 B), `EnvironmentMapBind.kt` blob `37b1c087`
(2,695 B), `DynamicCubemapTest.kt` blob `5e242663`
(13,450 B), `WaterReflectionEnvTest.kt` blob `bf6f23d7`
(6,949 B), `EnvironmentRenderer.kt` blob `c58130bc`
(45,209 B), `WorldRenderer.kt` blob `8691321d` (117,299 B) —
all seven blob SHAs recomputed with `git hash-object` and
matching the commit tree JSON exactly). Design source: design
§6 W-3. RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched.

This closes D91-3: the region-water bind counterpart + the
cubemap source the cycle-91 leg recorded as a pinned
call-site contract is now landed on macOS — the generator
(`MacDynamicCubemap`), the manager (`MacReflectionsManager`),
the region-water bind (`MacEnvironmentRenderer`), and the
session-adapter method driving both binds
(`syncEnvironmentMaps`). It also answers trap T91-2: the
manager ALWAYS builds a fresh texture object per rebuild, so
the cycle-91 identity gate can never miss a rebind.

## Lock

Shared Apple STATE.md last marker session 499 (verify-only,
~02:10–02:20 CST) — clear. The shared Apple STATE.md was NOT
edited this cycle (the iOS leg owns it this cycle, per
precedent — avoids an append race). Remote mac head re-read
fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/branches/main`):
`3563f47fbb5ae5fc71d9f7d7cfcf8c9542af4507`, tree
`b067cc73513ea59121cfd71fa6ffddd943d9711e` (the cycle-92
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `51d32c23973caafa483b7fde799c01eb3ee5e83e`
("Mirror cycle 92: fill record commit sha"), whose tree is
`b067cc73513ea59121cfd71fa6ffddd943d9711e` — identical to the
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

The macOS shell-side reflections-cubemap-source half,
mirroring trunk `84017d51`'s source files in pure Swift behind
backend protocols (spec in `docs/WATER-PRIMS-MACOS.md`,
cycle-93 section). Files (3 new + 2 modified Swift + pbxproj
+ 2 docs + README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacDynamicCubemap.swift` (new) — the pure
  generator, a verbatim port of the trunk's `:core`
  `DynamicCubemap.kt`: face constants +X -X +Y -Y +Z -Z,
  `baseSize` 64, `levelsFor(size:)` = log2(size) + 1,
  `faceDirection(face:u:v:)` (OpenGL cubemap convention),
  R11F_G11F_B10F packing (`packChannel` / `maxField` /
  `packPixel` / `unpackChannel` / `unpackPixel`), and
  `generate(radiance:size:)` + `MacCubemap` (level 0 from the
  sky function, 2x2 box-average mip chain in linear space;
  `levelSize` / `faceBytes` / `totalBytes` / `faceOffsets` /
  `faceWords` / `levelWords` / `packedTexel` / `unpackTexel` /
  `texelDirection`). The sky function is a radiance closure
  returning LINEAR radiance (D-93-2) — macOS has no
  `DynamicSH` mirror yet.
- `Linkpoint/MacReflectionsManager.swift` (new) — the manager
  state machine, a port of the trunk's `ReflectionsManager.kt`:
  fingerprint-gated `update(cubemap:fingerprint:backend:)`
  (rebuilds only when the SH fingerprint moves, format
  checked once, fresh texture + fresh skybox per rebuild,
  scene-skybox-first install order, old texture RETIRED not
  destroyed), `destroyRetired(backend:)`,
  flag-off `uninstall(skyColor:backend:)` (fresh flat skybox,
  fingerprint reset), `destroy(backend:)`, `rebuilds`
  counter — plus `MacReflectionsManagerBackend` (format
  check, texture build + per-face upload, cubemap/flat skybox
  build, scene-skybox install, destroys). T91-2 ANSWERED:
  a fresh texture object per rebuild, by construction.
- `Linkpoint/MacEnvironmentRenderer.swift` (new) — the
  region-water bind counterpart, a port of the trunk's
  `EnvironmentRenderer.bindEnvironmentMap` (:484–507):
  `appliedEnvironmentMap` + `environmentMapEnabled`,
  `bindEnvironmentMap(_:)` (same identity → no change; real
  texture → bind, flag 1; null after real → white placeholder,
  flag 0) + `MacRegionWaterEnvironmentBackend.
  applyRegionEnvironmentMap(texture:useEnvironmentMap:)`.
  Deliberately NOT refactored onto the cycle-91 resolver
  (T91-3) — the trunk never refactored it either.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the
  environment-sync seam, now a real method:
  `syncEnvironmentMaps(reflectionsTexture:dynamicSkyIbl:
  regionWater:primRenderer:)` (trunk
  `WorldRenderer.syncEnvironment` :1870–1903): flag off →
  `setEnvironmentMap(nil)` + both binds nil; flag on →
  `setEnvironmentMap(reflectionsTexture)` + region bind then
  prim bind. D91-3 CLOSED.
- `Linkpoint/MacWaterPrimRenderer.swift` /
  `Linkpoint/MacWaterPrimRender.swift` — header comments only
  (the cubemap source is done now; D91-3 closed).
- `Linkpoint.xcodeproj/project.pbxproj` — three new files
  wired in (ids `...102`, `...103`, `...104`, next after
  cycle 91's `...101`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-93 section
  (decisions D93-1–D93-5, divergences D-93-1–D-93-6,
  findings F93-1–F93-8, base follow-ups BF-93-1–BF-93-2,
  open item O87-1 extended with the manager + region
  backends and the environment-sync drive).
- `docs/MIRROR-CYCLE-93.md` (this file).
- `README.md` — cycle-93 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: the cubemap source lives in the Android
  trunk core/app, not base commonMain (BF-93-1/BF-93-2
  recorded only; base-seed untouched, U-67 in flight, NO
  WORK-QUEUE claim).
- No `.mat` / `.filamat` in mac-seed: the `water.mat`
  contract (`WaterReflectionEnvTest`, F93-4) exists as the
  backend protocol + parity spec until the world view brings
  a material (O87-1), never faked as a live material
  (D93-5's `.mat` half).
- No sky function on macOS yet: `generate` takes a linear
  radiance closure (D93-1/D-93-2) because there is no
  `DynamicSH` mirror — the future sky-sample feed (BF-87-3)
  supplies it; the cubemap is data + state machine until
  then.
- No live rendering leg: no Filament world view, no Metal
  texture, no scene skybox on screen (O87-1, O85-1).

## Base follow-ups recorded (not landed)

BF-93-1 (water-prims core half in base, incl.
`DynamicCubemap` + `ReflectionsManager`), BF-93-2 (unify
the region bind with the cycle-91 resolver in base +
the water-material surface). Full text in
`docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part U (cycle 93) — no per-cycle vectors file
  created. Run standalone (the exact Part U code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F93-8):
  **105 passed, 0 failed** (Part U adds 105 checks:
  trunk pins for all 7 blobs, the Python mirror of
  `DynamicCubemap` against all 12 `DynamicCubemapTest`
  contracts, the 6 `WaterReflectionEnvTest` `.mat` contract
  pins, the manager state machine, the region-bind policy,
  the adapter sync method, the Swift pins, the pbxproj
  102–104 claims, balance, and the OpenSim leg).
- Balance: the 5 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (U7).
- pbxproj: three new files in all four spots (ids `...102`,
  `...103`, `...104`); Sources count == Swift files on disk
  (169); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `63a9002d4182d8eacfcd3899d56a9983266a7b1e`, remote `489f8a30eb03ba24511d15acefc6bd9bb2b1c3e9`, tree
  `396ca51ee13c691b40f93e5c2398a671d0cee3f3` (parent = local HEAD `51d32c23`, whose tree
  `b067cc73` == remote head tree; remote head `3563f47f`
  re-read fresh immediately before pushing; remote commit read
  back after the PATCH: parent `3563f47f`, tree `396ca51e`,
  10 files +1314/−14).
- Record: local `b8fbbbe3d5ccce1bd77de24e8e343e0333d85ea5`, remote `deef2339c93a9fd50860564634c8b52069103331`,
  tree `c88b4d74454f3909ef94610daf582de4fdc319eb` (parent = code `489f8a30`; remote head re-read fresh immediately before
  pushing; remote commit read back after the PATCH: parent `489f8a30`,
  tree `c88b4d74`, 1 file).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the
  environment-map bind + the per-prim underwater instance),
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
  of the cycle-91 bind, also done on both sides now.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

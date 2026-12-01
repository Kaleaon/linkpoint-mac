# Mesh LOD policy — macOS shell side (design §6)

Mirror cycle 13, Nov 30, 2026. Mirror target: **mesh LOD policy**,
landed in Linkpoint-Android remote main `122e8a05` (local `040245d`,
tree `aa2d4d28`; Android sessions 234/235, COMPLETE ~22:50 CST).
This doc is the macOS parity spec: what the Android trunk did, how
the macOS shell translates it, what was deliberately not copied,
and the test vectors that pin it.

## Source pins

- Android resolver: `core/src/main/kotlin/app/linkpoint/core/scene/MeshLod.kt`
  (local linkpoint-android tree, HEAD `040245d` — read at this cycle).
- Android fetcher: `core/src/main/kotlin/app/linkpoint/core/scene/AssetFetcher.kt`
  (`MeshFetcher`, lines 19–84).
- Android integration: `app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt`
  (`meshCache` keyed by (asset, LOD) `:95`, LOD in the draw signature
  `:264-265`, `facesFor` LOD selection `:330-336`, `meshRadius` `:343-350`,
  `lodFactor` field `:352`).
- Android decode: `core/src/main/kotlin/app/linkpoint/core/scene/LlMesh.kt`
  (`Decoded(lod, faces, hasSkin, skin)` `:30`; `decode(asset, preferred)`
  `:33-58`, preferred-first order, `LODS = [high, medium, low, lowest]` `:12`).
- Android tests: `core/src/test/kotlin/app/linkpoint/core/MeshLodTest.kt`
  (8 tests, 8/8) + `MeshFetcherTest` (4 tests, 4/4).
- Capture note: `~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/lod-policy-s235.md`.
- Design: `NEW-VERSION-DESIGN.md` §6 (spec-capture
  browser-task:e1b3487a, pinned official viewer `cf58687`).
  `LLVOVolume::calcLOD()` (`llvovolume.cpp:~1525-1670`) computes
  `tan_angle = (lod_factor*radius)/distance`, rounds it to 0.01
  (`ll_round(tan_angle, 0.01f)`), and `getDetailFromTan()`
  (`LLVolumeLODGroup`, `indra/llmath/llvolumemgr.cpp:328`) maps it
  through `{0.03, 0.06, 0.24, 3.0}`. `RenderVolumeLODFactor`
  defaults to 1.0 (`settings.xml:10294`, clamped ≥ 0.01 in
  `llappviewer.cpp:570`; MAX_LOD_FACTOR unpinned, no upper clamp).
  **No hysteresis**: the same thresholds apply both directions.

## What the Android trunk landed

- `MeshLod` pure resolver: `selectDetail(distance, radius, lodFactor)`
  (tan formula + 0.01 rounding + thresholds; degenerate inputs safe:
  distance ≤ 0 / NaN → 3, radius ≤ 0 → 0), `lodName` (detail 0..3 →
  lowest/low/medium/high_lod), `selectLodName` (one-call form).
- `MeshFetcher` download-once / decode-per-LOD: raw asset downloads
  once per id; `peek(id, preferredLod)` decodes the requested LOD on
  first use into a per-(id, LOD) cache; a missing LOD falls back via
  `LlMesh.decode`'s preferred-first order; `request(id)` still returns
  the default (highest-first) decode job; `failure(id)` also reports
  per-LOD decode failures.
- `WorldRenderer` selects the LOD from camera distance + radius
  `0.5·|scale|` (trunk choice — the viewer's `mLODScaleBias` is
  unmodelled), keys `meshCache` by (asset, LOD), and carries the
  selected LOD in the draw signature so approach rebuilds at a higher
  LOD and retreat drops it — no hysteresis, viewer-faithful.
  `lodFactor` is a `WorldRenderer` field (default 1.0).

## macOS translation

- `Linkpoint/MeshLod.swift` — `MacMeshLod`, the pure resolver:
  `selectDetail` / `lodName` / `selectLodName`, `detailThresholds`,
  `defaultLodFactor` 1.0, `minimumLodFactor` 0.01. Foundation only.
  The macOS addition over the trunk is the **rounding-rule pin**:
  Kotlin's `round(Float)` is `rint` (round-half-to-even); Swift
  uses `.rounded(.toNearestOrEven)` — the same rule. The default
  `.rounded()` (half away from zero) disagrees on exact .5 ties
  and must not be substituted. No reachable tan hits an exact tie
  through the formula (binary F32 has no exact 0.035), so the
  vectors pin the rule on the rounding call itself (R9).
- `Linkpoint/MacMeshFetcher.swift` — `MacMeshFetcher`, the
  download-once / decode-per-LOD shape: raw download once per id,
  per-(id, LOD) decode cache (`MacMeshCacheKey`, nil LOD =
  highest-first), `peek(id, preferredLod:)` (synchronous decode
  when bytes landed), `request(id:)` (starts/joins the download,
  eagerly decodes the default LOD on completion — the trunk's
  `request` job), `failure(id:)` (per-LOD decode failure first,
  else download failure), `clear()`. The download starter and
  the decode are injected closures: the session cycle plugs the
  GetMesh2/GetMesh capability call and the base `LlMesh` decode
  in once they land; this class owns only the cache shape. A
  plain final class under one `NSLock` (not `@MainActor` — the
  download completion arrives on the downloader's thread and
  `peek` may be called from the frame callback). `MacDecodedMesh`
  (`lod` actually decoded + `faceCount`) is the shell-side
  placeholder for the base `LlMesh.Decoded` export — the faces
  list + skin land with the Filament mesh-upload chunk, which
  replaces this type instead of growing it.
- `Linkpoint/MeshLodSessionAdapter.swift` — `MacMeshLodAdapter`,
  the per-session wiring: `lodFactor` (default 1.0, Prefs wiring
  follow-up), `meshRadius(scale:)` = 0.5·|scale| (trunk choice),
  `lodName(for:cameraPosition:)` (nil for non-mesh / avatar /
  no-asset — avatars never reach LOD selection, they draw as
  prims), `drawSignature(for:cameraPosition:)` +
  `selectionChanged(_:)` (approach rebuilds, retreat drops, no
  hysteresis), `decodedMesh(for:lodName:)` (nil while the
  fetcher is unwired — never a faked decode), `forgetObject` /
  `reset`, and `MeshLodDiagnosticsView` for the session window
  / GPU menu. Per-SESSION, not per-window: one scene's LOD
  selection is shared by every world-view window of that
  session (the viewer's `RenderVolumeLODFactor` is a global
  setting).
- `Linkpoint.xcodeproj/project.pbxproj` — 3 new sources
  (`...0000001C/1D/1E`), 28 Swift files total.

## Deliberate deviations (recorded, not hidden)

- **Draw signature is a structured triple, not a folded Int.**
  Android folds the signature into one `Int` (31-multiplier
  `hashCode` fold over params / asset / LOD / textures /
  overrides). Swift's `Hasher` is randomised per process, so a
  folded `hashValue` is not stable across runs and not
  comparable in vectors; the shell keeps
  `MacMeshDrawSignature(localId, assetId, lodName)` and
  compares it with `==`. Rebuild semantics are identical —
  only the comparison form differs.
- **The fetcher's download starter and decode are injected**,
  not built in: the shell has no GetMesh capability call and
  no `LlMesh` decode yet. The trunk's fetcher takes the HTTP
  client + capability closure directly; the macOS shape is the
  same seam with both halves injected, so the class is fully
  specified and vector-tested before either half lands.
- **The adapter's `distance(to:from:)` computes from the last
  decoded position.** The trunk reads the drawable's
  `mDistanceWRTCamera`; the shell computes the same number
  from the object feed once it lands.

## What was deliberately NOT copied

- The viewer's `sDistanceFactor` / `rampDist` squared-scale /
  `F_PI/3` distance shaping, the FOV factor, HUD detail 3,
  rigged volumes' avatar distance + dynamic-box radius — all
  recorded in the design §6 treatment, not modelled here.
- Frustum culling (later chunk; the trunk culls by distance
  only — `MAX_DISTANCE` 192, no AABB test).
- `lodFactor` Prefs wiring (follow-up; the factor lives on the
  adapter until then).
- The Filament mesh-LOD switch itself (follow-up): the world
  view reads `drawSignature` + `decodedMesh` and uploads the
  decoded LOD into its own mesh cache keyed by (asset, LOD);
  no Filament entities are created in this chunk.

## Test vectors

`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/test-vectors/cycle13-macos-lod-vectors.py`
— Python transliteration of the exact Swift logic, with F32
arithmetic emulated after every operation. **90/90 pass.**

- R1–R8 mirror Android `MeshLodTest`'s 8 tests case-for-case
  (thresholds, 0.01-rounding boundaries, lodFactor/radius
  scaling, degenerate inputs, name mapping, viewer defaults).
- R9 pins the half-to-even rounding rule (2.5 → 2, 3.5 → 4,
  6.5 → 6) plus the reachable near-tie (13/200 → detail 1).
- S1–S6 adapter selection: radius 0.5·|scale|, distance-based
  LOD (10 m → medium, 100 m → lowest, 4 m → high), nil cases,
  no-hysteresis approach/retreat (0→2→3→2→0, every step a
  rebuild; repeat frame → no rebuild), signature change +
  forget, diagnostics (fetcher unwired).
- F1–F6 fetcher state machine: download-once (2 requests, 1
  start), decode-per-LOD (3 decodes, 1 download), missing-LOD
  fallback (high → medium when only low/medium present;
  preferred-first order `[preferred] + [high, medium, low,
  lowest]`), peek-before-request nil, download-failure
  reporting with zero decodes, corrupt-preferred-block skip
  (low → high, not a failure) vs all-LOD failure reporting,
  clear + re-download.

Balance + pbxproj check
(`cycle13-macos-check.py`, the cycle-12 mode-stack scanner):
all 28 Swift files brace/paren/bracket-balanced; pbxproj 75
ids defined, 0 dangling; all 28 Swift files on disk have
Sources entries, none orphaned.

Local OpenSim answering on http://127.0.0.1:9000/ (HTTP 404 =
grid listening). No live leg — no live `ViewerSession` and no
mesh traffic on the grid; the fetcher is unwired until the
base `LlMesh` export lands. No live-socket MockGrid tests.

Disk: 54 GB free at start and end (BELOW the 55 GB floor;
source-only, no downloads).

## NOT verified (needs real Apple tooling)

No Xcode compile here — the framework module name, the base
`LlMesh.Decoded` export spelling, the `ViewerSession`
object-feed spelling, and the GetMesh2 capability call shape
are TODO(first-Xcode-build) pins in `MacMeshFetcher.swift` /
`MeshLodSessionAdapter.swift`. XCFramework not built; no
Simulator/device login run or live LOD observation. The F32-vs-
F64 vector arithmetic (Python vectors use F64 with F32
emulation per op, Swift uses F32) agrees exactly on all 90
vectors — the emulation is per-operation, not approximate.

## Honest gaps (recorded, not hidden)

- No Filament mesh entities or LOD switching on screen (the
  renderer remainder, next chunk). The world view reads
  `drawSignature` + `decodedMesh` from the adapter; until the
  world view lands, selection is idle.
- No live LOD leg — the base `LlMesh` export (decode into a
  shell-visible `Decoded`) is still the open base item; until
  it lands, `meshFetcher` stays nil and `decodedMesh` is nil
  on every grid.
- No live device run shows a mesh actually switching LOD on
  approach (the signature-rebuild path is vector-verified
  only; the resolver + fetcher halves are transliteration-
  tested).
- Multi-window multi-camera selection is a follow-up: the
  adapter assumes one driving camera per frame (the
  active/focused world view), the same single-set shape as the
  punctual-light adapter.
- No avatar/attachment/HUD/rigged exclusions beyond the
  avatar-nil rule (no such data reaches the adapter yet).
- First Xcode build (framework name + interop pins +
  XCFramework link), Simulator/device login + live LOD leg,
  Filament world view replacing the connected view — all
  still pending.

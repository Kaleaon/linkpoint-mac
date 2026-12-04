# Killer Frost water prims — macOS render decision

Cycle 85, 2026-12-02. Target: Android `0fb524a8`
("Killer Frost water prims — render-decision half", parent
`474f28cf`, tree `2e574e9c`, committed 2026-12-03T02:46:33Z;
2 files +443/−0: `WaterPrimRender.kt` +254,
`WaterPrimRenderTest.kt` +189; `WaterPrimRenderTest` 13/13).
The marker detection + description parser half is v2.0.0.53
(commit `d24b2cb3`: `WaterPrim.kt` +280, `WaterPrimTest.kt`
+254, `ViewerSession.kt` +61) — read via the GitHub API too,
since `planFor` consumes `WaterPrimSettings` from it. Design
truth: `~/workspace/user/files/water-prims-format.md` (§1–§4;
the design doc `NEW-VERSION-DESIGN.md` carries no water-prims
treatment — the format doc is the authority, cited by both
trunk files). RESTRICTION (s287): PR #6's merge `9d206282`
is a FLAGGED fetch — no PR #6 content was fetched, checked
out, or mirrored here.

## What landed

The macOS shell-side render-decision piece, mirroring
`planFor` in pure Swift (no `LinkpointBase` import — the base
supplies no water-prim surface yet; see BF-85-1):

- `Linkpoint/MacWaterPrim.swift` (new) — the marker/parser
  half, a verbatim port of `WaterPrim.kt` (`8dac669a` at
  `0fb524a8`): `MacWaterPrim.isWaterMarker` (hover text trimmed
  == exactly one U+2800), `parseDescription` (one-letter-key
  tokens, comma vectors, unknown/bad ignored, spec clamps,
  last-token-wins, bare `d` only for displacers, removed
  `c`/`f`/`t`/`q` ignored), `clarityFromFaceAlpha` /
  `fogDensityFromClarity` / `isSurfaceFace` / `faceZeroRgb` /
  `faceZeroAlpha` / `clarityFromEntry`, `MacWaterPrimSettings`
  (all 23 fields), `MacDisplacerCut`, `MacRefractionMode`,
  `MacWaterPrimTracker` (fetch-once-per-appearance, clear on
  marker loss, unlaunched fetch stays pending, prune/clear).
  Self-contained `MacWaterVec3` / `MacWaterQuat` /
  `MacWaterPrimParams` (trunk defaults verbatim) — see F85-1
  for why they do not reuse `MacVec3`.
- `Linkpoint/MacWaterPrimRender.swift` (new) — the render
  decision, a verbatim port of `WaterPrimRender.kt`
  (`25b95048` at `0fb524a8`): `MacWaterPrimPlan` (`.notWater` /
  `.displacer` / `.water`), `MacResolvedWaterParams` (all 23
  fields), `planFor` (displacer first, mesh gate, empty-surface
  gate, level, finite-box test, bounds), `isUntorturedBox`,
  `isYawOnly`, `surfaceFaceIndices`, `waterLevel`,
  `worldBounds`, `resolveParams`, `MacEepWater` with
  `defaultWater` == `Env.DEFAULT_WATER` verbatim
  (fog (0.0156, 0.149, 0.2509), density 2.0, fogMod 0.25,
  fresnelOffset 0.5, fresnelScale 0.3999, blur 0.04,
  normalScale (1.75, 1.75, 1.75), scaleAbove 0.0299,
  scaleBelow 0.2, wave1 (1.04999, −0.42), wave2 (1.10999,
  −1.16), normal map `822ded49-…-cdf4`, transparent texture
  `2bfd3884-…-0004`). `MacWaterPrimMesh.box()` /
  `.cylinder()` are test fixtures carrying the trunk's test
  contract (face 0 = top cap, vertices at local z +0.5).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` (new) — the
  feed point: one adapter per live session, owned by
  `MacViewerSession` (`waterPrimAdapter`), holding the plan
  cache (`plans: [UUID: MacWaterPrimPlan]`) and the marker
  tracker, with `note` / `markFetched` / `plan(for:)` /
  `cachedPlan` / `invalidate` / `prune` / `clear()` and a
  `planVersion` clock (cycle-84 precedent). It issues no
  network traffic and reads no base state: mesh, settings,
  and face-0 colour arrive as parameters.
- `Linkpoint/MacViewerSession.swift` — owns
  `waterPrimAdapter`; `logout()` and `disconnect()` both call
  `waterPrimAdapter.clear()`, so no plan survives into the
  next session.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new
  files, ids `…FC`/`…FD`/`…FE`; live max now FE, next claim
  from FF.
- `docs/MIRROR-CYCLE-85.md` (this cycle's record) +
  `README.md` cycle-85 sentence in the Status section.

## macOS parameters (translation, never a copy)

- The plan cache is per-SESSION, not per-window: one plan set
  per session, shared by every world-view window of that
  session (the same single-set shape as the glint/fog
  bindings). One driving camera per frame (the active/focused
  world view) when the renderer chunk consumes the plans.
- No window, menu-bar item, or Settings pane is added by this
  chunk: water prims are world content, not chrome. Any future
  water debug affordance belongs in a world-view debug overlay,
  not the login window.
- Face-0 colour arrives as an RGBA `[Float]`, not a base
  `TextureEntry` — the bridge read is a first-Xcode-build pin
  (O85-3). The mesh likewise arrives as `MacWaterPrimMesh`
  from the future base supply, not from a shell-side
  `PrimVolume` port (the shell never re-implements the
  profile/path builder; shared geometry travels via base).
- The `RequestObjectPropertiesFamily` send behind a tracker
  `.fetch` event is a base session send, never issued from the
  shell. The shell only reports the event and acts on it.
- Keyboard/mouse picking stays untouched: the prim stays in
  the scene graph for picking (format §4); hiding its faces is
  the renderer chunk's job, and it must not remove the pickable.

## Decisions

- D85-1: the parser + render decision are ported shell-local
  in pure Swift (no base import) because the base carries no
  water-prim surface and U-67 is in flight with base-seed ops
  flagged. When the base lands the core half (BF-85-1), the
  shell thins to the bridge + cache — the pure functions here
  are written to be deleted, not defended.
- D85-2: `MacWaterVec3` / `MacWaterQuat` are self-contained
  types, not reuses of `MacVec3` (F85-1: two `MacVec3`
  definitions already exist). The water files compile on
  their own; the collision is recorded for the loop, not
  fixed here.
- D85-3: `planFor` mirrors the trunk CODE, not its comment,
  on the mesh gate (F85-3): only sculpt type 5 (`MESH`) is
  `.notWater`; a sculpt-map prim (types 1–4) proceeds to the
  surface math, exactly as the trunk does.
- D85-4: the adapter caches by full id and never re-plans on
  read — `cachedPlan(for:)` is the read path; `plan(for:)`
  always recomputes. Re-planning after a description
  re-fetch requires `invalidate(objectId:)` first.
- D85-5: `MacWaterPrimMesh.box()` / `.cylinder()` pin only
  the trunk test's contract (face 0 = top cap at local z
  +0.5, surface == [0], level 30.5). They are NOT a port of
  `PrimVolume.build` — the real mesh comes from the base
  supply (O85-3).
- D85-6: `windRotation` uses `truncatingRemainder` (Swift's
  `%` for Float), matching Kotlin's `%` remainder semantics:
  O370 → 10, O−30 → 330, O450 → 90, O360 → 0.
- D85-7: `parseDescription` splits on Unicode whitespace
  (`split(whereSeparator: \.isWhitespace)`), matching the
  trunk's `\s+` split on the trimmed description.

## Divergences found (recorded, not papered over)

- D-85-1: the shell carries its own `MacWaterPrimParams` /
  `MacWaterVec3` / `MacWaterQuat` value types instead of
  reading base `PrimParams` / `Vec3` / `Quat` — forced by
  BF-85-1 (no base surface). The field values are verbatim;
  the duplication is the cost, recorded here.
- D-85-2: the adapter's `plan(for:)` takes the mesh and
  settings as parameters; the trunk's `planFor` takes the
  `SimObject` + `PrimMesh` the core already owns. The shell
  has no `SimObject` feed yet — the adapter is the seam the
  feed plugs into, not a second object model.
- D-85-3: `MacEepWater` pins `Env.DEFAULT_WATER` as a
  literal. If the trunk's default moves, this literal goes
  stale — the vectors pin the values, and BF-85-1 (base EEP
  water feed) is the fix.
- D-85-4: `MacWaterPrimTracker` events are plain enum cases
  (`.fetch(UUID)` etc.); the trunk's are a sealed interface
  with `data class` payloads. Same contract, Swift shape.
- D-85-5: no `ViewerSession` hook exists yet for the tracker
  (the trunk's `d` half wires `WaterPrimTracker` into
  `ViewerSession.kt` +61). The shell adapter is the hook's
  future home; the wire-up is O85-4, not faked here.

## Findings

- F85-1 (pre-existing, NOT this cycle's): mac-seed has TWO
  top-level `struct MacVec3` definitions —
  `CameraPresets.swift:64` and `Poser.swift:108` — a latent
  duplicate-definition first-Xcode-build failure. This chunk
  adds no third claimant (`MacWaterVec3` etc.). Owned by the
  Apple loop; the fix is a rename of one definition, not a
  water-prims change.
- F85-2: `NEW-VERSION-DESIGN.md` carries no water-prims
  treatment — the format doc
  (`~/workspace/user/files/water-prims-format.md`) is the
  authority and matches the trunk files field-for-field
  (verified: §1 marker, §2 formulas, §3 keys/clamps, §4
  rules all appear verbatim in `WaterPrim.kt` /
  `WaterPrimRender.kt`).
- F85-3: trunk `WaterPrimRender.kt` comment says "Mesh/sculpt
  prims are NotWater" but the code gates only
  `obj.sculpt?.kind == SculptKind.MESH` (sculpt type 5,
  `Objects.kt:21-26`). A sculpt-map prim (types 1–4) is
  planned, not rejected. The Swift mirror follows the code.
- F85-4: trunk `WaterPrimRenderTest` has 13 tests; the trunk
  `WaterPrimTest` (parser half) has 23 tests. The vectors
  (Part M) mirror all 13 + all 23, plus the adapter
  cache/clear contract — 36 trunk tests, none dropped.
- F85-5: disk 53 GB free at cycle start and end — BELOW the
  55 GB floor; source-only, no downloads; already reported
  once — do not re-report.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part M (cycle 85) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` → counts
  in `docs/MIRROR-CYCLE-85.md`. Part M mirrors all 13 render
  vectors + all 23 parser vectors in Python against the
  trunk test contracts, pins the Swift files (existence,
  key lines, `DEFAULT_WATER` literals, `MacEepWater` field
  order), the pbxproj FC/FD/FE wiring, the balance scan on
  all new + touched Swift files, the `MacViewerSession`
  clear-on-disconnect wiring, the scope guards (s287, no
  UIKit, no iOS code), and the OpenSim leg.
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

## Base follow-ups recorded (not landed)

- BF-85-1: water-prim core half in base — `WaterPrim` /
  `WaterPrimRender` (marker, parser, tracker, render
  decision) plus the `ViewerSession` tracker hook and the
  `PrimMesh` / face-0 `TextureEntry` feed the shell can read.
  Until it lands, the shell carries the pure port (D85-1).
- BF-85-2: `LlMesh`→`PrimMesh` conversion, so mesh/sculpt
  prims stop being `.notWater` (the trunk's own follow-up,
  stated in `WaterPrimRender.kt`).
- BF-85-3: base EEP water feed for the shell (replaces the
  `MacEepWater.defaultWater` literal, D-85-3).
- BF-85-4: camera-inside / per-prim underwater path with the
  underwater renderer work (the trunk marks it best-effort
  and out of this module; the shell's `MacWaterUnderwater`
  is the home).

## Cycle 87 — draw half (2026-12-02)

Target: Android `7e523fd1` ("feat(app): Killer Frost water
prims — draw surface water, hide marked prim faces", parent
`36ff94f7`, tree `49d47df3`, committed 2026-12-03T04:05:29Z;
5 files +453/−21), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs in
`hidden_files/c87-ref-android/` (commit + compare JSONs,
`WaterPrimRenderer.kt` blob `18e66eca`,
`WaterPrimRender.kt` blob `d1707145`,
`WaterPrimRenderTest.kt` blob `96518a16`, patches for
`EnvironmentRenderer.kt` + `WorldRenderer.kt`). RESTRICTION
(s287): PR #6's merge `9d206282` was NOT fetched, checked out,
read, or mirrored in any form; PR #12 and PR #19 were NOT
mirrored this cycle. The brief's "finite-box side walls" is
NOT in this commit: the commit message says so explicitly
("Not done here, by design: finite-box side walls (water.mat
flattens z), displacer cuts, the reflections cubemap bind, the
underwater variant") — the side walls are a follow-up needing
their own material, not a silent omission here (F87-1).

### What landed

- `MacWaterPrimRender.swift` — the core draw-half delta:
  `surfaceFootprint(plan:mesh:worldPosition:worldRotation:scale:)`
  + `MacWaterPrimSurfaceGeometry` (verbatim port of the trunk's
  `surfaceFootprint` / `SurfaceGeometry`: de-indexed triangle
  soup, world XY at z = 0, vertex-order fallback for empty
  indices); the sculpt gate widens from type-5-only
  (`isMesh`) to ANY sculpt (`hasSculpt`, types 1–5 — trunk
  `obj.sculpt != null`), closing F85-3; `MacWaterPrimMeshFace`
  gains `indices: [Int] = []` (the trunk's `MeshFace.indices`),
  and the `box()` / `cylinder()` fixtures triangulate their
  quads `[0,1,2, 0,2,3]` so a footprint is a real triangle
  soup (a quad face without indices would emit 4 vertices —
  not a multiple of 3).
- `Linkpoint/MacWaterPrimRenderer.swift` (new) — the renderer
  half, in the macOS backend-protocol shape (the
  `MacWaterFogBackend` / `FilamentLights` precedent, because
  the shell has no Filament world view yet): `Entry` (plan +
  footprint + world rotation), `MacWaterPrimUniforms` (the pure
  computation half of the trunk's `updateUniforms`: face-0 fog
  colour/density, fresnel, light dir/colour, raised
  sun/moon ambient, camera, time, pixel angle, `uWaterHeight`
  = plan level, yaw-rotated wave dirs, normal scale, glint
  roughness / probe lod / specular via `MacWaterGlint`, the
  description's normal map id), the analytic wave tables
  (`uFrequency` / `uPhase` / `uAmplitude` / `uDirection01` /
  `uDirection23` / `uNormalScale` 0.06, verbatim from the trunk),
  `MacWaterPrimAtmosphere` (the 13 shared atmosphere uniforms
  of the trunk's lifted `setAtmosphereUniforms` — carried as a
  value type, applied when the caller can supply it),
  `MacWaterPrimRendererBackend` (create / rebuild-geometry /
  apply-uniforms / destroy), and `MacWaterPrimRenderer`
  (reconcile on the object-sync cadence: skip nil-id / empty /
  >65535-vertex footprints, create-or-rebuild, uniforms every
  sync, destroy stale, `destroy()`; `waterPrimCount` = the
  trunk's `WorldStats.waterPrims`; `hiddenLocalIds(localIds:)`
  = the INVISIBLE_APPEARANCE hide set, Int64 local ids).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — `drawnObjectIds`
  (cached `.water` plans) + `surfaceFootprint(for:mesh:...)`
  (the footprint for a cached water plan; nil otherwise) — the
  seam the future world view's reconcile reads.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file, id
  `…FF`; live max now FF, next claim from 100.
- `docs/MIRROR-CYCLE-87.md` (this cycle's record) +
  `README.md` cycle-87 sentence in the Status section.

### Decisions (cycle 87)

- D87-1: the draw half is pure Swift behind a backend
  protocol (no Filament calls in the shell) because the shell
  has no Filament world view yet (O85-1). The backend owns
  entities, buffers, material instances, and the texture
  cache — so the normal-map id-gate lives in the backend, not
  the renderer class (the trunk keeps it in the renderer only
  because it owns `gpuTextures` there). The split is the
  cost of the missing world view, recorded here.
- D87-2: `surfaceFootprint` returns nil for a non-`.water`
  plan instead of the trunk's non-optional return (the trunk
  takes `Plan.Water` as the parameter type). The adapter seam
  uses the nil to mean "nothing to draw for this id".
- D87-3: the atmosphere block is a value type the caller
  supplies (`MacWaterPrimAtmosphere?`), not a function the
  shell can call yet — the macOS shell has no sky-sample
  surface (no `blueHorizon` anywhere in the shell), so there
  is nothing to lift the trunk's `setAtmosphereUniforms`
  from. When the sky feed lands, the backend applies the
  block; until then the per-prim uniforms are complete on
  their own.
- D87-4: `cubemapLevels` defaults to 7 (the 64px/7-level
  cubemap, `levels - 1 = 6`, per `MacWaterGlint.swift`) —
  the trunk's `DynamicCubemap.levelsFor()` value. The caller
  passes its real depth when its cubemap differs.
- D87-5: `isMesh` is kept as the cycle-85 type-5 shorthand
  alongside the new `hasSculpt`; the gate is
  `isMesh || hasSculpt`, so the cycle-85 test contract still
  reads and new code sets `hasSculpt`.

### Divergences (cycle 87)

- D-87-1: the shell's footprint uses `MacWaterPrimMeshFace`
  vertex order when `indices` is empty; the trunk's real
  `PrimVolume.build` meshes always carry indices. The
  fixtures carry indices, so the divergence only bites a
  future feed that supplies index-less faces — recorded, not
  papered over.
- D-87-2: the trunk's `WaterPrimRenderer` creates real
  Filament entities/buffers/material instances; the macOS
  class tracks handles + positions and the backend does the
  GPU work. Nothing is drawn until the world view lands.
- D-87-3: the trunk's `setAtmosphereUniforms` is a shared
  function called for sky, cloud, region water, and prim
  water; the macOS shell has no equivalent call site (no sky
  sample, no region-water material instance in the shell) —
  the block is data until the feed lands (BF-87-3).
- D-87-4: the trunk's `syncWaterPrims` filters avatars /
  sculpts / attachments and resolves linkset world transforms
  inside `WorldRenderer`; the macOS adapter + renderer take
  already-filtered entries — the caller owns the guards
  (O87-1).

### Findings (cycle 87)

- F87-1: the brief's "finite-box side walls" is NOT in `7e523fd1` — the commit
  message excludes it by design
  (water.mat flattens z; the walls need their own material).
  The macOS mirror does not claim them. They are a follow-up
  on both sides (O87-2).
- F87-2: F85-3 is CLOSED — the trunk gate is now
  `obj.sculpt != null` (any sculpt type 1–5), matching its
  comment; the Swift gate follows (`hasSculpt`). The two new
  trunk tests (`sculptPrimIsNotWater` type 1,
  `meshPrimIsNotWater` type 5) pin it.
- F87-3: the trunk's `surfaceFootprint` test asserts shape,
  not triangle count ("The top face is a swept grid, not one
  quad") — the Swift vectors mirror the same shape
  assertions against the quad fixture (6 vertices, x 9..11,
  y 18..22; yaw 90° swaps to x 8..12, y 19..21).
- F87-4: the trunk's `WorldRenderer` hide resets
  `pbrFp[i]` to `Int.MIN_VALUE` on hide so un-hiding
  re-applies through the normal path — the macOS hide is
  only the id set until the world view lands; the re-apply
  sentinel is a first-world-view-build pin (O87-1).
- F87-5: disk 53 GB free at cycle start and end — BELOW the
  55 GB floor; source-only, no downloads; already reported
  once — do not re-report.

### Base follow-ups (cycle 87, not landed)

- BF-87-1: the whole draw-half core half in base —
  `WaterPrimRender.surfaceFootprint` + `SurfaceGeometry`
  and the any-sculpt gate — with the marker/parser +
  render-decision halves (BF-85-1). The shell's pure port
  thins to the bridge + cache when it lands.
- BF-87-2: the `WaterPrimRenderer` backend surface in base
  — the water material instance + footprint buffers + the
  normal-map texture feed (`gpuTextures.get(normalMapId)`),
  so the shell backend can bind the description's normal map
  instead of only carrying its id.
- BF-87-3: the base sky-sample feed for the shell
  (`blueHorizon` / `hazeHorizon` / `densityMultiplier` /
  `maxY` / `cloudShadow` / `sunMoonGlow` and the rest of the
  atmosphere block) — replaces the `MacWaterPrimAtmosphere?`
  nil until it lands, and lets the trunk's
  `setAtmosphereUniforms` lift land in the shell.
- BF-87-4: finite-box side walls (own material — the trunk's
  follow-up too), displacer cuts, the reflections cubemap
  bind, and the underwater variant — all four are follow-ups
  on the trunk side first; the shell mirrors them when the
  trunk lands them.

## Cycle 89 — displacer cuts (2026-12-02)

Target: Android `dedb0723` ("feat(app): Killer Frost water
prims — displacer cuts of region + prim water", parent
`b8e4fb27`, tree `fa77115e`, committed 2026-12-03T05:49:32Z;
9 files +415/−17), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs in
`hidden_files/c89-ref-android-mac/` (commit + compare JSONs,
`WaterPrimRender.kt` blob `2a993d44`,
`WaterPrimRenderTest.kt` blob `fcddbefc`,
`WaterDisplacerMaterialTest.kt` blob `d7f8b29d` (new),
`water.mat` blob `293ad0ba`, patches for `Materials.kt` /
`WaterPrimRenderer.kt` / `EnvironmentRenderer.kt` /
`WorldRenderer.kt` from the compare JSON). RESTRICTION
(s287): PR #6's merge `9d206282` was NOT fetched, checked out,
read, or mirrored in any form; PR #12 and PR #19 were NOT
mirrored this cycle. This cycle closes O87-2's second clause:
the displacer cuts the cycle-88 commit left as a follow-up are
now landed on the trunk AND mirrored here. Note on this tree:
the cycle-88 parity section is NOT in this doc — it lives in
the stranded cycle-88 record commit `c40ef47` (local only, push
blocked, awaiting Joe's go-ahead; see F89-6), so this section
follows the cycle-87 section directly. The cycle-88 code
(`bc7eb086`) is on remote main and is this cycle's parent.

### What landed

- `MacWaterPrimRender.swift` — the core displacer-cut delta:
  `maxDisplacers` = 4 (trunk `MAX_DISPLACERS`),
  `MacWaterDisplacerCutGeometry` (rect + zMin/zMax + cut +
  wakeStrength, with `area` for the ordering),
  `displacerCut(object:settings:mesh:...)` (verbatim port of
  the trunk's `displacerCut`: the rect is the world AABB's XY,
  the Z range is the AABB's Z, the cut is the description's
  `x`, the wake is the description's `k`, 0 when absent; nil
  when the mesh has no usable bounds),
  `cutsForLevel(_:waterLevel:want:max:)` (verbatim port: kind
  filter — REGION takes REGION/BOTH, PRIMS takes PRIMS/BOTH,
  BOTH/NONE as `want` match nothing — then the strict Z
  straddle `zMin < L < zMax`, largest footprint area first,
  capped at `max`). The trunk's `planFor` displacer-first
  branch already existed here since cycle 85
  (`.displacer(cut:wakeStrength:)`), so no plan change was
  needed.
- `Linkpoint/MacWaterPrimRenderer.swift` — the renderer half:
  `MacWaterDisplacerSlots` (`count` + 4 rects + 4 wakes;
  `pack(cuts:)` is the pure half of the trunk's
  `Materials.applyDisplacers` — first `maxDisplacers` cuts in
  order, missing slots zeroed, `count` gates every slot);
  `MacWaterPrimUniforms` gains `displacerSlots` (default
  `.empty`, so existing callers keep compiling) and `make`
  gains a defaulted `displacers` parameter — each prim water
  instance takes the PRIMS/BOTH cuts straddling its own level
  (trunk `WaterPrimRenderer.updateUniforms`, cycle 89);
  `MacWaterPrimRenderer.sync` gains the same defaulted
  `displacers` parameter and passes it through, set
  unconditionally every sync like the other water uniforms,
  so a displacer that moves or leaves takes effect on the
  next sync (trunk `WaterPrimRenderer.sync` signature change).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the region
  half + the displacer seam: `displacerObjectIds` (cached
  `.displacer` plans — a cut source, never a hide set),
  `displacerCut(for:mesh:...)` (the cut geometry for a cached
  displacer plan; the settings are rebuilt from the cached
  plan, which already carries the cut kind and wake),
  `regionDisplacers` + `setRegionWaterDisplacers(_:)` +
  `regionDisplacerSlots(waterLevel:)` (the trunk's
  `EnvironmentRenderer.setRegionWaterDisplacers` + the
  update-time `cutsForLevel(..., .region)` filter — the
  stored list is re-filtered against the live level every
  sync, never applied stale); `clear()` drops the stored
  list with the plan cache.
- `docs/MIRROR-CYCLE-89.md` (this cycle's record) +
  `README.md` cycle-89 sentence in the Status section.

### Decisions (cycle 89)

- D89-1: the displacer-cut shell piece is pure Swift behind
  the existing backend protocol, like the draw half and the
  walls (D87-1): the shell has no Filament world view yet
  (O85-1), so `MacWaterDisplacerSlots` is data the backend
  binds onto the water material instance when it lands. The
  backend owns the `uDisplacerCount` / `uDisplacerRect0..3` /
  `uDisplacerWake0..3` binds; the renderer class never touches
  a material instance.
- D89-2: `cutsForLevel` takes `max` as a required parameter
  (callers pass `maxDisplacers` explicitly) instead of the
  trunk's `max: Int = MAX_DISPLACERS` default — the Swift
  default-argument form for a same-type static is not
  something this sandbox can prove compiles, and the explicit
  cap reads the same at every call site.
- D89-3: the region-water half lives in the session adapter
  (`regionDisplacers` store + `regionDisplacerSlots`), not in
  a shell `EnvironmentRenderer` — the macOS shell has no
  region-water material instance or sky-sample surface yet
  (BF-87-3), so there is nothing to lift the trunk's
  `EnvironmentRenderer` from. When the region-water feed
  lands, the adapter's store is the value it hands over.
- D89-4: the adapter's `displacerCut(for:)` rebuilds the
  settings from the cached plan (cut kind + wake) instead of
  re-parsing the description — the plan is the parsed truth
  already, and re-parsing would need the description text the
  adapter does not keep.
- D89-5: the wake rides the packed slots as the raw `k`
  (0..10) only. The shader-side wake shape — the trunk's 1 m
  band, slope up to 0.15 at k = 10, fading to nothing at the
  band's outer edge, perturbing both the surface normal and
  the IBL normal — is recorded here as the backend's future
  apply (F89-3), not computed in Swift: there is no water.mat
  in mac-seed to carry it, and the pure half must not invent
  a second formula.

### Divergences (cycle 89)

- D-89-1: the trunk's `Materials.applyDisplacers` binds
  uniforms onto a Filament `MaterialInstance`; the macOS
  `MacWaterDisplacerSlots.pack` computes the same values as
  plain data and the backend binds them. Nothing is bound
  until the world view lands (O87-1).
- D-89-2: the trunk's `water.mat` carries the displacer
  block (9 uniforms, discard-before-normal-fetch, wake
  perturbation of both normals) and the trunk ships the
  recompiled `water.filamat`; mac-seed has no `.mat` or
  `.filamat` file at all, so the material half is the slot
  pack + the pinned wake formula (D89-5) until the world
  view brings a material.
- D-89-3: the trunk's `WorldRenderer.syncWaterPrims` collects
  displacers and water entries in one pass over
  `session.waterPrims` (with the avatar/sculpt/attachment
  guards); the macOS adapter + renderer take already-filtered
  entries and a caller-supplied displacer list — the caller
  owns the guards (D-87-4, O87-1).
- D-89-4: `cutsForLevel`'s `max` is required on macOS (D89-2);
  the trunk's is defaulted. Same cap, same ordering.

### Findings (cycle 89)

- F89-1: the trunk's 7 new `WaterPrimRenderTest` vectors and
  5 new `WaterDisplacerMaterialTest` vectors are all mirrored
  in Python (Part Q): the AABB rect + Z range for the
  2×4×1 box at (10,20,30), wake default 0, the 45°-yaw AABB
  widening (3/√2), nil without bounds, the strict straddle
  (level exactly at zMin or zMax does not count), the
  kind filter (REGION takes REGION/BOTH, PRIMS takes
  PRIMS/BOTH, NONE takes nothing), largest-first + cap 4
  (areas 1,4,9,16,25,36 → 36,25,16,9), the slot pack
  (count, ordered rects/wakes, zeroed spares, over-cap
  truncation), and the water.mat pins (9 uniforms, discard
  before the normal fetch, 1 m wake band, 0.15 slope at
  k = 10, both normals perturbed, no Z-range test in the
  shader).
- F89-2: the trunk's `displacerCut` returns nil only when
  `worldBounds` returns nil (empty mesh); a degenerate
  zero-size mesh still yields a zero-area cut whose rect is
  a point — `cutsForLevel` can still pick it (area 0 sorts
  last). The macOS port keeps the same behaviour verbatim;
  the vectors pin the empty-mesh nil, not the degenerate
  case.
- F89-3: the wake formula is a TRUNK CHOICE with no spec
  source — the format doc gives no wake formula (the trunk's
  own test comment says so). The macOS mirror does not
  re-decide it: 1 m band, slope `(k/10) * 0.15 * falloff *
  sin(sd * 6.0 - time * 3.0)`, applied to the surface normal
  AND the IBL normal. Any later change is deliberate, on
  both sides.
- F89-4: the displacer prim's own faces stay drawn and it
  stays pickable on the trunk (the plan is `.displacer`, not
  `.water`, so `syncWaterPrims` never adds its local id to
  the hide set). The macOS mirror keeps the invariant the
  same way: `displacerObjectIds` is a cut source, never a
  hide set, and `hiddenLocalIds` only ever sees drawn
  `.water` ids.
- F89-5: sculpt displacers are skipped with the other sculpt
  prims on the trunk (`o.sculpt != null` continues before
  the plan call) — they wait on the same LlMesh→PrimMesh
  supply as sculpt water. The macOS `planFor` returns
  `.displacer` before the sculpt gate (the trunk's
  `planFor` does the same), so a sculpt displacer still
  plans as a displacer here; the CALLER must apply the
  trunk's skip (sculpt → no cut) at reconcile time, exactly
  like the trunk's `syncWaterPrims` guard. Pinned as a
  vector (Q3j) so the first world-view build does not
  forget it.
- F89-6: the cycle-88 parity section is NOT in this doc —
  it lives in the stranded cycle-88 record commit `c40ef47`
  (local only in mac-seed; its push was blocked by a
  security check, exact wording unrecovered; recovery
  awaits Joe's go-ahead — already flagged to Joe, not
  re-reported here). This cycle builds on remote head
  `bc7eb086` (the cycle-88 CODE landing) and does not
  rebase onto, push, or absorb `c40ef47`. When the record
  lands, the cycle-88 section slots in ahead of this one.
- F89-7: disk 53 GB free at cycle start and end — BELOW the
  55 GB floor; source-only, no downloads; already reported
  once — do not re-report.

### Base follow-ups (cycle 89, not landed)

- BF-89-1: the whole displacer-cut core half in base —
  `WaterPrimRender.displacerCut` + `cutsForLevel` +
  `DisplacerCutGeometry` + `MAX_DISPLACERS`, with the
  marker/parser + render-decision + draw-half + walls halves
  (BF-85-1/BF-87-1/BF-88-1). The shell's pure port thins to
  the bridge + cache when it lands.
- BF-89-2: the water-material surface in base — the
  displacer uniforms (`uDisplacerCount` /
  `uDisplacerRect0..3` / `uDisplacerWake0..3`), the
  discard-before-normal-fetch block, and the 1 m wake band
  (F89-3) as the shared water.mat — so the shell backend can
  bind the cuts instead of only carrying the packed slots.
  Until then the macOS shell has no water.mat at all
  (D-89-2).
- BF-89-3: BF-87-4 narrows to the two remaining trunk
  follow-ups — the reflections cubemap bind and the
  underwater variant. The finite-box side walls (cycle 88)
  and the displacer cuts (this cycle) are done on the trunk
  and mirrored here.

## Cycle 91 — reflections cubemap bind (2026-12-03)

Target: Android `0985e441` ("feat(app): Killer Frost water
prims — reflections cubemap bind for prim water", parent
`dedb0723`, tree `6ecf5b0b`, committed 2026-12-03T06:38:23Z;
4 files +193/−13), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs in
`hidden_files/c91-ref-android-mac/` (commit + compare JSONs,
`WaterPrimRenderer.kt` blob `78825e27`,
`WorldRenderer.kt` blob `92338cd2`,
`EnvironmentMapBind.kt` blob `37b1c087` (new),
`EnvironmentMapBindTest.kt` blob `1aa113ee` (new) — all four
blob SHAs recomputed with `git hash-object` and matching the
commit JSON exactly; the compare JSON verifies ahead 1 /
behind 0, merge base `dedb0723`). RESTRICTION (s287): PR #6's
merge `9d206282` was NOT fetched, checked out, read, or
mirrored in any form; the XR push is untouched. This cycle
closes O87-2's third clause: the reflections cubemap bind the
cycle-87/88/89 commits left as a follow-up is now landed on
the trunk AND mirrored here. The underwater variant is not
in this commit — no underwater code in the 4-file diff — and
is NOT mirrored; the trunk's renderer doc calls it "the
remaining follow-up".

### What landed

- `Linkpoint/MacEnvironmentMapBind.swift` (new) — the pure
  resolver, a verbatim port of the trunk's new `:core`
  `EnvironmentMapBind.kt` (`37b1c087`):
  `MacEnvironmentMapBind<T: AnyObject>` (`changed` + `texture`
  + `useEnvironmentMap`) and `resolveEnvironmentMapBind(
  texture:applied:)` — same identity (including null-to-null)
  → no change; a real texture → bind it, flag 1; null after a
  real texture → restore the placeholder, flag 0. The
  resolver is generic over the texture type so the pure half
  stays Filament-free, exactly like the trunk's `:core`
  generic — the shell passes opaque `AnyObject` cubemap
  handles (the Filament Metal world view casts them to its
  texture type when it applies the bind).
- `Linkpoint/MacWaterPrimRenderer.swift` — the renderer half:
  `appliedEnvironmentMap: AnyObject?` (the trunk's
  `appliedEnvironmentMap: Texture?`, same applied-id pattern
  as the region water's bind) + `bindEnvironmentMap(_:)` (the
  trunk's `WaterPrimRenderer.bindEnvironmentMap`, verbatim
  apart from the backend call: resolve, apply to every live
  prim-water instance only when `changed`, store the
  texture) + `applyEnvironmentMapBind(handle:bind:)` (the
  trunk's private `applyEnvironmentMapBind(mi, bind)` — the
  backend owns the material instance here, so the renderer
  forwards the resolved bind through the new
  `MacWaterPrimRendererBackend.applyEnvironmentMapBind(
  handle:bind:)` protocol method: non-nil texture → bind it
  to `uEnvironmentMap`, nil → restore the white placeholder,
  flag to 1 or 0 by `bind.useEnvironmentMap`). The `sync`
  create branch resolves the initial bind against the
  current applied state (`resolveEnvironmentMapBind(texture:
  appliedEnvironmentMap, applied: nil)`) and applies it when
  it changed — a prim created after the cubemap landed starts
  in the bound state, never on the analytic path until a
  rebind that may never come. Order note (D-91-2): the trunk
  applies the initial bind inside `create`, before building
  buffers; here the backend applies the uniforms at creation
  and the bind lands immediately after, in the same sync
  iteration — the same resulting instance state, no frame in
  between.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the
  environment-sync wiring seam: `currentEnvironmentMap:
  AnyObject?` + `setEnvironmentMap(_:)` (the trunk's
  `WorldRenderer.syncEnvironment` call site, translated to
  the shell's session state — the macOS shell has no
  `WorldRenderer`/`syncEnvironment` and no region-water bind
  yet, so the pairing is recorded where the world view's
  environment sync will read it: `setEnvironmentMap` is
  called on BOTH branches — nil on teardown (dynamic-sky IBL
  flag off / cubemap torn down), the rebuilt reflections
  texture on the rebuild branch — beside the region water's
  bind, and each window's `MacWaterPrimRenderer` is driven
  from this state via `bindEnvironmentMap(_:)` on the same
  ~1/s environment cadence; the identity gate makes the
  re-drive a no-op when nothing moved). Per-session, not
  per-window — one cubemap per session, shared by every
  world-view window (the amblit/glint/fog precedent);
  `clear()` drops it with the plan cache; every write bumps
  `planVersion`.
- `Linkpoint/MacWaterPrimRender.swift` — header comment only:
  the cubemap bind is done now (cycle 91); the underwater
  variant is the one remaining follow-up.
- `Linkpoint.xcodeproj/project.pbxproj` — new file wired in
  (ids `...101`, next after cycle 90's `...100`).
- `docs/MIRROR-CYCLE-91.md` (this cycle's record) +
  `README.md` cycle-91 sentence in the Status section.

### Decisions (cycle 91)

- D91-1: the resolver is generic over `AnyObject`, not over
  a Filament type — the trunk's `:core` generic exists so
  `:core` stays Filament-free, and the macOS pure half stays
  Filament-free the same way. The backend casts the opaque
  handle to its Metal texture type at apply time.
- D91-2: the initial bind lands immediately AFTER creation,
  not inside it (the trunk applies it inside `create`) —
  the backend's `createWaterPrim` already applies the
  uniforms at creation, and the bind follows in the same sync
  iteration, so the resulting instance state is identical
  with no frame in between. Recorded, not hidden.
- D91-3: the `syncEnvironment` wiring lands as session
  state (`currentEnvironmentMap` / `setEnvironmentMap(_:)`)
  rather than as a world-view call — the world view does not
  exist yet (O87-1), and neither does the region-water bind
  the trunk pairs this call with, so the pairing rule is
  pinned where the environment sync will read it, following
  the cycle-89 `regionDisplacers` precedent (session-level
  environment data the world view reads). The renderer seam
  is the applier; the adapter is the session's source of
  truth for which cubemap is current.
- D91-4: `destroy()` does NOT reset `appliedEnvironmentMap`
  — the trunk's commit does not touch `destroy`, so the
  mirror does not either. After a destroy there are no live
  instances, so the stale applied value writes nothing until
  the next bind or the next create-after-bind resolves
  against it — both correct.
- D91-5: no separate enabled flag anywhere — the identity
  gate subsumes it, exactly as the trunk's doc says: a null
  bind after a null bind is a no-change, never a re-set.

### Divergences (cycle 91)

- D-91-1: the trunk's `bindEnvironmentMap` takes a
  `Texture?` and its `applyEnvironmentMapBind` writes
  `mi.setParameter` directly; the macOS renderer takes an
  opaque `AnyObject?` and forwards through the backend
  protocol — the shell owns no Filament texture type in the
  pure half, and the backend owns the material instances.
  Same decision, same gate, different seam.
- D-91-2: see D91-2 — initial bind after creation, not
  inside it.
- D-91-3: the trunk's `syncEnvironment` calls both binds
  directly (it owns both renderers); the macOS wiring is
  the adapter session state (D91-3) because there is no
  `WorldRenderer` to own the call yet. The pairing rule
  (teardown-null AND rebuild, beside the region bind) is
  pinned in the adapter doc + this parity doc, not left as
  tribal knowledge.
- D-91-4: the trunk's `EnvironmentMapBindTest` runs 7/7 in
  JUnit against stand-in strings; the macOS mirror runs the
  same 7 contracts in Python vectors (Part S) against
  stand-in objects — there is no Swift test target in
  mac-seed to host them, and no Xcode to run one.

### Findings (cycle 91)

- F91-1: the trunk's renderer doc calls the underwater
  variant "the remaining follow-up" (the commit message
  itself does not mention it, and the 4-file diff carries no
  underwater code) — one follow-up left in the whole
  water-prims stack after this cycle, and it is NOT in
  `0985e441`. O87-2 narrows to it alone.
- F91-2: the region water's bind has no macOS counterpart
  yet — no `MacEnvironmentRenderer`, no region-water material
  instance, no sky-sample surface (BF-87-3). The "beside
  the region bind" half of the trunk's `syncEnvironment`
  delta is therefore a pinned call-site contract (D91-3),
  not a second bind call this cycle. The region bind lands
  with the world view (O87-1).
- F91-3: the trunk's `WorldRenderer.kt` blob is 116,667
  bytes — the `GH_LIMIT=100000` default truncated its blobs
  API JSON mid-content; the fetch was re-run with
  `GH_LIMIT=1000000` and the SHA-1 recomputed clean
  (`92338cd2`). The other three blobs fit the default limit.
- F91-4: the cycle-90 macOS follow-up chain is corroborated
  independently (session 495): code `2cbefc4d` → record
  `00220ecc` → follow-up `ff7f78e2` = remote head at cycle
  start; local mac-seed HEAD `a6cfd1d` has the same tree
  (`654380bb`) as the remote head, so no sync commit was
  needed this cycle.
- F91-5: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional on
  Joe's go-ahead (no reply through 00:56 CST per session
  495). This cycle builds on the synced tree, not on it.
- F91-6: `EnvironmentMapBindTest` has 7 `@Test` methods,
  all transliterated in Part S (same-identity, null-to-null,
  null-to-texture, texture-to-other, texture-to-null,
  fresh-takes-bound, fresh-no-cubemap).

### Base follow-ups (cycle 91, not landed)

- BF-91-1: the whole water-prims core half in base — the
  marker/parser + render-decision + draw-half + walls +
  displacer-cuts + cubemap-bind halves (BF-85-1/BF-87-1/
  BF-88-1/BF-89-1), with the cubemap-bind resolver
  (`EnvironmentMapBind` + `resolveEnvironmentMapBind`) as
  the newest piece. The shell's pure port thins to the
  bridge + cache when it lands. U-67 is IN FLIGHT — do NOT
  claim it; no WORK-QUEUE claim was made this cycle.
- BF-91-2: the water-material surface in base — the
  `uEnvironmentMap` / `uUseEnvironmentMap` bind surface
  (white-placeholder cubemap + flag) alongside the displacer
  uniforms (BF-89-2), so the shell backend can bind the
  cubemap instead of only carrying the resolved decision.
  Until then the macOS shell has no water.mat at all.
- BF-91-3: the underwater variant (the trunk's remaining
  follow-up, F91-1) — mirror when the trunk lands it; until
  then the eye below a prim's level keeps the surface path.

## Cycle 92 — underwater variant (2026-12-03)

Target: Android `84017d51` ("feat(app): Killer Frost water
prims — underwater variant when the eye drops below a prim's
level", parent `0985e441`, tree `993924d9`, committed
2026-12-03T07:34:27Z = 01:34:27 CST; 4 files +189/−20; new
tests 6/6, `WaterPrimRenderTest` now 35/35), read in full from
the GitHub API by the macOS leg itself — never briefed from a
summary alone; refs in `hidden_files/c92-ref-android-mac/`
(commit + compare JSONs, `WaterPrimRender.kt` blob
`be15f30e`, `WaterPrimRenderer.kt` blob `1b8a4ec1`,
`WorldRenderer.kt` blob `8691321d`,
`WaterPrimRenderTest.kt` blob `ffb0a184` — all four blob SHAs
recomputed with `git hash-object` and matching the commit
JSON exactly; the compare JSON verifies ahead 1 / behind 0,
merge base `0985e441`). RESTRICTION (s287): PR #6's merge
`9d206282` was NOT fetched, checked out, read, or mirrored in
any form; the XR push is untouched. This cycle closes O87-2's
fourth and last clause: the underwater variant the
cycle-87/88/89/91 commits left as a follow-up is now landed on
the trunk AND mirrored here. O87-2 is CLOSED on the trunk side
— all four follow-ups are done on both sides.

### What landed

- `MacWaterPrimRender.swift` — the core resolver, a verbatim
  port of the trunk's new `:core` `isEyeInsideVolume` +
  `rayHitsTriangle` + `worldVertex` (`be15f30e`):
  `isEyeInsideVolume(mesh:eye:waterLevel:worldPosition:
  worldRotation:scale:)` — the eye is inside when it is
  inside the closed mesh (ray parity along the fixed tilted
  ray `(1, 0.317, 0.113)` normalised, Möller–Trumbore
  crossings, odd means inside) AND below the water level; the
  eye at or above the level is never inside, whatever the mesh
  says. A hollow core reads as outside (the ray crosses the
  inner wall and the outer wall); a yawed box is tested by
  parity, not its AABB. The header's "Camera inside" paragraph
  now says computed, not "NOT computed".
- `Linkpoint/MacWaterPrimRenderer.swift` — the renderer half:
  `Entry.underwater: Bool = false` (the trunk's plan-time
  flag, carried on the entry) + `isUnderwaterEffect` (the
  trunk's `isUnderwaterEffect`: the flag, unless the
  description sets `U0` — an absent `U` leaves the effect on);
  `macWaterPrimUnderwaterParams(entry:light:camera:)` (the
  seven `underwater.mat` uniforms as the region water's
  `MacWaterUnderwaterParams`: face-0 colour, clarity density
  modified by the `u` fog modifier — always the underwater
  branch, this instance is only bound while the eye is
  inside — `uFogKS`, the plan's level, the live camera, the
  raised ambient, the light colour); `syncUnderwater`
  (the trunk's `updateUniforms` underwater block: the params
  ride EVERY sync so the swap never shows stale values, the
  entity swaps material instances only when the eye crosses
  into/out of the prim's water); the backend protocol gains
  `applyWaterPrimUnderwater(handle:params:)` +
  `setWaterPrimUnderwater(handle:underwater:)` and
  `destroyWaterPrim` now destroys BOTH material instances;
  `underwaterPrimCount` reads the shown state. The header's
  "NOT done here" paragraph now says done.
- `Linkpoint/MacWaterPrimWallFog.make` — the wall fog density
  is now the `u`-modified density while the eye is inside
  this prim's water
  (`MacWaterFog.modifiedWaterFogDensity`, always the raw
  density above water, so the above-water look is identical);
  the finite-box walls keep drawing while underwater and take
  the same modified fog density (trunk
  `updateWallUniforms`).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the plan-time
  seam: `isEyeInsideVolume(for:mesh:eye:worldPosition:
  worldRotation:scale:)` returns the flag for a cached
  `.water` plan (nil otherwise); the caller carries it onto
  the `MacWaterPrimRendererEntry` it builds for the
  reconcile, re-evaluated on the object-sync cadence with the
  live eye so a crossing flips on the next sync.
- `docs/MIRROR-CYCLE-92.md` (this cycle's record) +
  `README.md` cycle-92 sentence in the Status section.

### Decisions (cycle 92)

- D92-1: the per-prim underwater params reuse
  `MacWaterUnderwaterParams` (the region water's
  seven-uniform value, `WaterUnderwater.swift`) instead of a
  new type — same uniforms, the prim's own fog. Only the
  builder differs: the density branch is always underwater
  and the fog source is face-0, not EEP.
- D92-2: `isUnderwaterEffect` is a computed property on the
  entry, not a renderer method — the wall-fog builder needs
  it too, and the `U0` rule lives in exactly one place.
- D92-3: `syncUnderwater` is a separate private func called
  once per entry per sync (after create/rebuild + uniforms),
  mirroring the trunk's `updateUniforms` placement; the swap
  check reads the stored shown state, so a re-sync with no
  crossing writes nothing.
- D92-4: the adapter seam returns `Bool?` (nil = no cached
  `.water` plan) — the caller carries the flag onto the
  entry; the flag is re-evaluated on the object-sync cadence
  with the live eye, so a camera crossing flips on the next
  sync.
- D92-5: no new Swift file, no pbxproj change — the piece
  lands in the three existing water-prim files; the
  `.mat` / `.filamat` half stays with the world view
  (O87-1), and the swap exists as the slot/pack contract +
  parity spec, never faked as a live material.

### Divergences (cycle 92)

- D-92-1: the trunk creates a real underwater
  `MaterialInstance` per prim
  (`materials.underwater.createInstance()`) and destroys it
  in `destroyPrim`; the macOS backend owns the instances, so
  `destroyWaterPrim`'s contract now covers both and the
  backend destroys the underwater instance when it destroys
  the surface one.
- D-92-2: the trunk computes the flag inside
  `WorldRenderer.syncWaterPrims` (it owns the mesh + camera
  there); the macOS flag is computed in the adapter seam and
  the world view carries it onto the entry — the caller owns
  the guards + linkset transform (D-87-4).
- D-92-3: the trunk sets the underwater params inside
  `updateUniforms` on the same instance the swap binds; the
  macOS renderer pushes params via
  `applyWaterPrimUnderwater` every sync and swaps via
  `setWaterPrimUnderwater` — same resulting instance state,
  split across two protocol calls because the backend owns
  the instances.
- D-92-4: the trunk's `rayHitsTriangle` uses
  `e2.dot(q) * invDet > 1e-4f` (t > 1e-4, not just > 0) and
  `abs(det) < 1e-8f` for the parallel reject; the Swift port
  keeps both epsilons verbatim.

### Findings (cycle 92)

- F92-1: O87-2 is now CLOSED on the trunk side — all four
  follow-ups (walls 88, displacers 89, cubemap bind 91,
  underwater 92) are landed on the trunk AND mirrored on
  macOS. The remaining water-prims work is O87-1 (world-view
  wiring) + O85-1 / O85-3–O85-5.
- F92-2: the trunk's six new tests mirror exactly in Python
  (Part T): box below level, above level, outside footprint,
  yawed-box parity-not-AABB, hollow core, pitched box. The yaw
  test's AABB corner (11.5, 21.5, 30) sits inside the yawed
  box's AABB (half-extent 3/√2 ≈ 2.12) but outside the box
  (local x 2.12 > half-width 1 after rotating back) — parity,
  not AABB.
- F92-3: the trunk's fixed tilted ray is (1, 0.317, 0.113)
  normalised — the same constants land verbatim in Swift;
  the tilt keeps the ray off axis-aligned face planes and
  shared edges, where a ray through an edge would count twice
  and flip the parity.
- F92-4: the hollow-core test relies on the mesh carrying the
  inner-wall faces — `PrimVolume.build` with `profileHollow`
  0.5. The mac mesh fixture `box()` has no hollow variant;
  the Python mirror builds the hollow mesh as outer + inner
  boxes, and the vectors pin the parity behaviour, not the
  `PrimVolume` hollow tessellation (D85-5 — the real mesh
  comes from the base supply).
- F92-5: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional on
  Joe's go-ahead. This cycle builds on the synced tree, not
  on it.
- F92-6: disk 53 GB free at cycle start and end — BELOW the
  55 GB floor; source-only, no downloads; already reported
  once — do not re-report.
- F92-7: the FIXED vectors file can no longer run end-to-end
  in this environment: its Parts A–D and I read trunk refs
  from `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  and both directories were wiped from the 512 MB tmpfs
  (the cycle-91 run passed when they still existed). Part T
  was verified standalone — the exact Part T code, run
  through a throwaway harness (`/tmp/c92-partT-harness.py`,
  deleted with the run) that supplies the file's own shared
  helpers — 83 passed, 0 failed. The durable fix is to move
  the c80/c81 refs into `hidden_files/` like c82+ (the
  cycle-85+ parts already live there); until then every
  cycle's full-file run fails at Part A line 128, before any
  later part executes. Owned by the Apple loop, not this
  cycle's scope.

### Base follow-ups (cycle 92, not landed)

- BF-92-1: the whole water-prims core half in base — the
  marker/parser + render-decision + draw-half + walls +
  displacer-cuts + cubemap-bind + underwater halves
  (BF-85-1/BF-87-1/BF-88-1/BF-89-1/BF-91-1), with
  `isEyeInsideVolume` + the per-prim underwater swap as the
  newest pieces. The shell's pure port thins to the bridge +
  cache when it lands. U-67 is IN FLIGHT — do NOT claim it;
  no WORK-QUEUE claim was made this cycle.
- BF-92-2: the water-material surface in base — the
  `underwater.mat` surface (`uFogColor` / `uFogDensity` /
  `uFogKS` / `uWaterHeight` / `uCameraPos` /
  `uSurfaceAmbient` / `uLightColor` per prim + the per-prim
  swap) alongside the displacer + cubemap uniforms
  (BF-89-2/BF-91-2), so the shell backend can bind the
  underwater instance instead of only carrying the params +
  swap contract. Until then the macOS shell has no
  underwater.mat at all.

## Cycle 93 — reflections cubemap source (2026-12-03)

Target: Android `84017d51` (the cycle-92 trunk commit itself
— the cubemap SOURCE files live at that tree, `993924d9`,
committed 2026-12-03T07:34:27Z = 01:34:27 CST; the cycle-93
target is the source half of the cycle-91 bind, not a new
trunk commit), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs in
`hidden_files/c93-ref-android-mac/` (commit + tree JSONs,
`DynamicCubemap.kt` blob `8cf2fe1c` (12,818 B),
`ReflectionsManager.kt` blob `d0709bbf` (9,275 B),
`EnvironmentMapBind.kt` blob `37b1c087` (2,695 B, already
mirrored in cycle 91), `DynamicCubemapTest.kt` blob `5e242663`
(13,450 B, 12 tests), `WaterReflectionEnvTest.kt` blob
`bf6f23d7` (6,949 B, 6 tests), `EnvironmentRenderer.kt` blob
`c58130bc` (45,209 B), `WorldRenderer.kt` blob `8691321d`
(117,299 B) — all seven blob SHAs recomputed with
`git hash-object` and matching the commit tree JSON exactly).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is
untouched. This cycle closes D91-3: the region-water bind
counterpart + the cubemap source the cycle-91 leg recorded as
a pinned call-site contract is now landed on macOS.

### What landed

- `Linkpoint/MacDynamicCubemap.swift` (new) — the pure
  generator, a verbatim port of the trunk's `:core`
  `DynamicCubemap.kt` (`8cf2fe1c`): `MacDynamicCubemap`
  (face constants +X -X +Y -Y +Z -Z, `baseSize` 64,
  `levelsFor(size:)` = log2(size) + 1, `faceDirection(face:u:v:)`
  in the OpenGL cubemap convention, the R11F_G11F_B10F
  packing — `packChannel` / `maxField` / `packPixel` /
  `unpackChannel` / `unpackPixel` — and `generate(radiance:size:)`)
  + `MacCubemap` (level 0 from the sky function, 2x2 box-average
  mip chain in linear space; `levelSize` / `faceBytes` /
  `totalBytes` / `faceOffsets` / `faceWords` / `levelWords` /
  `packedTexel` / `unpackTexel` / `texelDirection`). The sky
  function arrives as a radiance closure returning LINEAR
  radiance (D-93-2) — the trunk calls `DynamicSH.skyRadiance`
  then `srgbToLinear` per texel, and macOS has no `DynamicSH`
  mirror yet (no sky function in the shell, BF-87-3).
- `Linkpoint/MacReflectionsManager.swift` (new) — the manager
  state machine, a port of the trunk's `ReflectionsManager.kt`
  (`d0709bbf`): `MacReflectionsManager` (fingerprint-gated
  `update(cubemap:fingerprint:backend:)` — rebuilds only when
  the SH fingerprint moves, format checked once, fresh texture
  + fresh skybox per rebuild, install order scene-skybox-first
  then destroy old skybox, old texture RETIRED not destroyed;
  `destroyRetired(backend:)` after the consumers rebind;
  flag-off `uninstall(skyColor:backend:)` returning the fresh
  flat skybox and resetting the fingerprint; `destroy(backend:)`;
  `rebuilds` counter for `WorldStats.reflectionsRebuilds`) +
  `MacReflectionsManagerBackend` (format check, texture build
  + per-face upload, cubemap/flat skybox build, scene-skybox
  install, destroys). The fingerprint is an INPUT
  (`macIblFingerprint` with the probe-scale-aware intensity —
  the same value the IndirectLight rebuild uses, so the two
  agree). T91-2 ANSWERED: the manager ALWAYS builds a fresh
  texture object per rebuild, never re-uploads in place — the
  identity gate in the water binds depends on it, and this
  manager cannot do otherwise by construction.
- `Linkpoint/MacEnvironmentRenderer.swift` (new) — the
  region-water bind counterpart, a port of the trunk's
  `EnvironmentRenderer.bindEnvironmentMap` (`c58130bc`,
  :484–507): `MacEnvironmentRenderer` (`appliedEnvironmentMap`
  + `environmentMapEnabled`, `bindEnvironmentMap(_:)` — same
  identity → no change; a real texture → bind it, flag 1; null
  after a real texture → restore the white placeholder, flag
  0) + `MacRegionWaterEnvironmentBackend.
  applyRegionEnvironmentMap(texture:useEnvironmentMap:)`.
  Deliberately NOT refactored onto the cycle-91 resolver
  (T91-3): the trunk never refactored the region bind either,
  so the region water keeps its own flag + inline policy
  while the prim water goes through the resolver.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the
  environment-sync seam, now a real method:
  `syncEnvironmentMaps(reflectionsTexture:dynamicSkyIbl:
  regionWater:primRenderer:)` (the trunk's
  `WorldRenderer.syncEnvironment` :1870–1903, translated):
  flag off → `setEnvironmentMap(nil)` + both binds nil;
  flag on → `setEnvironmentMap(reflectionsTexture)` + region
  bind then prim bind, in the trunk's order. The caller runs
  the manager `update` BEFORE this call and `destroyRetired`
  AFTER it, in the same sync. D91-3 CLOSED.
- `Linkpoint/MacWaterPrimRenderer.swift` /
  `Linkpoint/MacWaterPrimRender.swift` — header comments only
  (the cubemap source is done now; D91-3 closed).
- `Linkpoint.xcodeproj/project.pbxproj` — three new files
  wired in (ids `...102`, `...103`, `...104`, next after
  cycle 91's `...101`).
- `docs/MIRROR-CYCLE-93.md` (this cycle's record) +
  `README.md` cycle-93 sentence in the Status section.

### Decisions (cycle 93)

- D93-1: the cubemap generator is a pure model behind a
  radiance closure, not behind a `Sky`/`SkyState` pair — the
  trunk's `generate(sky, state)` calls `DynamicSH.skyRadiance`
  + `srgbToLinear`, and macOS has no `DynamicSH` mirror (no
  sky function in the shell). The closure is the seam the
  future sky-sample feed (BF-87-3) supplies, already
  linearised; when the feed lands, the call site passes
  `skyRadiance` + `srgbToLinear` and nothing in this file
  changes shape.
- D93-2: see D93-1 — the closure returns LINEAR radiance.
  The trunk linearises inside `generate`; macOS linearises at
  the feed. Pinned, not hidden: a caller that passes sRGB
  values gets a too-bright cubemap, and the vectors pin the
  linear contract (the texel-agrees-with-sky-function mirror
  uses a linear stand-in).
- D93-3: the manager takes the fingerprint as an `Int64`
  input, never the SH — the world view computes it from the
  same sample the IndirectLight takes (`macIblFingerprint`
  with the probe-scale-aware intensity), on the same sync, so
  the reflections, the skybox and the irradiance SH can never
  disagree about which sky they show.
- D93-4: the manager ALWAYS builds a fresh texture object per
  rebuild (T91-2, answered) and retires the old one — the
  retired texture is destroyed only by `destroyRetired`,
  after the water + IndirectLight have rebound in the same
  sync. No in-place re-upload path exists in this file.
- D93-5: the region bind keeps its own enabled flag and is
  NOT unified with the cycle-91 resolver (T91-3) — the trunk
  has two implementations of one policy, and the mirror keeps
  both, verbatim. Unification is a base follow-up (BF-93-2),
  not a shell-side rewrite.

### Divergences (cycle 93)

- D-93-1: the trunk's `generate` / `levelsFor` throw
  `IllegalArgumentException` for a non-power-of-two size
  (`rejectsBadSize`); the Swift model returns nil
  (`levelsFor` → `Int?`, `generate` → `MacCubemap?`) — Swift
  has no throw site in this pure model, and a nil is
  testable where a precondition crash is not.
- D-93-2: see D93-1/D93-2 — the sky function is a linear
  radiance closure, not `(Sky, SkyState)` + `DynamicSH`.
- D-93-3: the trunk's region bind writes
  `waterMi.setParameter` directly and flips
  `uUseEnvironmentMap` only on a flag transition; the macOS
  bind forwards the resolved pair through one backend method
  (`applyRegionEnvironmentMap(texture:useEnvironmentMap:)`),
  which re-applies the flag parameter on every identity move
  — the same value the trunk would set, so no visible
  effect; the renderer's own `environmentMapEnabled` still
  flips only on a transition, exactly like the trunk's.
- D-93-4: the trunk's `uninstall` cannot fail (the Builder
  returns a skybox); the macOS `uninstall` returns nil when
  the backend cannot build the flat skybox, and in that case
  tears NOTHING down — a backend failure is a no-op, not a
  half-torn-down scene.
- D-93-5: the trunk's `faceBuffer` / `levelBuffer` return NIO
  `ByteBuffer`s in native order; the Swift model returns
  `[UInt32]` words (`faceWords` / `levelWords`) — the Metal
  backend uploads them per face / per level, which is also
  the only cubemap upload path Filament 1.81 exposes (the
  face-offsets overload is gone). Same words, different
  container.
- D-93-6: the trunk's `DynamicCubemapTest` / `WaterReflectionEnvTest`
  run 12 + 6 in JUnit (the latter against the real
  `water.mat` on disk); the macOS mirror runs the same 18
  contracts in Python vectors (Part U) — the cubemap half
  against a linear stand-in sky function, the `.mat` half as
  source-contract pins (mac-seed holds no `water.mat` yet,
  O87-1) — there is no Swift test target in mac-seed to host
  them, and no Xcode to run one.

### Findings (cycle 93)

- F93-1: the cycle-93 target is the cycle-92 trunk commit
  itself (`84017d51`, tree `993924d9`) — the cubemap source
  files live at that tree; there is NO new trunk commit this
  cycle. The coordinator's brief names `84017d51` as the
  trunk reference, and the macOS leg verified all seven blob
  SHAs against that tree, not against a summary.
- F93-2: `DynamicCubemapTest` has 12 `@Test` methods and
  `WaterReflectionEnvTest` 6 — all 18 transliterated in Part U
  (face centres + corner pin, packing round-trip + edges +
  the 960 pure-red pin, sizes/accounting incl. the 131,064-byte
  total, determinism, day/night difference, texel-agrees-with-
  sky-function, mip-chain averaging, brightest-texel-near-sun,
  rejects-bad-size, little-endian words, level-buffer/offset
  agreement; the six `.mat` contract pins).
- F93-3: the trunk's `WorldRenderer.syncEnvironment` runs at
  most once per second (`lastEnv` throttle, :1856–1858) and
  the water uses the PREVIOUS sync's cubemap for one sync
  after a rebuild (`environmentRenderer.update` runs before
  the binds in the same sync) — the same sky either way, no
  pop. The macOS `syncEnvironmentMaps` preserves that order
  (manager update → both binds → `destroyRetired`) and the
  one-sync lag with it.
- F93-4: the `.mat` contract (`WaterReflectionEnvTest`) pins
  the viewer's real shader shape: `uEnvironmentMap` is a
  `samplerCubemap` sampled with the world-space `reflectDir`
  through `textureLod` at `uReflectionLod`, NO `env_mat`
  (the trunk's reflect is already world-space), NO sRGB decode
  (the cubemap is LINEAR), both reflection sources tone-mapped
  through `toneMapSky`, the analytic fallback behind the flag
  (a trunk addition — the viewer samples unconditionally),
  and the mix shape unchanged. The macOS backend protocol
  carries the bind side of this contract; the shader side
  waits on the world view's material (O87-1).
- F93-5: the 1.53.4 JNI double-shift bug is GONE at 1.81
  (the trunk's `ReflectionsManager.buildTexture` history
  note): 1.53.4's `nSetImage3D` shifted the passed height
  right by `level`, halving the buffer at level 1 and aborting
  — which is why the trunk used the face-offsets overload on
  1.53.4. Filament 1.81 removed that overload and takes the
  buffer size from the NIO buffer, so the per-face path is
  safe again — and it is the only path 1.81 exposes. The
  macOS backend takes the per-face path for the same reason.
- F93-6: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional on
  Joe's go-ahead. This cycle builds on the synced tree, not
  on it.
- F93-7: disk 53 GB free at cycle start and end — BELOW the
  55 GB floor; source-only, no downloads; already reported
  once — do not re-report.
- F93-8: the FIXED vectors file still cannot run end-to-end
  in this environment (F92-7): its Parts A–D and I read trunk
  refs from `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part U was verified standalone
  — the exact Part U code, run through a throwaway harness
  (`/tmp/c93-partU-harness.py`, deleted with the run) that
  supplies the file's own shared helpers — 105 passed, 0 failed.
  The durable fix (move the c80/c81 refs into `hidden_files/`)
  still belongs to the Apple loop.

### Base follow-ups (cycle 93, not landed)

- BF-93-1: the whole water-prims core half in base — the
  marker/parser + render-decision + draw-half + walls +
  displacer-cuts + cubemap-bind + underwater + cubemap-source
  halves (BF-85-1/BF-87-1/BF-88-1/BF-89-1/BF-91-1/BF-92-1),
  with `DynamicCubemap` + `ReflectionsManager` as the newest
  pieces. The shell's pure port thins to the bridge + cache
  when it lands. U-67 is IN FLIGHT — do NOT claim it; no
  WORK-QUEUE claim was made this cycle.
- BF-93-2: unify the region bind with the cycle-91 resolver
  in base (T91-3) — one policy, one implementation — and the
  water-material surface in base alongside it (the
  `uEnvironmentMap` / `uUseEnvironmentMap` bind surface +
  the `water.mat` contract of F93-4), so the shell backend
  can bind the cubemap instead of only carrying the resolved
  decision. Until then the macOS shell has no water.mat at
  all.

## Cycle 94 — S/W/O renderer keys (2026-12-03)

Target: Android `1e424b26` ("feat(app): Killer Frost water
prims — S/W/O renderer keys on prim water", parent
`84017d51`, tree `976bd7b6`, committed 2026-12-03T08:31:45Z
= 02:31:45 CST; 4 files +220/−12), read in full from the
GitHub API by the macOS leg itself — never briefed from a
summary alone; refs in `hidden_files/c94-ref-android/`
(`WaterPrimWind.kt` blob `53acbf22` (4,153 B),
`WaterPrimWindTest.kt` blob `52510f2c` (4,616 B),
`WaterPrimRender.kt` blob `a1b151fe` (24,866 B),
`WaterPrimRenderer.kt` blob `f2664418` (26,296 B) — all four
blob SHAs recomputed with `git hash-object` and matching the
commit tree JSON exactly; the two modified files were
diffed against their `84017d51` parents, fetched the same
way). RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form; the XR
push is untouched.

### What landed

- `Linkpoint/MacWaterPrimWind.swift` (new) — the pure
  resolver, a verbatim port of the trunk's `:core`
  `WaterPrimWind.kt` (`53acbf22`): `MacWaterPrimWind`
  (`resolve(largeLocal:smallLocal:rotation:windSpeed:
  windRotation:timeScale:)` — W clamped 0.1–50, O in
  degrees, S clamped 0–4, nil = default; `scaledTime(_:
  timeScale:)`; the private `windDirection` chain:
  prim-local → world via the prim yaw, then rotated by the
  wind angle (counterclockwise in XY viewed from +Z), then
  scaled by the wind speed; only x/y survive) +
  `Resolved` (`largeDirection` / `smallDirection` as
  `SIMD2<Float>`, `timeScale`). Missing keys reproduce
  today's values exactly (S = 1, W = 1, O = 0).
- `Linkpoint/MacWaterPrimRenderer.swift` — the per-sync
  application (trunk `WaterPrimRenderer.updateUniforms`):
  `MacWaterPrimUniforms.make` now resolves the wind once per
  sync and sets `timeSeconds` to the S-scaled time and
  `waveDirection1/2` to the resolved directions, replacing
  the yaw-only rotation; the field comment and the header
  comment record the S/W/O landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` comment now says S/W/O are consumed
  via `MacWaterPrimWind` (trunk `WaterPrimRender.kt`'s +5/−3
  half); R/D/P/T/C/V/Y still pass through as-is.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...105`, next after cycle 93's `...104`).

### Decisions (cycle 94)

- D94-1: the resolver is a verbatim port, not a redesign —
  the trunk's formulas are the spec's missing piece (the
  format gives the keys and ranges but no formulas), and the
  trunk's choices are taken as-is: S scales uTime (all three
  time-driven terms at once), O rotates after yaw, W scales
  the direction magnitude. The composition order
  yaw-then-wind is pinned by a vector (`yawThenWindComposes`)
  and must never be reversed.
- D94-2: clamps live in the resolver as well as in the
  parser — the parser already clamps W/O/S at parse time
  (`MacWaterPrim.swift`), but the trunk coerces in the
  resolver too, so the Swift port does the same; the
  resolver is safe on raw floats.
- D94-3: no `.mat` change on either side — the trunk's
  commit changes no shader, and macOS has no water.mat; the
  shader facts (uTime drives the normal-map scroll, the
  analytic phase, and the wake ripple; uWaveDir drives the
  normal-map scroll rate) stay pinned as contract only.
- D94-4: the region water is NOT touched — the trunk's
  commit changes only the prim-water renderer; the region
  water keeps its own (EEP-driven) wave directions until a
  trunk commit moves it.
- D94-5: `Resolved` uses `SIMD2<Float>` for the directions
  (the uniforms already store `SIMD2<Float>`), while the
  trunk returns `FloatArray` — the values are identical,
  only the container differs.

### Divergences (cycle 94)

- D-94-1: renderer still a pure model + command seam, no
  Filament entity on macOS yet (O87-1) — the S/W/O values
  are computed per sync and carried in the uniforms; no
  material instance receives them on screen yet.
- D-94-2: no water.mat on macOS — the uTime/uWaveDir
  contract is the uniform-name + value contract, not a
  shader (D94-3).
- D-94-3: the analytic fallback's fixed wave tables
  (`uDirection01/23`) are untouched by W and O on both
  sides, by the trunk's own design — W and O move only the
  normal-mapped path; S moves both paths, through uTime.
- D-94-4: the trunk's `WaterPrimWindTest` runs against
  `:core` `Quat`; the macOS vectors run the Python mirror
  of `MacWaterPrimWind` against the same 11 contracts, with
  the yaw supplied by the Swift `MacWaterQuat.aroundZ`
  formula transliterated — no swiftc exists here to run
  the Swift itself (Apple proof pending).

### Findings (cycle 94)

- F94-1: the trunk's S/W/O commit is exactly 4 files:
  the new resolver + its 11-test file, and the two
  modified files whose diffs are comment + call-site only
  (the `WaterPrimRender.kt` comment, the
  `WaterPrimRenderer.kt` import + resolve + two
  `setParameter` lines). Nothing else in the trunk moved.
- F94-2: `WaterPrimWindTest` has 10 `@Test` methods — all
  10 transliterated in Part V (defaults pass-through,
  time-scale ×2, wind-rotation ×3, wind-speed magnitude +
  clamp, yaw-then-wind composition, yaw-alone). NOTE: the
  trunk commit message says "11/11" but the file at
  `1e424b26` carries exactly 10 `@Test` methods (counted
  from the SHA-verified blob, not the message) — the
  message overcounts by one; Part V pins the 10 that
  exist. The trunk's `Quat.aroundZ(PI/2)` is the
  Swift `MacWaterQuat.aroundZ` formula verbatim
  (x = 0, y = 0, z = sin(angle/2), w = cos(angle/2)).
- F94-3: macOS already parsed S/W/O before this cycle
  (`MacWaterPrim.swift` W 0.1–50, O 0–360, S 0–4;
  `MacResolveWaterParams` carries `windSpeed` /
  `windRotation` / `timeScale` since cycle 85) — this cycle
  wires them into the renderer; it does not re-parse them.
- F94-4: the only prim-water uTime/uWaveDir site on macOS
  is `MacWaterPrimUniforms.make` — the region water's
  uniforms are a separate path (D94-4), and no other
  caller sets wave directions.
- F94-5: float precision — the trunk's tests assert to
  1e-6; the Python mirror computes in double precision and
  the Swift in Float, but every vector's expected value is
  exact in both (0/±1/±2/±0.1/±0.3/±0.4/±0.75/±50 and the
  90°/180°/360° rotations), so no tolerance edge exists.
- F94-6: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional on
  Joe's go-ahead. This cycle builds on the synced tree, not
  on it.
- F94-7: disk 53 GB free at cycle start and end — BELOW the
  55 GB floor; source-only, no downloads; already reported
  once — do not re-report.
- F94-8: the FIXED vectors file still cannot run end-to-end
  in this environment (F93-8): its Parts A–D and I read trunk
  refs from `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part V was verified standalone
  — the exact Part V code, run through a throwaway harness
  (`/tmp/c94-partV-harness.py`, deleted with the run) that
  supplies the file's own shared helpers — 79 passed, 0 failed.
  The durable fix (move the c80/c81 refs into
  `hidden_files/`) still belongs to the Apple loop.

### Base follow-ups (cycle 94, not landed)

- BF-94-1: the whole water-prims core half in base — the
  `WaterPrimWind` resolver belongs in linkpoint-base
  commonMain with the rest of the water-prims core (the
  trunk's `:core` copy is the source; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).

## Cycle 95 — W/O consumer: Filament material consumer spec (2026-12-03)

Target: Android `1e424b26` (the same trunk commit as cycle
94 — S/W/O renderer keys on prim water; parent `84017d51`,
tree `976bd7b6`), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs
in `hidden_files/c95-ref-android/` (commit JSON,
`water.mat` blob `293ad0ba` (17,743 B),
`underwater.mat` blob `dabd483f` (4,380 B),
`WaterPrimWind.kt` blob `53acbf22` (4,153 B),
`WaterPrimWindTest.kt` blob `52510f2c` (4,616 B),
`WaterPrimRender.kt` blob `a1b151fe` (24,866 B),
`WaterPrimRenderer.kt` blob `f2664418` (26,296 B) — all six
blob SHAs recomputed with `git hash-object` and matching the
commit tree JSON exactly; the parent tree `993924d9` was
read the same way to prove `water.mat` unchanged).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form; the XR
push is untouched. This cycle is the W/O CONSUMER (C94-1):
the material-side contract the future Filament water
material must satisfy — it does NOT fold in the O87-1
world-view wiring, which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterPrimMaterialContract.swift` (new) —
  the pure-model consumer contract for the S/W/O keys:
  uniform names + types (`uTime` float, `uWaveDir1` /
  `uWaveDir2` float2, `uNormalMap` / `uNormalMap2`
  sampler2d, `uWaterBlend` / `uUseNormalMap` float,
  `uNormalScaleMap` float3), the normal-map scroll
  computation (`t = uTime * 0.5`; bigWave
  `vWorld.xy * (0.04, 0.04) + uWaveDir1 * t * 0.055`;
  littleA `vWorld.xy * (0.45, 0.9) + uWaveDir2 * t * 0.13`;
  littleB `vWorld.xy * (0.1, 0.2) + uWaveDir1 * t * 0.1`;
  combination `(wave1 + wave2 * 0.4 + wave3 * 0.6) * 0.5`;
  gate `uUseNormalMap > 0.5`; `uWaterBlend` stays 0),
  the analytic-fallback boundary (`analyticFallbackUsesWindKeys = false`),
  and the pure `scrollCoordinates(worldXY:timeSeconds:waveDirection1:waveDirection2:)`
  + `scrollOffset(direction:timeSeconds:coefficient:)`
  the backend applies when it samples the bound map.
  No Filament, no Metal — pure model, no live surface touched.
- `Linkpoint/MacWaterPrimRenderer.swift` — doc-only:
  the header, the `waveDirection1/2` field comment, and
  the backend-protocol normal-map gate paragraph now cite
  the contract (trunk `water.mat` blob `293ad0ba`); no
  behaviour changed — the per-sync supply
  (`MacWaterPrimUniforms.make` resolving the wind once per
  sync, cycle 94) is unchanged.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...106`, next after cycle 94's `...105`).

### Decisions (cycle 95)

- D95-1: the scroll recipe has THREE coefficients, not one
  — the brief's singular "coefficient" understates the
  `.mat`: bigWave 0.055 (uWaveDir1), littleA 0.13
  (uWaveDir2), littleB 0.1 (uWaveDir1), all on
  `t = uTime * 0.5`, plus the three base scales
  (0.04/0.04, 0.45/0.9, 0.1/0.2). The contract carries
  all three verbatim from `water.mat`; no coefficient
  was averaged, rounded, or invented.
- D95-2: the contract is pure model, not a material — no
  `.mat` / `.filamat` lands in mac-seed this cycle. The
  backend applies the contract verbatim when the world
  view brings a material (O87-1); until then it is a
  compile-checked spec, never faked as a live material.
- D95-3: the analytic-fallback boundary is a hard rule,
  not a guideline — W and O NEVER enter the fallback
  (its directions are the fixed `uDirection01/23`
  tables, not the description's); S moves both paths,
  through uTime only. A material that applied W/O to
  the fallback would contradict the trunk shader.
- D95-4: `uWaterBlend` stays 0 and `uNormalScaleMap`
  touches only the reflection normal (the main surface
  normal is the unscaled field, waterF:230). The macOS
  supply for `uNormalScaleMap` is the description's
  wavelet normal scale (`MacWaterPrimUniforms.normalScale`);
  the exact packing onto the float3 is the backend's
  when the material lands (O95-2), not invented here.
- D95-5: no new call site — the cycle-94 seam already
  applies the resolver per sync, and this cycle adds no
  second supply path. The consumer half is the contract
  + its verification; the only code change is the new
  pure-model file and doc citations.

### Divergences (cycle 95)

- D-95-1: renderer still a pure model + command seam, no
  Filament entity and no water.mat on macOS yet (O87-1)
  — the contract is the spec the future material must
  satisfy, not a material.
- D-95-2: no live caller feeds real S/W/O keys yet
  (O94.4) — no world view feeding supplies; the
  contract is the spec both the caller and the backend
  must satisfy when it lands.
- D-95-3: the trunk computes the scroll coords per
  fragment on a single quad; the viewer computes them
  in the vertex stage on an 8x8 grid — the values are
  the same, only the stage differs (per the `.mat`
  comment); the contract pins the values, not the stage.
- D-95-4: the trunk's `WaterPrimWindTest` runs against
  `:core` `Quat` and covers the resolver, not the
  scroll — there is no trunk test for the consumer, so
  Part W transliterates the five consumer vectors
  (W = 2 doubles, O rotates, S = 0 freezes, missing
  keys reproduce today's values, analytic untouched)
  against the scroll computation itself; no swiftc
  exists here to run the Swift (Apple proof pending).

### Findings (cycle 95)

- F95-1: `water.mat` is UNCHANGED in `1e424b26` —
  proven, not assumed: the parent tree `993924d9`
  (commit `84017d51`) lists `materials/water.mat` blob
  `293ad0ba` (17,743 B), identical to the `1e424b26`
  tree entry. The trunk's S/W/O commit changes no shader
  (cycle 94's D94-3, now proven from the parent tree).
- F95-2: the scroll recipe is three terms (F95-1's
  reading of the `.mat` fragment, `uUseNormalMap > 0.5`
  branch): `t = uTime * 0.5`; bigWave
  `uWaveDir1 * t * 0.055`; littleA `uWaveDir2 * t * 0.13`;
  littleB `uWaveDir1 * t * 0.1`; six fetches, each layer
  mixed current/next by `uWaterBlend`, combined
  `(wave1 + wave2 * 0.4 + wave3 * 0.6) * 0.5`.
- F95-3: the trunk renderer sets exactly three
  parameters from the resolver (`WaterPrimRenderer.kt`:
  `uTime` via `scaledTime` at :422, `uWaveDir1` at :425,
  `uWaveDir2` at :426) — the macOS seam mirrors that
  call site in `MacWaterPrimUniforms.make` (cycle 94),
  and this cycle's contract is the material side of
  those same three parameters.
- F95-4: the analytic fallback's phase uses uTime only
  (`arg = dot(direction, vWorld.xy) * frequency + uTime * phase[i]`,
  `.mat` else-branch) — W/O are absent by construction,
  and the direction tables are the fixed
  `uDirection01/23` (`MacWaterPrimUniforms.waveDirection01/23`),
  not the description's wave directions.
- F95-5: the 10-test count correction stands (F94-2) —
  no new trunk test exists for the consumer; Part W's
  five consumer vectors are transliterations of the
  cycle-95 brief's contracts against the scroll
  computation, not trunk tests, and are labelled so.
- F95-6: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional
  on Joe's go-ahead. This cycle builds on the synced
  tree, not on it.
- F95-7: disk 53 GB free at cycle start and end — BELOW
  the 55 GB floor; source-only, no downloads; already
  reported once — do not re-report.
- F95-8: the FIXED vectors file still cannot run
  end-to-end in this environment (F94-8): its Parts A–D
  and I read trunk refs from `/tmp/c80-ref/android` and
  `/tmp/c81-ref/android`, wiped from the 512 MB tmpfs.
  Part W was verified standalone — the exact Part W
  code, run through a throwaway harness (`/tmp/c95-partW-harness.py`,
  deleted with the run) that supplies the file's own
  shared helpers — 69 passed, 0 failed. The durable fix
  (move the c80/c81 refs into `hidden_files/`) still
  belongs to the Apple loop.

### Base follow-ups (cycle 95, not landed)

- BF-95-1: the material consumer contract belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when the Filament water material
  lands there (the trunk's `water.mat` is the source;
  the scroll recipe — three coefficients, `t = uTime * 0.5`,
  the analytic-fallback boundary — must be satisfied
  verbatim by any base-side material; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).

## Cycle 96 — T turbulence consumer: Filament material consumer spec + per-sync feed (2026-12-03)

Target: Android `20ed5243` ("feat(app): Killer Frost water
prims — T turbulence on prim water", parent `1e424b26`,
tree `5f55d3f4`, committed 2026-12-03T09:45:26Z =
03:45:26 CST; 5 files +131/−7), read in full from the
GitHub API by the macOS leg itself — never briefed from a
summary alone; refs in `hidden_files/c96-ref-android/`
(commit JSON, `water.mat` blob `8f354694` (19,686 B),
`WaterPrimRenderer.kt` blob `165842ea` (26,760 B),
`WaterPrimRender.kt` blob `4baba386` (24,945 B),
`WaterTurbulenceMaterialTest.kt` blob `a87a1325`
(4,402 B, new) — all four blob SHAs recomputed with
`git hash-object` and matching the API-reported SHAs
exactly; the parent tree `976bd7b6` was read the same
way to prove `water.mat` CHANGED, `293ad0ba` (17,743 B)
→ `8f354694`). CI NOTE (session 314): BOTH CI run #42
and Publish run #65 FAILED on `20ed5243` — no
v2.0.0.65; latest release still v2.0.0.64. Recorded
here; NOT diagnosed or re-landed by this cycle.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form; the
XR push is untouched. This cycle is the T CONSUMER: the
material-side contract the future Filament water
material must satisfy, PLUS the per-sync feed through
the cycle-94 seam — it does NOT fold in the O87-1
world-view wiring, which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterTurbulenceContract.swift` (new) —
  the pure-model consumer contract for the T key:
  uniform name + type + range + default (`uTurbulence`
  float, 0-1, default 0), the (1 + T) boost on the
  0.4/0.6 small-wave weights in the normal-mapped path
  (`wavef = (wave1 + wave2 * 0.4 * (1 + T) + wave3 *
  0.6 * (1 + T)) * 0.5`), the (1 + T) analytic slope in
  the fallback (`slope *= 1.0 + uTurbulence`, before the
  normal is built), the T = 0 identity pin, the
  exclusions (region water never sets it, underwater.mat
  and the walls do not consume it), and the pure
  `boostFactor(turbulence:)` + `smallWaveWeights(turbulence:)`
  + `combinedField(wave1:wave2:wave3:turbulence:)`
  + `scaledSlope(_:turbulence:)` + `feedValue(turbulence:)`.
  No Filament, no Metal — pure model, no live surface touched.
- `Linkpoint/MacWaterPrimRenderer.swift` — the seam now
  carries T: `MacWaterPrimUniforms.turbulence: Float`
  (new field), set in `make()` as
  `turbulence: p.turbulence ?? 0` (the macOS shape of the
  trunk's `p.turbulence ?: 0f`), plus doc-only notes
  (header, field comment, backend-protocol
  `applyWaterPrimUniforms` paragraph) citing the
  contract (trunk `water.mat` blob `8f354694`).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...107`, next after cycle 95's `...106`).

### Decisions (cycle 96)

- D96-1: the (1 + T) boost is RELATIVE, not uniform —
  the trunk's choice (the spec gives the key and range
  but no formula): a uniform scale of the wave field
  would be normalised away by `normalize(wavef)`, so T
  sits on the 0.4/0.6 small-wave weights. At T = 0 the
  weights are today's 0.4/0.6 exactly; at T = 1 the
  small waves count double. The surface normal, the IBL
  normal, and the glint (`radianceScale` from
  `normalize(wavef)`) all move with T because they all
  derive from wavef; the per-layer fresnel uses the RAW
  layers, so it does NOT move with T.
- D96-2: the analytic fallback scales its slope by the
  same (1 + T) factor, after the wave loop and before
  the normal is built — scaling the slope changes the
  normal's direction (slope vs the fixed 1.0 z), so it
  survives the `normalize()`, unlike a uniform scale of
  the final normal. T = 0 leaves today's slope untouched.
  The fallback's phase still uses uTime only (the cycle-95
  boundary stands: W/O never enter the fallback).
- D96-3: the contract is pure model, not a material — no
  `.mat` / `.filamat` lands in mac-seed this cycle. The
  backend applies the contract verbatim when the world
  view brings a material (O87-1); until then it is a
  compile-checked spec, never faked as a live material.
- D96-4: the seam carries T as a non-optional `Float`,
  `p.turbulence ?? 0` — the macOS shape of the trunk's
  per-sync `mi.setParameter("uTurbulence", p.turbulence
  ?: 0f)`. The parse already clamped T 0...1
  (`MacWaterPrim.swift`, `case "T"`) and the params
  already carried it (`MacWaterPrimRender.swift`,
  `turbulence: Float?` + passthrough); the seam was the
  only missing hop, so this cycle closes it rather
  than leaving the feed as an open item. The backend
  protocol already takes the whole uniforms struct, so
  the backend gets T the moment it applies the struct.
- D96-5: the exclusions are hard rules, not guidelines
  — region water NEVER sets `uTurbulence` (the trunk's
  only set site in `20ed5243` is the prim-water one),
  `underwater.mat` does NOT consume it (no wave terms),
  the walls do NOT consume it (they are `prim_blend`
  entities, not water-material instances). The proof is
  the 3-read count: `uTurbulence` is read exactly three
  times in `water.mat`, all in the surface wavef/slope
  lines.

### Divergences (cycle 96)

- D-96-1: renderer still a pure model + command seam, no
  Filament entity and no water.mat on macOS yet (O87-1)
  — the contract is the spec the future material must
  satisfy, not a material.
- D-96-2: no live caller feeds a real T key yet
  (O94.4) — no world view feeding supplies; the
  contract is the spec both the caller and the backend
  must satisfy when it lands.
- D-96-3: macOS clamps T at parse (0...1,
  `MacWaterPrim.swift`); NO clamp was observed at the
  trunk's apply site in the fetched blobs — the trunk
  passes `p.turbulence ?: 0f` straight through. The
  macOS clamp is macOS-side enforcement of the spec
  0–1 range, not a trunk claim; the parse site that
  produces `settings.turbulence` was not in this
  commit's diff and was not fetched.
- D-96-4: the trunk's `water.filamat` (binary) was NOT
  fetched or verified this cycle (`gh_file.py` decodes
  text only) — the `.mat` source is the contract's
  source, and the `.filamat` is a build artifact of it.
  The trunk test pins the `.mat` only.

### Findings (cycle 96)

- F96-1: `water.mat` CHANGED in `20ed5243` — proven,
  not assumed: the parent tree `976bd7b6` (commit
  `1e424b26`) lists `materials/water.mat` blob
  `293ad0ba` (17,743 B); the `20ed5243` tree lists
  blob `8f354694` (19,686 B). The trunk's T commit
  changes the shader (+28/−2).
- F96-2: the wavef recipe verbatim (`.mat` fragment,
  `uUseNormalMap > 0.5` branch): `vec3 wavef = (wave1
  + wave2 * 0.4 * (1.0 + materialParams.uTurbulence)
  + wave3 * 0.6 * (1.0 + materialParams.uTurbulence))
  * 0.5;` and the analytic slope line `slope *= 1.0 +
  materialParams.uTurbulence;` placed AFTER the wave
  loop and BEFORE `normal = normalize(vec3(-slope *
  uNormalScale, 1.0));` — ordering verified by index
  in the fetched blob.
- F96-3: the trunk renderer sets exactly one new
  parameter from the params (`WaterPrimRenderer.kt:435`,
  `mi.setParameter("uTurbulence", p.turbulence ?: 0f)`,
  unconditional per sync) — the macOS seam mirrors
  that call site in `MacWaterPrimUniforms.make` (cycle
  96, `turbulence: p.turbulence ?? 0`), and this
  cycle's contract is the material side of that same
  parameter. The params passthrough
  (`WaterPrimRender.kt:103` field + `:489`) is the
  trunk's `turbulence = settings.turbulence`.
- F96-4: the trunk test is 4/4
  (`WaterTurbulenceMaterialTest`: `turbulenceUniformDeclared`,
  `normalPathBoostsSmallWavesRelatively`,
  `analyticPathScalesSlope`,
  `turbulenceReadInExactlyThreePlaces`) — pinned as
  source text, not run (no JVM here). The 3-read count
  is the exclusions' proof (F96-5).
- F96-5: the exclusions verified — region water: the
  commit's only `setParameter("uTurbulence", ...)` is
  the prim-water one, and `EnvironmentRenderer` is
  untouched by the commit; underwater.mat: the c95
  blob `dabd483f` contains no `uTurbulence` (grep clean)
  and the commit does not touch it; walls: the
  finite-box side walls are `prim_blend` entities
  (cycle 88), not water-material instances.
- F96-6: CI NOTE (session 314) — CI run #42 and Publish
  run #65 BOTH FAILED on `20ed5243`; no v2.0.0.65, latest
  release still v2.0.0.64. Recorded, NOT diagnosed, NOT
  re-landed by this cycle.
- F96-7: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional
  on Joe's go-ahead. This cycle builds on the synced
  tree, not on it.
- F96-8: disk 53 GB free at cycle start — BELOW the
  55 GB floor; source-only, no downloads; already
  reported once — do not re-report.
- F96-9: the FIXED vectors file still cannot run
  end-to-end in this environment (F94-8): its Parts A–D
  and I read trunk refs from `/tmp/c80-ref/android` and
  `/tmp/c81-ref/android`, wiped from the 512 MB tmpfs.
  Part X was verified standalone — the exact Part X
  code, run through a throwaway harness
  (`/tmp/c96-partX-harness.py`, deleted with the run)
  that supplies the file's own shared helpers — 53
  passed, 0 failed. The durable fix (move the c80/c81
  refs into `hidden_files/`) still belongs to the Apple loop.

### Base follow-ups (cycle 96, not landed)

- BF-96-1: the T consumer contract belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when the Filament water material
  lands there (the trunk's `water.mat` is the source;
  the (1 + T) small-wave boost, the (1 + T) analytic
  slope, the T = 0 identity, and the exclusions must be
  satisfied verbatim by any base-side material; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).

## Cycle 97 — Analytic four-wave fallback port: Filament material contract (2026-12-03)

Target: Android `20ed5243` — the SAME trunk commit as
cycle 96 ("feat(app): Killer Frost water prims — T
turbulence on prim water", parent `1e424b26`, tree
`5f55d3f4`, committed 2026-12-03T09:45:26Z = 03:45:26
CST; 5 files +131/−7), read in full from the GitHub API
by the macOS leg itself — never briefed from a summary
alone; refs in `hidden_files/c96-ref-android/` (commit
JSON, `water.mat` blob `8f354694` (19,686 B),
`WaterPrimRenderer.kt` blob `165842ea` (26,760 B),
`WaterPrimRender.kt` blob `4baba386` (24,945 B),
`WaterTurbulenceMaterialTest.kt` blob `a87a1325`
(4,402 B, new) — all four blob SHAs recomputed with
`git hash-object` and matching the API-reported SHAs
exactly; the parent tree `976bd7b6` was read the same
way to prove `water.mat` CHANGED, `293ad0ba` (17,743 B)
→ `8f354694`). RESTRICTION (s287): PR #6's merge
`9d206282` was NOT fetched, checked out, read, or
mirrored in any form; the XR push is untouched. This
cycle is the D96-3 ANALYTIC FALLBACK PORT: the Windows
bridge has NO analytic fallback at all (cycle-96
finding D96-3), so this cycle pins the fallback's
contract on the macOS side — the four-wave tables +
the slope loop + the footprint fade + the analytic
fresnel, around the cycle-96 (1 + T) factor — for the
`uUseNormalMap <= 0.5` path. It does NOT fold in the
O87-1 world-view wiring, which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterAnalyticFallbackContract.swift`
  (new) — the pure-model contract for the analytic
  four-wave fallback: uniform names + types
  (`uFrequency` / `uPhase` / `uAmplitude` /
  `uDirection01` / `uDirection23` float4, `uTime` /
  `uPixelAngle` / `uNormalScale` / `uFresnelScale` /
  `uFresnelOffset` float), the wave tables (the same
  constants `MacWaterPrimUniforms` already carries —
  the vectors check the two copies are equal), the
  footprint formula (`distanceToCamera * uPixelAngle /
  max(viewDir.z, 0.1)`), the per-wave fade (`clamp(1 -
  footprint * frequency / 3.14159, 0, 1)`), the slope
  loop (`arg = dot(direction, vWorld.xy) * frequency +
  uTime * phase`, `slope += direction * amplitude *
  frequency * cos(arg) * weight`), the (1 + T) factor
  (via the cycle-96 `MacWaterTurbulenceContract
  .scaledSlope`, not re-spelled), the surface normal
  (`normalize(vec3(-slope * uNormalScale, 1.0))`,
  `normalIbl = normal`), the analytic fresnel (`cosV`,
  `f1`, `reflectance = clamp(f1 * f1 * 4, 0, 1)`,
  `radianceScale = 1.0`), and the wake exclusion
  (`applyWakeSlope`, after both branches, NEVER scaled
  by T). Pure functions + constants, no Filament, no
  Metal — pure model, no live surface touched.
- `Linkpoint/MacWaterPrimRenderer.swift` — doc-only
  notes (header paragraph + wave-table comment)
  citing the new contract (trunk `water.mat` blob
  `8f354694`); no behaviour change — the uniforms
  already carried the tables since cycle 87.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...108`, next after cycle 96's `...107`).

### Decisions (cycle 97)

- D97-1: the fallback contract pins the `.mat`
  literal 3.14159, not Double.pi — the footprint-fade
  divisor in the weight formula is the literal the
  trunk shader spells, so a re-spelling cannot move
  the fade by a rounding. The weight is 1 while the
  wave is longer than two footprints, falling linearly
  to 0 at the aliasing limit (`footprint * frequency
  == PI`); the comment at water.mat:231-233 is the
  reason (a shorter wave would alias into speckle).
- D97-2: the (1 + T) factor is NOT re-spelled in this
  contract — `analyticSlope` calls the cycle-96
  `MacWaterTurbulenceContract.scaledSlope`, so the
  factor has exactly one spelling on macOS. The
  ordering is the trunk's: loop first, scale second,
  normal third.
- D97-3: the wake exclusion is a hard rule, not a
  guideline — the wake slope is accumulated BEFORE
  the branch (`displacerCut` calls, water.mat:148-152)
  but applied AFTER it (water.mat:258-260), so it
  perturbs the surface normal and the IBL normal
  identically in both paths, and T never touches it.
  A material that scaled the wake by (1 + T) would
  contradict the trunk shader. The contract's
  `applyWakeSlope` takes both normals and returns
  both, with a zero wake returning both untouched.
- D97-4: the analytic fresnel is NOT the normal-mapped
  path's fresnel — the normal-mapped path uses a
  per-layer fresnel from the RAW wave layers
  (`wave1`/`wave2`/`wave3`, `df3`), while the fallback
  computes `f1` from the built normal and the view
  direction, with a flat `radianceScale = 1.0`. The
  two fresnels must never be mixed: a material that
  applied the per-layer fresnel to the fallback (or
  vice versa) would contradict the trunk shader.
- D97-5: the contract is pure model, not a material —
  no `.mat` / `.filamat` lands in mac-seed this cycle
  (D96-3 stands). The backend applies the contract
  verbatim when the world view brings a material
  (O87-1); until then it is a compile-checked spec,
  never faked as a live material.

### Divergences (cycle 97)

- D-97-1: renderer still a pure model + command seam, no
  Filament entity and no water.mat on macOS yet (O87-1)
  — the contract is the spec the future material must
  satisfy, not a material.
- D-97-2: no live caller feeds a real fallback path yet
  (O94.4) — no world view feeding supplies; the
  contract is the spec both the caller and the backend
  must satisfy when it lands. The per-sync uniforms
  already carry everything the fallback needs
  (`uTime` S-scaled, `uPixelAngle`, the wave tables,
  `uFresnelScale` / `uFresnelOffset`, `uTurbulence`) —
  the backend's job is only to apply them onto the
  instance, per sync.
- D-97-3: the wave tables are pinned twice on macOS
  (`MacWaterPrimUniforms` since cycle 87, this
  contract since cycle 97) — the vectors check the two
  copies are equal, so they cannot drift; the
  duplication is deliberate (supply vs contract),
  not an oversight.
- D-97-4: the trunk's `water.filamat` (binary) was NOT
  fetched or verified this cycle (`gh_file.py` decodes
  text only) — the `.mat` source is the contract's
  source, and the `.filamat` is a build artifact of it
  (D-96-4 stands).

### Findings (cycle 97)

- F97-1: the fallback is water.mat:220-254, verbatim
  (the `else` branch of the `uUseNormalMap > 0.5`
  test): the four `direction[i]` assignments from
  `uDirection01`/`uDirection23`, the footprint line,
  the four-iteration slope loop, the `slope *= 1.0 +
  materialParams.uTurbulence;` line AFTER the loop and
  BEFORE `normal = normalize(vec3(-slope *
  uNormalScale, 1.0));`, `normalIbl = normal`, and the
  analytic fresnel (`cosV`, `f1`,
  `reflectance = clamp(f1 * f1 * 4.0, 0.0, 1.0)`,
  `radianceScale = 1.0`) — ordering verified by index
  in the fetched blob.
- F97-2: the wave tables are `WaterPrimRenderer.kt:312-317`
  (`setParameter("uFrequency", 17.951958f, 12.566371f,
  8.975979f, 15.707963f)`, `uPhase` (1.73, 0.64, 1.27,
  0.9), `uAmplitude` (0.5, 0.5, 0.3, 0.4),
  `uDirection01` (1, 0.3, 0.4, 0.75), `uDirection23`
  (-0.5, 0.7, 0.63, -0.3), `uNormalScale` 0.06) — from
  the web renderer's WATER_WAVES in sky.ts, the same
  constants EnvironmentRenderer sets on the region
  water instance (trunk comment at :311-312). The
  direction unpacking is (1, 0.3), (0.4, 0.75),
  (-0.5, 0.7), (0.63, -0.3).
- F97-3: the wake exclusion verified at source level —
  `wakeSlope` is accumulated by the `displacerCut`
  calls (water.mat:148-152) and applied at :258-260,
  AFTER the `if`/`else` closes; the T scaling lives
  INSIDE the `else` branch only, so no T factor can
  reach the wake. The `if (wakeSlope.x != 0.0 ||
  wakeSlope.y != 0.0)` gate means a zero wake leaves
  both normals untouched.
- F97-4: the parameter block (water.mat:34-47) declares
  `uFresnelScale` / `uFresnelOffset` (float),
  `uPixelAngle` / `uNormalScale` (float), and the five
  float4 tables — all five tables are float4, not
  float3; the directions pack as (x, y) pairs in two
  float4s, not four float2s.
- F97-5: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` — not
  pushed, not self-approved, recovery still conditional
  on Joe's go-ahead. This cycle builds on the synced
  tree, not on it.
- F97-6: disk 53 GB free at cycle start — BELOW the
  55 GB floor; source-only, no downloads; already
  reported once — do not re-report.
- F97-7: the FIXED vectors file still cannot run
  end-to-end in this environment (F94-8): its Parts A–D
  and I read trunk refs from `/tmp/c80-ref/android` and
  `/tmp/c81-ref/android`, wiped from the 512 MB tmpfs.
  Part Y was verified standalone — the exact Part Y
  code, run through a throwaway harness
  (`/tmp/c97-partY-harness.py`, deleted with the run)
  that supplies the file's own shared helpers — 59
  passed, 0 failed. The durable fix (move the c80/c81
  refs into `hidden_files/`) still belongs to the Apple loop.
- F97-8: no new trunk test exists for the fallback —
  the vectors are brief contracts, labelled so. The
  trunk's `WaterTurbulenceMaterialTest` 4/4 (cycle 96)
  pins the (1 + T) factor the fallback reuses, not the
  fallback itself.

### Base follow-ups (cycle 97, not landed)

- BF-97-1: the analytic fallback contract belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when the Filament water material
  lands there (the trunk's `water.mat` is the source;
  the wave tables, the footprint fade, the slope loop,
  the (1 + T) factor, the analytic fresnel, and the
  wake exclusion must be satisfied verbatim by any
  base-side material; base-seed untouched, U-67 in
  flight, NO WORK-QUEUE claim).

## Cycle 104 — Mesh/sculpt prim supply: LlMesh→PrimMesh (2026-12-03)

Target: Android `3b0b7c70` ("feat(app): Killer Frost
water prims — mesh/sculpt prim supply (LlMesh→
PrimMesh)", parent `1e778827`, tree `53e2d24d`,
committed 2026-12-03T14:15:41Z = 08:15:41 CST; 4
files +200/−34: `WorldRenderer.kt` +22/−9,
`PrimVolume.kt` +52/−0, `WaterPrimRender.kt` +25/−16,
`WaterPrimRenderTest.kt` +101/−9), read in full from
the GitHub API by the macOS leg itself — never briefed
from a summary alone; refs in `hidden_files/
c104-ref-android/` (commit JSON, `WorldRenderer.kt`
blob `3ed79322` (118,067 B), `PrimVolume.kt` blob
`60d059b5` (21,214 B), `WaterPrimRender.kt` blob
`66ffb182` (25,650 B), `WaterPrimRenderTest.kt` blob
`cd79d4a9` (27,883 B) — blob SHAs recomputed with
`git hash-object` and matching the API-reported file
list; the commit was re-read a second time through
`gh_commit.py` and agrees on sha / parent / tree /
files / stats). RESTRICTION (s287): PR #6's merge
`9d206282` was NOT fetched, checked out, read, or
mirrored in any form; the XR push is untouched. This
cycle is the MESH/SCULPT SUPPLY PORT: sculpt-map and
mesh prims stop returning NotWater — the app resolves
the prim's asset through the cached, request-once
fetchers and hands `planFor` the triangulated mesh,
so the per-face surface test works per triangle. It
does NOT fold in the O87-1 world-view wiring, which
stays a separate chunk.

### What landed

- `Linkpoint/MacWaterPrimMesh.triangulated()` (in
  `MacWaterPrimRender.swift`) — the Swift mirror of
  trunk `PrimMesh.triangulated()`: one face per
  triangle, each with a fresh sequential faceIndex and
  indices (0, 1, 2); triangles with an out-of-range
  index are dropped, degenerate triangles kept; skin
  data dropped (bind pose). Uvs are NOT copied — the
  macOS face carries no uvs (D104-1).
- `Linkpoint/MacWaterPrimRender.swift` — the cycle-87
  sculpt guard is GONE from `planFor` (trunk
  `7e523fd1`'s gate lifted, same as the trunk's);
  only the finite-box rule stays parametric
  (`!hasSculpt && isUntorturedBox && isYawOnly`).
  `MacWaterPrimObject` gains `sculptAssetId` /
  `sculptType` (trunk `SculptInfo`); the `.notWater`
  doc and the `.water` surface-indices doc now say
  triangle ids for the triangulated supply.
- `Linkpoint/MacWaterPrimMeshSupply.swift` (new) — the
  supply seam: the trunk's `cpuFacesForPick` +
  `syncWaterPrims` mesh-selection branch, translated.
  Mesh prims (type 5) resolve through the cached,
  request-once `MacMeshFetcher` at the
  distance-appropriate LOD
  (`MacMeshLod.selectLodName`, radius
  `0.5 * scale.length()` — trunk `meshRadius`,
  verbatim); sculpt-map prims (types 1–4) resolve
  through the cached single grid face under
  `"assetId:type"` (cap 64). Both paths triangulate.
  Nil while the asset downloads — the prim plans on a
  later sync. The two decode steps are injected
  closures (D104-2): the base `LlMesh` decode /
  `Sculpt.build` plugs the session cycle supplies when
  they land.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `meshSupply` (nil until wired) +
  `planWithSupply(for:settings:parametricMesh:
  distance:)` (nil = plan on a later sync; caches
  nothing, bumps no version) + `clear()` dropping
  the supply's sculpt-face cache with the plan cache.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...109`, next after cycle 97's `...108`).

### Decisions (cycle 104)

- D104-1: `triangulated()` drops uvs — the macOS face
  has carried no uvs since cycle 85, and nothing in
  the decision or draw half reads a face's uvs
  (`surfaceFootprint` walks positions + indices,
  `wallGeometry` computes its own uvs). Adding a uvs
  field to the face would touch every construction
  site for a value no consumer reads; the drop is
  recorded as a divergence (D-104-2), not hidden.
- D104-2: the supply's two decode steps are injected
  closures (`MeshFacesProvider` / `SculptFaceProvider`),
  not methods — the shell has no `LlMesh` decode and
  no `SculptFetcher` yet, so the class owns only the
  request-once guard, the LOD selection, the
  sculpt-face cache, and the triangulation. This is
  the `MacMeshFetcher` Decoder precedent, not a new
  pattern: the session cycle plugs the base decode /
  `Sculpt.build` in once, in one place.
- D104-3: the mesh branch ignores `request`'s return
  and lets the provider decide, exactly like the
  trunk's mesh branch (which calls `meshes.request`
  then `peek`); the sculpt branch returns nil when
  its provider returns nil. Both spellings mean the
  same thing — "still downloading" — and the asymmetry
  is the trunk's, mirrored, not invented.
- D104-4: the sculpt-face cache evicts in insertion
  order, not LRU (the trunk's `LinkedHashMap` is
  access-ordered). A sculpt face re-builds cheaply
  from its cached image, so recency buys nothing;
  the cap (64) is the trunk's number.
- D104-5: `planWithSupply` returning nil caches
  nothing and bumps no `planVersion` — the next sync
  re-offers the prim, and no observer refreshes for a
  plan that does not exist yet.
- D104-6: the finite-box rule checks `!hasSculpt`
  only — `hasSculpt` subsumes `isMesh` (any sculpt
  type 1–5), so one check covers both, and the
  trunk's `obj.sculpt == null` is the same single
  check in its spelling.

### Divergences (cycle 104)

- D-104-1: no `LlMesh` decode and no `SculptFetcher`
  on macOS yet — the supply is seam + cache +
  triangulation, and the two providers are plugs the
  session cycle supplies when the base export /
  K-U69-1 lands (BF-104-1, BF-104-2). Until then a
  sculpt prim plans on a later sync, never as
  parametric water — the gap is explicit in the code
  (`meshSupply` nil → `planWithSupply` nil), never
  papered over.
- D-104-2: `triangulated()` drops uvs (D104-1) — the
  trunk copies them; the macOS face has no field for
  them. No water consumer reads face uvs, so the
  decision and the draw half are unaffected.
- D-104-3: no live caller drives the supply yet
  (O87-1) — no world view feeding supplies, no
  reconcile calling `planWithSupply`; the supply +
  adapter seam are the spec both must satisfy when
  they land. The per-sync cadence the caller must use
  is pinned in the method doc (re-invoke every
  object sync, like the trunk's `syncWaterPrims`).
- D-104-4: `meshRadius` is the trunk's scale-based
  radius (`0.5 * scale.length()`), not the mesh's own
  bounds radius — the trunk uses the same scale-based
  radius for the LOD selection, so the mirror is
  verbatim, not an approximation.

### Findings (cycle 104)

- F104-1: the trunk commit pins (F104-1 in the
  vectors): sha `3b0b7c70`, parent `1e778827`, tree
  `53e2d24d`; 4 files, `WorldRenderer.kt` +22/−9,
  `PrimVolume.kt` +52/−0, `WaterPrimRender.kt` +25/−16,
  `WaterPrimRenderTest.kt` +101/−9; message verified
  verbatim by two independent API reads.
- F104-2: `triangulated()` is the trunk's code
  verbatim except the uvs: per-face index fallback to
  vertex order, step-3 walk, out-of-range drop,
  sequential ids from 0, `intArrayOf(0, 1, 2)` —
  all mirrored; the trailing 1–2 indices of a face
  whose index count is not a multiple of 3 are
  dropped by the same `while i + 2 < count` guard.
- F104-3: the trunk test's `boxObj` is scale (2, 4,
  1), position (10, 20, 30), identity rotation,
  default params — so the level is 30.5, the
  displacer rect is x 9..11, y 18..22, z 29.5..30.5,
  the top face holds 2 triangles, and the footprint
  is 6 vertices. The vectors transliterate all six
  new trunk test contracts against these numbers.
- F104-4: `cpuFacesForPick` (`WorldRenderer.kt:591-
  611`) is the supply's source shape: avatar /
  non-PRIM → nil; sculpt-map → cache `"asset:type"`,
  `request` checked, `Sculpt.build(image, type)`,
  single face cached; mesh → `request`, LOD from
  `meshRadius`, `peek` faces; parametric →
  `WorldPicker.primFaces(params)`. The macOS supply
  mirrors the sculpt and mesh branches; the
  parametric branch stays the caller's mesh (the
  adapter owns no `PrimVolume.build`).
- F104-5: `meshRadius` is `0.5f * o.scale.length()`
  (`WorldRenderer.kt:1536`) — half the scale
  vector's length, not half the longest axis.
- F104-6: `Sculpt.build(image, sculptType)` lives in
  base `Sculpt.kt:18` and returns a single `MeshFace`
  grid — the "single grid face spans the whole shape"
  claim in the trunk message is the base code, not a
  comment. The sculpt provider plug is that function
  plus the image fetch.
- F104-7: the cycle-88 record commit `c40ef47` is STILL
  stranded locally on branch `stranded-c88-record` —
  not pushed, not self-approved, recovery still
  conditional on Joe's go-ahead. This cycle builds on
  the synced tree, not on it.
- F104-8: disk 53 GB free at cycle start — BELOW the
  55 GB floor; source-only, no downloads; already
  reported once — do not re-report.
- F104-9: the FIXED vectors file still cannot run
  end-to-end in this environment (F97-7 stands): its
  Parts A–D and I read trunk refs from
  `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part Z was verified
  standalone — the exact Part Z code, run through a
  throwaway harness (`/tmp/c104-partZ-harness.py`,
  deleted with the run) that supplies the file's own
  shared helpers — 57 passed, 0 failed. TRAP found
  and fixed in the harness: extracting `_strip_swift`
  by "def to next `# ----` marker" also sweeps in
  Part I's trailing balance loop (15 check() calls),
  inflating the count by 15 (the first run read 72
  before the fix); the harness now stops at the
  function's end. The same fixed harness re-ran Part
  Y: 57 passed, 2 failed — both failures are this
  cycle's expected staleness (Y5c ...109 now claimed,
  Y5d 173 → 174 files), so cycle 97's reported "59
  passed" stands verified, not inflated. The durable
  fix (move the c80/c81 refs into `hidden_files/`)
  still belongs to the Apple loop.
- F104-10: the trunk's `WaterPrimRenderTest` is 39/39
  (6 new, 2 removed) on the trunk's word — unverified
  until a device/CI run proves it (the commit message
  says so itself). The macOS vectors transliterate
  the 6 new contracts in Python against the Swift
  logic; they are not a substitute for the trunk's
  run, and the macOS side has no Xcode compile either
  (O85-1).

### Base follow-ups (cycle 104, not landed)

- BF-104-1: the mesh/sculpt supply belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when the asset fetchers land there
  (the `LlMesh` decode, `Sculpt.build`, and a
  `SculptFetcher` beside `MeshFetcher`; the trunk's
  `cpuFacesForPick` is the shape to port; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).
- BF-104-2: `MacDecodedMesh` needs faces — the base
  `LlMesh.Decoded` export must carry the face list
  (not just lod + faceCount) before the mesh provider
  plug can be replaced by a real `peek`; until then
  the provider closure is the decode seam.

## Cycle 105 — Y dynamic waves: the wave-time gate (2026-12-03)

Target: Android `e32ae6d3` ("feat(app): Killer Frost
water prims — Y dynamic waves freeze the wave field",
parent `3b0b7c70`, tree `7984769a`, committed
2026-12-03T15:22:38Z = 09:22:38 CST; 7 files +167/−10:
`water.filamat` (binary), `EnvironmentRenderer.kt`
+8/−0, `WaterPrimRenderer.kt` +7/−2,
`WaterDynamicWavesMaterialTest.kt` +111/−0 (new),
`WaterNormalMapTest.kt` +3/−2, `WaterPrimRender.kt`
+4/−2, `materials/water.mat` +15/−3), read in full from
the GitHub API by the macOS leg itself — never briefed
from a summary alone; refs in `hidden_files/
c105-ref-android/` (commit JSON,
`water.mat` blob `781e1434` (21,397 B),
`EnvironmentRenderer.kt` blob `cff4f24a` (45,733 B),
`WaterPrimRenderer.kt` blob `275644ab` (27,386 B),
`WaterPrimRender.kt` blob `34a5df4e` (25,769 B),
`WaterDynamicWavesMaterialTest.kt` blob `7ef32320`
(5,558 B), `WaterNormalMapTest.kt` blob `d717c4a3`
(6,032 B), plus the parent `water.mat` blob `8f354694`
(19,686 B, the cycle-96 blob) proving the old lines —
blob SHAs recomputed with `git hash-object` and matching
the API-reported file list). RESTRICTION (s287): PR #6's
merge `9d206282` was NOT fetched, checked out, read, or
mirrored in any form; the XR push is untouched. This
cycle is the Y GATE PORT: the description's Y key freezes
the wave field — the wave time in BOTH water.mat paths is
gated by `uDynamicWaves`, so Y = 0 holds a static snapshot
of the wave pattern while the displacer wake keeps
animating (it reads raw uTime). It does NOT fold in the
O87-1 world-view wiring, which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterDynamicWavesContract.swift` (new) —
  the Filament material-side consumer contract for Y: the
  uniform declaration (`{ type : float, name :
  uDynamicWaves, default : 1.0 }`, declared after
  `uTurbulence`, last in the block), the normal-mapped
  wave-time gate (`t = uTime * 0.5 * uDynamicWaves`),
  the analytic phase gate (`arg = ... + uTime *
  uDynamicWaves * phase[i]`), the wake exclusion (call
  sites pass raw uTime), the region-water pin (instance
  sets 1 explicitly at creation), the underwater/walls
  exclusions, the Y = 1 identity, and the pure helpers
  (`gatedWaveTime`, `gatedPhase`, `feedValue`).
- `Linkpoint/MacWaterPrimRenderer.swift` —
  `MacWaterPrimUniforms` gains `dynamicWaves: Float`, fed
  per sync in `make` as `p.dynamicWaves == false ? 0 : 1`
  (the macOS shape of the trunk's
  `if (p.dynamicWaves == false) 0f else 1f`); the backend
  protocol's `applyWaterPrimUniforms` doc now says
  `uniforms.dynamicWaves` goes onto `uDynamicWaves`
  every sync; the header records the cycle-105 landing.
- `Linkpoint/MacWaterPrimMaterialContract.swift` — the
  cycle-95 scroll computation now carries the gate: the
  doc says `t = uTime * 0.5 * uDynamicWaves`, and
  `scrollOffset` / `scrollCoordinates` take
  `dynamicWaves: Float = 1` (default 1 = today's scroll,
  so no existing caller changes behaviour). This mirrors
  the trunk's own `WaterNormalMapTest` update in
  `e32ae6d3`, which re-pins the phase-time assertion to
  the gated line.
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  region-water creation-time rule: the backend sets
  `uDynamicWaves` to 1 explicitly when it creates the
  region water instance
  (`MacWaterDynamicWavesContract.regionWaterDynamicWaves`),
  rather than relying on the `.mat` default.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file wired
  in (id `...110`, next after cycle 104's `...109`).

### Decisions (cycle 105)

- D105-1: Y gets its own contract file, following the
  cycle-96 (T) precedent — the gate is pinned once, in
  the file that owns the uniform, and the cycle-95
  material contract is touched only where the trunk
  itself changed the shared line (the wave-time line
  the trunk's `WaterNormalMapTest` re-pins).
- D105-2: the region-water pin is a backend creation-time
  rule, not a Swift seam — macOS has no region-water
  material-instance creation site in Swift yet (the
  instance is owned by the future world-view backend),
  so the contract carries the constant
  (`regionWaterDynamicWaves` = 1) and
  `MacEnvironmentRenderer.swift` (the region-water file)
  records the rule. The resulting instance state is the
  trunk's creation-time set, verbatim.
- D105-3: the cycle-94 "R/D/P/T/C/V/Y pass through"
  comment in `MacWaterPrimRender.swift` is left
  untouched — the cycle-96 precedent (Part W's W3e pins
  it still saying that after T landed). The comment
  records the cycle-94 state; per-key consumption is
  documented in each key's contract file.
- D105-4: the trunk's `WaterDynamicWavesMaterialTest`
  5/5 is pinned as source text, not run — there is no
  JVM here, and the macOS vectors transliterate the
  gate in Python against the Swift logic instead.
- D105-5: no new open item for the Y feed — the parse
  (`case "Y"`, cycle 85) and the passthrough
  (`ResolvedWaterParams.dynamicWaves`, cycle 85) already
  existed; this cycle only completes the consumer half.
  The material landing (O95-1) is updated to carry the
  gate instead.

### Divergences (cycle 105)

- D-105-1: macOS holds no `water.mat` / `.filamat` — the
  gate exists as the contract + the per-sync uniform
  feed, never faked as a live material (O87-1).
- D-105-2: the region-water pin has no Swift creation
  site to land in — it is a backend rule (D105-2),
  where the trunk sets it in `EnvironmentRenderer`
  beside the other region-water parameters.
- D-105-3: the trunk's `WaterDynamicWavesMaterialTest`
  is pinned as source text, not run (D105-4) — no JVM
  on this VM, no Xcode compile (O85-1).
- D-105-4: the cycle-95 `scrollOffset` /
  `scrollCoordinates` gain a defaulted parameter rather
  than a new function — the trunk changed the shared
  line in place, and the default keeps every existing
  caller (and every earlier vector) compiling unchanged.

### Findings (cycle 105)

- F105-1: the trunk commit pins (F105-1 in the
  record): `e32ae6d3`, parent `3b0b7c70`, tree
  `7984769a`, 7 files +167/−10, committed 09:22:38 CST
  — verified by independent API readback (commit JSON +
  all six fetched blobs SHA-verified).
- F105-2: the gate lines are verbatim in the fetched
  `water.mat` (blob `781e1434`): the declaration with
  default 1.0, the normal-mapped
  `float t = materialParams.uTime * 0.5 *
  materialParams.uDynamicWaves;`, the analytic
  `float arg = ... + materialParams.uTime *
  materialParams.uDynamicWaves * phase[i];` — and the
  old un-gated lines are GONE (verified absent in the
  new blob, present in the parent blob `8f354694`).
- F105-3: `materialParams.uDynamicWaves` is read
  exactly twice in `water.mat` (the wave-time line +
  the analytic phase) — no other consumer exists.
- F105-4: the wake is NOT gated — its call sites pass
  raw `materialParams.uTime, wakeSlope`; no call passes
  the gated value. S = 0 still freezes everything
  including the wake, because S scales `uTime` itself.
- F105-5: the region water sets `uDynamicWaves` 1f at
  creation (`EnvironmentRenderer.kt`, verified in the
  fetched blob); the prim water sets it per sync
  (`mi.setParameter("uDynamicWaves", if
  (p.dynamicWaves == false) 0f else 1f)`).
- F105-6: the trunk's `WaterDynamicWavesMaterialTest`
  is 5/5 (`dynamicWavesUniformDeclared`,
  `regionWaterSetsDynamicWavesOne`,
  `normalPathGatesWaveTime`, `analyticPathGatesPhase`,
  `dynamicWavesReadInExactlyTwoPlacesAndWakeNotGated`)
  on the trunk's word — unverified until a device/CI
  run proves it (the commit message says so itself).
  The macOS vectors transliterate the gate in Python
  against the Swift helpers; they are not a substitute
  for the trunk's run, and the macOS side has no Xcode
  compile either (O85-1).
- F105-7: the Y parse + passthrough predate this cycle
  — `case "Y"` in `MacWaterPrim.swift` and
  `dynamicWaves: Bool?` in `ResolvedWaterParams`
  landed in cycle 85 — so this cycle's Swift delta is
  the consumer half only (contract + uniform seam +
  material-contract gate + region pin).
- F105-8: disk 53 GB free at cycle start — BELOW the
  55 GB floor (source-only, no downloads; already
  reported once — do not re-report).
- F105-9: the FIXED vectors file still cannot run
  end-to-end in this environment (F97-7 stands): its
  Parts A–D and I read trunk refs from
  `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part AA was verified
  standalone — the exact Part AA code, run through a
  throwaway harness (`/tmp/c105-partAA-harness.py`,
  deleted with the run) that supplies the file's own
  shared helpers — 65 passed, 0 failed.
- F105-10: the trunk's `WaterNormalMapTest` update is
  the only trunk-test change besides the new file —
  the phase-time assertion re-pins to the gated line
  (`float t = materialParams.uTime * 0.5 *
  materialParams.uDynamicWaves;`), and its header now
  documents the gate (Y = 1 reproduces the viewer's
  phase time exactly).

### Base follow-ups (cycle 105, not landed)

- BF-105-1: the Y gate belongs in linkpoint-base
  commonMain with the rest of the water-prims core when
  it lands there (the material-side gate + the per-sync
  feed; the trunk's `ResolvedWaterParams.dynamicWaves`
  passthrough is the shape to port; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).

## Cycle 109 — C caustics shimmer on the refracted colour (2026-12-03)

Target: Android `73c9bdb6` ("feat(app): Killer Frost
water prims — C caustics shimmer on the refracted
colour", parent `41e8d244`, tree `1771fe17`,
committed 2026-12-03T18:12:01Z = 12:12:01 CST; 5 files
+142/−3: `water.filamat` (binary),
`WaterPrimRenderer.kt` +10/−1,
`WaterCausticsMaterialTest.kt` +107/−0 (new),
`WaterPrimRender.kt` +3/−1, `materials/water.mat`
+22/−1), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs in
`hidden_files/c109-ref-android/` (commit JSON,
`water.mat` blob `d7b21dda` (22,874 B),
`WaterPrimRender.kt` blob `af308e54` (25,900 B),
`WaterPrimRenderer.kt` blob `0facc9bd` (27,970 B),
`WaterCausticsMaterialTest.kt` blob `351a11e0`
(5,307 B) — all four blob SHAs recomputed and matching
the API-reported file list; the binary `water.filamat`
blob `1583d8d8` was NOT fetched — disk sits below the
55 GB floor, and macOS holds no `.filamat` anyway).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the C CAUSTICS
PORT: the description's C key brightens the refracted
colour where the wave field tilts the surface normal —
a surface form, because the floor-projection form needs
a light-projection pass the trunk does not have. It does
NOT fold in the TPV fix (`41e8d244`) — that is cycle
110's target — and it does NOT fold in the O87-1
world-view wiring, which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterCausticsContract.swift` (new) —
  the Filament material-side consumer contract for C:
  the uniform declaration (`{ type : float, name :
  uCaustics, default : 0.0 }`, declared after
  `uDynamicWaves`, last in the block), the caustic term
  (`caustic = pow(clamp((1 - normal.z) * 4, 0, 1),
  2)` — the clamp saturates at 1 past normal.z = 0.75),
  the refracted-only modulation (`refracted *= 1.0 +
  uCaustics * 0.1 * caustic`), the one application site
  after both wave paths from the final post-wake normal,
  the region-water non-pin (never sets it — unlike Y),
  the underwater/walls exclusions, the C = 0 identity,
  and the pure helpers (`causticTerm`,
  `refractedScale`, `modulatedRefracted`, `feedValue`).
- `Linkpoint/MacWaterPrimRenderer.swift` —
  `MacWaterPrimUniforms` gains `caustics: Float`, fed
  per sync in `make` as `p.caustics ?? 0` (the macOS
  shape of the trunk's `p.caustics ?: 0f`); the backend
  protocol's `applyWaterPrimUniforms` doc now says
  `uniforms.caustics` goes onto `uCaustics` every sync;
  the header records the cycle-109 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says C is consumed as
  `uCaustics` (cycle 109, trunk `73c9bdb6`); R/D/P/V
  pass through as-is (D109-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...111`, next after cycle 105's
  `...110`).

### Decisions (cycle 109)

- D109-1: C gets its own contract file, following the
  cycle-105 Y pattern (one contract per key, pure Swift,
  no Filament/Metal/AppKit) — the caustic term and the
  feed live in `MacWaterCausticsContract`, the per-sync
  uniform in `MacWaterPrimUniforms`, the backend bind in
  the `applyWaterPrimUniforms` doc.
- D109-2: no region-water rule for C — the trunk sets
  nothing at region creation (unlike Y's explicit 1f),
  so macOS records the non-pin explicitly
  (`regionWaterSetsCaustics = false`) rather than
  inventing a creation-time set. The region instance
  stays at the `.mat` default 0.
- D109-3: the cycle-94 "R/D/P/T/C/V/Y pass through"
  line in `MacWaterPrimRender.swift` is updated in
  place (C consumed as `uCaustics`; R/D/P/V pass
  through) — the same doc the trunk's
  `WaterPrimRender.kt` updated in `73c9bdb6`, so the
  two comments cannot drift apart.
- D109-4: the trunk's `WaterCausticsMaterialTest` is
  pinned as source text + transliterated in Python
  (Part AB), not run — no JVM here, and the macOS
  side has no Xcode compile either (O85-1). The five
  trunk test names are recorded verbatim in the
  contract header.
- D109-5: no new open item for the C feed — the parse
  (`case "C"`, clamped 0-10) and the passthrough
  (`caustics: Float?` in `ResolvedWaterParams`) landed
  in cycle 85, so the feed is the consumer half only;
  the world-view wiring (O87-1) and the first Xcode
  build (O85-1) already cover the rest.

### Divergences (cycle 109)

- D-109-1: no `water.mat` / `.filamat` on macOS: the
  shimmer exists as the contract + the per-sync
  uniform feed, never faked as a live material
  (O87-1). The trunk's recompiled `water.filamat`
  was not fetched (binary, disk below floor).
- D-109-2: the trunk's formula is transliterated in
  Swift, not copied as GLSL: `causticTerm` /
  `refractedScale` / `modulatedRefracted` are the
  two trunk lines in Swift, with the clamp explicit
  (the brief's shorthand `((1 − normal.z) × 4)²`
  omits it; the trunk line clamps to [0, 1] before
  squaring — the Swift helper matches the trunk
  line, not the shorthand).
- D-109-3: the trunk's `WaterPrimRenderer` sets
  `uCaustics` per sync for prim water only; the
  macOS `MacWaterPrimUniforms.make` feeds it the
  same way (`p.caustics ?? 0`), and no macOS
  region-water creation site exists to set it —
  which is the correct state, since the trunk sets
  nothing there either.
- D-109-4: the macOS contract exposes the caustic
  term per channel (`modulatedRefracted` scales one
  Float) where the trunk scales a vec3 in place —
  the same factor on all three channels, so the
  result is identical; the per-channel shape is
  what the Swift vectors can pin without a GPU.

### Findings (cycle 109)

- F109-1: the trunk commit pins (F109-1 in the
  record): `73c9bdb6`, parent `41e8d244`, tree
  `1771fe17`, 5 files +142/−3, committed 12:12:01 CST
  — verified by independent API readback (commit JSON +
  all four text blobs SHA-verified).
- F109-2: the caustics lines are verbatim in the
  fetched `water.mat` (blob `d7b21dda`): the
  declaration with default 0.0, `float caustic =
  pow(clamp((1.0 - normal.z) * 4.0, 0.0, 1.0),
  2.0);`, `refracted *= 1.0 +
  materialParams.uCaustics * 0.1 * caustic;` — and
  the lines sit AFTER the refracted colour is
  defined and AFTER both wave paths (the trunk test
  pins the ordering by index).
- F109-3: `materialParams.uCaustics` is read exactly
  once in `water.mat` (the modulation line) — the
  sky reflection and the glint are not modulated.
  The uniform is DECLARED once (the parameter block)
  and READ once.
- F109-4: the region water never sets `uCaustics` —
  `73c9bdb6` touches no `EnvironmentRenderer` file,
  and the trunk's `WaterPrimRenderer` comment says
  so verbatim ("the region water never sets it and
  stays at the .mat default 0").
- F109-5: the trunk's `WaterCausticsMaterialTest`
  is 5/5 (`causticsUniformDeclared`,
  `causticTermFromSurfaceNormal`,
  `refractedModulatedByCaustics`,
  `causticsReadInExactlyOnePlace`,
  `primRendererSetsCausticsFromResolvedParams`)
  on the trunk's word — unverified until a device/CI
  run proves it (the commit message says so itself).
  The macOS vectors transliterate the formula in
  Python against the Swift helpers; they are not a
  substitute for the trunk's run, and the macOS side
  has no Xcode compile either (O85-1).
- F109-6: the C parse + passthrough predate this cycle
  — `case "C"` in `MacWaterPrim.swift` (clamped 0-10)
  and `caustics: Float?` in `ResolvedWaterParams`
  landed in cycle 85 — so this cycle's Swift delta is
  the consumer half only (contract + uniform seam +
  render-doc line). No new parse work was needed.
- F109-7: disk 53 GB free at cycle start — BELOW the
  55 GB floor (source-only, no downloads; already
  reported once — do not re-report).
- F109-8: the FIXED vectors file still cannot run
  end-to-end in this environment (F97-7 stands): its
  Parts A–D and I read trunk refs from
  `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part AB was verified
  standalone — the exact Part AB code, run through a
  throwaway harness (`/tmp/c109-partAB-harness.py`,
  deleted with the run) that supplies the file's own
  shared helpers — 58 passed, 0 failed.
- F109-9: the TPV fix (`41e8d244`, the parent of
  `73c9bdb6`) is NOT folded into this cycle — it is
  cycle 110's target, per the coordinator's brief.
  The stranded cycle-88 record commit `c40ef47`
  (branch `stranded-c88-record`) is untouched.

### Base follow-ups (cycle 109, not landed)

- BF-109-1: C belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (the material-side shimmer + the per-sync
  feed; the trunk's `ResolvedWaterParams.caustics`
  passthrough is the shape to port; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).

## Cycle 111 — V volumetric lighting: sun-direction brightening of the underwater fog (2026-12-03)

Target: Android `09a2beda` ("feat(water): V volumetric
lighting — sun-direction brightening of the underwater
fog", parent `7d63ca88`, tree `b5f4218f`, committed
2026-12-03T19:51:15Z = 13:51:15 CST; 6 files +169/−5:
`underwater.filamat` (binary),
`WaterPrimRenderer.kt` +14/−1,
`WaterUnderwaterMaterialTest.kt` +6/−1,
`WaterVolumetricMaterialTest.kt` +116/−0 (new),
`WaterPrimRender.kt` +3/−1, `materials/underwater.mat`
+30/−2), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs in
`hidden_files/c111-ref-android/` (commit JSON,
`underwater.mat` blob `b04a2dce` (6,247 B),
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
`c109-ref-android/` (`WaterPrimRender.kt` `af308e54`,
`WaterPrimRenderer.kt` `0facc9bd`) plus the local
Android tree at `7d63ca88` (`underwater.mat`
`dabd483f`, 4,380 B, `WaterUnderwaterMaterialTest.kt`
`639725ce`, 4,400 B — copied to `c111-ref-android/`
as `parent-*` and SHA-verified there)).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the V
VOLUMETRIC PORT: the description's V key brightens the
underwater fog where the eye looks toward the sun — a
surface form, because a true light-shaft pass (a
screen-space ray march through the volume) is out of
scope for this chunk. It does NOT fold in the O87-1
world-view wiring, which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterVolumetricContract.swift` (new) —
  the Filament material-side consumer contract for V:
  the uniform declarations (`{ type : float3, name :
  uLightDir }` with no default, `{ type : float, name :
  uVolumetric, default : 0.0 }`, declared after
  `uLightColor`, last in the block), the volumetric term
  (`volumetric = pow(max(dot(view, normalize
  (lightDir)), 0.0), 2.0)` — 1 looking straight at the
  sun, 0 at 90° and beyond, squared for a soft falloff),
  the fog-only modulation (`color = color * fogD +
  fogLinear * fogL * (1.0 + uVolumetric * volumetric)`
  — the refracted tint is never touched), the `V > 0.5`
  gate (the normalize only ever runs on a real sun
  direction), the region-water non-pin (never sets
  either uniform — unlike Y), the surface/walls
  exclusions, the V = 0 identity, and the pure helpers
  (`volumetricTerm`, `fogScale`, `modulatedFog`,
  `feedValue`).
- `Linkpoint/WaterUnderwater.swift` —
  `MacWaterUnderwaterParams` gains `lightDirection:
  SIMD3<Float>` + `volumetric: Float` (nine uniforms
  now, was seven); the region builder
  (`macWaterUnderwaterParams`) passes the live light
  direction and volumetric 0 (the region water never
  sets V); the per-fragment reference
  (`macWaterUnderwaterColor`) applies the gated
  volumetric modulation to the fog term only, via the
  contract helpers, with the same `view` it already
  computes; the backend protocol doc now says nine
  uniforms.
- `Linkpoint/MacWaterPrimRenderer.swift` — the prim
  underwater builder (`macWaterPrimUnderwaterParams`)
  feeds both per sync (`lightDirection:
  light.lightDirection`, `volumetric:
  feedValue(p.volumetricLighting)` — the macOS shape of
  the trunk's `if (p.volumetricLighting == true) 1f else
  0f` beside the `uLightDir` set); the backend
  protocol's `applyWaterPrimUnderwater` doc now says
  both go onto the prim's underwater instance every
  sync; the header records the cycle-111 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says V is consumed as
  `uVolumetric` (cycle 111, trunk `09a2beda`); R/D/P
  pass through as-is (D111-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...114`, next after cycle 110's
  `...113`).

### Decisions (cycle 111)

- D111-1: V gets its own contract file, following the
  cycle-109 C pattern (one contract per key, pure Swift,
  no Filament/Metal/AppKit) — the volumetric term and
  the feed live in `MacWaterVolumetricContract`, the
  per-sync underwater params in
  `MacWaterUnderwaterParams`, the backend bind in the
  `applyWaterPrimUnderwater` doc.
- D111-2: no region-water rule for V — the trunk sets
  nothing at region creation (unlike Y's explicit 1f),
  so macOS records the non-pin explicitly
  (`regionWaterSetsVolumetric = false`,
  `regionWaterSetsLightDir = false`) rather than
  inventing a creation-time set. The region instance
  stays at the `.mat` defaults (0 for `uVolumetric`,
  unset for `uLightDir` — safe only because the gate
  never runs at 0). The region builder passes the live
  light direction and volumetric 0 into the shared
  nine-uniform value, so the backend's nine-uniform
  push has a defined value on every field.
- D111-3: the cycle-109 "R/D/P/V pass through" line in
  `MacWaterPrimRender.swift` is updated in place (V
  consumed as `uVolumetric`; R/D/P pass through) — the
  same doc the trunk's `WaterPrimRender.kt` updated in
  `09a2beda`, so the two comments cannot drift apart.
- D111-4: the trunk's `WaterVolumetricMaterialTest` is
  pinned as source text + transliterated in Python
  (Part AD), not run — no JVM here, and the macOS
  side has no Xcode compile either (O85-1). The five
  trunk test names are recorded verbatim in the
  contract header.
- D111-5: the V feed lands on the UNDERWATER instance
  only — `MacWaterPrimUniforms` (the surface uniforms)
  gains no V field, because `water.mat` has no fog
  term and does not consume V. The surface half of
  this cycle is the absence of a change, recorded
  explicitly so a later reader does not "fix" it.
- D111-6: no new open item for the V feed — the parse
  (`case "V"`, 0/1) and the passthrough
  (`volumetricLighting: Bool?` in
  `ResolvedWaterParams`) landed in cycle 85, so the
  feed is the consumer half only; the world-view
  wiring (O87-1) and the first Xcode build (O85-1)
  already cover the rest. O87-1's "seven uniforms"
  is updated to nine in place (this section's edit).

### Divergences (cycle 111)

- D-111-1: no `underwater.mat` / `.filamat` on macOS:
  the brightening exists as the contract + the
  per-sync underwater feed + the per-fragment Swift
  reference, never faked as a live material (O87-1).
  The trunk's recompiled `underwater.filamat` was not
  fetched (binary, disk below floor).
- D-111-2: the trunk's formula is transliterated in
  Swift, not copied as GLSL: `volumetricTerm` /
  `fogScale` / `modulatedFog` are the trunk lines in
  Swift, with the gate explicit (the brief's shorthand
  `max(dot(view, lightDir), 0)^2` omits the gate and
  the normalize; the trunk line gates on `uVolumetric
  > 0.5` and normalizes inside — the Swift helpers
  match the trunk line, not the shorthand).
- D-111-3: the trunk's `WaterPrimRenderer` sets
  `uLightDir` + `uVolumetric` per sync for prim water
  only; the macOS prim builder feeds them the same
  way, and no macOS region-water creation site exists
  to set them — which is the correct state, since the
  trunk sets nothing there either.
- D-111-4: the macOS contract exposes the fog
  modulation per channel (`modulatedFog` scales one
  Float) where the trunk scales a vec3 in place —
  the same factor on all three channels, so the
  result is identical; the per-channel shape is what
  the Swift vectors can pin without a GPU. The
  per-fragment reference computes the term once and
  scales the vec3 fog term by the single factor, as
  in the `.mat` line.
- D-111-5: the macOS per-fragment reference linearises
  the fog colour with `macSrgbToLinear` where the
  `.mat` uses `pow(c, 2.2)` — the pre-existing s247
  deviation in `macWaterUnderwaterColor`, unchanged
  by this cycle; the V term itself is identical in
  both.

### Findings (cycle 111)

- F111-1: the trunk commit pins (F111-1 in the
  record): `09a2beda`, parent `7d63ca88`, tree
  `b5f4218f`, 6 files +169/−5, committed 13:51:15 CST
  — verified by independent API readback (commit JSON +
  all five text blobs SHA-verified).
- F111-2: the volumetric lines are verbatim in the
  fetched `underwater.mat` (blob `b04a2dce`): the
  declarations (`uLightDir` float3, `uVolumetric`
  float default 0.0), the gate (`if
  (materialParams.uVolumetric > 0.5) {`), the term
  (`volumetric = pow(max(dot(view, normalize
  (materialParams.uLightDir)), 0.0), 2.0);`), the
  modulation (`color = color * fogD + fogLinear *
  fogL * (1.0 + materialParams.uVolumetric *
  volumetric);`) — and the lines sit AFTER the fog
  terms are computed (`fogL` / `fogD` / `fogLinear`),
  which the trunk test pins by index ordering.
- F111-3: `materialParams.uVolumetric` is read exactly
  twice in `underwater.mat` (the gate + the
  modulation) — the refracted tint is not modulated.
  The uniform is DECLARED once (the parameter block)
  and READ twice.
- F111-4: the region water never sets `uLightDir` or
  `uVolumetric` — `09a2beda` touches no
  `EnvironmentRenderer` file, and the trunk's
  `WaterPrimRenderer` comment says so verbatim ("The
  region water never sets either and stays at the
  .mat defaults").
- F111-5: the trunk's `WaterVolumetricMaterialTest`
  is 5/5 (`volumetricUniformDeclared`,
  `volumetricTermFromSunDirection`,
  `fogModulatedByVolumetric`,
  `volumetricReadInExactlyTwoPlaces`,
  `primRendererSetsVolumetricFromResolvedParams`)
  on the trunk's word — unverified until a device/CI
  run proves it (the commit message says so itself:
  "Labelled unverified until a device/CI run proves
  it on screen"). The macOS vectors transliterate the
  formula in Python against the Swift helpers; they
  are not a substitute for the trunk's run, and the
  macOS side has no Xcode compile either (O85-1).
- F111-6: the V parse + passthrough predate this cycle
  — `case "V"` in `MacWaterPrim.swift` (0/1) and
  `volumetricLighting: Bool?` in
  `ResolvedWaterParams` landed in cycle 85 — so this
  cycle's Swift delta is the consumer half only
  (contract + underwater feed + render-doc line). No
  new parse work was needed.
- F111-7: disk 53 GB free at cycle start — BELOW the
  55 GB floor (source-only, no downloads; already
  reported once — do not re-report).
- F111-8: the FIXED vectors file still cannot run
  end-to-end in this environment (F109-8 stands): its
  Parts A–D and I read trunk refs from
  `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part AD was verified
  standalone — the exact Part AD code, run through a
  throwaway harness (`/tmp/c111-partAD-harness.py`,
  deleted with the run) that supplies the file's own
  shared helpers — 70 passed, 0 failed.
- F111-9: the stranded cycle-88 record commit `c40ef47`
  (branch `stranded-c88-record`) is untouched.

### Base follow-ups (cycle 111, not landed)

- BF-111-1: V belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (the material-side brightening + the per-sync
  feed; the trunk's
  `ResolvedWaterParams.volumetricLighting`
  passthrough is the shape to port; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).

## Cycle 112 — R/D/P refraction resolution: the :core contract for the screen-sample pass (2026-12-03)

Target: Android `d7fb4747` ("feat(water): R/D/P
refraction resolution — :core contract for the
screen-sample pass", parent `09a2beda`, tree
`da2c1c12`, committed 2026-12-03T20:41:11Z =
14:41:11 CST; 3 files +210/−2: new
`WaterPrimRefraction.kt` +99/−0, `WaterPrimRender.kt`
+4/−2, new `WaterPrimRefractionTest.kt` +107/−0),
read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`hidden_files/c112-ref-android/` (commit JSON,
`WaterPrimRefraction.kt` blob `a255a7eb` (4,769 B),
`WaterPrimRender.kt` blob `90851560` (26,174 B),
`WaterPrimRefractionTest.kt` blob `88f27b1e`
(4,056 B) — all three blob SHAs recomputed and
matching the API-reported file list; the parent blob
proving the old KDoc lines is the cycle-111 blob
already in `c111-ref-android/`
(`WaterPrimRender.kt` `1a7fa384`, 26,045 B — copied
to `c112-ref-android/` as `parent-WaterPrimRender.kt`
and SHA-verified there)).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the R/D/P
REFRACTION-RESOLUTION PORT: the description's R/D/P
keys plus the refraction scales a/b are resolved into
the plan the future screen-sample pass will consume.
It does NOT fold in the O87-1 world-view wiring,
which stays a separate chunk.

### What landed

- `Linkpoint/MacWaterRefractionContract.swift` (new) —
  the pure Swift mirror of the trunk's
  `WaterPrimRefraction`: IOR 1.33 (eta 1/1.33 in IOR
  mode, nil in SIMPLE), default depth 1.0 m, EEP
  scales 0.0299 above / 0.2 below, ranges a/b 0–3,
  D 0.1–50 m, P 0–1, channel scales (1+P, 1, 1−P),
  the `resolve` function (mode default SIMPLE, eye
  side picks the active scale, all values coerced to
  the spec ranges), and the per-sync feed shape
  `refractionPlan(for:eyeBelowWater:)` from a prim's
  already-resolved params.
- `Linkpoint/MacWaterPrimRenderer.swift` — the per-sync
  feed seam
  `macWaterPrimRefractionPlan(entry:eyeBelowWater:)`
  (nil unless the entry's plan is `.water`; the caller
  supplies the eye side from the camera-vs-level test,
  the same test as
  `MacWaterPrimRender.isEyeInsideVolume`); the header
  records the cycle-112 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says R/D/P/a/b are
  RESOLVED by `MacWaterRefractionContract` into the
  refraction plan the screen-sample pass will consume
  (contract-only — water.mat has no consumer for them
  yet, no screen sample on macOS either); the old
  "R/D/P pass through as-is" line is gone (D112-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...115`, next after cycle 111's
  `...114`).

### Decisions (cycle 112)

- D112-1: R/D/P gets its own contract file, following
  the cycle-109 C / cycle-111 V pattern (one contract
  per key, pure Swift, no Filament/Metal/AppKit) — the
  resolver and the per-sync feed shape live in
  `MacWaterRefractionContract`, the seam in
  `macWaterPrimRefractionPlan`.
- D112-2: no region-water rule for R/D/P — the trunk
  sets nothing at region creation, so macOS records
  the non-pin explicitly (`screenSamplePassExists =
  false`, `surfaceConsumesRefraction = false`,
  `underwaterConsumesRefraction = false`) rather than
  inventing a creation-time set.
- D112-3: the cycle-111 "R/D/P pass through as-is" line
  in `MacWaterPrimRender.swift` is updated in place
  (R/D/P/a/b RESOLVED by `MacWaterRefractionContract`;
  contract-only) — the same doc the trunk's
  `WaterPrimRender.kt` updated in `d7fb4747`, so the
  two comments cannot drift apart. The wording is
  exact: RESOLVED, not CONSUMED — no `.mat` reads the
  plan today.
- D112-4: the trunk's `WaterPrimRefractionTest` is
  pinned as source text + transliterated in Python
  (Part AE), not run — no JVM here, and the macOS
  side has no Xcode compile either (O85-1). The
  vectors transliterate `resolve` against the Swift
  helpers; they are not a substitute for the trunk's
  run, and the trunk's own commit message labels the
  chunk unverified on screen until a device/CI run
  proves it.
- D112-5: the per-sync feed resolves from the
  ALREADY-resolved params (`MacResolvedWaterParams` —
  description over EEP, `planFor`), never re-parsing
  the description — the same shape as the V feed
  (`feedValue(p.volumetricLighting)`). The eye side is
  the caller's job (camera vs water level), because
  only the caller holds the camera; the contract takes
  it as a Bool, exactly as the trunk's `resolve` takes
  `eyeBelowWater`.

### Divergences (cycle 112)

- D-112-1: no screen-sample pass on macOS — the trunk
  has none either, so this is a shared absence, not a
  divergence in behaviour: both sides hold the resolver
  + the KDoc and nothing else. When either side lands
  the pass, the other mirrors it; the plan struct is
  the shared shape.
- D-112-2: no `.mat` on macOS — the trunk's chunk also
  changes no `.mat` (no `.mat` file in `d7fb4747`),
  so there is nothing to translate; the
  `surfaceConsumesRefraction = false` /
  `underwaterConsumesRefraction = false` pins record
  the absence on both sides.
- D-112-3: macOS `channelScales` is a `[Float]`, the
  trunk's a `FloatArray` — the same three values
  (1+P, 1, 1−P) in the same order; the Swift
  `Equatable` struct carries them as an array because
  Swift has no fixed-size float array literal type.
  The vectors pin the values, not the container.

### Findings (cycle 112)

- F112-1: trunk target SHA-verified — commit
  `d7fb4747`, parent exactly `09a2beda`, tree
  `da2c1c12`, committed 2026-12-03T20:41:11Z
  (14:41:11 CST); compare `09a2beda...d7fb4747`
  exactly 1 commit ahead / 0 behind; 3 files
  +210/−2. All three blobs recomputed from the
  fetched content and matching the API-reported file
  list (`WaterPrimRefraction.kt` `a255a7eb`, 4,769 B;
  `WaterPrimRender.kt` `90851560`, 26,174 B;
  `WaterPrimRefractionTest.kt` `88f27b1e`, 4,056 B).
- F112-2: the parent blob proves the old KDoc lines —
  `parent-WaterPrimRender.kt` is blob `1a7fa384`
  (26,045 B), the same blob cycle 111 recorded, and
  carries "R/D/P pass through as-is — water.mat has no
  consumer for them yet" at :88–90. The new file
  replaces exactly those two lines with the
  resolution wording (+4/−2).
- F112-3: the trunk's resolver rules, pinned line by
  line from the fetched `WaterPrimRefraction.kt`:
  IOR 1.33, default depth 1.0 m, mode default SIMPLE,
  eta 1/1.33 in IOR mode and nil in SIMPLE, offset
  scale by eye side coerced 0–3, depth coerced
  0.1–50, dispersion coerced 0–1, channel scales
  (1+P, 1, 1−P). The Swift `resolve` is a line-for-line
  transliteration; the vectors pin every rule.
- F112-4: the R/D/P parse + passthrough predate this
  cycle — `case "R"` / `case "D"` / `case "P"` in
  `MacWaterPrim.swift` (with the spec clamps at
  parse) and `refractionMode` / `refractionDepth` /
  `dispersion` / `refractionAbove` / `refractionBelow`
  in `ResolvedWaterParams` landed in cycle 85 — so
  this cycle's Swift delta is the resolution half only
  (contract + feed seam + render-doc line). No new
  parse work was needed.
- F112-5: the trunk's 10 new test contracts, all
  transliterated in Part AE:
  `defaultsAreSimpleWithEepScales`,
  `eyeSideSwitchesScale`,
  `descriptionScalesWinOverEep`,
  `scaleClampedToSpecRange`, `iorModeCarriesEta`,
  `simpleModeExplicitHasNoEta`, `depthPassthrough`,
  `depthClampedToSpecRange`,
  `dispersionSpreadsChannels`,
  `dispersionClampedToSpecRange`. Defaults: SIMPLE,
  EEP scales, depth 1.0, P 0, eta nil, channels
  (1, 1, 1); eye side switches the scale; description
  scales win over EEP; all three ranges clamp.
- F112-6: the spec example values (a 0.04, b 0.2)
  resolve exactly as the trunk test pins them —
  above-eye 0.04, below-eye 0.2 — and the EEP
  defaults (0.0299 / 0.2) are the no-key plan.
  P = 0.5 gives channels (1.5, 1, 0.5); P = 1 gives
  (2, 1, 0); P = 2 clamps to 1.
- F112-7: no base-seed touch (U-67 in flight), no
  WORK-QUEUE claim; disk 53 GB free at cycle start —
  BELOW the 55 GB floor (source-only, no downloads;
  already reported once — do not re-report).
- F112-8: the FIXED vectors file still cannot run
  end-to-end in this environment (F111-8 stands): its
  Parts A–D and I read trunk refs from
  `/tmp/c80-ref/android` and `/tmp/c81-ref/android`,
  wiped from the 512 MB tmpfs. Part AE was verified
  standalone — the exact Part AE code, run through a
  throwaway harness that supplies the file's own
  shared helpers — see the record doc for counts.
- F112-9: the stranded cycle-88 record commit `c40ef47`
  (branch `stranded-c88-record`) is untouched; s287
  honoured (PR #6 never fetched).

### Base follow-ups (cycle 112, not landed)

- BF-112-1: R/D/P belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (the resolver + the per-sync plan feed; the
  trunk's `WaterPrimRefraction` is the shape to port;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).

## Cycle 117 — Render-target pass scaffold: water layer + second View + offscreen target (2026-12-03)

Target: Android `9ec76b87` ("feat(water):
render-target pass scaffold — water layer + second
View + offscreen target", parent `738b1860`, tree
`a36a4d0c`, committed 2026-12-03T22:59:31Z =
16:59:31 CST; 6 files +288/−3: new
`WaterRenderLayers.kt` +69/−0, new
`WaterRenderLayersTest.kt` +60/−0, new
`RefractionPass.kt` +122/−0, `WorldRenderer.kt`
+20/−0, `WaterPrimRenderer.kt` +11/−2,
`EnvironmentRenderer.kt` +6/−1), read in full from
the GitHub API by the macOS leg itself — never
briefed from a summary alone; refs in
`hidden_files/c117-ref-android/` (commit JSON,
`WaterRenderLayers.kt` blob `e2912daa` (2,947 B),
`WaterRenderLayersTest.kt` blob `6e9c7e9c` (2,122 B),
`RefractionPass.kt` blob `09b1d311` (5,052 B),
`WorldRenderer.kt` blob `80a62181` (143,756 B),
`WaterPrimRenderer.kt` blob `16cc7327` (29,622 B),
`EnvironmentRenderer.kt` blob `befb9893` (46,069 B)
— all six blob SHAs recomputed and matching the
API-reported file list; the parent blobs proving the
old builder lines are in the same dir
(`parent-WorldRenderer.kt` `390573c0`,
`parent-WaterPrimRenderer.kt` `6bf64893`,
`parent-EnvironmentRenderer.kt` `cff4f24a` — also
SHA-verified; none carries a `WaterRenderLayers` /
`setLayerEnabled` / `layerMask` reference).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the
RENDER-TARGET-PASS SCAFFOLD PORT: the water layer
(bit 1) + the second-View / half-res offscreen-target
shape. It does NOT port a screen-sample readback — it
does not exist yet (the next chunk, O117.1) — and it
does NOT claim refraction from the scaffold alone.

### What landed

- `Linkpoint/MacWaterRenderLayers.swift` (new) — the
  pure Swift mirror of the trunk's `WaterRenderLayers`:
  water layer bit 1, masks (water 0x02, default 0x01,
  main view 0x03, refraction view 0x01, select 0x03,
  values 0x02), `waterOnlyLayerMask` (bits 0–1
  replaced, higher bits kept), `isOnWaterLayer`,
  `waterVisible`.
- `Linkpoint/MacRefractionPass.swift` (new) — the
  macOS shape of the trunk's `RefractionPass`: the
  half-res target-size computation
  (`MacRefractionTargetSize`), the lifecycle state
  (`MacRefractionPassState` — the resize no-op rule,
  `isReady`, destroy), the Filament Metal backend
  protocol (`MacRefractionPassBackend`), and the pass
  class (`MacRefractionPass` — create / resize /
  render / destroy, one per world-view window).
- `Linkpoint/MacWaterPrimRenderer.swift` — the layer
  seam: `createWaterPrim` / `createWallPrim` build the
  entity on the water layer only (`.layerMask(
  WATER_LAYER_SELECT, WATER_LAYER_VALUES)`); the header
  records the cycle-117 landing.
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  region-water creation-time rule: the backend builds
  the region water entity with layer mask water-only
  when it creates the instance.
- `Linkpoint.xcodeproj/project.pbxproj` — the new files
  wired in (ids `...118` / `...119`, next after cycle
  116's `...116` / `...117`).
- `docs/RENDER-TARGET-PASS-MACOS.md` (new) — the parity
  spec (decisions D117-1–D117-7, divergences
  D-117-1–D-117-5, findings F117.1–F117.12, base
  follow-up BF-117-1, open items O117.1–O117.3).
- `docs/MIRROR-CYCLE-117.md` (the record).

### What was NOT mirrored (honest scope)

- No base work: `WaterRenderLayers` belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when it lands there (BF-117-1
  recorded only; base-seed untouched, U-67 in flight,
  NO WORK-QUEUE claim).
- No screen-sample readback, no shader consumption:
  the trunk has none and macOS has none — the pass
  texture is unconsumed on both sides (O117.1). No
  pixel changes on either side from this chunk.
- No `.mat` / `.filamat` change: the trunk's chunk also
  changes no `.mat`, so there is nothing to translate.
- No stereo / cubemap per-eye pass: the trunk's mono
  path only renders the pass; macOS has no stereo
  preview or 360° capture either (O117.2).
- No live caller creates a pass yet (O117.3): no world
  view — the pass class + backend protocol are the spec
  the world view must satisfy when it lands.
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).

### Decisions (cycle 117)

- D117-1: two new files, following the
  one-contract-per-key pattern (cycle 109 C / cycle 111
  V / cycle 112 R/D/P): `MacWaterRenderLayers` (pure
  constants + helpers) and `MacRefractionPass` (the pass
  shape — target size + lifecycle state + backend
  protocol + pass class).
- D117-2: the trunk's `WaterRenderLayers` object is
  mirrored as a Swift enum with lowerCamelCase statics
  (the `MacWaterRefractionContract` pattern), the three
  functions transliterated line-for-line; the Kotlin
  `WATER_LAYER_SELECT.inv()` becomes Swift
  `~waterLayerSelect`.
- D117-3: the pass's GPU handles live behind
  `MacRefractionPassBackend` (the
  `MacWaterPrimRendererBackend` precedent) — the pure
  half is data the vectors pin without a GPU; the
  backend owns the View, the textures, and the
  RenderTarget.
- D117-4: one pass per world-view window (one per
  surface): each window has its own viewport + camera,
  so its own half-res target; the session shares the
  R/D/P plans, not the target.
- D117-5: resize has no `surfaceChanged` on macOS —
  the world view resizes the pass on its window's size
  change (the NSView frame / window resize in the world
  view's layout pass), at the same cadence the driving
  camera's projection is recomputed.
- D117-6: the trunk's `WaterRenderLayersTest` is pinned
  as source text + transliterated in Python (Part AH),
  not run — no JVM here, and the macOS side has no
  Xcode compile either (O85-1).
- D117-7: the view-layer contract lives in the pass file
  (main View 0x03, refraction View 0x01) and the
  entity-layer contract lives at the creation sites
  (prim renderer backend + region-water creation-time
  rule) — the trunk splits the same way.

### Divergences (cycle 117)

- D-117-1: no screen-sample consumption on macOS —
  the trunk has none either, so this is a shared
  absence, not a divergence in behaviour.
- D-117-2: no `.mat` on macOS — the trunk's chunk also
  changes no `.mat`, so there is nothing to translate.
- D-117-3: macOS `MacRefractionPassState` splits the
  trunk's `RefractionPass` into pure state + backend
  protocol; the trunk's class holds the View/textures
  directly. Same observable behaviour (resize no-op
  rule, render no-op before resize, destroy order
  target-then-view).
- D-117-4: Swift `Int` is 64-bit; the trunk's `Int` is
  32-bit — the masks are small constants (0x00–0xFF),
  so no overflow divergence at these widths;
  `waterOnlyLayerMask(0xFF)` is 0xFE on both.
- D-117-5: the trunk creates the pass in the
  `WorldRenderer` constructor and resizes in
  `surfaceChanged`; macOS creates it with the world
  view and resizes on window size change — same
  lifecycle, different call sites.

### Findings (cycle 117)

- F117.1: trunk target SHA-verified — commit
  `9ec76b87`, parent exactly `738b1860`, tree
  `a36a4d0c`, committed 2026-12-03T22:59:31Z
  (16:59:31 CST — the committer date; the author date
  is 22:59:21Z, 10 s earlier, and the first AH1d run
  caught the author-date read); 6 files +288/−3. All
  six blobs
  recomputed and matching the API-reported file list.
- F117.2: CI #56 + Publish #77 both completed/success
  on `9ec76b87`; release v2.0.0.77 live with APK +
  SHA-256 (verified via the Actions + Releases APIs).
- F117.3: the commit message's verify-plan.sh line —
  175 core incl. `WaterRenderLayersTest` 10/10 + 50
  material tests, WORLD COMPILE OK — is taken from
  the message, not re-run (no JVM/Gradle here). The
  test file carries exactly 10 `@Test` methods.
- F117.4: the trunk's layer rules, pinned line by line:
  water layer bit 1 (mask 0x02), default mask 0x01,
  main view 0x03, refraction view 0x01, select 0x03 /
  values 0x02, `waterOnlyLayerMask` =
  `(mask & ~select) | values`, `isOnWaterLayer` /
  `waterVisible` = bit tests.
- F117.5: the trunk's pass rules, pinned from the
  fetched `RefractionPass.kt`: half-res target
  (`(w / 2).coerceAtLeast(1)`), colour RGBA8 SAMPLEABLE
  + depth DEPTH24, levels 1, viewport (0, 0, w, h),
  resize no-op when unchanged, render between
  beginFrame/endFrame before the main view, mono only,
  destroy target-then-view.
- F117.6: the three builder hunks + the two View hunks,
  pinned from the diffs against the parent blobs:
  walls + surface + region water each get
  `.layerMask(SELECT, VALUES)` (2 + 1 occurrences, 0
  in the parents); `WorldRenderer` gains the
  `refractionPass` field (4 mentions), the main-View
  `setLayerEnabled(WATER_LAYER, true)`, the
  `surfaceChanged` resize, the `doFrame` render before
  the main view, and the `destroy` call.
- F117.7: `WorldRenderer.kt` needs no new import — the
  wildcard `import app.linkpoint.core.scene.*` (:13)
  already covers `WaterRenderLayers`; the other two
  modified files add the explicit import.
- F117.8: the trunk's 10 new test contracts, all
  transliterated in Part AH (see the record doc for
  the list). Defaults: water bit 1 / 0x02, default
  0x01, main 0x03, refraction 0x01, select 0x03 /
  values 0x02; 0x01 → 0x02, 0xFF → 0xFE, 0x02 → 0x02.
- F117.9: no base-seed touch (U-67 in flight), no
  WORK-QUEUE claim; disk 53 GB free at cycle start —
  BELOW the 55 GB floor (source-only, no downloads;
  already reported once — do not re-report).
- F117.10: the stranded cycle-88 record commit `c40ef47`
  (branch `stranded-c88-record`) is untouched; s287
  honoured (PR #6 never fetched).
- F117.11: the shared Apple STATE.md on disk ends at
  mirror cycle 76 (Dec 2, 15:20 CST) — the cycle-116
  record's "session 548" marker is not in this file.
  The iOS leg owns the file; flagged here, not
  reconciled here. The lock does not apply (last marker
  complete) and this cycle does NOT edit the file, per
  brief.
- F117.12: the parent `WorldRenderer.kt` is blob
  `390573c0` — the same blob cycle 116 recorded
  (142,507 B) — so this cycle's trunk diff sits on top
  of the cycle-116 render-settings half.

### Base follow-ups (cycle 117, not landed)

- BF-117-1: `WaterRenderLayers` belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when it lands there (the layer
  constants + the pass shape; the trunk's
  `WaterRenderLayers` is the shape to port;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).

## Cycle 118 — Screen-space refraction consumption: water.mat samples the RefractionPass texture (2026-12-03)

Target: Android `11b5e5d2` ("feat(water):
screen-space refraction — water.mat samples the
RefractionPass texture (R/D/P)", parent `9ec76b87`,
tree `1d34a3b9`, committed 2026-12-04T00:52:51Z =
18:52:51 CST; 9 files +422/−23), read in full from
the GitHub API by the macOS leg itself — never
briefed from a summary alone; refs in
`hidden_files/c118-ref-android/` (commit JSON,
`water.mat` blob `5570e66d` (27,281 B),
`WaterPrimRenderer.kt` blob `3148b86f` (33,284 B),
`EnvironmentRenderer.kt` blob `b150854e` (49,325 B),
`WorldRenderer.kt` blob `69e63ee2` (144,562 B),
`WaterPrimRefraction.kt` blob `5504fd3a` (4,810 B),
`WaterPrimRender.kt` blob `3e8e7061` (26,281 B),
`WaterRefractionMaterialTest.kt` blob `df332104`
(10,823 B), `WaterPrimRefractionTest.kt` blob
`61c94cd6` (4,574 B), `water.filamat` blob `40ab81a6`
(33,157 B) — all nine blob SHAs recomputed and
matching the API-reported file list; the parent blobs
proving the bind + uniform hunks are new are in the
same dir (`parent-WaterPrimRenderer.kt` `16cc7327`,
`parent-EnvironmentRenderer.kt` `befb9893`,
`parent-WorldRenderer.kt` `80a62181`,
`parent-WaterPrimRefraction.kt` `a255a7eb`,
`parent-WaterPrimRender.kt` `90851560`,
`parent-WaterPrimRefractionTest.kt` `88f27b1e` — also
SHA-verified; none carries a `bindRefractionMap` /
`uRefractionMap` / `uUseRefraction` reference).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the
SCREEN-SPACE REFRACTION CONSUMPTION PORT — this
chunk IS the cycle-117 record's named next chunk
(O117.1): the `uRefraction*` uniform contract +
`bindRefractionMap` (identity-gated, cubemap-bind
pattern) for region water + prim-water surfaces,
per-sync plan resolution with eye-side-aware eta,
and the `uUseRefraction` 0-until-first-bind guard.

### What landed

- `Linkpoint/MacWaterRefractionContract.swift` —
  eye-side-aware eta (1/1.33 above, 1.33 below for
  IOR, nil for SIMPLE) + the scope note now records
  the screen sample existing on the trunk + the macOS
  seam consuming the plan + the
  `screenSamplePassExists` / `surfaceConsumesRefraction`
  flags flipped to true (the Metal material file
  itself still pending, O87-1).
- `Linkpoint/MacWaterPrimRenderer.swift` —
  `MacWaterPrimUniforms.refractionPlan` (resolved in
  `make` every sync) + `bindRefractionMap` +
  `applyRefractionMapBind` (+ the backend protocol
  method) + the create-time bind in `sync`.
- `Linkpoint/MacEnvironmentRenderer.swift` —
  `bindRefractionMap` + `refractionMapEnabled` flag +
  `applyRegionRefractionMap` /
  `applyRegionRefractionPlan` (+ the backend protocol
  methods) + `refractionPlan(eep:cameraHeight:
  waterHeight:)` + `syncRefractionPlan`.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `syncRefractionMaps(refractionTexture:regionWater:
  primRenderer:)` driving both binds beside the
  cubemap binds (no session state for the per-window
  texture).
- `Linkpoint/MacWaterPrimMaterialContract.swift` —
  the six `uRefraction*` uniform pins + the fragment
  recipe verbatim + `refractionFogFactor` +
  `refractionSampleOffset` pure helpers.
- `docs/WATER-REFRACTION-CONSUMPTION-MACOS.md` (new)
  — the parity spec (decisions D118-1–D118-7,
  divergences D-118-1–D-118-5, findings F118.1–F118.10,
  base follow-up BF-118-1, open items O118.1–O118.4).
- `docs/MIRROR-CYCLE-118.md` (the record).

### What was NOT mirrored (honest scope)

- No base work: `WaterPrimRefraction` /
  `WaterPrimRender` are trunk `core/`, NOT
  linkpoint-base commonMain (BF-118-1 recorded only;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).
- No `.mat` / `.filamat` change: mac-seed holds no
  material file — the trunk recompiled water.filamat
  with matc 1.81 (v81 unlit, new uniforms + sampler
  binding 4); the macOS material arrives with the
  world view (O87-1).
- No live caller drives a bind or applies a uniform
  yet (O118.4): no world view — the bind methods +
  `syncRefractionMaps` + `syncRefractionPlan` are the
  spec the world view must satisfy when it lands.
- No stereo / cubemap per-eye pass: the trunk's mono
  path only renders the pass and samples the last
  mono-pass texture in the stereoscopic preview; macOS
  has no stereo preview or 360° capture either
  (O118.3).
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).

### Decisions (cycle 118)

- D118-1: no new files — the whole chunk lands in the
  five existing files; no pbxproj change.
- D118-2: the prim bind mirrors the trunk's own shape
  (identity gate, loop over live prims) — NOT
  refactored onto the cycle-91 resolver.
- D118-3: the region bind keeps its own
  `appliedRefractionMap` / `refractionMapEnabled` flag
  and inline policy, mirroring the trunk's region bind
  verbatim.
- D118-4: the per-sync plan rides the per-sync
  uniforms struct for prim water (`make`), and a
  `syncRefractionPlan` method for region water (which
  has no per-sync uniforms struct on macOS yet).
- D118-5: `syncRefractionMaps` holds NO session state
  (no `currentRefractionMap`): the pass is one per
  world-view window (D117-4), so the texture is
  per-window, not per-session.
- D118-6: the three cycle-112 non-pins flip to true
  (`screenSamplePassExists`,
  `surfaceConsumesRefraction`) with the macOS meaning
  documented on the flag; the cycle-112 vectors' AE4b/AE4c
  checks are updated in place with SUPERSEDED notes.
- D118-7: the trunk's `WaterRefractionMaterialTest`
  is pinned as source text + transliterated in Python
  (Part AI), not run — no JVM here, no Xcode either.

### Divergences (cycle 118)

- D-118-1: no `.mat` / `.filamat` on macOS — the
  material side is the contract until the world view
  brings a material (O87-1).
- D-118-2: the trunk's `refract()` /
  `getNormalizedViewportCoord()` / `texture()` calls
  live in the `.mat` fragment, which macOS does not
  have — the Swift side pins the recipe as the
  contract the future Metal material must satisfy
  verbatim.
- D-118-3: macOS `bindRefractionMap` takes
  `AnyObject?` (the opaque Filament Metal texture
  handle) where the trunk takes `Texture?`.
- D-118-4: Swift `Float` is 32-bit, the trunk's `Float`
  is 32-bit — no width divergence at these constants.
- D-118-5: the trunk binds in `WorldRenderer.
  syncEnvironment` (every sync); macOS binds in
  `syncRefractionMaps` (every environment sync) — the
  same call site in the macOS shape, same order
  (region first, then prim).

### Findings (cycle 118)

- F118.1: trunk target SHA-verified — commit
  `11b5e5d2`, parent exactly `9ec76b87`, tree
  `1d34a3b9`, committed 2026-12-04T00:52:51Z
  (18:52:51 CST); 9 files +422/−23. All nine blobs
  recomputed; the six parent blobs carry no
  `bindRefractionMap` / `uRefractionMap` /
  `uUseRefraction` reference.
- F118.2: CI on `11b5e5d2` — 4/4 check runs completed
  success. The test files carry exactly 11 `@Test`
  methods each (parent `WaterPrimRefractionTest` had
  10), matching the message's "11/11" claims.
- F118.3: the trunk's `.mat` rules, pinned line by
  line from the fetched `water.mat`: six new uniforms,
  the `uUseRefraction > 0.5` gate read in exactly one
  place, `getNormalizedViewportCoord().xy`,
  `refract(-viewDir, normal, eta)` with the
  `dot(refr, refr) > 0.0001` fallback, per-channel
  spread `(1+P, 1, 1−P)`, `refractFog = 1 -
  exp(-uFogDensity * 0.6 * uRefractionDepth)`,
  `refracted = mix(sampled, refracted, refractFog)`,
  block after the analytic refracted colour and before
  the caustics modulation.
- F118.4: the trunk's resolver change is one line —
  `eta = if (resolvedMode == RefractionMode.IOR) (if
  (eyeBelowWater) IOR else 1f / IOR) else null` — plus
  the KDoc scope rewrite.
- F118.5: the trunk's bind hunks, pinned from the
  diffs: prim renderer 4 `bindRefractionMap` mentions
  (0 in the parent), region renderer 3 (0 in the
  parent), `WorldRenderer` 2 (0 in the parent),
  outside the IBL if/else.
- F118.6: the trunk's `WaterPrimRender.kt` hunk is
  KDoc-only (+5/−4) — the plan shape is unchanged,
  only its consumer arrived.
- F118.7: one `MacWaterPrimUniforms` construction site
  (in `make`), no concrete backend conformance in the
  tree — the two new protocol methods break no
  implementer.
- F118.8: the three known-unverified points are
  carried verbatim from the trunk's `.mat` comment
  (O118.1–O118.3).
- F118.9: no base-seed touch (U-67 in flight), no
  WORK-QUEUE claim; disk 53 GB free at cycle start —
  BELOW the 55 GB floor (source-only, no downloads;
  already reported once — do not re-report).
- F118.10: the stranded cycle-88 record commit
  `c40ef47` is untouched; s287 honoured (PR #6 never
  fetched). Local mac-seed HEAD at cycle start
  `600c34d` (tree `37e9ea0a` == remote head
  `e18f4b3e`'s tree).

### Base follow-ups (cycle 118, not landed)

- BF-118-1: `WaterPrimRefraction` / `WaterPrimRender`
  belong in linkpoint-base commonMain with the rest
  of the water-prims core when they land there (the
  resolver + the plan shape, now with the eye-side-aware
  eta and the shader consumer; the trunk's
  `WaterPrimRefraction` is the shape to port;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).

## Cycle 119 — Per-eye refraction pass: each eye renders its own behind-water scene (2026-12-03)

Target: Android `e5839404` ("feat(water): per-eye
refraction pass for the stereoscopic preview",
parent `11b5e5d2`, tree `f368666b`, committed
2026-12-04T01:48:08Z = 19:48:08 CST Dec 3; 3 files
+88/−18), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary
alone; refs in `hidden_files/c119-ref-android/`
(commit JSON, `RefractionPass-e5839404.kt` blob
`887c04e0` (5,157 B), `WorldRenderer-e5839404.kt`
blob `5baee35d` (148,701 B), `water-e5839404.mat`
blob `7c2c0a51` (27,342 B) — all three blob SHAs
recomputed and matching the API-reported file list;
the parent blobs proving the per-eye hunks are new
are in the same dir (`parent-RefractionPass.kt`
`09b1d311` (5,052 B), `parent-WorldRenderer.kt`
`69e63ee2` (144,562 B), `water-11b5e5d2.mat`
`5570e66d` (27,281 B) — also SHA-verified; none
carries a `refractionPassLeft` /
`refractionPassRight` / `bindWaterRefractionMap`
reference, and the parent water.mat still carries
the stale stereo comment the trunk corrects here).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the PER-EYE
REFRACTION PORT — this chunk CLOSES O118.3 (cycle
118's "stereo samples the last mono-pass texture")
and the per-eye half of O117.2.

### What landed

- `Linkpoint/MacStereoRefractionPass.swift` (new) —
  `MacStereoEye` + `MacStereoRefractionPassBackendFactory`
  + `MacStereoRefractionPasses` (two per-eye
  `MacRefractionPass` instances sharing the mono
  pass's scene/camera; `resize` splits the viewport
  `width / 2` / `width - width / 2`; `render(eye:)`;
  `eyeTexture(_:)`; `destroy()`). One owner per
  world-view window.
- `Linkpoint/MacRefractionPass.swift` — `texture`
  (new, via backend `refractionTexture()`) + the
  stale-note corrections (the 'unconsumed' paragraph,
  the mono-only frame-loop paragraph, the `render()`
  doc).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `bindStereoEyeRefractionMap` (nil eye texture
  leaves the bind alone) + `restoreMonoRefractionMap`
  (mono texture restore on leaving stereo) + the
  `syncRefractionMaps` doc correction.
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  header correction (O118.1–O118.3 → O118.1–O118.2).
- `Linkpoint/MacWaterPrimRenderer.swift` — the
  `bindRefractionMap` doc gains the stereo-caller
  sentence.
- `Linkpoint.xcodeproj/project.pbxproj` — the new
  file registered (`...11A` build + ref).
- `docs/PER-EYE-REFRACTION-MACOS.md` (new) — the
  parity spec (decisions D119-1–D119-10,
  divergences D-119-1–D-119-6, findings
  F119.1–F119.12, base follow-up BF-119-1, open
  items O119.1–O119.4).
- `docs/MIRROR-CYCLE-119.md` (the record).

### What was NOT mirrored (honest scope)

- No live stereo preview: macOS has no stereo
  preview and no world view yet (O87-1) — contract +
  bind wiring + doc only, nothing on screen changes.
- No base work (BF-119-1 recorded only; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).
- No `.mat` / `.filamat` change (trunk: comment
  only).
- No new unit test (trunk: none; macOS: vectors
  Part AJ).
- No iOS code (repo rule; the iOS leg mirrors
  separately).

## Open items

- O85-1: first Xcode build + Simulator/device leg (module
  name, base export spellings, framework linking; the
  `MacWaterVec3` collision F85-1 will fail the build until
  the loop renames one definition).
- O85-2: renderer chunk — draw water in place of the marked
  prim's faces, finite-box side walls, camera-inside /
  underwater (needs Filament water surface; nothing on
  screen changes from this chunk).
  - Cycle 87 closes the first clause of O85-2 in pure Swift
    (footprint + uniforms + reconcile + hide set, behind a
    backend protocol). What remains of it is O87-1 (the
    Filament world-view wiring) and O87-2 (the four trunk
    follow-ups).
- O85-3: first-Xcode-build pins — the base→shell feed for
  the mesh (`PrimMesh` faces → `MacWaterPrimMesh`), the
  face-0 colour (`entry.face(0)?.color`), and the linkset
  chain resolution for child prims.
- O85-4: `ViewerSession` tracker hook (trunk `d` half) —
  wire `MacWaterPrimTracker` events to the
  `RequestObjectPropertiesFamily` send once the base session
  feed exists.
- O85-5: live leg — a real marked prim on the local OpenSim
  (needs a prim with U+2800 hover text + a description;
  Joe-gated).
- O87-1: Filament world-view wiring — implement
  `MacWaterPrimRendererBackend` (entities, footprint buffers,
  water material instance, texture cache + normal-map gate +
  the environment-map bind `uEnvironmentMap` /
  `uUseEnvironmentMap` on the water material instance, with
  the white-placeholder restore on the null bind, plus the
  per-prim underwater instance: `applyWaterPrimUnderwater`
  (the nine `underwater.mat` uniforms — seven from cycle 92
  plus `uLightDir` + `uVolumetric`, the V volumetric lighting
  from cycle 111 — pushed every sync)
  + `setWaterPrimUnderwater` (the swap, only on a crossing)
  + destroying both instances in `destroyWaterPrim`), implement
  `MacReflectionsManagerBackend` (R11F_G11F_B10F cubemap
  texture build + per-face upload, cubemap/flat skybox build,
  scene-skybox install) + `MacRegionWaterEnvironmentBackend`
  (region water's `uEnvironmentMap` / `uUseEnvironmentMap`),
  drive `MacWaterPrimRenderer.sync` on the object-sync cadence
  from the session adapter's cached plans (carrying the
  plan-time eye-inside flag from the adapter's
  `isEyeInsideVolume(for:)` onto each entry), and call
  `macWaterPrimRefractionPlan(entry:eyeBelowWater:)` every
  sync beside the underwater params (cycle 112 — the
  screen-sample pass applies the plan to the sampled scene
  behind the water when it lands), implement
  `MacRefractionPassBackend` (cycle 117 — the second View
  on the same Scene/Camera with the water layer
  deselected, the half-res RGBA8 + DEPTH24 target,
  rendered before the main view, destroyed
  target-then-view; one pass per world-view window,
  resized on window size change; the main View opts into
  the water layer, `setLayerEnabled(WATER_LAYER, true)`),
  and build every water entity on the water layer only
  (region water at creation, prim surfaces + walls in
  `createWaterPrim` / `createWallPrim` — cycle 117),
  drive the
  environment sync on the ~1/s cadence (manager `update` from
  the resolved sky sample, then the adapter's
  `syncEnvironmentMaps` — teardown-null AND rebuild, region
  first then prim — then `destroyRetired`), apply
  `hiddenLocalIds` through the INVISIBLE_APPEARANCE path (with
  the `pbrFp` re-apply sentinel, F87-4), and wire the
  avatar/sculpt/attachment guards + linkset transform
  resolution the trunk's `syncWaterPrims` does.
- O87-2: CLOSED (cycle 92, F92-1) — all four trunk
  follow-ups are landed on the trunk AND mirrored on macOS:
  finite-box side walls (cycle 88), displacer cuts (cycle
  89), reflections cubemap bind (cycle 91), underwater
  variant (cycle 92). No trunk follow-up remains in the
  water-prims stack; what is left is the world-view wiring
  (O87-1) above.
- O95-1: Filament water material landing — the future
  `water.mat` (or its `.filamat`) on macOS must satisfy
  `MacWaterPrimMaterialContract` verbatim (uniform names +
  types, the three scroll coefficients, `t = uTime * 0.5
  * uDynamicWaves` (cycle 105 — the Y gate; Y = 1 is the
  cycle-95 phase time), the `uUseNormalMap > 0.5` gate,
  `uWaterBlend` 0, the analytic-fallback boundary, and
  the Y gate in the analytic phase too —
  `MacWaterDynamicWavesContract`; plus the C caustics
  (cycle 109 — `uCaustics`, default 0, `caustic =
  pow(clamp((1 - normal.z) * 4, 0, 1), 2)` after both
  wave paths from the final post-wake normal,
  `refracted *= 1 + C/10 * caustic`, refracted-only —
  `MacWaterCausticsContract`)); the backend binds the
  resolved map in both slots and applies the per-sync
  uniforms from `MacWaterPrimUniforms.make` onto the
  instance every sync.
- O95-2: `uNormalScaleMap` packing — the exact packing of
  the description's wavelet normal scale
  (`MacWaterPrimUniforms.normalScale`) onto the `.mat`'s
  float3 `uNormalScaleMap` is the backend's decision when
  the material lands, not invented in the contract.
- O104-1: plug the supply + drive it — the session cycle
  plugs the base `LlMesh` decode / `Sculpt.build` into
  `MacWaterPrimMeshSupply`'s providers, wires the supply
  onto `MacWaterPrimSessionAdapter.meshSupply`, and drives
  `planWithSupply` from the world view's reconcile on the
  object-sync cadence (re-invoking every sync so a
  downloading asset plans when it lands); the displacer
  path hands `displacerCut(for:mesh:...)` the same
  triangulated mesh. Until then sculpt prims plan on a
  later sync, never as parametric water.

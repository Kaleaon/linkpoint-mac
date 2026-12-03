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

## Open items

- O85-1: first Xcode build + Simulator/device leg (module
  name, base export spellings, framework linking; the
  `MacWaterVec3` collision F85-1 will fail the build until
  the loop renames one definition).
- O85-2: renderer chunk — draw water in place of the marked
  prim's faces, finite-box side walls, camera-inside /
  underwater (needs Filament water surface; nothing on
  screen changes from this chunk).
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

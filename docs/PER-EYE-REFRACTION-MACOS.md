# Per-eye refraction pass — macOS parity spec (mirror cycle 119)

Cycle 119, 2026-12-03 ~20:40 CST. Target: Android
`e5839404` — "feat(water): per-eye refraction pass
for the stereoscopic preview" (parent `11b5e5d2`,
tree `f368666b`, committed 2026-12-04T01:48:08Z =
19:48:08 CST Dec 3; 3 files +88/−18), read in full
from the GitHub API by the macOS leg itself — never
briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c119-ref-android/`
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
REFRACTION PORT: two per-eye passes (left/right)
sharing the mono pass's scene and camera, resized to
the eye viewports, rendered + bound per eye in the
stereo branch; a null eye texture leaves the bind
alone; leaving stereo restores the mono texture; the
cubemap capture still samples the mono texture. This
chunk CLOSES O118.3 (cycle 118's "stereo samples the
last mono-pass texture") and the per-eye half of
O117.2. It does NOT touch base-seed (U-67 in flight
there; Session 2 flag stands) and makes NO
WORK-QUEUE claim — no base work (trunk `world/`,
not base commonMain).

## What landed

- `Linkpoint/MacStereoRefractionPass.swift` (new) —
  `MacStereoEye` (left/right) +
  `MacStereoRefractionPassBackendFactory` (one backend
  per eye, each creating its own second View on the
  mono pass's Scene + Camera, water layer
  deselected) + `MacStereoRefractionPasses` (owns the
  two `MacRefractionPass` instances; `resize` splits
  the viewport `width / 2` / `width - width / 2`;
  `render(eye:)`; `eyeTexture(_:)`; `destroy()`).
- `Linkpoint/MacRefractionPass.swift` —
  `texture` (new, via backend `refractionTexture()`)
  + the stale-note corrections (the 'unconsumed'
  paragraph, the mono-only frame-loop paragraph, the
  `render()` doc).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `bindStereoEyeRefractionMap` (nil eye texture
  leaves the bind alone) +
  `restoreMonoRefractionMap` (mono texture restore on
  leaving stereo) + the `syncRefractionMaps` doc
  correction (O118.3 closed).
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  header correction (O118.1–O118.3 → O118.1–O118.2).
- `Linkpoint/MacWaterPrimRenderer.swift` — the
  `bindRefractionMap` doc gains the stereo-caller
  sentence.
- `Linkpoint.xcodeproj/project.pbxproj` — the new
  file registered (`...11A` build + ref; live max was
  `...119`, next claim block from `...11B`).
- `docs/MIRROR-CYCLE-119.md` (the record).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-119 section.
- `docs/RENDER-TARGET-PASS-MACOS.md` — O117.2 closed.
- README — the cycle-119 sentence.

## What was NOT mirrored (honest scope)

- No live stereo preview: macOS has no stereo
  preview and no world view yet (O87-1) — this piece
  is the contract + bind wiring + doc, not a runnable
  stereo leg. Nothing on screen changes.
- No base work: the per-eye pass is shell-side
  frame-loop wiring; nothing in this chunk belongs in
  linkpoint-base commonMain (BF-119-1 recorded only;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE
  claim).
- No `.mat` / `.filamat` change: mac-seed holds no
  material file — the trunk changed only a comment in
  water.mat (no material change either).
- No new unit test: the trunk added none (frame-loop
  wiring, compile-verified only); macOS mirrors with
  vectors (Part AJ), not a test file.
- No iOS code: this leg writes only into
  Kaleaon/linkpoint-mac (repo rule); the iOS leg
  mirrors separately.

## Decisions (cycle 119)

- D119-1: One owner class per window
  (`MacStereoRefractionPasses`) holding the two
  per-eye passes. The trunk owns them as fields on
  `WorldRenderer`; macOS has no world view yet
  (O87-1), so the owner is dedicated — one per
  world-view window (one per surface), like the mono
  pass (D117-4): each window has its own viewport +
  camera, so its own pair of targets; the session
  shares the R/D/P plans, not the targets.
- D119-2: The backend factory vends one
  `MacRefractionPassBackend` per eye; each eye backend
  creates its own second View on the SAME Scene and
  the SAME Camera as the mono pass (the world view
  passes the same scene/camera into the factory),
  water layer deselected — the trunk's "same scene and
  camera as the mono pass" rule.
- D119-3: Eye sizing: the left pass takes `width / 2`,
  the right pass `width - width / 2`; each pass halves
  internally, so each eye target is half its eye
  viewport (quarter-res of the full viewport width).
  An odd viewport loses the half pixel on the left
  and the right eye takes the extra column; the split
  never drops or double-counts a column (left + right
  == width exactly).
- D119-4: `MacRefractionPass.texture` added (via
  backend `refractionTexture()`) — the trunk's
  `RefractionPass.texture` mirror. The per-eye bind
  reads it per eye; the mono bind reads it every
  environment sync. No conforming backend exists yet
  (no world view), so the protocol addition breaks
  nothing.
- D119-5: The bind drivers live in the session adapter
  beside the mono driver (`syncRefractionMaps`) —
  the single call-site owner for the pair of binds on
  macOS: `bindStereoEyeRefractionMap` (nil → no-op,
  leaves the bind alone) +
  `restoreMonoRefractionMap` (passes the mono texture
  through, nil allowed per the binds' own nil
  policy). The stereo owner itself holds no bind
  methods — it exposes textures; the adapter owns
  binds.
- D119-6: Frame order pinned: per eye — set the main
  View viewport to the eye half, set the camera pose
  from that eye, render the eye's pass, bind the eye's
  texture, render the main view. The binds land after
  `update()` and before each main render, so they win
  over the ~1/s mono bind for that frame. Leaving
  stereo, the mono branch restores the mono texture
  before the mono pass render — once, on the leaving
  frame, not every mono frame (the ~1/s sync
  re-asserts it after that).
- D119-7: The cubemap capture still samples the mono
  texture (no per-eye pass there) — the capture reads
  `monoPass.texture`, never an eye texture, on the
  trunk and on macOS.
- D119-8: Stale-note corrections mirrored from the
  trunk (its KDoc + water.mat comment corrections):
  the mono pass's 'unconsumed' paragraph, the
  mono-only frame-loop paragraph + `render()` doc, the
  adapter's O118.3 note, the environment renderer's
  O118.1–O118.3 line. A correction lands in the same
  cycle as the change that makes the note stale —
  never left for a later cycle.
- D119-9: No `.mat` / `.filamat` change on either
  side (trunk: comment only) — the material already
  samples `uRefractionMap`.
- D119-10: No new unit test on either side
  (frame-loop wiring, compile-verified only on the
  trunk; vectors on macOS).

## Divergences (macOS vs trunk)

- D-119-1: The trunk owns the per-eye passes as
  `WorldRenderer` fields; macOS has no `WorldRenderer`
  — the dedicated `MacStereoRefractionPasses` owner
  class holds them instead.
- D-119-2: The trunk resizes in `surfaceChanged`;
  macOS has no `surfaceChanged` — the owner is
  resized on the world-view window's size change (the
  NSView frame / window resize in the world view's
  layout pass), at the same cadence the driving
  camera's projection is recomputed.
- D-119-3: The trunk's stereo branch is live code in
  `doFrame`; macOS has no stereo preview and no world
  view — the branch is a contract in the class doc +
  this spec, not runnable code. The per-eye piece is
  honest about that; it does not fake a live leg.
- D-119-4: The trunk binds via `bindWaterRefractionMap`
  (a `WorldRenderer` private fun); macOS binds via the
  session adapter's driver methods (the adapter owns
  the pair of binds on macOS — region first, then
  prim, the trunk's order).
- D-119-5: The trunk's null-eye rule is `?.let` at the
  call site; macOS pins it INSIDE
  `bindStereoEyeRefractionMap` (early return), so the
  world view cannot accidentally pass nil through to
  the binds (which would unbind the region water /
  rebind the placeholder on the prims).
- D-119-6: The trunk's mono-restore bind passes
  `refractionPass.texture` (nullable) into
  `bindWaterRefractionMap`, which binds the white
  placeholder on null; macOS `restoreMonoRefractionMap`
  passes the mono texture through `syncRefractionMaps`
  — the same nil policy, via the two binds' own nil
  handling (region: unbind-if-enabled; prims: apply
  nil to every instance).

## Findings (cycle 119)

- F119.1: Trunk pins — commit `e5839404`, parent
  `11b5e5d2`, tree `f368666b`, committed
  2026-12-04T01:48:08Z = 19:48:08 CST Dec 3; 3 files
  +88/−18 (`RefractionPass.kt` +8/−7,
  `WorldRenderer.kt` +77/−9, `materials/water.mat`
  +3/−2); compare `11b5e5d2...e5839404` exactly 1
  ahead / 0 behind.
- F119.2: All three blob SHAs recomputed from the
  fetched content (`887c04e0` 5,157 B, `5baee35d`
  148,701 B, `7c2c0a51` 27,342 B) and matching the
  API-reported file list; the parent blobs
  (`09b1d311` 5,052 B, `69e63ee2` 144,562 B,
  `5570e66d` 27,281 B) prove the per-eye hunks are
  new — none carries a `refractionPassLeft` /
  `refractionPassRight` / `bindWaterRefractionMap`
  reference, and the parent water.mat still carries
  the stale stereo comment.
- F119.3: The trunk's `RefractionPass` class itself
  is REUSED unchanged — only its KDoc changed. All
  per-eye work is `WorldRenderer` wiring + the .mat
  comment; the macOS mirror reuses `MacRefractionPass`
  the same way (two more instances, no class change
  beyond the `texture` accessor the bind needs).
- F119.4: Eye sizing arithmetic — left `width / 2`,
  right `width - width / 2`; each pass halves
  internally, so eye targets are half the eye
  viewport (quarter-res of the full viewport width);
  odd width: left floor, right remainder; left +
  right == width exactly. Pinned in Python mirrors
  (AJ3) across even, odd, tiny (1 px, 2 px) and
  widescreen widths.
- F119.5: The bind-before-main-render ordering is
  what makes the per-eye texture win over the ~1/s
  mono bind — the mono sync only re-asserts the mono
  texture, never per frame; the per-eye bind lands
  after `update()` and before each main render, so
  for that frame the eye texture is the one bound.
- F119.6: The null-eye rule is a NO-OP, not an
  unbind — the trunk's `?.let` and the macOS early
  return both skip the call entirely. Passing nil
  through would have unbound the region water (its
  bind unbinds-if-enabled on nil) and rebound the
  placeholder on the prims — switching refraction
  off for that eye, exactly what the rule forbids.
- F119.7: The mono-restore bind is a distinct call
  from the sync — it fires once, on the frame the
  preview leaves stereo, not every mono frame. The
  ~1/s sync re-asserts the mono texture after that;
  the restore exists only so the first mono frame
  after leaving stereo does not render a frame of
  right-eye water.
- F119.8: The cubemap capture's mono sampling is
  unchanged — no per-eye pass there on either side;
  the capture reads the mono pass texture on the
  trunk (`syncEnvironment`'s cubemap bind beside
  the mono refraction bind) and on macOS
  (`monoPass.texture`).
- F119.9: No new unit test on the trunk (frame-loop
  wiring, compile-verified only — verify-plan.sh
  scoped ALL RUNS OK, 176 core + 61 material tests,
  + WORLD COMPILE OK); macOS vectors pin the eye
  math + bind policy in Python mirrors instead
  (Part AJ).
- F119.10: The macOS `MacRefractionPass` already had
  the resize no-op + `isReady` guard; the per-eye
  passes inherit them — a resize to the same eye size
  writes nothing, a render before resize is a no-op,
  so the stereo branch never binds a null eye texture
  once the window has been sized.
- F119.11: The macOS `MacRefractionPass` header still
  carried the cycle-117 'unconsumed' paragraph after
  cycle 118 consumed the texture — corrected in this
  cycle alongside the trunk's own KDoc correction
  (D119-8). The cycle-118 leg did not touch this file.
- F119.12: The trunk's CI on `e5839404` (CI #58 +
  Publish #79 success, v2.0.0.79 live 19:58 CST) is
  the trunk's proof; macOS has no Xcode compile on
  this VM — Apple proof pending, as every cycle.

## Base follow-ups (cycle 119, not landed)

- BF-119-1: NONE new — nothing in this chunk belongs
  in linkpoint-base commonMain. The per-eye pass is
  shell-side frame-loop wiring over the trunk's
  `world/` module, not shared core. BF-118-1 still
  stands for the resolver / plan shape
  (`WaterPrimRefraction` / `WaterPrimRender` into
  commonMain when they land there; base-seed
  untouched, U-67 in flight, NO WORK-QUEUE claim).

## Open items

- O119.1: Live stereo preview — the world view must
  implement the stereo branch (O87-1): the viewport
  split, the `cameraRig.resolveStereoEyes`
  equivalent, the per-eye render + bind + main
  render, and the mono restore on leaving stereo.
  Until then the per-eye passes are contract + bind
  wiring + doc.
- O119.2: O118.1 — possible double tone-mapping of
  the sample (trunk `.mat` comment — carried, not
  fixed).
- O119.3: O118.2 — the transparent-blend ghost at low
  opacity (trunk `.mat` comment — carried, not
  fixed).
- O119.4: RENDER-TARGET-PASS-MACOS.md O117.1 still
  reads as open ("shader consumption is the next
  chunk") though it landed in cycle 118 — recorded
  here as a known stale line, out of scope for this
  cycle; a later cycle corrects it with its own
  change, per D119-8.
- O118.3: CLOSED this cycle (stereo samples the last
  mono-pass texture — per-eye passes now exist on
  the trunk and on macOS).
- O117.2: per-eye half CLOSED this cycle; the 360°
  capture half stays open (neither side has a
  per-eye pass there — by design, the capture samples
  the mono texture).
- O87-1: Filament world-view wiring (first Xcode
  build, Simulator/device login, renderer remainder).

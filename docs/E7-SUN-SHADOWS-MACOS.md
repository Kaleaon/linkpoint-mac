# E-7 sun shadows — macOS shell side

**Date:** 2026-12-01 (mirror cycle 39)
**Target:** E-7 sun shadows (design §6), LANDED in Linkpoint-Android
remote main `633acd27` (sessions 251/252/253, complete ~15:30 CST;
capture note
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/sun-shadows-s251.md`).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pure-Swift split resolver + shadow options +
gate + epsilon + session-adapter sync state + cast/receive audit
shape + Settings surfacing (level 1 is live as state). No world
view yet, so nothing casts a shadow on screen — the Filament
Metal shadow-map application is the renderer remainder,
specified below, not faked.
**Files:** `Linkpoint/SunShadow.swift` (new),
`Linkpoint/PunctualLightSessionAdapter.swift` (sun-shadow sync
state + `sunShadowSync` + `resetSunShadow`; `shadowDetail` doc),
`Linkpoint/SpotShadow.swift` (level-1 no-op claims corrected),
`Linkpoint/LinkpointApp.swift` (Shadows-pane comment),
`Linkpoint.xcodeproj/project.pbxproj` (SunShadow.swift),
`README.md` (status), this spec, `docs/MIRROR-CYCLE-39.md`
(cycle record).
**Verification:** `cycle39-macos-e7-vectors.py` — see §9.

## 1. What E-7 is (design §6, session 251)

The viewer renders 4 sun shadow maps from
`LLPipeline::generateSunShadow` (`pipeline.cpp:9913–10697`);
guard `:9915` returns unless deferred AND `RenderShadowDetail
> 0`. The split distances are computed inline (`:10102–10134`,
no helper): a per-split power law whose exponent varies with
the light direction relative to the camera axes — NOT a
uniform/log blend. The trunk ports the formula exactly;
Filament takes the same splits as fractions of the camera
near→far range (`LightManager.ShadowOptions.cascadeSplitPositions`,
1.81 `LightManager.h:276`, defaults `{0.125, 0.25, 0.50}`).

The trunk is a Filament CSM, not the viewer's deferred probe:
one directional sun light carries the viewer's 4-split CSM when
`shadowDetail ≥ 1`; the moon is free — the sun entity direction
already follows the scene light direction
(`MacEnvironmentLight.lightDirection`, sun/moon/black, E-1), so
the same CSM serves the moon at night.

## 2. Decided pins (D-E7-1 … D-E7-14)

- **D-E7-1 — Split formula verbatim.** `macResolveSunShadowSplits`
  ports `pipeline.cpp:10102–10134` exactly: `near =
  clamp(nearClip, 0.01, 4.0)`, `far = min(clamp(farClip, 16,
  512), cameraFar)`, `range = far − near`; `da = 1 −
  max(|lightDir·up|, |lightDir·leftAxis|)` raised to
  `splitExponent.z`; `sxp = splitExponent.y +
  (splitExponent.x − splitExponent.y) * da`; plane i is `near +
  range * ((i+1)/4)^sxp`; plane 0 is then padded ×1.25
  (`pipeline.cpp:10135`). `lightDir` is the direction the
  light travels (the negative of the "direction towards the
  light" the shell stores). `da` is coerced to [0, 1] (guards
  a non-unit direction against a NaN `pow`).
- **D-E7-2 — Camera planes as near/far inputs.** The viewer's
  near/far inputs come from the visible-extents AABB
  (`-max.mV[2]` / `-min.mV[2]*2`, `:10102–10108`); the shell
  has no visible-point-cloud query, so it passes the camera
  planes instead (near `0.1`, far `RenderFarClip 256`) — a
  deliberate simplification, recorded (same as the trunk).
  The clamps are the viewer's and are applied in the resolver.
- **D-E7-3 — Fractions for Filament.** The resolver returns
  both the absolute clip planes and the first three planes as
  fractions of (`near`..`far`) for
  `ShadowOptions.cascadeSplitPositions`. Fractions are the
  unpadded x values, except plane 0 (×1.25 padding).
- **D-E7-4 — Map size.** `macBlurHappySize` ports
  `pipeline.cpp:969–979`: `U32(x * scale + 16.0f) & ~0xF`.
  The viewer's sun maps are rectangular
  (`BlurHappySize(resX) × BlurHappySize(resY)`); Filament
  takes one square `mapSize`, so the shell uses the larger of
  the two (a deliberate mapping decision — the wider
  dimension keeps its resolution, the narrower is
  oversampled).
- **D-E7-5 — Gate.** Sun shadows run iff `RenderShadowDetail
  ≥ 1` (guard, `pipeline.cpp:9915`). Level 1 is no longer a
  no-op on macOS: the E-7 state landed here, so the Shadows
  pane says so (see §7).
- **D-E7-6 — Split cap (record only).** Split `j` is skipped
  when `j > shadowSplits` (`:10196–10197`), so the count is
  `shadowSplits + 1` clamped to [1, 4] — at the default 3 all
  four render. The shell always renders 4 Filament cascades
  (the cap is not surfaced in the UI); `macSunSplitCount`
  is kept for the record and for the mirror shells.
- **D-E7-7 — In-place apply (1.81).** Filament 1.81 exposes
  `setShadowOptions` on the API, so option changes apply in
  place on the light instance — the entity rebuild the 1.53.4
  chunk needed is gone. The on/off gate is the runtime
  `setShadowCaster` toggle. Both calls take the light
  INSTANCE (`getInstance`), not the entity — passing the
  entity int is the entity-vs-instance bug Joe's crash fix
  removed. The sync returns a decision, never a Filament
  call; the world view's apply step does `getInstance` with
  a 0-guard, mirroring the trunk's own `sunInst` pattern.
- **D-E7-8 — `cascadeSplitPositions` is a setter, not a
  field.** In 1.81 it is `setCascadeSplitPositions(float[])`;
  a field assignment would not compile. (`mapSize` /
  `shadowCascades` are public fields.)
- **D-E7-9 — Hysteresis epsilon 0.02.**
  `macSunSplitApplyEpsilon` (a trunk tuning choice, not a
  viewer value): the viewer recomputes its splits every
  frame because its 4 maps are separate targets, but the
  shell applies its Filament options in place, so every
  option change touches the shadow maps. Fractions move
  continuously as the camera orbits, so the sync re-applies
  only when a fraction moved by more than 0.02 — small
  enough that the cascade boundaries stay viewer-faithful,
  large enough that orbiting does not churn the maps.
- **D-E7-10 — Environment cadence, not per frame.** The
  world view drives `sunShadowSync` on the environment
  cadence (~1/s), like the trunk (`WorldRenderer.kt:864`
  calls `syncSunShadows` from the environment sync).
- **D-E7-11 — Applied state advances only on apply.** The
  sync method does NOT mutate: the caller applies the
  returned decision through the backend and records it via
  `MacSunShadowSync.record(_:)` after a successful apply.
  `reset()` on region change / logout (called alongside
  `PunctualLightSessionAdapter.resetLightFades()`).
- **D-E7-12 — Bias is record, not application.** The
  viewer's `RenderShadowBias −0.002` / `RenderShadowOffset
  0.01` are in the viewer's shadow-map units and do not map
  onto Filament's world-unit `constantBias` / unitless
  `normalBias` (`ShadowOptions`, `LightManager.h:238–502`);
  the shell starts on the Filament defaults (`constantBias
  0.001`, `normalBias 1.0`) and tunes on-device. All
  bias/offset/error/noise/blur values in
  `MacSunShadowViewerDefaults` are the pinned record.
- **D-E7-13 — Caster/receiver audit.** The world-view flip
  is a lookup (`macSunShadowCastReceive`): prims + terrain
  cast + receive; water false/false as landed (the trunk's
  `buildWater()` sets both false — the viewer receives on
  water, a recorded deviation); sky /
  clouds / stars / discs false/false; particles cast false
  (receive true, unlit so a no-op); HUD false/false.
  Filament defaults are `castShadows` false /
  `receiveShadows` true (`RenderableManager.h:336–348`) —
  the audit states the explicit value for every surface so
  the flip never leans on a default.
- **D-E7-14 — No wire numbers.** E-7 has no wire numbers —
  nothing in this chunk numbers a message, and no trunk wire
  number is copied here. Standing warning (F393.1): the
  trunk's ScriptDialog wire numbers are wrong per the master
  template — recorded in `docs/SCRIPT-DIALOGS-MACOS.md`.
  Never reintroduce a trunk wire number into the sun-shadow
  files; the vectors script asserts the new/edited Swift
  files contain no standalone wire-number tokens of that
  class.

## 3. Viewer defaults (settings.xml at cf58687, raw read)

Pinned verbatim in `MacSunShadowViewerDefaults` (see
`SunShadow.swift` for the field-by-field record):

| Setting | Default |
|---|---|
| `RenderShadowDetail` | 2 |
| `RenderShadowSplits` | 3 |
| `RenderShadowSplitExponent` | (3, 3, 2) |
| `RenderShadowResolutionScale` | 1.0 |
| `RenderShadowBias` | −0.002 |
| `RenderShadowOffset` | 0.01 |
| `RenderShadowBiasError` | −0.007 |
| `RenderShadowOffsetError` | 0.0 |
| `RenderShadowNoise` | −0.0001 |
| `RenderShadowErrorCutoff` | 5.0 |
| `RenderShadowFOVCutoff` | 0.8 |
| `RenderShadowGaussian` | (3, 2, 0) |
| `RenderShadowBlurSize` | 1.4 |
| `RenderShadowBlurSamples` | 4 (viewer actually uses 7) |
| `RenderShadowBlurDistFactor` | 0 |
| `RenderShadowProjOffset` | 0.0 |
| `RenderShadowProjExponent` | 0.5 |
| `RenderFarClip` | 256.0 |

There is NO `RenderShadowMapSize` and NO
`RenderShadowDarkness` in `settings.xml` — do not invent
them (the capture's structural corrections stand).

## 4. The macOS shape

`SunShadow.swift` resolves; `PunctualLightSessionAdapter`
owns the per-session sync state (`sunShadow`) + the
session's `shadowDetail` and the `sunShadowSync` /
`resetSunShadow` entry points; the world view applies the
decision against the engine through the backend (the
renderer remainder, §6). NO Filament engine exists in the
shell yet (no world view, no `Engine`, no `LightManager`) —
the sync is exercised against the decision only, exactly as
the cycle-19 Filament piece is.

## 5. macOS parameters (translation, never an iOS copy)

- The sync is per-SESSION, not per-window: one adapter owns
  one shadow-detail value and one applied sun-shadow state,
  shared by every world-view window of that session. One
  driving camera per frame (the active/focused world view);
  multi-window multi-camera selection is a follow-up, not
  silently modelled.
- The camera basis (`cameraUp`, `cameraLeft`), the viewport
  size, and the camera far plane come from the focused world
  view — the adapter takes them as parameters; it never
  guesses a camera. No defaults on the camera parameters — a
  guessed camera would silently misplace every cascade.
- The sync callback once the world view lands is
  CVDisplayLink, not iOS's CADisplayLink; the caller drives
  it explicitly until then (the environment cadence, ~1/s).
- The shadow-detail pref persists per machine in UserDefaults
  for now (the LOD precedent — per-machine vs per-account
  scope is UNDECIDED, O-LOD-UI-4, and this chunk does NOT
  decide it for shadows either).
- Types are the macOS tree's: `SIMD3<Float>` directions and
  `Float` scalars (iOS uses `[Double]`).
- Threading: this file adds no thread and no actor — the
  caller owns the thread, exactly as the adapter does.

## 6. Renderer remainder (specified, not faked)

When the world view lands, the apply step (one place, in the
world view's environment sync):

1. Takes the `MacSunShadowApply` from
   `PunctualLightSessionAdapter.sunShadowSync`.
2. Resolves the sun light instance with `getInstance` and a
   0-guard (never the entity int).
3. If `options` is non-nil: builds the Filament
   `ShadowOptions` (`mapSize` = the decision's map size,
   `shadowCascades` = 4, `cascadeSplitPositions` via the
   SETTER with the decision's fractions) and calls
   `setShadowOptions(instance, options)`.
4. If `caster` is non-nil: calls `setShadowCaster(instance,
   caster)`.
5. Records the decision with `sunShadow.record(_:)` — only
   after a successful apply.
6. Applies the cast/receive audit (`§2 D-E7-13`) to the
   prim / terrain / dome renderables as they are created.

Until then: no sun entity, no shadow map, no on-screen look,
no bias tuning. The first Xcode build must confirm the
`setShadowOptions` / `setShadowCaster` spellings against the
macosArm64/macosX64 framework headers (TODO pin in
`SunShadow.swift`).

## 7. Settings surfacing

The Shadows pane of the menu-bar Settings window (⌘,) already
surfaces `RenderShadowDetail` 0/1/2 under the viewer labels.
This cycle corrects what it says about level 1: it is no
longer a no-op — level 1 enables the sun shadow maps only
(the E-7 CSM state, resolved and held by the session
adapter), and the pane says nothing casts on screen until
the world view lands. Level 2 adds the spot shadow maps.
The pane is keyboard-first (Tab through the controls, arrow
keys between the radio rows, Return commits, Escape closes);
no touch targets, no safe areas, no sheets. The
`LinkpointApp` onChange seam stays persist-only until a
session exists (the LOD draw-distance precedent); the
session cycle pushes the value into the adapter's
`shadowDetail` when a session exists.

## 8. Gaps (G-E7-1 … G-E7-5) and open items (O-E7-1 … O-E7-3)

- **G-E7-1 — No world view, no engine.** The Filament Metal
  shadow-map application (§6) is unbuilt. Nothing casts a
  shadow on screen; the sync decision is exercised only
  against its own state.
- **G-E7-2 — No on-screen look, no bias tuning.** Filament
  defaults until on-device tuning (see D-E7-12).
- **G-E7-3 — No visible-point-cloud fit.** The trunk's
  camera-plane stand-in (D-E7-2) is a deliberate
  simplification; the viewer's AABB-derived near/far fit has
  no shell analogue yet.
- **G-E7-4 — No per-split ortho/perspective fit, no 5-tap
  PCF, no blur passes.** Filament fits its own atlas and
  does its own PCF; the viewer passes have no Filament
  analogue.
- **G-E7-5 — `RenderShadowSplits` cap not surfaced in the
  UI.** The shell always renders 4 cascades (D-E7-6).
- **O-E7-1 — First Xcode build.** `setShadowOptions` /
  `setShadowCaster` spellings against the macosArm64/macosX64
  framework headers; module name; framework link.
- **O-E7-2 — Live leg (Joe-gated).** On-screen sun shadows
  against the local OpenSim, then the live grid; bias tuning
  on-device.
- **O-E7-3 — Per-machine vs per-account scope of the shadow
  detail** (O-LOD-UI-4) — undecided, not decided here.

## 9. Test vectors

All expected values below are hand-computed from the formula,
not copied from a run (the same numbers the trunk's
`SunShadowTest` pins, 9/9). The vectors script
(`cycle39-macos-e7-vectors.py`) transliterates the Swift
resolver into Python and checks each one; float tolerance
1e-3 on planes (the trunk's own tolerance — `0.1f` and the
`255.9f` range are not exact in float, so the hand-computed
double differs from the float result by up to ~5e-4),
1e-6 on exact fractions.

Conventions: `up = (0, 0, 1)`, `left = (0, 1, 0)`,
`down = (0, 0, −1)` (sun straight overhead, light travels
down −Z), `east = (1, 0, 0)` (sun on the horizon, light
travels +X). Default exponent `(3, 3, 2)`; near `0.1`, far
`256`, camera far `1100` unless stated.

- **V-E7-1 — Noon splits use the default exponent.** `da =
  1 − max(1, 0) = 0 → sxp = 3`. `x = (i+1)/4` cubed:
  `0.015625, 0.125, 0.421875, 1.0`. Planes `[5.123046875,
  32.0875, 108.05828125, 256]` (plane 0 already ×1.25).
  Fractions `[0.019629, 0.125, 0.421875]` (plane 0 is the
  padded fraction; fractions 1/2 are the unpadded x values).
- **V-E7-2 — Exponent follows the light direction.**
  Non-default exponent `(1, 2, 1)`: overhead sun → `da = 0
  → sxp = 2`, planes `[20.1171875, 64.075, 144.04375,
  256]`; horizon sun → `da = 1 → sxp = 1`, planes
  `[80.09375, 128.05, 192.025, 256]` (the splits spread
  uniformly).
- **V-E7-3 — Default exponent is direction-inert.** `(3, 3,
  2)`: `sxp = y + (x − y) * da = 3` for every `da` — the
  overhead and horizon planes are identical. Pinned so a
  future default change is a deliberate edit, not a silent
  behaviour change.
- **V-E7-4 — Near/far clamps apply.** Near `0.001` → `0.01`,
  far `5` → `16`, plane 3 = `16`; near `10` → `4`, far
  `1000` → `512`.
- **V-E7-5 — Planes strictly increasing; fractions in
  [0, 1] and increasing; 4 planes, 3 fractions.**
- **V-E7-6 — `blurHappySize` rounds down to sixteen.**
  `(1920, 1.0) → 1936`, `(1080, 1.0) → 1088`, `(1366, 1.0)
  → 1376`, `(100, 0.5) → 64`, `(1920, 0.5) → 976`, `(0,
  1.0) → 16`.
- **V-E7-7 — Composed options take the max dimension.**
  `(1920, 1080) → mapSize 1936`, fractions `[_, 0.125,
  0.421875]`; `(800, 600) → 816`.
- **V-E7-8 — Gate.** `sunShadowsEnabled(0)` false; `(1)`
  true; `(2)` true.
- **V-E7-9 — Split cap.** `sunSplitCount(3) = 4`, `(2) =
  3`, `(1) = 2`, `(0) = 1`, `(10) = 4`, `(−1) = 1`.
- **V-E7-10 — Hysteresis.** First sync applies options +
  caster; an identical second sync applies nothing; a
  fraction moved `0.01` applies nothing; a fraction moved
  `0.03` re-applies options only; a map-size change
  re-applies options; a detail change `2 → 0` toggles the
  caster off (options unchanged); `reset()` makes the next
  sync re-apply everything.
- **V-E7-11 — Cast/receive audit.** prim `(true, true)`,
  terrain `(true, true)`, water `(false, false)`, sky /
  cloud / star / disc / hud `(false, false)`, particle
  `(false, true)`.
- **V-E7-12 — Swift balance + pbxproj.** Every Swift file
  in `Linkpoint/` balance-checks (mode-stack scanner:
  strings with `\(...)` interpolation, raw `#""#` strings,
  and comments handled); pbxproj definitions are unique
  with no dangling references; the two Sources phases hold
  the same 74 files as on disk (SunShadow.swift in both,
  once per phase).
- **V-E7-13 — No wire numbers.** The new/edited Swift files
  contain no standalone wire-number tokens of the F393.1
  class; `E7-SUN-SHADOWS-MACOS.md` names no wire numbers.
- **V-E7-14 — OpenSim leg.** The local grid answers
  HTTP 404 (grid listening).

## 10. Deliberate differences from the trunk

- **Swift, not Kotlin** — same formula, same constants,
  same tolerances; `Float` throughout (macOS tree
  convention), `SIMD3<Float>` directions (iOS uses
  `[Double]`).
- **State is a struct, applied by the caller** — the trunk's
  `syncSunShadows` mutates `appliedSunShadowOptions` /
  `appliedSunShadowCaster` inside the sync; the macOS
  `MacSunShadowSync.sync` is pure (returns the decision)
  and the caller records via `record(_:)` after a
  successful apply — the caller owns the thread, and the
  applied state advances only when the apply actually ran.
- **The viewer defaults live in one struct**
  (`MacSunShadowViewerDefaults`) with the bias/offset/error
  values marked record-only, where the trunk keeps them in
  the design doc and the file KDoc.
- **The cast/receive audit is a lookup function**
  (`macSunShadowCastReceive`) rather than prose in the
  renderer — the world view has no renderables yet, so the
  flip is specified as data, not code.

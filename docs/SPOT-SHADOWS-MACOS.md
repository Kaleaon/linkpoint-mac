# Spot shadows (E-3 remainder) — macOS shell side

Mirror cycle 25, 2026-12-01. Android landed the spot-shadow chunk in
remote main `5c28af5b` (local `22095e8`, sessions 241/242); this is the
macOS translation of that chunk — design §6, E-3 remainder, the
viewer's 2 spot shadow maps.

## What the viewer does (design §6, pinned cf58687)

- Allocation: `allocateShadowBuffer` (`pipeline.cpp:1004–1010`)
  allocates 2 spot maps when `RenderShadowDetail > 1`; 4 sun maps
  when `> 0` (`:981–990`). State: `pipeline.h:777–780`
  `mShadowSpotLight[2]` / `mSpotLightFade[2]` /
  `mTargetShadowSpotLight[2]`.
- Selection is NOT nearest and NOT `mNearbyLights` order — projected
  screen pixel area: `LLVOVolume::updateSpotLightPriority`
  (`llvovolume.cpp:3334–3352`) scores `mSpotLightPriority =
  gPipeline.calcPixelArea(pos, LLVector3(r,r,r), *camera)`
  (`:3352`), evaluated at a doubly-offset point
  (`llvovolume.cpp:3342–3350`): `pos = light position + (spot
  direction × r) − (camera at-axis × r)` — first pushed forward
  along the beam by the radius (`:3345–3347`), then pulled back
  along the camera's forward axis by the same radius
  (`:3349–3350`). `getSpotLightPriority` is `:3329–3331`; the
  update early-returns during cube snapshots (`:3336–3339`).
- `setupSpotLight` (`pipeline.cpp:9126`, `:9195–9245`)
  insertion-sorts into the 2-slot `mTargetShadowSpotLight` by
  priority — the two largest projected pixel areas win; slot/fade
  via `PROJECTOR_SHADOW_INDEX` (`:9205`) / `PROJECTOR_SHADOW_FADE`
  (`:9207–9213`). Cross-fade in `generateSunShadow`
  (`pipeline.cpp:9913`): `gen_shadow = RenderShadowDetail > 1`
  (`:10517`), per-slot fade (`:10530–10553`), render loop 2
  (`:10562–10563`), matrix `mSunShadowMatrix[i+4]` (`:10629`),
  `renderShadow(view[i+4], proj[i+4], …)` (`:10657`).
- `RenderShadowDetail`: `settings.xml` `:9452`, S32, default 2; UI
  0 None / 1 Sun/Moon / 2 Sun/Moon + Projectors; sun ≥ 1, spot ≥ 2
  (`pipeline.cpp:981` vs `:1004`; `llviewershadermgr.cpp:818–828`
  `SUN_SHADOW` ≥ 1, `SPOT_SHADOW` ≥ 2); level 3 keeps colour writes
  (`pipeline.cpp:9555`, variance shadow mapping — inference, not a
  documented level); `RenderShadowSplits` (3) caps sun splits only;
  `RenderShadowResolutionScale` (1.0) scales map resolution.
- Sampling: `class1/deferred/shadowUtil.glsl` — spot samplers
  `shadowMap4–5` (`:36–37`); `pcfSpotShadow` `:73–95` (5 taps,
  ×0.2); `sampleSpotShadow` `:197–242`. Consumed in
  `class2/deferred/spotLightF.glsl` (`proj_shadow_idx` `:48`,
  `shadow_fade` `:49`; `:116–121`; multiplies PBR intensity `:176`,
  diffuse `:211`, specular `:233`, env reflection `:262`; ambiance
  unshadowed `:213–214`).
- Deferred-only: `generateSunShadow` returns if `!sRenderDeferred`
  (`:9915`); no spot-shadow code in the forward path.
- Casters: base `LLDrawPool::getNumShadowPasses` returns 0 / empty
  `renderShadow` (`lldrawpool.cpp:233–242`); only tree/avatar/terrain
  pools override; prims cast via `LLPipeline::renderShadow`
  (`pipeline.cpp:9480`). Receivers: every surface lit by the
  deferred spot/projector pass (per-pixel light map).

## Android surface (the source this mirrors)

| Android piece | macOS mirror |
|---|---|
| `SpotShadow.kt` — `MAX_SPOT_SHADOWS` 2, `SPOT_SHADOW_DETAIL_MIN` 2, `SHADOW_DETAIL_DEFAULT` 2, `MIN_SHADOW_DISTANCE` 0.001, `spotShadowPriority`, `selectSpotShadowLights` | `Linkpoint/SpotShadow.swift` — `macMaxSpotShadows`, `macSpotShadowDetailMin`, `macShadowDetailDefault`, `macMinShadowDistance`, `macSpotShadowPriority`, `macSelectSpotShadowLights` |
| `FilamentLightSpec` gains `radius` | `MacFilamentLightSpec` gains `radius` (filled in `macResolveFilamentLights`, in `==`) |
| `WorldRenderer.syncLights` — `selectSpotShadowLights` per frame, `createLightEntity(spec, visibility, castsShadow)`, `appliedLightShadow` rebuild-on-flip | `MacFilamentLightSync.sync(specs:shadowWinners:backend:)` + `appliedShadow`; `MacFilamentLightBackend.createLight(spec:castsShadow:)` |
| `WorldRenderer.shadowDetail` (`@Volatile`, default 2) + `camAt` from the lookAt target | `PunctualLightSessionAdapter.shadowDetail` (default 2) + `cameraAt` parameter (world view's lookAt direction) |
| `Prefs.shadowDetail` (global, `shadow_detail`, default 2, clamped 0...2) + ViewerHost flow + WorldScreen `LaunchedEffect` + MoreScreens radio rows (0/1/2, viewer labels) | `MacShadowDetailSettingsStore` (UserDefaults `linkpoint.shadowDetail`, default 2, clamped 0...2) + `ShadowDetailSettingsView` (Shadows pane, radio rows, viewer labels) |
| `SpotShadowTest` 12/12 | Vectors T1–T12 below, recomputed by fresh Python transliteration (`cycle25-macos-spot-shadows-vectors.py`) |

## What landed

- `Linkpoint/SpotShadow.swift` (new) — constants, priority,
  selection, settings model + store, Settings view.
- `Linkpoint/FilamentLights.swift` — `MacFilamentLightSpec.radius`
  (+ `==`, + resolver fill); `MacFilamentLightBackend.createLight`
  takes `castsShadow` (protocol doc updated — the old
  "castShadows(false) on EVERY entity" line is superseded);
  `MacFilamentLightSync` gains `appliedShadow` +
  `sync(specs:shadowWinners:backend:)` (rebuild on a shadow-slot
  flip, exactly like a point↔spot flip) + `castsShadow(for:)`
  inspection; the no-winners `sync(specs:backend:)` overload keeps
  the cycle-19 behaviour (nothing casts shadows) for callers that
  do not select yet. `docs/FILAMENT-LIGHTS-MACOS.md` updated with
  the supersession note.
- `Linkpoint/PunctualLightSessionAdapter.swift` —
  `shadowDetail` (default 2) +
  `filamentLightSpecsAndShadowWinners(...)` (one `updateFaded`
  frame → resolve → select; the world view's once-per-frame call)
  + `spotShadowWinners(...)` (inspection / vectors entry — it runs
  a frame, so never call it alongside `filamentLightSpecs` in the
  same frame: two calls would advance every fade by 2× the frame
  interval).
- `Linkpoint/LinkpointApp.swift` — `shadowDetailSettingsStore` at
  app level; SHADOWS tab (eighth pane) in the Settings window.
- `Linkpoint.xcodeproj/project.pbxproj` — `SpotShadow.swift` in
  Sources, fresh ids `...36`/`...37` above the verified max
  (`...35`).
- `docs/SPOT-SHADOWS-MACOS.md` (this file) + `docs/MIRROR-CYCLE-25.md`.
- README status updated.

## The selection rule, restated

Priority = projected-area proxy `(radius/distance)²` at the
doubly-offset point `position + direction × radius − cameraAt ×
radius` (the constant screen factor cancels in ranking, so the
proxy ranks identically to pixel area for a fixed frame). Top 2
win; ties keep input order (Swift's `sorted(by:)` is stable,
matching the viewer's insertion sort). Spots only — point lights
never win (no projection frustum to shadow-map). Radius ≤ 0
scores 0. Distance clamps at 0.001 so a camera sitting on the
evaluation point scores finite, not infinite. Gate: `shadowDetail`
≥ 2, else empty. Level 1 is a no-op (sun shadows are a later gap).

## Slot changes snap (recorded deviation)

Filament 1.53.4 `LightManager` has no `setCastShadows` (only
`Builder.castShadows`, `LightManager.h:465`), so winning or losing
one of the 2 slots rebuilds the entity — the same rebuild as a
point↔spot flip. The viewer's `PROJECTOR_SHADOW_FADE` cross-fade
has no Filament analogue. `LightFade` still fades the light's
intensity; only the shadow appears/disappears with the slot.

## Casters / receivers (the world-view chunk's application)

No world view exists yet, so nothing here flips a renderable.
When it lands, it flips (Android session-241 mapping): prim
`Drawn` renderables to `castShadows(true)` + `receiveShadows(true)`
(viewer `renderShadow` renders prims; all lit surfaces receive via
the light map); terrain to `castShadows(true)` (viewer terrain pool
renders into shadow maps; `receiveShadows` stays the Filament
default true); the environment dome (sky/water/clouds/stars) stays
false/false. The sun stays `castShadows(false)` — the 4-split sun
shadow chunk is separate and later. Cost: only the ≤ 2 winning
spot entities render shadow maps; the prim/terrain cast flip costs
nothing while no light casts shadows.

## macOS parameters

- Selection is per-SESSION, not per-window: one adapter owns one
  `shadowDetail` and one winner set, shared by every world-view
  window of that session (the same single-set shape as the
  adapter's faded set). One driving camera per frame (the
  active/focused world view); multi-window multi-camera selection
  is a follow-up, not silently modelled.
- `cameraAt` comes from the world view's lookAt direction —
  (lookAt target − camera position), normalised — the Android
  derivation (`WorldRenderer.kt:383`: `(targetX, targetY,
  targetZ+1) − camPos`, where the target is the orbit target —
  own avatar position or region point — and +1 m in Z is the
  lookAt height, `:237,245,250-252`). The adapter takes it as a
  parameter; it never guesses a camera.
- The frame callback is CVDisplayLink, not iOS's CADisplayLink;
  the caller drives it explicitly until the world view lands.
- Threading: no new thread, no actor — the caller owns the
  thread, exactly as the adapter does.
- Types are the macOS tree's: `SIMD3<Float>` positions,
  `simd_quatf` render rotations, `Float` scalars.
- The Settings surface is a pane of the menu-bar Settings window
  (⌘,) — the iOS app has no menu bar and no Settings window; its
  shadow UI is a Preferences screen instead. Mouse + keyboard
  first: Tab moves through the controls in order, the radio group
  is one Tab stop and arrow keys move between the three rows,
  Return commits, Escape closes the Settings window (standard
  macOS behaviour). No touch targets, no safe areas, no sheets.
- The shadow-detail pref is a RENDERING pref: it persists per
  machine in UserDefaults for now (the LOD precedent —
  per-machine vs per-account scope is UNDECIDED, O-LOD-UI-4,
  and this file does NOT decide it for shadows either; the
  store is the one seam that moves if Joe decides per-account).
- The Shadows pane is its own Settings tab for now, the LOD
  precedent: the Graphics pane's six renderer rows arrive with
  the renderer prefs (M3), and the Shadows row moves into the
  Graphics pane then.

## Test vectors (T1–T16)

Recomputed by a fresh Python transliteration of the Swift in
`hidden_files/test-vectors/cycle25-macos-spot-shadows-vectors.py`
(the Android `SpotShadowTest` goldens, translated — camera at the
origin looking down −Z unless stated):

- T1 gate off below 2: one spot at (0,0,10) → detail 0 and 1 both
  empty; `macSpotShadowDetailMin` == 2.
- T2 gate on at 2+: same spot → detail 2 and 3 both `{1}`;
  `macShadowDetailDefault` == 2.
- T3 point lights never win: a huge close point (radius 20 at
  (1,0,0)) still loses to a small far spot at (0,0,50) → `{2}`.
- T4 cap is the 2 highest priorities: spots at z 30 / 10 / 20 →
  `{2, 3}`.
- T5 empty and no-spots are empty: `[]` and `[point at origin]`
  → empty.
- T6 golden at the doubly-offset point: spot at (0,0,5), radius
  5, shining −Z, camera looking −Z → eval (0,0,5), d = 5,
  priority 1.0 exactly.
- T7 closer beats farther at equal radius: z 10 / 20 / 30 →
  near > far; selection from `[far, mid, near]` → `{1, 2}`.
- T8 bigger beats smaller at equal distance: radius 10 vs 2 at
  z 20 → big > small.
- T9 double offset decides: same position (10,0,0), radius 2,
  camera looking −Z. Shining −X → eval (8,0,2), d = √68,
  priority 4/68; shining −Z → the offsets cancel, eval (10,0,0),
  d = 10, priority 0.04 exactly; shining +X → eval (12,0,2),
  d = √148, priority 4/148. Selection from `[away, sideways,
  towards]` → `{1, 2}`. The −Z case pinning eval to the light
  position is the double-offset rule showing: without the
  camera-at pull-back it would score (2/√104)² instead.
- T10 ties keep input order: three identical spots (ids 5/6/7
  at (0,0,10)) → `{5, 6}`.
- T11 radius zero scores zero: spot radius 0 at (0,0,1) →
  priority 0; among `[zero, normal(50), nearer(10)]` with cap 2
  → `{2, 3}`.
- T12 camera on the eval point is finite: spot at the origin,
  radius 5, shining −Z, camera at the origin looking −Z → eval
  (0,0,0), distance clamps to 0.001, priority (5/0.001)² =
  25,000,000 (float32 slack ±10) — finite, not infinite/NaN.
- T13 sync rebuild matrix (source pins): `appliedShadow`
  tracked beside the applied spec; a shadow-slot flip destroys
  + recreates (the rebuild condition includes the shadow flag);
  `createLight` receives `castsShadow`; stale destroy and
  `teardown`/`reset` clear `appliedShadow`; the no-winners
  overload delegates with `[]`.
- T14 adapter (source pins): `shadowDetail` default 2 on the
  adapter; `filamentLightSpecsAndShadowWinners` runs one
  `updateFaded` frame then resolves then selects; `spotShadowWinners`
  delegates to it; the once-per-frame rule is documented on both.
- T15 settings (source pins): store key `linkpoint.shadowDetail`,
  default 2, clamp 0...2; viewer labels None / Sun/Moon /
  Sun/Moon + Projectors; picker is a radio group; level-1 no-op
  line present; reset button restores the viewer default.
- T16 wiring (source pins): `SpotShadow.swift` in the pbxproj
  Sources phase with fresh ids; the SHADOWS tab in
  `LinkpointApp.swift` with the app-level store; no iOS code; no
  base-seed, design, or Linkpoint-Apple writes.

## Verification

- `cycle25-macos-spot-shadows-vectors.py` — T1–T16, all pass
  (see `docs/MIRROR-CYCLE-25.md` for the count).
- `cycle25-macos-check.py` — Swift balance (strings with
  interpolation + comments handled) on all Swift files, 0 errors;
  pbxproj referential validation (definitions / unique ids, 0
  duplicated, 0 dangling, 0 unreferenced, Sources entries == files
  on disk).
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening); no live login leg — Joe-gated.
- NOT verified (needs real Apple tooling): no Xcode compile here
  — `LightManager.Builder.castShadows` spelling against the
  macosArm64/macosX64 framework headers, the `linkpoint_base`
  module name, and the `MacFilamentLightBackend` `Entity` spelling
  are TODO(first-Xcode-build) pins; no Simulator/device login run;
  no live shadow-map leg (no world view yet).

## What was NOT built (by design)

- No projection texture / focus / ambiance (the projector pass is
  the next chunk — the texture id is carried in the spec for it).
- No sun shadows (4 splits, separate and later); the sun stays
  `castShadows(false)`.
- No `Drawn` / terrain / dome cast-receive flip (no world view
  yet — see above).
- No live session attach (no live `ViewerSession` exists in the
  shell — the adapter is constructed by the session cycle when
  one exists; until then the setting is STAGED and persists only).
- No iOS code. No base-seed, design, or Linkpoint-Apple writes.
- No §12 open item decided. The shadow-detail scope
  (per-machine vs per-account) is undecided (O-LOD-UI-4 analog,
  recorded here as O-SS-1).

## Open items

- O-SS-1 shadow-detail scope: per-machine (UserDefaults now) vs
  per-account file — undecided, same open question as LOD
  (O-LOD-UI-4). The store is the one seam that moves.
- O-SS-2 first-Xcode-build pins: `Builder.castShadows` spelling
  against the macOS Filament framework headers, `Entity`
  spelling, `linkpoint_base` module name.
- O-SS-3 the world-view chunk's application: `Drawn` /
  terrain / dome cast-receive flips, the CVDisplayLink
  per-frame call (`filamentLightSpecsAndShadowWinners` +
  `sync(specs:shadowWinners:backend:)`), and the session
  cycle's `shadowDetail` push from the Settings store.
- O-SS-4 the live shadow-map leg (a real session with spot
  lights on the local OpenSim, then the grid) — Joe-gated.
- O-SS-5 level 3 (variance shadow mapping, `pipeline.cpp:9555`)
  is an inference, not a documented level — not offered; revisit
  only if a viewer source pins it.

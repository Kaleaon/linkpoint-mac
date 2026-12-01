# E-3 renderer remainder — Filament lights (macOS)

**Date:** 2026-12-01 ~02:00 CST (mirror cycle 19)
**Target:** E-3 renderer remainder (design §6), LANDED in
Linkpoint-Android remote main `022cacfc` (local `feca2e9`,
tree `e95b75c8`; sessions 238/239; capture note in the Android
goal's `hidden_files/e3-renderer-remainder-s238.md`).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — the macOS shell piece (see the push
section in `docs/MIRROR-CYCLE-19.md`).

## Pins (Android trunk, read from the local tree at the landed commit)

- `core/src/main/kotlin/app/linkpoint/core/scene/FilamentLights.kt`
  (159 lines): `LIGHT_FAR_CLIP = 256f`, `MAX_SYNCED_LIGHTS =
  LOCAL_LIGHT_COUNT_DEFAULT` (256), `SPOT_CONE_MIN_RAD =
  0.00873f`, `SPOT_CONE_MAX_RAD = π/2`,
  `FILAMENT_INTENSITY_CALIBRATION = 0.64f`,
  `FilamentLightSpec` (localId, isSpot, position, direction,
  linear RGB, intensityCandela, falloff, spotInner/Outer,
  projectionTexture), `filamentIntensityCandela`,
  `spotConeAngles`, `resolveFilamentLights`.
- `app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt:325-434`:
  `syncLights` (fader tick every frame → resolve → reconcile:
  create / re-issue-what-moved / point↔spot flip destroys +
  recreates / stale destroy / `WorldStats.lights`), `createLightEntity`
  (POINT/SPOT builder, `.castShadows(false)`), `destroyLightEntity`
  (scene remove, `LightManager.destroy`, `Engine.destroyEntity`,
  `EntityManager.destroy`).

## What landed

- `Linkpoint/FilamentLights.swift` (new) — `MacFilamentLightSpec`
  (field-for-field mirror of `FilamentLightSpec`, plus the faded
  set's `visibility`), `macFilamentIntensityCandela`,
  `macSpotConeAngles`, `macSpotDirection` (rotation × (0, 0, −1)),
  `macResolveFilamentLights` (cap 256 first, then the viewer
  render-time skips: radius ≤ 0, effective colour × intensity <
  0.001), `MacFilamentLightBackend` (the seam the world-view chunk
  implements against a real `Engine` / `LightManager`),
  `MacFilamentLightSync` (applied-spec tracking by local id, only
  re-issues what moved; point↔spot flip destroys + recreates;
  stale destroy collected-first; `lights` count; `teardown` /
  `reset` destroy every entity).
- `Linkpoint/PunctualLight.swift` — `rotation: simd_quatf`
  (identity default) threaded through `MacLightCandidate` /
  `MacNearbyLight` / `macSelectNearbyLights` (Android `LightCandidate`
  / `NearbyLight` carry the render rotation; the macOS piece
  lacked it). Header note updated: the remainder is landed, not
  "next".
- `Linkpoint/LightFade.swift` — `rotation` threaded through
  `MacFadedNearbyLight` (FIND + TICK construction).
- `Linkpoint/PunctualLightSessionAdapter.swift` — `rotation` on
  `MacSceneLightObject` (identity default until the base export
  lands — the feed shim has no world transform yet), threaded
  through `update` / `updateFaded`, plus `filamentLightSpecs(...)`
  (one `updateFaded` frame → `macResolveFilamentLights` — the
  call the world view drives once per frame and hands to its
  `MacFilamentLightSync`).
- `docs/PUNCTUAL-LIGHTS-E3-MACOS.md` — the "renderer remainder
  (next chunk)" bullet replaced with the landed note + the
  still-open list.
- `Linkpoint.xcodeproj/project.pbxproj` — 1 new source
  (`FilamentLights.swift`: build file `...00000027`, file ref
  `...00000028`, above the verified section maxima 0x26 / 0x27).
- README status updated.

## The calibration (verbatim from the trunk)

`filamentIntensityCandela` is chosen so the Filament radiance
equals the viewer's PBR radiance at half the influence size
(`lightDist = size/2`, `size = radius × 1.5`): viewer = 3.25 ×
`legacyDistanceAttenuation(0.5, falloff×0.5)` × colour × alpha;
Filament = candela / d² × (1 − (d/falloff)⁴)² with d = size/2,
falloff = size, so the window is (1 − 0.5⁴)² = 0.87890625 and d²
= (0.75×radius)² = 0.5625×radius²; 0.5625 / 0.87890625 = 0.64
exactly. The two reference points (half-size and full radius)
agree within ~7%. The SHAPES differ (Filament inverse-square +
quartic window vs the viewer's legacy ramp), so brightness
diverges near the light (Filament hotter as d→0) and at the
edge — documented deviation, not a bug. Worked fixture:
radius 10, falloff 0.75, intensity 1 → legacy(0.5, 0.375) =
0.26446 → 3.25 × 0.26446 × 0.64 × 100 = **55.01 candela**
(V1, verified numerically).

## FADE-NOTE (pinned)

`LIGHT_FADE_TIME = 0.2f` (`lllightconstants.h:32`). Fade scales
colour ONLY in the FORWARD path (`setupHWLights`,
`pipeline.cpp:5877-5895` — the rendered colour is multiplied by
the frame visibility); in the DEFERRED path fade gates
MEMBERSHIP only (the deferred passes use
`getLightLinearColor()` with NO fade factor — a light is either
in `mNearbyLights` or it is not). This chunk is the forward-path
model, so the faded set's visibility rides in
`MacFilamentLightSpec.visibility` — but per-frame
entity-intensity scaling (re-issuing `intensityCandela ×
visibility` every frame as the fade ticks) is the FUTURE fade
chunk, NOT this one: the sync never re-issues on a
visibility-only change (`MacFilamentLightSpec.==` deliberately
excludes visibility), and a real backend applies the visibility
it is handed at creation exactly once. A fading light holds its
creation intensity until its spec moves or the fade chunk lands.

## Corrections to the cycle-5 record (s238 spec-capture)

- `pbrCalcPointLightOrSpotLight` (×3.0) is NOT called by any
  deferred shader — ×3.25 lives in all three deferred PBR
  shaders (`pointLightF` :109, `spotLightF` :176/:183,
  `multiPointLightF` :118). The cycle-5 doc's "×3.0 / ×3.25"
  line is superseded by this doc.
- `DEFERRED_LIGHT_FALLOFF = 0.5f` at `pipeline.cpp:240` (not
  :228); size = radius × 1.5, falloff uniform = stored × 0.5.
- 16-per-pass batching is a deferred-G-buffer artefact with no
  forward analogue — batching IS selection + the 256 cap
  (Filament clusters all scene lights; Engine max 2048).
- `mCutoff` unused in the deferred spot path too (forward
  hard-codes SpotCutoff 90 + SpotExponent 2); the cone is
  enforced by projected texture coords, `fov` shapes the
  projection matrix, never appears in the shader.

## macOS parameters (translation, never an iOS copy)

- The sync is per-SESSION, not per-window: one
  `MacFilamentLightSync` per session, shared by every
  world-view window of that session (the same single-set shape
  as the adapter's faded set). One driving camera per frame
  (the active/focused world view); multi-window multi-camera
  fade is a follow-up, not silently modelled.
- The frame callback that drives the sync once the world view
  lands is CVDisplayLink, not CADisplayLink; the caller drives
  it explicitly until then.
- Threading: the sync adds no thread and no actor — the caller
  owns the thread, exactly as the adapter and the fader do.
- Types are the macOS tree's: `SIMD3<Float>` positions,
  `simd_quatf` render rotations, `Float` scalars.

## Evidence checked

- **Lock:** Apple loop session 356 (U-40 prep, design-only)
  COMPLETE 01:37 CST — clear; no loop session in flight in
  the mac tree. Shared Apple STATE.md NOT edited (iOS owns it
  this cycle). MIRROR-STATE.md NOT edited (parent owns it).
- **Balance + pbxproj:** all 37 Swift files brace/paren/
  bracket-balanced by the proper mode-stack scanner (strings
  with `\(...)` interpolation + comments handled); pbxproj
  definitions / unique ids, 0 duplicated, 0 dangling, all 37
  Swift files on disk have Sources entries, none orphaned
  (see `docs/MIRROR-CYCLE-19.md` for the counts).
- **Test vectors:** Filament-light vectors V1–V6 verified
  numerically by a Python transliteration of the exact Swift
  logic (`hidden_files/test-vectors/cycle19-macos-filament-lights-vectors.py`
  in the Apple goal) — V1 candela fixtures incl. the 55.01
  hand-computed case, V2 cone angles incl. both clamps, V3
  resolver skips + the 256 cap applied before the skips, V4
  spot directions incl. identity / 180°-about-Y / 90°-about-X
  quaternions, V5 sync reconcile (create / no-op / update /
  flip-destroy-recreate / stale destroy / teardown / lights
  count), V6 visibility excluded from spec equality (no
  re-issue on a visibility-only change).
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live `ViewerSession`,
  no world view, no engine; the specs are vector-verified
  only. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB
  floor; source-only, no downloads).
- **Base-seed untouched** (U-63 in flight there); no
  WORK-QUEUE claim; no iOS code written, linkpoint-apple
  untouched.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the `simd_quatf` / `simd_act` /
  `simd_normalize` spellings, the `MacFilamentLightBackend`
  protocol shape against a real `LightManager`, the
  `MacFilamentLightEntity = Int` substitution for Filament's
  `Entity`, and the adapter's `filamentLightSpecs` call shape
  are TODO(first-Xcode-build) pins. XCFramework not built; no
  Simulator/device run or live light observation.
  Apple-side status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- **Known precondition:** the base core decodes no 0x20/0x40
  payloads (base `SimObject` carries only `hasLight`) and base
  `SimObject` has no `light` / `lightImage`, so the shell's
  light feed is EMPTY on the live grid until the base E-3 port
  lands. The adapter takes plain-Swift snapshots until then;
  it must NOT grow a second wire decoder.
- No live light leg (see above); the sync has no real backend
  yet — the world view supplies it.
- Per-frame entity-intensity scaling (the fade application) is
  the future fade chunk, not this one (see FADE-NOTE).
- Projection texture / focus / ambiance NOT applied (no
  Filament light-cookie API — the projector pass is a later
  gap); spot shadows LANDED in mirror cycle 25
  (`docs/SPOT-SHADOWS-MACOS.md` — the "NOT built" line above
  is superseded: `MacFilamentLightSpec` gained `radius`,
  `MacFilamentLightBackend.createLight` takes `castsShadow`,
  and `MacFilamentLightSync` rebuilds on a shadow-slot flip).
- HUD attachments indistinguishable in the shell (no
  attach-point decode) — a HUD light would illuminate from the
  avatar's position, flagged gap (same as the trunk).
- Rectangular projector (aspect = prim width/height) →
  circular Filament cone is a documented deviation (vertical
  angle kept).
- Underwater/fog/PBR glint/shoreline still open (the
  all-effects audit remainder).

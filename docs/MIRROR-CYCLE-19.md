# Mirror cycle 19 — macOS: E-3 renderer remainder (Filament lights)

**Date:** 2026-12-01 ~02:00–02:20 CST
**Target:** E-3 renderer remainder (design §6), LANDED in
Linkpoint-Android remote main `022cacfc` (local `feca2e9`,
tree `e95b75c8`; sessions 238/239; capture note
`e3-renderer-remainder-s238.md` in the Android goal's
hidden_files).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (see Push).

## Pins (Android trunk, read from the local tree at the landed commit)

- `core/src/main/kotlin/app/linkpoint/core/scene/FilamentLights.kt`
  (159 lines): `LIGHT_FAR_CLIP = 256f`, `MAX_SYNCED_LIGHTS =
  LOCAL_LIGHT_COUNT_DEFAULT` (256), `SPOT_CONE_MIN_RAD =
  0.00873f`, `SPOT_CONE_MAX_RAD = π/2`,
  `FILAMENT_INTENSITY_CALIBRATION = 0.64f`,
  `FilamentLightSpec`, `filamentIntensityCandela`,
  `spotConeAngles`, `resolveFilamentLights`.
- `app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt:325-434`:
  `syncLights` (fader tick → resolve → reconcile), `createLightEntity`
  (POINT/SPOT builder, `.castShadows(false)`),
  `destroyLightEntity` (scene remove, `LightManager.destroy`,
  `Engine.destroyEntity`, `EntityManager.destroy`).

## What landed

- `Linkpoint/FilamentLights.swift` (new) — `MacFilamentLightSpec`
  (field-for-field mirror of `FilamentLightSpec`, plus the faded
  set's `visibility`), `macFilamentIntensityCandela`,
  `macSpotConeAngles`, `macSpotDirection` (rotation × (0, 0, −1)),
  `macResolveFilamentLights` (cap 256 first, then the viewer
  render-time skips), `MacFilamentLightBackend` (the seam the
  world-view chunk implements against a real `Engine` /
  `LightManager`), `MacFilamentLightSync` (applied-spec tracking
  by local id, only re-issues what moved; point↔spot flip
  destroys + recreates; stale destroy collected-first; `lights`
  count; `teardown` / `reset` destroy every entity).
- `Linkpoint/PunctualLight.swift` — `rotation: simd_quatf`
  (identity default) threaded through `MacLightCandidate` /
  `MacNearbyLight` / `macSelectNearbyLights`; header note updated
  (the remainder is landed, not "next").
- `Linkpoint/LightFade.swift` — `rotation` threaded through
  `MacFadedNearbyLight` (FIND + TICK construction).
- `Linkpoint/PunctualLightSessionAdapter.swift` — `rotation` on
  `MacSceneLightObject` (identity default until the base export
  lands), threaded through `update` / `updateFaded`, plus
  `filamentLightSpecs(...)` (one `updateFaded` frame →
  `macResolveFilamentLights` — the call the world view drives
  once per frame and hands to its `MacFilamentLightSync`).
- `docs/FILAMENT-LIGHTS-MACOS.md` (new parity spec) — the
  calibration verbatim, the FADE-NOTE pinned (forward scales
  colour, deferred gates membership; per-frame
  entity-intensity scaling is the future fade chunk), the
  s238 corrections to the cycle-5 record (`pbrCalcPointLightOrSpotLight`
  ×3.0 NOT called by any deferred shader; ×3.25 in all three;
  `DEFERRED_LIGHT_FALLOFF = 0.5f` at pipeline.cpp:240; 16-per-pass
  batching is a deferred-G-buffer artefact).
- `docs/PUNCTUAL-LIGHTS-E3-MACOS.md` — the "renderer remainder
  (next chunk)" bullet replaced with the landed note + the
  still-open list.
- `Linkpoint.xcodeproj/project.pbxproj` — 1 new source
  (`FilamentLights.swift`: build file `...00000027`, file ref
  `...00000028`, above the verified section maxima 0x26 / 0x27).
- README status updated.

## Evidence checked

- **Lock:** Apple loop session 356 (U-40 prep, design-only)
  COMPLETE 01:37 CST — clear; no loop session in flight in
  the mac tree. Shared Apple STATE.md NOT edited (iOS owns it
  this cycle). MIRROR-STATE.md NOT edited (parent owns it).
- **Balance + pbxproj:** all 37 Swift files brace/paren/
  bracket-balanced by the proper mode-stack scanner (strings
  with `\(...)` interpolation + comments handled); pbxproj 94
  definitions / 94 unique ids, 0 duplicated, 0 dangling, all
  37 Swift files on disk have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle19-macos-check.py` in the
  Apple goal).
- **Test vectors:** Filament-light vectors 51/51 by Python
  transliteration of the exact Swift logic
  (`hidden_files/test-vectors/cycle19-macos-filament-lights-vectors.py`
  in the Apple goal) — V1 candela fixtures incl. the 55.01
  hand-computed case (radius 10 / falloff 0.75 / intensity 1)
  and the exact 104.0 case (radius 20 / falloff 2), V2 cone
  angles incl. both clamps, V3 resolver skips + the 256 cap
  applied before the skips (1 invalid in the first 256 → 255
  out, not 256), V4 spot directions incl. identity / 180°-about-Y
  / 90°-about-X quaternions, V5 sync reconcile (create /
  no-op / update / flip-destroy-recreate / stale destroy /
  teardown / lights count), V6 visibility excluded from spec
  equality (no re-issue on a visibility-only change).
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live `ViewerSession`,
  no world view, no engine; the specs are vector-verified
  only. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB
  floor; source-only, no downloads).
- **Base-seed untouched** (U-63 in flight there); no
  WORK-QUEUE claim; no iOS code written, linkpoint-apple
  untouched.

## Push

- Local commit (code): `fce89e9` ("Mirror cycle 19: E-3 renderer
  remainder — Filament lights (macOS)"), parent local `34026ad`.
  8 files, +683/−20.
- Remote head re-read into a variable immediately before
  pushing: `2f8c7cbaa06741b314c69b3aec79de44f44d3250` (the
  cycle-18 record commit; remote tree `07bf6c0f...` == local
  parent tree — no clobber). The brief's stated head `2f8c7cba`
  was correct.
- Pushed via PAT + Git Database API (`api_push_generic.py`):
  8 blobs, remote tree `0fcba593` == local tree, ref updated
  directly (no 422).
- Remote main re-verified after: head `c8d8e6b76b90a0fcd0370eae405f420ccf6969df`,
  tree == local, parent correct.
- Docs push: this record (`docs/MIRROR-CYCLE-19.md`) is
  committed and pushed separately: local `7efe32f`, remote
  `3642218c8ae594a3625a9169c9a7e519a66f402f` (tree `b1f4aad3`
  == local, parent `c8d8e6b7`, ref updated directly, no 422;
  remote head re-verified after).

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
  the future fade chunk, not this one (see FADE-NOTE in
  `docs/FILAMENT-LIGHTS-MACOS.md`).
- Projection texture / focus / ambiance NOT applied (no
  Filament light-cookie API — the projector pass is a later
  gap); spot shadows NOT built (viewer has 2 spot shadow maps
  gated by `RenderShadowDetail > 1`).
- HUD attachments indistinguishable in the shell (no
  attach-point decode) — a HUD light would illuminate from the
  avatar's position, flagged gap (same as the trunk).
- Rectangular projector (aspect = prim width/height) →
  circular Filament cone is a documented deviation (vertical
  angle kept).
- Underwater/fog/PBR glint/shoreline still open (the
  all-effects audit remainder).

## Gate note for the 20-min loop

Remote head is now `c8d8e6b7` (re-created commit; local HEAD
`fce89e9` has the same tree) — next session must re-read
remote head before any push, per the push-race rule. U-63 is
IN PROGRESS in base (main session) — this loop stays
read-only on base-seed.

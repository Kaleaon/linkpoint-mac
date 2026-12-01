# Punctual lights (E-3) — macOS shell side (Nov 30, 2026)

Mirror target: **E-3 PUNCTUAL LIGHTS (design §6)**, decode + nearby
selection only. Core landed in Linkpoint-Android remote main
`e6774594` (decode + nearby selection; no Filament light entities
yet on Android either). This chunk is the macOS shell-side mirror:
a Swift light-params model, the `selectNearbyLights` resolver, and a
session adapter section wiring it to the session's object updates.
The renderer remainder (Filament point/spot light entities,
deferred per-light programs, falloff ×0.5, size radius ×1.5, PBR
intensity ×3.0/×3.25) is specified as the next chunk — no Filament
implementation is faked here.

## What landed

- `Linkpoint/PunctualLight.swift` — framework-free Swift mirror
  of Android `LightParams` / `LightImageParams` + the pure
  resolver (`macLightDistance`, `macSelectNearbyLights`,
  `macLegacyDistanceAttenuation`, `macLightSize`), field for
  field, constant for constant.
- `Linkpoint/PunctualLightSessionAdapter.swift` —
  `MacSceneLightObject` (the shell-side object-update view) +
  `PunctualLightSessionAdapter` (per-session nearby-set resolver
  with the build-floater selection set; `nearbySpotlights(images:)`
  for the spot program branch).
- `Linkpoint.xcodeproj/project.pbxproj` — the two new files in
  Sources + group.
- README status updated; cycle record in
  `docs/MIRROR-CYCLE-5.md`.

## Fade hysteresis (mirror cycle 12)

`Linkpoint/LightFade.swift` (new) — `macLightFadeTime` 0.2,
`MacFadedNearbyLight` (colour / intensity already multiplied by
visibility, `isSpotlight` from the projection texture), and
`MacNearbyLightFader.update` (one call per rendered frame: the
viewer's UPDATE / FIND / INSERT phases + the `setupHWLights`
fade tick). Pure Swift, Foundation + simd only, no framework
import. `PunctualLightSessionAdapter.swift` owns one fader per
session and exposes `updateFaded(objects:cameraPosition:farClip:
deferred:frameInterval:)` (the per-frame seam — the world view's
frame callback drives it once it lands; until then the caller
drives it explicitly with the frame interval), `forgetLight` /
`resetLightFades` / `lightFade(for:)`; `PunctualLight.swift`'s
`macSelectNearbyLights` note now points at the fader instead of
calling fade "the next chunk". The adapter header's stale
"keeps no frame state" line is corrected the same way.
`Linkpoint.xcodeproj/project.pbxproj` — the new source file in
Sources + group (`...0000001B`), 25 Swift files total.
README status updated; cycle record in
`docs/MIRROR-CYCLE-12.md`.

The model is the iOS cycle-6 pin, translated to macOS types
(`SIMD3<Float>` positions, `Float` scalars; the image params
arrive as a separate `[Int64: MacLightImageParams]` map because
`MacLightCandidate` carries no image field) and macOS
parameters — NOT a copy of the iOS file:

- `fade` is a TIME in seconds, not 0...1 (`lllightconstants.h:32`,
  `LIGHT_FADE_TIME = 0.2f`; `pipeline.cpp` blob `686638a0`
  `calcNearbyLights` `:5565` + `setupHWLights` fade `:5876-5892`,
  `pipeline.h` blob `c0513063` `Light` struct `:836-859`;
  design §6 line 469 records the same model verbatim). New
  lights enter at fade 0; UPDATE drops at fade <= −0.2,
  reverses an in-range fading-out light (fade += 0.2, visibility
  preserved), flips an out-of-range fully-visible light to
  −0.0001; INSERT in non-deferred marks the farthest to fade out
  instead of inserting the newcomer, which joins once the
  farthest drops (~0.4 s swap); TICK advances fade by the frame
  interval, visibility fade/0.2 (in) or 1 + fade/0.2 (out),
  clamped 0...1.
- `localLightCount` below 1: the viewer returns early and leaves
  a STALE set behind. The shell clears instead — turning lights
  off must turn them off, not freeze them. Deliberate deviation,
  same rule as iOS, recorded in `LightFade.swift`.
- The fader is per-SESSION, not per-window: one session's faded
  set is shared by every world-view window (the same single-set
  shape as the adapter's raw `nearbyLights`). That assumes ONE
  driving camera per frame (the active/focused world view);
  multi-window multi-camera fade is a follow-up, recorded here.
- The frame interval source is the world view's CVDisplayLink
  callback once it lands (macOS, not iOS's CADisplayLink).
  Until then the adapter exposes the tick explicitly — no Timer,
  no default dt, no faked frame loop anywhere in this chunk.
- Reduced motion does NOT gate this fade (Apple session 347,
  F347.8): the 0.2 s light fade is a light, not a UI animation.
- Threading: the fader adds no thread and no actor — the caller
  owns the thread, exactly as the adapter does. FIRST XCODE
  BUILD pin: if the world view's frame callback must run on the
  main actor, the session cycle decides whether the adapter (and
  this fader with it) moves to `@MainActor` like
  `GpuTextureCache`, or stays off-main behind a lock.
- The stored fade may overshoot 0.2 by one frame interval in
  floating point (12 × 1/60 ≈ 0.199999… < 0.2 in F64, so one
  extra tick lands at ≈ 0.2167) — no visible effect, since
  visibility is 1 once fade >= 0.2; the viewer (F32) has the
  same artifact. The Python vectors use F64; the Swift uses
  F32; the values agree to ~1e-7, far below the 1e-3 assert
  tolerance.

## Base / Android surface (file:line pins)

Android trunk `~/workspace/linkpoint-android`
(`core/src/main/kotlin/app/linkpoint/core/scene/`), remote main
`e6774594`:

| Behaviour | Android surface | macOS mirror |
| --- | --- | --- |
| PARAMS_LIGHT 0x20 (16 B), PARAMS_LIGHT_IMAGE 0x40 (28 B) | `LightParams.kt:40-41` | `macParamsLight` / `macParamsLightImage` |
| MIN/MAX/DEFAULT bounds (radius 0/20, falloff 0/2, cutoff 0/180; defaults 5/1/0) | `LightParams.kt:43-51` | `macLightMin/…/Max…` constants |
| `MAX_LOCAL_LIGHTS = 6`, `LOCAL_LIGHT_COUNT_DEFAULT = 256`, deferred falloff 0.5, size scale 1.5, min intensity 0.001 | `LightParams.kt:54-62` | `macMaxLocalLights` etc. |
| `LightParams` (colour 4×U8, alpha = intensity; radius/cutoff/falloff LE F32, clamped on receipt) | `LightParams.kt:95-144` (`parse` :118, `encode` :133, `DEFAULT` :108) | `MacLightParams` |
| `LightImageParams` (UUID + fov/focus/ambiance LE F32; spot iff non-null texture) | `LightParams.kt:146-189` (`isSpotlight` :154, `parse` :164, `encode` :176, `DEFAULT` :157) | `MacLightImageParams` |
| `legacyDistanceAttenuation` | `LightParams.kt:191-195` | `macLegacyDistanceAttenuation` |
| `lightSize` (radius ×1.5 deferred, ×1.0 forward) | `LightParams.kt:197-198` | `macLightSize` |
| `LightCandidate` / `NearbyLight` | `LightParams.kt:201-219` | `MacLightCandidate` / `MacNearbyLight` |
| `lightDistance` (intensity gate, selected → 0, surface distance, moving bonus radius×0.25) | `LightParams.kt:227-253` | `macLightDistance` |
| `selectNearbyLights` (localLightCount < 1 → empty; maxDist farClip deferred else min(farClip, 80); 6-cap non-deferred only) | `LightParams.kt:255-269` | `macSelectNearbyLights` |
| `SimObject.light` / `lightImage` (+ `isLight` / `isSpotlight`) | `Objects.kt:89-107` | `MacSceneLightObject.light` / `lightImage` |
| ObjectDecoder 0x20/0x40 ExtraParams branches | `ObjectDecoder.kt:215-228` | NOT ported — see open base item below |
| Nearby-selection tests | `core/src/test/kotlin/app/linkpoint/core/NearbyLightsTest.kt` (10/10) | Test vectors V1–V10 below |

Design truth: `NEW-VERSION-DESIGN.md` §6 (E-3 block, line 469):
pinned official viewer `cf58687`, corrected by direct raw read
(the first browser capture's pipeline.cpp / deferredUtil /
pointLightF line numbers were wrong and three of its rules were
wrong). Capture note:
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/punctual-lights-e3-s228.md`.

## Traps NOT copied

- **The 6-cap is non-deferred-only.** Deferred inserts ALL
  in-range lights into `mNearbyLights` (`pipeline.cpp:10599-10603`)
  and additionally batches the rest of `mLightSet` through the
  fullscreen multi-light passes (16 per draw).
- **Radius ≤ 0 does NOT exclude a light.** No radius check exists
  in `calc_light_dist`; a radius-0 light is just far
  (surface distance = raw distance).
- **`mCutoff` has no renderer caller.** Packed/stored, but the
  forward path hard-codes SpotCutoff 90; the rendered cone comes
  from the projection texture / FOV, not `mCutoff`. Spot-ness is
  decided by the projection texture alone.
- **Two default layers, not one:** ctor defaults (white, 1, 10,
  0.75, 0) vs `LIGHT_DEFAULT_*` Build-floater initials (radius 5,
  falloff 1, cutoff 0).
- **Wire order is radius, CUTOFF, falloff** — not radius, falloff,
  cutoff.
- **`sceneLightStrength` does not belong here:** it divides only
  the forward backlight (`sumLightsSpecularV:47`); it scales
  neither the sun nor deferred punctual lights.

## macOS parameters (translation, not a copy of iOS)

- Selection is **mouse-driven** (click in a world view), not
  touch; the build floater's selection feeds the adapter's
  `selectedLocalIds` from whichever window owns it.
- The adapter is **per-session, not per-window**: one scene's
  nearby set is shared by every world-view window of that
  session (multi-window resizable desktop UI, menu bar — the
  macOS form factor, not the iOS single-window phone form).
- No iOS code was written or copied; the iOS shell's files were
  not touched. No login-screen change (the start-location control
  is untouched).
- File access / entitlements: this chunk touches no files and
  needs no new entitlement (the model + resolver are pure Swift;
  the adapter holds no file handles).

## Test vectors

Camera at origin unless stated; farClip 128; light helper
`light(id, x, radius = 10, intensity = 1, moving = false,
selected = false)` = `MacLightCandidate(id, (x, 0, 0),
MacLightParams(1, 1, 1, intensity, radius, 0.75, 0))`.
Deferred unless stated. All vectors mirror the Android
`NearbyLightsTest` (10/10) plus the parse vectors from
`LightParamsTest` (16/16).

- **V1 intensity gate:** lights (1 @12, intensity 0), (2 @12,
  0.0009), (3 @12, 0.001) → nearby `[3]` only.
- **V2 selected priority:** lights (1 @11), (2 @200, selected) →
  `[2, 1]`, distance of 2 is `0`.
- **V3 camera inside volume:** light (1 @5, radius 10) → distance
  `0`.
- **V4 radius 0 does not exclude:** light (1 @5, radius 0) →
  present, distance `5`.
- **V5 moving bonus (surface distance):** light (1 @12, radius
  10) static → distance `2`; moving → distance `0`
  (`max(2 − 10×0.25, 0)`).
- **V6 non-deferred 6-cap:** lights 1–8 at x = 11…18 (surface
  distances 1…8), non-deferred → `[1, 2, 3, 4, 5, 6]`,
  distances `[1, 2, 3, 4, 5, 6]`.
- **V7 deferred uncapped:** same 8 lights, deferred → all 8,
  `[1…8]`.
- **V8 maxDist:** light (1 @100, radius 10, surface 90) →
  present deferred (maxDist 128), absent non-deferred
  (maxDist min(128, 80) = 80); light (2 @140, surface 130) →
  absent deferred too.
- **V9 localLightCount < 1:** light (1 @11), count 0 or −5 →
  empty.
- **V10 closest first:** lights (1 @15), (2 @11), (3 @13) →
  `[2, 3, 1]`.
- **V11 parse:** 16 bytes colour (255, 128, 0, 255) + radius 10 +
  cutoff 200 + falloff 3 → colour (1, 128/255, 0), intensity 1,
  radius 10, cutoff **180** (clamped), falloff **2** (clamped).
- **V12 parse short:** fewer than 16 bytes → `nil`; fewer than
  28 bytes for the image block → `nil`.
- **V13 image / spot:** image block with null UUID → not a spot;
  with any non-null UUID → spot; `DEFAULT` fov π/2, focus 0,
  ambiance 0.
- **V14 encode round-trip:** `parse(encode(params)) == params`
  for the V11 values (colour channels round-trip through U8
  with the +0.5 rounding the Android encoder uses).
- **V15 attenuation / size:** `macLegacyDistanceAttenuation(0,
  0.75)` = 0.653061…; `macLightSize(10, deferred)` = 15,
  `macLightSize(10, forward)` = 10.

## Fade test vectors (mirror cycle 12)

Port of the iOS fade vectors V1–V6
(`docs/E3-PUNCTUAL-LIGHTS-IOS.md`, verified by transliteration
in iOS cycle 6) to the macOS fader, as F1–F6, plus the
macOS-specific checks F7–F9. All verified numerically by a
Python transliteration of the exact Swift logic
(`hidden_files/test-vectors/cycle12-macos-fade-vectors.py` in
the Apple goal). Camera at origin, farClip 512 (deferred)
unless noted, light radius 10 / intensity 1, dt = 1/60.

- **F1 fade-in:** one light at x=15 (distance 5). Frame 1: not
  shown (visibility 0). Frame 2: 0.0833. Frame 12: 0.9167.
  Frame 13: 1.0 — fully visible 12 frames after arrival.
- **F2 fade-out:** light fully visible, then moves to x=600.
  Frame 1 out of range: visibility 0.9995 (fade −0.0001).
  Frame 12: 0.0828. Frame 13: dropped (fade −0.2001 <= −0.2).
  Twelve fading frames, dropped on the thirteenth.
- **F3 reversal preserves visibility:** a light at fade 0.1667
  (visibility 0.8333) leaving range flips to fade −0.0333 —
  visibility 1 + (−0.0333/0.2) = 0.8333, unchanged, now
  falling.
- **F4 non-deferred replacement:** 6 settled lights (distances
  10…60), a 7th arrives at distance 15. Frame 1: the 7th is
  NOT inserted; the farthest (distance 60) is marked to fade
  out (fade −0.0001). Frames 2–12: the old 6 still shown, the
  7th waiting. Frame 13: the farthest drops, the 7th joins at
  fade 0 (not shown — visibility 0). Frame 14: the 7th shown,
  closest first (visibility 0.0833). First visible frame is
  13 frames after arrival; full brightness 12 frames after that.
- **F5 selected light at x=600 stays:** distance 0, fades in and
  never fades out (fully visible after 13 frames).
- **F6 intensity gate:** a settled light dimmed to intensity
  0.0005 fades out exactly like an out-of-range light (first
  dim frame visibility 0.9995).
- **F7 localLightCount < 1 clears:** a settled light, then an
  update with count 0 (or −5) → nothing shown AND the fade
  state is cleared (the deliberate deviation from the viewer's
  stale set).
- **F8 forget / reset:** forgetting one light drops its fade
  entry outright — it re-enters at fade 0 (not shown) on the
  next frame; reset clears all fade state.
- **F9 faded colour + spot:** frame-2 faded intensity =
  intensity × visibility (0.0833); a light with image params
  is a spot, one without is a point.

## Verification (this cycle)

- Swift brace/paren/bracket balance checked mechanically on all
  fourteen Swift files with a proper scanner (strings with
  interpolation + comments + `#if` handled); the two new files
  reviewed line by line against the Android surface in the table
  above.
- pbxproj referentially validated; the two new files in Sources.
- Local OpenSim (127.0.0.1:9000) up at cycle start (HTTP 404, the
  expected signature); no live leg claimed — the light surface is
  session-local and no live `ViewerSession` exists in the macOS
  shell yet. No live-socket MockGrid tests.
- Disk 54 GB free at start (below the 55 GB floor; no downloads,
  source-only work).
- Base-seed untouched (U-60 in flight there; flag-blocked). No
  WORK-QUEUE claim (no base work in this chunk).

## Verification (mirror cycle 12 — fade hysteresis)

- Swift brace/paren/bracket balance checked mechanically on all
  twenty-five Swift files with the proper mode-stack scanner
  (strings with interpolation + comments handled;
  `hidden_files/test-vectors/cycle12-macos-check.py` in the Apple
  goal); 0 errors.
- pbxproj referentially validated: 69 ids defined, 0 dangling;
  all 25 Swift files on disk have Sources entries (50 entries —
  each file counted twice by the checker's two mentions), none
  orphaned.
- Fade vectors F1–F9 verified numerically by a Python
  transliteration of the exact Swift fader logic — 35/35 checks
  pass (`hidden_files/test-vectors/cycle12-macos-fade-vectors.py`).
  One vector bug found in-session: F2's frame loop counted one
  frame short (range(10) after frame 1 checks frame 11 as
  "frame 12"); fixed to range(11), then 36/36. The resolver
  vectors V1–V15 are unchanged by this chunk (the fader reads
  the same distance rule) and were not re-run as regression —
  the fader vectors exercise the same rule through the fader's
  FIND phase on every frame.
- Local OpenSim (127.0.0.1:9000) answering at cycle start
  (HTTP 404, the expected signature); no live leg claimed — the
  light registry is empty until the base E-3 port feeds it, and
  OpenSim sends no PARAMS_LIGHT in normal traffic. No
  live-socket MockGrid tests.
- Disk 54 GB free at start and end (below the 55 GB floor; no
  downloads, source-only work).
- Base-seed untouched (U-62 in flight there; flag-blocked). No
  WORK-QUEUE claim (no base work in this chunk).

## Pending

- **Apple proof pending (no Xcode here).** FIRST XCODE BUILD
  items in the adapter banner: module name,
  macosArm64/macosX64 frameworks into Frameworks/, export
  spellings vs `*-Swift.h` — plus, for this chunk, the base
  `ViewerSession` object-feed spelling once the base export
  below lands.
- **OPEN BASE ITEM (not this chunk's to land):** base `SimObject`
  needs `light` / `lightImage` (Android `Objects.kt:85-104`) +
  the ObjectDecoder 0x20/0x40 branches
  (`ObjectDecoder.kt:215-228`) in base commonMain before the
  macOS adapter can read live light objects from a session. The
  adapter takes plain-Swift snapshots until then; it must NOT
  grow a second wire decoder.
- **Renderer remainder LANDED (mirror cycle 19,
  `FilamentLights.swift`, `docs/FILAMENT-LIGHTS-MACOS.md`):**
  Filament point/spot light entities per faded nearby light —
  `MacFilamentLightSpec` (world-space position, linear RGB,
  candela calibrated to the viewer at half the influence size,
  falloff = radius × 1.5, spot cone half-angles, projection
  texture id reserved), `macResolveFilamentLights` (cap 256
  first, then the viewer render-time skips), and
  `MacFilamentLightSync` (applied-spec tracking by local id,
  point↔spot flip destroys + recreates, castShadows false
  everywhere, teardown destroys entities, `lights` count)
  behind a `MacFilamentLightBackend` seam — the world view
  supplies the real Filament backend. Corrections recorded
  there: `pbrCalcPointLightOrSpotLight` (×3.0) is NOT called by
  any deferred shader (×3.25 in all three); the fade-note
  (forward scales colour, deferred gates membership;
  per-frame entity-intensity scaling is the future fade chunk).
  Still open: projection texture / focus / ambiance, spot
  shadows, the per-frame fade tick, the base E-3 port
  (`SimObject.light` / `lightImage`) that feeds the adapter
  live objects.
- No live session yet (`ViewerSession.connect` is the session
  cycle's work); the adapter attaches when one exists.

# Mirror cycle 5 — macOS E-3 punctual lights (design §6) (Nov 30, 2026)

Mirror target: **E-3 PUNCTUAL LIGHTS (design §6)**, decode + nearby
selection only. Core landed in Linkpoint-Android remote main
`e6774594` (decode + nearby selection; no Filament light entities
yet on Android either).

## What landed

- Pushed to remote main `d1cd03f4aa967da7cd3c641ed2fda1502d185efa`
  (local `b44837a`, tree `ab4a98db`, parent remote head
  `5644d5d7`, tree `25b6515f` == local parent tree — chain
  verified, no clobber; ref PATCH after the expected 422; remote
  head re-read after the push).
- `Linkpoint/PunctualLight.swift` — framework-free Swift mirror
  of Android `LightParams` / `LightImageParams`
  (`LightParams.kt`, 269 lines): PARAMS_LIGHT 0x20 (16 B) /
  PARAMS_LIGHT_IMAGE 0x40 (28 B) parse + encode with the
  viewer's MIN/MAX clamping on receipt (radius 0/20, falloff 0/2,
  cutoff 0/180), ctor defaults vs `LIGHT_DEFAULT_*`, spot iff
  non-null projection texture, `macLightDistance` /
  `macSelectNearbyLights` (intensity gate, selected priority,
  moving bonus radius×0.25 on the SURFACE distance; deferred
  uncapped, non-deferred closest 6), `macLegacyDistanceAttenuation`,
  `macLightSize` (radius ×1.5 deferred, ×1.0 forward).
- `Linkpoint/PunctualLightSessionAdapter.swift` —
  `MacSceneLightObject` (the shell-side object-update view, with
  `isLight` / `isSpotlight`) + `PunctualLightSessionAdapter`
  (per-session nearby-set resolver, build-floater selection via
  `selectedLocalIds`, `nearbySpotlights(images:)` for the spot
  program branch).
- `Linkpoint.xcodeproj/project.pbxproj` — the two new files in
  Sources + group.
- `docs/PUNCTUAL-LIGHTS-E3-MACOS.md` — parity spec: base/Android
  surface table with file:line pins, traps not copied (6-cap is
  non-deferred-only; radius ≤ 0 does NOT exclude; `mCutoff` has
  no renderer caller; wire order radius/cutoff/falloff; two
  default layers), macOS parameters, test vectors V1–V15,
  verification, pending.
- README status updated.

## Verification

- Swift brace/paren/bracket balance checked mechanically on all
  fourteen Swift files with a proper scanner (strings with
  interpolation + comments + `#if` handled); the two new files
  reviewed line by line against the Android surface in
  `docs/PUNCTUAL-LIGHTS-E3-MACOS.md`.
- pbxproj referentially validated (47 ids, all resolve; all
  Sources Swift files exist on disk).
- Local OpenSim (127.0.0.1:9000) up at cycle start (HTTP 404,
  the expected signature); no live leg claimed — the light
  surface is session-local and no live `ViewerSession` exists in
  the macOS shell yet. No live-socket MockGrid tests.
- Disk 54 GB free at start (below the floor; no downloads,
  source-only work).
- Base-seed untouched (U-60 in flight there; flag-blocked). No
  WORK-QUEUE claim (no base work in this chunk).

## Pending

- Apple proof pending (no Xcode here); FIRST XCODE BUILD items
  in the adapter banner (module name, macosArm64/macosX64
  frameworks into Frameworks/, export spellings vs `*-Swift.h`)
  plus the base `ViewerSession` object-feed spelling once the
  base export below lands.
- OPEN BASE ITEM: base `SimObject` needs `light` /
  `lightImage` (Android `Objects.kt:85-104`) + the ObjectDecoder
  0x20/0x40 branches (`ObjectDecoder.kt:215-228`) in base
  commonMain before the macOS adapter can read live light
  objects from a session. The adapter takes plain-Swift
  snapshots until then; it must NOT grow a second wire decoder.
- Renderer remainder (next chunk): Filament point/spot light
  entities per nearby light; deferred per-light programs
  (falloff ×0.5, size radius ×1.5); PBR intensity ×3.0/×3.25;
  spot shadow maps; fullscreen multi-light batching (16 per
  draw); fade hysteresis (`LIGHT_FADE_TIME` — needs frame state).
- No live session yet (`ViewerSession.connect` is the session
  cycle's work); the adapter attaches when one exists.

## Session lock

Apple loop session 275 complete Nov 29; session 341 found DEAD
in cycle 4 (VM restart ~17:19–17:20 CST). The mac-seed tree was
clean at cycle start (HEAD `ab6fd52`). Per the mirror brief, the
shared Apple STATE.md was NOT edited this cycle; this file is the
macOS cycle record in linkpoint-mac's own repo. No iOS code was
written or copied, and the login screen's start-location control
is untouched.

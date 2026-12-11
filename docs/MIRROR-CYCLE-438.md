# Mirror cycle 438 (macOS) — weather_precip.mat GLSL ES 3.00 fix

Target: Android PR63 merge `e3118eced080e630a28cb6dcabab593f97370035`
(parents facb66d0+e922b6d7, 2 files: weather_precip.mat +7/-6,
new WeatherPrecipMaterialTest +109, read exactly via PAT
gh.py, STATUS 200). Disk 67 GB. Base untouched (U-67;
shell-only delta, zero core/base).

## Contract (PR63, exact bounded chunk)

- `flipUV : false` added: UV0 carries signed quad corners
  [-0.5, +0.5]^2, UV1 per-drop seeds — a flip corrupts both.
- Vertex stage: `material.uv0` / `material.uv1` instead of
  fragment-only `getUV0()` / `getUV1()`.
- `active` -> `dropActive` in both stages (`active` is a
  GLSL ES 3.00 reserved keyword; filamat-android failure).
- Regression test pins header (weather_precip / unlit /
  transparent / world, depthCulling, no depthWrite,
  doubleSided, flipUV false, requires [uv0, uv1]), all 11
  WeatherRenderer uniforms with types, the three hazards,
  and fragment premultiplied alpha.

## Landed (macOS translation)

No weather_precip material, WeatherRenderer, or live
Filament Metal view exists in the mac shell yet, so this
lands the contract + source validator, translated to macOS
parameters, never copied:

- `MacWeatherPrecipMaterialPolicy.swift`: pinned header,
  11 parameters in order, premultiply line, and
  `validate(source:)` returning per-hazard violations
  (flipUV, requires, vertex getters, missing material.uv*,
  word-boundary `active` per stage, parameter name+type,
  premultiply). macOS-specific: .mat source is GLSL on
  every backend (matc cross-compiles to Metal), so the
  hazards apply at authoring time; flipUV false is never
  compensated in-shader for Metal's UV origin because the
  signed corner/seed encoding is data, not sampling;
  multi-window split — shared compiled material, per-window
  instance for uCameraPos, other 10 shared weather state;
  no menu-bar/Settings toggle (precip follows region
  weather, as on Android).
- `MacWeatherPrecipMaterialPolicyTestVectors.swift`:
  pinnedVectors438 — 8 checks mirroring Android's 2 tests
  per-hazard plus the per-window split. No Filament/matc.
- pbxproj: both files registered (fresh IDs …170/…171;
  only pre-existing duplicate fileRef …12E remains).

## Verification

- swift_balance ([], 0) x2 via vectors.py import.
- Python mirror of the validator passes: conformant source
  clean; flipUV, vertex getter, vertex/fragment `active`,
  wrong parameter type, and missing premultiply each caught.
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (base-candidate, U-67)

- Ship the actual weather_precip.mat in the mac material
  bundle and compile it with matc for Metal; WeatherRenderer
  analogue feeding per-window instances; Xcode compile +
  on-device run.

Landed: remote `712c17acdf496cf17a0e7b6fede0829bd2e5dacd`
(parent `3f11394c0e30da94547f705d9fd7e9e8de3e8476`, tree
`92dcdf6e2f3daa93c8f815ad11173790f6757797` == local tree),
verified by commit readback (4 files).

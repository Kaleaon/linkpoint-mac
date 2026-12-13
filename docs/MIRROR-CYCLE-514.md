# Mirror cycle 514 (macOS): SSAO quality policy (Android PR #386, slice 1)

Android PR #386 "Enable Filament 1.81.1 SSAO, anti-aliasing
(FXAA/TAA/MSAA), and SSR with quality tiers and UI overrides"
(merge `dbda1e280d9b738d1e0c9e4ce3e8c982eea79fa3`, feature head
`56499656d1e7f413433607f1639a460c62076206`, base
`1b188f0068d1c536332b76c0c0b6f2d30a7efe79`, 14 files
+802/-11), read exactly via PAT `gh.py` (`GH_LIMIT=1000000`,
STATUS 200; PR body + per-file patches). Android head at cycle
start `4d6b9f65` per coordinator brief.

This leg mirrors ONE bounded slice: SSAO policy / settings /
quality. AA and SSR are remainder (below), not half-copied.

## Android SSAO semantics (diff, not PR body)

- `SsaoQuality` OFF/LOW/MEDIUM/HIGH, keys `off/low/medium/high`,
  labels Off/Low/Medium/High, short Med for Medium, DEFAULT
  MEDIUM, `byKey` case-insensitive, unknown/nil -> MEDIUM.
- 7 preset rungs carry SSAO: Low off, Low-Mid low,
  Mid/Mid-High medium, High/High-Ultra/Ultra high; preset
  summaries updated accordingly (not copied here — the mac
  ladder summaries stay cycle-116 text until the settings
  wiring slice, to avoid claiming a live effect).
- Snapshot/codec: `"ssao"` key in saved-preset JSON, legacy
  missing -> MEDIUM; `matchingPreset` includes SSAO;
  `nearestPresetLevel` adds 0.4 per ordinal step.
- `Prefs.ssao_quality` persisted string.
- `resolveQualityPostOptions`: Battery Saver OR thermal
  throttling forces SSAO Off. Parameter tables — resolution
  0.5 (High 1.0); radius 0.30/0.30/0.35/0.40; intensity
  0/0.85/1.0/1.15; bilateralThreshold 0.05/0.08/0.05/0.04;
  Filament QualityLevel low/low/medium/high (Off -> low).
- Renderer: dirty-tracked `syncQualityPostOptions` sets
  `view.ambientOcclusionOptions` (fields only when enabled).
- UI: Graphics settings (Lighting & Shadows) + Phototools
  snapshot overrides, gated on Filament backend / Battery
  Saver.

## Prior mac credit (untouched, not duplicated)

- `GraphicsQualitySettings.swift` (cycle 116): 7-step
  `MacGraphicsPreset` ladder, snapshot, saved-preset codec,
  battery saver, `ProcessInfo.thermalState` throttling.
- `MacThermalHeadroom509.swift` (cycle 509): thermal tiers.
- Amblit/material `ambientOcclusion` = ORM occlusion channel,
  not screen-space AO. `MacClientAo*` = Animation Overrider.
- No SSAO type/mapping/profile existed; that was the gap.
  Cycle-511 staged work in the mac-seed checkout untouched;
  this leg built on remote-equivalent tree `22deff5d`
  (remote `c90ff6fa`) in a separate worktree.

## Landed (macOS translation)

`MacSsao514.swift` + `MacSsao514TestVectors.swift` (23 pinned
vectors, pbxproj `...29E/...29F`): `MacSsaoQuality514`
(keys/labels/default/byKey verbatim), preset mapping over the
existing `MacGraphicsPreset`, `resolve(...)` with Android's
tables and battery/thermal guards, saved-preset `"ssao"`
encode/decode with legacy MEDIUM fallback, nearest-preset
0.4/ordinal distance, prefs key `ssao_quality`.

macOS parameters: Swift + SwiftUI (Xcode), Filament on Metal;
global setting for every world window (multi-window resizable
desktop — no per-window override invented); Settings-window
picker + View-menu submenu descriptors (mouse + Full Keyboard
Access, checkmark stays on the requested tier while a guard
pauses the effect, with a Settings explanation string — a
macOS addition, Android collapses both guards to one Bool);
no touch/safe-area/lifecycle parameters, no entitlement or
file-access change. Policy-only: no Filament wiring faked.

## Remainder (recorded, not landed)

- AA: `AntiAliasingMode` none/fxaa/taa/msaa_4x (default FXAA;
  presets FXAA Low..Mid-High, TAA High..Ultra), TAA requires
  post-processing (neutral Linear tonemapper kept alive),
  MSAA 4x fallback when TAA requested with post off, guards
  disable TAA/MSAA, `"aa"` codec key, `anti_aliasing_mode`
  pref, 0.5 nearest-preset weight.
- SSR: presets on High..Ultra, gated on dynamicSkyIbl +
  guards, thickness 0.10 / bias 0.01 / maxDistance 3.0 /
  stride 2.0, requires post-processing, `"ssr"` codec key,
  `ssr_enabled` pref (default false), 0.6 weight.
- SSAO wiring: add `ssaoQuality` to
  `MacGraphicsQualitySnapshot`/codec/settings store + Settings
  picker + View menu, dirty-tracked
  `ambientOcclusionOptions` sync in the Filament Metal view,
  Phototools snapshot override, preset summary text update.

## Verification

swift_balance via vectors.py import on both new files;
python mirror of resolve tables + float distance PASS.
Vectors pinned, not executed. No Xcode —
UNVERIFIED-ON-APPLE.

Remote: `4fa384ea878241c4ca4735a1fc19b75935ba8f76`
(tree `f4adeb6b65c6b00e14f6a817ae0725a22bed7586` verified
equal, parent `c90ff6fa96082ce30a894a81f84b1b5c993a139c`,
4 files +475, PATCH 200, commit readback verified).

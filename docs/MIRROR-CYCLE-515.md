# Mirror cycle 515 (macOS): anti-aliasing policy (Android PR #386, slice 2)

Android PR #386 "Enable Filament 1.81.1 SSAO, anti-aliasing
(FXAA/TAA/MSAA), and SSR with quality tiers and UI overrides"
(merge `dbda1e280d9b738d1e0c9e4ce3e8c982eea79fa3`, feature head
`56499656d1e7f413433607f1639a460c62076206`, 14 files
+802/-11), read exactly via PAT `gh.py` (`GH_LIMIT=1000000`,
STATUS 200; per-file patches). Cycle 514 mirrored the SSAO
slice (`MacSsao514`, remote `72c87d7506760e780e13d7eb8792b8db68466999`
record-fill); this leg mirrors the AA slice on that head.
SSR remains remainder.

## Android AA semantics (diff, not PR body)

- `AntiAliasingMode` NONE/FXAA/TAA/MSAA_4X, keys
  `none/fxaa/taa/msaa_4x`, labels Off/FXAA/TAA/MSAA 4x,
  DEFAULT FXAA, `byKey` case-insensitive, unknown/nil ->
  FXAA.
- 7 preset rungs carry AA: FXAA on Low/Low-Mid/Mid/Mid-High,
  TAA on High/High-Ultra/Ultra (preset summaries updated
  accordingly; not copied here — mac ladder summaries stay
  cycle-116 text until the settings wiring slice).
- Snapshot/codec: `"aa"` key in saved-preset JSON, legacy
  missing -> FXAA; `matchingPreset` includes AA;
  `nearestPresetLevel` adds a flat 0.5 on AA mismatch.
- `Prefs.anti_aliasing_mode` persisted string.
- `resolveQualityPostOptions` AA half: battery saver OR
  thermal throttling disables TAA and MSAA (sample count 1);
  FXAA stays on when requested, and a throttled TAA request
  does not fall back to FXAA. `requiresPostProcessing` when
  TAA is wanted (or SSR, remainder) so syncGlow keeps post
  on with a neutral Linear tonemapper. TAA requested with
  post inactive falls back to 4x MSAA (Android's
  taaWithoutPost test pins both the fallback and
  requiresPostProcessing).
- Renderer: dirty-tracked `syncQualityPostOptions` sets
  `view.antiAliasing` FXAA/NONE, `temporalAntiAliasingOptions`
  (feedback 0.04 only when TAA enabled),
  `multiSampleAntiAliasingOptions` (enabled iff count > 1).
- UI: Graphics settings chips + Phototools snapshot
  overrides; under Battery Saver the TAA/MSAA chips are
  disabled while Off/FXAA stay selectable ("TAA and MSAA
  paused while Battery Saver is active").

## Prior mac credit (untouched, not duplicated)

- `GraphicsQualitySettings.swift` (cycle 116): 7-step
  `MacGraphicsPreset` ladder, snapshot, saved-preset codec,
  battery saver, `ProcessInfo.thermalState` throttling.
- `MacThermalHeadroom509.swift` (cycle 509): thermal tiers.
- `MacSsao514.swift` (cycle 514): SSAO slice of this PR.
- `MacRefractionToneMapping.swift` mentions FXAA only as
  part of the post chain. No AA mode type, preset mapping,
  or Filament AA profile existed; that was the gap.
  Cycle-511 staged work in the mac-seed checkout untouched;
  this leg built by API on remote head `72c87d75` (tree
  `dc5c2f34644b0f3befa1e329f430cc3d15356a12`) after the
  mac-c514 checkout hit an execution-risk flag — no git or
  build ran inside that checkout.

## Landed (macOS translation)

`MacAntiAliasing515.swift` + `MacAntiAliasing515TestVectors.swift`
(28 pinned vectors, pbxproj `...2A0/...2A1`):
`MacAntiAliasingMode515` (keys/labels/default/byKey
verbatim), preset mapping over the existing
`MacGraphicsPreset` (FXAA x4 then TAA x3), `resolve(...)`
with Android's guard/fallback tables (throttle: TAA off,
MSAA 1 sample, FXAA stays; TAA-without-post reachable MSAA
4x safety net plus `requiresPostProcessing`), TAA feedback
0.04 only when enabled, saved-preset `"aa"` encode/decode
with legacy FXAA fallback, flat 0.5 nearest-preset distance,
prefs key `anti_aliasing_mode`.

macOS parameters: Swift + SwiftUI (Xcode), Filament on
Metal; global setting for every world window (multi-window
resizable desktop — no per-window override invented);
Settings-window picker + View-menu submenu descriptors
(mouse + Full Keyboard Access; Battery Saver disables the
TAA/MSAA items while Off/FXAA stay selectable and the
requested mode stays checked, coherent with resolve;
thermal pauses via resolve with a Settings explanation —
a macOS addition, Android collapses both guards to one
Bool and gates the UI on battery only); no
touch/safe-area/lifecycle parameters, no entitlement or
file-access change. Policy-only: no Filament wiring faked.

## Remainder (recorded, not landed)

- SSR: presets on High..Ultra, gated on dynamicSkyIbl +
  guards, thickness 0.10 / bias 0.01 / maxDistance 3.0 /
  stride 2.0, requires post-processing, `"ssr"` codec key,
  `ssr_enabled` pref (default false), 0.6 weight; wiring
  ORs SSR into `requiresPostProcessing` with the AA flag.
- AA wiring: add `antiAliasingMode` to
  `MacGraphicsQualitySnapshot`/codec/settings store +
  Settings picker + View menu, dirty-tracked
  antiAliasing/temporal/multiSample sync in the Filament
  Metal view (honouring `requiresPostProcessing` with the
  neutral Linear tonemapper), Phototools snapshot override,
  preset summary text update.

## Verification

swift_balance via vectors.py import on both new files;
python mirror of resolve tables + menu gating PASS.
Vectors pinned, not executed. No Xcode —
UNVERIFIED-ON-APPLE.

Remote: `052daa8543c69278a401d410cc51bf5b49ee7d04`
(tree `e9a3f9c42fa82d6002920b2054c9414881d83d85` verified,
parent `72c87d7506760e780e13d7eb8792b8db68466999`,
4 files +533, PATCH 200, commit readback verified).

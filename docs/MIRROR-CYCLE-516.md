# Mirror cycle 516 (macOS): screen-space reflections policy (Android PR #386, slice 3)

Android PR #386 "Enable Filament 1.81.1 SSAO, anti-aliasing
(FXAA/TAA/MSAA), and SSR with quality tiers and UI overrides"
(merge `dbda1e280d9b738d1e0c9e4ce3e8c982eea79fa3`, feature head
`56499656d1e7f413433607f1639a460c62076206`, base
`1b188f0068d1c536332b76c0c0b6f2d30a7efe79`, 14 files
+802/-11), read exactly via PAT `gh.py` (`GH_LIMIT=1000000`,
STATUS 200; PR body + per-file patches). Cycle 514 mirrored
the SSAO slice (`MacSsao514`) and cycle 515 the AA slice
(`MacAntiAliasing515`, code `052daa85`, record `9cf72043`);
this leg mirrors the remaining SSR slice on that head,
closing PR #386's policy surface on macOS. Cycle-511 staged
queue / mac511 re-chain still owed, untouched and not
entangled.

## Android SSR semantics (diff, not PR body)

- Bool toggle, default false everywhere: `Prefs.ssr_enabled`,
  `GraphicsQualitySnapshot.ssrEnabled`, renderer fields
  (Filament and GLES alike), saved-preset codec `"ssr"` with
  legacy missing -> false.
- 7 preset rungs carry SSR: off on Low/Low-Mid/Mid/Mid-High,
  on on High/High-Ultra/Ultra (preset summaries updated
  accordingly; not copied here — mac ladder summaries stay
  cycle-116 text until the settings wiring slice).
- `matchingPreset` requires exact SSR equality;
  `nearestPresetLevel` adds a flat 0.6 on SSR mismatch
  (AA 0.5, SSAO 0.4/ordinal step).
- `resolveQualityPostOptions` SSR half: effective SSR =
  `!throttled && requested && dynamicSkyIbl`, throttled =
  battery saver OR thermal throttling. A guard pauses SSR
  with no substitute effect (no fallback invented, same as
  throttled TAA getting no FXAA). Parameters are constants
  thickness 0.10 / bias 0.01 / maxDistance 3.0 / stride 2.0.
  `requiresPostProcessing = wantTaa || effectiveSsr` so
  syncGlow keeps post on with a neutral Linear tonemapper.
- Renderer: dirty-tracked `syncQualityPostOptions` sets
  `view.screenSpaceReflectionsOptions` (parameter fields
  only when enabled). GLES renderer stores `ssrEnabled` but
  never applies it (silent no-op; UI badges Filament-only).
- UI: Graphics settings (Lighting & Shadows) switch +
  Phototools snapshot override, gated on Filament backend
  (`!isGlesActive`), dynamic-sky IBL, and Battery Saver;
  summary priority backend > battery saver > needs-IBL >
  on/off.

## Defects not copied / divergences

- Android `checked = filament && skyIbl && !batterySaver &&
  ssrEnabled` masks the requested state: under any guard the
  switch reads Off and cannot be pre-armed. macOS keeps the
  requested state checked, disables only on a non-Filament
  backend, and explains the pause in the summary.
- Android's UI never shows thermal throttling (resolve
  pauses SSR while the switch still reads "Active"). macOS
  surfaces thermal as its own reason, split from battery
  saver (as in cycles 514/515).
- Android's effective SSR ignores `postProcessingActive`
  (only TAA is gated on it), relying on syncGlow running
  first; resolving SSR alone could enable it without a post
  pass. Here `ssrEnabled` requires the post pass while
  `requiresPostProcessing` still tells wiring to keep post
  on — cycle 515's TAA shape, minus any fallback.
- Android's profile carries the parameter constants even
  when disabled; here they are nil when off (renderer writes
  them only in the enabled branch; Filament defaults not
  invented — cycle 515's taaFeedback pattern).
- Off-summary copy drops Android's "on mobile GPUs".

## Prior mac credit (untouched, not duplicated)

- `GraphicsQualitySettings.swift` (cycle 116): 7-step
  `MacGraphicsPreset` ladder, snapshot, saved-preset codec,
  battery saver, `ProcessInfo.thermalState` throttling.
- `MacThermalHeadroom509.swift` (cycle 509): thermal tiers.
- `MacSsao514.swift` / `MacAntiAliasing515.swift` (cycles
  514/515): SSAO and AA slices of this PR; the combined
  requires-post OR here consumes cycle 515's profile.
- No SSR type, preset mapping, or Filament SSR profile
  existed on the mac remote; that was the gap.

## Landed (macOS translation)

`MacScreenSpaceReflections516.swift` +
`MacScreenSpaceReflections516TestVectors.swift` (25 pinned
vectors, pbxproj `...2A2/...2A3`): default false, prefs key
`ssr_enabled`, saved-preset `"ssr"` encode/decode with
legacy false fallback, preset mapping over the existing
`MacGraphicsPreset` (off x4 then on x3), `resolve(...)`
with Android's guard/IBL/backend tables and parameter
constants (nil when off), `requiresPostProcessing` plus
the combined OR with cycle 515, flat 0.6 nearest-preset
distance, Settings/View-menu toggle descriptor and
Phototools copy.

macOS parameters: Swift + SwiftUI (Xcode), Filament on
Metal over linkpoint-base macosArm64/macosX64; global
setting for every world window (multi-window resizable
desktop — no per-window override invented); Settings-window
toggle + View-menu item descriptors (mouse + Full Keyboard
Access; requested stays checked under guards with a summary
explanation); no touch/safe-area/lifecycle parameters, no
entitlement, sandbox, or file-access change. Policy-only:
no Filament wiring faked. Translation, never an iOS copy.

## Remainder (recorded, not landed)

- SSR/AA/SSAO wiring: add `ssrEnabled` (with cycle 514/515
  fields) to `MacGraphicsQualitySnapshot`/codec/settings
  store + Settings toggle + View menu, dirty-tracked
  `screenSpaceReflectionsOptions` sync in every window's
  Filament Metal view honouring `combinedRequiresPostProcessing`
  (post on + neutral Linear tonemapper), Phototools snapshot
  override, preset summary text update.
- Cycle-511 staged queue / mac511 re-chain still owed.
- First Xcode run of the pinned vectors.

## Verification

swift_balance via vectors.py import on both new files;
python mirror of resolve tables + toggle gating PASS.
Vectors pinned, not executed. No Xcode —
UNVERIFIED-ON-APPLE.

Remote: `1686ce5adae1390ee1d76204238c8513342b3521`
(tree `2580a03e894496fb67bf0a76e5fb7558fe5b3e77` verified,
parent `9cf720438571022316c2927fd2ae5816068d57a9`,
4 files +626, PATCH 200, commit readback verified).

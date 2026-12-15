# Mirror cycle 604 — macOS leg

Target: newest substantive Apple/iOS landing in
`b027cb3a..887d1fcf` (68 commits; PR merges #167 world-tools,
#187 localization, #195 focus wrappers, #211 unified
multiplatform, #208 viewport consolidation). Newest is PR #208,
merge `887d1fcf` (parents `d341522e` + `8e1e6247`, core commit
`bdfd96d5`): the duplicate iOS viewport shells
(`WorldViewportView`, `FilamentMetalView`,
`FilamentMetalRenderEngine`) are deleted,
`WorldViewportHostView` + `FilamentWorldRenderEngine`
(Filament 1.81, Metal) become the one live pipeline,
`WorldRenderEngine` gains `applyGraphicsSettings(_:)` (live
SSAO/SSR/AA/shadows/glow/draw distance, clamped, no engine
recreation), `SessionBridge` ingests scene objects only when
`scene.version` changes and reconciles kills as
previous-minus-incoming local IDs (reset `-1`/empty on
disconnect and region change), and `RenderingSettingsStore`
gains a pure LOD histogram (nil before objects/diagnostics,
HUD excluded, beyond draw distance excluded, detail buckets
0/1/2/3) with a selected-object readout
(`tan = factor * radius / distance`). c511/c519 untouched.

## Landed (macOS parameters)

- `Linkpoint/MacViewportConsolidation604.swift` — pure
  contract: one engine slot per window (second attach returns
  the existing engine, never a stacked duplicate shell),
  in-place clamped live graphics settings (same engine id;
  torn-down window refuses whole), version-gated scene ingest
  with kill reconciliation and reset, LOD histogram + selected
  readout over the existing `MacMeshLod` (cycle 13, credited,
  not duplicated).
- `Linkpoint/MacViewportConsolidation604TestVectors.swift` —
  golden checks (single shell, in-place apply/clamps, teardown
  refusal, ingest skip/kill/reset, histogram gate/exclusions,
  floored-factor readout).
- pbxproj registration (ids 374/375).

macOS parameters, distinct from iOS — translation, never a
copy: multi-window resizable desktop, one engine/ingest
tracker/eye/selection per window, windows never clear each
other's state; mouse + keyboard selection, LOD readout in a
View-menu-toggleable debug overlay in the same window (no
touch sheet); graphics changes apply live from Settings/View
menu without relog or recreation; no new sandbox entitlement
or file access. Filament on Metal over the base
macosArm64/macosX64 frameworks.

## Defects not copied

- `refreshLodDebugSnapshot` is `#if canImport(UIKit)` gated —
  a silent no-op if translated literally to macOS. Here the
  computations are platform-neutral values the macOS host
  calls directly.
- Histogram passes `lodFactor` unfloored while the selected
  readout floors it — the two can disagree. One floored factor
  (`MacMeshLod.minimumLodFactor`) feeds both here.
- Ingest invents identity (`fullId ?? UUID()`), churning IDs
  for unknown objects. Missing full ID stays nil; local ID
  keys reconciliation.
- NaN distance slips `distance > maxDistance` and gets
  bucketed. Non-finite objects are excluded and counted
  separately here.
- `applyGraphicsSettings` stores the snapshot even on a
  destroyed engine (super before the guard). Refused whole
  here.
- Hard-coded default eye (128, 128, 25): the eye is an
  explicit per-window input here, no implicit region centre.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM; Swift balance via
`vectors.py` import (`swift_balance`) and a Python replica of
the registry/ingest/histogram logic. Disk 45 GB, below the
55 GB floor — source-only, no downloads.

## Gaps / catch-up

- G-604-mac-1: live wiring — the mac render host does not yet
  own a per-window `EngineRegistry` slot/`SceneIngestTracker`,
  feed scene-version ingests, drive the Filament pipeline from
  `applyGraphicsSettings`, or render the histogram overlay.
- G-604-mac-2: Xcode compile + vector run on macosArm64/X64.

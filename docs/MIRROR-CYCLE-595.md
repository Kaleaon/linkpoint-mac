# Mirror cycle 595 (macOS) — unified HUD presentation (Android PR #842)

Origin: Android PR #842 "Implement unified HUD presentation pipeline
with native SL root transforms", merge `e9ac03e43ee11be645e09a4a23b698b3a2a96c38`,
head `0024513ad5f7f262deead902245980ff79cd9023`, base
`42e1917af3aace2b2a70203fe8337a3e9bc1bfe8`, 18 files +865/-92, read via
gh.py (PR + per-file patches + Hud.kt at the merge commit).

## Semantics mirrored (contract level, macOS parameters)

- Native SL HUD space: linkset-bounds normalization removed. 1.0 SL
  HUD metre = 2.0 orthographic view units = full window height at
  userScale 1 (clamped [0.05, 10]); scripted llSetPos/llSetScale
  minimize/slide keep authored size/position relative to the
  attachment anchor. Axis map (x, y, z) -> (-y, z, -x); x-depth
  compressed into a 0.01 Z slab under the 0.02 layer step.
- One fit matrix drives drawing, mouse picking (window points,
  top-left origin), and projected hovertext (front-most layer first;
  blank/zero-alpha/water-marker filtered).
- Animated-texture HUD faces get per-prim isolated material keys
  (the origin removed its `!hud` exclusion); static faces share.
- Snapshot capture: atomic temporary suppression of all visible
  HUDs, exact restore of order + active edit target, manually-hidden
  set untouched.
- Stereo preview blocks HUD pointer (click/grab) dispatch.

macOS translation: resizable-window aspect in points (recomputed on
resize), menu-bar/toolbar/Dock insets as edge padding, mouse picking
instead of touch, per-window visibility/suppression state. The
existing `HudPlacement.swift` legacy bounds-fit is superseded by this
contract but not yet rewired (G-595-1).

## Origin defects not copied

- Non-finite prim position/scale clamped to 0 (teleport to origin,
  corrupt extents) -> prims dropped and counted.
- Negative scale magnitudes passed the clamp -> absolute-valued and
  reported; zero scale axis drops the prim.
- `fitScale(extents:)` silently ignored extents -> native scale
  takes no extents.
- Negative userScale silently clamped to the positive floor, NaN
  became 1 -> typed rejection.
- Restore invented an active target (last visible); empty worn set
  disabled filtering (detached HUDs resurrect) -> never invents,
  always filters, snapshots single-use/generation-checked, nested
  suppress rejected.
- Hovertext used unclamped live scale, label pinned inside the top
  edge -> sanitized corners, label above the prim, clamped in-window.

## Landed

- `Linkpoint/MacUnifiedHud595.swift` — policy above.
- `Linkpoint/MacUnifiedHud595TestVectors.swift` — pinned vectors
  (`pinnedVectors595()`), including origin values (0.5 m = 1 view
  unit, minimize shift (-2dy, +2dz), anchor formula).
- pbxproj ids 356/357.

Policy only, UNVERIFIED-ON-APPLE (no Xcode on this VM; swift_balance
+ python replica of the vector arithmetic only).

## Catch-up / gaps

- G-595-1: live wiring — replace HudPlacement legacy fit in the
  Filament/Metal HUD pass, hovertext overlay, snapshot suppression,
  and pointer dispatch with this contract; retire on detach for
  animated material instances.
- G-595-2: Xcode build + on-device (Mac) verdict.
- #540 remainder: noted in the brief as owed; STATE.md records it
  closed at cycle 577 (732f6d15) — not displaced, no action taken.

# Mirror cycle 513 (macOS) — Picture-in-Picture

Target: Android PR #390, merge `671b9b4e` (head
`27a88e77`, base `2969e570`, 21 files +770/-71),
"feat: add Android Picture-in-Picture mode for 3D
World viewport". Built atop mac main `a88a135c`
(local `e51fe9e`, cycle-512 record), independently
of the flag-held cycle-511 staged slice (`ce947fe`
/ tmp ref `912f37a4`), which is untouched; pbxproj
ids `29C/29D` follow 512's `29A/29B` and skip 511's
`298/299` so the slices compose.

## What #390 actually changed (verified from the diff)

- Pure `PictureInPicturePolicy`: eligible only when
  connected/reconnecting, on the World tab, opted in
  (`Prefs.picture_in_picture_enabled`, default off),
  device supports PiP; 16:9 aspect; viewport keeps
  rendering while STARTED in PiP.
- MainActivity: `PictureInPictureParams` (16:9,
  source-rect hint, auto-enter + seamless resize on
  API 31+, `onUserLeaveHint` fallback API 26–30),
  RemoteActions for voice-mute toggle and return to
  full screen, manifest `supportsPictureInPicture`.
- Chrome-free viewport via `movableContentOf`,
  surface/SwapChain preserved; `SessionLifecycleTracker`
  keeps `appInForeground` true while PiP is visible
  (AgentPause skipped).
- Render caps in PiP: 30 FPS, 0.50–0.65 render
  scale, post-FX capped, worn-HUD rendering paused
  (Filament + GLES paths). Also an unrelated
  `TextureUploadBudget` nanoClock injection.

## macOS translation

macOS has no activity PiP; the equivalent is a
separate floating mini world window.
`MacPictureInPicture513.swift` (pure policy,
Foundation only): eligibility (connected/
reconnecting + World tab + opt-in + a world window
to float + not already floating), View-menu command
enablement (Option-Command-P; mouse + keyboard),
floating-window plan (NSWindow `.floating` level,
`canJoinAllSpaces` + `fullScreenAuxiliary`,
chrome-free, movable by background, 16:9 aspect
lock, fitted size clamped 320×180–960×540, stays
visible when another app is active — multi-window:
the main window stays open and closing the mini
window never disconnects), mute/restore actions,
foreground tracker (mini window alone keeps the
session foreground, AgentPause skipped, transitions
fire once), viewport-render rule, render plan
(30 FPS, 0.50–0.65 scale, HUD paused, post-FX
capped), and an idempotent enter/exit state
machine. 30 pinned vectors in
`MacPictureInPicture513TestVectors.swift`.

Prior cycles credited: 509 thermal headroom tiers
(stricter caps compose), 512 background-notification
foreground gate, MacWindowGeometry. Live NSWindow /
SwiftUI scene wiring, the View-menu command, and
Filament-Metal cap consumption are follow-ups, not
claimed. Base untouched (U-67).

## Android defects recorded, not copied

1. PiP branch wins over thermal/battery caps in
   `AdaptiveVSyncController` and the resolution
   profile, defeating a stricter thermal cap while
   in PiP. Here the strictest active cap wins.
2. Eligibility loss while already in PiP
   (disconnect, setting off) is unhandled — the PiP
   window stays up on a dead session. Here it plans
   an automatic restore (reconnecting stays
   eligible, so a transient drop does not yank it).
3. Mute RemoteAction always present, even with no
   voice session / mic permission. Here mute exists
   only when voice is connected.
4. Source-rect hint is the whole decor view (chrome
   included) and 16:9 is fixed regardless of the
   viewport. Here size is fitted at 16:9 within
   min/max, non-finite proposals sanitised.
5. GLES path caps only telemetry
   `maxRenderScalePercent` (65), not the actual
   render scale. One render plan here is the single
   source for both render paths.
6. `onDestroy` clears PiP state, firing a
   background/AgentPause transition on recreation.
   Teardown here is silent and distinct from exit.

## Verification

UNVERIFIED-ON-APPLE (no Xcode on this VM):
`swift_balance` `([], 0)` on both new files (via
`vectors.py` import), Python replica of the
fit/cap/tracker rules PASS, pbxproj def ids unique
(802, no duplicates), 401 Swift files. Landed on
linkpoint-mac main as `d8fff79d` (parent `a88a135c`,
tree `3f541714` verified equal, PATCH 200, 4-file
readback verified, tmp ref deleted/404).

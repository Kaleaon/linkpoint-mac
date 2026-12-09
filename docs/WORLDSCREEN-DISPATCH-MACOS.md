# WorldScreen movement dispatch (W1–W4) — macOS parity spec

Mirror cycle 346. Android source: Linkpoint-Android remote main
`d7557524`, feature commit `a60b1d1c` ("feat(viewer): add new UI
layout packs and movement preferences", v2.0.0.106),
`WorldScreen.kt` (+748/−479) and `WorldInput.kt`
(`movementPulses`, `releaseAllHoldingKey`), read fresh this
cycle from the remote compare blobs (the local
linkpoint-android tree is stale at `3616dcf`). Trunk
`ViewerSession.setMovement` at `ViewerSession.kt:5914` in
the same commit; base `ViewerSession.setMovement` at
`ViewerSession.kt:5237` (base remote `f251ca87`). Scope survey:
s905 `cycle346-worldscreen-scope.md` (iOS). Code:
`Linkpoint/MacWorldMovementDispatch.swift`. Vectors:
`/tmp/c346-mac-dispatch-vectors.py` (67/67 PASS).

This spec covers the DISPATCH half only (W1–W4). W5–W9
(cockpit/drawer mounts, joystick toggle, Cam/Hover collapse,
chat-bar onMessageSent) are the next cycle. The
ThemedToolChrome / WorldChatBar-geometry / AdaptiveSplitCockpit
NavChrome branches are the queued 4-new-packs piece, not this
rework.

## Android surface table (verified this cycle)

| Trunk piece | Location | macOS home |
|---|---|---|
| Dispatch loop (state-change + 96 ms + yaw) | WorldScreen.kt, reworked block | `MacMovementDispatcher.tick` |
| Input resolution (stick/pad/hw priority) | WorldScreen.kt, same block | `MacMovementSources.resolve` |
| `movementPulses` flow (buffer 32) | WorldInput.kt | `MacMovementPulseCollector` |
| `pulse*Step` jobs (160 ms tap / 350 ms pad) | WorldScreen.kt | `MacWorldMovementSessionAdapter.applyPulse` + `MacStepValue` |
| `requestViewportFocus(clearComposeFocus)` | WorldScreen.kt | `MacWorldViewportFocusRequester` |
| DPad press-start + 220 ms suppression | WorldScreen.kt `DirectionalPadButton` | `MacPadPressGate` |
| `setMovement(..., turn, mouselook, fromAutoPilot)` | ViewerSession.kt:5914 | `MacMovementCommand` (shape) / adapter `send` (6-arg base form + `MacMovementSendLoss`) |

## Decisions (D-C346-*)

- **D-C346-1 Mount: the dispatch is a pure model + a session
  adapter, staged against the future world view.** There is no
  macOS world viewport (same as iOS — the s905 survey found no
  WorldScreen/WorldView in either Apple tree), so nothing here
  is wired to a live view or a live session. The adapter takes
  the base session as an init parameter (the
  CameraSessionAdapter precedent) and the world view will drive
  `tick(sources:elapsedMs:autoPilotIdle:)` from its frame loop
  at 16 ms (33 ms low-power), feed key-downs through
  `noteKeyDown/noteKeyUp`, and call `deactivate()` when the
  world goes inactive. No view code is invented to host it.
- **D-C346-2 Pulses are keyed by resolved action, never by key
  code.** The trunk's `WorldInputController` resolves the
  physical key to a `WorldAction` and emits the pulse on first
  down. On macOS the remap layer resolves the key; the
  collector only tracks actions. "First down" is an AppKit
  key-down with `isARepeat == false` whose action is not
  already held — the trunk's `newlyPressed && repeatCount ==
  0`. A repeat down emits nothing, so a held key never
  re-pulses (this is also the keyboard half of W4).
- **D-C346-3 Focus is first responder, not Compose focus.**
  The trunk's `sv.requestFocus()` is
  `window.makeFirstResponder(worldView)`; "clear Compose
  focus" is `window.makeFirstResponder(nil)`; the deferred
  re-request is a `DispatchQueue.main.async` re-check of the
  same gates (the trunk's `sv.post`). The requester takes
  the view as a parameter — it owns no view. The gates are
  the trunk's: world active, no overlay open, no text input
  focused, no HUD focused. A surface touch-down requests
  unconditionally (clearing text focus first); overlay-close
  / surface-attach request only when the gates allow.
  `viewportFocused` still defaults FALSE on macOS (D78.7 /
  trap T7) — the viewport must affirmatively gain first
  responder; the requester is the call that makes it gain.
- **D-C346-4 The DPad gate is a press-duration value, and the
  keyboard needs no gate.** The future on-screen DPad records
  the mouse-down time and consults `MacPadPressGate` on
  click: >= 220 ms suppresses the tap (a sustained hold
  already moves via the loop; only a tap steps). The keyboard
  analogue is the repeat rule in D-C346-2 — AppKit repeats
  ARE the hold, so no second gate is built for keys.
- **D-C346-5 Trunk quirks are carried verbatim, recorded not
  fixed.** (a) The yaw comparison is a raw absolute
  difference with no ±π wraparound handling — a yaw crossing
  the wrap dispatches once, spuriously. (b) A vertical step
  falls back to `stepUp` even when not flying (the trunk's
  `else -> stepUp`) — a tap pulse still steps. (c) The first
  tick after activation dispatches a held input immediately
  (the trunk's lasts start at 0/false). (d) `fast` is the
  stick's run detent while the stick is active, else true —
  so a keyboard-only tick always asks to run; the base run
  rule (B346-4) then decides.
- **D-C346-6 Turn/mouselook/fromAutoPilot loss is recorded,
  never silently dropped.** Base `setMovement` takes six
  args (B346-1). The adapter sends the 6-arg form and keeps
  the loss in `lastSendLoss` (turn value, mouselook flag,
  fromAutoPilot flag), cleared on the next lossless send.
  The turn pulse's camera-orbit half (0.08 rad key tap /
  0.28 rad pad tap) still applies locally through the
  `onTurnOrbit` seam — the rig orbits, the sim just does not
  hear the turn yet. The adapter never claims otherwise.
- **D-C346-7 Honest omissions.** No world viewport exists, so
  the tick is never driven and no movement is live on macOS
  today. No `setMovement` call site existed before this leg
  (only comments) — this leg adds the first one. The
  `onTurnOrbit` seam is nil until the camera rig lands.
  Auto-Pilot idle is read from `MacRadarSessionAdapter`
  (the shell's own controller), not from base (B346-2 — base
  has no AutoPilot state). The locomotion snapshot (B346-3)
  is a base follow-up; nothing here publishes one.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
The Android bug was in the OLD dispatch: strafe came only
from hardware axes, `fast` was not the stick's run detent,
and the loop dispatched blindly every 96 ms. The rework
(W1) fixes exactly that: state-change dispatch, strafe from
the stick, `fast` from the run detent.

On macOS the ported dispatch carries the FIX, not the bug:
forward/back resolve to `AT_POS`/`AT_NEG` through the
6-arg base `setMovement` (base :5237-5244), so when the
world view lands, forward/back will MOVE. The exact path:
future world view → `MacWorldMovementSessionAdapter.tick`
→ `MacMovementSources.resolve` → `MacMovementDispatcher`
→ `send` → base `ViewerSession.setMovement(forward:strafe:
up:yaw:fly:fast:)` → `keyboardControlFlags` AT_POS/AT_NEG
→ `sendAgentUpdate` when CONNECTED.

What is untouched: there is no live forward/back path on
macOS today — no world viewport, no dispatch loop, no prior
`setMovement` call site — so this leg changes no live
behaviour. It stages the corrected dispatch. The one live
gap: TURN does not reach the sim until B346-1 lands (base
`turn` param); a turn tap orbits the camera locally only.

## Base gaps (B346-1–B346-4, s905 — base follow-ups, not this leg)

- **B346-1** `setMovement` shape: trunk 9-arg (turn,
  mouselook, fromAutoPilot, AutoPilot cancel, locomotion
  publish, AWAY flag in `sendAgentUpdate`); base 6-arg.
- **B346-2** `AutoPilotState` exposure: trunk has it; base
  has no AutoPilot at all.
- **B346-3** Locomotion snapshot: trunk publishes
  `_locomotion` (`AoLocomotionState`) from `setMovement`;
  base publishes nothing.
- **B346-4** Run rule: trunk run = `(fast || alwaysRun) &&
  (forward != 0 || strafe != 0)`; base `keyboardRunning =
  fast && forward != 0` — strafe-only never runs, `alwaysRun`
  not consulted.

## Verification

- Android source re-verified via the s905 remote compare
  blobs (`/tmp/c346-compare.json`, 46 files) + the extracted
  WorldScreen/WorldInput patches + trunk `ViewerSession.kt`
  blob (`/tmp/c346-AndroidViewerSession.kt`, setMovement
  :5914-5951) + base `ViewerSession.kt` (`:5237-5249`,
  local base-seed — 6-arg form confirmed).
- Independent Python re-implementation
  (`/tmp/c346-mac-dispatch-vectors.py`, from the Kotlin
  source) — **67/67 PASS**: resolution 18, dispatch decision
  13, pulse mapping 12, collector 9, step expiry 3, pad gate
  6, focus gates 6.
- `vectors.py` `swift_balance` on the new Swift file:
  `([], 0)` — balanced (the fixed script worked this run;
  cycles 343/345 reported it hanging).
- pbxproj referential validation: new IDs `...15D` present
  in all four places (5 occurrences — the build-file def
  line carries the id twice); buildfile defs 254→255,
  fileRef defs 256→257; no buildfile references a missing
  fileRef; no group child references a missing def. The
  `...12E` collision untouched.
- Base-seed untouched (U-67 in flight). No WORK-QUEUE claim.
  No iOS code. Shared Apple STATE.md NOT edited (per brief).
- No Xcode compile — Apple proof pending. No Swift test file
  (no test target exists — established precedent). No
  live-socket tests. OpenSim not needed (no new grid call
  exists in this chunk — the adapter's `setMovement` only
  sends an AgentUpdate when CONNECTED, and the session is
  DISCONNECTED until the session cycle lands `connect`).
- Disk 55 GB free at start — AT the floor; no downloads,
  source-only work.

## First Xcode build items (correct in this file only)

- `session.setMovement(forward:strafe:up:yaw:fly:fast:)`
  — the Kotlin/Native export spelling of base
  `ViewerSession.setMovement` (base :5237), written in the
  `dispatchLeapCamera(api:op:)` precedent shape; confirm
  against the generated header (`LinkpointBase-Swift.h`).
  Kotlin `Int` → `Int32`, `Float` → `Float`, `Boolean` →
  `Bool`; all six args passed explicitly (Kotlin defaults
  do not cross into Swift).
- `worldView.isHiddenOrHasHiddenAncestor` in
  `MacWorldViewportFocusRequester` (the trunk's
  `isAttachedToWindow && isVisible` guard).
- `Task.sleep` + `Task.isCancelled` in the adapter's step
  clear (the trunk's `delay(durationMs)` job).
- The adapter's `@MainActor` isolation vs the world view's
  frame-loop call site.
- `MacMovementCommand` / `MacMovementSources` field
  spellings against `MacJoystickState` (cycle 338 — already
  in the tree, read this cycle).

## Pending / not claimed

- W5–W9 (cockpit/drawer mounts, joystick toggle, Cam/Hover
  collapse, chat-bar onMessageSent) — next cycle.
- The 4-new-packs NavChrome geometry — queued piece.
- B346-1–B346-4 — base follow-ups (U-67 queue).
- The world viewport itself (the mount point for the
  tick, the focus callbacks, and the DPad) — still missing
  on macOS and iOS alike.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` strays
  (38/40/41/49/65/68/79/134/147) — pre-existing, left
  untracked, not committed here.

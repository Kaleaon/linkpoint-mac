# Mirror cycle 346 (macOS) — WorldScreen movement dispatch, W1–W4

Target: the movement-dispatch half (W1–W4) of the WorldScreen
rework from Android `a60b1d1c` ("feat(viewer): add new UI
layout packs and movement preferences", v2.0.0.106), remote
Android head `d7557524`. The ninth bounded piece of the rest
of `a60b1d1c` (after theme data c337, movement prefs/joystick
c338, D261 AO c339, ChatLogStore c340, SavedAccountProfiles
c341, InventoryShoppingToolsUi c342, PresenceAndLogsUi c343,
QuickPrefsDrawer c344, Account Hub c345). W5–W9 are NEXT cycle,
NOT this one. The ThemedToolChrome / WorldChatBar-geometry /
AdaptiveSplitCockpit NavChrome branches are the queued
4-new-packs piece, NOT this rework.

## Android source (verified this cycle, not trusted from the brief)

- Remote compare `cea65f1a...a60b1d1c` re-read via the s905
  blobs (`/tmp/c346-compare.json`, 46 files) + extracted
  patches `c346-extract-WorldScreen.patch` (1,582 lines) +
  `c346-extract-WorldInput.patch`. The local
  linkpoint-android tree is stale at `3616dcf` — NOT used.
- `WorldScreen.kt` +748/−479: the dispatch loop reworked to
  state-change dispatch with a 96 ms cadence, yaw steps
  0.02/0.04 rad, AutoPilot-Idle state; `movementPulses`
  collector (160 ms, turn 0.08 rad); `requestViewportFocus`;
  DPad >=220 ms hold suppression.
- Trunk `ViewerSession.setMovement` at :5914 (blob
  `/tmp/c346-AndroidViewerSession.kt`, read fresh): 9 args
  incl. `turn`, `mouselook`, `fromAutoPilot`; manual input
  cancels AutoPilot; publishes `_locomotion`; AWAY flag in
  `sendAgentUpdate`.
- Base `ViewerSession.setMovement` at :5237 (local
  base-seed, base remote `f251ca87`): 6 args only — B346-1.
  `keyboardRunning = fast && forward != 0` — B346-4.

## Files

- `Linkpoint/MacWorldMovementDispatch.swift` (new): the W1–W4
  dispatch model + session adapter, in macOS parameters.
- `Linkpoint.xcodeproj/project.pbxproj`: one new file (IDs
  `...15D`, next after the `...15C` max), all four places each.
- `docs/WORLDSCREEN-DISPATCH-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-346.md` (this file).

## Decisions (D-C346-*) — full text in WORLDSCREEN-DISPATCH-MACOS.md

- D-C346-1 Mount: pure model + session adapter, staged
  against the future world view (none exists on macOS or
  iOS); the view will drive `tick` from its frame loop.
- D-C346-2 Pulses keyed by resolved action, never key code;
  first down = non-repeat down of an unheld action.
- D-C346-3 Focus is first responder (`makeFirstResponder`),
  not Compose focus; deferred re-request via main-async.
- D-C346-4 DPad gate is a press-duration value (220 ms);
  the keyboard needs no gate (repeats ARE the hold).
- D-C346-5 Trunk quirks carried verbatim (yaw wrap, vertical
  step fallback when not flying, first-tick dispatch,
  `fast` = run detent else true).
- D-C346-6 Turn/mouselook/fromAutoPilot loss recorded in
  `lastSendLoss`, never silently dropped (B346-1).
- D-C346-7 Honest omissions: no live tick, no live session,
  `onTurnOrbit` nil until the rig lands, Auto-Pilot idle
  read from the shell's own controller (B346-2).

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
The macOS leg ports the FIXED dispatch, not the bug:
forward/back resolve to AT_POS/AT_NEG through the 6-arg
base `setMovement`, so when the world view lands,
forward/back will MOVE. Exact path: future world view →
`MacWorldMovementSessionAdapter.tick` →
`MacMovementSources.resolve` → `MacMovementDispatcher` →
`send` → base `ViewerSession.setMovement(forward:strafe:
up:yaw:fly:fast:)` → `keyboardControlFlags` AT_POS/AT_NEG
→ `sendAgentUpdate` when CONNECTED. Untouched: there is no
live forward/back path on macOS today (no viewport, no
dispatch loop, no prior `setMovement` call site), so this
leg changes no live behaviour. One live gap: TURN does not
reach the sim until B346-1 lands; a turn tap orbits the
camera locally only.

## Verification

- Android source re-verified via the s905 remote blobs +
  extracted patches + trunk/base `setMovement` reads; all
  blobs by full 40-char sha.
- Independent Python re-implementation
  (`/tmp/c346-mac-dispatch-vectors.py`, from the Kotlin
  source) — **67/67 PASS**.
- `vectors.py` `swift_balance` on the new Swift file:
  `([], 0)` — balanced.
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
  live-socket tests. OpenSim not needed (no new grid call —
  the adapter's `setMovement` only sends an AgentUpdate
  when CONNECTED, and the session is DISCONNECTED until the
  session cycle lands `connect`).
- Disk 55 GB free at start — AT the floor; no downloads,
  source-only work.

## Pending / not claimed

- W5–W9 — next cycle. The 4-new-packs NavChrome geometry —
  queued piece. B346-1–B346-4 — base follow-ups.
- First Xcode build: `setMovement(forward:strafe:up:yaw:
  fly:fast:)` export spelling; `isHiddenOrHasHiddenAncestor`;
  `Task.sleep`/`Task.isCancelled`; adapter `@MainActor`
  isolation vs the frame loop; command/sources field
  spellings vs `MacJoystickState`.
- The world viewport itself (the mount point) — still
  missing on macOS and iOS alike.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` files
  (38/40/41/49/65/68/79/134/147) are pre-existing strays
  from earlier cycles — left untracked, not committed here.

## Commit

- Local leg commit: `7e876b7f2c4e56f961dfcf76af1b6524de3deec1`
  (tree `5ecfddf80585b9b6953e8f6ad028e8251bab3748`, parent
  `2e9fc4bd53546f10bdd61a32c38ab3782a63e74c`).
- Remote leg commit: `f444d8052ddf287949023cf405de2fa6803ab7d0`
  (parent exactly `075d6fc1824d9d603ffed0fc39ddabed529700ba`,
  tree exactly `5ecfddf8…` == local tree; read back via API:
  4 files, +1263/−0). Remote main verified at
  `f444d8052…` after the ref update.
- Record commit: `348f14fa59a4f440018d7bebffc921368bfe442b`
  (parent exactly `f444d8052…`, tree exactly
  `30fabc28…` == local tree; remote main verified at
  this sha by fresh readback after the ref update).

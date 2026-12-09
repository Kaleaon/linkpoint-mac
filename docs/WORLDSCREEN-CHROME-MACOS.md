# Mirror parity spec — WorldScreen chrome/mounts, W5–W9 (Android a60b1d1c)

Source platform: Android, remote Linkpoint-Android head
`d7557524`, commit `a60b1d1c` ("feat(viewer): add new UI
layout packs and movement preferences", v2.0.0.106).
Verified by the macOS leg of mirror cycle 347,
2026-12-09. The dispatch half (W1–W4) landed in cycle
346 (`MacWorldMovementDispatch.swift`,
`docs/WORLDSCREEN-DISPATCH-MACOS.md`); this spec is the
chrome/mounts half (W5–W9) only. The ThemedToolChrome /
WorldChatBar-geometry / AdaptiveSplitCockpit NavChrome
branches are the queued 4-new-packs piece, NOT this
rework — only `WorldChatBar.onMessageSent` + the
focus-clear belongs to W9 here.

## 1. Source verification (read fresh this cycle)

`WorldScreen.kt` at `d7557524` (2,179 lines) read from
`/tmp/c346-WorldScreen.kt` — the `d7557524` blob, whose
SHA was recomputed and matched by the cycle-346 leg. The
local linkpoint-android tree is stale at `3616dcf` and
was NOT used. Every pin below is a line number in that
blob.

| Piece | Android source | macOS piece |
|---|---|---|
| W5 cockpit row | WorldScreen.kt:1122–1226 | `MacWorldCockpitState` + `MacWorldEssentialsRow` + `MacWorldZenToggleView` |
| W5 tools menu | WorldScreen.kt:1959–2060 | `MacWorldTool` + `MacWorldToolsMenuView` |
| W6 pad | WorldScreen.kt:1292–1382 | `MacWorldMovementPadModel` + `MacWorldMovementPadView` + `MacWorldDPadColumnView` |
| W7 cluster | WorldScreen.kt:1385–1740 | `MacWorldCameraClusterState` + `MacWorldCameraClusterView` |
| W8 mounts | WorldScreen.kt:1802–1827, :1959 | `MacWorldDrawerKind` + `MacWorldDrawerMount` + `MacWorldDrawerState` |
| W9 chat bar | WorldScreen.kt:2078–2086 | `MacDockedLocalChatView.onMessageSent` + `MacWorldChatBarSend` |

## 2. W5 — Compact Essentials Cockpit (WorldScreen.kt:1122–1226)

Top row, 4 calm essentials + contextual pills, in this
order: Voice, Quick, AO, Tools, then (when applicable)
Recenter XR / Exit Stereo, Stand, Beacon. The row
scrolls horizontally; the Zen toggle stands alone
TopEnd.

- **Voice** (`VoiceCockpitPill`, opens `VOICE_MIXER`):
  macOS `MacWorldCockpitChip "Voice"`, active while the
  mixer is open or voice is connected; toggles
  `voiceMixerOpen` (D-C347-2). Voice state source:
  `MacVoiceSessionAdapter.voiceState == .connected`.
- **Quick** (`world_quick_prefs_chip`, `ThemedHudChip`
  "Quick", Tune icon): toggles `QUICK_PREFS`; active
  while the drawer is open. Mounts the cycle-344
  `MacQuickPrefsView` (D-C347-9).
- **AO** (`world_ao_chip`): label `"AO · <slot>"` ONLY
  while AO is enabled, else plain `"AO"` — verbatim
  (`:1160`, `if (aoRuntime.enabled) "AO ·
  ${aoRuntime.detectedSlot.shortLabel}" else "AO"`).
  **CORRECTION to the cycle brief**, which said the label
  is always `AO · <slot>`: the source gates it on
  `aoRuntime.enabled`. Active while enabled OR the AO
  drawer is open. Slot source on macOS:
  `MacClientAoSessionAdapter.runtime.detectedSlot
  .shortLabel` (cycle 339). Mounts the cycle-339
  `MacClientAoSettingsView` (D-C347-9).
- **Tools** (`world_tools_menu_chip`): toggles
  `TOOLS_MENU`; active = `secondaryToolActive` —
  verbatim (`:1125–1132`): the tools menu is open, or a
  photo/search/gestures/RLVa/diagnostics panel is open,
  or Quick-Touch is on, or RLVa restrictions exist, or
  render-filter overrides are active.
- **Recenter XR / Exit Stereo** (`world_xr_recenter_chip`
  / `world_xr_exit_chip`): only while `stereoEnabled`.
  Recenter calls `xrManager.recenter()`; Exit calls
  `host.setStereoPreviewEnabled(false)`. macOS: no
  recenter call exists (`MacXrSessionController` has
  begin/end session only, no recenter — 0 hits this
  cycle), so the chips are specified with callbacks and
  hidden while `stereoEnabled` is false; Exit wires to
  the XR controller's `endSession` when the stereo
  preview lands.
- **Stand** (`world_stand_up_chip`): only while
  `isSeated`; calls `host.session.standUp()`. macOS:
  base `standUp()` exists (base `ViewerSession.kt:6058`)
  and is already called by
  `GameControlSessionAdapter.standUp()` — the pill wires
  to that existing path (D-C347-12).
- **Beacon** (`world_clear_beacon_chip`): only while
  `activeBeacon != null`; clears it. macOS: no source
  exposes an active beacon yet (0 hits), so the pill is
  specified with a callback and hidden while
  `beaconPresent` is false (D-C347-12).
- **Zen** (`world_zen_toggle`, TopEnd, 48 pt): toggles
  `zenOn`; icon fullscreen / fullscreen-exit. macOS: SF
  Symbols `arrow.up.left.and.arrow.down.right` /
  `arrow.down.right.and.arrow.up.left`.

macOS chips are 48 pt minimum height (spec S16), text
buttons in the `MacQuickPrefChip` precedent — no touch
targets, no haptics.

## 3. W5 — the Tools menu (WorldScreen.kt:1959–2060)

`ThemedToolPanel` "World Tools", subtitle "Photo,
Gestures, Search, Camera & Tap Mode" (verbatim), a
`FlowRow` of chips, TopStart, top 112 dp, max 380 dp,
testTag `world_tools_drawer`. macOS: `LazyVGrid`
adaptive columns (the macOS `FlowRow`), same title /
subtitle / geometry / identifier.

| Entry | Trunk behaviour | macOS mount (D-C347-11) |
|---|---|---|
| Photo (`world_phototools_chip`) | Opens PHOTOTOOLS | UNMOUNTED — no photo-tools drawer view on macOS yet (`PhotoToolsSettings` is the settings model only). Shown, disabled. |
| Gestures (`world_gestures_chip`) | Opens GESTURES | UNMOUNTED — no gestures sheet view yet (the gestures model exists in DockedSessionWindow, D-O2-11). Shown, disabled. |
| Search (`world_area_search_chip`) | Opens AREA_SEARCH | MOUNTED — `AreaSearchView` exists. |
| Camera (`world_camera_mode_chip`) | `"Camera: <mode>"`, cycles the rig mode; active when mode != ORBIT | MOUNTED as a control — cycles `MacCameraMode` in the model; the live drive waits on the future world camera rig. Labels are the plain mode names ("Third Person" / "Mouselook" / "Flycam" / "Orbit"): base `CameraMode` carries no label (`core/scene/Camera.kt:69`) and the trunk's label strings are an Android-side spelling, so they are not claimed as the trunk's strings. |
| Quick-Touch (`world_quick_touch_chip`) | `"Quick-Touch"` / `"Sheet Tap"` toggle via `host.setQuickTouchEnabled` | UNMOUNTED — no `setQuickTouchEnabled` verb in base `ViewerSession` (read this cycle). Shown with its state, disabled (the D344-6 precedent). |
| RLVa (`world_rlva_badge`) | Only when `rlvaEnabled`; `"RLVa (n)"` with restrictions | UNMOUNTED + HIDDEN — no RLVa restrictions source on macOS (only the Director RLVa gate hook). Hidden until one lands. |
| Inspect 3D | Only when `developerMode && !diagnosticPickMode`; captures scene diagnostics, opens DIAGNOSTICS | UNMOUNTED + HIDDEN — no `developerMode` flag exists on macOS (0 hits this cycle). Hidden until one lands. |

## 4. W6 — Movement pad (WorldScreen.kt:1292–1382)

BottomStart Box, padding 12 dp (16 → 12 in this
rework), dimmed to 0.45 alpha while hardware input is
active (keyboard / gamepad held).

- **JOYSTICK** mounts `VirtualTouchJoystick` (136 dp,
  testTag `world_touch_joystick`). macOS:
  `MacVirtualJoystickView` (cycle 338, pointer-drag,
  136 pt), fed through `MacWorldMovementPadModel`.
- **DPAD** mounts the column (testTag `world_dpad`):
  Forward on top, Turn Left / Turn Right flanking a
  48 pt spacer, Back at the bottom, 4 pt spacing, 48 pt
  buttons. Taps step 350 ms (`MacWorldStepInput.nudgeMs`);
  turn taps also orbit the camera 0.28 rad
  (`MacWorldStepInput.turnStepRad`). The world view
  applies both through the cycle-346 dispatch adapter
  (`padPressBegan` / `padTapShouldSuppress` / `applyPulse`);
  held state feeds `MacMovementSources`. macOS press
  tracking is a simultaneous zero-distance drag gesture
  on the button (SwiftUI `Button` exposes no
  press-down) — D-C347-6.
- **Corner toggle** (`world_movement_style_toggle`,
  TopEnd of the pad Box): swaps styles, resetting
  joystick state to NEUTRAL FIRST (`:1351`,
  `touchJoystickState = TouchJoystickState.NEUTRAL`
  before `host.setMovementControlStyle(next)`). Icons:
  JOYSTICK shows ControlCamera ("Switch to D-Pad"),
  DPAD shows Gamepad ("Switch to Touch Joystick"), 18 pt.
  macOS: SF Symbols `camera` / `gamecontroller`
  (no ControlCamera symbol exists; `camera` is the
  closest macOS spelling, documented here, not claimed
  as the trunk's icon).
- **§10.5 stale-stick fix (D-C347-5, REQUIRED):** the
  trunk resets only on the corner toggle — the
  QuickPrefs path (`QuickPrefsDrawer.kt:125` via
  `host.setMovementControlStyle`) does NOT reset, so a
  style flip from JOYSTICK to DPAD via QuickPrefs while
  a stick touch is active leaves the stale stick driving
  `touchFwd` / `touchTurn` until the next joystick touch.
  macOS resets on EVERY style change:
  `MacWorldMovementPadModel` observes the cycle-338
  `MacMovementControlStore` (Combine) and resets the
  joystick state to `.neutral` whenever the style
  actually changes, whatever path changed it; the corner
  toggle also resets before persisting (the trunk's
  order).

## 5. W7 — Bottom-end cluster (WorldScreen.kt:1385–1740)

BottomEnd column, 6 pt spacing:

- **HUD scale row** — only while a HUD is displayed
  (`displayedHud != null`): scale down (−0.15), scale up
  (+0.15), reset layout (`world_hud_scale_down` /
  `world_hud_scale_up` / `world_hud_reset_layout`).
  macOS: `HudSessionAdapter.displayedRootLocalId != nil`
  is the displayed test; `setZoom(_:)` + `userScale`
  are the scale surface (the world view computes the
  new scale).
- **Up/Down** (`world_fly_up` / `world_fly_down`) — only
  while flying; `pulseVerticalStep(±1)`. The world view
  applies them through the dispatch adapter.
- **Cam toggle** (`world_cam_controls_toggle`): selected
  while expanded OR |hover| > 0.004; closing Cam hides
  the hover popover — verbatim (`:1649–1652`,
  `if (!next) showHoverPopover = false`).
- **Fly chip** (`world_fly_chip`): toggles `fly`;
  turning fly off cancels the vertical step job
  (`upStepJob?.cancel(); stepUp = 0`). Flight itself is
  owned by the QuickPrefs Flight Mode toggle (D344-6);
  the cluster only reads the state.
- **HUD button** (`world_hud_button`) — only while HUDs
  are worn (`wornHuds.isNotEmpty()`): one HUD toggles
  display, several open the picker menu. macOS:
  `HudSessionAdapter` candidates + `select(_:)` are the
  surface; the view takes a count + a tap callback and
  the world view branches.
- **Expanded area** (`AnimatedVisibility`, only while
  `camExpanded`): hover chip + zoom out / zoom in
  (±1.4 m, `MacWorldStepInput.zoomStepMeters`). Hover
  chip label `"Hover"` plain, or `"Hover +0.10 m"`
  while set (`%+.2f m` — the macOS
  `MacQuickPrefsStore.formatHoverHeight` spelling, with
  a space; the trunk's is `"Hover +0.10m"`, no space —
  the macOS helper's spelling wins for consistency with
  the QuickPrefs drawer). Selected while the popover is
  open OR |hover| is set. Zoom calls the camera rig
  (`zoom(+1.4)` out, `zoom(-1.4)` in); macOS has no
  world camera rig yet, so the view reports a signed
  delta and the future rig applies it.
- **Hover popover** (`world_hover_popover`, 240–300 pt):
  title + slider −0.5..0.5 with the < 0.015 snap
  (`MacQuickPrefsStore.snapSliderHoverHeight`), ±0.01
  steppers, close button. Values flow to the QuickPrefs
  adapter's `setHoverHeight` (grid sync staged, B344-2).

## 6. W8 — Drawer mounts (WorldScreen.kt:1802–1827, :1959)

One drawer at a time (the trunk's single `activeTool`).
TopStart, top 112 pt, side inset 10 pt, max 420 pt
(QuickPrefs / AO) or 380 pt (Tools).

| Drawer | Mounted content (macOS) |
|---|---|
| QUICK_PREFS | `MacQuickPrefsView` (cycle 344) — NOT re-landed here |
| AO | `MacClientAoSettingsView` (cycle 339, D-D261-3: the Settings pane IS the macOS AO surface — no floatPanel / drag / minimise) — NOT re-landed here |
| TOOLS_MENU | `MacWorldToolsMenuView` (this cycle) |

## 7. W9 — Chat-bar focus (WorldScreen.kt:2078–2086)

`WorldChatBar(onMessageSent = {
requestViewportFocus(clearComposeFocus = false) })`.
macOS: `MacDockedLocalChatView` gains `onMessageSent:
(() -> Void)? = nil` (defaulted — the one call site in
`SessionView.swift:559` is untouched); on a send the
adapter made (`.sent` / `.consumedAsCommand` — the
same cases that clear the draft), the view clears the
composer's focus (`NSApp.keyWindow?.makeFirstResponder
(nil)`) and calls `onMessageSent`. The future world
view wires the callback to
`MacWorldViewportFocusRequester.requestViewportFocus(
worldView:clearTextFocus: false, gates:)` (cycle 346,
W3). A refusal (`.refused`) keeps the text AND the
focus — the D126-O2-8 rule, extended to focus
(`MacWorldChatBarSend.handsOffFocus`, pure, vector-
tested). The 4-new-packs `WorldChatBar` geometry is NOT
part of this — only `onMessageSent` + the focus-clear.

## 8. Decisions (D-C347-*)

- D-C347-1 Mount: pure models + standalone views against
  the future world view (no viewport exists); the
  cycle-338/346 precedent. Nothing is wired to a live
  view or session.
- D-C347-2 One drawer at a time; the Voice mixer is a
  flag (`voiceMixerOpen`), not a drawer kind — on
  Android it is its own sheet (`VOICE_MIXER`); on macOS
  the voice controls live in `VoiceModerationView`.
- D-C347-3 AO chip label gated on `aoRuntime.enabled`
  (source correction — see §2).
- D-C347-4 Tools chip active = the trunk's
  `secondaryToolActive` disjunction, verbatim.
- D-C347-5 Style reset on EVERY style change (§10.5
  stale-stick fix) — see §4.
- D-C347-6 DPad press tracking via a simultaneous
  zero-distance drag gesture; the W4 hold gate stays in
  the cycle-346 adapter.
- D-C347-7 Cam/Hover: closing Cam hides the hover
  popover; Fly chip + Up/Down only while flying; the
  cluster reads flight state, it does not own it.
- D-C347-8 HUD scale only while a HUD is displayed; HUD
  button only while HUDs are worn.
- D-C347-9 AO / QuickPrefs mounts specify against the
  already-landed macOS pieces; no drawer views are
  re-landed this cycle.
- D-C347-10 Chat-bar focus: clear + `onMessageSent`
  only on a made send, never on a refusal.
- D-C347-11 Unmounted tools entries are specified and
  recorded, never faked (§3).
- D-C347-12 Stand wires to the existing
  `GameControlSessionAdapter.standUp()` (base `standUp()`
  exists); Beacon is specified with a callback and hidden
  until a beacon source lands.

## 9. The forward/back question — does W5–W9 touch Joe's bug?

**No.** Nothing in W5–W9 changes forward/back behaviour
on macOS, and nothing in it could: there is no live
forward/back path on macOS today (no viewport, no
dispatch loop, no prior `setMovement` call site), and
this leg adds none. The W6 pad and the W7 Up/Down are
controls whose taps feed the cycle-346 dispatch adapter
— which itself sends through the 6-arg base
`setMovement` (AT_POS/AT_NEG) — but with no world view
driving the adapter's `tick`, no dispatch happens and no
AgentUpdate is sent. When the world view lands,
forward/back will MOVE (the cycle-346 answer stands).
TURN still does not reach the sim until base B346-1
lands; a turn tap orbits the camera locally only.

## 10. Verification done / not done

Done this leg:
- Android source re-verified from the `d7557524` blob
  (`/tmp/c346-WorldScreen.kt`): cockpit row :1122–1226,
  pad :1292–1382, cluster :1385–1740, drawers
  :1802–1827 + :1959–2060, chat bar :2078–2086. The
  brief's AO-label wording was corrected from the
  source (§2).
- Base read (read-only grep, base-seed untouched):
  `standUp()` at `ViewerSession.kt:6058`;
  `setQuickTouchEnabled` absent; `setLocalHoverHeight`
  absent (B344-2, already known); base `CameraMode`
  carries no label (`core/scene/Camera.kt:69`).
- Independent Python re-implementation (stdin, no
  per-cycle file) — **85/85 PASS**: drawer state (7),
  mount geometry (3), AO label/active (7), Tools active
  (6), tool visibility (5), tool labels (6), cluster
  rules (14), pad reset (3), joystick spot-checks (3),
  chat hand-off (3), Swift static bridge (18).
- `vectors.py` `swift_balance` on the new Swift file
  and the edited chat view: `([], 0)` — balanced.
- pbxproj referential validation: new IDs `...15E`
  present in all four places (5 occurrences — the
  build-file def line carries the id twice); buildfile
  defs 252, fileRef defs 257; no buildfile references
  a missing fileRef; no sources entry references a
  missing buildfile; the `...12E` collision untouched
  (10 occurrences, unchanged). The diff is exactly 4
  added lines.
- Disk 55 GB free at start — AT the floor; no
  downloads, source-only work. Minimal exec env used.
  No localhost server opened by this leg. Base-seed
  untouched (U-67 in flight). No WORK-QUEUE claim. No
  iOS code. Shared Apple STATE.md NOT edited (per
  brief).

Not done / could not verify:
- No Xcode compile — Apple proof pending. First-Xcode-
  build items stay open: `MacWorldMovementPadModel`'s
  Combine sink on a `@MainActor` store; the
  `simultaneousGesture` + `Button` press tracking;
  `NSApp.keyWindow` in the SwiftUI chat view; `LazyVGrid`
  adaptive columns; the `MacCameraMode` extension's
  `label` vs any future base label.
- No Swift test file (no test target exists —
  established precedent).
- No live-socket tests. OpenSim not probed (no new grid
  call — the pad/cluster callbacks only fire from a
  future world view, and the chat-bar focus clear is
  local AppKit state).
- The world viewport itself (the mount point) — still
  missing on macOS and iOS alike. B346-1–B346-4 — base
  follow-ups. The 4-new-packs NavChrome geometry —
  queued piece. The 9 untracked `docs/MIRROR-CYCLE-*.md`
  strays — left alone.

## 11. Pending / not claimed

- W5–W9 follow-ups: the world viewport (mount point);
  the XR recenter call (no macOS source); the beacon
  source (no macOS source); the photo-tools drawer view;
  the gestures sheet view; the RLVa restrictions source;
  the developer-mode flag; the base `setQuickTouchEnabled`
  verb; the world camera rig (zoom / mode-cycle live
  drive); the voice-mixer sheet host.
- B346-1–B346-4 — base follow-ups (U-67 queue).
- First Xcode build (see §10).
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.

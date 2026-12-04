# Gamepad controller mapping visualizer — macOS shell side (mirror cycle 123)

Mirror target: **gamepad controller mapping visualizer (Android
`738b1860`, committed 2026-12-03T22:28:16Z = 16:28:16 CST,
parent `c3c5a6e0`, tree `8755f001`; CI #55 + Publish #76 both
success, v2.0.0.76 LIVE)** — the newest unmirrored trunk landing
(it slipped through cycles 116–122). The trunk adds a visual
controller-mapping diagram UI + helper methods to improve
gamepad input visualization and configuration: `InputConfig`
gamepad bindings with the SL_STANDARD preset, rebind via
`withGamepadButtonMapped`, preset matching, preset + left-stick
mode serialization round-trip, and a Canvas-drawn gamepad
diagram with clickable buttons, preset chips, a rebind dialog,
and restore — wired into the Controls settings screen and the
More screens HUD summary.

## What landed (macOS shell side)

- `Linkpoint/GamepadMapping.swift` — the mapping model: the
  physical-button identity (GameController element keys),
  the 24 world actions, the two presets (SL_STANDARD +
  SL_CAMERA_ORBIT), the bindings table with rebind/unbind
  semantics, the serialization round-trip, the live-state
  shape, and the per-account store.
- `Linkpoint/GamepadMappingView.swift` — the Settings window's
  CONTROLLER MAPPING pane: preset picker, left-stick mode
  picker, the interactive controller diagram (shoulder row,
  D-pad cluster, face diamond, center cluster, stick cards),
  the rebind sheet, and reset.
- `LinkpointApp.swift` — the app-level gamepad-mapping store,
  its account following the login, and the Controller Mapping
  pane in the Settings window.
- `Linkpoint.xcodeproj/project.pbxproj` — the two new Swift
  files in the group and the Sources phase (ids `...125` /
  `...126`, the next pair after LayoutModel `...124`).
- `README.md` — the cycle-123 entry.
- `docs/MIRROR-CYCLE-123.md` — the cycle record.

## The Android surface this shell mirrors (remote 738b1860, read-only)

Refs in
`hidden_files/c123-macos/` (blobs verified against the API;
the local Android tree is stale — it predates `738b1860` —
so nothing here was read from it, F123-6).

| Android file (738b1860) | Blob | macOS mirror |
|---|---|---|
| `WorldInput.kt` (gamepad surface, lines 124–480) | `48fe2588…` | `GamepadMapping.swift` (model) |
| `ControllerMappingDiagram.kt` (NEW +1063) | `b0228464…` | `GamepadMappingView.swift` (diagram + rebind sheet) |
| `ControlsSettingsScreen.kt` (+246/−149) | `12ebb970…` | `MacGamepadMappingView` wiring in `LinkpointApp.swift` (pane + store) |
| `MoreScreens.kt` (+32/−4) | `87cbdc50…` | NOT mirrored — see F123-4 |
| `GamepadVisualMappingTest.kt` (NEW +120) | `a6b0b5eb…` | Vectors V123-1..V123-6 below (Python mirrors) |

Android surface pins (file:line at `738b1860`):

| Android symbol | Pin | macOS symbol |
|---|---|---|
| `GamepadZone` (SHOULDERS/DPAD/FACE/CENTER/STICKS) | WorldInput.kt:154–158 | `MacGamepadZone` |
| `GamepadButtonSpec` | WorldInput.kt:163–169 | `MacGamepadButtonSpec` |
| `GamepadPreset` SL_STANDARD / SL_CAMERA_ORBIT | WorldInput.kt:172–224 | `MacGamepadPreset` |
| `GamepadButtonCatalog.ALL_BUTTONS` (16) | WorldInput.kt:227–247 | `MacGamepadButtonCatalog.allButtons` |
| `GamepadLiveState` | WorldInput.kt:251–260 | `MacGamepadLiveState` |
| `InputConfig.gamepadBindings` / `leftStickMode` / `gamepadEnabled` | WorldInput.kt:269–277 | `MacGamepadMapping.bindings` / `.leftStickMode` (enable stays in `MacWorldInputSettings`, D123-2) |
| `findGamepadConflict` / `actionForGamepadButton` | WorldInput.kt:284–294 | same names on `MacGamepadMapping` |
| `matchingGamepadPreset` | WorldInput.kt:296–301 | `matchingGamepadPreset()` |
| `withGamepadBinding` / `withGamepadButtonMapped` / `withGamepadPreset` | WorldInput.kt:327–355 | same names on `MacGamepadMapping` |
| `serialize` / `parse` (v2) | WorldInput.kt:357–378 / 419–478 | `serialize()` / `parse(_:)` |
| `LeftStickMode` SL_STRAFE / SL_TURN | WorldInput.kt:145–150 | `MacGamepadLeftStickMode` |
| `WorldAction` (24 actions) | WorldInput.kt:28–59 | `MacWorldAction` |
| `ControllerMappingLabels.shortActionLabel` | ControllerMappingDiagram.kt:93–120 | `MacGamepadMappingLabels.shortActionLabel` (+ `leftStickSummary` / `rightStickSummary`) |
| `VisualGameControllerPanel` | ControllerMappingDiagram.kt:142–421 | `MacGamepadMappingView` |
| `PadNodeButton` / `DpadCluster` / `FaceDiamondCluster` / `CenterMenuCluster` / `ShoulderButtonHotspot` / `AnalogStickCard` | ControllerMappingDiagram.kt:421–866 | `padNodeButton` / `clusterGrid` (D-pad + face) / center VStack / shoulder HStack / `stickCard` |
| `AssignGamepadButtonDialog` / `VisualGamepadButtonPickerGrid` | ControllerMappingDiagram.kt:867–1063 | `MacGamepadRebindSheet` (the two collapse into one sheet, D123-5) |

## Behaviour (the viewer rules, as the shell expresses them)

- **SL_STANDARD is the default.** A=Jump/Fly Up, B=Crouch/Fly
  Down, X=Interact, Y=Toggle Fly; R1=Mouselook, L2=Zoom Out,
  R2=Zoom In, R3=Reset Camera; D-pad Up/Down/Left/Right =
  Move Forward / Move Backward / Turn Left / Turn Right;
  L1=Voice Mic, L3=Always Run, Start=Quick Menu,
  Select=Hide HUD (V123-1).
- **SL_CAMERA_ORBIT is the flycam preset.** Same face/shoulder
  buttons except L1=Sit/Stand; the D-pad orbits the camera
  (ORBIT_UP/DOWN/LEFT/RIGHT) instead of moving; left stick is
  SL_TURN (Move & Turn) instead of SL_STRAFE (V123-3).
- **Rebind clears the previous owner.** Binding a button to an
  action unbinds whatever action held that button; binding a
  button to nil unbinds it; a mapping that matches no preset
  is Custom (V123-2).
- **Preset + left-stick mode round-trip.** Applying
  SL_CAMERA_ORBIT then serializing and parsing returns the
  same preset, the same left-stick mode, and the same
  bindings (V123-3).
- **The catalog covers all 16 physical controls**, each with
  a glyph, a full name, and a Second Life hint; every one of
  the 24 actions has a short label, and nil labels "Unbound"
  (V123-4).
- **Live telemetry never fabricates a controller.** The live
  state starts empty and stays empty until the GCController
  binding lands; the diagram reads it, nothing fills it in
  (V123-5, O123-2).
- **Accessible controls, no hard-coded colours.** The diagram
  is native Buttons with semantic colours only — the macOS
  analogue of the trunk test's no-raw-widgets / no-`Color(0x`
  rule (V123-6).

## Crosswalk: Android code ↔ macOS element ↔ core canonical button

The Android KeyEvent codes below were verified against the
android-36 `android.jar`
(`javap -constants android.view.KeyEvent`, F123-1). They are
crosswalk tokens for vector-checking only — no Swift code
here holds one (D123-1). The core canonical column is the
U-55 `MacGameControlButton` (D123-4; triggers have none —
they are core axes).

| Physical button | Android `KeyEvent` | Code | macOS element key | Core canonical |
|---|---|---|---|---|
| Left Trigger (L2 / LT) | `KEYCODE_BUTTON_L2` | 104 | `leftTrigger` | — (axis) |
| Left Bumper (L1 / LB) | `KEYCODE_BUTTON_L1` | 102 | `leftShoulder` | `leftShoulder` (9) |
| Right Bumper (R1 / RB) | `KEYCODE_BUTTON_R1` | 103 | `rightShoulder` | `rightShoulder` (10) |
| Right Trigger (R2 / RT) | `KEYCODE_BUTTON_R2` | 105 | `rightTrigger` | — (axis) |
| D-Pad Up | `KEYCODE_DPAD_UP` | 19 | `dpadUp` | `dpadUp` (11) |
| D-Pad Down | `KEYCODE_DPAD_DOWN` | 20 | `dpadDown` | `dpadDown` (12) |
| D-Pad Left | `KEYCODE_DPAD_LEFT` | 21 | `dpadLeft` | `dpadLeft` (13) |
| D-Pad Right | `KEYCODE_DPAD_RIGHT` | 22 | `dpadRight` | `dpadRight` (14) |
| Y / Triangle | `KEYCODE_BUTTON_Y` | 100 | `buttonY` | `north` (3) |
| X / Square | `KEYCODE_BUTTON_X` | 99 | `buttonX` | `west` (2) |
| B / Circle | `KEYCODE_BUTTON_B` | 97 | `buttonB` | `east` (1) |
| A / Cross | `KEYCODE_BUTTON_A` | 96 | `buttonA` | `south` (0) |
| Select / View | `KEYCODE_BUTTON_SELECT` | 109 | `buttonOptions` | `select` (4) |
| Start / Menu | `KEYCODE_BUTTON_START` | 108 | `buttonMenu` | `start` (6) |
| Left Stick Click (L3) | `KEYCODE_BUTTON_THUMBL` | 106 | `leftThumbstickButton` | `leftStick` (7) |
| Right Stick Click (R3) | `KEYCODE_BUTTON_THUMBR` | 107 | `rightThumbstickButton` | `rightStick` (8) |

## macOS parameters (translation, never an iOS copy)

- Input identity is the GameController framework
  (`GCExtendedGamepad` element keys) — no Android codes, no
  IOKit HID backend, no entitlement (GCController is a
  framework call, not a sandbox capability — the U-55
  precedent). The iOS leg's Swift code was not copied; this
  model and view were written in macOS parameters from the
  Android source.
- The UI is the menu-bar Settings window's CONTROLLER MAPPING
  pane (⌘,) — keyboard-first (Tab order, Return submits,
  Escape dismisses), mouse optional. No touch gestures, no
  safe-area handling, no single-window constraint.
- Settings persist per account under
  `~/Library/Application Support/Linkpoint/GamepadMapping/<account>/`
  (the GameControl / WorldInput precedent), with the account
  segment sanitized by the shared sanitizer.
- The mapping store is per-ACCOUNT, not per-window (one
  mapping shared by every world-view window of that session
  — the macOS multi-window rule; the adapter is per-session
  like the U-55 adapter).
- The file format is the shell's own key=value text (the
  GameControlSettings precedent), in the Android v2 shape:
  `# linkpoint-gamepad-mapping v1`,
  `leftStickMode=SL_STRAFE`, then one
  `g.<ACTION>=<element>` line per action (empty = unbound).
  Parse is tolerant: blank lines, `#` comments and unknown
  keys are ignored; a missing or unparseable value fails
  safe to its default.

## Decisions

- **D123-1 — Element keys, never Android codes.** A physical
  button is identified by its GameController element key.
  The Android KeyEvent codes live only in the crosswalk
  table above and in `MacGamepadButton.androidKeyCode`
  (a vector-checking property, never used for input).
- **D123-2 — No tuning in this model.** Deadzone, sensitivity,
  turn speed, inversion, and the enable flag already live
  in `MacWorldInputSettings` (cycle 78); this model owns
  the bindings table + left-stick mode only. The
  right-stick role line reads the invert flags from the
  Controls pane's store via view parameters.
- **D123-3 — Unbound is key absence.** Swift-native (the
  trunk's 0). The file still lists all 24 actions with an
  empty value for unbound ones, so the file shape matches
  the trunk's line-for-line.
- **D123-4 — Triggers are buttons here, axes in the core.**
  The visualizer's LT/RT are buttons; the U-55 core models
  triggers as axes. `coreButton` is nil for them and the
  follow-up binding feeds them as axes, never as canonical
  buttons.
- **D123-5 — Native Buttons, not Canvas.** The trunk's diagram
  is Canvas-drawn with a separate picker grid for access;
  macOS renders the diagram as Buttons, so the diagram IS
  the picker — every node is focusable, VoiceOver-readable,
  and rebindable in place. The rebind dialog + picker grid
  collapse into one sheet.
- **D123-6 — Per-account store, same precedent.** The
  GameControl / WorldInput Application Support layout, the
  shared account sanitizer, the tolerant key=value parse.

## Vectors (mirroring `GamepadVisualMappingTest.kt`)

- **V123-1** — SL_STANDARD defaults match (A/B/X/Y, R1/L2/R2/R3,
  D-pad) + `matchingGamepadPreset()` returns SL_STANDARD.
- **V123-2** — Rebind reassigns and unbinds cleanly: Pad Y →
  Jump clears Toggle Fly, the result matches no preset;
  unbinding Pad Y leaves Jump unbound.
- **V123-3** — Presets + left-stick mode round-trip through
  serialization: SL_CAMERA_ORBIT survives
  `serialize` → `parse` with SL_TURN, D-pad orbit bindings,
  and L1 Sit/Stand intact.
- **V123-4** — The catalog covers all 16 physical controls
  (distinct elements, non-blank glyph / full name / hint,
  resolvable by element); every action has a non-blank short
  label; nil labels "Unbound".
- **V123-5** — Live telemetry shape: the live state starts
  empty (`pressedButtons` empty, `lastButton` nil); the view
  shows the no-controller line while it is empty and never
  claims a press it did not observe.
- **V123-6** — The diagram uses accessible native controls
  and no hard-coded colours: no `Color(0x` / hex literal in
  the view, every node button carries an accessibility label
  + hint and a 48 pt minimum height.

## Findings

- **F123-1** — The 16 Android KeyEvent codes were verified
  against android-36 `android.jar` (see the crosswalk
  table); the trunk test uses symbolic names only, so the
  numbers were confirmed independently rather than assumed.
- **F123-2** — Triggers are buttons in the visualizer but axes
  in the core U-55 model (D123-4). The follow-up binding
  must feed LT/RT as axes; treating them as canonical
  buttons would diverge from the core.
- **F123-3** — The trunk's diagram is Canvas-drawn and needs a
  separate picker grid for access (D123-5). The macOS
  diagram needs no separate grid — the nodes are Buttons.
- **F123-4** — `MoreScreens.kt`'s HUD summary line
  ("Controller: L-Stick Move · R-Stick Camera · Jump … ·
  Fly …") is NOT mirrored this cycle: macOS has no HUD
  summary surface for the controller yet, and the same
  information (preset name, stick modes, Jump/Fly buttons)
  is visible in the pane's preset + diagram + role lines.
  A HUD line is a follow-up if the session HUD wants it
  (O123-3).
- **F123-5** — The trunk's capture-target rebind (press a
  physical button to bind it, `ControlsSettingsScreen.kt`
  capture flow) is NOT mirrored: macOS rebind is
  pick-from-list, keyboard-first. Physical-button capture
  waits on the GCController binding (O123-2).
- **F123-6** — The local Android tree is stale (predates
  `738b1860`). All five trunk files were read from the API
  at `738b1860` and their blobs verified; nothing was read
  from the local tree.

## Gate leg (local OpenSim)

The grid offers no gamepad surface — the mapping configures
locally and persists per account; the live leg (a real
controller driving the avatar against a grid) waits on the
GCController binding + a live `ViewerSession.connect` +
a controller in hand (O123-2, O123-4). The OpenSim probe
(HTTP 404 = grid listening) is the liveness check for this
leg; the mapping itself needs no grid.

## Must-not-copy list

- Do NOT hard-code Android KeyEvent codes as button
  identities — the element key is the identity (D123-1).
- Do NOT re-implement the U-55 engine, calibration, or
  run hysteresis in Swift — shared behaviour travels via
  linkpoint-base; the follow-up binding feeds the core
  normalised axes + pressed buttons and reads back the
  result.
- Do NOT copy the iOS leg's Swift code — iOS and macOS have
  different parameters; this model + pane were written in
  macOS parameters from the Android source.
- Do NOT claim a live controller, a pressed button, or a
  connected gamepad the binding did not observe — the live
  state starts empty and the pane says so.
- Do NOT invent a camera model from the orbit bindings —
  the orbit actions are bindings, not a camera; the camera
  owns their application (U-61).
- Do NOT duplicate the tuning (deadzone / sensitivity /
  invert / enable) into this model — it lives in
  `MacWorldInputSettings` (D123-2).

## Open items

- **O123-1 — FIRST XCODE BUILD**: the module name, the
  export shapes, and the first build that compiles
  `GamepadMapping.swift` + `GamepadMappingView.swift` +
  the `LinkpointApp` wiring — Apple proof pending.
- **O123-2 — GCCONTROLLER LIVE BINDING**: the adapter that
  polls the Extended Gamepad profile, fills
  `MacGamepadLiveState`, applies the mapping to the
  session (via the U-55 adapter's feed), and enables
  physical-button capture rebind (F123-5). Until then the
  diagram configures the mapping and the live highlights
  stay empty.
- **O123-3 — HUD SUMMARY LINE**: the `MoreScreens.kt`
  controller summary ("L-Stick Move · R-Stick Camera ·
  Jump … · Fly …") has no macOS HUD surface yet (F123-4).
- **O123-4 — LIVE LEG**: a real controller driving the
  avatar against a grid, with the mapping applied — waits
  on O123-2 + a live session + a controller in hand.
- **O123-5 — ADAPTER APPLY PATH**: the session cycle's
  `applySettings`-style push for the mapping once the
  binding exists (the LOD precedent).

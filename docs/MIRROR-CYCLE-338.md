# Mirror cycle 338 — movement preferences + VirtualTouchJoystick (macOS)

First bounded piece of the rest of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", parent `cea65f1a`; remote Android main now
`d7557524`, a docs-only README commit for release
v2.0.0.106 "Linkpoint 2.0.4", LIVE). Cycle 337 already
mirrored its theme data (remote mac `b6b3b394` record);
this cycle takes the movement half only. The rest of
`a60b1d1c` (AO/presence, ChatLogStore, SavedAccountProfiles
list codec, shopping tools, QuickPrefsDrawer, login
changes, WorldScreen rework, core ViewerSession changes)
is NOT mirrored here — queued follow-ups for cycles 339+.

## Android source (verified this cycle, not trusted from the brief)

- `ui/VirtualTouchJoystick.kt`, blob
  `f45ae911eefe2d04585cabe246416c07bdd3d1e0` (267 lines,
  10,999 B) — re-fetched via the gh.py blob API and read
  in full. Resolver + composable verified verbatim
  against the scope doc.
- `data/SavedAccountProfiles.kt`, blob
  `9863ad16512274e03961f18595b362a083b2f5ca` — enums
  lines 5-28 (MovementControlStyle DPAD/JOYSTICK,
  JoystickHorizontalMode TURN/STRAFE, `fromKey`
  case-insensitive + trim, null/unknown → default).
- `data/Prefs.kt`, blob
  `10a46f9e9f8f4fd48556c54624927d67a1461fd9` — keys
  `movement_control_style` /
  `joystick_horizontal_mode`, stored as the enum name.
- Scope: Apple goal
  `hidden_files/test-vectors/cycle338-joystick-scope.md`
  (Apple session 895 survey). No parity spec existed
  from the Android leg when this leg started — worked
  from the scope doc + the Android code directly.

## What landed

- `Linkpoint/MacVirtualJoystick.swift` (new): the two
  preference enums (labels verbatim, `fromKey`
  case-insensitive, defaults DPAD / TURN); the pure
  framework-free resolver `MacVirtualJoystickMath.resolve`
  (deadzone 0.18, run threshold 0.82, TURN/STRAFE
  semantics verbatim, knob travel radius diameter *
  0.34); `MacJoystickState` + `.neutral`; the six-axis
  feed mapping `MacJoystickFeed.axes` into the core's
  game-control channel; the discrete-action fallback
  `MacJoystickFeed.discreteActions`; the pointer-drag
  SwiftUI control `MacVirtualJoystickView` (136 pt,
  test identifier `world_touch_joystick`, Canvas
  drawing mirroring the trunk: base ring, 0.82x run
  ring, crosshair ticks, 0.40x knob).
- `Linkpoint/MacMovementControlSettings.swift` (new):
  `MacMovementControlStore` (UserDefaults, per account)
  + the Settings-window MOVEMENT pane
  `MacMovementControlSettingsView` (style picker,
  horizontal-mode picker, live joystick preview with
  a resolved-state read-out, reset button).
- `Linkpoint/LinkpointApp.swift`: app-level
  `movementControlStore`, login follow
  (`setAccount` on the login change), and the
  "Movement" Settings tab after "Controls".
- `Linkpoint.xcodeproj/project.pbxproj`: both new
  files (IDs `...14B` / `...14C`, next after the
  `...14A` max): PBXBuildFile + PBXFileReference +
  group children + Sources phase.
- This record (`docs/MIRROR-CYCLE-338.md`).

## macOS decisions (D-JOY-*)

- D-JOY-1: resolver numbers verbatim from the trunk
  (deadzone 0.18, run threshold 0.82, normX =
  cx/maxRadius, normY = -cy/maxRadius with up =
  positive forward, mag < deadzone → NEUTRAL with
  active = true, TURN shapes turnRate as
  ((|normX|-deadzone)/(1-deadzone)) with positive =
  left (CCW), STRAFE strafeDir +1 left / -1 right,
  runDetent = mag >= 0.82 && (forwardDir != 0 ||
  strafeDir != 0)).
- D-JOY-2: the control is pointer-drag driven
  (DragGesture — a mouse drag on macOS, not a touch);
  down begins, drag resolves, release / disappear
  emits NEUTRAL. No haptics on macOS (the trunk's
  MOVEMENT_PRESS / SELECTION_TICK have no AppKit
  equivalent for a mouse drag) — the run-detent ring
  change is the only feedback. Keyboard-driven
  movement (WASD / arrows via
  `MacWorldInputFocusController`) is the
  desktop-native counterpart and already exists.
- D-JOY-3: the resolved state feeds the session
  through the core's analog channel,
  `ViewerSession.feedGameControlInput(axes:buttons:)`
  (U-55) — the SAME channel the gamepad adapter
  feeds — NOT a new wire protocol. Six SDL-convention
  axes [LEFT_X, LEFT_Y, RIGHT_X, RIGHT_Y, 0, 0];
  AVATAR mode maps STRAFE → LEFT_X, ADVANCE →
  LEFT_Y, TURN → RIGHT_X (base
  `core/input/GameControl.kt`,
  `defaultGameControlMappings`), with STRAFE /
  ADVANCE / TURN inverted (avatarInvert) and bridged
  to LEFT / AT / YAW AgentUpdate flags. Fed values:
  LEFT_X = normX in STRAFE mode (0 in TURN),
  LEFT_Y = -normY, RIGHT_X = -turnRate in TURN mode
  (0 in STRAFE). The 0.82 detent ring is visual only
  on this path: the core's RunState engages FAST_AT
  past 0.90 and releases below 0.70, so between 0.82
  and 0.90 the ring shows run while the wire still
  walks. Turn alone never engages run (the core's
  movementMagnitude is max(|STRAFE|, |ADVANCE|)),
  matching the trunk's runDetent rule.
- D-JOY-4: the discrete fallback maps the resolved
  state onto the existing `MacGameControlAction`
  labels (advanceForward/advanceBack,
  strafeLeft/strafeRight, turnLeft/turnRight,
  runDetent as the run modifier) for a caller with
  no session feed. Turn magnitude is lost there —
  only the sign survives — which is why the feed
  path is primary.
- D-JOY-5: theming uses the resolved palette tokens
  (`MacResolvedTheme`, passed in): surface / primary
  / tertiary / primaryContainer / tertiaryContainer
  / surface2 (= surfaceContainerHigh) / outline /
  outlineVariant / ink2 (= onSurfaceVariant). The
  trunk's `LocalLinkpointLayout.borderWidth` has no
  macOS equivalent — the stroke is a fixed 1 pt base
  with the trunk's 1.4x / 1.8x / 2.2x multipliers.
- D-JOY-6: no world view exists yet
  (`MacWorldSurfaceView` is referenced only in
  comments), so the joystick view renders standalone
  and the feed call site is the world-view chunk's
  job — the mapping is specified here, the wiring is
  not claimed as live.
- D-JOY-7: persistence is UserDefaults, per account:
  the trunk's keys with a `_<sanitized-account>`
  suffix, following the trunk's own per-account key
  pattern (`ao_profile_<sanitized>`). This DIVERGES
  from the trunk, which stores these two prefs
  globally — macOS keeps per-account settings (the
  Controls / GameControl file-store precedent), so
  two residents on one Mac keep separate movement
  prefs. Signed out the store holds the viewer
  defaults and writes nothing. UserDefaults in the
  App Sandbox is container-scoped, no entitlement
  needed.
- D-JOY-8: the pane is a Settings-window tab
  ("Movement", after "Controls"): two radio pickers,
  a live preview, a reset button. Keyboard-first:
  native controls with automatic Tab order; Return
  activates the focused control and Escape closes
  Settings by standard macOS behaviour — no custom
  key handling. Every row is at least 48 pt tall
  (spec S16 / trap T1).

## Analog-channel answer

YES, an analog channel exists — no new wire protocol
was invented. `ViewerSession.feedGameControlInput`
(base `ViewerSession.kt:5262`) takes the six
normalised SDL-convention axes and the core translates
them to AgentUpdate flags + GameControlData
(`GameControlEngine.feedNormalized` scales floats ×
32767; `computeActions` applies the AVATAR mapping,
the 4096 axis threshold, and the RunState 0.9/0.7
hysteresis). The joystick feeds that channel; the
keyboard path (WASD/arrows → held keys →
`MacWorldInputFocusController`) is the desktop-native
counterpart. What is NOT live: the world view does
not exist yet (O-A11Y-3), so neither the joystick
feed call nor the keyboard movement dispatch is
wired to a session — both are specified here, neither
is claimed as running.

## Verification

- Android source re-fetched via the gh.py blob API
  this cycle (blobs above) and read in full; the
  resolver transcription was checked line-for-line
  against `VirtualJoystickMath.resolve` and the
  formula spot-checked (up-full → forwardDir 1 +
  runDetent; dead-zone → NEUTRAL active; right-drag
  TURN → turnRate -1.0; left-drag STRAFE → strafeDir
  +1; diagonal → forwardDir 1 + turnRate -0.308;
  zero radius → NEUTRAL inactive).
- `swift_balance` (fixed Apple `vectors.py`, cycle-73
  stack machine) BALANCED on all three touched Swift
  files (`MacVirtualJoystick.swift`,
  `MacMovementControlSettings.swift`,
  `LinkpointApp.swift`).
- pbxproj referential validation: parens/braces
  balanced; new IDs `...14B` / `...14C` present in
  all four places (2x build-file, 3x file-ref);
  234 Sources build files, 0 missing fileRefs, 0
  duplicate definitions.
- No Xcode on this VM — Apple proof pending, as in
  prior cycles. No live-socket tests; no OpenSim leg
  needed (no session exists to drive).
- Disk: 56 GB free at cycle start — above the 55 GB
  floor. No downloads this cycle.

## Pending / not claimed

- World-view hosting of `MacVirtualJoystickView` and
  the `feedGameControlInput` call site (D-JOY-6) —
  the world-view chunk's job, with the exact axes
  mapping specified above.
- Keyboard movement dispatch itself (O-A11Y-3) —
  the focus controller exists; the world view's
  key→action resolution + AgentUpdate send does not.
- Xcode compile + on-device run — Apple proof
  pending (no Xcode on this VM).
- D307 "no touch-joystick" gap: whether this closes
  it is the plan job's pass-9 re-verification, NOT
  this cycle — not claimed here.
- D243 NOT landed — untouched, as directed.
- Base-seed untouched (U-67 in flight) — read-only
  verification of the core's feed semantics only.

## Landing

- Local commit: `6811528484c6c7eab3799c5097b0765f07aee328`
  (tree `ec5c2661138d171e3280b1ce42f29a385d25f202`)
- Remote commit: `31a91949c1a916fa196d7faf9d325b3e406f94bf`
  (tree `ec5c2661138d171e3280b1ce42f29a385d25f202` ==
  local tree; parent exactly `b6b3b394`; branch main
  now at `31a91949` — verified by fresh readback).
- Remote head before push: `b6b3b394` (tree
  `c9fd311517bd03b7ab18579937a7713391843290` == local
  parent tree — push gate satisfied, re-read fresh
  immediately before pushing).
- Record commit: remote
  `1b11208250be5d1305ee901bdd84a30cfd2fff14` (tree
  `0fa7790fd0c85e5d2a477fc371752ec5132aa622` ==
  local tree; parent exactly `31a91949`; branch main
  now at `1b112082` — verified by fresh readback).

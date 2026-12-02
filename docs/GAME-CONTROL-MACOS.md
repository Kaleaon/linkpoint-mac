# U-55 Game controller / joystick support — macOS shell side (mirror cycle 56)

Mirror target: **U-55 Game controller / joystick support (design §14)** — CORE
LANDED 2026-11-30 in linkpoint-base remote main `a87bd38f` (suite
1028; the core side is at base remote main `f251ca87`, the head
this cycle read it from). Official viewer 26.5: map buttons/sticks
to movement, camera, mouselook, mouse cursor; sensitivity, dead
zones, inversion; run/crouch/sit; scriptable Game Control events
for vehicles. The capability PINS CLEANLY from the official viewer
26.5.1 sources (`llgamecontrol.h` / `llgamecontrol.cpp`,
`message_template-26.5.msg`, `indra_constants.h`, `llappviewer.cpp`
@ cf586871). Games extension (Nov 30, 2026): haptics / controller
rumble — rumble on teleport, on IM arrival, on collision,
per-action toggles — is the feel half of this entry, a shell
adapter over the core input surface.

## What landed (macOS shell side)

- `Linkpoint/GameControl.swift` — the Swift mirror of the core
  model (`input/GameControl.kt`, base `f251ca87`): all constants,
  the modes with their wire values, the six canonical axes + 32
  canonical buttons (SDL naming), the semantic slot indices, the
  calibration rule (`MacGameControlAxisOptions.calibrate`), the
  trigger fan-out/merge, the run-hysteresis rule, the default mode
  mappings verbatim (Avatar / Mouselook / Flycam / Captive /
  Cursor), the default button slots, the one-shot misc-action bits,
  and the full 32-bit AgentControl table (ALWAYS_RUN deleted — it
  is NUDGE_AT_POS, bit 19). Every constant carries its core pin;
  where the core and this file disagree, the core wins and this
  file is the bug.
- `Linkpoint/GameControlSettings.swift` — the shell-owned
  settings: enable, default mode, sensitivity (0.5–2.0),
  per-axis dead zones (S16 units), per-axis inversion,
  send-to-server, the three per-action rumble toggles, and the sit
  target UUID — plus `MacGameControlSettingsStore`, the
  per-account file under
  `~/Library/Application Support/Linkpoint/GameControl/<account>/`
  (the TextMode/Macro Application Support precedent), in the
  shell's own `# linkpoint-game-control-settings v1` key=value
  format (there is no core file format for game control to
  mirror — the core holds its engine state in memory).
- `Linkpoint/GameControlSessionAdapter.swift` — the
  GameController-framework adapter over the live `ViewerSession`:
  60 Hz polling of the Extended Gamepad profile, normalisation to
  the core's canonical axes in SDL convention (stick up/left
  NEGATIVE, triggers one-sided [0, 1]), sensitivity scaling, feed
  through `feedGameControlInput`, mode via `setGameControlMode`,
  Cursor-mode mouse position/buttons feed, the one-shot misc
  dispatch the session does NOT consume (Toggle sit → sit/stand
  one-pulse, Toggle mouselook / flycam / mouse cursor → mode
  flips, ESC → Avatar, Toggle fly → the shell-held flag,
  Toggle speak → the published edge), sit/stand one-pulse +
  `requestSitOnObject` on the pane's Sit button, the
  GameControlEnabled gate read, and the CoreHaptics rumble engine
  (`GCDeviceHaptics`, default locality) with the three trigger
  entry points. The FIRST XCODE BUILD banner pins every export
  spelling it touches.
- `Linkpoint/GameControlSettingsView.swift` — the Settings pane
  (the fifteenth pane): enable, default-mode picker, sensitivity,
  per-axis dead-zone sliders + invert toggles, send-to-server,
  the three rumble toggles, the sit-target UUID field + Sit
  button, Sit on ground / Stand up, the live status + axis
  readout, and the default button map for the live mode.
- `LinkpointApp.swift` — the store + adapter as `@StateObject`s,
  their accounts following the login onChange, the
  `applySettings` push on login + pane change, and the Game
  Controller pane in the Settings window.
- `Linkpoint.xcodeproj/project.pbxproj` — the four new Swift
  files in the group and the Sources phase (ids `A7`/`A8`,
  `A9`/`AA`, `AB`/`AC`, `AD`/`AE`, the next pairs after
  ChatHistoryView `A5`/`A6`).
- `README.md` — the cycle-56 entry.
- `docs/MIRROR-CYCLE-56.md` — the cycle record (second commit).

## The core surface this shell wires against (base f251ca87, read-only)

| Core symbol | Base pin | Shell use |
|---|---|---|
| `GameControl.AXIS_COUNT` 6, `BUTTON_COUNT` 32, `MAX_AXIS_VALUE` 32767, `MIN_AXIS_VALUE` −32768, `AXIS_THRESHOLD` 4096, `DEFAULT_DEAD_ZONE` 2048, `MAX_DEAD_ZONE` 16384, `MAX_AXIS_OFFSET` 16384 | `GameControl.kt:64-88` | Mirrored as `MacGameControl` constants; the calibration is the core's, never re-applied here |
| `RUN_ENGAGE_FRACTION` 0.9, `RUN_RELEASE_FRACTION` 0.7 | `GameControl.kt:84-85` | `macRunStateAfter`; the live hysteresis is the core's `RunState` |
| `DEFAULT_SERVER_FRAME_RATE_HZ` 45, `MIN_SERVER_FRAME_RATE_HZ` 1, `FIRST_RESEND_PERIOD_MS` 100, `RESEND_EXPANSION_RATE` 4 | `GameControl.kt:86-91` | Mirrored for the spec; the send schedule is the core engine's |
| `GameControlMode` AVATAR 0 / MOUSELOOK 1 / FLYCAM 2 / CAPTIVE 3 / CURSOR 4 / NONE −1 | `GameControl.kt:96-104` | `MacGameControlMode` + `coreMode(_:)`; NONE is never sent |
| `numSemanticAxesForMode` 5 / 7 / 6 / 0 | `GameControl.kt:107-112` | `macNumSemanticAxes(for:)` |
| `GameControlAxis` LEFT_X 0 / LEFT_Y 1 / RIGHT_X 2 / RIGHT_Y 3 / LEFT_TRIGGER 4 / RIGHT_TRIGGER 5 | `GameControl.kt:115-123` | `MacGameControlAxis` |
| `GameControlButton` SOUTH 0 … BUTTON_31 31 | `GameControl.kt:126-159` | `MacGameControlButton` + `coreButton(_:)` |
| `GameControlSemantic` STRAFE 0 / ADVANCE 1 / TURN 2 / LOOK 3 / RISE 4; TRUCK 0 / DOLLY 1 / PAN 2 / TILT 3 / BOOM 4 / ROLL 5 / ZOOM 6; CURSOR_DX 0 / CURSOR_DY 1 / CURSOR_PX 2 / CURSOR_PY 3 / CURSOR_NX 4 / CURSOR_NY 5 | `GameControl.kt:162-185` | `MacGameControlSemantic` |
| `GameControlAxisOptions` (multiplier / deadZone / offset) + `calibrate` | `GameControl.kt:192-213` | `MacGameControlAxisOptions` + `calibrate(_:)`; pushed into `session.gameControl.axisOptions` by `applySettings` |
| `fanOutTriggerPair` / `mergeTriggers` | `GameControl.kt:220-243` | `macFanOutTriggerPair` / `macMergeTriggers` (F55.6: the semantic slot takes the strongest half, it does NOT sum them) |
| `GameControlAction` labels (verbatim strings) | `GameControl.kt:260-324` | `MacGameControlAction`; the pane displays them, never renames them |
| `defaultGameControlMappings()` (Avatar / Mouselook / Flycam / Captive / Cursor) | `GameControl.kt:330-400` | `macDefaultGameControlMappings()` (Captive reuses Avatar verbatim; Avatar invert = Strafe/Advance/Turn; Flycam invert = Truck/Dolly/Pan) |
| `defaultButtonSlots(mode)` | `GameControl.kt:409-415` | `macDefaultButtonSlots(for:)` (F55.2: the slot INDEX follows the code — SELECT→"Toggle mouse cursor", R_SHOULDER→"Orbit") |
| `GameControlMiscAction` TOGGLE_FLY 1 / TOGGLE_SIT 2 / TOGGLE_SPEAK 4 / TOGGLE_FLYCAM 8 / TOGGLE_MOUSELOOK 16 / TOGGLE_MOUSE_CURSOR 32 / ESCAPE 64 | `GameControl.kt:441-449` | `MacGameControlMiscAction`; the adapter dispatches these after each feed (the session consumes none of them) |
| `GameControlMouseButton` LEFT 1 / RIGHT 2; `GameControlFlycamMiscAction` UNROLL 1 / ESCAPE 2; `GameControlFlycamModifier` ORBIT 1 | `GameControl.kt:453-492` | `MacGameControlMouseButton` / `MacGameControlFlycamMiscAction` / `MacGameControlFlycamModifier` |
| `GameControlInputState` (axes / buttons / cursorX / cursorY / cursorRectWidth / cursorRectHeight / cursorLeftDown / cursorRightDown) | `GameControl.kt:510-545` | The shape the adapter feeds (via `feedGameControlInput` + the cursor verbs); the shell never constructs it |
| `translateKeyboard` (walk = half deflection 16383, run = full 32767) | `GameControl.kt:588-621` | The keyboard half the session feeds itself (`setMovement` → `feedKeyboard`); the shell never translates keyboard input |
| `computeServerState` / `computeActions` / `RunState` / `GameControlActions` | `GameControl.kt:659-1085` | The core's translation; the shell reads `gameControlActions.value` back (flags, run state, amplitudes, misc bits) |
| `GameControlEngine` (mode / mappings / axisOptions / sendToServer / feedCanonical / feedNormalized / feedKeyboard / setCursorPosition / setCursorButtons / nextPacket / pollSend / clear) | `GameControl.kt:1115-1260` | `session.gameControl`; the shell sets `axisOptions` + `sendToServer` and feeds through the session verbs, never drives the engine directly |
| `GameControlGate.fetch` (two-step: seed POST → SimulatorFeatures cap URL → GET → `GameControlEnabled`) | `GameControl.kt:1275-1319` | The gate lives in the core; the shell reads `session.gameControlEnabled.value` and shows it. A seed POST alone returns the URL, not the features — the one-step mistake the core's live leg caught |
| `AgentControl` (full 32-bit table; NUDGE_AT_POS 0x80000, bit 19; NO ALWAYS_RUN) | `Wire.kt:408-460` | `MacAgentControl`; run on the wire is FAST_AT only |
| `GameControlData` High 33 (send-only) + `AgentRequestSit` High 6 | `Messages.kt` / `ViewerSession.kt:5993-6010` | Sent by the core (`maybeSendGameControlData`) and by `requestSitOnObject`; the shell never packs a message |
| `ViewerSession.gameControl` | `ViewerSession.kt:458` | The adapter's engine handle |
| `ViewerSession.gameControlEnabled` | `ViewerSession.kt:461-462` | The gate flow the adapter reads every tick |
| `ViewerSession.gameControlActions` | `ViewerSession.kt:465-466` | The amplitudes + misc bits the adapter reads every tick |
| `ViewerSession.feedGameControlInput(axes:buttons:)` | `ViewerSession.kt:5182-5191` | The feed: normalised axes in [-1, 1], SDL convention, LEFTX/LEFTY/RIGHTX/RIGHTY/L_TRIG/R_TRIG order; sends an AgentUpdate immediately when connected, plus a GameControlData when one is due and the gate is open |
| `ViewerSession.setGameControlMode(mode:)` | `ViewerSession.kt:5194-5197` | The mode verb — shell-set, never auto-derived from sitting |
| `ViewerSession.setGameControlCursorPosition(pixelX:pixelY:rectWidth:rectHeight:)` | `ViewerSession.kt:5955-5958` | Cursor mode's PX/PY/NX/NY slots, fed from the key window's content rect until the world view lands (M3) |
| `ViewerSession.setGameControlCursorButtons(leftDown:rightDown:)` | `ViewerSession.kt:5961-5964` | Cursor mode's hardware mouse buttons |
| `ViewerSession.sitOnGround()` / `standUp()` | `ViewerSession.kt:5967-5985` | The one-pulse verbs: one AgentUpdate carrying SIT_ON_GROUND / STAND_UP; a lost unreliable packet means the sit did not happen — the shell retries |
| `ViewerSession.requestSitOnObject(targetId:offset:)` | `ViewerSession.kt:5988-5993` | AgentRequestSit High 6; offset defaults to (0, 0, 0) |

## Behaviour (the viewer rules, as the shell expresses them)

- **Canonical axes are S16 in SDL convention**: stick up/left is
  NEGATIVE, stick down/right is POSITIVE; triggers are one-sided
  [0, 32767]. Apple reports stick-up as +1 on the Y axes, so the
  adapter negates the Y axes before feeding; the X axes and the
  triggers pass through. The D-pad folds to the four DPAD buttons
  (a pressed direction is a pressed button — the core's D-pad
  fold-in is button-shaped).
- **Stick up = forward, end to end (F55.1)**: stick-up LEFTY has
  deflection −32767 and the default per-action invert (true for
  Strafe/Advance/Turn) flips it to +32767 → AT_POS. The adapter
  never re-inverts: the core's mapping invert applies on top of
  the device-level invert the settings expose.
- **One canonical input state feeds BOTH sides**: the local avatar
  control (AgentUpdate flags, via `computeActions`) AND the
  scripted-object wire state (GameControlData, via
  `computeServerState`) — the two never diverge (survey F295.4),
  because both translate from the same fed state. The shell feeds
  once per tick and reads back both.
- **Run is FAST_AT only**: the 0.9/0.7 stick-magnitude hysteresis
  engages run past 90% deflection and releases below 70%. There
  is no ALWAYS_RUN flag — bit 19 is NUDGE_AT_POS (F295.1). The
  adapter never maintains its own run state while attached; it
  reads `isRunning` from the core's actions.
- **Trigger pair**: the two halves are separate bindings and the
  semantic slot takes the strongest (max-wins), so LT 10000 + RT
  25000 gives RISE +25000, not +15000 (F55.6). The wire Axes block
  still carries both raw values.
- **ModeButtons follow the DEFAULT slot on remap**: a pressed
  button sets the bit for whichever action is CURRENTLY bound to
  it, looked up against the mode's DEFAULT mapping — not the bit
  matching the button's own canonical index.
- **Misc actions are edge-triggered, per physical button**: the
  core fires them on the not-pressed → pressed edge and publishes
  them on `GameControlActions.miscBits`; the session consumes
  none of them, so the shell applies them after each feed. The
  adapter adds a second edge detect (newly-set bits only) so a
  tick can never dispatch the same published value twice.
- **The mode is shell-set**: the core never auto-derives CAPTIVE
  from the avatar's parent (sitting) — the viewer derives it from
  agent state the core does not model (F55.5). The pane's picker
  sets the default mode; the misc dispatch flips the live mode
  (mouselook / flycam / cursor) without moving the default.
- **The gate is the viewer two-step**: the seed resolves the
  SimulatorFeatures cap URL, the GET of that URL reads
  `GameControlEnabled`. Fails closed — a region that never answers
  leaves the gate shut, no GameControlData is ever sent, and the
  engine's send deadline is left untouched, so the first frame
  after the feature appears sends immediately. The shell never
  fetches the gate itself: the core fetches it per region entry
  and the shell reads the flow.
- **No camera model in core**: turn/look amplitudes + flycam
  channels are EXPOSED on `GameControlActions` for shells to
  consume; the server-side turn comes from the YAW/PITCH control
  flags. The pane shows the amplitudes; the camera owns their
  application (U-61 follow-up).
- **Keyboard is co-equal**: the session feeds the keyboard flags
  into the same engine (`setMovement` → `feedKeyboard`), so a
  keyboard-only user still produces meaningful ModeAxes for
  scripts. The adapter never touches the keyboard path and never
  grabs the mouse.
- **Sit/stand is one-pulse**: `sitOnGround()` / `standUp()` send
  one AgentUpdate carrying the bit; the simulator latches the
  transition on receipt. The adapter's `isSitting` flag is
  OPTIMISTIC — the core exposes no sitting read-out — and the
  pane's Sit / Stand buttons are the correction path (O-U55-3).
- **Rumble is feel, not function**: a controller with no haptics
  (or no controller at all) is a silent no-op, never an error;
  a pattern failure is logged, never surfaced. Each trigger has
  its own toggle, and a trigger whose toggle is off never rumbles.

## macOS parameters (translation, never an iOS copy)

- Input is the GameController framework (`GCController` /
  `GCExtendedGamepad`) — no IOKit HID backend, no entitlement:
  gamepad input needs no App Sandbox entitlement (GCController is
  a framework call, not a sandbox capability). The Info.plist
  `GCSupportedGameControllers` declaration (ExtendedGamepad) is
  an open item (O-U55-8): the project generates its Info.plist,
  so the declaration rides a build setting, not a hand-edited
  plist.
- The UI is the menu-bar Settings window's GAME CONTROLLER pane
  (⌘,) — keyboard-first (Tab order, Return commits, Escape
  closes), mouse optional. No touch gestures, no safe-area
  handling, no single-window constraint. The iOS shell's
  game-control UI is a Preferences screen instead; nothing is
  copied from it.
- Settings persist per account under
  `~/Library/Application Support/Linkpoint/GameControl/<account>/`
  (the TextMode/Macro precedent), with the account segment
  sanitized (no path escape).
- The adapter is per-SESSION, not per-window (one controller
  shared by every world-view window of that session — the macOS
  multi-window rule; a second session window waits on the
  session cycle, like the other adapters).
- Cursor mode feeds the mouse position from the key window's
  content rect (flipped to upper-left origin) until the world
  view lands (M3), when the rect becomes the world view's rect.
  With no key window the feed is skipped, never zero-fed (a zero
  feed would teleport the scripted cursor to the corner).
- Rumble is the gamepad's own haptics (`GCDeviceHaptics` /
  CoreHaptics, default locality — the handles), never the Mac's
  Taptic Engine.

## Gate leg (local OpenSim)

The grid offers no `GameControlEnabled` — the local OpenSim's
SimulatorFeatures carry no such key — so the gate stays closed:
the core sends no GameControlData, and the controller drives the
local avatar only (AgentUpdate flags). The shell expresses the
same leg: the adapter reads `gameControlEnabled.value` every
tick, the pane says "this region does not offer game control;
the controller drives the local avatar only", and no feed is
ever gated off — the feed still runs, because the local side
needs no gate. The OpenSim probe (HTTP 404 = grid listening) is
the liveness check for this leg; the gate-closed state itself is
read from the session flow, never probed from the shell.

## Must-not-copy list

- Do NOT re-implement the engine, the calibration, the
  translation, the run hysteresis, or the send schedule in Swift
  — shared behaviour travels via linkpoint-base, always. The
  shell hands the core normalised axes + pressed buttons and
  reads back the RESULT.
- Do NOT calibrate the fed axes in the shell — the dead zones /
  inversion go into the core engine's `axisOptions` and the core
  calibrates; a shell-side calibration would let the fed values
  and the core's calibrated values diverge.
- Do NOT auto-derive CAPTIVE from sitting — the mode is
  shell-set; sitting is not a mode signal in the core.
- Do NOT invent a camera model — turn/look amplitudes and flycam
  channels are exposed for the camera to consume (U-61); the
  shell displays them, never integrates bodyYaw from them.
- Do NOT claim a sitting state the core does not expose — the
  adapter's `isSitting` is optimistic and labelled so; a lost
  one-pulse packet leaves it wrong until the user corrects it.
- Do NOT invent a teleport / IM / collision the adapter did not
  observe — the rumble entry points fire only when the session
  cycle wires them to a real flow; until then the toggles are
  armed and silent.
- Do NOT feed a controller with no Extended Gamepad profile as a
  half controller — a Micro Gamepad (Siri Remote) has no sticks
  to feed and is skipped with a status line.
- Do NOT copy the iOS shell's game-control UI or its input code
  — iOS and macOS have different parameters; the macOS pane,
  menu bar, Application Support layout, and multi-window adapter
  are this platform's own.
- Do NOT guess a `Uuid` for the sit target — a blank or
  unparsable UUID is an error in the pane, never a call to the
  session.

## Open items

- **O-U55-1 — FIRST XCODE BUILD**: the adapter banner pins every
  export spelling (`gameControlEnabled` / `gameControlActions`
  StateFlow `.value` reads, `GameControlActions` fields,
  `feedGameControlInput` List<Float> → [NSNumber] and
  Set<GameControlButton> bridging, `GameControlButton` /
  `GameControlMode` case spellings, `setGameControlMode`,
  `setGameControlCursorPosition` / `setGameControlCursorButtons`
  Int → Int32, `sitOnGround` / `standUp`,
  `requestSitOnObject` FloatArray? + `Uuid.parse(text:)`,
  `session.gameControl.axisOptions` /
  `GameControlAxisOptions(multiplier:deadZone:offset:)` /
  `sendToServer`). The module name itself is the first thing to
  confirm.
- **O-U55-2 — SESSION ATTACH**: `ViewerSession.connect` is the
  session cycle's work; the adapter attaches once a session
  exists. Until then the pane shows "Not connected" and the
  settings persist only.
- **O-U55-3 — SITTING READ-OUT**: the core exposes no sitting
  state, so the adapter's `isSitting` is optimistic and a lost
  one-pulse AgentUpdate leaves it wrong. A core sitting read-out
  (or a session `isSitting` flow) would let the adapter show the
  simulator's state instead of its own guess.
- **O-U55-4 — FLY VERB**: the core has no `setFlying` verb — the
  keyboard path owns the FLY flag — so the TOGGLE_FLY dispatch
  flips a shown flag instead of flying. A core verb (or a
  miscBits consumer in the session) would apply it.
- **O-U55-5 — RUMBLE WIRING**: the teleport / IM rumble entry
  points wait on the session cycle's flow observation
  (`teleportSession` / `chat`), the same landing the Teleport
  adapter records as unpinned. TOGGLE_SPEAK's push-to-talk is
  the same shape: the adapter publishes the edge; the voice
  engine (U-32) wires it.
- **O-U55-6 — COLLISION SIGNAL**: no core signal carries
  collisions, so the rumble-on-collision toggle is armed and
  silent. A core collision event (or a physics callback the
  session surfaces) would give it something to fire on.
- **O-U55-7 — PADDLE BUTTONS**: the Extended Gamepad profile has
  no paddle elements, so PADDLE1–PADDLE4 are never fed and the
  request-sit controller binding waits on a profile that exposes
  them (DualSense / Elite). The pane's Sit button is the only
  path to `requestSitOnObject` today.
- **O-U55-8 — INFOPLIST DECLARATION**: `GCSupportedGameControllers`
  (ExtendedGamepad) + `GCSupportsControllerUserInteraction` belong
  in the Info.plist; the project generates its plist, so the
  declaration rides a build setting (`INFOPLIST_KEY_…`) or a
  generated-plist addition — confirm the key spelling on the
  first Xcode build rather than guessing it here.
- **O-U55-9 — LIVE LEG**: a live controller leg against a grid
  that offers `GameControlEnabled` is unproven anywhere; the
  shell-side live leg waits on a grid with the cap, a live
  `ViewerSession.connect`, and a real controller in hand. The
  first Xcode build + that leg are the proof this chunk still
  owes.

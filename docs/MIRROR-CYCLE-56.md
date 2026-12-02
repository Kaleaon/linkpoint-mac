# Mirror cycle 56 — macOS U-55 game controller / joystick shell side (Dec 2, 2026)

Mirror target: **U-55 GAME CONTROLLER / JOYSTICK SUPPORT (design §14)** — CORE
LANDED 2026-11-30 in linkpoint-base remote main `a87bd38f` (suite
1028). Official viewer 26.5: map buttons/sticks to movement,
camera, mouselook, mouse cursor; sensitivity, dead zones,
inversion; run/crouch/sit; scriptable Game Control events for
vehicles. The capability PINS CLEANLY from the official viewer
26.5.1 sources (`llgamecontrol.h` / `llgamecontrol.cpp`,
`message_template-26.5.msg`, `indra_constants.h`,
`llappviewer.cpp` @ cf586871). Games extension (Nov 30, 2026):
haptics / controller rumble — rumble on teleport, on IM arrival,
on collision, per-action toggles — is the feel half of this entry,
a shell adapter over the core input surface. Read from remote base
main `f251ca87` via the GitHub API this cycle (the local base-seed
clone is STALE at `9ab9dd4` — read-only reference only, no
WORK-QUEUE claim, base-seed untouched; U-67 + U-52 AO overhaul in
flight there, Session 2 flag blocks base-seed ops). The U-55
landing record is the base commit itself (`input/GameControl.kt`
1319 lines + `GameControlTest.kt` 427 lines, suite 1028, live leg
green against the local OpenSim: the seed answers the
SimulatorFeatures cap URL, the GET reads the feature map — the
one-step mistake caught before landing).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`acc1e37205fe461d69bc43a05a98fb54a1f2a86b`** (local
  `1df25603d3138043f58156f9b71aa7c2f0ca8378`, tree
  `6f873d964fadf841782b2c1448f92c24799da383` == remote, parent
  `857cb530` re-read fresh immediately before pushing),
  message "Mirror cycle 56: U-55 game controller (macOS shell)".
- This record (`docs/MIRROR-CYCLE-56.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54 and 55.
- Lock: shared Apple STATE.md session lock — per the brief, the
  shared Apple STATE.md is NOT edited (an iOS subagent may be
  writing it concurrently); this file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (9 files)

- `Linkpoint/GameControl.swift` (new) — the Swift mirror of the
  core model: all constants (6 axes, 32 buttons, 32767, threshold
  4096, dead zone 2048 / max 16384, run 0.9/0.7, 45 Hz, resend
  100 ms ×4), the modes with wire values (Avatar 0 / Mouselook 1
  / Flycam 2 / Captive 3 / Cursor 4 / None −1) + semantic slot
  counts (5 / 7 / 6 / 0), the six canonical axes + 32 canonical
  buttons (SDL naming), the semantic slot indices, the
  calibration rule (`MacGameControlAxisOptions.calibrate`),
  trigger fan-out/merge (F55.6: the semantic slot takes the
  strongest half, it does NOT sum them), the run-hysteresis rule,
  the default mode mappings verbatim (Avatar invert =
  Strafe/Advance/Turn; Flycam invert = Truck/Dolly/Pan; Captive
  reuses Avatar), the default button slots (F55.2: the slot INDEX
  follows the code), the one-shot misc-action bits, and the full
  32-bit AgentControl table (ALWAYS_RUN deleted — bit 19 is
  NUDGE_AT_POS, F295.1).
- `Linkpoint/GameControlSettings.swift` (new) — the shell-owned
  settings: enable, default mode, sensitivity (0.5–2.0),
  per-axis dead zones (S16 units) + inversion, send-to-server,
  the three per-action rumble toggles, and the sit target UUID —
  plus `MacGameControlSettingsStore`, the per-account file under
  `~/Library/Application Support/Linkpoint/GameControl/<account>/`
  in the shell's own `# linkpoint-game-control-settings v1`
  key=value format (no core format exists for game control to
  mirror — the core holds its engine state in memory).
- `Linkpoint/GameControlSessionAdapter.swift` (new) — the
  GameController-framework adapter over the live `ViewerSession`:
  60 Hz polling of the Extended Gamepad profile, normalisation to
  the core's canonical axes in SDL convention (Y axes negated —
  Apple reports stick-up as +1, SDL wants it −1), sensitivity
  scaling, feed through `feedGameControlInput`, mode via
  `setGameControlMode`, Cursor-mode mouse position/buttons feed
  (key window's content rect until the world view lands, M3),
  the one-shot misc dispatch the session does NOT consume
  (Toggle sit → sit/stand one-pulse, Toggle mouselook / flycam /
  mouse cursor → mode flips, ESC → Avatar, Toggle fly → the
  shell-held flag, Toggle speak → the published edge), sit/stand
  one-pulse + `requestSitOnObject` on the pane's Sit button, the
  GameControlEnabled gate read every tick, and the CoreHaptics
  rumble engine (`GCDeviceHaptics`, default locality) with the
  three trigger entry points. FIRST XCODE BUILD banner pins every
  export spelling.
- `Linkpoint/GameControlSettingsView.swift` (new) — the Settings
  pane (the fifteenth pane): enable, default-mode picker,
  sensitivity, per-axis dead-zone sliders + invert toggles,
  send-to-server, the three rumble toggles, the sit-target UUID
  field + Sit button, Sit on ground / Stand up, the live status +
  axis readout, and the default button map for the live mode.
- `LinkpointApp.swift` — the store + adapter as `@StateObject`s,
  their accounts following the login onChange, the
  `applySettings` push on login + pane change, and the Game
  Controller pane in the Settings window.
- `Linkpoint.xcodeproj/project.pbxproj` — the four new Swift files
  in the group and the Sources phase (ids `A7`/`A8`, `A9`/`AA`,
  `AB`/`AC`, `AD`/`AE`, the next pairs after ChatHistoryView
  `A5`/`A6`).
- `docs/GAME-CONTROL-MACOS.md` (new) — the parity spec: the
  core-surface table with base pins, the viewer rules, the macOS
  parameters, the gate leg, the must-not-copy list, and the open
  items (O-U55-1 first Xcode build, O-U55-2 session attach,
  O-U55-3 sitting read-out, O-U55-4 fly verb, O-U55-5 rumble
  wiring, O-U55-6 collision signal, O-U55-7 paddle buttons,
  O-U55-8 Info.plist declaration, O-U55-9 live leg).
- `README.md` — the cycle-56 entry.
- `docs/MIRROR-CYCLE-56.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle56-macos-u55-vectors.py` (Apple goal)
— **125 passed, 0 failed** (run before the push; first run
121/125 — four harness nits fixed in-session, sources right in
all four: the Python settings-parse re-implementation was missing
the three rumble branches, the feed-call count tripped on the
banner comment, and the must-not-copy phrase was checked against
the adapter's wording instead of the doc's; second run 125/125).
T1 core-surface
pins vs remote base `f251ca87` (constants, modes, axes/buttons,
semantic slots, calibration, default mappings, AgentControl
table, gate two-step, session verbs); T2 goldens recomputed in
Python (calibration incl. offset/multiplier/clamp, fan-out/merge,
stick-up-is-forward, D-pad fold-in, mode-buttons-default-slot,
cursor normalized, flycam slots, keyboard translation, run
hysteresis, axis threshold, misc edge-trigger, packet wrap, send
schedule) + the Swift source pins for the same rules; T3 gate
wiring (adapter reads `gameControlEnabled.value` every tick, gate
fails closed in the core, shell never fetches a cap URL, pane
says the region does not offer it); T4 settings persistence
(file format round-trip, clamping, tolerant parse, per-account
dir, sanitizer, atomic write, axisOptions + sendToServer pushed
into the core engine); T5 scope (no UIKit, no re-implemented
engine/translation, no camera model, one feed path, no wire
packing in the shell, Micro Gamepad skipped); T6 rumble
(per-action toggles gate each trigger, default locality, silent
no-op without haptics, failures logged only); T7 Swift balance
with the proper mode-stack scanner over all Swift files; T8
pbxproj (ids resolve, disk == project, the four new files in
Sources + group, next id pairs); T9 spec + record + README, diff
is only this cycle's files, no iOS code, base-seed untouched; T10
OpenSim HTTP 404 = grid listening (gate-closed leg). No live leg
— no live `ViewerSession` in the shell yet; the feed, the gate
read, and the rumble triggers are live only after the session
attach. No Xcode compile here — Apple proof pending.

## What remains

- First Xcode build (O-U55-1): module name,
  `gameControlEnabled` / `gameControlActions` StateFlow `.value`
  reads, `GameControlActions` fields, `feedGameControlInput`
  List<Float> → [NSNumber] and Set<GameControlButton> bridging,
  `GameControlButton` / `GameControlMode` case spellings,
  `setGameControlMode`, `setGameControlCursorPosition` /
  `setGameControlCursorButtons` Int → Int32, `sitOnGround` /
  `standUp`, `requestSitOnObject` FloatArray? +
  `Uuid.parse(text:)`, `session.gameControl.axisOptions` /
  `GameControlAxisOptions(multiplier:deadZone:offset:)` /
  `sendToServer`.
- Session attach (O-U55-2): `ViewerSession.connect` is the
  session cycle's work; the adapter attaches once a session
  exists.
- Sitting read-out (O-U55-3): the core exposes no sitting state,
  so `isSitting` is optimistic and a lost one-pulse AgentUpdate
  leaves it wrong.
- Fly verb (O-U55-4): the core has no `setFlying` verb — the
  TOGGLE_FLY dispatch flips a shown flag instead of flying.
- Rumble wiring (O-U55-5): the teleport / IM entry points wait
  on the session cycle's flow observation; TOGGLE_SPEAK's
  push-to-talk is the voice engine's (U-32).
- Collision signal (O-U55-6): no core signal carries collisions,
  so rumble-on-collision is armed and silent.
- Paddle buttons (O-U55-7): the Extended Gamepad profile has no
  paddle elements, so the request-sit controller binding waits
  on a profile that exposes them.
- Info.plist declaration (O-U55-8): `GCSupportedGameControllers`
  (ExtendedGamepad) + `GCSupportsControllerUserInteraction` ride
  a build setting — confirm the key spelling on the first Xcode
  build rather than guessing it.
- Live leg (O-U55-9): a live controller leg against a grid that
  offers `GameControlEnabled` is unproven anywhere; the
  shell-side live leg waits on a grid with the cap, a live
  `ViewerSession.connect`, and a real controller in hand.

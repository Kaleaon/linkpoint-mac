# Mirror cycle 511 (macOS): press-hold + keyboard joystick

Android PR #372 "Add shared press-and-hold component
and keyboard joystick controls" (8 files, +1044/-72),
read exactly via PAT gh.py (GH_LIMIT=1000000,
STATUS 200); Android head 2969e570.

Semantics (diff, not PR body): shared
ThemedHoldActionButton — touch hold with finally
release, keyboard/D-pad hold (Enter, NumPadEnter,
Spacebar, DirectionCenter; repeats ignored; release
on focus loss/dispose), TalkBack/Switch onClick
fallback, Role.Button + stateDescription, >=48dp,
>=3:1 focus ring. Adopted by ContextualFireButton
(64dp, activate = bounded KEY_TAP pulse, Firing/Ready)
and voice PTT (hold = setUserPttState, activate =
toggle, Transmitting/Idle). VirtualJoystickAccessibility:
Arrows/WASD + Shift run detent, walk knob 0.65 / run
1.0, opposing keys cancel, turn-only never runs,
350ms discrete step, focus-loss neutral, TalkBack
custom actions (4 steps, mode-aware horizontal labels,
Switch to D-Pad), localized labels/states
(Neutral/Moving/Running).

Prior mac credit, untouched: MacVirtualJoystick
(cycle 338 pointer-drag resolver/feed/view — no
keyboard on the control), MacWorldInputFocus (world
WASD routing), MacFocusRing510, MacColorContrast,
MacWorldCockpit hold gate. No shared press-hold
machine and no keyboard/VoiceOver joystick operation
existed — that was the gap; nothing duplicated.

Landed: MacPressHoldJoystick511 policy + 18 pinned
vectors (pbxproj 298/299), translated to macOS
parameters: mouse is a first-class hold source;
activation keys Space/Return/keypad Enter (no D-pad
Center on a Mac keyboard); VoiceOver/Full Keyboard
Access replaces TalkBack/Switch; joystick keys are
scoped to the focused joystick in the key window
(world-focus WASD stays with MacWorldInputFocus, no
double-drive; text fields and non-key windows pass
through); focus loss / resign-key / disappear release
held sources across windows while a latched PTT
toggle survives; focus ring reuses the cycle-510
verified pair. Policy-only: no SwiftUI wiring faked.
No entitlement change.

Defects recorded, not copied: (1) Android's hold key
handler releases on any activation key-up while
active, so releasing the key ends a pointer hold
still in progress (and the pointer finally does the
same to a keyboard hold) — here a source set ends
the action only when the last source releases,
pinned in vectors. (2) Android's diagonal keyboard
knob is (0.65,0.65)/(1,1), magnitude 0.92/1.41 —
outside the stick's unit circle, crossing the 0.82
run ring visually while runDetent is false; here the
knob is scaled to the walk/run magnitude, resolved
state unchanged.

Verification: swift_balance via vectors.py import;
python mirror of hold machine + joystick resolver
PASS. UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live wiring (SwiftUI hold button on fire/
PTT surfaces, focusable joystick view with onKeyPress
+ VoiceOver custom actions, key-window tracking);
first Xcode run executes pinnedVectors511().

Remote: (pending)

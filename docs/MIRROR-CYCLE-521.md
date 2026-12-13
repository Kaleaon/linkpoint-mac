# Mirror cycle 521 (macOS): rebind-dialog input forwarding

Android PR #346 "Forward rebind dialog window input to
WorldInputController" (merge df87b300, 4 files +124/-11),
verified read-only via PAT gh.py (STATUS 200, PR + merge
commit diff). The Material 3 rebind AlertDialog is a
separate Android Window; its callback never forwarded
hardware key / generic-motion events to host.worldInput.
Fix wraps the dialog window callback: consumed key/motion
short-circuits, unconsumed delegates to baseCallback,
dispose restores base only if wrapper still installed.
Escape/Back cancel, Tab traversal, focused-button
Enter/Space survive via handleKeyEvent returning false.
The merge also carried an unrelated VoiceController
mirror-job change — not mirrored here.

Prior mac credit, untouched: MacWorldInputFocus (cycle
78 capture tree, D-WF-3/5), AccessibilityRemap live
editor, GamepadMappingView rebind sheet. Gap: the
editor's AppKit local monitor was app-wide unscoped —
captured keys in any window, captured Tab (violating
D-WF-3), swallowed menu-bar Command chords, captured
Return/Space with a button focused; gamepad had no
forwarding decision into the sheet.

Landed: MacRebindForward521 policy + 25 pinned vectors
(pbxproj 2AC/2AD), AccessibilityRemap capture monitor
wired through it. macOS translation: forwarding scoped
to capture NSWindow + attached sheet/parent (multi-
window keys never stolen), Command chords pass to menu
bar, Tab traverses, Escape cancels, Return/Space
activate focused NSButton, text-field focus types,
repeats never self-bind; GameController discrete button
captures (consumed), axis delegates (unconsumed);
install ownership token (no double-wrap, stale
uninstall no-op — Android === restore rule). No new
entitlement: local monitors need no Accessibility
permission. Cycle 519/520 record-fill flag-held, not
retried.

Verification: swift_balance via vectors.py import;
python mirror of decide()/ownership PASS.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live GameController button forwarding into
MacGamepadRebindSheet using decide(.gamepadButton),
first Xcode run executes pinnedVectors521() and
confirms firstResponder NSButton/NSTextView checks.

Remote: 79d775ec (tree 0a1d2b6e), parent dffe755b, readback verified.

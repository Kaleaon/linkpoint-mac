# Mirror cycle 674 — macOS leg

Origin: Android d70978d5..1038eb43 (106 commits). The
genuine delta taken this cycle is PR #1037's 50-step studio
undo/redo (`EditHistoryStack<T>` in
`ui/components/EditHistoryStack.kt`, read at 1038eb43).
The rest of the range — Places travel unification (#1047,
follow-on to cycle 673), pack-chrome modal migration
(#1052), Find Original (#1086), area-search teleport/coords
(#1088), alert routing/ringtone (#1090), scripted-camera
suspend (#1100), exposure shaders (#1107/#1109), GLES/HDR
renderer work, wireName, i18n — is queued, not faked.

Landed on Kaleaon/linkpoint-mac only:

- `MacEditHistory674.swift` — `MacEditHistoryStack674`
  mirroring the Android semantics exactly (50-transition
  default capacity, baseline+capacity storage, oldest
  eviction, redo-branch truncation on push, consecutive
  dedupe, `recordTransition(before:after:)`, counts,
  clear), a per-window `ObservableObject` controller, the
  Edit-menu title policy, and a SwiftUI `Commands` group
  replacing `.undoRedo`.
- macOS parameters, not a phone-studio copy: Cmd-Z /
  Cmd-Shift-Z in the desktop Edit menu with step counts in
  the titles, items disabled at the stack ends, one
  independent history per studio window (multi-window —
  nothing global), mouse+keyboard first.
- `MacEditHistory674TestVectors.swift`, pbxproj ids
  502/503.

Gaps (catch-up): G-674-mac-1 no mac Build/Appearance
studio records into the stack yet (policy/controller/menu
landed, studio adoption pending); precision-slider half of
PR #1037 not taken; Xcode run owed. UNVERIFIED-ON-APPLE.
Disk 44 GB, below the 55 GB floor — no downloads taken.

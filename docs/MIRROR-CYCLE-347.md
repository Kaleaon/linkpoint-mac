# Mirror cycle 347 (macOS) — WorldScreen chrome/mounts, W5–W9

Target: the chrome/mounts half (W5–W9) of the WorldScreen
rework from Android `a60b1d1c` ("feat(viewer): add new UI
layout packs and movement preferences", v2.0.0.106), remote
Android head `d7557524`. The tenth bounded piece of the rest
of `a60b1d1c` (after theme data c337, movement prefs/joystick
c338, D261 AO c339, ChatLogStore c340, SavedAccountProfiles
c341, InventoryShoppingToolsUi c342, PresenceAndLogsUi c343,
QuickPrefsDrawer c344, Account Hub c345, dispatch W1–W4 c346).
The ThemedToolChrome / WorldChatBar-geometry /
AdaptiveSplitCockpit NavChrome branches are the queued
4-new-packs piece, NOT this rework — only `onMessageSent` +
the focus-clear belongs to W9 here.

## Android source (verified this cycle, not trusted from the brief)

- `WorldScreen.kt` at `d7557524` (2,179 lines) read fresh from
  `/tmp/c346-WorldScreen.kt` (the `d7557524` blob, SHA-matched
  by the cycle-346 leg). The local linkpoint-android tree is
  stale at `3616dcf` — NOT used.
- Cockpit row :1122–1226, pad :1292–1382, cluster
  :1385–1740, drawers :1802–1827 + :1959–2060, chat bar
  :2078–2086.
- **Correction to the brief, from the source:** the AO chip
  label is `"AO · <slot>"` ONLY while AO is enabled, else
  plain `"AO"` (`:1160`, `if (aoRuntime.enabled)`). The
  brief's bare `"AO · <slot>"` is wrong; the spec records
  the source rule.
- Base read (read-only grep, base-seed untouched):
  `standUp()` at `ViewerSession.kt:6058`;
  `setQuickTouchEnabled` absent; `setLocalHoverHeight`
  absent (B344-2, already known); base `CameraMode`
  carries no label (`core/scene/Camera.kt:69`).

## Files

- `Linkpoint/MacWorldCockpit.swift` (new): W5–W9 models +
  standalone views in macOS parameters — cockpit state +
  essentials row + Zen toggle, tools-menu model + view,
  drawer mount model + state, movement-pad model + pad +
  DPad column views, camera-cluster state + view, chat-bar
  focus rule, `MacCameraMode.label` extension.
- `Linkpoint/DockedLocalChatView.swift`: W9 `onMessageSent`
  callback + focus clear on a made send (AppKit import
  added; the one call site in `SessionView.swift:559` is
  untouched).
- `Linkpoint.xcodeproj/project.pbxproj`: one new file (IDs
  `...15E`, next after the `...15C`/`...15D` max), all four
  places each.
- `docs/WORLDSCREEN-CHROME-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-347.md` (this file).

## Decisions (D-C347-*) — full text in WORLDSCREEN-CHROME-MACOS.md

- D-C347-1 Mount: pure models + standalone views against
  the future world view (no viewport exists); the
  cycle-338/346 precedent.
- D-C347-2 One drawer at a time; Voice mixer is a flag,
  not a drawer kind.
- D-C347-3 AO chip label gated on `aoRuntime.enabled`
  (source correction).
- D-C347-4 Tools chip active = the trunk's
  `secondaryToolActive` disjunction, verbatim.
- D-C347-5 Style reset on EVERY style change (§10.5
  stale-stick fix, REQUIRED): the pad model observes the
  cycle-338 store and resets joystick state to NEUTRAL
  on any change, whatever path changed it.
- D-C347-6 DPad press tracking via a simultaneous
  zero-distance drag gesture; the W4 hold gate stays in
  the cycle-346 adapter.
- D-C347-7 Cam/Hover: closing Cam hides the hover
  popover; Fly chip + Up/Down only while flying; the
  cluster reads flight state, it does not own it.
- D-C347-8 HUD scale only while a HUD is displayed; HUD
  button only while HUDs are worn.
- D-C347-9 AO / QuickPrefs mounts specify against the
  already-landed macOS pieces; no drawer views re-landed.
- D-C347-10 Chat-bar focus: clear + `onMessageSent`
  only on a made send, never on a refusal.
- D-C347-11 Unmounted tools entries specified and
  recorded, never faked: Photo (no drawer view),
  Gestures (no sheet view), Quick-Touch (no base verb),
  RLVa (no restrictions source, hidden), Inspect 3D (no
  developer-mode flag, hidden).
- D-C347-12 Stand wires to the existing
  `GameControlSessionAdapter.standUp()`; Beacon is
  specified with a callback and hidden until a beacon
  source lands.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: there
is no live forward/back path on macOS today (no viewport,
no dispatch loop, no prior `setMovement` call site), and
W5–W9 adds none. The W6 pad and W7 Up/Down are controls
whose taps feed the cycle-346 dispatch adapter — but with
no world view driving the adapter's `tick`, no dispatch
happens and no AgentUpdate is sent. When the world view
lands, forward/back will MOVE (the cycle-346 answer
stands). TURN still does not reach the sim until base
B346-1 lands; a turn tap orbits the camera locally only.

## Verification

- Android source re-verified from the `d7557524` blob
  (line pins in the spec §1); base surface re-checked by
  read-only grep.
- Independent Python re-implementation (stdin, no
  per-cycle file) — **85/85 PASS** (drawer state, mount
  geometry, AO label/active, Tools active, tool visibility
  + labels, cluster rules, pad reset, joystick spot-checks,
  chat hand-off, Swift static bridge).
- `vectors.py` `swift_balance` on the new Swift file and
  the edited chat view: `([], 0)` — balanced.
- pbxproj referential validation: new IDs `...15E` present
  in all four places (5 occurrences — the build-file def
  line carries the id twice); buildfile defs 252, fileRef
  defs 257; no buildfile references a missing fileRef; no
  sources entry references a missing buildfile. The
  `...12E` collision untouched (10 occurrences). The diff
  is exactly 4 added lines.
- Base-seed untouched (U-67 in flight). No WORK-QUEUE claim.
  No iOS code. Shared Apple STATE.md NOT edited (per brief).
- No Xcode compile — Apple proof pending. No Swift test file
  (no test target exists — established precedent). No
  live-socket tests. OpenSim not probed (no new grid call).
- Disk 55 GB free at start — AT the floor; no downloads,
  source-only work.

## Push notes

- The generic `~/workspace/cleverferret-cleanup/api_push.py`
  is HARDCODED to Kaleaon/CleverFerret (AGENTS.md lesson):
  the first push attempt used it by mistake and 422'd at
  the tree step after posting 4 orphan blobs to
  CleverFerret (unreferenced, harmless — no tree, commit,
  or ref was created there). The push was re-run with the
  mac-specific `push/api_push_linkpoint_mac.py`, which
  targets linkpoint-mac. Do NOT use the generic script for
  mac again.
- api_push was run ONCE (not chained); the expected
  ref-create 422 followed (main exists), and the ref was
  PATCHed separately with the literal sha from the tool
  output (no `$(...)` substitution).

## Pending / not claimed

- The world viewport itself (the mount point) — still
  missing on macOS and iOS alike. B346-1–B346-4 — base
  follow-ups. The 4-new-packs NavChrome geometry —
  queued piece.
- W5–W9 follow-ups: XR recenter call (no macOS source);
  beacon source (no macOS source); photo-tools drawer
  view; gestures sheet view; RLVa restrictions source;
  developer-mode flag; base `setQuickTouchEnabled` verb;
  world camera rig (zoom / mode-cycle live drive);
  voice-mixer sheet host.
- First Xcode build: `MacWorldMovementPadModel`'s Combine
  sink on a `@MainActor` store; the `simultaneousGesture`
  + `Button` press tracking; `NSApp.keyWindow` in the
  SwiftUI chat view; `LazyVGrid` adaptive columns; the
  `MacCameraMode.label` extension.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` files
  (38/40/41/49/65/68/79/134/147) are pre-existing strays
  from earlier cycles — left untracked, not committed here.

## Commit

- Local leg commit: `d82735ce74c17a5312b3e9fbbb47e1dd72a0e0dd`
  (tree `726695e9b86ed815b920de17292f3a6971acde7d`,
  parent `4cad9fe456017d4696d611402f02f5f836169d45`).
- Remote leg commit: `ed2f1656996172cc3c0861226bfc8121eeea255f`
  (parent exactly `608e5be131327b91c6af0f2f12b17bae37106760`,
  tree exactly `726695e9…` == local tree; read back via API:
  4 files, +1721/−1). Remote main verified at
  `ed2f1656…` after the ref update.
- Record commit: `b2ed9ed34eb83bfad6fc86dbda1ed2583dd7cd43`
  (parent exactly `ed2f1656…`, tree exactly
  `75ee6ce9…` == local tree; remote main verified at
  this sha by fresh readback after the ref update).

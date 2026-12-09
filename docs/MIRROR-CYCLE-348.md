# Mirror cycle 348 (macOS) — 4-new-packs NavChrome geometry

Target: the NavChrome branches from Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106), remote Android head `d7557524`.
The LAST bounded piece of the rest of `a60b1d1c` (after
theme data c337, movement prefs/joystick c338, D261 AO
c339, ChatLogStore c340, SavedAccountProfiles c341,
InventoryShoppingToolsUi c342, PresenceAndLogsUi c343,
QuickPrefsDrawer c344, Account Hub c345, dispatch W1–W4
c346, chrome/mounts W5–W9 c347). Scope: ThemedToolChrome /
WorldChatBar-geometry / AdaptiveSplitCockpit NavChrome
branches.

## Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46
  files): `ThemedToolChrome.kt` +127/−17,
  `WorldChatBar.kt` +19/−8, `AdaptiveSplitCockpit.kt`
  +3/−2. Patches in `/tmp/c348-navchrome-patches.txt`.
- Blobs at `d7557524`, SHA-verified locally (recomputed
  `blob <len>\0` SHA-1 == API sha): ThemedToolChrome
  `f86fefbb7ee86699b50aa080eaae02a036cfdd96` (890 lines),
  WorldChatBar `dabd1dbf0232af6ea1257951e0f556826eb9c3a0`
  (741 lines), AdaptiveSplitCockpit
  `d4f62ae97b5deae72e54ecd61844ef66b0b26285` (122 lines).
  Tree at `d7557524`: 761 entries, NOT truncated. (The
  brief's `f86fefbb` / `dabd1dbf` pins are 8-char prefixes;
  a truncated sha 422s on the blobs API.)
- `Theme.kt` (`caef82d7…`, SHA-verified) read for the slot
  map (surfaceContainerLow = surfLow, surfaceContainer =
  surf, surfaceContainerHigh = surf2).

## Files

- `Linkpoint/MacNavChromeGeometry.swift` (new, 634 lines):
  pure NavChrome geometry models — `MacChromeFill` /
  `MacChromeBorder` / `MacPanelShape` /
  `MacToolPanelHeaderStyle` + `MacNavChromeGeometry`
  (panel header colours, panel shape/container/border/
  elevation, header styles, HUD chip colours/shape/
  background/border, chat-bar shapes/fills/borders/
  elevation, split-cockpit header background).
- `Linkpoint.xcodeproj/project.pbxproj`: one new file
  (IDs `...15F`, next after the `...15E` max), all four
  places each.
- `docs/NAVCHROME-GEOMETRY-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-348.md` (this file).

## Decisions (D-C348-*) — full text in NAVCHROME-GEOMETRY-MACOS.md

- D-C348-1 Slot map mirrors `Theme.kt:174–178` exactly
  (surfaceContainerLow = surfaceLow, surfaceContainer =
  surface, surfaceContainerHigh = surface2) — no invented
  token, no collapsed rungs.
- D-C348-2 Exhaustiveness: the 8 old-chrome values are
  carried verbatim from the d7557524 blobs solely to make
  the Swift switches exhaustive; they are not claimed as
  newly-mirrored work. Old-chrome branch BODIES stay
  unported (view layouts, no macOS views exist yet).
- D-C348-3 Alpha as data: `MacChromeFill` (colour +
  alpha) + `MacChromeBorder`, applied via `.opacity(alpha)`
  at the view boundary — `MacRGB` stays opaque-only.
- D-C348-4 Shapes as data: `MacPanelShape` (rectangle /
  uniform / asymmetric); the view renders `.uniform(999)`
  as a capsule and `.asymmetric` as
  `UnevenRoundedRectangle` (first use lands with the views).
- D-C348-5 Chip active bg: `hudChipBackground` takes the
  accent explicitly — the active bg is the opaque accent,
  never `theme.primary` (first draft wrote `theme.primary`;
  caught before commit).
- D-C348-6 Scope negatives: no `onMessageSent` (cycle
  347), no `setMovement`, no forward/back path, no
  `TODO`/`FIXME`, no hardcoded palette hex — all asserted
  by vectors Part D.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it
adds pure chrome geometry values; there is no live
forward/back path on macOS today (no viewport, no dispatch
loop, no prior `setMovement` call site), and none is
added. When the world view lands, forward/back will MOVE
via the cycle-346 dispatch adapter.

## Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model
(`MacWorldMovementPadModel`) already observes the
cycle-338 store and resets joystick state to NEUTRAL on
EVERY movement-style change from any path; a layout-pack
change does not alter the stick's meaning, and the geometry
values here are pure — they cannot hold a stale stick.

## Verification

- Android source re-verified from SHA-matched d7557524
  blobs (line pins in the spec §1).
- Independent Python re-implementation
  (`/tmp/c348-vectors.py`) — **210/210 PASS** (Part A
  structural extraction 107: every row of every numeric
  table regex-matched against the Swift file; Part B
  contrast math 86: header + chip fg ≥ 4.5:1 on dark +
  light test themes, all 12 chromes, plus twin/sharing
  rules; Part C constants 11; Part D scope negatives 6).
- `vectors.py` `swift_balance` on the new Swift file:
  `([], 0)` — balanced.
- pbxproj referential validation: new IDs `...15F`
  present in all four places (buildFile def 2 occurrences,
  fileRef def 3 — the 347 pattern); 257 buildfiles, 0
  missing fileRef; 508 sources entries, 0 missing
  buildfile; the `...12E` collision untouched (10
  occurrences). The diff is exactly 4 added lines.
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — the iOS leg owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
  No live-socket tests. OpenSim not probed (no new grid
  call).
- Disk 55 GB free at start — AT the floor; no downloads,
  source-only work.

## Push notes

- The mac-specific `push/api_push_linkpoint_mac.py` was
  used (never the generic cleverferret-cleanup script —
  hardcoded to Kaleaon/CleverFerret).
- api_push was run ONCE (not chained); the expected
  ref-create 422 followed (main exists), and the ref was
  PATCHed separately with the literal sha from the tool
  output (no `$(...)` substitution).
- Gate check before pushing: remote head `7f980848…`
  re-read fresh; its tree `98dac535…` == local parent
  tree (local head `aae148cc…`). Note the local chain
  carries two cycle-347 record commits (`c2684034` +
  `aae148cc`) where the remote carries one record
  (`b2ed9ed3`) + one fill (`7f980848`); same tree
  (`98dac535…`), same message, same timestamps — divergent
  record bookkeeping only, content identical.

## Pending / not claimed

- The world viewport itself (the mount point) — still
  missing on macOS and iOS alike. B346-1–B346-4 — base
  follow-ups.
- The old-chrome + new-branch panel bodies as SwiftUI
  views (LCARS elbow, Metro tile, Art Deco rail, Press
  masthead, Orbital badge, Compact header, Stargate
  chevron band, M3 pill, Pip-Boy top rule) — specified as
  data here, views not built.
- First Xcode build: `MacNavChromeGeometry`'s
  `UnevenRoundedRectangle` rendering of `.asymmetric`,
  the `.uniform(999)` capsule mapping, `Color.opacity`
  on `MacChromeFill.swiftUIColor`.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` files
  (38/40/41/49/65/68/79/134/147) are pre-existing strays
  from earlier cycles — left untracked, not committed here.

## Commit

- Local leg commit: `4f950d62044bab6e66290db632cf8e5a8d817bcc`
  (tree `5967198c9d6cee4df44777a56dcb94ade3b13fb3`,
  parent `aae148cc18341d3a6fbf7bbff4e88ba67545913d`).
- Remote leg commit: `801247d17a1bfabcaa2a31090dd30a37a06ea298`
  (parent exactly `7f980848ca259746342e74102b9286f9b52b7bae`,
  tree exactly `5967198c…` == local tree; read back via API:
  3 files, +1030/−0). Remote main verified at
  `801247d1…` after the ref update.
- Record commit: `fd7baf2131356dfc610c738b970c4d2a1bc46da7`
  (parent exactly `801247d1…`, tree exactly
  `886dda8c…` == local tree; remote main verified at
  this sha by fresh readback after the ref update).

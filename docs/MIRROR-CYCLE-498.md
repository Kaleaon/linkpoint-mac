# Mirror cycle 498 (macOS): PR #257 FlowRow reflow + overflow + single-axis panels

Android PR #257 "Implement FlowRow reflow, overflow menus,
and single-axis scrollable panels" (merge 4b59010c, head
8994a33d, base d92d55df, 23 files +1149/-649; Android head
9173f6b6 at cycle start), read exactly via PAT gh.py
(pulls/257 + pulls/257/files, GH_LIMIT=1000000) and heads.py
fetch of AccessibleControls/ThemedToolChrome/Root/
ReflowAndOverflowUiTest. WCAG 2.2 SC 1.4.4/1.4.10 at
320x640, fontScale 1.0/2.0. Not previously mirrored on
macOS, so #280 was not taken.

Origin semantics: `ThemedFlowActionRow` (FlowRow, 8 dp
horizontal / 6 dp vertical spacing, fillMaxWidth);
`OverflowMenuAction` + `ThemedOverflowActionMenu` (48 dp
trigger/items, empty list renders nothing, dismiss-then-
run, disabled 0.38 alpha, destructive error colour,
preserved testTags); `ThemedToolPanel(scrollableBody:)`
opt-in single vertical scroll, title 2 lines;
`shouldCollapseHeaderActions` width < 420 dp or
fontScale > 1.3, balance pill + mute anchors always
visible, secondary actions collapse into
`topbar_more_actions_button`; friends/radar primary +
overflow (`friend_more_`/`radar_more_`), permission/toggle
chips flow; voice/error/bug panels drop nested LazyColumn
for plain column inside one scroll owner; diagnostics one
unified LazyColumn; grid-splash tabs flow, web content to
modal dialog; bug previews 6 lines + detail buttons;
teleport milestones flow, scalable type; palette swatches
15 dp/2 dp; radio title 2 / summary 3 lines; LCARS top
bar min-58 intrinsic.

Credited, not duplicated: cycle-90 MacAccessibleControls
48 pt floor, MacShellChromePolicy 680 pt wide rule,
MacUiFontScale text scales, cycle-497 focus/live policy.

## Landed (macOS translation)

- `MacReflow498` + vectors (pbxproj 274/275, 47 checks):
  exact collapse predicate on container width, overflow
  action/plan/select, header plan (anchors, same secondary
  set collapsed/expanded, exact labels/identifiers),
  measured flow layout (greedy wrap, positions, oversize
  clamp, row cap + deferred), panel scroll-owner policy,
  LCARS top-bar height, 13-surface catalog, palette strip.
- Desktop: per-window/panel container metrics (multi-
  window), Menu type-select/arrows/Escape/Return, every
  overflow action also a menu-bar command, Cmd-[ / Cmd-]
  teleport history, non-modal panels with one vertical
  scroll owner. No iOS copy.

## Defects not copied

1. Collapse reads whole-window width — container width.
2. NaN/negative metrics stay expanded — collapse/sanitise.
3. Collapsed unread hidden in menu — trigger badge/label.
4. Teleport back/forward only when collapsed — same set.
5. FlowRow oversize clips; unbounded growth — clamp + cap.
6. scrollableBody assumes bounded parent — intrinsic fallback.
7. Title ellipsis loses full text — tooltip/VoiceOver kept.
8. Destructive colour-only — role + non-colour marker.
9. Duplicate testTags / blank labels — first wins, fallback.
10. Metro pivot horizontalScroll survives — no h-strip.
11. Source-string tests — measured layout vectors.

Catch-up: live SwiftUI Layout/Menu/ScrollView wiring in
toolbar, friends/radar, voice, diagnostics, grid-splash
views (base U-67), Xcode build/vector run.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance via
vectors.py import; python mirrors in heads.py. Disk 65 GB.

Remote: d2f3e15b317f8c2d0f14052a2e237e20e62e14bb, tree 6e789f2dde7a8829018983efce6d168de9cf9dc1 verified equal to local 6c3a4704 tree, PATCH main 200, parent c91bc319, tmp ref deleted 404.

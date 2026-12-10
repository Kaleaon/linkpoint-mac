# Mirror cycle 416 (macOS) — compact render-stats HUD toggle

Target: Android `b3e3f113`
(`b3e3f113104f62e5b53bcc1937bfb9afa1f5defe`, parent
`087c87c7`, "feat(viewer): add compact render stats HUD
toggle to World Tools", 6 files). Fetched via `gh.py`
(uppercase GET, GH_LIMIT raised) + `gh_commit.py`;
contract below is from that source, not invented.

Remote macOS head at cycle start:
`74d2204a6d5ac7ec511335a7f0498a5d667858e9`, tree
`b425ccbdea67d8d86712ce615ff630ff2ea52a04`; local
mac-seed HEAD tree identical — sync gate passed before
editing. Apple STATE lock: session 919 complete, cycle
415 mac leg complete, no session in flight. Disk 55 GB
free, at the floor: source-only, no downloads.

## Android contract (verified this cycle)

- `Prefs.showRenderStats`: key `show_render_stats`,
  default false. `ViewerHost.showRenderStats` state +
  `setShowRenderStats` (persist, publish, breadcrumb
  "Render stats HUD shown/hidden").
- Compact strip gated `else if (showRenderStats)`
  behind the full Performance Monitor overlay;
  identifier `world_render_stats_overlay`.
- World Tools subtitle becomes "Photo, Stats, Gestures,
  Search, Camera & Tap Mode"; Stats chip
  (`world_stats_toggle_chip`, Speed icon, 48 dp,
  "Stats"/"Stats · ON", show/hide content description)
  after Quick-Touch. `statsVisible = showRenderStats ||
  perfMonitorEnabled`; chip off clears BOTH compact and
  perf monitor, chip on sets only compact. Tools chip
  active also while `showRenderStats ||
  perfMonitorEnabled`.
- DeveloperSettings perf panel copy: subtitle off
  "Uses World Tools Stats toggle (hidden by default)",
  summary off "Disabled — compact stats remain hidden
  unless turned on via World Tools → Stats." (enabled
  strings unchanged).
- Tests: default-off + reload persistence for
  `showRenderStats`; source-contract asserts for the
  gate, overlay id, chip id, `setShowRenderStats`.

## What landed (macOS, this cycle)

- `Linkpoint/MacWorldCockpit.swift` (existing file, no
  new Swift file, no pbxproj change):
  - `MacWorldTool.stats` in World Tools (after
    Quick-Touch, always visible, mounted): label
    "Stats"/"Stats · ON", identifier
    `world_stats_toggle_chip` verbatim, help translated
    to Filament-on-Metal wording; menu subtitle updated;
    chip click routes to `onToggleStats`, active while
    stats visible.
  - `MacWorldCockpitState.showRenderStats` +
    `performanceMonitorEnabled` (both default false),
    `statsVisible`, `toolsChipActive` includes both,
    `toggleStatsChip()` clears both / sets compact only.
  - `MacRenderStatsContract` (identifiers, pref keys,
    subtitle, breadcrumb), `MacRenderStatsSurface`
    (`hidden`/`compactStrip`/`performanceMonitor`, perf
    precedence = the trunk `else if` gate),
    `MacDeveloperSettingsPerfCopy` (verbatim copy pinned
    for the future DeveloperSettings pane — none exists
    on macOS yet), `MacRenderStatsStore`
    (UserDefaults per machine, `showRenderStats`/
    `setShowRenderStats`, `performanceMonitorEnabled`/
    `setPerformanceMonitorEnabled`, `toggleStatsChip()`,
    breadcrumb seam), `MacRenderStatsStripView`
    (renders caller-supplied lines only while the
    surface is `.compactStrip`, identifier
    `world_render_stats_overlay`).
  - `MacRenderStatsTestVectors.checkAll()` mirroring the
    trunk tests: defaults off, persistence reload,
    surface gate (4 cases), chip clear-both rule,
    labels, identifiers, DeveloperSettings copy.
- Translation: mouse/keyboard chip, no touch target or
  haptics; no live world view/Filament-on-Metal renderer
  feeds strip numbers yet, so no FPS/avatar/mesh values
  are invented — pinned contract + store + gated strip
  view, not a running-renderer claim.

## Verification

- Landed on remote mac main as
  `d6e2f5881186de8855efef140b0da0a9cdc5ed52`
  (parent `74d2204a`, tree
  `8f5648b87bb4ac87f61b106804c8eda3b34d40b9` = local
  tree; 2 files read back via `gh_commit.py`). This
  record-fill commit follows it.
- Swift balance via fixed `vectors.py` `swift_balance`,
  imported and called directly: 0 errors.
- Contract strings grep-verified in the landed file
  (`show_render_stats`, both identifiers,
  `setShowRenderStats`, "Stats · ON", DeveloperSettings
  off-copy, new World Tools subtitle).
- No Swift/Xcode toolchain on this VM — Apple proof
  pending, UNVERIFIED-ON-APPLE until an Xcode/Appetize
  run; test vectors are pinned, not executed here.

## Remains (not this chunk)

- Live world-view wiring: renderer feeding strip lines,
  full Performance Monitor overlay view, DeveloperSettings
  pane consuming the pinned copy, menu-bar command.

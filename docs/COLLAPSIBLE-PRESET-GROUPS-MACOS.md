# Collapsible preset groups — macOS

Mirror cycle 115, 2026-12-03 ~16:30 CST. Target: Android
`c3c5a6e0` — "feat(ui): add collapsible preset groups to
appearance picker" (parent `6bb511b5`, tree `db5ab016`,
committed 2026-12-03T22:17:08Z = 16:17:08 CST by Kaleaon;
3 files +257/−30), read in full from the GitHub API by the
macOS leg itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c115-ref-android/`
(commit JSON `commit-c3c5a6e0.json`,
`AppearancePicker.kt` blob `6dcb1fe6` (29,427 B),
`SettingsThemeStyle.kt` blob `ba8b27ee` (16,943 B),
`SettingsThemeStyleTest.kt` blob `e2a1a10a` (3,608 B) —
all three blob SHAs recomputed and matching the
API-reported file list; the parent blobs proving the old
lines are `parent-AppearancePicker.kt` (`bee290c6`,
21,271 B) and `parent-SettingsThemeStyle.kt`
(`4be47350`, 14,921 B), SHA-verified against the
`6bb511b5` contents API).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form.
This cycle does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE claim.
It does NOT mirror `6bb511b5` ("asset upload workflow and
render settings", 35+ files) — that is cycle 116's target.

## What the trunk does

Android's appearance picker showed every colour pack in
every preset group at once (a flat list under a family
filter). `c3c5a6e0` makes the groups collapsible:

- **Default minimized (F115-1):** `expandedGroupKeys` starts
  as `mutableStateOf(emptyList<String>())` — every group
  minimized on first open; the user expands a group on
  demand.
- **Group order (F115-2):** `PRESET_GROUP_ORDER` =
  TERMINAL_NEON, CONSOLE_AMBER, METAL_JEWEL, DAYLIGHT;
  the family filter narrows to one group, All renders all
  four in that order.
- **Expand all / Minimize all (F115-3):** one toggle above
  the groups (`colour_presets_expand_all_toggle`); its
  label flips on whether every visible group is expanded.
- **Active-preset summary strip (F115-4):** always visible
  even when all groups are minimized
  (`colour_presets_active_summary`): five swatches of the
  active pack — bg, surf, pri, sec, sec2 — plus
  "Active: <name>" and "<group> · Tap any preset group
  below to expand".
- **Per-group header (F115-5):** `PresetGroupHeaderStrip`
  gains `expanded: Boolean?`, `activePresetName: String?`,
  `previewColors: List<Color>` — group label, descriptive
  tagline, preset count badge (now "$count presets"),
  the active pack's name as a badge when the group holds
  it, up to 6 preview swatches while minimized, and an
  ExpandLess/ExpandMore chevron.
- **Preview-swatches rule (F115-6):** the group holding the
  active pack previews the active pack's five tokens
  (bg/surf/pri/sec/sec2); every other group previews the
  first six packs' `pri`.
- **Group toggle (F115-7):** the whole header is a button
  (`preset_group_toggle_<name>`, Role.Button, onClickLabel
  "Expand/Minimize <label>", semantics stateDescription
  "Expanded"/"Minimized", haptic CHIP_TAP); the pack rows
  appear under `AnimatedVisibility` (fadeIn +
  expandVertically / fadeOut + shrinkVertically).
- **Taglines (F115-8):** `SettingsThemeStyle.presetGroupTagline`
  — All: "All curated colour packs across every preset
  group"; Terminal & Neon: "High-contrast telemetry,
  phosphor & neon dark themes"; Console & Amber: "LCARS,
  warm amber, crimson & tactical command palettes"; Metal
  & Jewel: "Deep jewel tones paired with gold, silver,
  bronze & platinum"; Daylight: "High-legibility paper,
  aero, civic & glacial light themes".
- **Trunk test (F115-9):** one new `@Test`
  ("color preset groups default to minimized and labelled
  with expand controls in settings") asserting the
  source text — empty-list default, `AnimatedVisibility(`,
  the three testTags, `Icons.Filled.ExpandLess` /
  `ExpandMore`. Source-text assertions, no behaviour test.

## Decisions (macOS translation)

- **D115-1 — DisclosureGroup, not a custom expander.**
  The macOS groups are native SwiftUI `DisclosureGroup`s
  in the APPEARANCE pane of the Settings window (menu bar,
  ⌘, — the cycle-35 translation, not a sheet). The native
  control is keyboard accessible (Space toggles when
  focused), VoiceOver announces expanded/collapsed, and it
  animates natively — that is the macOS form of Android's
  `AnimatedVisibility` + chevron + semantics block.
- **D115-2 — Same default-minimized rule.** `@State private
  var expandedGroups: Set<MacPaletteFamily> = []` — empty
  set, every group minimized on first open, exactly the
  trunk's `emptyList` default. The state lives for the
  pane's lifetime (D-115-2).
- **D115-3 — Same group order, same filter shape.** The
  segmented family filter is retained (cycle 35); All
  renders the four groups in PRESET_GROUP_ORDER, a
  selected family renders just that group
  (`groupsToRender`).
- **D115-4 — Same summary strip, same swatches.** The
  strip above the groups shows the active pack's five
  tokens (bg/surf/pri/sec/sec2) + "Active: <name>" +
  "<group> · Expand a preset group below", and stays
  visible with all groups minimized.
- **D115-5 — Same header contents, same preview rule.**
  `MacPresetGroupHeader` carries label, tagline
  (verbatim, `MacPaletteFamily.tagline`), "$count presets"
  badge, the active pack's name badge when the group holds
  it, and up to 6 preview swatches while minimized —
  active pack's five tokens for the active group, first
  six packs' `pri` otherwise. The pack rows inside an
  expanded group are the existing radio-group Picker with
  `MacPaletteRow` (cycle 35), one Picker per group.

## Divergences (macOS parameters, deliberate)

- **D-115-1 — Native chevron, not ExpandLess/ExpandMore.**
  The DisclosureGroup draws its own chevron; macOS has no
  Material `Icons.Filled.ExpandLess/ExpandMore` and the
  header carries no custom icon. The state is visible in
  the chevron direction and announced to VoiceOver.
- **D-115-2 — @State, not persisted.** Android's
  `rememberSaveable` survives a configuration change, not
  an app restart; macOS `@State` survives the pane's
  lifetime, not an app restart — the same shape. The
  expanded set is deliberately NOT written to the
  per-account appearance file: it is transient UI state,
  not an appearance choice (O115-1).
- **D-115-3 — No haptics, no touch wording.** Android taps
  perform `HapticEffect.CHIP_TAP` and the summary says
  "Tap any preset group below to expand". macOS has no
  haptics in a Settings pane and no touch targets; the
  summary says "Expand a preset group below", and group
  headers carry `.help("Expand/Minimize <group>")`.

## What was NOT mirrored (honest scope)

- No base work: preset groups are shell UI on both sides;
  nothing in linkpoint-base commonMain changes
  (BF-115-1 recorded only; base-seed untouched, U-67 in
  flight, NO WORK-QUEUE claim).
- No `6bb511b5` (asset upload workflow + render settings)
  — cycle 116's target, not this cycle's.
- No layout-pack change: the layout-pack radio group is
  untouched; only the colour-pack section became
  collapsible groups.
- No new palette or layout pack: the catalogue is still
  30 × 8 = 240 combinations (O-THEME-3 stands).
- No live leg: the pane still drives `preferredColorScheme`
  and the login window only (O-THEME-4 / O-THEME-5 stand);
  first Xcode build still pending (O85-1).

## Base follow-ups recorded (not landed)

BF-115-1 (preset-group behaviour belongs in the shell on
every platform; if a shared preset-group model ever lands
in base commonMain — e.g. the group order / taglines as a
shared contract — the macOS `MacPaletteFamily.tagline` +
`groupsToRender` are the shape to port). Full text in
`docs/MIRROR-CYCLE-115.md`.

## Findings

- F115-1 trunk default-minimized pinned from the fetched
  `AppearancePicker.kt` (`mutableStateOf(emptyList<String>())`,
  line ~268) and the trunk test's first assertion.
- F115-2 group order pinned from `PRESET_GROUP_ORDER`
  (TERMINAL_NEON, CONSOLE_AMBER, METAL_JEWEL, DAYLIGHT)
  — the same order macOS's `MacPaletteFamily` already
  enumerates (all, terminalNeon, consoleAmber,
  metalJewel, daylight).
- F115-3 the Expand all / Minimize all toggle is one
  `TextButton` whose label flips on `allVisibleExpanded`
  (all visible groups in `expandedGroupKeys`); macOS
  mirrors it as one `Button` on `allVisibleExpanded`.
- F115-4 the summary strip's five swatches are exactly
  bg/surf/pri/sec/sec2 of the active palette (the same
  five keys `MacPaletteRow` already draws per pack).
- F115-5 the header's `previewColors` are capped at 6
  (`take(6)`) and shown only while minimized
  (`expanded != true`); macOS shows them only while
  `!isExpanded`.
- F115-6 the active group previews the ACTIVE pack's five
  tokens, not its first pack's `pri` — the header always
  identifies the active pack at a glance.
- F115-7 the family filter still narrows the groups:
  `groupsToRender` is one group when a family is
  selected, all four when All is selected — the macOS
  segmented Picker keeps that behaviour, and the
  Expand-all button acts only on the visible groups.
- F115-8 macOS already partitions palettes into the same
  four families by the same rules (`macPaletteFamily(of:)`
  — light → Daylight, the two named dark key sets, rest
  Metal & Jewel); no catalogue or family change was
  needed to land this cycle.
- F115-9 no pbxproj change: the port edits
  `AppearanceSettings.swift` in place — no new Swift
  file, so no new build-file id to claim and the Sources
  count is unchanged (180).

## Open items

- **O115-1 — Persist expanded groups?** If Joe wants the
  expanded set remembered across launches, it belongs in
  the per-account appearance file beside `paletteKey` /
  `layoutKey` — a deliberate product call, not a mirror
  detail. Default stays transient until then.
- **O115-2 — iOS twin.** The iOS leg mirrors the same
  trunk commit into its own shell (its own repo, its own
  parameters); this doc records the macOS translation
  only.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

# Design pack shells (macOS) — R5, the last §1c remainder piece

Target: R5 = `DesignPackShells.kt` (NEW file, +991/−0) +
`Root.kt` (+340/−41, 4-shell dispatch) + the CRT riders,
from Android `a60b1d1c` ("feat(viewer): add new UI layout
packs and movement preferences", v2.0.0.106). Fifth and
LAST bounded piece of the §1c remainder (R1 cycle 349, R2
cycle 350, R3 cycle 351, R4 cycle 352). Mirror cycle 353.

## §1 — Android source (verified this cycle, not trusted from the brief)

- Commit `a60b1d1ce7477f1946cd67cc0c63a1fc678f0500`,
  parent `cea65f1af32c09f2a428309244150adcc2b96224`,
  46 files +8857/−715. Local Android working-tree HEAD
  `3616dcf` is NOT on the `a60b1d1c` line — all reads were
  pinned-rev `git show` / `git grep` at `a60b1d1c`, never
  a working-tree grep (method warning, load-bearing).
- Blobs SHA-verified locally (`git ls-tree` ==
  `git hash-object` on the extracted files):
  `DesignPackShells.kt`
  `81229d7db40b39538e3f6b672070401302a99d48` (991 lines);
  `Root.kt` `18fa1635f1171abffbc2b5e452f6180025ac969a`
  (2,401 lines); parent `Root.kt`
  `11a3bd14b40b4e5e97cb753623b5e0200623df77`
  (2,102 lines). Local diff recomputed: +991/−0 and
  +340/−41 exactly (Root `--stat` 381 = 340 + 41).
- `DesignPackShells.kt` contents (7 composables):
  `CrtScanlineOverlay` (public, :44–99),
  `PipBoyConsoleShell` (internal, :100–342),
  `PipBoyTelemetryCell` (private, :344–378),
  `StargateCommandShell` (internal, :380–598),
  `StargateChevronStrip` (private, :600–634),
  `LiquidGlassShell` (internal, :636–850),
  `M3ExpressiveShell` (internal, :852–991).
- `Root.kt` diff (7 hunks): `LinkpointApp` collects
  `host.crtEffectsEnabled` and passes it into
  `LinkpointTheme` (:76, :81); `Main` gains the four
  `when (navChrome)` arms — PIP_BOY / STARGATE_COMMAND /
  LIQUID_GLASS / M3_EXPRESSIVE — each wrapping
  `activeContent(tab, false)` (:443–510);
  `HeaderActionIcons` goes `private` → `internal` and is
  rewritten as the unified Account Hub (:598–906);
  `rememberImeVisible` + `keyboardSafeScaffoldBody` go
  `private` → `internal` (so the shells can use them).
  The other eight chromes keep their pre-existing arms
  (LCARS_SPLIT_FRAME, TOP_PIVOT, LEFT_RAIL,
  BOTTOM_TERMINAL, BOTTOM_EDITORIAL, BOTTOM_DOCK,
  ORBITAL_HUD, COMPACT_DOCK).

## §2 — The four shells, geometry pinned

All dp → pt, same numbers. Font mapping (in-tree
precedent): `titleLarge` → `.title3`, `titleMedium` /
`labelLarge` → `.headline`, `labelMedium` →
`.subheadline`, `labelSmall` → `.caption` (9sp / 10sp →
`.system(size: 9/10)`).

### §2a CRT scanline overlay (`DesignPackShells.kt:44–99`)

Step 3pt, stroke 1pt; dark packs black lines at 0.14
alpha, light packs `primary` at 0.045; phosphor glow a
radial gradient (stops 0.0 / 0.68 / 1.0, centre (0.5w,
0.45h), radius 0.78× the larger side) from `primary` at
0.03 (light) / 0.045 (dark) to the vignette edge
(`onSurface` 0.06 light / black 0.22 dark). Test tag
`pipboy_crt_scanline_overlay` → accessibility-hidden on
macOS (no testTags precedent). The overlay is
pointer-transparent. Ported verbatim — it MOVED here
from `MacAppearancePicker.swift` (D-C353-2); there is
now exactly one definition in the tree.

### §2b Pip-Boy console shell (`:100–342`)

Wide (≥ 680pt window): 118pt left rail, `surface`
background, "[ PIP-OS ]" header (`labelMedium` bold,
`primary`), 1.5pt divider (`primary` at 0.7), one 48pt
tab row per tab (2pt corners; active
`primaryContainer` at 0.65, border 1.5pt `primary` /
0.75pt `outlineVariant` at 0.45; 16pt icons; labels
uppercased, `labelSmall` bold / medium). Top bar:
1.5pt phosphor bezel hairline, bracketed title
("[ title ]", `titleMedium` bold `primary`), uppercase
subtitle (`labelSmall`, `onSurfaceVariant`), header
actions; narrow adds the notched top tab bar (min 56pt
wide, 48pt tall, 4pt notch top, 1.5pt stroke, 1.1sp
letter spacing — the active tab fills its opening from
4pt down with left / top / right rising notch borders).
Bottom telemetry bar (narrow): `surface` bar, 1.5pt
divider (`primary` at 0.8), TAB / BAL / STAT cells
(`primaryContainer` at 0.28, 2pt corners, 1pt `primary`
at 0.45 border, padding 8/5; value bold `primary`).
The CRT overlay draws last, over everything, when
`crtEnabled` (`:339`). STAT reads the presence status
(Android: `host.session.presenceConfig`).

### §2c Stargate Command shell (`:380–598`)

Wide: 96pt rail, `surfaceLow` background (D-C353-1),
"SGC" header (`labelLarge` bold, 2sp letter spacing,
`primary`), divider `primary` at 0.55, tab surfaces
(4pt corners, 52pt minimum; active `primaryContainer`
at 0.72, else `surfaceContainer`; border 1.5pt / 1pt,
`primary` / `outlineVariant` at 0.6; 18pt icons; labels
uppercased). Top bar: `surfaceLow`, the 7-chevron strip
(10pt tall, padding 12/2), title (`titleMedium` bold,
1.4sp letter spacing, `primary`), subtitle
("CHEVRON N · …", `labelSmall`), 1.25pt divider
(`primary` at 0.55). Narrow bottom dock: `surfaceLow`,
1.25pt divider (`primary` at 0.5), 52pt tab boxes (4pt
corners; active `primaryContainer` at 0.65, border
1.25pt / 0.75pt; active indicator bar 18pt wide — 8pt
inactive — × 2.5pt tall; 18pt icons; 9sp labels).
Chevron strip (`:600–634`): 7 chevrons, 6pt gaps,
segment width = (width − 6 × gap) / 7 (min 8pt), tip
4pt (at most 25% of the segment width); locked chevron
`primary`, engaged `secondary` at 0.7, the rest
`outlineVariant` at 0.45. Active chevron =
`selectedTab.ordinal` coerced to 0...6.

### §2d Liquid Glass shell (`:636–850`)

Glass rim = vertical gradient `onSurface` at 0.26 →
`primary` at 0.18. Wide: 84pt floating capsule rail
(28pt corners, `surfaceHigh` at 0.84, 1pt rim border;
20pt-corner pills, 52pt minimum, active
`primaryContainer` at 0.85, 20pt icons, labels NOT
uppercased, semibold / normal, `onPrimaryContainer` /
`onSurfaceVariant`). Top bar: floating capsule (24pt
corners, `surfaceHigh` at 0.86, 1pt rim border; title
`titleMedium` semibold `onSurface`, subtitle
`labelSmall` `onSurfaceVariant`). Narrow dock: capsule
(28pt corners, `surfaceHigh` at 0.88, 1pt rim border;
22pt-corner pills, 48pt minimum, 19pt icons, 10sp
labels). Tonal / shadow elevation omitted (D-C353-8).

### §2e M3 Expressive shell (`:852–991`)

Root `surfaceLow` (D-C353-1); rail `surfaceContainer`
(= `theme.surface`); top bar `surfaceLow`
(`titleLarge` bold title, `labelSmall` `primary`
semibold subtitle); bottom bar `surfaceHigh`; content
in a surface with 24pt top corners, `background` fill.
Tab items: the 56×32 pill indicator (corner 16,
`primaryContainer` when selected) behind the icon;
selected icon `onPrimaryContainer`, selected text
`primary`, unselected both `onSurfaceVariant`. Rail /
bar built from buttons (D-C353-9 — no AppKit
`NavigationRail` / `NavigationBar`).

### §2f Header actions (shared)

Android `HeaderActionIcons` (`Root.kt:598`): Anchor 1
— compact L$ balance pill (`primaryContainer` at
0.55); Anchor 2 — Theme & Layout selector; Anchor 3 —
avatar + presence-dot button (9pt dot, 1.5pt ring)
opening the Account Hub. On macOS the dot follows the
cycle-343 mapping (green / orange / red), not
Android's `primary` / `tertiary` / `error`. My Profile
+ Log Out live inside the hub (D-C353-3).

## §3 — Root dispatch + Account Hub rework

- The dispatch (`Root.kt:443–510`) is
  `MacDesignPackShellView`: `switch` on
  `layout.navChrome`; the four new packs get their
  shell; the other eight chromes pass content through
  unchanged (their shells were never ported — the
  dispatch grows an arm when one lands).
- The `HeaderActionIcons` rework is VERIFIED-ALREADY:
  `MacAccountHubView` was ported in cycle 345 from this
  very `Root.kt` blob (`18fa1635`, cited in its banner)
  — resident header, presence strip + Auto-Reply, Switch
  Alt Account, separated safe Log Out footer. Its
  Teleport History section stays honestly omitted
  (D-C345-6 — `MacRadarSessionAdapter` is not
  instantiated at app level and there is no
  teleport-execution verb yet); the History menu (⌘[ /
  ⌘]) stays the Back/Forward surface. The hub is NOT
  mounted in the docked-root header yet (cycle-345
  follow-up, same as the cycle-343 docked-header chip
  note).
- The `Root.kt` CRT hunk is also the dispatch's theme
  half: `LinkpointApp` collects `host.crtEffectsEnabled`
  and provides it into `LinkpointTheme` — on macOS the
  store-owned value (`MacAppearanceStore`) plays that
  role (D-C353-2).

## §4 — CRT reconciliation (D-C353-2)

THE ONE RULE (macOS): `crtEffectsEnabled` is a single
store-owned boolean, default `true`, persisted per
account (`MacAppearanceStore.setCrtEffectsEnabled`,
`appearance.json`); every consumer reads that value —
no per-view default, no per-shell copy. The overlay is
the single `MacCrtScanlineOverlay` definition in
`MacDesignPackShells.swift`. The Pip-Boy shell draws it
when `crtEnabled`; the radar reads it at the crosshair
/ ring / cone (wired cycle 351, `MacRadarScopeStyle`
`:139–:346`); the toggle is Pip-Boy-only in the
Appearance pane (`AppearanceSettings.swift:268`).

Why this is the reconciled rule: Android's own
canonical chain agrees at every link —
`LocalCrtEffectsEnabled = staticCompositionLocalOf { true }`
(`Theme.kt:56`), `Prefs.crt_effects_enabled` default
`true` (`Prefs.kt:26–28`), `ViewerHost.crtEffectsEnabled
= MutableStateFlow(prefs.crtEffectsEnabled)`
(`ViewerHost.kt:345`), `Root.kt` collects + provides it
(`:76, :81`), `DesignPackShells.kt` reads it
(`:47, :116`). The macOS store already matched
(`MacTheme.swift:282`, default `true`); what R5
reconciles is the DEFINITION (one overlay, moved here)
and the wiring (the shell reads the store value). The
other shells' divergences (iOS statics true but view
false; Linux UNSET −1; Windows local-default true) are
their own records — the coordinator's cross-shell call,
not this leg's.

## §5 — Surface-slot reconciliation (D-C353-1, DECIDED)

DECIDED MAPPING: `surfaceContainerLow` → `surfaceLow`;
`surfaceContainerHigh` → `surface2` (= `surfaceHigh`).
D-C350-6 is SUPERSEDED — it mapped Low → `surface2`,
collapsing Low and High to the same value.

PROOF (Android, pinned rev `a60b1d1c`, `Theme.kt`):
`surfLow = blend(rawBg, rawSurf, 0.55)` (:126),
`surfHigh = rawSurf2` (:128), and the scheme mapping
`surfaceContainerLow = surfLow` (:175),
`surfaceContainerHigh = surfHigh` (:177). The
`MacNavChromeGeometry` slot map was verbatim-correct
all along; D-C350-6 was the wrong one. `MacTheme.swift`
agrees structurally (`surfLow = blend(rawBg, rawSurf,
0.55)`, `surfHigh = rawSurf2`, `surface2 = rawSurf2`).

FIXES APPLIED THIS CYCLE (every `surfaceContainerLow`
site that read `surface2`):
- `MacAppearancePicker.swift:394` — featured-combo tile
  (unselected): `surface2` → `surfaceLow` (Android
  `AppearancePicker.kt:381`).
- `MacRadarScopeStyle.surfaceFill` — LIQUID_GLASS arm
  (α0.78) + default arm: `surface2` → `surfaceLow`
  (Android `PeopleScreens.kt:541–546`).
- `MacMoreHub.tileSurface` — STARGATE arm:
  `surface2` → `surfaceLow` (Android
  `MoreScreens.kt:272`).
- `MacMoreHub.sectionSurface` — STARGATE / LIQUID_GLASS
  (α0.72) / M3_EXPRESSIVE / default arms: `surface2` →
  `surfaceLow` (Android `MoreScreens.kt:279–282`).

NOT changed (correct as-is): the wireframe's
`surface2` (`MacAppearancePicker.swift:434` — Android
uses `surfaceVariant` = `rawSurf2` there,
`AppearancePicker.kt:807`); `profileSurface`
(`surfaceHigh` = `surfaceContainerHigh`, correct);
`surface` (= `surfaceContainer`) sites everywhere.

## §6 — R1 / R2 / R3 / R4 consumption (grep-verified)

- R1 (`SettingsThemeStyle`): NOT consumed. Zero
  references in `DesignPackShells.kt` or in the new
  Swift file. The `Root.kt` diff's one R1 read —
  `layout.borderWidth` in the Account Hub alt-switcher
  surface (:387) — has no macOS counterpart
  (`MacAccountHubView`'s alt row is a borderless
  button). D-C353-13.
- R2 (`AppearancePicker`): consumed as the CRT store +
  the overlay move (D-C353-2); the panel itself is
  untouched by R5. R4's SettingsScreen CRT args ride the
  same store (verified-already, cycle 352).
- R3 (`PeopleScreens` / `RadarScreen`): NOT consumed
  by the shells (zero references). The radar's CRT reads
  are the same shared boolean (D-C353-2).
- R4 (`MoreScreens`): NOT consumed by the shells (zero
  references). The More hub's surfaces were fixed by
  D-C353-1 (§5), not by a shell dependency.

## §7 — Mounts (what is still open)

D-C353-11 (MOUNT, open): the shells + the dispatch are
UNMOUNTED. The mount needs, in order: (1) the
tab→panel mapping decision — Android's six tabs
(CHAT / PEOPLE / RADAR / MAP / WORLD / MORE) vs the
macOS docked panels (docks + MORE · LEGACY strip);
there is no `Tab` dispatch on macOS today, so the
mapping is a product decision, not a mechanical port;
(2) the title / subtitle / balance feeds (region title,
self name, `MacPaymentSessionAdapter` balance);
(3) the presence adapter for the Account Hub popover.
`isWide` derives from the window width ≥ 680pt
(D-C353-10).

D-C351-11 (MOUNT, R5 — still open): `MacRadarScopeView`
is unmounted — no Radar surface exists on macOS. The
mount needs the session feed (`nearby`, `region`,
`bodyYawRadians`) — `MacRadarSessionAdapter` publishes
NO nearby / region / yaw state today (only teleport
history, auto-pilot, teleport requests) — plus the
tap-to-teleport / walk-to wiring (`MacRadarMap.resolveTap`
already exists, cycle 184) and the selected-avatar bar.

D-C352-11 (MOUNT, R5 — still open): `MacMoreHubView`
is unmounted — no More surface exists on macOS. The
mount needs the session feed (account label, presence
status) plus the 17 destination → panel wirings;
deliberately NOT grafted onto the docked session
window's MORE · LEGACY strip (different surface).

## §8 — Forward/back, stale stick, V-910.1

- FORWARD/BACK: R5 touches no movement dispatch. The
  `Root.kt` diff only MOVES the teleport Back/Forward
  buttons (same `teleportBack()` / `teleportForward()`
  calls, same testTags) from the header into the Account
  Hub sheet. `setMovement` / joystick: zero hits in
  `DesignPackShells.kt` + `Root.diff`. If Joe's symptom
  persists on 2.0.4, the cause is outside W1–W9,
  NavChrome, R1, R2, R3, R4, and R5 — on-device repro
  needed.
- STALE STICK: no implication. R5 adds no joystick
  state and no style-change call site.
  `MacWorldMovementPadModel` already resets joystick
  state to NEUTRAL on EVERY movement-style change from
  any path; a layout-pack change is not a
  movement-style change.
- V-910.1: HELD. LCARS chat-bar input 20/10/20/10 and
  feed 16/8/8/8 live in `MacNavChromeGeometry.swift`
  (:503, :529), untouched by this leg; vectors re-assert
  both values.

## §9 — Decisions (D-C353-*)

- D-C353-1 Surface-slot reconciliation (DECIDED, §5).
- D-C353-2 CRT rule (reconciled, §4).
- D-C353-3 Header actions: `onOpenMyProfile` +
  `onLogout` collapse into `onOpenAccountHub` (D-C345-1).
- D-C353-4 Tab model: `MacDesignPackTab` mirrors
  Android's `Tab`; SF Symbols are a first-Xcode-build
  check; the mount wires selection (D-C353-11).
- D-C353-5 No snackbar: the shells take no snack
  parameter; notices stay on the diagnostics path.
- D-C353-6 No IME: narrow bottom bars always show.
- D-C353-7 No system-bars padding: macOS window chrome
  is traffic lights + menu bar.
- D-C353-8 Elevation dropped: no `tonalElevation` /
  `shadowElevation` equivalent, no in-tree `.shadow`
  precedent.
- D-C353-9 M3 rail / bar built from buttons with the
  56×32 pill indicator (no AppKit `NavigationRail` /
  `NavigationBar`).
- D-C353-10 `isWide`: mount derives it from window
  width ≥ 680pt (Android `Root.kt:302`).
- D-C353-11 Mount (OPEN, §7).
- D-C353-12 VERIFY (first Xcode build): six SF Symbol
  names, `UnevenRoundedRectangle` (macOS 14 target —
  available), the `LinearGradient` rim border, the notch
  `Path`, the chevron `Canvas`.
- D-C353-13 R1 not consumed (§6).
- D-C353-14 R2 consumed (CRT store + overlay move);
  R3 / R4 not consumed by the shells (§6).
- D-C353-15 Account Hub rework verified-already
  (cycle 345, §3).

## §10 — Scope negatives

No `setMovement`, no forward/back path, no pad, no
joystick, no iOS code, no base-seed touch, no
WORK-QUEUE claim, no live-socket tests, no world
viewport, no `TODO` / `FIXME`. No Xcode compile —
Apple proof pending. No Swift test file (no test target
exists — established precedent).

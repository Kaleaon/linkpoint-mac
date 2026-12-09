# NavChrome geometry, 4 new packs — macOS parity spec (mirror cycle 348)

Target: the NavChrome branches of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106), remote Android head `d7557524`.
The LAST bounded piece of the rest of `a60b1d1c` (after theme
data c337, movement prefs/joystick c338, D261 AO c339,
ChatLogStore c340, SavedAccountProfiles c341,
InventoryShoppingToolsUi c342, PresenceAndLogsUi c343,
QuickPrefsDrawer c344, Account Hub c345, dispatch W1–W4
c346, chrome/mounts W5–W9 c347). Scope: the
ThemedToolChrome / WorldChatBar-geometry /
AdaptiveSplitCockpit NavChrome branches ONLY.

## §1. Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (`/tmp/c348-compare.json`,
  STATUS 200, 46 files): `ThemedToolChrome.kt` +127/−17,
  `WorldChatBar.kt` +19/−8, `AdaptiveSplitCockpit.kt` +3/−2.
  Patches extracted to `/tmp/c348-navchrome-patches.txt`.
- Blobs at `d7557524`, SHA-verified locally this cycle
  (recomputed `blob <len>\0` SHA-1 == API sha):
  `ThemedToolChrome.kt` `f86fefbb7ee86699b50aa080eaae02a036cfdd96`
  (43,596 B, 890 lines), `WorldChatBar.kt`
  `dabd1dbf0232af6ea1257951e0f556826eb9c3a0` (31,681 B, 741
  lines), `AdaptiveSplitCockpit.kt`
  `d4f62ae97b5deae72e54ecd61844ef66b0b26285` (5,225 B, 122
  lines). Tree at `d7557524`: 761 entries, NOT truncated.
  (The brief's `f86fefbb` / `dabd1dbf` pins are 8-char
  prefixes — the full shas above are the ones that work;
  a truncated sha 422s on the blobs API, the s900 lesson.)
- `Theme.kt` (`caef82d7…`, SHA-verified) read for the slot
  map: surfaceContainerLowest = surfLowest,
  surfaceContainerLow = surfLow, surfaceContainer =
  surfDefault, surfaceContainerHigh = surfHigh,
  surfaceContainerHighest = surfHighest (Theme.kt:174–178).

## §2. Scope — what is in, what is already covered, what is not

IN (this leg — the diff hunks, nothing else):
- The 4 NEW NavChrome branches in all three files:
  PIP_BOY, STARGATE_COMMAND, LIQUID_GLASS, M3_EXPRESSIVE.
- The CHANGED values on existing branches in the diff:
  chat-bar border BOTTOM_TERMINAL 1dp → 1.25dp and unfocused
  alpha 0.55 → 0.65; chat container alpha 0.90 → 0.92
  (BOTTOM_TERMINAL); ORBITAL_HUD chat container alpha
  0.88 → 0.90; the new `elevatedChrome` boolean
  (BOTTOM_DOCK / ORBITAL_HUD / LIQUID_GLASS / M3_EXPRESSIVE
  → tonal 6dp / shadow 8dp).
- `WorldChatBar` tonal elevation (4dp for BOTTOM_DOCK /
  ORBITAL_HUD, else 0) — UNCHANGED by the diff, carried
  verbatim so the chat-bar model is complete.

ALREADY COVERED (not re-mirrored):
- Cycle 337: the 4 new packs' enum cases + pack geometry
  (`MacLayoutPacks` pipBoy / stargateCommand / liquidGlass /
  m3Expressive, corner radii, fonts, spacing).
- Cycle 347 (W9): `WorldChatBar.onMessageSent` + the
  focus-clear on a made send (`DockedLocalChatView`) — the
  chat-bar functions here carry geometry ONLY.
- `MacTheme.swift` already carries `onColorFor` (the
  matched on-colour rule from `ThemedToolChrome.kt`,
  1440e2c4) — reused, not re-landed.

NOT IN SCOPE (recorded, not faked):
- The 8 pre-existing chrome VALUES in each switch are
  carried verbatim from the same d7557524 blobs SOLELY to
  make the Swift switches exhaustive. They are not
  re-mirrored work: no earlier cycle ported these three
  files' geometry at all.
- The old-chrome panel branch BODIES (LCARS elbow, Metro
  tile, Art Deco rail, Press masthead, Orbital badge,
  Compact header) are view layouts, not geometry — the
  views do not exist on macOS yet. Only the NEW branch
  bodies' distinguishing geometry is modelled, as data
  (`MacToolPanelHeaderStyle` + constants, §7).
- `ThemedSectionTitle` gains no new-pack case in the diff.
- `WorldChatBar`'s range-accent switch (SAY/SHOUT/WHISPER)
  is not NavChrome.

## §3. Slot map (D-C348-1)

Android `ColorScheme` → `MacResolvedTheme`, from
`Theme.kt:174–178` + `MacThemeBuilder` (identical formulas
on both sides — `surfaceLow = blend(bg, surf, 0.55)`,
`surfaceHigh = surf2`, `surfaceHighest = blend(surf2, ink,
0.08/0.10)`):

| Android | macOS |
|---|---|
| `background` | `theme.background` |
| `surface` | `theme.surface` |
| `surfaceContainer` | `theme.surface` |
| `surfaceContainerLow` | `theme.surfaceLow` |
| `surfaceContainerHigh` | `theme.surface2` (= `surfaceHigh`) |
| `onSurface` | `theme.ink` |
| `onSurfaceVariant` | `theme.ink2` |
| `primary` / `secondary` | `theme.primary` / `theme.secondary` |
| `outlineVariant` | `theme.outlineVariant` |
| `Color.Black` | `.black` |

`MacRGB` is opaque-only, so every Android `copy(alpha = …)`
is a `MacChromeFill` (colour + alpha) applied at the SwiftUI
boundary via `.opacity(alpha)` (the MacVirtualJoystick
precedent). All alphas below are verbatim from the trunk.

## §4. `ThemedToolPanel` geometry

### §4.1 Header colours — `panelHeaderColors(chrome:accent:theme:)`

| Chrome | bg | fg |
|---|---|---|
| LCARS_SPLIT_FRAME | accent (α1) | `activeAccentForeground(accent)` |
| BOTTOM_TERMINAL, PIP_BOY | blend(background, accent, 0.14) | `ensureMinContrast(accent, bg)` |
| STARGATE_COMMAND | blend(surfaceLow, accent, 0.14) | `ensureMinContrast(accent, bg)` |
| ORBITAL_HUD, LIQUID_GLASS | blend(surface2, accent, 0.10) | `ensureMinContrast(ink, bg)` |
| M3_EXPRESSIVE | surface2 | `ensureMinContrast(ink, bg)` |
| TOP_PIVOT | surface | `ensureMinContrast(ink, bg)` |
| BOTTOM_DOCK | surface2 | `ensureMinContrast(ink, bg)` |
| LEFT_RAIL, BOTTOM_EDITORIAL, COMPACT_DOCK | surface | `ensureMinContrast(ink, bg)` |

`activeAccentForeground` = `bestOnColor(container: accent,
preferred: theme.onColorFor(accent:), alternate: theme.ink,
minRatio: 4.5)` — the `MacTheme.swift` `onColorFor` rule.
All fg values meet WCAG ≥ 4.5:1 against their bg (vectors
Part B, dark + light test themes, all 12 chromes).

### §4.2 Shape — `panelShape(chrome:pack:)`

| Chrome | Shape |
|---|---|
| TOP_PIVOT | rectangle |
| LCARS_SPLIT_FRAME | asymmetric 24 / 10 / 24 / 10 (topLeading, topTrailing, bottomLeading, bottomTrailing) |
| BOTTOM_TERMINAL, PIP_BOY | uniform 2 |
| BOTTOM_EDITORIAL | uniform 2 |
| LEFT_RAIL, STARGATE_COMMAND | uniform 6 |
| ORBITAL_HUD, LIQUID_GLASS, M3_EXPRESSIVE | uniform `pack.cornerLarge` |
| COMPACT_DOCK | uniform `pack.cornerMedium` |
| BOTTOM_DOCK | uniform `pack.cornerLarge` |

### §4.3 Container fill — `panelContainerFill(chrome:theme:)`

| Chrome | Fill |
|---|---|
| LCARS_SPLIT_FRAME | black α0.94 |
| BOTTOM_TERMINAL, PIP_BOY | background α0.95 |
| STARGATE_COMMAND | surfaceLow α0.95 |
| TOP_PIVOT | surface α0.97 |
| ORBITAL_HUD | surface2 α0.89 |
| LIQUID_GLASS | surface2 α0.85 |
| M3_EXPRESSIVE | surface2 α0.96 |
| COMPACT_DOCK | surface α0.94 |
| BOTTOM_DOCK | surface2 α0.92 |
| LEFT_RAIL, BOTTOM_EDITORIAL | surface α0.96 |

### §4.4 Border — `panelBorder(chrome:accent:theme:)` (nil = none)

| Chrome | Width | Colour |
|---|---|---|
| BOTTOM_TERMINAL | 1 | accent α0.70 |
| PIP_BOY | 1.5 | accent α0.85 |
| STARGATE_COMMAND | 1.25 | accent α0.65 |
| ORBITAL_HUD | 1 | accent α0.48 |
| LIQUID_GLASS | 1 | ink α0.24 |
| M3_EXPRESSIVE | 1 | outlineVariant α0.50 |
| COMPACT_DOCK | 0.75 | outlineVariant α0.65 |
| LEFT_RAIL, BOTTOM_EDITORIAL | 1 | outlineVariant α1 |
| BOTTOM_DOCK | 1 | outlineVariant α0.55 |
| LCARS_SPLIT_FRAME, TOP_PIVOT | — | nil |

### §4.5 Elevation — `panelIsElevated(chrome:)`

True ONLY for BOTTOM_DOCK, ORBITAL_HUD, LIQUID_GLASS,
M3_EXPRESSIVE → tonal 6pt / shadow 8pt; all others 0 / 0.

## §5. `ThemedHudChip` geometry

### §5.1 Colours — `hudChipColors(active:accent:chrome:theme:)`

- ACTIVE (any chrome): bg = accent (α1); fg =
  `activeAccentForeground(accent)`.
- INACTIVE LCARS: fg = `ensureMinContrast(accent, black)`,
  bg = black.
- INACTIVE BOTTOM_TERMINAL, PIP_BOY: fg =
  `ensureMinContrast(accent, background)`, bg = background.
- INACTIVE STARGATE_COMMAND: fg = `ensureMinContrast(ink,
  surfaceLow)`, bg = surfaceLow.
- INACTIVE else: fg = `ensureMinContrast(ink, surface2)`,
  bg = surface2.

### §5.2 Shape — `hudChipShape(chrome:pack:)`

TOP_PIVOT rectangle; LCARS_SPLIT_FRAME / ORBITAL_HUD /
BOTTOM_DOCK / LIQUID_GLASS / M3_EXPRESSIVE uniform 999
(pill); BOTTOM_TERMINAL / PIP_BOY uniform 2; LEFT_RAIL /
BOTTOM_EDITORIAL / STARGATE_COMMAND uniform 4; COMPACT_DOCK
uniform 8.

### §5.3 Background — `hudChipBackground(active:accent:chrome:theme:)`

Active: opaque accent. Inactive: LCARS black α0.85;
BOTTOM_TERMINAL / PIP_BOY background α0.88;
STARGATE_COMMAND surfaceLow α0.88; LIQUID_GLASS surface2
α0.78; ORBITAL_HUD surface2 α0.82; else surface2 α0.86.

### §5.4 Border — `hudChipBorder(active:accent:chrome:theme:)`

| Chrome | Width | Active | Inactive |
|---|---|---|---|
| BOTTOM_TERMINAL | 1 | accent | outlineVariant |
| PIP_BOY | 1.5 | accent | accent α0.55 |
| STARGATE_COMMAND | 1.25 | accent | outlineVariant |
| ORBITAL_HUD | 1 | accent | outlineVariant |
| LIQUID_GLASS | 1 | accent | ink α0.22 |
| M3_EXPRESSIVE | 1 | accent | outlineVariant |
| LCARS_SPLIT_FRAME | 1.5 | accent (always) | accent (always) |
| LEFT_RAIL, BOTTOM_EDITORIAL | 1 | outlineVariant | outlineVariant |
| COMPACT_DOCK | 0.75 | accent | outlineVariant |
| BOTTOM_DOCK | 1 | accent | outlineVariant |
| TOP_PIVOT | — | nil | nil |

## §6. `WorldChatBar` geometry

### §6.1 Input shape — `chatBarInputShape(chrome:pack:)`

TOP_PIVOT rectangle; LCARS asymmetric 20 / 10 / 20 / 10;
BOTTOM_TERMINAL / BOTTOM_EDITORIAL / PIP_BOY uniform 2;
STARGATE_COMMAND uniform 4; LEFT_RAIL uniform 6;
ORBITAL_HUD / LIQUID_GLASS uniform 999; COMPACT_DOCK
uniform `pack.cornerMedium`; BOTTOM_DOCK / M3_EXPRESSIVE
uniform `pack.cornerLarge`.

### §6.2 Feed shape — `chatBarFeedShape(chrome:pack:)`

TOP_PIVOT rectangle; BOTTOM_TERMINAL / BOTTOM_EDITORIAL /
PIP_BOY uniform 2; STARGATE_COMMAND uniform 4; LCARS
asymmetric 16 / 8 / 8 / 8; LIQUID_GLASS uniform 24;
M3_EXPRESSIVE uniform 20; else (LEFT_RAIL, ORBITAL_HUD,
COMPACT_DOCK, BOTTOM_DOCK) uniform `pack.cornerMedium`.

### §6.3 Container fill — `chatBarContainerFill(chrome:theme:)`

LCARS black α0.88; BOTTOM_TERMINAL / PIP_BOY background
α0.92; STARGATE_COMMAND surfaceLow α0.92; LIQUID_GLASS
surface2 α0.80; ORBITAL_HUD / M3_EXPRESSIVE surface2
α0.90; else surface α0.90.

### §6.4 Border — `chatBarBorder(chrome:theme:focused:)`

Width is focus-independent (`chatBarBorderWidth`):
BOTTOM_TERMINAL / PIP_BOY / STARGATE_COMMAND 1.25;
LCARS 1.5; all others 1. Focused: primary α1 for every
chrome. Unfocused: BOTTOM_TERMINAL / PIP_BOY primary
α0.65; STARGATE_COMMAND primary α0.55; LCARS secondary
α0.70; LIQUID_GLASS ink α0.24; ORBITAL_HUD / M3_EXPRESSIVE
primary α0.45; else outlineVariant α0.75.

### §6.5 Tonal elevation — `chatBarTonalElevation(chrome:)`

4pt for BOTTOM_DOCK / ORBITAL_HUD, else 0 (unchanged by
a60b1d1c — carried verbatim).

## §7. `AdaptiveSplitCockpit` header background

`splitCockpitHeaderBackground(chrome:theme:)`: LCARS →
surface; BOTTOM_TERMINAL / PIP_BOY → background;
ORBITAL_HUD / LIQUID_GLASS / M3_EXPRESSIVE → surface2;
STARGATE_COMMAND → surfaceLow; else (TOP_PIVOT, LEFT_RAIL,
BOTTOM_EDITORIAL, COMPACT_DOCK, BOTTOM_DOCK) → surfaceLow.

## §8. New branch-body geometry (`MacToolPanelHeaderStyle`)

Only the NEW bodies' distinguishing numbers are modelled:

- PIP_BOY: `.terminal(pipBoyTopRule: true)` — 2pt accent
  rule above the header row (`pipBoyTopRuleHeight = 2`).
- STARGATE_COMMAND: `.stargate` — chevron lock segment
  14×6, corner 2; header band accent α0.14; title
  uppercase, tracking 1.4, bold; subtitle uppercase;
  divider 1.25pt, accent α0.55; content padding 12, spacing 8.
- M3_EXPRESSIVE: `.polished(m3AccentPill: true)` — 4×22
  accent pill (corner 999) + 10pt gap before the title;
  title bold.
- BOTTOM_DOCK / LIQUID_GLASS: `.polished(m3AccentPill:
  false)`. All other chromes map to their kind
  (`.lcars`, `.terminal(false)`, `.topPivot`, `.leftRail`,
  `.bottomEditorial`, `.orbital`, `.compact`).

## §9. Decisions (D-C348-*)

- D-C348-1 SLOT MAP: the `Theme.kt:174–178` ladder is
  mirrored exactly (surfaceContainerLow = surfaceLow,
  surfaceContainer = surface, surfaceContainerHigh =
  surface2) — no invented token, no collapsed rungs.
  STARGATE's surfaceLow is genuinely distinct from
  BOTTOM_TERMINAL's background (vectors Part B asserts
  the bgs differ on both test themes).
- D-C348-2 EXHAUSTIVENESS: the 8 old-chrome values are
  carried verbatim from the d7557524 blobs to make the
  Swift switches exhaustive; they are not claimed as
  newly-mirrored work. The old-chrome branch BODIES stay
  unported (view layouts, no macOS views exist yet).
- D-C348-3 ALPHA AS DATA: `MacChromeFill` (colour +
  alpha) + `MacChromeBorder` (width + fill), applied via
  `.opacity(alpha)` at the view boundary — `MacRGB` is
  opaque-only and must not gain an alpha channel for one
  leg.
- D-C348-4 SHAPES AS DATA: `MacPanelShape` (rectangle /
  uniform / asymmetric) so the vectors can assert radii
  exactly; the view renders `.uniform(999)` as a capsule
  and `.asymmetric` as `UnevenRoundedRectangle` (first
  use lands with the views — no precedent in-tree yet).
- D-C348-5 CHIP ACTIVE BG: `hudChipBackground` takes the
  accent explicitly — the active bg is the opaque accent
  from `hudChipColors`, never `theme.primary` (the first
  draft wrote `theme.primary` here; caught before commit).
- D-C348-6 SCOPE NEGATIVES: no `onMessageSent` (cycle
  347), no `setMovement`, no forward/back path, no
  `TODO`/`FIXME`, no hardcoded palette hex in the geometry
  file — all asserted by vectors Part D.

## §10. Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it
adds pure chrome geometry values; there is no live
forward/back path on macOS today (no viewport, no dispatch
loop, no prior `setMovement` call site), and none is
added. When the world view lands, forward/back will MOVE
via the cycle-346 dispatch adapter.

## §11. Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model
(`MacWorldMovementPadModel`) already observes the
cycle-338 store and resets joystick state to NEUTRAL on
EVERY movement-style change from any path. A layout-pack
change does not alter the stick's meaning (its fwd/turn
channels are pack-independent), and the geometry values
here are pure — they cannot hold a stale stick.

## §12. Verification

- Android source re-verified from SHA-matched d7557524
  blobs (§1); compare JSON STATUS 200, 46 files.
- Independent Python re-implementation
  (`/tmp/c348-vectors.py`, run via stdin precedent — kept
  in /tmp as scratch, not a per-cycle file): **210/210
  PASS** — Part A structural extraction (107 checks: every
  row of every numeric table regex-matched against the
  Swift file), Part B contrast math (86 checks: header +
  chip fg ≥ 4.5:1 on dark + light test themes, all 12
  chromes, plus twin/sharing rules), Part C constants (11),
  Part D scope negatives (6).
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

## §13. Pending / not claimed

- The world viewport itself (the mount point) — still
  missing on macOS and iOS alike. B346-1–B346-4 — base
  follow-ups.
- The old-chrome panel branch BODIES as SwiftUI views
  (LCARS elbow, Metro tile, Art Deco rail, Press masthead,
  Orbital badge, Compact header) + the new-branch bodies
  (Stargate chevron band, M3 pill, Pip-Boy top rule) —
  specified as data here, views not built.
- First Xcode build: `MacNavChromeGeometry`'s
  `UnevenRoundedRectangle` rendering of `.asymmetric`,
  the `.uniform(999)` capsule mapping, `Color.opacity`
  on `MacChromeFill.swiftUIColor`.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` files
  (38/40/41/49/65/68/79/134/147) are pre-existing strays
  from earlier cycles — left untracked, not committed here.

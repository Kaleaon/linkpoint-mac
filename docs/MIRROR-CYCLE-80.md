# Mirror cycle 80 — macOS: theme catalogue delta (30 palettes × 8 packs)

**Target:** theme system re-verification / delta mirror against the CURRENT
reference — Android trunk main `9caf359c` (takeover repair, keeps Joe's
Studio push `e71692c4`) and linkpoint-pc `8cbce1f3` (theme system, 24×6).
**Result: LANDED** — remote `d17fa4e9` (local `0d932d4`, tree `1f40e5b0`,
parent `09dd66e1` re-read fresh before pushing; remote head + tree
re-verified after pushing). The macOS theme catalogue grows 24×6 = 144
to 30×8 = 240, matching Android trunk verbatim.

## What the re-verification found

The cycle-35 piece (landed at `972afb26`) was intact and correct against
its own reference (`4c7ea6f7`): the 24 shared palettes match Android
`9caf359c` token-for-token (0 diffs in keys, names, light flags, notes,
all 23 tokens each), the 6 shared layout packs match geometry-for-geometry,
the builder/contrast math is unchanged since `4c7ea6f7`, Prefs keys and
defaults (`palette`/`layout`, `ink`/`polished`) are unchanged, and the
picker/persistence surface is intact.

The reference itself had grown since cycle 35, all in Joe's Studio push
`e71692c4` (Dec 2, 16:42 CST; kept by the takeover repair `9caf359c`):

- **+6 palettes:** `cyberv` (Cyber Violet), `phosphor` (Phosphor Matrix),
  `obsidian_copper` (Obsidian Copper), `celestial` (Celestial Sapphire),
  `frost` (Nordic Frost, light), `parchment` (Parchment Warm, light).
- **+2 layout packs:** `orbital` (Orbital HUD, `ORBITAL_HUD`, corners
  14/20/26, border 1, uppercase, spacing 10, tracking 1.0, headline
  Bold) and `compact` (Compact Dock, `COMPACT_DOCK`, corners 6/10/14,
  border 0.75, spacing 8, tracking 0.2, headline SemiBold).
- **Family partition:** `cyberv` + `phosphor` → Terminal & Neon;
  `obsidian_copper` → Console & Amber; `celestial` → Metal & Jewel;
  `frost` + `parchment` are light → Daylight.
- Android's `ThemeAndLayoutTest` now asserts 30 palettes, 8 packs,
  8 distinct chromes, and a 240-combination matrix.

## What landed here (this commit)

- `Linkpoint/MacPalettes.swift` — the 6 palettes, token-for-token from
  Android `9caf359c` (inserted in Android order, after `solarpunk`);
  family sets updated; header comment 24 → 30.
- `Linkpoint/MacLayoutPacks.swift` — `orbitalHud` + `compactDock`
  `MacNavChrome` cases; `orbital` + `compact` packs verbatim;
  `headlineWeight` now Bold for `.orbitalHud` (Android `typographyFor`);
  header comments 6 → 8 packs.
- `Linkpoint/AppearanceSettings.swift` — wireframe schematics for the
  two new chromes, translated from Android's `LayoutWireframePreview`
  (orbital frame corner 9, canopy + capsule dock; compact frame corner
  3, ultra-slim dock); footer text "6 Android landed" → "8 Android
  landed". The combinations footer already computes from the
  catalogues, so it now reads 30 × 8 = 240 with no edit.
- `Linkpoint/MacTheme.swift` — header comment only (144 → 240
  combinations) plus the 1440e2c4 deferral note; the builder is
  UNCHANGED (see below).
- `Linkpoint/LinkpointApp.swift` — one comment line (6×24 → 8×30).
- No new files, no pbxproj changes (all edits are in existing files);
  no base-seed touch; no iOS code.

## What was deliberately NOT landed (PR #7 follow-up)

Android `1440e2c4` ("Theme compliance for Dec features") changed the
theme builder, not the tokens:

1. `buildLinkpointExtraColors` now enforces ok/warn/info/badge to
   ≥3.0:1 chrome against a THIRD surface, surf2
   (`surfaceContainerHigh`), via a `statusToken` helper. The macOS
   builder still enforces vs bg + surf only.
2. `ThemedToolChrome.kt` now resolves accent-matched on-colours
   (`onColorFor`) for HUD chips / LCARS panel titles. macOS has no
   `ThemedToolChrome` port at all.

Per the cycle-80 scope guard, both are a **PR #7 follow-up — do NOT
land this cycle**. Measured size of the deferred delta (cycle-80
vectors, Part D, under the current macOS builder, 240 combinations):
status vs surfaceContainerHigh below 2.95 — ok 94/240 (worst 1.86),
warn 31/240 (worst 2.44), info 24/240 (worst 2.44), badge 102/240
(worst 1.86). The raw-token numbers from the brief are pinned:
aero pri vs bg = 2.11, solarpunk pri vs bg = 2.49 — the raw tokens are
unchanged in Android trunk (`1440e2c4` touched no palette file); the
builder already lifts resolved pri to ≥3.0 chrome on both platforms.

Note for the coordinator: linkpoint-pc `8cbce1f3` ports the system at
24×6 (its reference was the pre-Studio Android). macOS now matches
Android trunk (30×8); PC is one catalogue delta behind macOS — a PC
follow-up, not a macOS one.

## Verification (cycle-80 vectors, fixed file)

`hidden_files/cycle74-macos-vectors.py` (Apple goal) — **7719 passed,
0 failed**, run against Android `9caf359c` blobs fetched via the GitHub
API (full 40-char SHAs: Palettes `e90a24e0…`, LayoutPacks `a8072abe…`,
Theme `eee4f31e…`, ColorContrast `47279c60…`, AppearancePicker
`d313aaad…`, ThemeAndLayoutTest `f41be548…`):

- Part A: 30/30 palettes verbatim (keys, names, light, notes, 23 tokens
  each); all 24 cycle-35 originals preserved; all 6 Studio palettes
  present.
- Part B: 8/8 packs verbatim (geometry, chrome, fonts, spacing,
  tracking); 8 distinct chromes; headline weights incl. orbital Bold.
- Part C: 240-combination WCAG matrix under the transliterated
  `MacThemeBuilder` — text 4.45 / chrome 2.95, void rule, polarity —
  all pass.
- Part D: 1440e2c4 delta measured (above), deferral pinned in
  `MacTheme.swift`.
- Parts E–F: store + persistence pins, app wiring (store, environment,
  `preferredColorScheme`, Settings pane, LoginView theme), wireframes
  for all eight chromes.
- Part G: OpenSim probe HTTP 404 (grid listening on 127.0.0.1:9000).
- Part H [c79] secondary check: **VERIFIED** — macOS
  `MacWorldAccessibility.swift:344-345` has
  `let priority: Float = (index > 0 ? 10 : 0) + frontViewZ` with the
  "Child prims outrank the root" comment, and the traversal sort is
  row → left → higher priority first — the corrected [c79] direction,
  not the backwards one. No re-land. (Minor: its `HudRenderer.kt:249`
  / `:256` line pins predate the [c79] re-numbering to 247/261;
  comment-only, left alone.)

## Honest limits

- No Xcode compile, no Mac run — Apple proof pending (first-build pins
  stand). The landing is source-verified only, like every macOS mirror
  landing before it.
- No live theming leg (no device; the picker has never been opened on
  a Mac).
- Disk 53 GB, below the 55 GB floor — source-only work, no downloads.
- Landed as remote `d17fa4e9` (local `0d932d4`, tree `1f40e5b0`); the
  follow-up commit recording the sha is the cycle's close-out commit.

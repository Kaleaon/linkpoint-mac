# Layout packs + theme support — macOS

**Date:** 2026-12-01 ~12:45–13:15 CST (mirror cycle 35)
**Target:** layout packs + theme support, LANDED in
Kaleaon/Linkpoint-Android remote main `4c7ea6f7` (11:56 CST,
+2988/−312, 19 files): new `theme/LayoutPacks.kt` (216),
`theme/ColorContrast.kt` (149), `ui/AppearancePicker.kt` (416),
`Theme.kt` rework, `Root.kt` theme application, restyles of
LoginScreen, MapScreen, MoreScreens, PeopleScreens, WorldScreen,
ChatScreen, ErrorRecoveryComponents, TeleportCrystalHero/ModalSheet,
Prefs keys, MainActivity/ViewerHost wiring, `ThemeAndLayoutTest.kt`.
**Core:** none — the target is pure shell theming; no base-side
export exists or is needed. base-seed NOT touched (U-67 in flight;
Session 2 flag blocks base-seed ops). No WORK-QUEUE claim.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha in
`docs/MIRROR-CYCLE-35.md`).

## §1 — Android pins (what was mirrored)

| Android source (at `4c7ea6f7`) | macOS port |
|---|---|
| `theme/ColorContrast.kt` — WCAG 2.1 luminance / contrast / blend / `ensureMinContrast` / `ensureMinContrastAgainstBoth` / `bestOnColor`, 16-step binary search | `Linkpoint/MacColorContrast.swift` — line-for-line on `MacRGB` (Double channels, opaque) |
| `theme/Palettes.kt` — 24 palettes, 23 tokens each | `Linkpoint/MacPalettes.swift` — token-for-token (vectors Part A) |
| `theme/LayoutPacks.kt` — 6 packs, `NavChrome` (6 cases), `shapesFor` / `typographyFor`, `PaletteFamily` + `family()` | `Linkpoint/MacLayoutPacks.swift` — geometry-for-geometry (vectors Part B); `MacPaletteFamily` + `macPaletteFamily(of:)` in `MacPalettes.swift` |
| `theme/Theme.kt` — `buildLinkpointColorScheme` / `buildLinkpointExtraColors` (M3 slots + extra tokens, WCAG enforcement, LCARS void) | `Linkpoint/MacTheme.swift` — `MacThemeBuilder.build` + `MacResolvedTheme` (same slots, same blends, same thresholds; no M3 `ColorScheme` exists on macOS) |
| `data/Prefs.kt` — palette key default `"ink"`, layout key default `"polished"` | `MacAppearanceSettings.viewerDefaults` — same two defaults |
| `ui/AppearancePicker.kt` — bottom-sheet picker: layout tile grid + family chip filter + palette rows with 5 swatches | `Linkpoint/AppearanceSettings.swift` — Settings APPEARANCE pane (see §5) |
| `ThemeAndLayoutTest.kt` — 24×6 matrix, WCAG 4.5/3.0, void, polarity, family partition | `hidden_files/test-vectors/cycle35-macos-theme-vectors.py` Part C — same matrix, same thresholds (4.45/2.95 float tolerance) |

## §2 — Surface table

| Piece | File | What it holds |
|---|---|---|
| WCAG math | `Linkpoint/MacColorContrast.swift` | `MacRGB` (opaque sRGB, `argb:` init + `argbToken`), `MacColorContrast` (luminance, contrast ratio, blend, ensure/both/bestOn, 16-step search) |
| Palettes | `Linkpoint/MacPalettes.swift` | `MacPaletteDef` + `MacPalettes.all` (24, verbatim) + `requiredTokens` (23) + `MacPaletteFamily` + `macPaletteFamily(of:)` |
| Layout packs | `Linkpoint/MacLayoutPacks.swift` | `MacNavChrome` (6), `MacPackFont` (sans/mono/serif → `Font.Design`), `MacLayoutPack` (corners, border, void, uppercase, fonts, spacing, tracking, headline weight) + `MacLayoutPacks.all` (6) + `byKey` |
| Resolved theme + store | `Linkpoint/MacTheme.swift` | `MacResolvedTheme` (40 slots + `isLight` + SwiftUI `Color` accessors), `MacThemeBuilder.build`, `MacAppearanceSettings` (Codable), `MacAppearanceStore` (per-account `appearance.json`) |
| Settings pane | `Linkpoint/AppearanceSettings.swift` | `AppearanceSettingsView` (layout radio group + wireframe previews, family segmented filter, palette radio group with 5 swatches, reset) |
| App wiring | `Linkpoint/LinkpointApp.swift` | App-level `appearanceStore`; `.environmentObject` + `.preferredColorScheme` on the main window group; account follow in the login `onChange`; Settings APPEARANCE pane (12th) |
| Login application | `Linkpoint/LoginView.swift` | `@EnvironmentObject` store; `.background(resolved.backgroundColor)` + `.tint(resolved.primaryColor)` |
| Project | `Linkpoint.xcodeproj/project.pbxproj` | 5 files added (build files `…60/62/64/66/68`, file refs `…61/63/65/67/69`; fresh ids, verified unused before minting) |

## §3 — Decisions

- **D-THEME-1 — mirror the landed 6 × 24, not the brief's 9 × 37.**
  The cycle-35 brief named "9 layout packs × 37 colour packs = 333
  combinations" from linkpoint-design. The landed Android code has
  6 packs × 24 palettes = 144 combinations, and the design doc §7
  itself says "24+ Ktheme palettes" without enumerating a 25th–37th
  in the app. No 13 further palettes exist in the landed code to
  mirror, and inventing them would violate the brief's own "do NOT
  invent a pack/theme" rule. The 144-combination matrix is what
  Android verified; macOS verifies the same 144.
- **D-THEME-2 — the 3 missing layout packs are catch-up, not
  invention (O-THEME-2).** Design §7 names 9 packs (Ink Terminal,
  LCARS Console, Metro Tiles, Frutiger Aero, Art Deco, Press,
  Modern Glass, Material3, Cyberpunk). Android landed 6 — polished
  (= Modern Glass), terminal (= Ink Terminal), lcars (= LCARS
  Console / LCARS), metro (= Metro Tiles), rule_rail
  (= Art Deco), press (= Press). Frutiger Aero, Material3, and
  Cyberpunk have no landed geometry or chrome enum value on any
  platform; their corner radii, chrome, and typography are
  undefined until Android — or the design doc — defines them. The
  pane says so in its footer.
- **D219 — canonical layout display names (mirror cycle 152,
  Android 8a5f81cc).** Design D219 settles the canonical JSON
  short forms (Metro, Pip-Boy, Terminal, LCARS) and renames the
  D186 leftover "Rule & Rail" to "Art Deco". On macOS that is
  exactly two renames in `MacLayoutPacks.swift`: `lcars` "Sweep
  Console" → "LCARS", `rule_rail` "Rule & Rail" → "Art Deco";
  Terminal and Metro were already canonical. Keys are stable
  identifiers and unchanged, so stored `appearance.json`
  choices keep resolving. "Pip-Boy" has no layout-pack surface
  on Android — it appears only in the D219 test's doc comment
  as a design-doc short form, with no pack, key, or enum value
  behind it — so there is nothing to rename for it on macOS;
  inventing a Pip-Boy pack would violate D-THEME-1.
- **D-THEME-3 — per-account file, not UserDefaults.** The choice
  lives in `Application Support/Linkpoint/Appearance/<account>/appearance.json`
  (Codable JSON, atomic write), the TextMode/Director precedent:
  the file is one the user can read, copy, or hand-edit, and two
  accounts on one Mac keep separate appearances. Signed out, the
  store holds the defaults in memory and writes nothing. The
  account directory sanitiser is the same one the other stores
  use, so an account maps to the same directory name in each.
- **D-THEME-4 — session screens are NOT restyled this cycle
  (O-THEME-4).** Android's commit restyled 8 screens; macOS has
  the login window + session view + a dozen windows, and restyling
  them all in one mirror leg would be an unreviewable chunk. This
  leg lands the engine (contrast + palettes + packs + builder),
  the picker, the persistence, the app-level colour scheme, and
  the login application. Per-screen restyle follows one screen at
  a time, reading `MacAppearanceStore.resolved`.
- **D-THEME-5 — the picker is a Settings pane, not a sheet.**
  Android's picker is a ModalBottomSheet (touch, swipe to
  dismiss). macOS has no sheets for this: the picker is the 12th
  pane of the menu-bar Settings window (⌘,), a resizable desktop
  window. Family filter is a segmented Picker (arrow keys, no
  scrolling chip row); layout + palette selection are radio-group
  Pickers (arrow keys move, Space/Return selects, Tab moves on).
  Selection applies immediately and persists per account.
- **D-THEME-6 — no Xcode here, no compile proof.** The Swift is
  written to compile (balance-checked, pbxproj-validated, vectors
  transliterate the pure logic exactly), but no Xcode exists on
  this VM. First-Xcode-build pins are O-THEME-1 (below).

## §4 — Verification

`hidden_files/test-vectors/cycle35-macos-theme-vectors.py` —
**4822/4822 checks pass**: Part A palette byte-equality (24
palettes × name/light/note/23 tokens vs the Android source);
Part B layout-pack geometry equality (6 packs × all fields);
Part C the 144-combination WCAG matrix (same assertions as
Android's `ThemeAndLayoutTest`: 4.45 text / 2.95 chrome, void
pure-black + forced dark, polarity, family partition); Part D
store pins (defaults, per-account dir, `appearance.json`,
setAccount guard, sanitiser, atomic write, no UserDefaults);
Part E app-wiring pins (store, environment, preferredColorScheme,
pane, account follow, login background + tint, radio/segmented
pickers, reset, all six wireframe chromes); Part F OpenSim leg
(grid answering HTTP 404 on 127.0.0.1:9000).
`hidden_files/test-vectors/cycle35-macos-check.py` — **65 Swift
files, 0 balance errors; 152/152 unique pbxproj ids, 0 duplicated,
0 dangling, 0 unreferenced; 130 Sources entries == files on disk.**

Two harness fixes during the run, both in the vectors script, not
faked: the palette token regex missed uppercase token names
(`priC`/`onpriC`) and the outer match consumed the last tuple's
closing paren (`gnd2`) — the source was right in both cases.

## §5 — macOS parameters

Mouse + keyboard first throughout: Tab order through the pane,
arrow keys in the radio groups and the segmented family filter,
Return/Space selects, Escape closes the Settings window (standard
macOS). No touch targets, no safe areas, no sheets — a resizable
desktop window pane. The menu bar carries the Settings window;
the app has no iOS-style Preferences screen. Per-account data
lives in the sandboxed container's Application Support (allowed
without an entitlement — the diagnostics precedent); no
entitlement changed. The login window is the only screen that
takes the theme this cycle (background + tint); the session view
reads the same store when its restyle lands (O-THEME-4).

## §6 — Open items

- **O-THEME-1 — first Xcode build pins:** `preferredColorScheme`
  on the WindowGroup's content, `@EnvironmentObject` injection
  into `LoginView`, the `Canvas` wireframe drawing calls
  (`context.fill` / `context.stroke` with `Path(roundedRect:)`),
  `Picker(...).pickerStyle(.radioGroup)` inside a `Form` section,
  and whether the grouped `Form` lets the login background show
  through (the `.background` on `NavigationSplitView` is a visual
  pin, recorded in `LoginView.swift`).
- **O-THEME-2 — 3 unlanded layout packs:** Frutiger Aero,
  Material3, Cyberpunk — no geometry on any platform; land when
  Android (or the design doc) defines them.
- **O-THEME-3 — palette count 24 vs the brief's 37:** if 13
  further Ktheme palettes are meant to be in the app, Android
  must name them first; macOS mirrors the landed catalogue.
- **O-THEME-4 — per-screen restyle:** SessionView and the other
  windows still use system colours; restyle one screen at a time
  off `MacAppearanceStore.resolved`.
- **O-THEME-5 — live leg:** pick a light palette (e.g. Paper &
  Ink) and a dark one, confirm the login window recolours and the
  colour scheme flips — needs a Mac with Xcode (Joe-gated).

## Cycle 80 addendum (Dec 2, 2026 — re-verification / delta mirror)

Re-verified against Android trunk `9caf359c` + pc `8cbce1f3`. The
cycle-35 piece was intact (24 shared palettes verbatim, 0 diffs); the
reference had grown in Joe's Studio push `e71692c4`, so this cycle
landed the catalogue delta verbatim: +6 palettes (cyberv, phosphor,
obsidian_copper, celestial, frost, parchment) and +2 packs (orbital,
compact) — 24×6 = 144 → **30×8 = 240** combinations. Family sets,
orbital-Bold headline weight, and the two wireframe schematics landed
with them. Full record: `docs/MIRROR-CYCLE-80.md`; vectors 7719/0 in
the Apple goal's `hidden_files/cycle74-macos-vectors.py`.

- **O-THEME-2 (updated):** still 3 unlanded design-doc packs
  (Frutiger Aero, Material3, Cyberpunk); orbital + compact are
  Android's own additions, not design-doc packs.
- **O-THEME-3 (updated):** palette count is now 30 vs the brief's
  37 — 7 further Ktheme palettes, if meant to be in the app, still
  need Android to name them first.
- **O-THEME-6 (new) — 1440e2c4 / PR #7 follow-up:** Android
  `1440e2c4` enforces status tokens (ok/warn/info/badge) vs a third
  surface (surf2) and adds matched on-colours in ThemedToolChrome.
  Intentionally NOT landed here (cycle-80 scope guard); measured
  deferred delta — ok 94/240, warn 31/240, info 24/240, badge
  102/240 below 2.95 vs surfaceContainerHigh under the current
  builder. Land with the PR #7 follow-up.

## Cycle 115 addendum (Dec 3, 2026 — collapsible preset groups)

Android `c3c5a6e0` (mirror cycle 115) makes the appearance
picker's colour-preset groups collapsible: all groups start
minimized, an Expand all / Minimize all toggle, an
always-visible active-preset summary strip (five swatches
bg/surf/pri/sec/sec2 + "Active: <name>"), and per-group
headers with taglines, "$count presets" badges, active-pack
badges and preview swatches while minimized. macOS
translates it to native `DisclosureGroup`s in the
APPEARANCE pane (`AppearanceSettings.swift` — in place,
no new file): same default-minimized rule, same group
order (Terminal & Neon, Console & Amber, Metal & Jewel,
Daylight), same verbatim taglines (`MacPaletteFamily.tagline`),
same preview rule (active pack's five tokens for the
active group, first six packs' `pri` otherwise). Full
record: `docs/MIRROR-CYCLE-115.md`; spec in
`docs/COLLAPSIBLE-PRESET-GROUPS-MACOS.md`; vectors Part AF
in the Apple goal's `hidden_files/cycle74-macos-vectors.py`.

- **D115-1 — DisclosureGroup, not a custom expander:**
  keyboard accessible, VoiceOver announces
  expanded/collapsed, animates natively — the macOS form
  of Android's `AnimatedVisibility` + chevron + semantics.
- **D115-2 — Same default-minimized rule:** `@State
  private var expandedGroups: Set<MacPaletteFamily> = []`.
- **D115-3 — Same group order, same filter shape:** the
  segmented family filter is retained; All renders all
  four groups, a selected family just that group.
- **D115-4 — Same summary strip, same swatches.**
- **D115-5 — Same header contents, same preview rule.**
- **D-115-1 — Native chevron, not ExpandLess/ExpandMore:**
  the DisclosureGroup draws its own chevron.
- **D-115-2 — @State, not persisted:** the expanded set is
  transient UI state, not an appearance choice (O115-1).
- **D-115-3 — No haptics, no touch wording:** "Tap any
  preset group below to expand" becomes "Expand a preset
  group below".
- **O115-1 (new) — Persist expanded groups?** A deliberate
  product call if Joe wants the expanded set remembered
  across launches (per-account appearance file).
- **O115-2 (new) — iOS twin:** the iOS leg mirrors the
  same trunk commit into its own shell.

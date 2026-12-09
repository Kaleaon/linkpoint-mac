# Mirror cycle 370 (macOS) — theme data (Android 853f4c00 UI-shell half, bounded piece)

Target: Android 2.0.5 landing `853f4c00`
(`853f4c00de4f3b547d96b8634549550af847167a`, parent
`d7557524`, 2026-12-09T19:39:31Z, "feat(materials):
enable depth culling and correct sky dome clipping") —
THEME-DATA piece only. Cycle 369 landed the
materials/renderer half on mac (remote `2082921b`).
The UI-shell half's ClassicAppShells /
LiquidGlassShaders / SkinNativeControls + screen deltas
are DESIGN-GATED and NOT this cycle (O370-1 below).

Remote macOS head at cycle start: `2082921b`
(full `2082921b295059f8af964aa70ee2ea45ff04ca87`,
tree `49f0113beb76e8eb4f770885d0b805d7578147d1`,
"Mirror cycle 369 (macOS): record-fill — remote sha
e65ce059, tree a9af27eb"), verified fresh via the
branches API + the commit API at cycle start. Local
mac-seed HEAD is `56011dc` (same message; the
API-recreated twin of the same content) with the
identical tree `49f0113b…` — local parent tree ==
remote head tree, so the push gate holds.

## Android source (verified this cycle, not trusted from the brief)

- Commit read via `gh.py` (`GH_LIMIT=1000000`):
  43 files, parents `['d7557524…']`, message matches
  the brief.
- Theme hunks extracted from the commit patches
  (`/tmp/c370-theme-patches.txt` — working copy, not
  committed): `Prefs.kt` +4, `LayoutPacks.kt` +128/−9,
  `Palettes.kt` +5, `Theme.kt` +5,
  `ThemeAndLayoutTest.kt` +27/−13.
- Full files blob-fetched at `853f4c00`:
  `LayoutPacks.kt` (492 lines, 12 featured combos),
  `ThemeAndLayoutTest.kt` (427 lines). The parent
  `d7557524` `LayoutPacks.kt` was also fetched: 6
  featured combos there, so the 853f4c00 list is
  6 + 6 new (5 classic skins + Zune Metro).

## What landed (macOS, this cycle)

- `Linkpoint/MacPalettes.swift` — +5 palettes, 51→56:
  winamp_classic, aero_aurora, xmb_wave,
  win95_classic, aqua_pinstripe. All 115 token hex
  values (5 × 23) machine-checked against the
  Android patch rows. Family sets updated:
  winamp_classic → Terminal & Neon, aero_aurora →
  Console & Amber, xmb_wave falls through to Metal &
  Jewel, win95_classic + aqua_pinstripe are light →
  Daylight. Partition now 17/13/13/13, matching
  Android's `ThemeAndLayoutTest` exactly.
- `Linkpoint/MacLayoutPacks.swift` — +5 packs, 12→17:
  WINAMP/winamp, WIN95/win95, FRUTIGER_AERO/
  frutiger_aero, PSP_XMB/psp_xmb, MAC_AQUA/mac_aqua;
  +5 `MacNavChrome` cases; LIQUID_GLASS subtitle →
  "Frosted refractive AGSL glass capsules, specular
  rims & HUD lenses"; NEW `supportsGlassEffects`
  predicate (LIQUID_GLASS, FRUTIGER_AERO, MAC_AQUA,
  ORBITAL_HUD, BOTTOM_DOCK, PSP_XMB); headline-weight
  rule updated (PSP_XMB light; WINAMP_CLASSIC +
  WIN95_CLASSIC bold; FRUTIGER_AERO + MAC_AQUA
  semibold). Every corner/border/spacing/tracking
  value machine-checked against the landed Android
  defs. Frutiger Aero now has landed geometry — the
  O-THEME-2 remainder is Material3 + Cyberpunk only.
- `Linkpoint/MacTheme.swift` —
  `MacAppearanceSettings.glassEffectsEnabled`
  (default true, Android `Prefs.glass_effects_enabled`)
  + `MacAppearanceStore.setGlassEffectsEnabled(_:)`,
  mirroring the `crtEffectsEnabled` pattern.
  `Theme.kt`'s `LocalGlassEffectsEnabled` +
  `LinkpointTheme(glassEffectsEnabled:)` has no macOS
  CompositionLocal analogue; the per-account store
  field is the carrier. Counts in comments updated:
  56 × 17 = 952 combinations.
- `Linkpoint/AppearanceSettings.swift` — glass toggle
  in the menu-bar Settings window (keyboard-first),
  shown only while the active pack's chrome supports
  glass effects (same conditional-section pattern as
  the CRT toggle). Footer updated: 17 packs offered,
  2 unlanded (Material3, Cyberpunk).
- `Linkpoint/MacAppearancePicker.swift` —
  `MacFeaturedDesignCombos.all` 6→12, in Android
  order: liquid_glass_light moved to the top, +
  metro_zune_hd, winamp_classic_combo, win95_desktop,
  frutiger_aero_glass, psp_xmb_wave, mac_aqua_gel.
- `Linkpoint/MacThemeAndLayoutTestVectors.swift`
  (new) — `checkAll() -> [String]`, V1–V7 mirroring
  the `ThemeAndLayoutTest` deltas: counts 56/17,
  new-palette name/key/spot-hex, 23 tokens each,
  family partition 17/13/13/13, new-pack geometry +
  headline weights, glass predicate set, 12 combos
  resolving, glass default true.
- `Linkpoint.xcodeproj/project.pbxproj` — the new
  file added (ID 16B, next free after 16A; the
  pre-existing ...12E shared-ID defect is untouched).

## Verification (actually run)

- Swift balance scanner (`vectors.py`
  `swift_balance`, the fixed Apple script, imported
  and called directly): 0 errors on all six touched
  Swift files.
- Python mirror of the vectors (inline, this
  cycle): all 115 new-palette token hex values match
  the Android patch rows; family partition
  17/13/13/13 recomputed from the edited files;
  all 35 new-pack geometry values match the landed
  Android defs (corners, borders, spacing, tracking
  — the five tracking "FAIL"s in the first run were
  a check-script regex bug, `1.1f` vs `1.1.dp`;
  direct grep confirms Android 1.1 / 0.0 / 0.2 /
  0.45 / 0.15 = mac 1.1 / 0.0 / 0.2 / 0.45 / 0.15);
  all 12 featured combos match Android order/keys.
- pbxproj referential validation: the new file
  exactly once as PBXBuildFile, PBXFileReference,
  group child, and Sources entry; braces/parens
  balanced; 266/266 Swift files on disk referenced.
  The ...12E shared-ID defect (AdaptiveQuality.swift
  + ChatModernisationSessionAdapter.swift) is
  pre-existing and unchanged (10 occurrences).
- Local OpenSim check: `http://127.0.0.1:9000/`
  answers HTTP 404 = grid listening (record only —
  no live leg claimed; theme data is unit-testable).
- No live-socket MockGrid tests. No Xcode here —
  Apple proof pending.
- No forward/back dispatch touched; no movement
  state read or written.

## Honest gaps (carried, not hidden)

- O370-1 — DESIGN-GATED, NOT THIS CYCLE:
  ClassicAppShells.kt (+1216), LiquidGlassShaders.kt
  (+719), SkinNativeControls.kt (+927) + the screen
  deltas (DesignPackShells, LoginScreen, MoreScreens,
  PeopleScreens, Root, SettingsThemeStyle,
  WorldChatBar, WorldDiagnosticsPanel,
  AccessibleControls, ThemedToolChrome,
  AdaptiveSplitCockpit, ViewerHost). No design
  contract exists for them — design lands first per
  Joe's rule. The glass toggle + predicate land now
  as the preference surface; the glass-capable views
  that read the flag come with the shells piece.
- O370-2 — No call site reads `glassEffectsEnabled`
  yet (see above); the flag is stored + toggleable
  and defaults on, same as Android's pref before its
  consumers landed.
- O370-3 — The 56 × 17 WCAG matrix (952 combos) is
  not re-run here: `MacThemeBuilder` already carries
  it and the cycle-35 vectors assert it; the new
  palettes' raw tokens are verbatim Android values,
  and the builder's contrast enforcement is
  token-agnostic. First Xcode run should execute
  `MacThemeAndLayoutTestVectors.checkAll()` +
  the matrix.
- O370-4 — pbxproj ...12E shared-ID defect still
  open (AdaptiveQuality.swift +
  ChatModernisationSessionAdapter.swift share one
  fileRef id); the new file does not collide with
  it. Fix queued as a small bounded macOS piece.
- O370-5 — O-THEME-2 remainder is now Material3 +
  Cyberpunk only (Frutiger Aero landed this cycle);
  O-THEME-3 (10 remaining mkPal keys) unchanged.
- O370-6 — Untracked `docs/MIRROR-CYCLE-*.md`
  (134, 147, 355, 356, 38, 40, 41, 49, 65, 68, 79)
  and `hidden_files/c351/`–`c354/` pre-date this
  cycle and are NOT included in this commit — left
  for the coordinator/loop to reconcile, not swept
  into a theme-data landing.

## Push

- Local commit: `Mirror cycle 370 (macOS): theme data — 5 classic palettes + 5 layout packs + glass toggle (Android 853f4c00)`
- Remote head re-read fresh immediately before
  pushing: `2082921b…` (tree `49f0113b…` == local
  parent tree). Pushed via the PAT + Git Database
  API route (`api_push_linkpoint_mac.py` + PATCH
  ref). Remote commit:
  `a4143a99ef8859bf58d0bb2d66e11ffca5111382`.
- Post-push readback: remote tree
  `7c185d2e72e387492a88882d6147b48aefbb967a` == local
  tree; parent `2082921b…` (the pre-push head);
  8 files (6 modified + 2 added, listed above);
  remote main now `a4143a99…`. Verified fresh via
  the commit API + branches API after the PATCH.

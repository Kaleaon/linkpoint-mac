# Mirror cycle 35 — macOS: layout packs + theme support

**Date:** 2026-12-01 ~12:45–13:15 CST
**Target:** layout packs + theme support, LANDED in
Kaleaon/Linkpoint-Android remote main `4c7ea6f7` (11:56 CST,
+2988/−312, 19 files).
**Core:** none — pure shell theming; no base-side export exists or
is needed. base-seed NOT touched (U-67 in flight; Session 2 flag
blocks base-seed ops). NO WORK-QUEUE claim.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Lock

Apple session 386 complete 12:44 CST (U-66 landing verification);
no loop session in flight at cycle start (~12:45 CST). mac-seed
tree was CLEAN at start (HEAD `56daa54`, tree `907e6f42` ==
remote `75e6e603`). Shared Apple STATE.md NOT edited (the iOS
subagent owns it); this note + `docs/LAYOUT-PACKS-THEME-MACOS.md`
are the macOS cycle record. Disk 53 GB free at start (BELOW the
55 GB floor; source-only work, no downloads — 53 GB at push time,
no change by this cycle).

## What landed

- `Linkpoint/MacColorContrast.swift` (new) — line-for-line port of
  Android's `ColorContrast.kt`: `MacRGB` (opaque sRGB, `argb:` init)
  + `MacColorContrast` (luminance, contrast ratio, blend,
  `ensureMinContrast` / `ensureMinContrastAgainstBoth` /
  `bestOnColor`, 16-step binary search). Framework-free so the
  vectors harness can transliterate it exactly.
- `Linkpoint/MacPalettes.swift` (new) — `MacPaletteDef` +
  `MacPalettes.all`: all 24 palettes, token-for-token from Android's
  `Palettes.kt` (key, name, light, note, all 23 tokens) +
  `requiredTokens` + `MacPaletteFamily` + `macPaletteFamily(of:)`
  (same rules as Android's `family()`).
- `Linkpoint/MacLayoutPacks.swift` (new) — `MacNavChrome` (6 cases),
  `MacPackFont` (sans/mono/serif → `Font.Design`), `MacLayoutPack`
  (corners, border, void, uppercase, fonts, spacing, tracking,
  headline weight by Android's `typographyFor` rule) +
  `MacLayoutPacks.all`: all 6 packs, geometry-for-geometry.
- `Linkpoint/MacTheme.swift` (new) — `MacResolvedTheme` (40 slots +
  `isLight` + SwiftUI `Color` accessors) + `MacThemeBuilder.build`
  (Android's `buildLinkpointColorScheme` /
  `buildLinkpointExtraColors` slot-for-slot, same blends, same
  WCAG enforcement, same LCARS void) + `MacAppearanceSettings`
  (Codable; defaults palette `"ink"`, layout `"polished"` — the
  Android Prefs defaults) + `MacAppearanceStore` (per-account
  `appearance.json` under
  `Application Support/Linkpoint/Appearance/<account>/`, atomic
  write, same account sanitiser as the other stores).
- `Linkpoint/AppearanceSettings.swift` (new) —
  `AppearanceSettingsView`: the Settings APPEARANCE pane (12th) —
  layout radio-group Picker with the six wireframe schematics
  (SwiftUI Canvas), family segmented filter (All / Terminal /
  Console / Metal / Daylight), palette radio-group Picker (five
  token swatches + name + note + light/dark mark), reset button.
  Keyboard-first: arrow keys, Space/Return, Tab order, Escape
  closes (standard macOS).
- `Linkpoint/LinkpointApp.swift` — app-level `appearanceStore`;
  `.environmentObject` + `.preferredColorScheme` (from
  `resolved.isLight`) on the main window group; account follow in
  the login `onChange`; Settings APPEARANCE pane.
- `Linkpoint/LoginView.swift` — `@EnvironmentObject` store;
  `.background(resolved.backgroundColor)` +
  `.tint(resolved.primaryColor)` on the login window.
- `Linkpoint.xcodeproj/project.pbxproj` — the five files added
  (build files `…60/62/64/66/68`, file refs `…61/63/65/67/69`;
  fresh ids, verified unused before minting).
- `docs/LAYOUT-PACKS-THEME-MACOS.md` (new parity spec: §1 Android
  pins, §2 surface table, §3 decisions D-THEME-1–6, §4 vectors,
  §5 macOS parameters, §6 open items O-THEME-1–5) + this note
  (`docs/MIRROR-CYCLE-35.md`).
- README status paragraph (cycle-35 theme support).

## Deliberately NOT done

- No 9 × 37 catalogue (D-THEME-1): the brief's "9 layout packs ×
  37 colour packs = 333 combinations" does not match the landed
  Android code (6 × 24 = 144). macOS mirrors the landed 144 and
  records the gap — it does not invent 3 packs or 13 palettes.
- No Frutiger Aero / Material3 / Cyberpunk packs (D-THEME-2 /
  O-THEME-2): no landed geometry on any platform; catch-up until
  Android or the design doc defines them.
- No session-screen restyle (D-THEME-4 / O-THEME-4): Android
  restyled 8 screens; macOS restyles one screen at a time off
  `MacAppearanceStore.resolved`, starting with the login window
  this cycle.
- No entitlement change: Appearance files live in the sandboxed
  container's Application Support (allowed without an
  entitlement) — recorded, not silently widened.
- No live leg (O-THEME-5): picking a palette and watching the
  login window recolour needs a Mac with Xcode (Joe-gated).

## Verification

- Test vectors:
  `hidden_files/test-vectors/cycle35-macos-theme-vectors.py` —
  **4822/4822 checks pass**: Part A palette byte-equality (24
  palettes × name/light/note/23 tokens vs the Android source);
  Part B layout-pack geometry equality (6 packs × all fields);
  Part C the 144-combination WCAG matrix (same assertions as
  Android's `ThemeAndLayoutTest`: 4.45 text / 2.95 chrome, void
  pure-black + forced dark, polarity, family partition); Part D
  store pins; Part E app-wiring pins; Part F OpenSim leg (grid
  answering HTTP 404 on 127.0.0.1:9000). Two harness fixes during
  the run, both in the vectors script, not faked: the token regex
  missed uppercase names (`priC`/`onpriC`) and the outer match
  consumed the last tuple's closing paren (`gnd2`) — the source
  was right in both cases.
- Balance + pbxproj:
  `hidden_files/test-vectors/cycle35-macos-check.py` —
  65 Swift files, 0 errors; 152/152 unique ids, 0 duplicated, 0
  dangling, 0 unreferenced; 130 Sources entries == files on disk.
- Local OpenSim answering (HTTP 404 = grid listening). Disk 53 GB
  free at push time (BELOW the 55 GB floor; no downloads by this
  cycle — source-only, ~55 KB).

## Push

- Code commit: local `cb1e029`, tree `ad3e4ceb`, remote
  `06a99a05c82da857cedcaeca38360ecedc2e6cd5` (tree `ad3e4ceb` ==
  local tree, parent `75e6e603` — the remote head re-read into a
  variable immediately before pushing).
- Record commit (this note + spec + README): local `6c98959`,
  tree `b107db98`, remote `008fcd0fe01bfe849dabe4840fb03c36097edf5a`
  (tree `b107db98` == local tree, parent is the code commit;
  remote head re-read into a variable immediately before pushing,
  remote tree verified == local parent tree `907e6f42` before
  pushing; the ref was PATCHed, 200; head + tree re-verified after).

## PENDING (honest, not faked)

First Xcode build (O-THEME-1 pins: `preferredColorScheme` on the
WindowGroup content, `@EnvironmentObject` injection into
`LoginView`, the `Canvas` wireframe calls, radio-group Pickers
inside a `Form` section, whether the grouped `Form` lets the
login background show through); the 3 unlanded layout packs
(O-THEME-2); the palette-count question (O-THEME-3); per-screen
restyle (O-THEME-4); the live recolour leg on a Mac
(O-THEME-5). Apple-side status UNVERIFIED-ON-APPLE.

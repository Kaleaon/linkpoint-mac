# Design D206 (W1) palettes — macOS

- **Cycle:** 157 (coordinator run, Dec 5, 2026 ~01:53 CST)
- **Source:** design D206, ported from Android remote main
  `d8dc1da7ba5d803f1a5c897e03e6e81037e1f941` (tree `69a6a7f8`,
  parent `8a5f81cc`), "feat(theme): port design D206 (W1)
  warn-on-surf2 lift + pri escapes" (2 files, Palettes.kt +8/−8,
  ThemeAndLayoutTest.kt +52/−0). Values verified from the
  `Palettes.kt` patch at that ref via the GitHub API, not from
  the brief alone.
- **Result: LANDED** in `Linkpoint/MacPalettes.swift` (see
  `docs/MIRROR-CYCLE-157.md` for the push chain).

## What D206 is

Design D206 lifted `warn`/`sec2`/`info` together on 7 palettes so
raw warn-on-surf2 reaches >= 4.55:1 (before: nouveau 2.36, calm
2.50, forest 3.70, rose 4.27, slatec 3.42, slateg 3.93,
solarpunk 1.40 — after: 4.55–4.58), and folded in the D127
aero/solarpunk `pri` escapes (pri darkened, onpri white; aero
pri-vs-bg 2.11 → 4.89, solarpunk 2.49 → 5.01). 25 token updates
across 8 palettes, copied verbatim from `docs/index.html`
PALETTES post-D206 values.

## The 25 values (ARGB, post-D206)

| Palette | Token | Value |
|---|---|---|
| aero | pri | 0xFF12729F |
| aero | onpri | 0xFFFFFFFF |
| nouveau | sec2 | 0xFF8C502F |
| nouveau | info | 0xFF8C502F |
| nouveau | warn | 0xFF8C502F |
| calm | sec2 | 0xFF506E87 |
| calm | info | 0xFF506E87 |
| calm | warn | 0xFF506E87 |
| forest | sec2 | 0xFFA4B99D |
| forest | info | 0xFFA4B99D |
| forest | warn | 0xFFA4B99D |
| rose | sec2 | 0xFFCDB0B0 |
| rose | info | 0xFFCDB0B0 |
| rose | warn | 0xFFCDB0B0 |
| slatec | sec2 | 0xFF92BCCB |
| slatec | info | 0xFF92BCCB |
| slatec | warn | 0xFF92BCCB |
| slateg | sec2 | 0xFFACB7C1 |
| slateg | info | 0xFFACB7C1 |
| slateg | warn | 0xFFACB7C1 |
| solarpunk | pri | 0xFF1D7B43 |
| solarpunk | onpri | 0xFFFFFFFF |
| solarpunk | sec2 | 0xFF90630D |
| solarpunk | info | 0xFF90630D |
| solarpunk | warn | 0xFF90630D |

Keys / palette ids are UNCHANGED; values only. All 8 palettes and
all 25 tokens exist in the macOS model (`MacPalettes.swift`,
23-token `MacPaletteDef`) — nothing was invented, nothing is
missing. The macOS pre-D206 values they replace:

- aero pri 0xFF39B6F0 → 0xFF12729F, onpri 0xFF173A52 → 0xFFFFFFFF
- nouveau sec2/info/warn 0xFFC57C52 → 0xFF8C502F
- calm sec2/info/warn 0xFF7D9AB2 → 0xFF506E87
- forest sec2/info/warn 0xFF8FA886 → 0xFFA4B99D
- rose sec2/info/warn 0xFFC9A9A9 → 0xFFCDB0B0
- slatec sec2/info/warn 0xFF6BA5B8 → 0xFF92BCCB
- slateg sec2/info/warn 0xFF9DAAB6 → 0xFFACB7C1
- solarpunk pri 0xFF38B56A → 0xFF1D7B43, onpri 0xFF1E3A27 →
  0xFFFFFFFF, sec2/info/warn 0xFFF2C46C → 0xFF90630D

## Contrast bars (recomputed independently in the vectors harness)

Using the same WCAG 2.1 math as `MacColorContrast.swift`
(`contrastRatio` over sRGB relative luminance), from the landed
values:

- warn-on-surf2 >= 4.55:1 on all 7 lifted palettes — nouveau
  4.554, calm 4.557, forest 4.561, rose 4.580, slatec 4.561,
  slateg 4.570, solarpunk 4.552. (Margins are thin — 0.002 to
  0.030 above the bar — because D206's bar is 4.55 and the
  values are the design's own; a later re-sync must not drift
  them down.)
- pri-vs-bg >= 4.5:1 (WCAG AA text) on aero (4.893) and
  solarpunk (5.012).

The vectors harness pins all 25 values plus both bars
(R58 in the fixed Apple `vectors.py`:
`run_r58_macos_d206` / `run_r58_landed`).

## onwarn — recorded gap, same as Android

`onwarn` is NOT expressible on macOS either: the macOS palette
model carries the same 23 tokens as Android's `PaletteDef`
(bg, surf, surf2, ink, ink2, pri, onpri, priC, onpriC, sec,
onsec, sec2, bdg, onbdg, info, outv, ok, err, warn, sky1, sky2,
gnd, gnd2) and no `onwarn` token. No token was invented. If a
future design or base change adds an onwarn token, it lands
here as a value update, not as a new invention.

## macOS parameters (translation, not a copy)

This is a values-only palette port: no input handling, no window
management, no menu-bar or entitlements surface is touched, so
there is nothing iOS-specific to translate and nothing to copy.
The palette values themselves are platform-independent design
data; the macOS shell consumes them through `MacTheme` /
SwiftUI exactly as before. D206's Grid Console parts have no
macOS surface (same as Android: no console log screen).

## Incidental fix in the same file (cycle 157)

While editing `MacPalettes.swift`, a latent cycle-80 defect was
found and fixed: the 6 cycle-80 palettes (cyberv, phosphor,
obsidian_copper, celestial, frost, parchment) had been appended
inside the `requiredTokens: [String]` literal instead of `all`
— a Swift type error (`all` held 24 palettes, not the
documented 30) that no Xcode compile has ever caught and the
regex-based vectors harness could not see. They are moved back
into `all` here, values untouched; `requiredTokens` is again
exactly the 23 token strings. See `docs/MIRROR-CYCLE-157.md`.

# Mirror cycle 478 (macOS) — design-token contract

Target: Android PR #235 design-token codegen, merge
`5de466d5ae702ff5bda145c8d09c8c7206f090e1` (read via PAT gh.py,
GH_LIMIT=10000000, 20 files +5739/-543). Semantics: checked-in
canonical linkpoint-design snapshot (13 packs + 43 palettes, 7
explicit M3 tonal surface tokens each), deterministic codegen of
immutable catalogues, parity verify in check/CI, zero runtime
deps, extensions separate (8 packs + 19 palettes = 21x62=1302),
aliases (pipboy->pipboy_green; art_deco->rule_rail,
modern_glass->liquid_glass, material3->m3_expressive, sweep,
tiles, glass, rules), explicit surfaces win unless forceVoid
(LCARS void preserved), surfaceContainerHigh replaces surf2,
blend fallbacks, sRGB tint/shade lerp. Disk 66 GB.
UNVERIFIED-ON-APPLE. Shared Apple STATE.md append-only note.

## Landed (macOS translation, token contract not generated copies)

- `MacDesignTokenPolicy.swift`: canonical 43+13 key lists,
  extension 19+8 lists, alias tables, normalised resolve
  (trim+lowercase — Android defect not copied), isCanonical,
  catalogue audit, `MacSurfaceTokens`/`MacResolvedSurfaces` with
  Android surface precedence verbatim (explicit > blend,
  void overrides, containerHigh = surf2 third surface).
- Measured gap pinned: mac registers 56 palettes (37 canonical
  + 19 extension) and 17 packs (9 + 8); missing exactly PR
  #235's additions — vaporwave, retro_os, cassette, bauhaus,
  midcentury, vaulttec; swiss, brutalist, skeuomorph,
  cyberpunk — nothing undeclared.
- `MacDesignTokenPolicyTestVectors.swift` pinned vectors;
  pbxproj registered (IDs ...236/...237, no duplicate defs).
- Credited prior macOS: cycle 35 palettes/packs/theme/contrast
  (blend already sRGB — #235 aligned Android to it), cycle 370
  classic skins, cycle 477 badge contrast.

## Defects recorded not copied

- Android resolveKey: no trim/lowercase (" pipboy " misses).
- metro explicit surfaceContainerLow 0xFF0F0F0F / surfaceBright
  0xFF1F1F1F break its blue tonal ramp — upstream canonical-data
  suspect, fix in linkpoint-design, not silently here.
- Stale 56x17 test pin after 62x21 move (cycle 477 note).

## Catch-up queued

- Land 6 canonical palettes + 4 canonical packs as data with
  shells (swiss/brutalist/skeuomorph/cyberpunk chrome in mac
  parameters: menu-bar/multi-window/mouse+keyboard), canonical
  snapshot + Xcode parity phase, rule_rail 0pt corners, press
  serif body, lcars/metro/pipboy_green/paper hex reconciliation,
  explicit surface tokens on canonical palettes + MacTheme wiring.
- Earlier queue stands (#182 radar markers, #304, #259, etc).

## Verification

swift_balance ([], 0) x2 via fixed Apple vectors.py import;
python mirror PASS (counts, missing/undeclared audit, surface
precedence, sRGB tint); pbxproj duplicate-def scan clean;
git diff --check clean. No Xcode/swiftc: UNVERIFIED-ON-APPLE,
vectors pinned not executed.

Landed: linkpoint-mac main `8c9399f2d417d1ecb467ab9ec346db62bfb09858`
(parent 9c15d00e, tree 0fe6ebdf == local, PATCH 200, readback
verified, tmp ref deleted 404-confirmed; includes cycle-477
record-fill lines).

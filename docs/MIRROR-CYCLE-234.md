# Mirror cycle 234 — D220 palette presets (macOS)

Design D220 (W11, on design main 06aa2863) — 11 palette presets ported
from Android `9e8e10e9` ("feat(theme): mint the 11 D220 palette presets
(41 Ktheme palettes)", release v2.0.0.105 "Linkpoint 2.0.1").

## What landed

- `Linkpoint/MacPalettes.swift`: 11 new PaletteDefs — cobalt, gold,
  lcars_tng, metro_cyan, metro_zune, stargate_atlantis, stargate_sg1,
  material_design, material_design_dark, liquid_glass,
  liquid_glass_dark — token values verbatim from design palettes.js
  mkPal via the landed Android defs. Catalogue 30 → 41 palettes.
  Metro display name renamed "Metro Cyan" → "Windows Phone Metro"
  (D220 Decision 2, s500 correction).
- Family partition corrected per the design FAMILIES table as landed on
  Android: forest + royalb are Console & Amber, slateg is Metal &
  Jewel (the old sets had them the other way round). Groups now
  11/9/12/9 (terminalNeon / consoleAmber / metalJewel / daylight).
- `Linkpoint/MacTheme.swift`: 41 palettes × 8 layouts = 328 combinations
  (was 30 × 8 = 240); all 41 palettes carry all 23 required tokens.
- `Linkpoint/LinkpointApp.swift`: appearance-pane comment 8 × 30 → 8 × 41.
- The 10 remaining mkPal keys (pipboy, pipboy_amber, vaporwave,
  retro_os, cassette, bauhaus, midcentury, vaulttec, lcars_blue,
  metro_magenta) are the next palette queue (likely D221/D222); do NOT
  invent them — landing them is a follow-up once Android (or the design
  doc) names them (O-THEME-3).

## Verification (parent recovery)

The cycle-234 macOS leg subagent was cancelled by the cron timeout
before it committed or reported. Its work was recovered from the
mac-seed working tree (3 modified files, uncommitted) by the parent
and landed as remote `1c8564ff` (code) + this record.

- Cross-file check (`/tmp/c234-mac-verify.py`): all 11 new defs + the
  metro rename match the iOS landing on remote Apple main `45b34c63`
  verbatim — name, light flag, all 23 token values each. The iOS leg
  verified 0 mismatches vs Android `9e8e10e9`, so this is a
  0-mismatch chain macOS → iOS → Android.
- All 41 macOS defs carry exactly 23 tokens; partition recomputed
  11/9/12/9, matching the iOS leg's recompute.
- Remote head tree verified before push: local parent tree ==
  remote head `984355ad` tree (`b42b8660`); push via the PAT Git
  Database API route (api_push + separate patch_ref, PATCH 200).

## Honest gaps

- No Xcode build — Apple proof pending (no Xcode on this VM; the
  sibling iOS leg is proven by Appetize run 159 GREEN on `45b34c63`,
  which carries the identical defs).
- The Apple vectors range for this cycle was NOT run — the leg died
  before writing it. A vectors range pinning the 41-def catalogue +
  the 11/9/12/9 partition is owed (Apple loop's).
- This record doc is parent-written; the leg's own record was lost
  to the timeout.

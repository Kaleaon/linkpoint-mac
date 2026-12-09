# Mirror cycle 337 — 10 new palettes + 4 new layout packs (macOS)

Theme data only, from Android `a60b1d1c` ("feat(viewer): add new UI
layout packs and movement preferences", parent `cea65f1a`; remote
Android main now `d7557524`, a docs-only README commit for release
v2.0.0.106 "Linkpoint 2.0.4", LIVE). The rest of `a60b1d1c`
(movement preferences, VirtualTouchJoystick, AO/presence,
ChatLogStore, SavedAccountProfiles, shopping tools,
QuickPrefsDrawer, login changes, WorldScreen rework, core
ViewerSession changes) is NOT mirrored here — queued follow-ups
for cycles 338+.

## What landed

- `Linkpoint/MacPalettes.swift`: 10 new PaletteDefs, token values
  verbatim from the landed Android defs at `a60b1d1c` (fetched via
  the gh.py contents API; blob sha
  `7c14e8c395e95dce156e04ff30721f8f3140a6f2`) — pipboy_green,
  pipboy_amber, pipboy_blue, pipboy_white, synthwave, cyber_ice,
  lcars_picard, stargate_destiny, pipboy_manual, liquid_sky.
  Catalogue 41 → 51 palettes. Family partition per Android's
  `family()` (D220 + full 51-palette parity): groups now 16/12/12/11
  (terminalNeon / consoleAmber / metalJewel / daylight); the two
  new light palettes (pipboy_manual, liquid_sky) fall through to
  Daylight. D243 values are still absent from the new Palettes.kt
  (D243 NOT landed).
- `Linkpoint/MacLayoutPacks.swift`: 4 new packs, geometry verbatim
  from the landed Android defs at `a60b1d1c` (blob sha
  `3d6acd3799498e0a8359a0214f93708bdc496a80`) — pipboy (Pip-Boy CRT
  wrist console), stargate (Stargate Command chevron console),
  liquid_glass (Liquid Glass capsule dock), m3_expressive
  (Material 3 Expressive) — each with its own new MacNavChrome
  case (PIP_BOY, STARGATE_COMMAND, LIQUID_GLASS, M3_EXPRESSIVE).
  Catalogue 8 → 12 packs. Headline weights per Android's
  `typographyFor`: PIP_BOY, STARGATE_COMMAND, M3_EXPRESSIVE bold;
  LIQUID_GLASS semibold (default arm).
- `Linkpoint/MacTheme.swift`: header comment 41 × 8 = 328 →
  51 × 12 = 612 combinations.
- `Linkpoint/AppearanceSettings.swift`: the wireframe preview's
  drawing switch is exhaustive again — 4 new schematics (notched
  top tabs + telemetry bar; 7-chevron strip + tactical frame;
  floating capsule dock; bold pill indicators), drawn from the
  packs' own Android chrome descriptions. The corner switch gains
  explicit radii for the 4 new chromes.
- `Linkpoint/LinkpointApp.swift`: appearance-pane comment
  8 × 41 → 12 × 51.

## Verification

- Cross-file check (parse + compare, run this cycle): all 51
  macOS defs match Android `a60b1d1c` Palettes.kt token-for-token
  — name, light flag, note, all 23 token values each — **0
  mismatches** (the 41 pre-existing defs were re-checked too,
  0 drift). All 51 carry exactly 23 tokens. Family partition
  recomputed 16/12/12/11 on both sides, matching Android's
  `family()` exactly.
- All 12 macOS packs match Android `a60b1d1c` LayoutPacks.kt
  field-for-field — key, name, subtitle, chrome, corners,
  border, void flag, uppercase, both fonts, spacing, tracking —
  **0 diffs** (METRO confirmed by eye: its `-0.25f` tracking
  fell outside the check regex; the mac value `-0.25` matches).
- `vectors.py` swift_balance BALANCED `([], 0)` on all 4 touched
  Swift files with code changes (via module import).
- Remote head tree verified before push: local parent tree ==
  remote head `0558ca06` tree (`7ece70a0`); push via the PAT Git
  Database API route (api_push_linkpoint_mac + separate
  patch_ref, PATCH 200). Readback confirms remote commit
  `282d9201`, tree `3857891e` == local tree, parent exactly
  `0558ca06`, 5 files.

## Honest gaps

- No Xcode build — Apple proof pending (no Xcode on this VM; the
  sibling iOS leg carries its own Appetize proof).
- The wireframe schematics for the 4 new packs are macOS
  translations of the packs' Android chrome descriptions, not
  copies of Android's preview drawing (not fetched); the corner
  radii in the preview follow the existing ~2/3-of-cornerSmall
  pattern.
- The Apple vectors range for this cycle was NOT run — a vectors
  range pinning the 51-def catalogue + the 16/12/12/11 partition
  is owed (Apple loop's).

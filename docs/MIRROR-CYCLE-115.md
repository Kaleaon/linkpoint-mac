# Mirror cycle 115 — macOS — Collapsible preset groups in the appearance picker

Cycle 115, 2026-12-03 ~16:25 CST. Target: Android `c3c5a6e0`
— "feat(ui): add collapsible preset groups to appearance
picker" (parent `6bb511b5`, tree `db5ab016`, committed
2026-12-03T22:17:08Z = 16:17:08 CST by Kaleaon; 3 files
+257/−30), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c115-ref-android/`
(commit JSON `commit-c3c5a6e0.json`,
`AppearancePicker.kt` blob `6dcb1fe6` (29,427 B),
`SettingsThemeStyle.kt` blob `ba8b27ee` (16,943 B),
`SettingsThemeStyleTest.kt` blob `e2a1a10a` (3,608 B)
— all three blob SHAs recomputed and matching the
API-reported file list; the parent blobs proving the old
lines are `parent-AppearancePicker.kt` (`bee290c6`,
21,271 B) and `parent-SettingsThemeStyle.kt`
(`4be47350`, 14,921 B), SHA-verified against the
`6bb511b5` contents API).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form.
This cycle is the COLLAPSIBLE-PRESET-GROUPS PORT: the
appearance picker's colour packs become expandable groups
that start minimized, with an Expand all / Minimize all
toggle, an always-visible active-preset summary strip, and
per-group headers with taglines, counts, active badges and
preview swatches. It does NOT touch base-seed (U-67 in
flight there; Session 2 flag stands) and makes NO
WORK-QUEUE claim. It does NOT mirror `6bb511b5` ("asset
upload workflow and render settings", 35+ files) — that
is cycle 116's target.

## Lock

Shared Apple STATE.md last marker session 544 (gate
re-verification, complete ~16:15 CST) — the lock does
not apply; this cycle proceeds and does NOT edit the
shared Apple STATE.md (the iOS leg owns it this cycle,
per precedent — avoids an append race).
Remote mac head re-read fresh at cycle start via the
GitHub API (`gh_head.py`): `3535631f`, tree `d56c4a20`
(the cycle-112 fill).

## Sync (verified before writing anything)

Local mac-seed HEAD is `03e93de` ("Mirror cycle 112: fill
record commit sha"), whose tree is `d56c4a20` —
identical to the remote head tree, verified by local
`git rev-parse` against the fresh API readback.
Working tree was clean except the known untracked
`docs/MIRROR-CYCLE-*.md` files (cycle 38/40/41/49/65/68/79
— pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it.

## What landed

The macOS collapsible-preset-groups port, in
`Linkpoint/AppearanceSettings.swift` only (in place — no
new Swift file, no pbxproj change, Sources count stays
180) + 2 new docs + 2 updated docs + vectors Part AF,
all in Kaleaon/linkpoint-mac only:

- `Linkpoint/AppearanceSettings.swift` (+206/−9) —
  `@State private var expandedGroups: Set<MacPaletteFamily>
  = []` (all groups start minimized, the trunk's
  `emptyList` default); `groupsToRender` (all four in
  PRESET_GROUP_ORDER under All, one group under a family
  filter) + `allVisibleExpanded`; an Expand all /
  Minimize all `Button` acting only on the visible
  groups; `MacActivePresetSummary` (active pack's five
  token swatches bg/surf/pri/sec/sec2 + "Active: <name>"
  + "<group> · Expand a preset group below", always
  visible); each group a native `DisclosureGroup` whose
  label is `MacPresetGroupHeader` (label, verbatim
  tagline via `MacPaletteFamily.tagline`, "$count presets"
  badge, active pack's name badge when the group holds
  it, up to 6 preview swatches while minimized — active
  pack's five tokens for the active group, first six
  packs' `pri` otherwise) and whose content is the
  existing radio-group Picker of that family's packs
  with `MacPaletteRow`. The old flat "Colour pack" Picker
  and the now-unused `filteredPalettes` are gone.
- `docs/COLLAPSIBLE-PRESET-GROUPS-MACOS.md` (new) — the
  parity spec (decisions D115-1–D115-5, divergences
  D-115-1–D-115-3, findings F115-1–F115-9, base
  follow-up BF-115-1).
- `docs/LAYOUT-PACKS-THEME-MACOS.md` — the cycle-115
  section (same decisions/divergences/findings/follow-up).
- `docs/MIRROR-CYCLE-115.md` (this file).
- `README.md` — cycle-115 sentence in the Status section.
- Vectors: fixed vectors file `cycle74-macos-vectors.py`
  extended in place with Part AF (cycle 115) — no
  per-cycle vectors file created.

## What was NOT mirrored (honest scope)

- No base work: preset groups are shell UI on both sides
  (BF-115-1 recorded only; base-seed untouched, U-67 in
  flight, NO WORK-QUEUE claim).
- No `6bb511b5` (asset upload workflow + render settings)
  — cycle 116's target, explicitly not this cycle's.
- No layout-pack change: the layout-pack radio group is
  untouched; only the colour-pack section became
  collapsible groups.
- No new palette or layout pack: the catalogue is still
  30 × 8 = 240 combinations (O-THEME-3 stands).
- No live leg: the pane still drives `preferredColorScheme`
  and the login window only (O-THEME-4 / O-THEME-5
  stand). No Xcode compile here — Apple proof pending
  (O85-1).

## Base follow-ups recorded (not landed)

BF-115-1 (preset-group behaviour belongs in the shell on
every platform; if a shared preset-group model ever lands
in base commonMain — e.g. the group order / taglines as a
shared contract — the macOS `MacPaletteFamily.tagline` +
`groupsToRender` are the shape to port). Full text in
`docs/COLLAPSIBLE-PRESET-GROUPS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AF (cycle 115). Run standalone (the exact
  Part AF code, through a throwaway harness supplying the
  file's own shared helpers — the full file still cannot run
  end-to-end, F112-8): **45 passed, 0 failed** (first run
  44/1: AF7b was my own check naming `MacPresetGroupHeader`
  where the theme-doc section names `MacPaletteFamily.tagline`
  instead — fixed in the check, not the doc or the code,
  cycle-105 precedent). Part AF adds 45 checks: trunk pins
  incl. the commit JSON + the three blob SHAs + the two
  parent blob SHAs + the trunk's new-test assertions, the
  tagline/group-order/preview-rule pins, the Swift
  DisclosureGroup / summary / header pins, balance, and
  the OpenSim leg.
- Balance: the touched Swift file is
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (AF5): 81/81, 222/222, 10/10.
- pbxproj: unchanged — no new Swift file, no id to claim;
  Sources count == Swift files on disk (180).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live appearance leg from this code (needs a Mac with
  Xcode — Joe-gated, O-THEME-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `8ef60ce`, remote `760683d55cfe24a1e5e4ba3bb321b49ce4c6d9a0`, tree
  `91fc7144eb4b4e0da3b077176c3716027c93f372` (parent = local HEAD `03e93de`, whose tree
  `d56c4a20` == remote head tree; remote head `3535631f` re-read fresh immediately before
  pushing; remote commit read back after the push: parent `3535631f`, tree `91fc7144`,
  4 files +475/−9).
- Record: this commit (docs/MIRROR-CYCLE-115.md +
  docs/COLLAPSIBLE-PRESET-GROUPS-MACOS.md +
  docs/LAYOUT-PACKS-THEME-MACOS.md + README cycle-115
  sentence) — sha filled below after its push.
- Record commit sha: 2fbd3d97d7549325c435f62b46af87c3d6d1599c

## Open items

- **O115.1 — Persist expanded groups?** If Joe wants the
  expanded set remembered across launches, it belongs in
  the per-account appearance file beside `paletteKey` /
  `layoutKey` — a deliberate product call, not a mirror
  detail. Default stays transient until then.
- **O115.2 — iOS twin.** The iOS leg mirrors the same
  trunk commit into its own shell (its own repo, its own
  parameters); this record is the macOS translation only.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

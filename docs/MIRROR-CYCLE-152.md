# Mirror cycle 152 — macOS — D219 canonical layout display names

- **Cycle:** 152 (coordinator run, Dec 4, 2026 ~23:39 CST)
- **Target:** Android remote main
  `8a5f81cc4378b427c7f1da1724f3bc825fbd562e` (tree `744ae155`,
  parent `d2b69dcf`), "feat(theme): canonical layout display
  names per design D219 (W10)" (5 files, +23/−7), plus the
  parent `d2b69dcfc6bad879376b6162e8d2c45f499ee256` (tree
  `d3ffcae3`, "fix(ci): align BugReport markdown test with
  shipped toMarkdown format", 1 file, +7/−2) as the secondary
  item.
- **Result: LANDED.**
- **Leg:** macOS only (`Kaleaon/linkpoint-mac`). No iOS code
  touched. No base-seed writes. The shared Apple STATE.md was
  NOT edited this cycle (the iOS leg owns the append; avoids
  the append race) — this doc is the macOS leg's record.

## Remote head (re-read fresh, Dec 4 ~23:45 CST)

- Remote main head: `6c56e670c5226eb9ea60c8cda0323caa6f51eaca`
  ("Mirror cycle 151: fill record push shas")
- Remote tree: `f8d89c36cd50fd96a85967fae545dd650de6f5a9`
- Local HEAD `618e6f3` tree == remote head tree — local tree is
  exactly the remote tree (parallel commits, same tree/message).
  No push was made before this cycle.

## What Android 8a5f81cc actually changed

- `LayoutPacks.kt`: `LCARS.name` "Sweep Console" → "LCARS";
  `RULE_RAIL.name` "Rule & Rail" → "Art Deco". Keys
  (`"lcars"`, `"rule_rail"`) unchanged. Comments in
  `AdaptiveSplitCockpit.kt`, `Root.kt`, `ThemedToolChrome.kt`.
- `ThemeAndLayoutTest.kt` (+16): pins LCARS/lcars, Art Deco/
  rule_rail, Terminal, Metro. Its doc comment names the four
  canonical JSON short forms "Metro, Pip-Boy, Terminal, LCARS".

## What landed in code

- `Linkpoint/MacLayoutPacks.swift` — `lcars.name` "Sweep
  Console" → "LCARS"; `ruleRail.name` "Rule & Rail" →
  "Art Deco". Keys (`"lcars"`, `"rule_rail"`) unchanged.
  Header comment updated (old "Sweep Console" parenthetical
  gone) + a D219 note: canonical short forms are the
  user-facing names, keys are stable identifiers, and the
  Appearance pane reads `pack.name`, so the rename flows to
  the picker/menu with no view change. Terminal and Metro
  were already canonical — no change.
- `docs/LAYOUT-PACKS-THEME-MACOS.md` — D-THEME-2 parenthetical
  fixed ("Sweep Console" → "LCARS") + a D219 decision bullet
  (see below).
- `README.md` — cycle-152 paragraph (additive, after the
  cycle-151 paragraph).
- No new files, so `project.pbxproj` is untouched (no new ids
  to mint, no referential check owed beyond the untouched
  file).

## Pip-Boy resolution — stated explicitly

"Pip-Boy" has NO layout-pack surface on Android and therefore
nothing to rename on macOS. Verified against the Android trunk
at 8a5f81cc (fetched via the GitHub API, blob
`d5365fc38ca5524394bd0623c5bc0726e7556e8b`): the string
"Pip-Boy" occurs exactly once in `LayoutPacks.kt` — in the
test's doc comment ("Metro, Pip-Boy, Terminal, LCARS") — and
nowhere as a pack name, key, or enum value. It is a D219
design-doc short form, not a landed pack. The four display
names the Android test actually pins are LCARS, Art Deco,
Terminal, Metro — all four now hold on macOS. Inventing a
Pip-Boy pack would violate D-THEME-1 (mirror the landed
code, do not invent). The design doc
(`NEW-VERSION-DESIGN.md`) does not define a Pip-Boy layout
pack either (its "pip" hits are all "pipeline").

## Secondary item — diagnostics markdown (d2b69dcf): CHECKED, NO CHANGE

The shipped Android format was verified from the SOURCE at
d2b69dcf, not from the brief's quote:
`core/src/main/kotlin/app/linkpoint/core/diagnostics/BugReportModels.kt`
(blob `922437a35ce78d14da79cf6207200c0a04311fd5`, 915 lines):
`:582` emits `## 3D Scene & Snapshot Attachments`, `:584`
emits `- **3D Scene Scope:** N drawn / M scene objects
captured`, `:598` emits `## Full 3D Scene Report`. The test
at d2b69dcf pins exactly those strings (`:369`, `:372`). No
`## Attached 3D Viewport Snapshot` heading is emitted
anywhere in that file — the brief's quote is confirmed
against the shipped source.

macOS: NOTHING pins a never-emitted heading on this surface,
so nothing changes. The macOS diagnostics markdown exporters
(`MacAutoBugReporter.toMarkdown` + `MacGitHubBugReportBuilder`)
emit `## Crash / Bug Summary`, `## Environment`,
`## User Notes`, `## Error Message`, `## Stack Trace`,
`## Recent Breadcrumbs` / `## Breadcrumbs`, `## Filament
Materials`, `## Telemetry` — there is NO 3D scene-attachments
section in macOS code at all: no `sceneReportMarkdown`
field, no snapshot fields, no `3D Scene Scope` line. The
cycle-151 DIAG-1..3 spec (`docs/CI65-GESTURES-POSE-
DIAGNOSTICS-MACOS.md`, `## Full 3D Scene Inventory (All
Objects: N)`) belongs to a DIFFERENT, spec-only
scene-inventory surface with no code behind it yet — it is
not the BugReport attachments surface d2b69dcf fixes, and
d2b69dcf's strings do not collide with it. No live
diagnostics leg was faked: no scene surface exists to run
one against.

## Verification

- Swift balance scan: clean on `MacLayoutPacks.swift`
  (vectors R57).
- `project.pbxproj`: untouched — no new files, no id churn.
- No Xcode compile — Apple proof pending (no Xcode here).
- No live-socket tests; local OpenSim not needed (no
  session/grid surface touched).
- Vectors: R57 tree-mode in the fixed Apple `vectors.py`
  (run_r57_macos_d219) + `--landed` (run_r57_landed).
  Full-suite baseline: the cycle-151 leg's --landed run
  stands; this cycle adds R57/R57L only.
- Disk: 61 GB free at cycle start (above the 55 GB floor);
  no downloads.

## Push chain

- Code commit: local `5a6babca7903d67fe33df28aa0a8fd2bc5f0235e` →
  remote `91066b299e290b0ed813f1c6f5b4448f3b7339ac` (tree
  `3e9cf0e2c4424ffaf110c700fb5c142b4bbf480f`, parent
  `6c56e670c5226eb9ea60c8cda0323caa6f51eaca`)
- Record commit: local `bd2b2db0cb692ec4a12127cdabdbc108f051811b` →
  remote `a64c334cd6aeaf99bdd882f85307379f6c8974ea` (tree
  `30f265f6c26aa5e9adc7f25ae0fe16274cab82d3`)
- Fill commit: local TBD → remote TBD (tree TBD)
- Parent for the code commit: remote head
  `6c56e670c5226eb9ea60c8cda0323caa6f51eaca` (re-read fresh
  immediately before pushing; local parent tree ==
  remote head tree `f8d89c36`).

## Follow-ups (recorded, not claimed)

- **B-D219-1** — "Pip-Boy" remains undefined as a layout pack
  on every platform: if D219 intends it as a fifth canonical
  display name, Android (or the design doc) must land a pack
  with geometry/chrome first; macOS mirrors then.
- **B-DIAG-1** (carried from cycle 151) — a scene-diagnostics
  markdown surface in base/macOS still does not exist; the
  DIAG-1..3 spec and the d2b69dcf attachments format are two
  different surfaces and must not be conflated when either
  lands.
- No Xcode compile, no Simulator/device login, no world-view
  HUD — unchanged standing gaps.

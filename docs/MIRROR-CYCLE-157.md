# Mirror cycle 157 — macOS — design D206 (W1) warn-on-surf2 lift + pri escapes

- **Cycle:** 157 (coordinator run, Dec 5, 2026 ~01:53 CST)
- **Target:** Android remote main
  `d8dc1da7ba5d803f1a5c897e03e6e81037e1f941` (tree `69a6a7f8`,
  parent `8a5f81cc`), "feat(theme): port design D206 (W1)
  warn-on-surf2 lift + pri escapes" (2 files, +60/−8).
- **Result: LANDED.**
- **Leg:** macOS only (`Kaleaon/linkpoint-mac`). No iOS code
  touched. No base-seed writes. The shared Apple STATE.md was
  NOT edited this cycle (the iOS leg owns the append; avoids
  the append race) — this doc is the macOS leg's record.

## Remote head (re-read fresh, Dec 5 ~02:07 CST)

- Remote main head: `ae8fcdd7b09dd35b12bb4f8edb6cb9ed053391d7`
  ("Mirror cycle 152: fill record push shas")
- Remote tree: `5093e835c495789bf3188728614e1dc059d55991`
- Local HEAD `ab82fa0d64d1572d49905387b714cfa4766cd1d0` tree ==
  remote head tree — local tree is exactly the remote tree
  (parallel commits, same tree/message). No push was made
  before this cycle.

## What Android d8dc1da7 actually changed

- `Palettes.kt` (+8/−8): 25 token values across 8 palettes —
  aero pri 0xFF39B6F0 → 0xFF12729F, onpri 0xFF173A52 →
  0xFFFFFFFF; solarpunk pri 0xFF38B56A → 0xFF1D7B43, onpri
  0xFF1E3A27 → 0xFFFFFFFF, sec2/info/warn 0xFFF2C46C →
  0xFF90630D; sec2/info/warn lifted together on nouveau
  (0xFFC57C52 → 0xFF8C502F), calm (0xFF7D9AB2 → 0xFF506E87),
  forest (0xFF8FA886 → 0xFFA4B99D), rose (0xFFC9A9A9 →
  0xFFCDB0B0), slatec (0xFF6BA5B8 → 0xFF92BCCB), slateg
  (0xFF9DAAB6 → 0xFFACB7C1). Verified from the commit's patch
  via the GitHub API (gh.py, GH_LIMIT=1000000), not from the
  brief alone.
- `ThemeAndLayoutTest.kt` (+52/−0): `d206WarnOnSurf2LiftAndPriEscapes`
  pins all 25 values plus the 4.55 warn-on-surf2 bar and the
  pri-vs-bg escapes. `onwarn` is not expressible: `PaletteDef`
  carries no onwarn token (gap, recorded).

## What landed in code

- `Linkpoint/MacPalettes.swift` — all 25 D206 token values
  applied verbatim (keys/palette ids unchanged, values only);
  header comment gains the D206 note + the onwarn gap +
  the cycle-80 misplacement fix (below). No other token in
  any palette moved: the 8 affected lines changed and the 6
  relocated lines moved, nothing else.
- `docs/D206-PALETTES-MACOS.md` — the 25-value table, the
  pre-D206 values, the recomputed contrast bars, the onwarn
  gap, the macOS-parameters note, and the misplacement fix.
- `README.md` — cycle-157 paragraph (additive, after the
  cycle-152 paragraph).
- No new Swift files, so `project.pbxproj` is untouched (no
  new ids to mint, no referential check owed beyond the
  untouched file).

## Cycle-80 misplacement — found and fixed in this cycle

While editing `MacPalettes.swift`, the 6 cycle-80 palettes
(cyberv, phosphor, obsidian_copper, celestial, frost,
parchment) were found stranded inside the `requiredTokens:
[String]` literal instead of `all` — a Swift type error:
`all` held 24 palettes, not the documented 30, and
`requiredTokens` held 23 strings plus 6 `MacPaletteDef`
values. No Xcode compile has ever run on this tree (Apple
proof pending), and the regex-based vectors harness parses
`p("..."` occurrences file-wide, so it could not see the
misplacement — the file would not have compiled in Xcode.
The six lines are moved back into `all` (order unchanged,
values untouched); `requiredTokens` is again exactly the 23
token strings. R58 pins both: `all` holds 30 palettes
including the six, and `requiredTokens` holds no `p(` calls.
This is a relocation of existing lines, not new content.

## onwarn — recorded gap, same as Android

The macOS palette model carries the same 23 tokens as
Android's `PaletteDef` and no `onwarn` token. No token was
invented. If a future design or base change adds an onwarn
token, it lands here as a value update.

## Verification

- Swift balance scan: clean on `MacPalettes.swift`
  (vectors R58).
- `project.pbxproj`: untouched — no new files, no id churn.
- No Xcode compile — Apple proof pending (no Xcode here).
- No live-socket tests; local OpenSim not needed (no
  session/grid surface touched).
- Vectors: R58 tree-mode in the fixed Apple `vectors.py`
  (run_r58_macos_d206) + `--landed` (run_r58_landed).
  Full-suite baseline: the cycle-152 leg's --landed run
  stands; this cycle adds R58/R58L only. R57L is retired by
  this cycle (README.md, one of its leg files, changed —
  the standard supersede note is in vectors.py).
- Disk: 60 GB free at cycle start (above the 55 GB floor);
  no downloads.

## Push chain

- Code commit: local `55ec8f66277d999996b18f7ca75f4dc2a38803d9` →
  remote `a715a60e7dac7192466a18d40b8640b4ebef43eb` (tree
  `6e7b1d2a7ed6d60e44e34773a30ae3d99bb3fe5b`)
- Record commit: local `d5e28bfbaeb6d3a723e2dee893ea9c956aff9a69` →
  remote `384afd9401ddfb0329f9096953eda387b5aed74e` (tree
  `b76c565f2df84b304c20b3202e2df7039b87484e`)
- Fill commit: local TBD → remote TBD (tree TBD)
- Parent for the code commit: remote head
  `ae8fcdd7b09dd35b12bb4f8edb6cb9ed053391d7` (re-read fresh
  immediately before pushing; local parent tree ==
  remote head tree `5093e835`).

## Follow-ups (recorded, not claimed)

- **B-D206-1** — the warn-on-surf2 margins are thin (4.552–
  4.580 against a 4.55 bar): a later palette re-sync must not
  drift the 7 lifted values down; R58 pins them.
- **B-D206-2** — `onwarn` remains unexpressible on macOS and
  Android alike; a design/base token addition is the only
  route to it.
- **B-C80-1** — the cycle-80 misplacement survived from Dec 2
  to this cycle because no Xcode compile has ever run and the
  harness parses file-wide: the first real Xcode build (Apple
  proof) is the backstop for this class of defect, and any
  future palette append should be re-checked by counting
  `all` (R58 does this now).
- No Xcode compile, no Simulator/device login, no world-view
  HUD — unchanged standing gaps.

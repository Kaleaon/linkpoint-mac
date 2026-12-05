# Mirror cycle 151 — macOS — CI #65 (Gestures wiring, procedural pose factoring, file-token collapse, diagnostics headings)

- **Cycle:** 151 (coordinator run, Dec 4, 2026 ~22:53 CST)
- **Target:** Android remote main
  `b5d51ec95146a749bc021709e31a1bc83cb2188a` (tree `28677c2c`,
  parent `0f7a0472`), "fix(ci): restore CI #65 — Gestures chip
  wiring, modifier-first lint, procedural pose factoring"
  (7 files, +120/−31).
- **Result: PARTIAL — 1 of 4 sub-items landed in code;
  3 spec + test vectors, catch-up.**
- **Leg:** macOS only (`Kaleaon/linkpoint-mac`). No iOS code
  touched. No base-seed writes (read-only reference; U-67 in
  flight). The stranded cycle-88 record `c40ef47` was left
  alone.

## Remote head (re-read fresh, Dec 4 ~22:57 CST)

- Remote main head: `141f9ab689823eb58b76a7615b191674fed52a6e`
  ("Mirror cycle 146: fill record push shas",
  2026-12-05T02:35:02Z)
- Remote tree: `51a6d3a4e0c9650dd65032c3472f23db2a6af6c0`
- Local HEAD `58ac96e` tree == remote head tree — local tree is
  exactly the remote tree. No push was made before this cycle.

## What landed in code

- `Linkpoint/Diagnostics.swift` — `MacBugReportStore`
  gains `sanitizeFileToken(_:)` mirroring Android's
  `BugReportSanitizer.sanitizeFileToken`
  (`BugReportModels.kt`, b5d51ec9) verbatim, including the
  b5d51ec9 line (runs of `_` collapsed to one), and
  `fileURL(forId:)` routes through it (blank → `report`
  fallback). Real report ids
  (`<epochMs>-macos-<counter>-<hex>`) contain no `_`, `/`,
  `.`, or `..`, so no stored filename changes and
  `reconcile()` is unaffected.
- `docs/CI65-GESTURES-POSE-DIAGNOSTICS-MACOS.md` — parity spec
  for all four sub-items: Gestures wiring spec (GEST-1..5,
  PANELS-launcher panel + View menu + Return/Escape,
  keyboard-first), procedural-pose factoring rule (POSE-1..5,
  exact motion constants from b5d51ec9), the landed
  `sanitizeFileToken` goldens, diagnostics heading spec
  (DIAG-1..3), and base follow-ups B-GEST-1 / B-POSE-1 /
  B-DIAG-1.
- `README.md` — cycle-151 status paragraph (additive).

## What did NOT land (catch-up, with reason)

- **Gestures wiring (Android sub-item 1):** the macOS shell has
  no Gestures sheet, no Gestures panel, no world-tool enum —
  only gesture playback via inventory
  (`MacInventorySessionAdapter.playGesture` →
  base `ViewerSession.playGesture(itemId:)` :2840) and the
  text-mode `playGestureAsset`. There is nothing to wire a chip
  into. Spec + vectors V-GEST-1..6 in the parity spec; landing
  needs the `gestures` PANELS panel + B-GEST-1 (base has no
  `activeGestures` observable).
- **Procedural-pose factoring (Android sub-item 2):** no live
  avatar rig and no renderer in the macOS shell yet; `Poser.swift`
  edits pose deltas, it never computes a pose. Base has no
  `AvatarRig` either (`AvatarSkeleton.kt` only; Android's rig
  lives in the Android repo's core module, not base). Rule +
  exact motion constants specced (POSE-1..5); landing needs
  B-POSE-1 then M-POSE-1.
- **Diagnostics headings (Android sub-item 4):** no
  scene-inventory markdown surface in the macOS shell
  (`Diagnostics.swift` is summary lines + bug reports;
  `MacMeshAssetDiagnostics.swift` is per-asset only). Exact
  strings specced (DIAG-1..3: `## Full 3D Scene Inventory
  (All Objects: N)`, `Face N:`); landing needs B-DIAG-1.

## Verification

- Vectors: R56 tree-mode (targeted) + R56L `--landed` in the
  Apple goal's `hidden_files/vectors.py` (fixed name).
- Swift balance checked with the vectors.py scanner
  (`swift_balance`); the pre-existing brace-count quirk in
  `Diagnostics.swift` (41 `{` vs 43 `}` by the crude stripper,
  identical at HEAD — raw-string/regex artifact) is unchanged
  by this cycle.
- `sanitizeFileToken` goldens pinned in Python (R56) against
  the exact Kotlin chain: `a__b` → `a_b`, `a///b` → `a_b`,
  `a..b` → `a_b`, `a...b` → `a_.b`, `  spaced  ` → `spaced`,
  `a/b\c` → `a_b_c`, `..` → nil, `` → nil, 200 `x` → 120 `x`.
- No Xcode compile — Apple proof pending. No live-socket
  tests; no OpenSim contact needed (pure-function change +
  specs). Disk 61 GB free, above the 55 GB floor; no downloads.
- Scope guard: no E-1, no Shout, nothing else in this cycle's
  files.

## Push chain

- Code commit: local `daece2dc52aa546b4a8baf34cfcf4a1a9b7c694c` →
  remote `65900b59d6b37420b853017ae428cddc80e462e4` (tree
  `ebcfe08e3636f5c3bc3e0d7358671fcb62d9e160`, parent
  `141f9ab689823eb58b76a7615b191674fed52a6e`)
- Record commit: local `4bb2c4fa0a3f82e3562199682a59ddf6687edf7c` →
  remote `b84ebc200b8e3648b63a03e18372be7e165dba4f` (tree
  `0f38ab1796d22383c15eac4236bab892f585391d`)
- Fill commit: local TBD → remote TBD (tree TBD)

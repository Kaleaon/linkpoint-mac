# Mirror cycle 61 — macOS U-56 Simplified / onboarding mode (Dec 2, 2026)

Mirror target: **U-56 Simplified / onboarding mode (design §14)** —
CORE LANDED 2026-11-30 in linkpoint-base remote main `116c08f4f`
(claim `6490445d`, record `5b37b2754`; suite 1028 → 1043), verified
by the coordinator as an ancestor of remote base main `f251ca87`
(compare API: ahead 60, behind 0). Never mirrored before — this is
the first U-56 mirror. The core side is pinned against base remote
main `f251ca87` per file, not assumed: local base-seed
`ViewerMode.kt` blob SHA `6f3bd2da4377d6957c7dfaf820776fa9ba371724`
equals the remote blob at `f251ca87` exactly, and local base-seed
`ViewerSession.kt` blob SHA `1188ea6930f66cf9f14aa1bc5eb89e7f1bd8a09b`
equals the remote blob at `f251ca87` exactly. (Local base-seed HEAD
`9ab9dd4` is a local-only chain — it holds neither `116c08f4f` nor
`f251ca87` as commits, so no pin here rests on it.)

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`6d4fa6e4d9f0323bd11df344a5c92585e8b77b63`**
  (local `a4bfe6ddb0b4ab6b6618cc39c99592b1860e2fbd`, tree
  `4c55c6c238016ec201e8d0628eca125ba9f9f1a0` == remote,
  parent `a4623caf94fc54d239e49d43a1ffaa39fdb53b03` re-read fresh
  immediately before pushing; remote tree verified ==
  local parent tree `90d5e0068aa1cda75ce3fae048e9fe9d87344470`
  before pushing), message "Mirror cycle 61: U-56 Simplified /
  onboarding mode (macOS shell)".
- This record (`docs/MIRROR-CYCLE-61.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56, 57, 58, 59 and 60.
- Lock: Apple session 433 START 2026-12-02 04:30 CST is a gate
  re-verification of the cycle-60 close — verify-only, no repo
  tree writes; it does not touch mac-seed. Per the brief, the
  shared Apple STATE.md is NOT edited (the iOS leg owns the
  append this cycle — avoids the append race); this file is the
  record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo. The iOS tree was not touched. Base-seed was not
  touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (10 files)

- `Linkpoint/ViewerMode.swift` (new) — the Swift mirror of the
  whole core U-56 surface: `MacViewerMode` (parse fails open to
  Extended, fresh default Simplified), `MacModeDefaults`
  (Simplified 64 m / mouselook avatar visible / rear (-2.0, 0,
  -0.4) / scale 1.3; Extended 128 m / hidden / (-3.0, 0, 0.75) /
  1.0), `MacViewerModeState` (mode + firstRun, serialize/parse
  in the core's exact `linkpoint-viewer-mode v1` format,
  byte-identical for the same value), the per-account
  `MacViewerModeStore` (file `viewer-mode.txt` under
  `~/Library/Application Support/Linkpoint/ViewerMode/<account>/`,
  same account sanitiser as macro / text-mode), the Scenegate
  menu-trim table (`MacViewerModeWindowEntry`: Live Material
  Editor + Chat History hidden in Simplified), and the Settings
  pane (`ViewerModeSettingsView`: mode picker, draw-distance +
  camera tuning read-out, first-run status, the grid's
  `first_login` shown separately, reset-to-fresh-default).
- `Linkpoint/ViewerModeSessionAdapter.swift` (new) — attach /
  detach, `loadStored(_:)` (nil = fresh install), `setMode(_:)`
  (no-op on repeat, never touches firstRun), `viewerModeText()`,
  `refreshAfterLogin()` (re-reads the core's firstRun clearing,
  returns the text the store persists), `dismissOnboarding()`
  (presentation only — never clears the flag), and the published
  read-outs (`currentMode`, `firstRun`, `showOnboarding`,
  `loginFirstLogin`). The FIRST XCODE BUILD banner pins every
  export spelling it touches.
- `Linkpoint/ViewerModeView.swift` (new) — the first-run
  onboarding sheet (`ViewerModeOnboardingView`): what Simplified
  is, what it trims, the choice itself — Return continues in
  Simplified (the default the core already holds), "Switch to
  Extended" flips through the adapter + store, Escape dismisses
  keeping Simplified. The U-74 first-run offer is referenced as
  the next onboarding step, not built here.
- `Linkpoint/LinkpointApp.swift` — the store + adapter at app
  level, the account following the login, the VIEWER MODE pane
  (sixteenth) in the Settings window, and the Window-menu trim:
  the Live Material Editor and Chat History entries leave the
  menu in Simplified and return in Extended.
- `Linkpoint/SessionView.swift` — the adapter + store passed in,
  the onboarding sheet presented from the adapter's flag, the
  mode + draw-distance status line, and the adapter reset on
  Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files in
  Sources + group, next id pairs BB/BC, BD/BE, BF/C0 (after
  B9/BA).
- `docs/U56-MACOS.md` (new) — the parity spec: the core surface
  table with file:line pins, the landing choices carried (D56.1–
  D56.6), the menu-trim mapping, macOS parameters, FIRST XCODE
  BUILD pins, honest limits.
- `README.md` — the cycle-61 entry.
- `docs/MIRROR-CYCLE-61.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle61-macos-u56-vectors.py`
(Apple goal) — **111 passed, 0 failed** (run before the push;
first run 106/111 — the five failures were harness bugs: the
`gh.py` print-added newline skewing the blob SHAs, a wrong
serialize literal, and a `strip()` eating the first status
line's leading space; fixed in the script, re-run ALL PASS).
T1 core-surface pins vs remote base main `f251ca87` (blob SHAs
+ the verb/file:line table); T2 the base U-56 test vectors
transliterated in Python against the Swift mirror semantics
(mode parse incl. unknown/empty fail-open, fresh-install
default, far 64/128/64 flips, first-run clear-on-login,
first_login vs first-run separation, serialize/parse
round-trip + corrupt-file behaviour); T3 Swift source pins
(model + adapter + view + app wiring + session view); T4 scope
(no iOS code, no base-seed writes, no invented menus); T5 Swift
balance with the proper mode-stack scanner over all Swift
files; T6 pbxproj (ids resolve, disk == project, the three new
files in Sources + group, next id pairs BB/BC, BD/BE, BF/C0);
T7 spec + record + README, diff is only this cycle's files (+ 4
pre-existing untracked records); T8 OpenSim HTTP 404 = grid
listening (no new grid call in this chunk). No live leg — no
live `ViewerSession` in the shell yet; the mode reaches the
grid only after the session cycle lands. No Xcode compile here
— Apple proof pending.

## Traps held (from the brief + the landing record)

- **Parse ≠ default.** `parse("simplified")` → Simplified,
  anything else → Extended (fail-open, D56.2); a store with NO
  preference at all starts Simplified (fresh-install default).
  Both are pinned in the Swift KDoc, as in the core — the two
  are never collapsed into one rule.
- **64 m is chosen, not a Scenegate fact.** `RenderFarClip` is
  256.0 in Scenegate AND the official viewer — the simplified 64
  m value is the landing chunk's own choice (D56.1: half the
  base's 128f far default, double the official auto-tune floor
  32.0). The doc, the spec, and the vectors all say so.
- **`first_login` ≠ first-run.** `LoginResult.firstLogin` is
  the grid's "first login ever for this account" (nullable —
  the local OpenSim does NOT send it); `firstRun` mirrors
  `FirstLoginThisInstall` and clears on first successful login.
  The pane, the sheet, and the session screen show them on
  separate lines, and the adapter clears one on detach and the
  other on login — never together.
- **No camera model faked.** The bundle carries camera TUNING
  (D56.4); the first-person DEFAULT camera mode is U-61. The
  pane says the tuning is data only, and nothing here claims a
  live camera change.
- **The trim is the rule, not the two entries.** Scenegate
  drops Build and Communicate whole; the shell has neither
  top-level menu yet, so the trim maps onto their Window-menu
  tools (Live Material Editor, Chat History). When a Build or
  Communicate top-level menu lands, it is dropped wholesale in
  Simplified — recorded in the spec, not left to a later
  session to re-derive.
- **Restart rule carried, not imposed.** Scenegate selects its
  XUI tree at startup (restart required); this shell's SwiftUI
  menu bar re-renders live, so the trim applies at once. The
  deviation is stated in the spec and the pane — the "restart
  at startup" line is the Scenegate default, not a requirement
  this shell imposes.
- **Sheet dismissal never clears firstRun.** Only the login
  the core already performed does (D56.3). A dismissed sheet
  presents again on the next attach while firstRun is set.

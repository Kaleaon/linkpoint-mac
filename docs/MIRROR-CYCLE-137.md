# Mirror cycle 137 — macOS verification record (O3 login + O2 docked default + G-D1 diagnostics)

Target: pc `e044a841` "Modernization 2026-12-04: docked window
default + maximised + live resize (O2 complete), O3 login (pack
geometry, LOGIN 4010 title, saved profiles, Aditi/Kitely chips,
fullscreen-capable), Diagnostics header dialog (G-D1)"
(committed 2026-12-04T16:29:13Z, parent `5f6bfc83`; 4 files,
+527/−38: `AppConfig.kt`, `Main.kt`, `SelfTest.kt`,
`PcDockedWindow.kt`). Read via the PAT route (`gh.py` commit
readback; message, parent, tree, and all 4 files match the
brief). Spec: `docs/O3-LOGIN-DIAGNOSTICS-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~11:23–12:00 CST)

- macOS remote head at cycle start: `2bfe01e1` (cycle-136 fill),
  tree `33bd7ccf377f1b53c06eb845427b9fb09bec6d95` == local HEAD
  `71d0f6e` tree — exact match, no drift. Re-read fresh
  immediately before pushing (see below).
- Lock: Apple sessions 600/601 VERIFY-ONLY, both complete
  (~10:40 / ~11:00 CST) — clear; no loop session in flight in
  the mac-seed tree (working tree clean except the 8
  pre-existing untracked old `docs/MIRROR-CYCLE-*.md` files,
  left exactly as they are, not this cycle's to push).
  Base-seed untouched (U-67 in flight, Windows-loop Session 2
  flag blocks base-seed ops). Disk 66 GB free — above the 55 GB
  floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed.

## What landed (macOS parameters throughout)

Code push sha: `e3e72a9ab223613f344d7a564885389b8e194756`
Local commit: `c8233f6dd2f879b875e8280fbf2bf94361654a65`
Parent: `2bfe01e1` (re-read fresh before pushing)
Tree: `e9305c005ba7dbc93e94ec20ec4ebcadbe41ab21` (remote tree ==
local tree — verified after the PATCH)

Files (10):

- `Linkpoint/LoginViewModel.swift` — `upsertSavedAccount` /
  `removeSavedAccount` pure helpers, `SavedAccount.
  knownGridKeys` + `sanitized` (fail-open on load: unknown grid
  → agni, unparsable `uri:` start → "last" via
  `MacSlurlParser.parse`, blank name dropped),
  `saveProfileFromForm()` (profile-only, no login, no Keychain
  hash, selection unchanged so a typed password survives),
  `gridLabel(for:)`, `removeSavedAccount` via the pure helper.
- `Linkpoint/LoginView.swift` — `MacLoginScreen.title`
  ("LOGIN · 4010"), `MacLoginFormGeometry` (480-pt column cap),
  title section in the pack header treatment, centred-column
  detail wrapper, two-line sidebar rows with grid label,
  Profiles section (Save profile / Remove selected profile),
  header comment updated (resizable + fullscreen-capable).
- `Linkpoint/MacTheme.swift` — `dockedLayoutEnabled` default
  true (explicit stored false still decodes false).
- `Linkpoint/AppearanceSettings.swift` — toggle
  "(world-first)" + footer copy.
- `Linkpoint/DockedSessionWindow.swift` — `updateViewport`
  non-positive guard, `MacSessionWindowZoomView` one-shot zoom
  applier (`window.zoom(nil)`), `MacDockedSessionRootView.
  diagnosticsLines` + header Diagnostics button + sheet.
- `Linkpoint/SessionView.swift` — `diagnosticsLines` (live
  values), scaffold Diagnostics button + sheet, docked branch
  passes the closure + installs the zoom applier, scaffold
  comment (fallback, not default).
- `Linkpoint/Diagnostics.swift` — `MacDiagnosticsSummary.lines`
  pure function, `MacDiagnosticsSheetView`,
  `pendingCrashCount`.
- `Linkpoint/LinkpointApp.swift` — main WindowGroup
  `.windowResizability(.automatic)` + header comment.
- `docs/O3-LOGIN-DIAGNOSTICS-MACOS.md` (new) — findings
  F137.1–F137.12, decisions D-137-1–D-137-10, open items
  O-137-1–O-137-6.
- `README.md` — one Status paragraph (cycle 137).

NOT landed (recorded, not faked):

- Grid chips — VERIFIED-ALREADY: `LinkpointGrid.builtIn` is
  already Agni/Aditi/OSgrid/Kitely/Local and the Picker
  iterates it; `matchKnownGridKey` already maps aditi/kitely
  hosts (F137.1, V-O3-6).
- Cross-launch window-frame persistence (O-137-2) — first-open
  default only; true restore needs an AppKit autosave name
  SwiftUI WindowGroup does not expose.
- `PcLoginProfile.customUrl` round-trip (D-137-10) — custom
  grids already persist separately; no second copy written.
- SimStats surface (O-137-5) — base B3.13 owns it; the dialog
  names it NOT CONNECTED rather than estimating.
- No new Swift files — no `project.pbxproj` change.

## Verification

Vectors (ad-hoc checks, no persisted script file — the cycle-136
D-136-6 precedent; the fixed-name rule forbids per-cycle script
files): **54/0/0 tree-mode** (8 balance scans + pbxproj refs /
Sources / build-id uniqueness + 27 content pins + 5 absent pins
+ V-O3-7 / V-O3 upsert-remove / V-O3-5 / V-O3-6 order / V-O3-6
hints / V-O3-1 / V-G-D1 ×2 + OpenSim probe + git-status
exactness). Three first-run failures were harness nits, not file
bugs: the pbx ref check ignored group-relative paths, the
build-id uniqueness regex counted phase-list references as
definitions (the cycle-136 class), and the first sanitize
mirror assumed a prefix-only rule while the Swift code validates
`uri:` starts through `MacSlurlParser.parse` — the Swift rule is
the PC V-O3-5 rule, the mirror was corrected and the code kept;
corrected checks re-run ALL PASS.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O-137-1).
- No live world view — no pixel changes on screen until it
  lands (O87-1).

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `2bfe01e1d0e512690a3c4ec6012b768b1ef77100`, tree
  `33bd7ccf377f1b53c06eb845427b9fb09bec6d95` == local parent tree
  — gate held, no race.
- Remote commit `e3e72a9a` created via the Git Database API
  (10 blobs, tree `e9305c00` == local tree, verified by the
  script before committing); ref-create 422 expected (branch
  exists), then PATCH 200.
- Remote head after PATCH re-verified: `e3e72a9a`, tree
  `e9305c00`, parent exactly `2bfe01e1`.
- `--landed` re-run: all 10 code files' remote blob SHAs (from
  the recursive tree of `e9305c00`, 402 entries, not truncated)
  match the local commit `c8233f6` exactly — zero mismatches.
- Record commit sha: `d7b801af15f4125b0b35f83a0defaf9f852a1a0c`
  (filled in the fill commit below).
- Fill commit sha: TBD.

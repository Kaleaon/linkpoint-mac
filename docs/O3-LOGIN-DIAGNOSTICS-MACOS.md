# O3 login + O2 docked default + G-D1 diagnostics — macOS parity

Target: pc `e044a841` "Modernization 2026-12-04: docked window
default + maximised + live resize (O2 complete), O3 login (pack
geometry, LOGIN 4010 title, saved profiles, Aditi/Kitely chips,
fullscreen-capable), Diagnostics header dialog (G-D1)"
(committed 2026-12-04T16:29:13Z, parent `5f6bfc83`; 4 files,
+527/−38: `AppConfig.kt`, `Main.kt`, `SelfTest.kt`,
`PcDockedWindow.kt`). Read via the PAT route (`gh.py` commit
readback; message, parent, tree, and all 4 files match the
brief). Mirror cycle 137, macOS leg.

## What the PC landed (per file)

- `AppConfig.kt`: `PcLoginProfile` (name + gridKey + customUrl +
  start; label `name (gridKey)`; `KNOWN_GRID_KEYS` agni/aditi/
  osgrid/kitely/custom/local; `sanitized` fail-open), persisted
  as flat indexed properties; `dockedLayoutEnabled` default
  false → true (explicit false honoured).
- `Main.kt`: picker order Agni/Aditi/OSgrid/Kitely/Local/Custom;
  `LOGIN_SCREEN_TITLE = "LOGIN · 4010"`; `loginFormColumnWidth`
  caps the form column at 480; `upsertLoginProfile` /
  `removeLoginProfile`; saved-profiles dropdown + SAVE PROFILE +
  REMOVE above the avatar-name row; pack geometry for the form
  (`panelGapDp` / `spacingUnit`); login window resizable +
  maximised-capable with the form in a centring wrapper;
  `diagnosticsSummaryLines` pure function + a Diagnostics header
  button in BOTH window shapes opening a dialog (version, grid,
  region, queued reports/crashes, cache limit, log file, honest
  SimStats NOT CONNECTED line, renderer line); Settings toggle
  copy "(world-first)".
- `SelfTest.kt`: V-O2-1 updated (default on), V-O2-12 live
  resize (`resizeViewport`), O3 vectors V-O3-1/4/5/6/7
  (title, profile round-trip, fail-open, upsert/remove, grid
  chips, column cap), 2 modernization vectors (diagnostics lines).
- `PcDockedWindow.kt`: `resizeViewport(widthDp, heightDp)` —
  model transition, same-size and non-positive no-ops, panels
  keep slots.

## Findings (macOS)

- F137.1 Grid chips — VERIFIED-ALREADY. `LinkpointGrid.builtIn`
  is already `[.agni, .aditi, .osgrid, .kitely, .localOpenSim]`
  (`CoreLoginService.swift:156`) and the login Picker iterates
  it (`LoginView.swift`); `MacSlurlParser.matchKnownGridKey`
  already maps aditi/kitely/osgrid/agni hosts. The PC's O3 grid
  chips close nothing on macOS — pinned by vector V-O3-6.
- F137.2 Saved profiles — the shape exists, the action did not.
  `SavedAccount` (name + grid + start, Keychain hash, sidebar
  source list) predates this cycle; `saveCurrentAccount` only
  ran on a successful login and `saveAccountProfileOnly` only
  from a join prefill. There was no user-facing Save profile /
  Remove, no upsert rule, and no fail-open sanitize on load.
  This cycle adds them (D-137-2).
- F137.3 Title — no "LOGIN · 4010" anywhere in the macOS tree
  before this cycle. Added as the form's first section in the
  active pack's header treatment (D-137-3).
- F137.4 Fullscreen-capable — the login window was fixed-size
  by design (`.windowResizability(.contentSize)`, "not
  full-screen" in the header comment). This cycle moves the main
  WindowGroup to `.automatic` and caps the form column at 480
  (D-137-4).
- F137.5 Docked default — `MacAppearanceSettings.
  dockedLayoutEnabled` defaulted false ("never strands Joe").
  Flipped to true, PC rule verbatim (D-137-5).
- F137.6 Live resize — `MacDockedSessionStore.updateViewport`
  already fed the live GeometryReader size into the model
  (cycle 125/126), but a 0×0 size (minimising window) could
  become a viewport. Guarded (D-137-6).
- F137.7 Maximised — no zoom-on-open existed. Added the
  one-shot `MacSessionWindowZoomView` applier (D-137-7).
- F137.8 Diagnostics — the diagnostics CORE already exists
  (`Diagnostics.swift`: log ring, BugReport v1, redactor,
  reporter, center, store) and the session scaffold already
  carries per-adapter diagnostics cards, but there was no
  Diagnostics header button/dialog in either window shape.
  Added `MacDiagnosticsSummary.lines` + `MacDiagnosticsSheetView`
  + the button in both shapes (D-137-8).
- F137.9 Log file — macOS keeps NO on-disk log file: the log
  lives in the 300-line in-memory ring (`MacLogBuffer`). The
  dialog's log line says so, instead of naming a file that
  does not exist (D-137-8).
- F137.10 Region name — `SessionInfo` carries region
  coordinates, no region NAME. The dialog shows the coordinates
  `(x, y)` as the region line — the real value, never a guessed
  name (D-137-8).
- F137.11 Cache limit — real value exists:
  `MacCacheSettingsStore.load(from: .standard).totalLimitMb`
  (default 2048 MB, `MacDiskCache.defaultTotalCacheMb`).
- F137.12 Pack geometry — `MacLayoutModel.geometryFor` (per-pack
  `panelGapDp`) and `MacLayoutPack.spacingUnit` already exist
  and already drive the docked layout; a SwiftUI `Form` takes
  system row spacing, so no per-row pack insets are faked on
  the login form — the pack drives the title's header treatment
  instead (D-137-3). The PC's "no hardcoded hex" rule is met
  by construction (the form uses the resolved theme).

## Decisions

- D-137-1 (grid chips): no code change — verified-already,
  pinned by V-O3-6. The macOS local key is "local-opensim"
  (the PC's "local" is the same grid under the PC's key —
  never conflated).
- D-137-2 (saved profiles): the sidebar IS the profiles
  surface (B.3) — no dropdown is added. Pure helpers
  `upsertSavedAccount` / `removeSavedAccount` (free functions
  in `LoginViewModel.swift`) + `SavedAccount.sanitized` (fail-
  open on load) + `saveProfileFromForm()` + `gridLabel(for:)`.
  One deliberate difference from the PC: upsert puts the
  replacement at the FRONT, not in place — the sidebar is
  recency-ordered, so "replace" is remove-then-insert-at-0
  (the `saveCurrentAccount` precedent). Saving a profile never
  changes the selection (selecting would wipe a typed password
  with the empty Keychain hash — the `saveAccountProfileOnly`
  precedent). Remove is a keyboard-reachable button as well as
  the context menu.
- D-137-3 (title + pack geometry): `MacLoginScreen.title =
  "LOGIN · 4010"` as the form's first section, styled with the
  active pack's `headerLetterSpacing` + primary colour. No
  per-row pack insets on a SwiftUI Form (F137.12).
- D-137-4 (fullscreen-capable): main WindowGroup
  `.windowResizability(.automatic)` (login + session windows);
  `MacLoginFormGeometry.columnWidth` caps the form at 480 pt
  (PC `loginFormColumnWidth` rule verbatim, including the −5 → 0
  clamp). Default open stays the centred 680×480 (D-O3-3
  unanswered — capable, not forced).
- D-137-5 (docked default): `MacAppearanceSettings.
  dockedLayoutEnabled` default true. An explicitly stored
  `false` in an appearance file still decodes false (the
  Codable default only fills a MISSING key) — the PC's
  "explicit false honoured forever" rule, by construction.
  Settings toggle copy "(world-first)" + footer, PC wording.
- D-137-6 (live resize): `updateViewport` ignores non-positive
  sizes (PC V-O2-12 guard); same-size no-op and panel-slot
  preservation already held and are pinned by V-O2-12.
- D-137-7 (maximised): `MacSessionWindowZoomView`
  (NSViewRepresentable, the `MacFloatingWindowFrameView`
  precedent) calls `window.zoom(nil)` once per view lifetime
  on the docked root's background — the native maximise via
  the standard green traffic light. A user restore is never
  fought; a fresh login zooms its own fresh window. The tabbed
  fallback never installs it.
- D-137-8 (diagnostics): `MacDiagnosticsSummary.lines` pure
  function (PC `diagnosticsSummaryLines` wording, macOS
  values) + `MacDiagnosticsSheetView` + a Diagnostics button
  in the scaffold's button row AND the docked header
  (with the `diagnosticsLines` closure passed from
  `SessionView`, the `onPackSwitch` precedent). New
  `MacDiagnosticsReporter.pendingCrashCount` counts queued
  CRASH reports (undecodable entries count as neither).
  Region line shows session coordinates; log line names the
  in-memory ring; renderer line names Filament on Metal AND
  that the world view is not built yet.
- D-137-9 (not landed): cross-launch window-frame persistence
  (O-137-2) — `.defaultSize` + `.defaultPosition(.center)` is
  the first-open default; true frame restore needs an AppKit
  autosave name, which SwiftUI WindowGroup does not expose —
  recorded, not faked.
- D-137-10 (not landed): the PC's `PcLoginProfile.customUrl`
  round-trip has no macOS twin — custom grids already persist
  separately (`app.linkpoint.mac.customGrids`) and a saved
  profile already carries its grid's login URL
  (`gridLoginUrl`); no second copy is written.

## What landed

- `Linkpoint/LoginViewModel.swift` — `upsertSavedAccount` /
  `removeSavedAccount` pure helpers, `SavedAccount.
  knownGridKeys` + `sanitized`, sanitized `loadSavedAccounts`,
  `saveProfileFromForm()`, `gridLabel(for:)`,
  `removeSavedAccount` via the pure helper.
- `Linkpoint/LoginView.swift` — `MacLoginScreen.title`,
  `MacLoginFormGeometry` (480 cap), LOGIN · 4010 title section,
  centred-column detail wrapper, two-line sidebar rows with
  grid label, Profiles section (Save profile / Remove selected
  profile), header comment updated.
- `Linkpoint/MacTheme.swift` — `dockedLayoutEnabled` default
  true.
- `Linkpoint/AppearanceSettings.swift` — toggle "(world-first)"
  + footer copy.
- `Linkpoint/DockedSessionWindow.swift` — `updateViewport`
  non-positive guard, `MacSessionWindowZoomView` applier,
  `MacDockedSessionRootView.diagnosticsLines` + header
  Diagnostics button + sheet.
- `Linkpoint/SessionView.swift` — `diagnosticsLines` (live
  values), scaffold Diagnostics button + sheet, docked branch
  passes the closure + installs the zoom applier, scaffold
  comment (fallback, not default).
- `Linkpoint/Diagnostics.swift` — `MacDiagnosticsSummary.lines`,
  `MacDiagnosticsSheetView`, `pendingCrashCount`.
- `Linkpoint/LinkpointApp.swift` — main WindowGroup
  `.windowResizability(.automatic)` + header comment.
- `docs/O3-LOGIN-DIAGNOSTICS-MACOS.md` (this file).
- `README.md` — one Status paragraph (cycle 137).

No new Swift files — no `project.pbxproj` change (all edits are
in existing files; the pbxproj still validates referentially,
see Verification).

## Verification

Vectors (ad-hoc checks, no persisted script file — the cycle-136
D-136-6 precedent; the fixed-name rule forbids per-cycle script
files): R137 tree-mode + `--landed` (see `docs/MIRROR-CYCLE-137.md`
for the counts and the remote-blob check).

- V-O3-1 (partial, headless half): title is LOGIN · 4010 and
  every pack geometry record is usable (`panelGapDp > 0`,
  `spacingUnit > 0`).
- V-O3-4: profiles round-trip — a sanitized save survives
  encode/decode with grid + start intact.
- V-O3-5: fail-open — unknown grid → agni, bad start → "last",
  blank name dropped.
- V-O3-6: grid chips — picker is Agni/Aditi/OSgrid/Kitely/Local
  in order; `matchKnownGridKey` maps aditi/kitely hosts.
- V-O3-7: fullscreen-capable — column caps at 480 at maximised
  widths, full width when narrower, 0 for negative.
- V-O2-1: docked default on — fresh settings have the flag true;
  an explicitly stored false still decodes false (inspection
  pin: synthesized Codable, no custom init).
- V-O2-12: live resize — `updateViewport` ignores 0×0, same-size
  is a no-op, panel slots survive (narrow rule only re-lays
  below the breakpoint).
- V-G-D1: diagnostics lines carry the real values and the honest
  NOT CONNECTED SimStats line; unconnected region reads
  "not connected"; no "ping:" estimate anywhere.
- Balance: every edited Swift file brace/paren/bracket-balanced
  under the cycle-73 stack-machine scanner (strings,
  interpolation, line/nested block comments, raw strings,
  `#if` nesting).
- pbxproj: referentially validated — every file reference
  resolves to disk; Sources phase entries match disk Swift
  files; no new ids claimed (no new files).
- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O-137-1).

## Open items

- O-137-1 (Apple proof): first Xcode build — the zoom applier
  (`window.zoom(nil)` on a fresh docked window), the
  `.automatic` resizability on the login window, the 480-pt
  form cap at fullscreen width, the Diagnostics sheet in both
  shapes, and the `MacSessionWindowZoomView` coordinator
  lifetime all need the first build + a run to confirm.
- O-137-2 (frame persistence): cross-launch session-window
  frame restore needs an AppKit autosave name — SwiftUI
  WindowGroup exposes none; a bridge (or an AppKit window
  controller) is the follow-up, not this cycle.
- O-137-3 (D-O3-3): the PC's default-open question stands —
  the login window's default open stays the centred 680×480;
  Joe decides whether a larger/fullscreen default is wanted.
- O-137-4 (O4): the registry's Diagnostics panel stays HIDDEN
  until its O4 migration — the dialog is the reachable surface
  today, as on the PC.
- O-137-5 (base): SimStats (ping / packet loss / frame time)
  has no shared-core surface yet (base B3.13) — the dialog
  names it NOT CONNECTED rather than estimating.
- O-137-6 (cycle-88): the stranded macOS cycle-88 record
  commit `c40ef47` is still NOT pushed and NOT re-reported as
  new — same standing flag, Joe's go-ahead owed.

# Mirror cycle 14 — macOS LOD UI (Nov 30, 2026)

Mirror target: **LOD UI — Settings LOD section + 3D-view debug
overlay (design §6)**, the shell UI layer on top of the cycle-13
LOD policy pieces. Source spec: Windows session 167,
`lod-ui-spec.md` (598 lines, COMPLETE ~23:45 CST Nov 30, 2026),
read in full before writing anything.

## Result: LANDED — Settings LOD pane + debug overlay component

- Code pushed to remote main `989ac062db81b90b64de2bc35a27b9ed571909ff`
  (local `5b11e0d`, tree `ec9302519190a127f2d63d6184916980a933e41c`,
  parent remote head `f0ebcaaa7419b3572a21b7485cd00d00856140c2`
  read into a variable immediately before pushing — remote tree
  `634faeee2bff40559c7788d2b574fe332a34a6ae` == local parent tree,
  no clobber; ref updated by the pusher, no 422; remote head
  re-verified after the push: head `989ac062`, tree `ec930251`
  == local, parent `f0ebcaaa` correct).
- Docs pushed to remote main `7f7297c11bc6f75bfd0ef724ad1d7d751171bb88`
  (local `04cd78c`, tree `3b4baa6c2a0f7ae3871347d84bd13fb4eb97ba87`;
  parent remote head `989ac062` re-read into a variable
  immediately before pushing, remote tree verified == local
  parent tree before pushing; ref updated by the pusher, no
  422; remote head re-verified after).

## What landed

- `Linkpoint/LodSettings.swift` (new) — `MacLodSettings`,
  `LodSettingsStore` (UserDefaults, interim per-machine home —
  scope UNDECIDED, O-LOD-UI-4), `LodSettingsView` (Settings
  LOD pane): lodFactor slider 0.01–4.0 (cap a Linkpoint choice,
  O-LOD-UI-1) + RESET to 1.0; avatar factor DISABLED at 0.50
  shown, NOT wired, NOT persisted; draw distance 16–512 m
  default 192 with the "Distance cull only" help line; showLodDebug
  toggle default OFF. Keyboard-first: Tab order, arrow-key
  steppers, Return commits, Escape closes the Settings window.
- `Linkpoint/LodDebugOverlay.swift` (new) — `MacLodHistogram` /
  `MacLodSelectedReadout` / `MacLodSnapshot` (the spec §6.1
  `lp_lod_json` payload minus `lod_name`, unpinned) +
  `LodDebugOverlayView`: per-selected-object card ("LOD 2",
  "4.2 m", "1.00 m", "0.2398") + histogram strip
  ("12 · 40 · 88 · 5"), 1 Hz poll, "—" before the first frame,
  zeros as 0, "No selection" until selection exists. The overlay
  displays the renderer's resolved detail + reported inputs and
  NEVER recomputes detail in the shell (K-LOD-3).
- `Linkpoint/MeshLodSessionAdapter.swift` (extended) — frame
  tracking, `lodHistogram()`, `selectedReadout(...)`, `snapshot(...)`
  (raw tan displayed, nil tan for degenerate distance → "—").
- `Linkpoint/LinkpointApp.swift` — app-level `lodAdapter` +
  `lodSettingsStore`; LOD tab in Settings (third pane); the
  pane's onChange pushes the factor into the adapter (the cycle-13
  Prefs wiring follow-up, landed now); View menu overlay toggle
  (one value, two controls); GPU menu LOD diagnostics line;
  Log Out resets the adapter.
- `Linkpoint/SessionView.swift` — shows the cycle-13
  `MeshLodDiagnosticsView` (now actually displayed). The overlay
  itself is NOT shown here — it belongs on the 3D view.
- `Linkpoint.xcodeproj/project.pbxproj` — 2 new sources
  (`...0000001F/20`), 30 Swift files total.
- `docs/LOD-UI-MACOS.md` — parity doc (source pins, translation
  table, deliberate deviations, vectors, honest gaps, pending).
- README status updated.

## Evidence checked

- **Lock:** Apple loop session 352 started 23:50 CST with no
  completion line at this cycle's start — a 20-minute loop
  session in flight (a read-only survey by the recent pattern;
  it does not touch mac-seed). This cycle writes nothing to
  the Apple tree or the shared Apple STATE.md (the iOS subagent
  owns that edit this cycle). STATE.md NOT edited this cycle.
  mac-seed tree clean at start (HEAD `2735081`, main).
- **Base surface:** spec read in full; base-seed untouched
  (U-62 in flight there, flag-blocked); no WORK-QUEUE claim; no
  iOS code written, linkpoint-apple untouched.
- **Balance + pbxproj:** all 30 Swift files
  brace/paren/bracket-balanced by the proper mode-stack scanner
  (strings with `\(...)` interpolation + comments handled);
  pbxproj 79 ids defined, 0 dangling; all 30 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle14-macos-check.py`).
- **Test vectors:** 66/66 pass by Python transliteration of the
  exact Swift logic with F32 arithmetic emulated after every
  operation
  (`hidden_files/test-vectors/cycle14-macos-lod-ui-vectors.py`)
  — spec §11 T1–T11 (T11: "LOD 2", "4.2 m", "1.00 m", "0.2398",
  "1.00", strip "12 · 40 · 88 · 5"). TWO rounding divergences
  flagged, not re-derived: T7 tan 0.065 → half-up (spec table)
  detail 2 vs half-even (Swift/Kotlin trunk) detail 1; tan
  0.245 → half-up detail 3 vs half-even detail 2. Cycle-13
  vectors re-run after the adapter edit: 90/90, no regression.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP 404
  = grid listening). No live leg — no live `ViewerSession`, no
  Filament world view; the overlay is unattached until the
  world view lands. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).

## NOT verified (needs real Apple tooling)

No Xcode compile here — the framework module name,
`TimelineView(.periodic)` shape, `CameraFloaterSliderRow` reuse
across files, the `@StateObject` + `Toggle` binding in a
`CommandMenu`, and the Settings-window Escape behaviour are
TODO(first-Xcode-build) pins. XCFramework not built; no
Simulator/device login run or live LOD observation.

## Honest gaps (recorded, not hidden)

- No Filament world view and no live ViewerSession in the macOS
  shell — the overlay component exists but is NOT attached to a
  live 3D view; the per-object card shows "No selection" until
  selection exists (G-LOD-4). Recorded in the code + parity doc.
- No live LOD leg — no device run shows a mesh actually
  switching LOD on approach.
- Histogram poll cost unmeasured (G-LOD-11 — 1 Hz assumed).
- Pref scope per-machine vs per-account UNDECIDED (O-LOD-UI-4).
- LOD name strings UNPINNED (O-LOD-UI-2 — detail number only).
- MAX_LOD_FACTOR unpinned (O-LOD-UI-1 — slider caps at 4.0 as
  a Linkpoint choice). Draw-distance range unpinned (G-LOD-9).
- No avatar LOD resolver (G-LOD-5); no frustum culling (G-LOD-6);
  rigged/HUD volumes unmodelled (G-LOD-7/8); texture LOD is a
  different surface (G-LOD-13).
- The C-ABI surface (`lp_lod_json`, `lp_set_lod_factor`,
  `lp_set_draw_distance`, spec §6) is NOT landed — the adapter
  is the renderer half until the C-ABI claim lands it.
- First Xcode build (framework name + interop pins + XCFramework
  link), Simulator/device login + live LOD leg, Filament world
  view replacing the connected view — all still pending.

## Gate note for the 20-min loop

Remote head is now `989ac062` (re-created commit; local HEAD
`5b11e0d` has the same tree) — next session must re-read remote
head before any push, per the push-race rule. U-62 is IN PROGRESS
in base (main session) — this loop stays read-only on base-seed.

# Mirror cycle 11 — macOS camera floater + FoV/zoom sliders (Nov 30, 2026)

Mirror target: **U-61 CAMERA FLOATER + FoV SLIDER** — the
shell-side follow-up to U-61 camera presets on macOS (Windows
session 160's UI spec as the control-map reference, translated
to macOS parameters, never copied).

## Result: LANDED — floater built on cycle 9's camera window

- Code pushed to remote main `ad581c456238455a6692a02213518550122f0258`
  (local `af17d7d`, tree `ee48555e10eeb1ec011af937704bffc542ada70c`,
  parent remote head `faa061c0d89c8a31a8a39471560811efe7b93b05`
  read into a variable immediately before pushing — remote tree
  `95f97172` == local parent tree, no clobber; ref updated by
  the pusher, no 422; remote head re-verified after the push:
  head `ad581c45`, tree `ee48555e` == local, parent `faa061c0`
  correct).

## What landed

- `Linkpoint/CameraFloater.swift` (new) — `CameraFloaterRanges`
  (the single OPEN slider-range constant, O-U61-UI-3),
  `CameraPresetEditDraft` (draft + Esc snapshot, `cancel()` /
  `buildPreset()`), `CameraFloaterSliderRow` (Slider + numeric
  field + Stepper on one value), `CameraModeRow` (live mode,
  "—" until a session is attached; Third Person applies the
  active preset, Mouselook/Flycam disabled — need the 3D view,
  Orbit disabled — U-66), `macCameraModeName` (shared with the
  read-out).
- `Linkpoint/CameraView.swift` — the editor uses the draft:
  zoom + FoV slider rows (FoV stepper removed), `cancelEdit()`
  on the Cancel button (Escape) and the editor's `.onExitCommand`
  (Escape snaps both sliders back to the saved preset, writes
  nothing); selecting another preset discards unsaved edits;
  mode row between the editor and the live-camera read-out.
- `Linkpoint/CameraPresets.swift` — `CameraSettingsView` gains
  an "Edit active preset" section (the same slider rows for the
  active preset's zoom/FoV; Save writes a custom override by
  name, Cancel/Esc restores, picking another preset closes the
  editor); footer note updated.
- `Linkpoint/LinkpointApp.swift` — WindowGroup comment + Camera
  menu help now call the window the floater. `README.md` —
  floater landed, no longer follow-up.
- `Linkpoint.xcodeproj/project.pbxproj` — 1 new source
  (`...0000001A`), 24 Swift files total.
- `docs/CAMERA-PRESETS-MACOS.md` — floater section + vectors
  T17–T25, verification + honest-gaps updated (floater/FoV
  slider no longer a gap; slider ranges stay OPEN).

## Evidence checked

- **Lock:** Apple loop Session 347 started 21:55 CST with no
  completion line — a 20-minute loop session in flight on the
  iOS tree. It does not touch mac-seed (separate repo/tree),
  and this cycle writes nothing to the Apple tree or the shared
  Apple STATE.md (the iOS subagent owns that edit). STATE.md NOT
  edited this cycle.
- **Base surface re-pinned against remote main `fe95aaba`** (tree
  `9e63fb91`, Camera.kt blob `805890ba`, LeapCamera.kt blob
  `89fc6885`) via the GitHub API — FoV 1.047197551, offsetScale
  1.0, zoomFraction 0.90322577953338623, active "Rear View",
  LLAgent/getCamera. The local base-seed clone is STALE and was
  NOT used for pinning; base-seed untouched, no WORK-QUEUE claim.
- **Balance + pbxproj:** all 24 Swift files
  brace/paren/bracket-balanced by the proper mode-stack scanner
  (strings with `\(...)` interpolation + comments handled);
  pbxproj 67 ids defined, 0 dangling; all 24 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle11-macos-check.py`).
- **Test vectors T1–T25:** 25/25 pass by Python transliteration
  of the exact Swift functions (T1–T16 re-run as regression;
  T17 slider-edit round-trip + FoV per preset, T18 Esc-cancel
  restores + blank name refused, T19 delete-custom fallback +
  built-in delete refused, T20 reset, T21 corrupt-file fail-safe,
  T22 LEAP display formats, T23 mode row, T24 Settings-pane
  override + round-trip, T25 defaults inside the placeholder
  ranges) — `hidden_files/test-vectors/cycle11-macos-camera-
  floater-vectors.py`. One vector bug found in-session: T20
  compared parsed presets by identity (`Preset` has no `__eq__`)
  and failed; fixed to compare by value, then 25/25.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP 404
  = grid listening). No live leg — no live `ViewerSession` and
  no Filament scene exist in the macOS shell yet. No live-socket
  MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).

## NOT verified (needs real Apple tooling)

No Xcode compile here — the framework module name, the
`CameraPresetSettings` / `CameraPreset` / `CameraOffset` /
`CameraState` / `Vec3` / `Quat` / `CameraMode` constructor and
field spellings, the `List<CameraPreset>` → NSArray bridging,
the StateFlow `.value` reads, and the `Map<String, Any?>` →
NSDictionary LEAP reply read are TODO(first-Xcode-build) pins
in `CameraSessionAdapter.swift`. New this cycle: the floater's
SwiftUI shapes are also uncompiled — `Slider(value:in:step:)`
with a `Binding<Double>` bridged from a Float zoom, the
`TextField(value:format:)` number-precision format, `Stepper`
with an empty label + `.labelsHidden()`, `.onExitCommand` on the
editor Group, `.keyboardShortcut(.cancelAction)` on Cancel, and
`.onChange(of:)` on the Settings pane. XCFramework not built; no
Simulator/device login run or live camera observation. The
`GridRow("label")` form in pre-existing `SessionView.swift`
remains unproven SwiftUI (cycle-9 finding) — no new file uses
that form.

## Honest gaps (recorded, not hidden)

- Slider ranges OPEN (O-U61-UI-3): zoom 0.1...2.0, FoV 10...120°
  are placeholder bounds in the one named constant
  `CameraFloaterRanges` — never quote them as viewer values.
  The follow-up pins them from Catznip R13 or
  `llfloatercamerapresets.cpp`.
- No LEAP transport; Kokua's five extra presets UNPINNED (never
  shown); no orbit controller (U-66); no `setCameraParams` /
  `removeCameraParams`; no mouse-drag camera moves (no Filament
  world view yet); the viewer's `mThirdPersonHeadOffset` is not
  modelled (core starts from the avatar root).
- First Xcode build (framework name + interop pins + XCFramework
  link), Simulator/device login + live camera leg, Filament world
  view replacing the connected view — all still pending.

## Gate note for the 20-min loop

Remote head is now `ad581c45` (re-created commit; local HEAD
`af17d7d` has the same tree) — next session must re-read remote
head before any push, per the push-race rule. U-61 is LANDED in
core — this loop stays read-only on base-seed.

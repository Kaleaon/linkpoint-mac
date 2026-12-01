# LOD UI — macOS parity spec (mirror cycle 14, Nov 30, 2026)

Mirror target: **LOD UI (design §6)** — the shell UI layer on top
of the cycle-13 LOD policy piece. Source spec: Windows session
167, `lod-ui-spec.md` (COMPLETE ~23:45 CST Nov 30, 2026), read in
full before writing anything; design §6 (session 231
spec-capture, pinned official viewer `cf58687`); Android LOD
landing, remote `122e8a05` (sessions 234/235); macOS cycle-13 LOD
policy piece (`MeshLod.swift` + `MacMeshFetcher.swift` +
`MeshLodSessionAdapter.swift`, remote `ad8a87ec`).

## Result: LANDED — Settings LOD pane + debug overlay component

- Code pushed to remote main
  `989ac062db81b90b64de2bc35a27b9ed571909ff` (local `5b11e0d`,
  tree `ec9302519190a127f2d63d6184916980a933e41c`, parent remote
  head `f0ebcaaa7419b3572a21b7485cd00d00856140c2` re-read into a
  variable immediately before pushing — remote tree
  `634faeee2bff40559c7788d2b574fe332a34a6ae` == local parent tree,
  no clobber; ref updated by the pusher, no 422; remote head
  re-verified after the push: head `989ac062`, tree `ec930251`
  == local, parent `f0ebcaaa` correct).

## What landed

- `Linkpoint/LodSettings.swift` (new) — `MacLodSettings` (the
  value: `lodFactor` default 1.0, `drawDistance` default 192 m,
  `showLodDebug` default off; the avatar factor is a display-only
  constant 0.5, never a field), `LodSettingsStore`
  (UserDefaults-backed, injectable defaults), `LodSettingsView`
  (the Settings pane). lodFactor slider 0.01–4.0 with RESET to
  1.0 — the 4.0 cap is labelled a Linkpoint choice, never viewer
  parity (MAX_LOD_FACTOR unpinned, O-LOD-UI-1). Avatar slider
  DISABLED at 0.50 with the honest line "Avatar LOD is not
  modelled yet" — shown, NOT wired to mesh lodFactor, NOT
  persisted. Draw-distance slider 16–512 m, default 192, help
  "Distance cull only — frustum culling is a later chunk".
  showLodDebug toggle, default OFF, help noting telemetry
  verbosity does not toggle it. Keyboard-first: Tab order,
  arrow-key steppers, Return commits a typed value, Escape closes
  the Settings window (standard macOS behaviour, same claim as
  the animesh pane).
- `Linkpoint/LodDebugOverlay.swift` (new) — `MacLodHistogram`
  (four counts + `stripText` "12 · 40 · 88 · 5"), `MacLodSelectedReadout`
  (resolved detail + reported inputs, each input optional —
  "—" when the renderer cannot report it), `MacLodSnapshot`
  (mirrors the spec §6.1 `lp_lod_json` payload fields minus
  `lod_name`, omitted until O-LOD-UI-2 is pinned), and
  `LodDebugOverlayView` (per-selected-object card + histogram
  strip, 1 Hz poll via `TimelineView`, title "MESH LOD").
  The card shows the detail NUMBER only ("LOD 2") — no lodName
  string until pinned. The displayed tan is the RAW tan at 4
  decimals (spec T11: 0.2398, not the rounded 0.24). The overlay
  NEVER calls the resolver (K-LOD-3): it formats what the
  snapshot carries.
- `Linkpoint/MeshLodSessionAdapter.swift` (extended) —
  `hasProducedFrame` + `markFrameProduced()` (the world view's
  per-frame call), `lodHistogram()` (nil before the first frame;
  counts tracked signatures by detail; nil-LOD signatures not
  counted), `selectedReadout(for:cameraPosition:)` (detail via
  the resolver, distance, radius, raw tan — nil tan for a
  degenerate distance, so the row shows "—" instead of an
  infinity), `snapshot(selectedObject:cameraPosition:drawDistance:showLodDebug:)`
  (the seam the world view passes to the overlay). `reset()`
  clears the frame flag.
- `Linkpoint/LinkpointApp.swift` — app-level `lodAdapter` +
  `lodSettingsStore` (same pattern as the texture cache /
  voice adapter); the LOD tab in the Settings window (third
  pane, after Text Mode and Camera); the pane's onChange pushes
  the factor into the adapter — the Prefs wiring follow-up from
  cycle 13, landed now. A `View` menu with the overlay toggle
  (same store value as the pane — one value, two controls) +
  the honest "No 3D view yet" line. The GPU menu gains the LOD
  diagnostics summary line (the cycle-13 adapter header names
  the GPU menu as a surface). Log Out resets the adapter.
- `Linkpoint/SessionView.swift` — takes the adapter, shows the
  cycle-13 `MeshLodDiagnosticsView` (now actually displayed),
  resets the adapter on Log Out. The overlay itself is NOT
  shown here — it belongs on the 3D view, which does not exist
  yet (G-LOD-4).
- `Linkpoint.xcodeproj/project.pbxproj` — 2 new sources
  (`...0000001F/20`), 30 Swift files total.

## macOS translation (Windows spec → macOS parameters)

| Windows spec | macOS |
|---|---|
| Settings screen section (SETTINGS · 4030) | Settings-window pane, third tab ("LOD") |
| WinUI 3 Slider + numeric readout | `CameraFloaterSliderRow` (slider + field + stepper, reused — the keyboard-first row from cycle 11) |
| GFX-strip overlay toggle | View menu toggle (⌃⌘D) + the same toggle in the Settings pane |
| 3D-view overlay | `LodDebugOverlayView` — a component, NOT attached to a live 3D view (no Filament world view exists yet) |
| Shell settings store (§7 keys) | `LodSettingsStore` (UserDefaults; scope UNDECIDED, O-LOD-UI-4 — see below) |
| `lp_lod_json` payload (§6.1) | `MacLodSnapshot` (same fields minus `lod_name`) |

## Deliberate deviations / pins

- **Rounding (SETTLED cycle 15, applied):** the viewer's
  `ll_round` is `floor(x + 0.5)` — half away from zero — and
  the Swift port now uses it (default `.rounded()`). The
  spec's T7 table is computed half-up, so the two AGREE on
  exact decimal ties. CORRECTION to the cycle-14 note: the
  ties ARE reachable in the scaled domain — f32(0.065)×100
  is exactly 6.5 and f32(0.245)×100 exactly 24.5 — so the fix
  changes tan 0.065 (detail 1 → 2) and tan 0.245 (detail 2 →
  3), a real behaviour change on those two inputs, not just
  contract parity. DELIBERATE DEVIATION from the trunk:
  Kotlin's `round()` is `rint` (half-to-even), so the trunk
  still rounds the other way on ties — this port follows the
  viewer, not the trunk, on this point (recorded in
  `MeshLod.swift`; vectors re-run cycle 15: cycle-13 90/90,
  cycle-14 69/69).
- **Persistence scope (O-LOD-UI-4):** per-machine vs
  per-account is UNDECIDED and this cycle does NOT decide it.
  The interim home is UserDefaults (per-machine, the macOS
  shell settings store, the animesh precedent) behind the
  single `LodSettingsStore` seam — the claim session moves it
  to the per-account file if Joe decides per-account.
- **Avatar factor:** shown 0.5, disabled, not persisted, not
  wired (spec §3.2/§7). The store's key set is exactly
  `{renderVolumeLodFactor, drawDistance, showLodDebug}` —
  verified by a source check in the vector script.
- **Draw distance vs lodFactor (K-LOD-2):** separate sliders
  with distinct help lines; draw distance removes, lodFactor
  degrades. No Quality Preset, no texture-discards control, no
  per-object LOD override (spec §3.4).
- **Degenerate tan:** distance ≤ 0 / NaN → the readout's tan
  is nil ("—"), not an infinity; the distance itself is shown
  as-is (spec §5.5). Radius ≤ 0 → tan 0.0 is reported.
- **Histogram source:** counts the adapter's tracked draw
  signatures (the drawn mesh objects the world view selected
  LODs for). A frame with zero mesh objects is all zeros once
  `markFrameProduced()` has been called; before the first
  frame it is nil ("—").
- **No second resolver in the shell (K-LOD-3):** the overlay
  formats the snapshot; the adapter (the renderer half) is the
  only place detail is computed.

## Evidence checked

- **Lock:** Apple loop session 352 started 23:50 CST with no
  completion line at this cycle's start — a 20-minute loop
  session in flight (a read-only survey by the recent pattern;
  it does not touch mac-seed). This cycle writes nothing to
  the Apple tree or the shared Apple STATE.md (the iOS subagent
  owns that edit this cycle). STATE.md NOT edited this cycle.
  mac-seed tree clean at start (HEAD `2735081`, main).
- **Spec read in full** before writing anything (598 lines).
  Base-seed untouched (U-62 in flight there, flag-blocked); no
  WORK-QUEUE claim; no iOS code written, linkpoint-apple
  untouched.
- **Balance + pbxproj:** all 30 Swift files
  brace/paren/bracket-balanced by the proper mode-stack scanner
  (strings with `\(...)` interpolation + comments handled);
  pbxproj 79 ids defined, 0 dangling; all 30 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle14-macos-check.py`).
- **Test vectors:** 69/69 pass by Python transliteration of the
  exact Swift logic with F32 arithmetic emulated after every
  operation
  (`hidden_files/test-vectors/cycle14-macos-lod-ui-vectors.py`)
  — spec §11 T1–T11 (T11: "LOD 2", "4.2 m", "1.00 m",
  "0.2398", "1.00", strip "12 · 40 · 88 · 5", lodName
  "medium_lod" — re-pinned cycle 15, O-LOD-UI-2 closed at the
  model level), the T7 rounding rule settled (spec table and
  Swift F32 path agree; tan 0.065 → detail 2, tan 0.245 →
  detail 3), settings clamps + reset +
  avatar-not-persisted, histogram "—"/zeros/counts/strip,
  display formatting + "No selection" + detail-number-only.
  Cycle-13 vectors re-run after the rounding fix: 90/90, no
  regression beyond the two intended tie changes.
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
  selection exists (G-LOD-4). Recorded in the code + this doc.
- No live LOD leg — no device run shows a mesh actually
  switching LOD on approach (the signature-rebuild path is
  vector-verified only).
- Histogram poll cost unmeasured (G-LOD-11 — 1 Hz assumed; the
  claim session measures it and may move the poll to 2 s).
- Pref scope per-machine vs per-account UNDECIDED (O-LOD-UI-4).
- LOD name strings PINNED at the model level (O-LOD-UI-2
  CLOSED cycle 15 — `MacMeshLod.lodNames` = lowest_lod /
  low_lod / medium_lod / high_lod, from the Android trunk
  `MeshLod.kt:39`; the T11 vector asserts detail 2 →
  "medium_lod"). The overlay still shows the detail number
  only — showing the name in the card is a follow-up.
- MAX_LOD_FACTOR unpinned (O-LOD-UI-1 — slider caps at 4.0 as
  a Linkpoint choice).
- Draw-distance range 16–512 m unpinned (G-LOD-9 — a Linkpoint
  choice).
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

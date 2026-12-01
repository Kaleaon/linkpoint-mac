# Mirror cycle 9 — macOS U-61 camera presets + LEAP-style camera API (Nov 30, 2026)

Mirror target: **U-61 camera presets + LEAP-style camera API**
(design §14), CORE LANDED in linkpoint-base remote main `fe95aaba`
(Nov 30, 2026 20:45 CST).

## What landed

- Pushed to remote main `96526d9cb80807acb1a857b8acd7e75e8541d107`
  (local `7d9a82a`, tree `aea566f7`, parent remote head
  `ff5c50e5` read into a variable immediately before pushing
  — remote tree `cdab9fd6` == local parent tree, no clobber;
  ref updated by the pusher, no 422; remote head + tree +
  parent re-verified after the push).
  - Note: remote head `ff5c50e5` and local `d8c42a0` are the
    same cycle-8 commit content (same message, same tree
    `cdab9fd6`, parent `78db296`) — the API push recreated
    it with a new sha. Not a race, not a divergence.
- `Linkpoint/CameraPresets.swift` — Swift mirror of the core
  preset data + resolve math (exact values), the
  `# linkpoint-camera-presets v1` format, the LEAP getCamera
  reply shape, the per-account store
  (`~/Library/Application Support/Linkpoint/Cameras/<account>/
  camera-presets.txt`), and the Settings-window Camera pane.
- `Linkpoint/CameraSessionAdapter.swift` — session adapter for
  the preset verbs, settings push/load/text, live-camera drive,
  and the LEAP read-out (NSDictionary reads, nil on an
  unparsable reply — never invented numbers).
- `Linkpoint/CameraView.swift` — `CameraViewModel` (app-level,
  owns the store, `attach` / reset / the four verbs / live
  drive / dispatch) + `CameraView` (its own resizable desktop
  window: preset list with Apply/Edit, custom-preset editor,
  live-camera read-out, read-only LEAP reply, honest
  not-connected state with a labelled preview resolve).
- `Linkpoint/LinkpointApp.swift` — camera model as
  `@StateObject`, WindowGroup "camera" (640×680), Settings
  window as a TabView (Text Mode + Camera panes), Camera menu
  (status line + "Camera Window", Ctrl+⌘+C), store account
  follows the login.
- `Linkpoint/SessionView.swift` — "Camera" button (Ctrl+⌘+C),
  logout resets the camera model.
- `Linkpoint.xcodeproj/project.pbxproj` — 3 new sources (23
  total), all 65 ids resolve.
- `docs/CAMERA-PRESETS-MACOS.md` — parity spec: base-surface
  table with file:line pins against remote `fe95aaba`, macOS
  parameters, test vectors T1–T16, pending, honest gaps.
- README status updated.

## Verification

- All 23 Swift files brace/paren/bracket-balanced by a proper
  scanner (strings with interpolation scanned as code,
  multiline strings, nested block comments — the cycle-8
  lesson); the cycle-8 checker was copied to
  `hidden_files/test-vectors/cycle9-check.py` and adapted for
  the mac tree (24-hex pbxproj ids, not 16 — the first run
  reported "0 ids defined" until the regex was fixed; the
  mac pbxproj uses 24-character ids throughout). pbxproj
  referentially validated (65 ids, 0 missing; 23 sources ==
  23 files on disk).
- Vectors T1–T16 all pass by Python transliteration of the
  exact Swift functions
  (`hidden_files/test-vectors/cycle9-camera-vectors.py`) — the
  run caught two real transliteration errors in-session (T12:
  the Python `Preset` stored raw doubles where Swift stores
  Floats, so the re-serialized text differed; T2–T4: the same
  Float-vs-double comparison in the expected tuples) — both
  fixed in the vectors, not in the Swift: the Swift stores
  Floats throughout, as the core does.
- Local OpenSim answering on http://127.0.0.1:9000/ (HTTP 404 =
  grid listening). No live leg claimed — no live
  `ViewerSession` and no Filament scene exist in the macOS
  shell yet. No live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads).
- Apple STATE.md lock: Session 346 COMPLETE 20:36 CST —
  clear at cycle start. Shared Apple STATE.md NOT edited
  (the iOS subagent owns that edit this cycle); this cycle
  is recorded here instead.
- No base work: the core is landed (`fe95aaba`); base-seed
  untouched, no WORK-QUEUE claim.

## Pending — Apple proof (first Xcode build)

FIRST XCODE BUILD items in the `CameraSessionAdapter.swift`
banner (correct in that file only): the framework module name,
the `CameraPresetSettings` / `CameraPreset` / `CameraOffset` /
`CameraState` / `Vec3` / `Quat` / `CameraMode` constructor and
field spellings, the `List<CameraPreset>` → NSArray bridging,
the StateFlow `.value` reads (live observation unpinned — the
adapter reads on demand), the `Map<String, Any?>` →
NSDictionary LEAP reply read. No Xcode compile here; no
Simulator/device login run or live camera observation. The
`CameraSettingsView` TabView shape in the Settings scene is
also uncompiled (standard macOS pattern, but unproven here).

## Findings this cycle

- **GridRow("label") is unproven SwiftUI.** The pre-existing
  `SessionView.swift` uses `GridRow("Agent") { ... }` — I could
  not verify that initializer exists (no Xcode here, and the
  shell has never compiled). My new files use the plain
  `GridRow { Text("…"); … }` form instead. The first Xcode
  build must confirm or fix the `GridRow("…")` calls in
  `SessionView.swift` (and `TextModeView.swift` / others if
  they use it) — flagged here so it is not silently carried.
- **The cycle-8 balance checker is iOS-hardcoded.** It was
  copied to `cycle9-check.py` and adapted (mac tree path,
  24-hex ids). The iOS original still hardcodes its own tree
  — fine, but the next mac cycle should reuse `cycle9-check.py`,
  not re-adapt the iOS one.
- **Remote base cross-check held.** The brief warned the local
  base-seed is STALE at the `a117d74` claim — in fact the local
  tree already contains the U-61 code (the claim commit), and
  the raw remote files at `fe95aaba` (blobs `805890ba` /
  `89fc6885` / `a2a38b3d`) match the landing record's line
  numbers, so the surface was pinned from the remote commit
  with the local tree as a second witness, not the other way
  round.

## Follow-up (not this chunk)

- The camera floater + FoV slider (shell-side follow-up —
  the core's own honest limit; the editor's FoV stepper is a
  stand-in, not the floater).
- The LEAP transport (child process, stdin/stdout LLSD pumps)
  — the read-out is the reply shape only.
- Kokua's five extra presets (Left/Right/Top/FPS/Nearer) —
  unpinned, never invent values; pin from a Kokua 6.4.2-era
  tree or RLV defaults.
- Orbit controller (U-66's job); `setCameraParams` /
  `removeCameraParams` (follow-cam, permission-gated).
- Mouse-drag camera moves — wait on the Filament world view
  (no world view exists in the shell yet); the live drive is
  wired through the adapter and the preset apply path.
- Live StateFlow observation from Swift (the subscription
  shape is a first-Xcode-build pin).
- First-person default D56.4 (mouselook is a mode) — modelled
  as a mode value only; the shell has no mouselook entry yet.
- The Filament world view (upload path, control-avatar draw,
  bounds culling, E-1 light in the view) remains the renderer
  remainder across all these cycles.

# U-61 camera presets + LEAP-style camera API — macOS shell side (Nov 30, 2026)

Mirror target: **U-61 camera presets + LEAP-style camera API**
(design §14), CORE LANDED in linkpoint-base remote main `fe95aaba`
(Nov 30, 2026 20:45 CST). This is the macOS shell-side mirror:
a Swift mirror of the preset data + resolve math (exact values),
a camera preset UI in macOS parameters, custom save/apply/
delete/reset with the per-account `# linkpoint-camera-presets v1`
file, live camera drive wiring via the session adapter, and the
LEAP `getCamera` read-out surfaced read-only.

## Base surface wired against (remote main `fe95aaba`)

Pinned against the remote commit via the GitHub API / raw — the
local base-seed clone is STALE at the `a117d74` claim, so nothing
here is pinned from local base-seed files without the remote
cross-check. The landing record at base-seed
`docs/WORK-QUEUE.md:2145-2190` matches the remote commit message
verbatim; the file:line pins below were re-read from the raw
remote files (`src/commonMain/kotlin/app/linkpoint/core/scene/
Camera.kt` blob `805890ba`, `LeapCamera.kt` blob `89fc6885`,
`ViewerSession.kt` blob `a2a38b3d`).

| Core symbol | Location (remote `fe95aaba`) | macOS mirror |
|---|---|---|
| `CameraPreset` data class + `FRONT` / `REAR` / `SIDE` / `OVER_SHOULDER_LEFT/CENTRE/RIGHT` + `BUILT_INS` + `builtInByName` | `scene/Camera.kt:212-334` | `MacCameraPreset` in `CameraPresets.swift` — same six, same values, same names |
| `CameraPreset.resolve` (viewer third-person math) | `Camera.kt:225-240` | `MacCameraPreset.resolve` — same formula |
| `CameraState` + `CameraState.lookAt` (Shepperd) | `Camera.kt:128-191` | `MacCameraState` + `lookAt` — same basis, same branches |
| `CameraMode` (ThirdPerson / Mouselook / Flycam / Orbit) | `Camera.kt:102-116` | `MacCameraMode` — same four cases |
| `CameraPresetSettings` (activeName + customs, `withCustom` / `withoutCustom` / `reset` / `resolve`) | `Camera.kt:344-378` | `MacCameraPresetSettings` — same semantics |
| `CameraPresetSettings.serialize` / `parse` (`# linkpoint-camera-presets v1`) | `Camera.kt:308-320` / `332-378` | `serialize()` / `parse(_:)` — line for line, same tolerant rules |
| `CameraPreset.DEFAULT_FOV_RADIANS` 1.047197551 (60°) | `Camera.kt:243` | `MacCameraPreset.defaultFovRadians` |
| `DEFAULT_OFFSET_SCALE` 1.0 | `Camera.kt:245` | `defaultOffsetScale` |
| `DEFAULT_ZOOM_FRACTION` 0.90322577953338623 | `Camera.kt:247` | `defaultZoomFraction` |
| `DEFAULT_ACTIVE_NAME` "Rear View" | `Camera.kt:250` | `defaultActiveName` |
| `DEFAULT_STATE` (Rear View at origin, facing +X) | `Camera.kt:329` | `MacCameraPresetSettings.defaultState` |
| `LeapCameraApi.getCameraReply` / `dispatch` (LLAgent/getCamera) | `scene/LeapCamera.kt:42-57` / `65-68` | `MacLeapCameraReply.getCameraReply` / `dispatch` — same keys, same order |
| `ViewerSession.cameraPresetSettings` / `cameraState` StateFlows | `ViewerSession.kt:525-535` | `LinkpointBaseCameraAdapter.currentSettings()` / `currentState()` — `.value` reads |
| `updateCameraPresetSettings` / `loadCameraPresetSettings` / `cameraPresetSettingsText` | `ViewerSession.kt:2106-2118` | `applySettings` / `loadSettingsText` / `settingsText()` |
| `applyCameraPreset` / `saveCameraPreset` / `deleteCameraPreset` / `resetCameraPresets` | `ViewerSession.kt:2127-2181` | `applyPreset` / `savePreset` / `deletePreset` / `resetPresets` |
| `updateCameraState` (live-camera drive) | `ViewerSession.kt:2191` | `driveLiveCamera` |
| `leapCameraReply` / `dispatchLeapCamera` | `ViewerSession.kt:2201-2206` | `leapCameraReply()` / `dispatchLeapCamera(api:op:)` |
| `CameraOffset` (x = forward, negative = behind) | `mode/ViewerMode.kt:95` | `MacCameraOffset` |
| `Vec3` / `Quat` (`rotate`, `aroundZ`) | `scene/Math.kt:5-52` | `MacVec3` / `MacQuat` — minimal mirror, only what resolve needs |
| `ViewerMode` first-person default D56.4 (mouselook is a mode) | `mode/ViewerMode.kt` | `MacCameraMode.mouselook` — the window's Mode row names it "Mouselook (first person)" |

## What landed (macOS)

- `Linkpoint/CameraPresets.swift` (new, pure Swift, no framework
  import) — `MacVec3` / `MacQuat` (the `rotate` u-cross formula,
  `aroundZ`, `lookAt` with Shepperd's method, same branches as the
  core), `MacCameraMode`, `MacCameraState`, `MacCameraOffset`,
  `MacCameraPreset` (all six built-ins, exact values), `MacCamera-
  PresetSettings` (serialize/parse in the core's exact format),
  `MacLeapCameraReply` (getCameraReply/dispatch + the `asMap`
  LLSD shape), `CameraPresetStore` (per-account file
  `~/Library/Application Support/Linkpoint/Cameras/<account>/
  camera-presets.txt`, `setAccount` like the text-mode store, same
  account sanitiser as macro/text-mode so an account maps to the
  same directory name in all three), `CameraSettingsView` (the
  Settings-window pane: active-preset picker + FoV/scale/zoom
  readout + reset).
- `Linkpoint/CameraSessionAdapter.swift` (new, framework import) —
  `LinkpointBaseCameraAdapter`: settings push/load/text, the four
  preset verbs, `currentState`, `driveLiveCamera`, `leapCameraReply`
  and `dispatchLeapCamera` (NSDictionary reads, nil on an
  unparsable reply — never invented numbers), plus the private
  Swift↔core type mapping. FIRST XCODE BUILD banner names every
  unpinned spelling (module name, StateFlow `.value` reads, the
  `CameraPresetSettings`/`CameraPreset`/`CameraOffset`/`CameraState`/
  `Vec3`/`Quat`/`CameraMode` constructor + field spellings, the
  `List<CameraPreset>` → NSArray bridging, the `Map<String, Any?>`
  → NSDictionary read).
- `Linkpoint/CameraView.swift` (new) — `CameraViewModel`
  (app-level, owns the store, `attach(adapter:)` / `resetOn-
  Disconnected()` / `refreshFromSession()` / the four verbs /
  `driveLiveCamera` / `dispatchLeapCamera` / `pushStoreSettings`,
  with the file rewritten from the core's text after every
  mutating verb so the file stays the core's state of record)
  and `CameraView` (its own resizable desktop window: preset
  list with Apply/Edit per row, custom-preset editor — name,
  camera/focus offsets, FoV stepper in degrees, offset scale,
  zoom fraction — Save/Delete/Cancel, live-camera read-out,
  read-only LEAP getCamera reply, status line, Reset + Refresh;
  honest not-connected state — presets resolve as a labelled
  preview at the origin, verb buttons disabled without a session).
- `Linkpoint/LinkpointApp.swift` — camera model as `@StateObject`,
  WindowGroup "camera" (640×680), Settings window as a TabView
  (Text Mode + Camera panes), Camera menu (menu-bar status line +
  "Camera Window", Ctrl+⌘+C), store account follows the login.
- `Linkpoint/SessionView.swift` — "Camera" button (Ctrl+⌘+C),
  logout resets the camera model.
- `Linkpoint.xcodeproj/project.pbxproj` — 3 new sources (23
  total), all ids resolve.

## Camera floater (cycle 11)

The shell-side follow-up to cycle 9: the camera window upgraded
to the floater the Windows session-160 spec controls
(`u61-camera-presets-ui-spec.md`, translated to macOS parameters,
never copied). The window itself is unchanged — its own resizable
desktop WindowGroup ("camera", Window menu, Ctrl+⌘+C).

- `Linkpoint/CameraFloater.swift` (new, cycle 11) —
  `CameraFloaterRanges` (THE single named home for the slider
  bounds, OPEN per O-U61-UI-3 — see below), `CameraPresetEditDraft`
  (the preset under edit + the snapshot Esc restores; moving a
  slider edits the draft only, never the store or the file until
  Save), `CameraFloaterSliderRow` (Slider + numeric field +
  Stepper on one value — Tab to any of the three, arrow keys step
  the slider/stepper, Return commits the typed field),
  `CameraModeRow` (live mode from the session state, "—" until a
  session is attached; only Third Person switches from here — it
  applies the active preset; Mouselook/Flycam stay disabled, they
  need the 3D view (M3); Orbit stays disabled, U-66), and
  `macCameraModeName` (shared with the read-out, so the two never
  disagree).
- `Linkpoint/CameraView.swift` — the editor now uses the draft
  (zoom + FoV slider rows, offset scale field kept, FoV stepper
  removed) with `cancelEdit()` bound to the Cancel button (Escape)
  and to the editor's `.onExitCommand` (Escape while the editor
  has focus snaps both sliders back to the selected preset's
  saved values and writes nothing); selecting another preset
  replaces the draft, discarding unsaved edits; the mode row sits
  between the editor and the live-camera read-out.
- `Linkpoint/CameraPresets.swift` — `CameraSettingsView` gains an
  "Edit active preset" section: the same slider rows for the
  active preset's zoom and FoV, Save writes a custom override by
  name (a built-in saved by name becomes a custom override until
  reset, exactly as the window editor does), Cancel/Esc restores
  the draft, and picking another preset while the editor is open
  closes it (the draft belongs to the old preset).
- `Linkpoint/LinkpointApp.swift` — the WindowGroup comment and
  the Camera menu help now call the window the floater.
- `Linkpoint.xcodeproj/project.pbxproj` — 1 new source (24
  total), all ids resolve.

### Slider ranges — OPEN (O-U61-UI-3)

The official / Catznip slider ranges are unpinned (Windows spec
§12 G15), so `CameraFloaterRanges` holds placeholder bounds that
exist only so the Sliders can be built at all: zoom 0.1...2.0,
FoV 10...120° (the FoV bounds reuse cycle 9's editor stepper
range, already in the tree), steps zoom 0.01 / FoV 1°. These are
NOT viewer values and must never be quoted as such. The follow-up
pins them from Catznip R13 or `llfloatercamerapresets.cpp` and
changes that one constant. The sliders bind to the preset's own
values — the defaults (zoom 0.90322577953338623, FoV 60°) sit
inside the ranges, so the sliders open at the right place.

### Floater test vectors (T17–T25)

Verified numerically by a Python transliteration of the exact
Swift (`hidden_files/test-vectors/cycle11-macos-camera-floater-
vectors.py` — T1–T16 re-run as regression, T17–T25 new).

- T17 Slider-edit round-trip: edit Rear's zoom to 0.5 and FoV to
  75°, save → serialize → parse → zoom 0.5, fov 1.308996939 rad,
  byte-identical; the edited zoom moves the resolved camera
  (position (127.5, 128, 31.375) at 128/128/30); FoV is per
  preset — Rear's own FoV is unchanged at 1.047197551.
- T18 Esc-cancel: edit zoom/FoV/name, cancel → the draft is the
  saved preset again and the file text is byte-identical;
  a blank-name save still fails the way the core fails it.
- T19 Delete-custom: deleting the active custom falls the active
  name back to "Rear View"; deleting a built-in is refused
  (the guard only deletes customs).
- T20 Reset: the file with a custom parses back with it; reset
  (Rear View, no customs) parses to the defaults.
- T21 Corrupt-file fail-safe: a garbage-only file loads the
  defaults; bad numbers fail safe to the preset defaults
  (camera offset Rear View's, FoV 60°, zoom 0.903...), unknown
  keys ignored, a known-good value (`offset_scale=2.5`) survives.
- T22 LEAP reply display: the floater's readout formats —
  position "(1.0000, 2.0000, 3.0000)", rotation "(0.0000,
  0.0000, 0.0000, 1.0000)", fov 6 decimals, focus_position
  "(4.0000, 5.0000, 6.0000)".
- T23 Mode row: no live state → "—"; the four mode names
  (Third person / Mouselook (first person) / Flycam /
  Orbit (controller is U-66's job)).
- T24 Settings-pane edit: editing the active built-in's zoom/FoV
  writes a custom override by name; the override round-trips
  through the file; reset restores the stock built-in.
- T25 The six built-in defaults sit inside the OPEN placeholder
  ranges (zoom 0.903... ∈ 0.1...2.0, FoV 60° ∈ 10...120°),
  steps zoom 0.01 / FoV 1°.

## macOS parameters (translation, not copy)

- The camera UI is a resizable desktop WindowGroup + a
  Settings-window pane — the iOS app has no menu bar, no
  Settings window and no separate camera window; its camera UI
  is a sheet. Nothing here is copied from the iOS shell.
- Keyboard-first: Tab order through the controls, Return commits
  a typed value, Escape closes the window (standard macOS
  behaviour). The shortcut is Ctrl+⌘+C (the iOS gesture/shortcut
  vocabulary does not transfer to a desktop app).
- Mouse-drag camera moves are NOT in this chunk: there is no
  Filament world view in the shell yet to drag in — the live
  drive is wired through the adapter (`driveLiveCamera`) and the
  preset apply path, and drag support waits on the world view.
- Per-account files live in the app's Application Support
  container (`Linkpoint/Cameras/<account>/`), created by the app
  — no new sandbox entitlement, no security-scoped bookmark.
- No secret in this chunk (preset offsets + a FoV), so nothing
  uses the Keychain.

## Test vectors (mirroring `CameraTest` 20 + `CameraSessionTest` 9)

Verified numerically by a Python transliteration of the exact
Swift functions (`hidden_files/test-vectors/cycle9-camera-
vectors.py` — see the cycle note for the run). T1–T12 mirror
`CameraTest`; T13–T16 mirror `CameraSessionTest`'s session
verbs as the Swift settings logic (the session itself has no
live `ViewerSession` in this shell yet).

- T1 Rear View values: name "Rear View", camera offset
  (-3.0, 0, 0.75), focus offset (1.0, 0, 1.0), FoV
  1.047197551, scale 1.0, zoom 0.90322577953338623.
- T2 Front View values: camera (2.2, 0, 0), focus (0, 0, 0).
- T3 Side View values: camera (-1.0, 0.7, 0.5), focus
  (1.5, 0.7, 1.0).
- T4 Penny Patton values: all three scale 1.5; Left camera
  (-2.0, 0.4, -0.2) / focus (0.9, 0.7, 0.2); Centre camera
  (-2.0, 0, -0.2) / focus (0.9, 0, 0.2); Right camera
  (-2.0, -0.4, -0.2) / focus (0.9, -0.7, 0.2); FoV/zoom are
  the official defaults.
- T5 Six built-ins; default active "Rear View".
- T6 Rear View resolves behind the avatar: avatar (128, 128,
  30), identity rotation — focus (129, 128, 31), position
  (129 − 3·z, 128, 31 + 0.75·z) with z = 0.90322577953338623,
  FoV 1.047197551, mode ThirdPerson.
- T7 Front View resolves in front: focus (128, 128, 30),
  position (128 + 2.2·z, 128, 30).
- T8 Resolve rotates with the avatar: 180° about Z — focus
  (127, 128, 31), position (127 + 3·z, 128, 31 + 0.75·z).
- T9 Offset scale scales the camera offset only: Penny Patton
  Centre at the origin, scale 1.5 — focus (0.9, 0, 0.2),
  position (0.9 − 2.0·s, 0, 0.2 − 0.2·s) with
  s = 0.90322577953338623 · 1.5.
- T10 lookAt maps +X onto the focus direction (three eye→target
  cases from `CameraTest`), unit quaternion, up stays up; the
  degenerate eye == target case returns identity.
- T11 Every built-in resolved at (128, 128, 30) facing 0.7 rad
  looks at its focus (`q.rotate(+X)` == normalized focus
  direction).
- T12 Settings format: defaults are Rear View with no customs;
  round-trip of a custom ("My View", camera (-2.5, 0.3, 0.1),
  focus (0.8, 0.3, 0.4), fov 1.2, scale 1.25, zoom 0.5) is
  byte-identical through serialize→parse; the tolerant-parse
  case (unknown active name → Rear View, broken custom keeps
  the preset defaults, blank-named block dropped) matches the
  core exactly; custom overrides a built-in by name and reset
  restores it; `withoutCustom` leaves built-ins alone; the
  default state is Rear View at the origin.
- T13 LEAP reply shape: state position (1, 2, 3), rotation
  (0, 0, 0, 1), focus (4, 5, 6), fov 1.047197551 — exact keys
  {position, rotation, fov, focus_position}, exact values as
  Doubles; dispatch answers only LLAgent/getCamera.
- T14 Session verbs as settings logic: apply "Rear View" at the
  region position (128, 128, 30) gives focus (129, 128, 31);
  apply of an unknown name fails and leaves the state untouched;
  save → apply → delete a custom ("My View") falls back to
  Rear View; deleting a built-in fails; reset drops customs and
  restores the stock Rear View resolve.
- T15 Settings file round-trip through the settings logic: save
  a custom, serialize (starts with `# linkpoint-camera-presets
  v1`), parse back (single custom "My View"), blank load gives
  the defaults.
- T16 Live-camera drive: a mouselook state (position (128, 128,
  31.5), focus (129, 128, 31.5), identity rotation, mode
  Mouselook) replaces the preset state, and the LEAP reply then
  answers from the live state, not the preset.

## Verification (this sandbox)

- All 24 Swift files brace/paren/bracket-balanced by a proper
  scanner (strings with interpolation scanned as code,
  multiline strings, nested block comments — the cycle-8
  lesson: naive brace scanners misfire on `\(...)` closings);
  pbxproj referentially validated (67 ids defined, 0 dangling;
  all 24 Swift files on disk have Sources entries, none
  orphaned — the checker's "48 Sources entries" counts each of
  the 24 files twice: its build-file definition and its phase
  listing).
- Vectors T1–T25 all pass by Python transliteration of the exact
  Swift functions (T1–T16 re-run as regression; T17–T25 the
  floater's).
- Base surface re-pinned this cycle against remote main `fe95aaba`
  (tree `9e63fb91`, Camera.kt blob `805890ba`, LeapCamera.kt blob
  `89fc6885`) via the GitHub API — FoV 1.047197551, offsetScale
  1.0, zoomFraction 0.90322577953338623, active "Rear View",
  LLAgent/getCamera. The local base-seed clone is STALE and was
  NOT used for pinning; base-seed untouched, no WORK-QUEUE claim.
- Local OpenSim answering on http://127.0.0.1:9000/ (HTTP 404 =
  grid listening). No live leg claimed — no live `ViewerSession`
  and no Filament scene exist in the macOS shell yet. No
  live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads).
- Apple STATE.md lock: Session 347 started 21:55 CST with no
  completion line yet — a 20-minute loop session in flight on the
  iOS tree. It does not touch mac-seed (separate repo/tree), and
  this cycle writes nothing to the Apple tree or the shared
  Apple STATE.md; this cycle is recorded in
  `docs/MIRROR-CYCLE-11.md` instead.
- No base work: the core is landed (`fe95aaba`); base-seed
  untouched, no WORK-QUEUE claim.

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
`CameraSettingsView` TabView shape in the Settings scene is
also uncompiled (standard macOS pattern, but unproven here).

## Honest gaps (recorded, not hidden)

- The camera floater + FoV slider LANDED this cycle (see above);
  the slider ranges stay OPEN (O-U61-UI-3) — placeholder bounds
  in one named constant, never quoted as viewer values.
- No LEAP transport (child process, stdin/stdout LLSD pumps)
  in core or in this shell — the read-out is the reply shape
  only.
- Kokua's five extra presets (Left/Right/Top/FPS/Nearer) are
  UNPINNED — never invent values; the window shows only the six
  value-pinned built-ins plus the user's customs.
- No orbit controller (U-66's job); `setCameraParams` /
  `removeCameraParams` (follow-cam, permission-gated) not in
  scope.
- The viewer's live camera adds `mThirdPersonHeadOffset` on top
  of the frame centre, which the core does not model — resolve
  starts from the avatar root position.
- Mouse-drag camera moves wait on the Filament world view (no
  world view exists in the shell yet); the live drive is wired
  through the adapter and the preset apply path.
- No live StateFlow observation from Swift (the adapter reads
  `.value` on demand; the subscription shape is a first-Xcode-
  build pin).
- First-person default D56.4 (mouselook is a mode) is modelled
  as a mode value only — the shell has no mouselook entry yet;
  avatar visibility follows `ViewerMode.firstPersonAvatarVisible`
  in the core, not here.

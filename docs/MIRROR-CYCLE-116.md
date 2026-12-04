# Mirror cycle 116 — macOS — Render settings (Graphics panel)

Cycle 116, 2026-12-03 ~17:26 CST. Target: Android `6bb511b5`
— "feat: add asset upload workflow and render settings"
(parent `d7fb4747`, tree `c10fd43f`, committed
2026-12-03T22:08:01Z = 16:08:01 CST by Kaleaon; 51 files
+11,292/−1,058), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c116-macos/`
(commit JSON `commit-6bb511b5-body.json`,
`Prefs.kt` blob `0f5942f8` (22,138 B),
`GraphicsSettingsSection.kt` blob `6c2c1acc` (30,203 B),
`WorldRenderOptimization.kt` blob `6806e6f1` (21,222 B),
`AdaptiveVSyncController.kt` blob `54076733` (14,893 B),
`DevicePowerDisplayMonitor.kt` blob `dcf4f7cd` (8,226 B),
`WorldRenderer.kt` blob `390573c0` (142,507 B),
`WorldRenderOptimizationTest.kt` blob `9b489e0e` (14,703 B),
`AdaptiveVSyncControllerTest.kt` blob `4265ef6a` (8,159 B)
— all eight blob SHAs recomputed and matching the
API-reported file list).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form.
This cycle is the RENDER-SETTINGS PORT ONLY: the Second
Life–style Graphics panel (7-step Quality & Speed ladder,
saved named presets, Battery Saver, adaptive V-Sync, custom
General settings). It does NOT mirror the asset-upload half,
haptics, the world chat bar, or the misc UI touches (queued
for later cycles); `SettingsThemeStyle.kt` is NOT re-mirrored
(covered by cycle-115 equivalents). It does NOT touch
base-seed (U-67 in flight there; Session 2 flag stands) and
makes NO WORK-QUEUE claim.

## Lock

Shared Apple STATE.md last marker session 548 (gate
re-verification, complete ~17:17 CST) — the lock does not
apply; this cycle proceeds and does NOT edit the shared Apple
STATE.md (the iOS leg owns it this cycle, per precedent —
avoids an append race).
Remote mac head re-read fresh at cycle start via the GitHub
API (`gh.py`): `745eab10`, tree `fe3660c8` (the cycle-115
fill).

## Sync (verified before writing anything)

Local mac-seed HEAD is `55dde99` ("Mirror cycle 115: fill
record commit sha"), whose tree is `fe3660c8` —
identical to the remote head tree, verified by local
`git rev-parse` against the fresh API readback.
Working tree was clean except the known untracked
`docs/MIRROR-CYCLE-*.md` files (cycle 38/40/41/49/65/68/79
— pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it.

## What landed

The macOS render-settings port, in Kaleaon/linkpoint-mac
only — 2 new Swift files + 2 edited Swift files + pbxproj +
2 new docs + README sentence + vectors Part AG:

- `Linkpoint/GraphicsQualitySettings.swift` (new) — the pure
  model + controller + monitor + store: `MacGraphicsPreset`
  (7-rung ladder, verbatim values/summaries, Mid recommended),
  `MacGraphicsQualitySnapshot` (`clamped`, `approxEquals`),
  `MacSavedGraphicsPresetCodec` (JSON, trunk keys verbatim,
  max 12, names ≤ 32, fail-open decode),
  `MacWorldRenderOptimization` (constants, clamps,
  shadow-caster filter, resolution tiers/profile, 30 FPS
  frame gate, preset matching + nearest level, streaming
  tiers, sync intervals, GPU-skinning gates),
  `MacVSyncMode` / `MacDevicePowerState` / `MacVSyncDecision` /
  `MacAdaptiveVSyncController` (three modes, full resolve
  tree, 6/90-frame hysteresis, frame gate),
  `MacDisplayPowerMonitor` (main-display refresh rate via
  `CGDisplayMode`, Low Power Mode, thermal state; battery
  reported as plugged-in desktop — D116-4),
  `MacGraphicsQualitySettings` + `MacGraphicsQualitySettingsStore`
  (per-account UserDefaults, keys
  `linkpoint.graphics.<sanitizedAccount>.<trunk-key>`).
- `Linkpoint/GraphicsQualitySettingsView.swift` (new) — the
  Settings-window pane: `GraphicsQualitySettingsSections`
  (Quality & Speed slider + tier chips, saved presets with
  inline save field, Battery Saver toggle, segmented V-Sync
  picker with live summary, General custom settings, haptics
  shown stored-but-inert, reset to recommended) and the
  standalone `GraphicsQualitySettingsView` Form wrapper.
- `Linkpoint/LinkpointApp.swift` — app-level
  `graphicsQualityStore` + the GRAPHICS tab is now one Form
  (`GraphicsQualitySettingsSections` above
  `MotionSmoothingSettingsSections`) + the Settings comment
  updated for cycle 116.
- `Linkpoint/MotionInterpolation.swift` — the
  motion-smoothing sections extracted verbatim into
  `MotionSmoothingSettingsSections`; the standalone view's
  behaviour is unchanged.
- `Linkpoint.xcodeproj/project.pbxproj` — new ids `...116` /
  `...117` (hex) for the two new files (live max was `...115`),
  in the FileReference section, the BuildFile section, the
  Linkpoint group children, and the Sources build phase.
  Sources count is now 182 Swift files on disk.
- `docs/RENDER-SETTINGS-MACOS.md` (new) — the parity spec
  (decisions D116-1–D116-8, divergences D-116-1–D-116-5,
  findings F116.1–F116.11, base follow-up BF-116-1, open
  items O116.1–O116.5).
- `docs/MIRROR-CYCLE-116.md` (this file).
- `README.md` — cycle-116 sentence in the Status section.
- Vectors: fixed vectors file `cycle74-macos-vectors.py`
  extended in place with Part AG (cycle 116) — no
  per-cycle vectors file created.

## What was NOT mirrored (honest scope)

- No asset-upload half (`AssetUploadLogic.kt`,
  `AssetUploadPreviewCards.kt`, `MeshUploadDialog.kt`,
  `PredictiveTexturePreloader.kt`, `BackgroundAssetCache.kt`,
  `ColladaToGltfConverter.kt` + tests) — later cycles.
- No haptics (`LinkpointHaptics.kt`) — pref key only (D116-2).
- No world chat bar (`WorldChatBar.kt`), no misc UI touches
  (`ViewerHost.kt`, `ChatScreen.kt`, `Root.kt`, `WorldScreen.kt`,
  `CacheSettingsSection.kt`, etc.) — later cycles.
- No `SettingsThemeStyle.kt` — cycle-115 equivalents (F116.2).
- No base work: the shared-core half lives in the Android app
  module, not linkpoint-base (BF-116-1 recorded only;
  base-seed untouched, U-67 in flight, NO WORK-QUEUE claim).
- No live renderer leg: the settings persist and the pane edits
  them, but no Filament world view consumes them yet (F116.3).
  No Xcode compile here — Apple proof pending (O85-1).
- No iOS code — macOS is its own repo, own subagent, own
  parameters (the iOS leg mirrors the same trunk commit into
  its own shell).

## Base follow-ups recorded (not landed)

BF-116-1 (the render-optimization core lives in the Android
app module, not linkpoint-base; if a shared-core version ever
lands, this macOS transliteration is the shape to port). Full
text in `docs/RENDER-SETTINGS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AG (cycle 116). Run standalone (the exact
  Part AG code, through a throwaway harness supplying the
  file's own shared helpers — the full file still cannot run
  end-to-end, F112-8): **94 passed, 0 failed** (first run
  91/3: AG1h used the wrong core path prefix for
  PredictiveTexturePreloader, AG6f counted 185 Swift files
  where the tree holds 182, AG7e quoted record wording that
  was not in the doc — all three fixed in the checks, not the
  code or the docs, cycle-105 precedent; the rerun then
  failed only AG8 while OpenSim was down, and passed 94/0
  once the grid service restarted — see F116.11). Part AG adds the trunk pins incl. the commit JSON
  + the eight blob SHAs + the trunk's new-test assertions
  re-derived in Python (clamps, preset ladder + matching
  round-trip, codec round-trip, shadow filter, resolution
  tiers, 30 FPS cap, streaming tiers, sync intervals,
  skinning gates, V-Sync resolution, eco cap, hysteresis,
  pacing counts), the Swift model/controller/monitor/store/
  pane pins, the balance pins, the pbxproj pins (ids
  `...116`/`...117`, Sources == disk), and the OpenSim leg.
- Balance: the two new Swift files + the two touched Swift
  files are brace/paren/bracket-balanced by the
  strip-comments-and-strings scanner (AG6).
- pbxproj: referential validation — every BuildFile's fileRef
  resolves, every Sources entry has a FileReference, ids
  unique, Sources count == Swift files on disk (185).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live render leg from this code (needs a Mac with Xcode —
  Joe-gated).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `c1b4698`, remote `b1bbc3ed7d184986460fb48010c4be98173c34f7`, tree
  `3ba595c29910f7891144665ed509aa7fd852d1ea` (parent = local HEAD `55dde99`, whose tree
  `fe3660c8` == remote head tree; remote head `745eab10` re-read fresh immediately before
  pushing; remote commit read back after the push: parent `745eab10`, tree `3ba595c2`,
  7 files +2260/−36).
- Record: this commit (docs/MIRROR-CYCLE-116.md +
  docs/RENDER-SETTINGS-MACOS.md + README cycle-116
  sentence) — sha filled below after its push.
- Record commit sha: 7f7bb8ace85e101786be6f8a5f60f7edf060c219

## Open items

- **O116.1 — One source of truth for draw distance + LOD
  factor** (LOD pane viewer-derived 192 m / 1.0x vs Graphics
  pane trunk-mirrored 128 m / 1.25x).
- **O116.2 — Full cross-pane preset apply** (shadows/glow/
  sky/VRAM/ARC carried, not applied).
- **O116.3 — Predictive preloader wiring** (toggle persists;
  preloader lands with the asset-upload half).
- **O116.4 — Laptop battery via IOKit + App Nap awareness.**
- **O116.5 — Renderer wiring (session adapter + C-ABI
  surface) + first Xcode build (O85-1).**
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.

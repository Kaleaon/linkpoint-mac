# Render settings — macOS

Mirror cycle 116, 2026-12-03 ~17:26 CST. Target: Android trunk
`6bb511b5` — "feat: add asset upload workflow and render
settings" (parent `d7fb4747`, tree `c10fd43f`, committed
2026-12-03T22:08:01Z = 16:08:01 CST by Kaleaon; 51 files
+11,292/−1,058), read in full from the GitHub API by the macOS
leg itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c116-macos/`
(commit JSON `commit-6bb511b5-body.json`, `Prefs.kt` blob
`0f5942f8` (22,138 B), `GraphicsSettingsSection.kt` blob
`6c2c1acc` (30,203 B), `WorldRenderOptimization.kt` blob
`6806e6f1` (21,222 B), `AdaptiveVSyncController.kt` blob
`54076733` (14,893 B), `DevicePowerDisplayMonitor.kt` blob
`dcf4f7cd` (8,226 B), `WorldRenderer.kt` blob `390573c0`
(142,507 B), `WorldRenderOptimizationTest.kt` blob `9b489e0e`
(14,703 B), `AdaptiveVSyncControllerTest.kt` blob `4265ef6a`
(8,159 B) — all eight blob SHAs recomputed and matching the
API-reported file list).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form.
This cycle does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE claim.

## What the trunk does

The render-settings half of `6bb511b5` is a Second Life–style
Preferences → Graphics panel:

- A 7-step **Quality & Speed** ladder (`Low` → `Ultra`) with
  per-rung draw distance, object cap, LOD factor, dynamic
  resolution, shadow detail/scale, glow, dynamic sky, GPU
  skinning, VRAM budget and max avatar complexity — the
  official SL Viewer / Firestorm ladder, `Mid` recommended.
- User-saved named **graphics presets** (Save / Load / Delete /
  Reset to Mid), persisted as JSON under
  `saved_graphics_presets_v1` (max 12, names ≤ 32 chars).
- Categorized custom tuning in four tabs — General (draw
  distance, max objects, dynamic resolution, predictive
  preloading), Mesh & Avatars (LOD factor, ARC, GPU skinning),
  Lighting & Shadows (dynamic sky, shadow detail/scale, glow),
  Hardware & XR (VRAM, stereo, IPD, head tracking).
- A **Battery Saver** mode: 50–72% render scale + 30 FPS cap.
- An **adaptive V-Sync controller** (adaptive / strict /
  low-latency) resolving Filament frame-pacing parameters from
  the live display refresh rate, power/thermal state, and
  hysteresis-filtered GPU backpressure (step down after 6
  behind frames, back up after 90 healthy ones).
- A **device power / display monitor** (display refresh rate,
  charging/battery, OS Battery Saver, thermal status) feeding
  the controller.
- Renderer hooks in `WorldRenderer.kt` (+629/−72) wiring those
  values into Filament: draw distance, max objects, dynamic
  resolution, the battery-saver frame gate, V-Sync pacing,
  shadow-caster filtering, streaming priority tiers, sync
  intervals, and GPU-skinning eligibility.
- Prefs keys (`Prefs.kt:217-294`): `draw_distance_meters`,
  `max_drawn_objects`, `mesh_lod_factor`,
  `dynamic_resolution_enabled`, `battery_saver_enabled`,
  `vsync_mode`, `predictive_texture_preloading`,
  `saved_graphics_presets_v1`, `haptic_feedback_enabled`.

## What landed on macOS

In `Linkpoint/GraphicsQualitySettings.swift` (new) +
`Linkpoint/GraphicsQualitySettingsView.swift` (new) +
`Linkpoint/LinkpointApp.swift` (Graphics tab wiring) +
`Linkpoint/MotionInterpolation.swift` (sections extraction,
behaviour unchanged) + this spec + `docs/MIRROR-CYCLE-116.md`
+ vectors Part AG — all in Kaleaon/linkpoint-mac only:

- `MacGraphicsPreset` — the 7-rung ladder, value for value
  (draw 64/96/128/160/224/320/512 m, objects
  500/750/1000/1300/1600/2000/2500, LOD
  0.75/1.0/1.25/1.5/2.0/2.5/4.0x, dynamic resolution on for
  Low–Mid-High and off above, shadow detail 0/0/1/1/2/2/2,
  shadow scale 0.5/0.75/0.75/1.0/1.0/1.25/1.5, glow off for
  Low/Low-Mid, sky IBL off for Low only, VRAM
  128/192/256/320/512/768/1024 MB, ARC
  50k/80k/120k/160k/200k/260k/350k), verbatim summaries,
  `RECOMMENDED` = Mid, `byKey("balanced")` → Mid.
- `MacGraphicsQualitySnapshot` — the 11-field snapshot with
  `clamped()` and `approxEquals`, transliterated.
- `MacSavedGraphicsPresetCodec` — the JSON codec, key for key
  (`name`, `draw`, `objs`, `lod`, `dynRes`, `shadows`,
  `shadowScale`, `glow`, `skyIbl`, `gpuSkin`, `vram`, `arc`),
  max 12, names sanitized (whitespace collapsed, ≤ 32), decode
  fail-open to the codec defaults. A presets JSON written by
  Android decodes identically here, and vice versa.
- `MacWorldRenderOptimization` — the constants (draw 32–512 /
  128, objects 300–2500 / 1000, LOD 0.5–4.0 / 1.25, Battery
  Saver 30 FPS / 50–72%, shadow horizon 96 m, tiny-prop
  0.28 m / 28 m, min opaque alpha 0.35, sync 120 ms streaming
  / 500 ms idle, avatar priority 32 m), the clamps, the
  shadow-caster filter, the dynamic-resolution tier rule, the
  resolution profile, the battery-saver frame gate, preset
  matching + nearest-level scoring, streaming tiers, sync
  intervals, and the GPU-skinning eligibility pair —
  transliterated, with the trunk's test goldens pinned in the
  vectors.
- `MacVSyncMode` / `MacDevicePowerState` / `MacVSyncDecision` /
  `MacAdaptiveVSyncController` — the three modes with verbatim
  labels/summaries, the power-state predicates (constrained at
  ≤ 20% unplugged battery, moderate at ≤ 40%), the full
  resolve tree (eco cap, strict, low-latency, adaptive
  constrained / unplugged-120 / unplugged-90 / unplugged-60 /
  plugged-in branches) with verbatim headroom / scale-rate /
  history / badge values, the 6/90-frame hysteresis, and the
  frame gate.
- `MacDisplayPowerMonitor` — the trunk monitor translated to
  macOS (D116-4): main-display refresh rate from
  `CGDisplayModeGetRefreshRate` (ProMotion reports 0 → the
  60 Hz default), Low Power Mode from
  `ProcessInfo.isLowPowerModeEnabled`, thermal throttling from
  `ProcessInfo.thermalState` ≥ `.serious`; re-read on display
  reconfiguration.
- `MacGraphicsQualitySettings` + `MacGraphicsQualitySettingsStore`
  — the settings model (trunk defaults) with per-account
  UserDefaults persistence under
  `linkpoint.graphics.<sanitizedAccount>.<trunk-key>` (D116-7),
  `setAccount` reload, preset apply / save / delete, reset to
  recommended (Mid) and to trunk defaults.
- The Settings window GRAPHICS tab now holds the quality
  sections above the motion-smoothing sub-section (the M3 note
  in `MotionInterpolation.swift`) — Quality & Speed slider +
  tier chips, saved-preset save/load/delete with an inline name
  field, Battery Saver toggle, segmented V-Sync picker with a
  live summary line (refresh rate + power state + resolved
  badge), and the General custom settings (draw distance, max
  objects, dynamic resolution, predictive preloading). The
  haptics key is shown as stored-but-inert (D116-2).

## Decisions

- **D116-1 — Follow the trunk constants, not the Prefs KDoc.**
  `Prefs.kt`'s own comments say "64..256 m, default 160 m",
  "300..2000, default 1200" and "0.5x..2.0x, default 1.0x" —
  but the getters clamp against `WorldRenderOptimization`'s
  constants (32..512 / 128, 300..2500 / 1000, 0.5..4.0 /
  1.25), and the preset ladder confirms them (Mid = 128 m /
  1000 / 1.25x is `RECOMMENDED`). The macOS port follows the
  constants; the KDoc numbers are recorded as stale in F116.1.
- **D116-2 — Haptics is a pref key only.** The trunk persists
  `haptic_feedback_enabled` (default true) for its haptics
  performer; macOS has no haptics infra, so this cycle
  persists the key and the pane shows it as stored-but-inert.
  No haptics are implemented, triggered, or faked.
- **D116-3 — Preset apply is graphics-fields-only.** The
  snapshot's companion fields (shadow detail/scale, glow,
  dynamic sky, GPU skinning, VRAM, ARC) are carried for
  preset matching and codec round-trip at their codec
  defaults (which equal the Mid values, so a Mid-defaults
  state matches Mid exactly) — but applying a preset does NOT
  overwrite the Shadows / Glow / LOD / RenderMode stores that
  own those values live. Full cross-pane preset apply is
  O116.2.
- **D116-4 — Display/power monitor translation.** Refresh rate
  from `CGDisplayMode`; OS power save from Low Power Mode;
  thermal from `ProcessInfo.thermalState`; battery NOT read —
  no macOS battery API without IOKit, and this cycle invents
  no IOKit read, so the monitor reports the plugged-in desktop
  assumption (`isCharging = true`, `batteryPercent = 100`) and
  the adaptive controller takes the plugged-in branch. App Nap
  is neither read nor toggled. Laptop battery via IOKit is
  O116.4.
- **D116-5 — Android surface fields are carried, not applied.**
  `MacVSyncDecision.surfaceFrameRateHint` (Android
  `Surface.setFrameRate`) and `fixedSourceCompatibility`
  (Android fixed-source) stay in the decision struct verbatim
  so the trunk's decision goldens pin exactly, but macOS
  applies neither — the display link owns presentation
  pacing. The renderer cycle reads `vsyncInterval`,
  `targetFps`, `headRoomRatio`, `scaleRate`, `historySize`.
- **D116-6 — Save-preset is inline, and never overwrites.**
  The trunk's save dialog becomes an inline name field +
  Save button (no modal dialog on macOS, keyboard-first). A
  duplicate name is refused with an inline error — the trunk
  overwrites on save; this shell does not silently replace a
  named preset.
- **D116-7 — Per-account UserDefaults (cycle-116 brief).**
  Keys are `linkpoint.graphics.<sanitizedAccount>.<trunk-key>`
  with the trunk key names verbatim after the prefix. This
  differs from the RenderMode store's file-based home (D57.9)
  — these settings have no core-format file to hand-edit, so
  UserDefaults is the home, the LOD precedent. A later
  consolidation cycle may move all of them to one home; the
  store is the one seam that moves.
- **D116-8 — The four trunk tabs map onto existing macOS
  panes; no control is duplicated.** General lives in this
  pane; Mesh & Avatars' LOD factor stays in the LOD pane and
  ARC stays in the RenderMode pane; Lighting & Shadows stay
  in the Shadows and Glow panes; Hardware & XR's VRAM /
  stereo / IPD / head-tracking have no macOS home yet and are
  not re-built here. The pane's footer says so.

## Divergences (trunk vs macOS)

- **D-116-1 — Battery Saver has no macOS battery to save.**
  On Android it reacts to real battery/thermal state; on
  macOS the monitor feeds it Low Power Mode + thermal state
  only, and the in-app toggle is a manual preference. The
  50–72% scale + 30 FPS cap numbers are identical; the
  trigger surface is not.
- **D-116-2 — V-Sync has no Android surface on macOS.**
  `Surface.setFrameRate` hints and fixed-source compatibility
  do not exist here; the display link is the pacing
  enforcement (D116-5).
- **D-116-3 — Two draw-distance / LOD-factor homes.**
  The LOD pane already holds draw distance (16–512 m,
  default 192, viewer-derived) and the mesh LOD factor
  (0.01–4.0, default 1.0, viewer-derived); this pane holds the
  trunk-mirrored ones (32–512 / 128 and 0.5–4.0 / 1.25). They
  are separate stores with separate defaults until a
  consolidation cycle picks one source of truth (O116.1).
- **D-116-4 — Same name, different pref: `lodFactor`.**
  `MacRenderSettings.lodFactor` (U-57) is the *avatar* LOD
  multiplier (default 0.5); the trunk's `lodFactor` here is
  the *mesh* `RenderVolumeLODFactor` (default 1.25). The
  graphics store never touches `MacRenderSettings.lodFactor`.
- **D-116-5 — Save-preset overwrite.** The trunk overwrites a
  same-named preset on save; this shell refuses the duplicate
  (D116-6).

## Findings

- **F116.1 — The trunk's Prefs KDoc is stale (see D116-1).**
  Three KDoc ranges/defaults (64..256 / 160 m, 300..2000 /
  1200, 0.5..2.0x / 1.0x) disagree with the constants the
  getters actually use (32..512 / 128, 300..2500 / 1000,
  0.5..4.0 / 1.25). The constants win — the preset ladder and
  the trunk's own tests (clamp 256 m in range, clamp 1200
  objects in range, clamp 2.5x LOD in range) agree with them.
- **F116.2 — `SettingsThemeStyle.kt` (+354) is NOT re-mirrored**
  — covered by the cycle-115 equivalents, per the cycle-116
  brief.
- **F116.3 — The `WorldRenderer.kt` hooks (+629/−72) have no
  macOS consumer yet.** The pure functions they call are
  transliterated here; the wiring (draw distance into the
  cull, dynamic-resolution sync, the V-Sync frame gate, the
  shadow-caster filter, streaming tiers, skinning gates) lands
  with the renderer cycle — there is no Filament world view in
  this shell yet, and no C-ABI surface for these settings.
- **F116.4 — `PredictiveTexturePreloader.kt` (+568) is NOT
  mirrored** — it is part of the asset-upload half queued for
  later cycles. The predictive-preloading toggle persists the
  preference now; the preloader itself is O116.3.
- **F116.5 — The trunk panel reads eleven host flows; macOS
  splits them.** Shadow detail/scale, glow, dynamic sky, GPU
  skinning, VRAM, ARC and stereo live in the Shadows, Glow,
  LOD, RenderMode panes (or nowhere yet) — the graphics pane
  reads only its own store plus the live power monitor.
- **F116.6 — Trunk test goldens re-derived in the vectors.**
  Part AG re-pins the clamps, the 7-preset monotonic ladder +
  matching round-trip, the codec round-trip (incl. the
  "Clubbing Mode" / "Photography" fixtures), the shadow
  filter cases, the resolution tiers, the 30 FPS cap on
  60/90/120 Hz, the streaming tiers, the sync intervals, the
  skinning gates, the V-Sync mode resolution, the 30 FPS eco
  cap in every mode, the strict/low-latency parameters, the
  6/90-frame hysteresis, and the 120 Hz → 60 FPS / 90 Hz
  thermal → 30 FPS pacing counts.
- **F116.7 — ARC: two different settings.** The trunk preset's
  `maxAvatarComplexity` (20k–350k slider) is not the U-57
  `MacRenderSettings.maxComplexity` (0 = disabled). The
  graphics preset carries the trunk ARC values; it does not
  apply them to the RenderMode store (D116-3).
- **F116.8 — The Graphics tab is one Form now.** The
  motion-smoothing sections were extracted verbatim into
  `MotionSmoothingSettingsSections` so the tab holds the
  quality sections above them; `MotionInterpolationSettingsView`
  keeps its standalone Form behaviour unchanged.
- **F116.9 — pbxproj ids claimed `...116` / `...117` (hex).**
  Live max was `...115` (`MacWaterRefractionContract.swift`)
  for both FileReference and BuildFile; the two new files take
  the next two suffixes, added to the FileReference section,
  the BuildFile section, the Linkpoint group children, and the
  Sources build phase. Sources count is now 182 Swift files on
  disk.
- **F116.10 — OpenSim probe HTTP 404 = grid listening**
  (http://127.0.0.1:9000/). Disk 53 GB, below the 55 GB floor
  — already reported once, do not re-report; source-only, no
  downloads.
- **F116.11 — OpenSim was DOWN mid-cycle, then back.**
  The AG8 leg failed at ~17:52 CST (connection refused,
  nothing on 9000) although session 548 had verified the grid
  answering at ~17:11 CST; `opensim-instance.service` showed
  active (running) since 17:54:58 CST with a fresh log
  (INITIALIZATION COMPLETE, LOGINS ENABLED) — the service
  restarted itself in between, and the probe passed HTTP 404
  on the re-run. No action taken by this cycle; the grid
  flap is recorded here for the coordinator, not re-reported
  to Joe.

## Base follow-ups recorded (not landed)

- **BF-116-1 — The shared-core half lives in the Android app
  module, not linkpoint-base.** `WorldRenderOptimization`,
  `AdaptiveVSyncController`, `SavedGraphicsPresetCodec` and
  `DevicePowerDisplayMonitor` are `app.linkpoint.viewer.world`
  code, not `commonMain`. If a shared-core version ever lands
  in base, this macOS transliteration is the shape to port —
  but base-seed is untouched this cycle (U-67 in flight, NO
  WORK-QUEUE claim).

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
- No base work (BF-116-1); no live renderer leg (F116.3); no
  Xcode compile here — Apple proof pending (O85-1).

## Open items

- **O116.1 — One source of truth for draw distance + LOD
  factor.** The LOD pane (viewer-derived 192 m / 1.0x) and the
  Graphics pane (trunk-mirrored 128 m / 1.25x) hold the same
  conceptual settings with different defaults and different
  stores (D-116-3). A consolidation cycle must pick one.
- **O116.2 — Full cross-pane preset apply.** Applying a
  built-in or saved preset currently sets only the
  graphics-owned fields (D116-3); shadow detail/scale, glow,
  dynamic sky, GPU skinning, VRAM and ARC in the preset are
  carried, not applied to their owning panes.
- **O116.3 — Predictive preloader wiring.** The toggle
  persists now; the preloader lands with the asset-upload
  half (F116.4).
- **O116.4 — Laptop battery via IOKit + App Nap awareness.**
  The monitor reports the plugged-in desktop assumption
  (D116-4); a real battery read and any App Nap interaction
  are follow-ups, not invented here.
- **O116.5 — Renderer wiring + first build.** A session
  adapter + C-ABI surface for these settings lands with the
  renderer cycle (F116.3); first Xcode build still pending
  (O85-1).

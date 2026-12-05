# 3D render backend selector — macOS spec (mirror cycle 177)

Target: Android trunk commit
`24c0ee3d15400dcffae0caa6d9c50744781fa69e` ("feat:
implement 3D rendering backend selector", Joe, Dec 5
10:54 CST, 32 files +7869/−783, Kaleaon/Linkpoint-Android;
remote head at leg time `98b61e9e`), read in full from the
local Android tree — never briefed from a summary alone.
Design §6: Filament is the decided renderer
(`NEW-VERSION-DESIGN.md`, "DECIDED: Filament").

## What Android 24c0ee3 is

A Filament ↔ OpenGL ES backend selector: `RenderEngineBackend`
enum (filament / opengl_es, DEFAULT filament, `byKey`
fail-open), `RenderBackendProbe` (GLES version probe,
pre-flight decision, Filament→GLES auto-fallback, guarded
engine factory), `WorldRenderEngine` shared contract,
keyed UI re-initialization (`key(renderEngineBackend)` in
`Root.kt`), a Graphics settings radio group + status surface,
a dismissible in-viewport fallback banner, a persisted
`render_engine_backend` preference, and three
backend-agnostic shared files (`SharedSceneCuller`,
`SharedAvatarPoseCoordinator`, `SharedSceneDiagnostics`)
plus two GLES resource files (`MaterialCacheKeys`,
`NativeBufferPool`).

Source pins (all at `24c0ee3`, line numbers in the committed
files — verified by the leg, not briefed):

- `world/WorldRenderEngine.kt:18-48` — `RenderEngineBackend`
  enum (keys `filament` / `opengl_es`, DEFAULT FILAMENT,
  `byKey`); `:50-109` — `WorldRenderEngine` interface.
- `world/RenderBackendProbe.kt:19-36` — `RenderBackendStatus`
  (requested/active, detected GLES major/minor,
  `fallbackOccurred`, `fallbackReason`, `noticeDismissed`,
  `detectedGlesLabel`, `showFallbackBanner`); `:45` —
  `RenderBackendProbe`; `RenderBackendProbe.kt:50`
  `decodeGlEsVersion` (packed `0x00030002` → 3.2);
  `RenderBackendProbe.kt:58` `detectDeviceGlEsVersion`;
  `RenderBackendProbe.kt:68` `evaluatePreFlight` (Filament
  needs GLES 3.0+); `RenderBackendProbe.kt:96`
  `buildInitFailureFallback`;
  `RenderBackendProbe.kt:119` `createEngineWithFallback`.
- `data/Prefs.kt:481` — `renderEngineBackendKey`
  (SharedPreferences key `"render_engine_backend"`).
- `ViewerHost.kt:259-268` — `renderEngineBackend` /
  `renderBackendStatus` flows; `:824`
  `setRenderEngineBackend`; `:836` `updateRenderBackendStatus`;
  `:840` `dismissRenderFallbackNotice`.
- `ui/Root.kt` — `key(renderEngineBackend)` around
  `WorldScreen` (tears down the previous engine + SurfaceView
  and mounts the newly selected backend).
- `ui/GraphicsSettingsSection.kt:392-466` — "3D Render
  Engine" block: title, description, radio rows per backend,
  status surface ("Detected GPU: … · Active: …" + fallback
  reason when degraded).
- `ui/WorldScreen.kt` — `engineSelection =
  RenderBackendProbe.createEngineWithFallback(...)` keyed by
  `remember(renderEngineBackend)`; `:887-961` fallback banner
  (dismissible, "Graphics Settings" button opening Settings).
- `ui/WorldPerformanceOverlay.kt` — `PERF [${stats.engineLabel}]`
  (`WorldRenderer.kt:87` `engineLabel = "Filament"`).
- `world/shared/SharedSceneCuller.kt:41` —
  `SharedSceneCuller` (`NEAR_GUARD_DIST_SQ = 64`, 8 m guard;
  `AVATAR_FRUSTUM_RADIUS = 2.5`);
  `world/shared/SharedSceneCuller.kt:216`
  `LocalLightBudgeter` (`DEFAULT_FILAMENT_MAX_LOCAL_LIGHTS
  = 24`, `DEFAULT_GLES_MAX_LOCAL_LIGHTS = 8`;
  `selectTopLights` scores `effectiveDistSq / intensity`,
  `effectiveDistSq = max(distSq − radius²·0.5, 0)`, skips
  radius ≤ 0.05 or intensity ≤ 0.001, skips beyond
  `maxRange + radius`, deterministic score-then-id order).
- `world/shared/SharedAvatarPoseCoordinator.kt:16` —
  coordinator (`AvatarState` `:19`, `AnimeshState` `:39`,
  `updateJointOverrides` `:62`, `updatePoses` `:98`,
  `poseFor` / `poseRevisionFor` / `isJellyDolled` /
  `jellyDollCount` `:290-297`, `isClassicSlotHidden` `:300`,
  `refreshHiddenClassicSlots` `:310`,
  `flattenBonePalette` `:339`, `attachmentWorldTransform`
  `:351`, `clear` `:383`).
- `world/shared/SharedSceneDiagnostics.kt:17-50` —
  `DiagnosticTextureInfo` / `DiagnosticFaceSnapshot` /
  `DiagnosticDrawnRecord` / `SharedPendingRayTarget`;
  `:60` — `SharedSceneDiagnostics.buildSnapshot`.
- `world/MaterialCacheKeys.kt` — `MaterialCacheKey` sealed
  interface (unlit / lit / lit-skinned keys); 
  `world/NativeBufferPool.kt:19` — `NativeBufferPool`
  (`acquire` / `release` / `withScratch` / `clear`);
  `:145` — `TextureUploadBudget` (per-frame upload budget).

## Decisions

- **D177-1 — ONE backend.** `MacRenderEngineBackend` has
  exactly one case, `.metal` (key `"metal"`, label "Metal
  (Filament)"). Metal is the only Apple backend. The GLES
  files (`GlesWorldRenderer`, `GlesShaderLibrary`, `Gles*`)
  are Android/OpenGL-specific and are NOT ported. The
  selector abstraction is kept whole anyway — key, label,
  summary, `DEFAULT`, `byKey` fail-open, persisted key
  `"render_engine_backend"` (the trunk's string, so a value
  carried over from Android resolves to the same backend) —
  so a future second backend joins the same shape.
- **D177-2 — fallback = graceful degradation, never a
  backend switch.** `activeBackend` stays `.metal` in every
  case; `fallbackOccurred` means the degraded profile
  (D177-3) applies. Rule, mirroring the trunk's
  "Filament needs GLES 3.0+" floor: no Metal device →
  degraded; device without the Metal 3 feature set
  (`MTLGPUFamily.mac2` or `.common3`) → degraded; Filament
  init failure → degraded (`buildInitFailureFallback`,
  detail clipped to 120 chars, same as the trunk).
- **D177-3 — degraded profile.** Shadows off, glow off,
  dynamic sky IBL off, dynamic resolution forced on, draw
  distance capped at the Mid preset (128 m), max objects
  capped at 1000, LOD capped at 1.25x, VRAM capped at 256 MB.
  Pure `degradedSnapshot(from:)`; the profile is computed
  but not applied this cycle — no renderer consumes it yet
  (the LOD precedent).
- **D177-4 — keyed re-init.** The session scaffold's world
  container is `.id(renderBackendStore.backend)` — the macOS
  form of Android's `key(renderEngineBackend)` in `Root.kt`.
  Today the container holds the honest placeholder + the
  banner; the Filament view mounts under the same key in
  the renderer cycle, so a backend change then tears the
  engine down and rebuilds it.
- **D177-5 — settings UI.** A "3D Render Engine" section
  at the top of the Settings window's GRAPHICS tab Form
  (menu bar, Cmd-, — keyboard-first: Tab order, native
  focusable Re-probe button, Escape closes the window).
  The trunk's radio group becomes one selected Metal row —
  a Picker with a single option would offer a choice that
  does not exist — plus the status surface (detected GPU ·
  active backend · fallback reason) and a Re-probe button.
  The banner's "Graphics Settings" action is a
  `SettingsLink`: macOS opens the Settings window but
  cannot deep-link to the Graphics tab, so the user picks
  the tab — stated, not hidden.
- **D177-6 — culler concepts.** Translated as pure scalar
  helpers + `MacLocalLightBudgeter` (Metal cap 24, degraded
  cap 8 — the degraded cap is the macOS form of the trunk's
  GLES cap of 8). The full `collectCandidates` two-pass
  sweep is NOT translated: it needs `SimObject` /
  `SceneStore` / `FrustumCuller`, which do not exist in this
  shell, and the shell's vector types are triply-defined
  (`MacVec3` in CameraPresets.swift:64, Poser.swift:108,
  MacPredictiveTexturePreloader.swift:55 — the pre-existing
  break the mac loop owns), so this file invents no vector
  type and touches none of them. The streaming-priority
  tiers already live here (`MacWorldRenderOptimization.
  avatarStreamingPriorityTier`, cycle 116) and are NOT
  duplicated. The candidate sort tie-breaks by local id
  deterministically; the trunk's stable sort keeps insertion
  order, which this shell cannot reproduce without the scene
  list — recorded, not silently differed.
- **D177-7 — pose-coordinator concepts.** Translated as the
  state-shape half: state maps, revision/lookup API,
  joint-override sync (caller passes pre-extracted maps —
  the shell has no `LlMesh.MeshSkin` for `AvatarRig` to
  extract from), BoM classic-slot visibility set. The pose
  stepping (`updatePoses`, `.anim` blending,
  `AnimationPlayer`, shape morphs, ARC evaluation,
  `flattenBonePalette`, `attachmentWorldTransform`) is NOT
  translated: it needs the `.anim` engine and the
  scene-object type. The renderer cycle fills those in; a
  state with revision 0 has no pose yet and never claims
  one.
- **D177-8 — diagnostics concepts.** The backend status
  line lands in the G-D1 diagnostics sheet (live status
  via the store; nil keeps the old static line) and as a
  session-screen status line; `engineLabel` is "Metal" /
  "Metal (degraded)". The full
  `SharedSceneDiagnostics.buildSnapshot` (per-object face
  snapshots, ray targets, TalkBack nodes) is NOT translated:
  it needs the drawn-object map + session scene surface.
  The perf-overlay `[engine]` tag waits on the world view
  (the macOS overlay surface is `LodDebugOverlay`).
- **D177-9 — NOT ported, recorded.** `MaterialCacheKeys`
  and `NativeBufferPool` / `TextureUploadBudget` are
  GLES/Filament GPU-resource internals with no macOS
  consumer. The texture-upload budget concept already
  exists here as `GpuTextureCache` (256 MiB); no second
  budget is invented.
- **D177-10 — store placement.** The store lives at the
  app level (the graphics-quality-store precedent) and is
  per machine, not per account: the GPU is a machine fact.
  `setAccount` does not exist on it — another account's
  GPU never differs.

## Vectors (R59, fixed Apple `vectors.py`)

- V177-1 `byKey` table: `"metal"` → `.metal`,
  `"METAL"` → `.metal`, `"filament"` / `"opengl_es"` /
  `""` / nil → `.metal` (fail-open to the only backend).
- V177-2 pre-flight table: no-device → degraded with the
  no-device reason; Metal 2 device → degraded with the
  feature-set reason; Metal 3 device → full, no reason.
- V177-3 init-failure fallback: active stays Metal,
  degraded, reason carries the clipped error detail.
- V177-4 degraded profile: Ultra snapshot → shadows 0,
  glow off, sky IBL off, dynamic res on, draw 128 m,
  objects 1000, LOD 1.25x, VRAM 256 MB; a Mid snapshot is
  unchanged except shadows/glow/sky off.
- V177-5 light budgeter goldens: the trunk's scoring
  (score = `max(distSq − r²·0.5, 0) / max(intensity, 0.1)`,
  skip r ≤ 0.05 / intensity ≤ 0.001 / beyond range + r,
  score-then-id order, cap respected) on a 5-light fixture
  with a known winner set; caps 24 / 8.
- V177-6 culler guards: 8 m guard (`distSq 64` boundary),
  draw-distance boundary, candidate ordering (tier, then
  distance, then local id).
- V177-7 pose coordinator: register → revision −1 before
  any pose; override sync marks dirty, clearing the map
  marks dirty with an empty map; `clearOverrideDirtyFlags`
  clears; jelly count; classic-slot set/replace semantics.
- V177-8 Swift balance on every touched Swift file (the
  fixed scanner: strings, interpolation, comments, raw
  strings).
- V177-9 pbxproj referential integrity: the new build-file
  id twice (def + Sources), the new file-ref id thrice (def
  + build-file fileRef + group); ids `...133` are fresh
  (max before this leg was `...132`, AnimConstraints);
  the O144-1 `...12E` collision is untouched.
- V177-10 source pins: every Android file:line above is
  present in the spec; the macOS file names the trunk
  commit `24c0ee3` and no other backend.
- V177-11 wiring: the store is created once at app level
  and passed to the SessionView call site and the Graphics
  tab Form; the session scaffold keys the world container
  by backend and shows the banner + status line; the
  diagnostics sheet receives the live status.

## Findings

- F177-1 — The trunk's `WorldStats.engineLabel` is
  "Filament" (`WorldRenderer.kt:87`); the GLES engine starts
  at "GLES 3.0" (`GlesWorldRenderer.kt:142`) and follows
  `glContext.engineLabel` after init (`:376`, `:435` — the
  ES 2.0 fallback label lives in the context manager).
  macOS's is "Metal" / "Metal (degraded)".
- F177-2 — Android's `Prefs.kt` key and the macOS
  `UserDefaults` key are the same string
  (`"render_engine_backend"`); a carried-over value
  resolves identically.
- F177-3 — The macOS shell has no `import Metal`
  anywhere before this cycle; `MTLCreateSystemDefaultDevice`
  is the first Metal call in the tree. No entitlement is
  needed for a device probe.
- F177-4 — The degraded profile's caps reuse the Mid
  preset's values (128 m / 1000 / 1.25x / 256 MB) rather
  than inventing new numbers — the one place a degraded
  number had to come from, it came from the existing ladder.

## Open items

- O177-1 — First Xcode build (Apple proof pending, the
  standing item): no Swift compile runs on this VM.
- O177-2 — Live backend-switch leg: no renderer exists to
  switch yet; when the Filament view lands under the
  `.id(backend)` key, the switch path needs a live
  Metal-device run (full → degraded on a Metal 2 Mac, and
  a forced init failure).
- O177-3 — Full `collectCandidates` sweep + full
  `buildSnapshot` + pose stepping: renderer-cycle work on
  the scene-object type (D177-6/7/8).
- O177-4 — `MacVec3` / `MacQuat` triplicate break: the mac
  loop owns it; this leg adds no vector type and touches
  none of the three definitions.
- O177-5 — The SettingsLink cannot deep-link to the
  Graphics tab (D177-5); if a deep link ever becomes
  possible, the banner button should use it.

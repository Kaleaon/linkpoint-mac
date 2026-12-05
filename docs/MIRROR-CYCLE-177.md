# Mirror cycle 177 — macOS leg: 3D render backend selector (Android 24c0ee3)

- **Target:** Android remote `24c0ee3d15400dcffae0caa6d9c50744781fa69e`
  — `feat: implement 3D rendering backend selector` (Joe, Dec 5
  10:54 CST), 32 files +7869/−783, in Kaleaon/Linkpoint-Android.
  Read in full from `~/workspace/linkpoint-android` (remote head
  `98b61e9e` at leg time; Android head has since moved to
  `81ff505b` — a later commit, not this target).
- **Result: LANDED** (code + record; see push shas below).
- **Date:** 2026-12-05 ~12:15–12:50 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 662 COMPLETE ~12:03 CST (Appetize run 138
  GREEN, no code push); the lock did not apply and no 20-min
  Apple loop session was in flight at cycle start. This file is
  the macOS leg's record. Base-seed untouched (no shared-core
  part — trunk-only; no WORK-QUEUE claim). The stranded macOS
  cycle-88 record commit `c40ef47` was NOT pushed (needs Joe's
  go-ahead on the flagged fetch; not re-asked, not re-reported
  as new).

## Files landed

- `Linkpoint/MacRenderBackend.swift` (new) — the selector
  abstraction in macOS form: `MacRenderEngineBackend`
  (one case, `.metal` — D177-1), `MacMetalCapability` +
  `MacRenderBackendProbe` (device probe, pre-flight,
  init-failure fallback, degraded profile — D177-2/3),
  `MacRenderBackendStatus`, `MacWorldRenderEngine` protocol
  (the seam; no conforming type yet), `MacRenderBackendStore`
  (UserDefaults key `"render_engine_backend"`, the trunk's
  string), `MacSceneCulling` + `MacLocalLightBudgeter`
  (Metal cap 24 / degraded cap 8 — D177-6),
  `MacAvatarPoseCoordinator` state-shape half (D177-7),
  `MacRenderBackendSettingsSections` (Settings GRAPHICS tab
  section — D177-5), `MacRenderFallbackBanner` (D177-4).
- `Linkpoint/LinkpointApp.swift` — app-level
  `renderBackendStore` + SessionView argument + the new
  section at the top of the Graphics tab Form.
- `Linkpoint/SessionView.swift` — `renderBackendStore`
  property, the world container keyed `.id(backend)`, the
  degraded-mode banner + status line, live status into the
  diagnostics lines.
- `Linkpoint/Diagnostics.swift` —
  `MacDiagnosticsSummary.lines` gains optional
  `renderBackendStatus` (nil keeps the old static line).
- `Linkpoint.xcodeproj/project.pbxproj` — new file ids
  `...133` (build-file twice, file-ref thrice; max before
  this leg was `...132`, AnimConstraints; O144-1 `...12E`
  collision untouched; next claim stays `0x134`).
- `docs/RENDER-BACKEND-MACOS.md` (new) — parity spec
  (decisions D177-1..10, vectors V177-1..11, findings
  F177-1..4, open items O177-1..5).
- `docs/MIRROR-CYCLE-177.md` (this file) — cycle record.
- `README.md` — cycle-177 status line.
- `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/vectors.py`
  (outside the repo) — R59 tree + landed + dispatch +
  summary label. Shared file: the parallel cycle-177 iOS
  leg owns R59i in the same file (its functions intact, no
  name collided; F144.2 pattern).

## Trunk source (re-read from the committed remote commit, not briefed)

- `WorldRenderEngine.kt:18-48` — enum (keys `filament` /
  `opengl_es`, DEFAULT FILAMENT, `byKey`); `:50-109` —
  interface. `RenderBackendProbe.kt:19-36` — status;
  `:50` packed-version decode (`0x00030002` → 3.2); `:58`
  device probe; `:68` pre-flight (Filament needs GLES 3.0+);
  `:96` init-failure fallback; `:119` guarded factory.
  `Prefs.kt:481` — key `"render_engine_backend"`.
  `ViewerHost.kt:259-268` flows; `:824` set; `:836` update;
  `:840` dismiss. `Root.kt` — `key(renderEngineBackend)`.
  `GraphicsSettingsSection.kt:392-466` — radio rows + status
  surface. `WorldScreen.kt` — keyed `remember`, `:887-961`
  banner. `WorldStats.engineLabel` — "Filament"
  (`WorldRenderer.kt:87`), GLES "GLES 3.0"
  (`GlesWorldRenderer.kt:142`, follows `glContext.engineLabel`
  `:376`/`:435`).
- Shared files: `SharedSceneCuller.kt:41` (`NEAR_GUARD_DIST_SQ
  = 64`, `AVATAR_FRUSTUM_RADIUS = 2.5`); `:216`
  `LocalLightBudgeter` (caps 24 / 8; score =
  `max(distSq − r²·0.5, 0) / max(intensity, 0.1)`).
  `SharedAvatarPoseCoordinator.kt:16` (`AvatarState` `:19`,
  `AnimeshState` `:39`, `updateJointOverrides` `:62`,
  `updatePoses` `:98`, lookups `:290-297`, classic slots
  `:300-310`, `flattenBonePalette` `:339`,
  `attachmentWorldTransform` `:351`, `clear` `:383`).
  `SharedSceneDiagnostics.kt:17-50` record types; `:60`
  `buildSnapshot`. `MaterialCacheKeys.kt`,
  `NativeBufferPool.kt:19` / `:145` — NOT ported (D177-9).
- The GLES renderer files (`GlesWorldRenderer`,
  `GlesShaderLibrary`, `Gles*`) are Android/OpenGL-specific
  and are NOT ported (D177-1).

## Verification

- R59 tree-mode run: **33/0/0** (targeted run of the new
  function in the fixed `vectors.py`; the full-suite run
  follows the fill push — see below).
- Swift balance clean on all touched Swift files (fixed
  scanner, depth 0) — via R59.
- Remote heads re-read fresh immediately before pushing
  (heads.py / gh.py): mac `9b3dd2e6` (tree `bead49a1` ==
  local parent tree) at push-gate time; Android `24c0ee3`
  confirmed as the target.
- Disk 59 GB free — above the 55 GB floor; no downloads,
  no localhost servers opened (nothing to bind; 18777 not
  needed this cycle). No live login; no OpenSim leg needed
  (no network leg in this chunk).

## What could NOT be verified

- No Xcode here — no Swift compile, no test run here.
  Apple proof pending (O177-1).
- No live Metal-device run: the probe reads the real device
  only on a Mac with Xcode / the app running; the pre-flight
  goldens are pinned by pure-function vectors, not by a
  device read (O177-2).
- The pre-existing MacVec3/MacQuat triplicate break stands
  (mac loop owns it). This leg adds no vector type and
  touches none of the three definitions (O177-4).

## Push

- Remote mac head re-read fresh immediately before pushing:
  `9b3dd2e6` (tree `bead49a1` == local parent tree
  `fe84164`, unchanged).
- Code commit: local `c71dd63ed6012e112c6e032b45e7eed40c4ed518`
  → remote `ad122ca5259f3ca1f2d30564bbbe0274ccdf9e12`
  (tree `2c4ed3c150f56d057e00b512b628306dcefd7bf4` == local
  tree, parent exactly `9b3dd2e673b1519ac416f2b139aa91b04fdab696`,
  patch_ref 200, readback confirms sha/tree/parent/message).
- Record commit: local `6b4a918edddfaff58e111e108e9909cac3f3b5f5`
  → remote `6be9a0959079d672b93047fc9d29960f139bf956`
  (tree `d20cb0b54d1310851c53f15144f83dac980582e9` == local
  tree, parent exactly `ad122ca5259f3ca1f2d30564bbbe0274ccdf9e12`,
  patch_ref 200, readback confirms sha/tree/parent/message).
- Fill commit: local TBD → remote TBD
  (tree TBD == local tree, parent exactly TBD,
  patch_ref 200, readback confirms sha/tree/parent/message).

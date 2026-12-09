# Filament render policy — macOS parity spec (mirror cycle 369)

Target: Android 2.0.5 landing `853f4c00`
(`853f4c00de4f3b547d96b8634549550af847167a`, parent
`d7557524`, 2026-12-09T19:39:31Z) — MATERIALS/RENDERER
half only. The UI-shell half (ClassicAppShells /
LiquidGlassShaders / SkinNativeControls + UI deltas) is
cycle 370 — not this spec.

Android commit message: "feat(materials): enable depth
culling and correct sky dome clipping". 43 files in the
commit; the 14 materials/renderer files + 2 test files
are this cycle's source. The rest (ViewerHost glass
state, Prefs, LayoutPacks/Palettes/Theme, UI screens,
ThemeAndLayoutTest et al.) belong to cycle 370.

## 1. Surface table — Android source → macOS mirror

All Android pins are at `853f4c00` (verified by blob
fetch this cycle, not trusted from the brief).

| Android source | macOS mirror |
|---|---|
| `core/.../scene/FilamentRenderPolicy.kt` (added, 202 lines) — `REVERSED_Z_FAR_PLANE_NDC` :62, `MAX_BLOOM_HIGHLIGHT_CLAMP` :65, `MAX_FILAMENT_BLOOM_STRENGTH` :68, `SAFE_FILAMENT_BLOOM_LEVELS` :71, `MAX_FILAMENT_GOD_RAYS_STRENGTH` :74, `resolvePostProcess` :80-129, `resolveViewFog` :131-174, `resolveDynamicResolutionEnabled` :176-180, `resolveGodRaysStrength` :182-191, `resolveSkyAuroraStrength` :193-201 | `Linkpoint/MacFilamentRenderPolicy.swift` — pure-Swift, same constants, same guards/caps, same magic numbers. `MacFilamentPostProcessPlan` / `MacFilamentViewFogPlan` mirror the trunk data classes field for field. Consumes the already-mirrored `MacRenderDebugFilter`, `MacAuroraRenderSettings`, `MacAuroraAtmosphereFrame`, `macResolveGlowBloom` / `MacGlowSettings` instead of re-deriving glow math. |
| `core/.../diagnostics/SceneDiagnostics.kt:30-65` — `RenderDebugFilter` gains `showCloudsAndStars` :33, `showSkyAurora` :34, `showGodRays` :35, `showFilamentBloom` :36, `showFilamentViewFog` :38 (default false), `enableDynamicResolution` :39; `hasActiveOverrides` :55-60 | `Linkpoint/MacSharedSceneCuller.swift` — `MacRenderDebugFilter` gains the same six fields with the same defaults, same `hasActiveOverrides` additions. |
| `core/.../diagnostics/SceneDiagnostics.kt:212-228` — `RenderPipelineTelemetry` (15 fields); `:255` — `pipelineTelemetry` field on `SceneDiagnosticsSnapshot`; `:682-695` — formatter section | `Linkpoint/MacRenderPipelineTelemetry.swift` — `MacRenderPipelineTelemetry` (15 fields, verbatim) + `MacRenderPipelineTelemetryFormatter.markdownLines` (same section, same order/wording, `%.2f`/`%.3f`). `MacDiagnosticsSummary.lines` (`Diagnostics.swift`) takes an optional `pipelineTelemetry` and appends the section. macOS has NO scene-diagnostics snapshot yet (O369-2) — the snapshot field lands when that snapshot lands; the struct does not change. |
| `app/.../world/EnvironmentRenderer.kt` — `setLayerVisibility(showSky, showWater, showCloudsAndStars)` + `lastAppliedGodRaysStrength` / `activeGodRaysStrength` + `updateAurora` effective strengths | `Linkpoint/AuroraPass.swift` — `updateAurora` gains `effectiveAuroraStrength` / `effectiveGodRaysStrength` (default = frame values, existing callers unchanged) + `lastAppliedGodRaysStrength` / `activeGodRaysStrength`; `hideAll()` zeroes the tracked strength. The `showGodRays` / `showSkyAurora` / isolation gates live in the policy resolvers, not in the pass — exactly as the trunk resolves them in `WorldRenderer` before calling `updateAurora`. |
| `app/.../world/WorldRenderer.kt` — `syncGlow` → `resolvePostProcess` plan, `syncAuroraFog` → `resolveViewFog` plan, aurora/god-ray effective strengths, diagnostics `pipelineTelemetry` | No macOS world view exists yet (O369-1): no `syncGlow` / `syncAuroraFog` call site to convert. The plans are resolved by the policy and consumed by `MacAuroraPass` (effective strengths) and the diagnostics formatter. The world-view chunk wires `resolvePostProcess` / `resolveViewFog` at the same call points when it lands. |
| `app/.../world/Materials.kt` — clouds/stars via `MobileMaterialCompiler.loadOrCompile(..., preferSourceOverAsset = true)` with asset fallback | macOS has no `MobileMaterialCompiler` analogue and no Filament material compilation on this VM (O369-4, TODO below). The compiled `.filamat` assets are consumed as-is; the source-vs-compiled decision is recorded, not invented. |
| `app/.../world/gles/GlesWorldRenderer.kt` + `GlesSceneDiagnostics.kt` + `world/shared/SharedSceneDiagnostics.kt` — `pipelineTelemetry` passthrough (GLES leg) | No macOS analogue: the GLES leg does not exist on macOS. The Filament leg is the only telemetry producer here. |
| `core/src/test/.../FilamentRenderPolicyTest.kt` (added, 248 lines) — 6 tests, goldens pinned §3 | `Linkpoint/MacFilamentRenderPolicyTestVectors.swift` — `MacFilamentRenderPolicyTestVectors.checkAll() -> [String]` (empty = pass), same six cases, same inputs, same expected values. One translation: the V6 backend label is "Filament (Metal)" where the trunk pins "Filament (OpenGL ES)". |
| `app/src/test/.../FilamentAtmosphereMaterialsTest.kt` (added, 96 lines) + `CloudMaterialTest.kt` / `StarMaterialTest.kt` deltas | NOT mirrored as Swift: they assert compiled-`.filamat` behaviour on Android (material compile + parameter binds). macOS has no material-compilation path on this VM to assert against; the material behaviour is specified in §2 below and verified at the first Xcode build (O369-4). |

## 2. Sky-dome / depth-culling parity spec (Filament on Metal, macOS)

The 853f4c00 materials change, translated to the macOS
Filament/Metal consumption:

- **1050 m dome, 1100 m far plane.** Every sky-layer
  vertex shader follows the camera on a 1050 m dome
  (`getWorldCameraPosition() + getPosition().xyz * 1050.0`
  through Filament's projection matrix), under the trunk
  camera far plane (`WorldRenderer.CAMERA_FAR` = 1100 m,
  mirrored as `macSunCameraFar` in `SunShadow.swift`)
  and above the 512 m maximum draw distance. Pinned in
  Swift as `MacFilamentRenderPolicy.skyDomeRadiusMeters =
  1050`. The dome therefore sits behind every drawn
  object and hardware depth testing is exact.
- **Reversed-Z far plane.** Filament 1.81 uses a
  reversed-Z depth buffer (`1.0` = near, `0.0` = far).
  Sky shaders pin clip-space Z to `0.0` (far plane),
  NEVER `clip.w` (`z/w = 1.0`, near plane). Pinned as
  `MacFilamentRenderPolicy.reversedZFarPlaneNDC = 0.0`.
  The pre-853f4c00 `clip.xyww` pin is the bug this
  cycle corrects — it put the dome at the near plane.
- **`depthCulling : true` on every sky layer.**
  `aurora_sky.mat:8`, `clouds.mat:12`,
  `god_rays.mat:8`, `stars.mat:10` (asset copies) and
  `materials/clouds.mat:25`, `materials/stars.mat:24`
  (source tree). Foreground terrain/prims/avatars
  occlude aurora, clouds, stars, and god rays through
  the hardware depth test instead of the dome painting
  over them.
- **Discard below threshold, never black fill.** Aurora
  (`aurora_sky.mat:38`), clouds (`clouds.mat:66,144`),
  god rays (`god_rays.mat:37,55`), stars (`stars.mat:53`)
  `discard` when the layer contributes nothing
  (elevation ≤ 0.05 / strength ≤ 0.005 / alpha ≤ 0.001 /
  intensity ≤ 0.002). The old `baseColor = vec4(0.0);
  return` wrote a black quad that still cost a blend
  and could veil the viewport; discard leaves the pixel
  untouched.
- **Premultiplied-alpha clouds.** `clouds.mat:157`
  (`materials/clouds.mat:189`): `baseColor =
  vec4(mapped * alpha1, alpha1)` for Filament's
  `transparent` blend (`ONE / ONE_MINUS_SRC_ALPHA`), so
  clear sky (alpha = 0) never adds a translucent white
  haze veil. The `alpha1 <= 0.001` discard at
  `clouds.mat:144` is the same rule's other half.
- **God-rays retune** (`god_rays.mat:50-53`): radial
  decay `exp(-dist * 2.45) * (0.35 + 0.90 * rayPattern)`
  (was `2.15` / `0.45 + 0.95`), core glow `exp(-dist *
  9.0) * 0.24` (was `7.5` / `0.42`), intensity `clamp(...
  * 0.42, 0.0, 0.45)` (was `0.52` / `0.85`). Depth at
  exactly 1050 m via `getClipFromViewMatrix() * vec4(0,
  0, -1050, 1)` (`god_rays.mat:28-29`), so opaque world
  geometry occludes the rays.
- **Policy caps (guard rails, not tuning):** bloom
  strength ≤ 0.28 (`* 0.35`, floor 0.02), highlight
  clamp 4.0, bloom levels 3, bloom resolution ≤ 384,
  god-ray strength ≤ 0.45 (`* 0.65`), aurora strength
  ≤ 1.0, view fog off by default and always off
  underwater, Z-up-safe fog when opted in
  (`heightFalloff = 0`, `height = 0`, `fogColorFromIbl =
  false`, `inScatteringSize = -1`, opacity ≤ 0.45,
  density ≤ 0.012).

### macOS material-source vs compiled-override decision

TODO(first-Xcode-build) — NOT decided this cycle, do
not invent a Metal material pipeline:

- Android consumes the materials two ways: the
  checked-in compiled `.filamat` assets under
  `app/src/main/assets/materials/`, and (for clouds and
  stars after 853f4c00) a mobile-compiled override from
  the `.mat` source via `MobileMaterialCompiler`
  (`preferSourceOverAsset = true`, asset fallback).
- macOS has no `MobileMaterialCompiler` analogue, no
  `matc` invocation wired into the mac-seed build, and
  no Filament material compilation on this Linux VM.
  The macOS shell therefore consumes the shared
  compiled materials as-is until the first Xcode build
  settles one of: (a) check the shared `.filamat`
  assets into the mac repo and load them, (b) compile
  the shared `.mat` sources with `matc` targeting
  Metal at build time, or (c) a macOS-side runtime
  compile. The decision is Joe's / the first-Xcode-build
  chunk's; the Swift policy side is identical under all
  three because it only resolves plans and strengths.
- The `.mat` sources themselves are Filament material
  language, not platform code: the 853f4c00 shader edits
  (1050 m dome, `depthCulling : true`, discard rules,
  premultiplied alpha, god-ray retune) apply verbatim
  to the Metal consumption — the same source compiles
  for Metal. No macOS-specific shader edit is claimed.

## 3. Test-vector goldens (from `FilamentRenderPolicyTest.kt`)

- V1 — View fog disabled by default (fogDensity 0.04,
  draw 128 m, far 1100 m, default filter): `enabled =
  false`, `heightFalloff = 0`, `fogColorFromIbl =
  false`, `inScatteringSize < 0`. Underwater opt-in
  (fogDensity 0.08, `showFilamentViewFog = true`):
  still `enabled = false`.
- V2 — Opt-in (fogDensity 0.5): `enabled = true`,
  `heightFalloff = 0`, `height = 0`,
  `fogColorFromIbl = false`, `inScatteringSize < 0`,
  `maximumOpacity = 0.45` (0.5 × 14 clamped),
  `density = 0.012` (0.5 × 0.25 clamped).
- V3 — Post-process (settings + frame bloom 1.5):
  active, `bloomStrength = 0.28` (1.5 × 0.35 clamped),
  `highlightClamp = 4.0`, `levels = 3`,
  `anamorphism = 1.0`, `lensFlare = false`,
  `resolution = 384` (512 clamped). Disabled by
  filter (`showFilamentBloom = false`) or by user
  (`glowOn = false`): off, strength 0.
- V4 — God rays raw 1.0 → `0.45` (1.0 × 0.65 clamped);
  `showGodRays = false` → 0; NaN → 0; aurora
  `showSkyAurora = false` → 0; `isolatedLocalId = 42`
  → 0; dynamic resolution on by default, off when the
  filter disables it.
- V5 — Default filter reports no overrides; each of
  `showCloudsAndStars = false`, `showSkyAurora =
  false`, `showGodRays = false`, `showFilamentBloom =
  false`, `showFilamentViewFog = true`,
  `enableDynamicResolution = false` reports one.
- V6 — Formatter: telemetry section header present,
  backend label present, `highlightClamp=`4.00``,
  `**Filament View Fog:** enabled=`false`,
  iblColor=`false``.

Verified this cycle (Linux side, no Xcode): the
`vectors.py` Swift balance scanner reports 0 errors on
all six touched Swift files; the golden numbers were
recomputed from the formulas in Python (0.28 / 384 /
0.45 / 0.012 / 0.45 all reproduce); the pbxproj
referential check passes (new files once in Sources +
group, 265/265 Swift files referenced). Apple proof
pending — no Xcode compile on this VM.

## 4. What is NOT in this cycle (honest gaps)

- O369-1 — No live call site resolves a
  post-process / view-fog plan yet: the macOS world
  view is not built. `MacFilamentRenderPolicy` is
  consumed by `MacAuroraPass` (effective strengths)
  and the diagnostics formatter only.
- O369-2 — No macOS scene-diagnostics snapshot exists,
  so `SceneDiagnosticsSnapshot.pipelineTelemetry` has
  no macOS field yet; `MacDiagnosticsSummary.lines`
  carries the telemetry as an optional parameter
  instead.
- O369-3 — No cloud/star entity management exists on
  macOS: `showCloudsAndStars` is filter-model only.
  The environment-layer visibility adapter for
  clouds/stars lands with the layers.
- O369-4 — Material-source vs compiled-override
  decision (see §2): TODO(first-Xcode-build).
- O369-5 — No Settings-window pane for the new
  diagnostic toggles: the Settings window exists, but
  no store owns the render debug filter and no 3D
  Diagnostics Inspector view exists yet to host the
  toggles. Model + adapter only this cycle; the pane
  lands with the inspector.
- No forward/back dispatch touched; no movement state
  read or written (this cycle is renderer-only).

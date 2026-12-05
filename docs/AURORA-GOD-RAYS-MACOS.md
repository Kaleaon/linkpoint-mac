# Aurora / god rays — macOS parity spec (mirror cycle 181)

- **Target:** Android commit `c6c98df0240e3a160b5a2f161b986698dfb8363a`
  ("feat(graphics): add atmospheric aurora and god rays", landed
  13:40:47 CST Dec 5, 2026; parent `b9b7629c`, remote head of
  Kaleaon/Linkpoint-Android at cycle start). 55 files, read from
  the compare `b9b7629c...c6c98df0` re-verified read-only this
  cycle (ahead_by 1, behind_by 0; single commit) plus full-file
  reads of the aurora files at `c6c98df0` via the contents API.
- **Result: LANDED** (shell surface + parity spec; the renderer
  remainder — a live world view driving the solver per frame —
  is honestly deferred, O85-1).
- **Date:** 2026-12-05 ~14:46–15:10 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 670 COMPLETE ~14:38 CST (clear at cycle
  start), but per the brief the macOS leg records the cycle in
  the repo docs instead (append race with the Apple loop). The
  stranded macOS cycle-88 record commit `c40ef47` stays HELD
  (not pushed, not re-asked). No Xcode compile — Apple proof
  pending.
- **Files landed:** `Linkpoint/AuroraAtmosphere.swift` (new —
  solver + settings shape + frame + fog/bloom resolvers),
  `Linkpoint/AuroraPass.swift` (new — sky-dome + god-ray pass
  state machine + backend protocol + material contract),
  `Linkpoint/AuroraSettings.swift` (new — store + Settings
  AURORA pane), `Linkpoint/LinkpointApp.swift` (aurora store +
  Aurora tab after Glow), `Linkpoint.xcodeproj/project.pbxproj`
  (three files registered, ids `...00000136` / `...00000137` /
  `...00000138`), `README.md` (cycle-181 status line),
  `docs/AURORA-GOD-RAYS-MACOS.md` (this file),
  `docs/MIRROR-CYCLE-181.md` (cycle record).

> **FIRST XCODE BUILD banner — the unpinned export shapes.**
> The adapter that builds `MacAuroraEnvInput` from the base
> `EnvSample` (F181-B2) must confirm, in the generated
> Kotlin/Native header, before writing the adapter:
>   * `SkyState.lightDirection` — DoubleArray export spelling
>     ([Double]? / NSData?).
>   * `EnvSample.lightColor` / `ambientColor` — derived getters
>     (`sunDiffuse` by day, `moonDiffuse` by night; `sky.ambient`
>     by day, `moonAmbient` by night); confirm they export at all
>     as Kotlin properties, or read the two branches from
>     `SkyState` + `Sky` and re-derive in the adapter (the
>     branches are pinned in §3, never guessed).
>   * `Sky.cloudPosDensity1` — DoubleArray export spelling; the
>     solver reads index 2 only (default 0.35 when absent).
>   * `MacCameraPose` vs the base `CameraPose` — the solver takes
>     the shell's `MacCameraPose` (eye / center / up /
>     fovYDegrees, Z-up); the adapter converts, it never
>     re-derives the basis.
> Do NOT work around a missing base field by computing any of
> these in Swift from other values: shared behaviour travels via
> linkpoint-base, always.

## §1 — Surface table (trunk → macOS)

Trunk paths are `Kaleaon/Linkpoint-Android` at `c6c98df0`
unless noted. "Landed" means the macOS shell now holds the
mirror; "spec" means the contract is pinned here and the live
half waits on the world view (O85-1); "carried" means the
trunk change is recorded in §8 and NOT folded into this cycle.

| Trunk file (pin) | What it is | macOS disposition |
|---|---|---|
| `core/.../env/AuroraAtmosphere.kt` (new, 260 lines; settings :17-44, frame :49-69, solver :85-241, `smoothstep` :244, helpers :250-259) | `AuroraRenderSettings`, `AuroraAtmosphereFrame`, `AuroraAtmosphere.evaluate` — the whole model | **Landed** — `AuroraAtmosphere.swift`: `MacAuroraRenderSettings`, `MacAuroraAtmosphereFrame`, `MacAuroraAtmosphere.evaluate`, line-for-line port (§3) |
| `app/.../assets/materials/aurora_sky.mat` (new, 53 lines) | Unlit additive aurora-curtain sky-dome material | **Spec landed** — quoted verbatim in §5; `MacAuroraMaterialContract` pins names/geometry; live `.mat` waits on the world view (O87-1) |
| `app/.../assets/materials/god_rays.mat` (new, 54 lines) | Unlit additive radial god-ray fullscreen material | **Spec landed** — same as above |
| `app/.../world/EnvironmentRenderer.kt` (:72-73 materials, :86-93 entities, :109-110 active flags, :428 `buildAuroraSky`, :445 `buildGodRays`, :485 `updateAurora`, :1081+ destroy) | Filament aurora dome + god-ray quad entities, per-frame uniform push + visibility gating | **Landed** — `AuroraPass.swift`: `MacAuroraPass` state machine + `MacAuroraPassBackend` protocol (§4) |
| `app/.../world/Materials.kt` (:161-164 `auroraSky` / `godRays`, :824-825 destroy) | On-device filamat compile of the two materials (nullable) | **Spec** — names pinned in `MacAuroraMaterialContract`; live compile waits on the world view |
| `app/.../world/WorldRenderer.kt` (:436 `auroraSettings` var, :1198-1211 per-frame `evaluate` + `updateAurora` + `syncAuroraFog`, :3235-3239 `syncGlow` aurora half, :3262 `syncAuroraFog`) | Per-frame call site + fog/bloom consumers | **Landed as contract** — `MacAuroraFogOptions` + `MacAuroraBloom` pure resolvers; live per-frame drive waits on the world view (O181-2) |
| `app/.../world/WorldRenderEngine.kt` (:73 `auroraSettings` var) | Engine-interface aurora config slot | **Recorded** — the macOS session adapter gains the slot when it lands (O181-3); no interface exists yet |
| `app/.../world/RenderBackendProbe.kt` (:129 `sharedResourcePool` param) | Adaptive-pipeline plumbing, not aurora | **Carried** (§8) — not aurora, not folded in |
| `app/.../world/gles/GlesEnvironmentPasses.kt` (:199 `drawSky`, :214-217 aurora uniforms, :234 `drawTerrain`, :244-247 fog uniforms) | GLES backend consumes the same frame | **Recorded, not mirrored** — macOS is Filament-on-Metal only; there is no GLES backend to mirror into |
| `app/.../world/gles/GlesWorldRenderer.kt` (evaluate + frame threading, `latestAuroraFrame`) | GLES per-frame drive + offscreen bloom gate | **Recorded, not mirrored** — GLES-only (§8) |
| `app/.../world/gles/GlesPostBloomPass.kt` (new, 299 lines) | GLES bloom post pass (reads `aurora.bloomEnabled`) | **Carried** (§8) — GLES-only, not aurora's Filament half |
| `app/.../viewer/ViewerHost.kt` (:25 import, :325-335 `auroraSettings` flow, :868-911 eight setters) | Host-side settings flow + persistence writes | **Landed as store paths** — `MacAuroraSettingsStore.update` + `AuroraSettingsView` bindings; the host flow itself is the session adapter's job (O181-3) |
| `app/.../viewer/data/Prefs.kt` (:514-551 seven aurora keys) | SharedPreferences keys + defaults + clamps | **Landed** — `MacAuroraSettingsStore`, key `linkpoint.auroraSettings` (UserDefaults JSON, §2) |
| `app/.../viewer/ui/GraphicsSettingsSection.kt` (:103 collect, :557-558 progressive row, :619-672 LIGHTING "Aurora Atmosphere & Shaders") | Graphics settings LIGHTING tab | **Landed** — `AuroraSettingsView` (§2) |
| `app/.../viewer/ui/PhototoolsDrawer.kt` (:86 collect, :283-333 "Atmosphere & Aurora") | PhotoTools force-preview chip + four sliders | **Landed, re-placed** — the chip + sliders live in the AURORA pane, not a drawer (D181-4) |
| `app/.../viewer/ui/WorldScreen.kt` (`LaunchedEffect(auroraSettings) { renderer.auroraSettings = ... }`) | Settings → renderer push seam | **Recorded** — the session-cycle push seam (O181-3) |
| `core/.../ViewerSession.kt` (aurora mentions are comments only) | "Aurora-style zero-screen instant intra-region jump" — a naming echo, no aurora surface | **No surface** — nothing to mirror |
| `app/.../res/values/strings.xml` (hover-height strings) | Avatar hover-height UI strings, bundled in the same commit | **Carried** (§8) — not aurora |
| `core/.../AuroraAtmosphereTest.kt` (new, 162 lines, 3 tests) | Trunk solver tests | **Vectors** — V181-1..3 (§6) |
| `public/assets/aistudio/screenshot_1_b14490be.png` (new, stray) | Stray AI Studio screenshot bundled in the commit | **NOT copied** — a stray asset, never a shell file (§8) |

## §2 — Settings (trunk `Prefs.kt` → macOS store)

The seven persisted keys, field for field (trunk
`Prefs.kt:514-551`; store `AuroraSettings.swift`):

| Setting | Trunk key / default | macOS field / default | Range / clamp |
|---|---|---|---|
| God rays enabled | `aurora_god_rays_enabled` / `true` | `godRaysEnabled` / `true` | — |
| God-ray intensity | `aurora_god_rays_intensity` / `0.65` | `godRaysIntensity` / `0.65` | [0, 1] |
| Sky aurora enabled | `aurora_sky_enabled` / `true` | `skyAuroraEnabled` / `true` | — |
| Sky aurora intensity | `aurora_sky_intensity` / `0.55` | `skyAuroraIntensity` / `0.55` | [0, 1] |
| Fog density multiplier | `aurora_fog_density_multiplier` / `1.0` | `fogDensityMultiplier` / `1.0` | [0, 2] |
| Bloom strength | `aurora_bloom_strength` / `0.55` | `bloomStrength` / `0.55` | [0, 1.5] |
| Progressive avatar streaming | `aurora_progressive_avatar_streaming` / `true` | `progressiveAvatarStreaming` / `true` | — |
| Force sky aurora preview | **no key** — `ViewerHost.kt:332` hardcodes `false` | `skyAuroraForcePreview` / `false` | **session-only, never persisted** |

Pane mapping (trunk `GraphicsSettingsSection.kt:619-672` →
`AuroraSettingsView`): the LIGHTING tab's "Aurora Atmosphere
& Shaders" section becomes the AURORA pane's first section —
god-rays toggle + intensity slider (shown only while enabled),
sky-aurora toggle + intensity slider (shown only while
enabled), the force-preview toggle (from the PhotoTools chip,
`PhototoolsDrawer.kt:285-290`), the fog-density slider (0–2×),
the bloom slider (0–1.5×, disabled while glow is off — the
trunk's `enabled = glowOn`), and the "Progressive Avatar
Load-In" row (from the OTHER section, `:557-558`) in the
pane's Streaming section with the honest not-enforced note
(D181-5). Reset restores the trunk defaults above. The pane
is a tab of the menu-bar Settings window (⌘,), keyboard-first,
per-machine UserDefaults persistence (the LOD precedent).

## §3 — The solver, rule by rule

`MacAuroraAtmosphere.evaluate` ports
`AuroraAtmosphere.evaluate` (`AuroraAtmosphere.kt:85-241`)
line for line. Inputs: `MacAuroraEnvInput` — exactly the
`EnvSample` fields the solver reads (`SkyState.lightDirection`
+ `sunUp`; `EnvSample.lightColor` = `sunDiffuse` by day,
`moonDiffuse` by night; `EnvSample.ambientColor` = raw
`Sky.ambient` by day, fixed moon ambient by night — deliberately
NOT `SkyState.sunAmbient`; `Sky.hazeDensity` / `hazeHorizon` /
`blueHorizon` / `cloudPosDensity1` (index 2 only); `Water.fogColor`
/ `fogDensity` / `fogMod`) — plus `MacCameraPose`, aspect ratio,
water height, time, settings, and the glow gate. Z-up region
coordinates throughout.

- **R181-1 — Camera basis.** `fwd = normalizeOrDefault(center
  − eye, (1,0,0))`, `upHint = normalizeOrDefault(up, (0,0,1))`,
  `right = normalizeOrDefault(fwd × upHint, (0,−1,0))`, `camUp =
  normalizeOrDefault(right × fwd, (0,0,1))` (D181-1: the
  fallbacks differ per call — `MacVec3.normalized()` always
  falls back to (1,0,0) and is NOT used). Light direction is
  normalized with a 1e-5 length floor.
- **R181-2 — Screen projection.** Aspect clamped [0.35, 4.0];
  FOV clamped [25°, 120°]; `tanHalfY = max(tan(fov/2), 0.1)`;
  `projDenom = max(forwardDot, 0.12)`; NDC clamped [−1.6, 1.6];
  `sunScreenU/V = ndc × 0.5 + 0.5`.
- **R181-3 — God-ray envelope.** `strength = intensity ×
  alignment × horizonFade × goldenHourBoost × cloudAccent ×
  bodyScale × offScreenFade`, clamped [0, 1], where `alignment =
  smoothstep(0.12, 0.96, forwardDot)`, `horizonFade =
  smoothstep(−0.08, 0.12, lz)`, `goldenHourBoost = 1 + 0.35 ×
  (1 − smoothstep(0.08, 0.65, |lz|))`, `cloudAccent = 0.78 +
  0.32 × smoothstep(0.05, 0.55, coverage) × (1 − 0.55 ×
  smoothstep(0.75, 1, coverage))` with `coverage =
  cloudPosDensity1[2]` (default 0.35), `bodyScale = 1.0` sun /
  `0.58` moon, `offScreenFade = 1 − smoothstep(0, 0.6,
  max(|ndcX|−1, |ndcY|−1, 0))`. Zero when disabled, underwater,
  or intensity ≤ 0.001.
- **R181-4 — God-ray colour.** Sun: warm gold blended with the
  region's EEP sunlight — `r = (light[0]×0.78+0.28)` in
  [0.35, 1.25], `g = (light[1]×0.72+0.20)` in [0.28, 1.15],
  `b = (light[2]×0.58+0.10)` in [0.18, 1.05]. Moon: cool tint —
  `r = (0.68×0.75 + light[0]×0.35)` in [0.35, 1.0], `g =
  (0.80×0.75 + light[1]×0.35)` in [0.45, 1.0], `b = (1.00×0.80
  + light[2]×0.30)` in [0.60, 1.1]. Constants
  `AURORA_EMERALD = (0.14, 0.92, 0.60)`, `AURORA_VIOLET =
  (0.56, 0.24, 0.90)`, `MOON_RAY_TINT = (0.68, 0.80, 1.00)`.
- **R181-5 — Sky aurora.** `sunZ = sunUp ? lz : −|lz|`;
  `nightVisibility = forcePreview ? 1.0 : (1 −
  smoothstep(−0.10, 0.16, sunZ))`, floored at 0.85 at night
  (`max(twilightCurve, 0.85)` when the sun is down);
  `auroraStrength = skyAuroraIntensity × nightVisibility`,
  clamped [0, 1]; zero when disabled, underwater, or intensity
  ≤ 0.001. `auroraPhase = (time × 0.18) mod 2π` (truncated
  remainder, wrapped into [0, 2π)).
- **R181-6 — Fog.** Dry air: `hazeBase = clamp(hazeDensity,
  0.05…2.5)×0.0042 + clamp(hazeHorizon, 0…1.5)×0.0018`;
  `fogDensity = hazeBase × fogDensityMultiplier`, clamped
  [0, 0.035]. Underwater: `MacWaterFog.modifiedWaterFogDensity
  (density, fogMod, underwater: true)`, clamped [0.02, 4.0].
  `fogHeightFalloff = 0` underwater, else `(0.012 + 0.006 ×
  multiplier)` clamped [0.004, 0.03].
- **R181-7 — Fog colours.** Underwater: the water fog colour,
  clamped [0, 1]. Above: `blueHorizon × dayMix + ambientColor
  × (1 − dayMix)` with `dayMix = 0.76` day / `0.42` night,
  per-channel clamps [0.02, 1] / [0.03, 1] / [0.05, 1].
  `fogInscatterColor` = god-ray colour clamped [0.15, 1.15];
  `fogInscatterPower = 6.5` day / `5.0` night.
- **R181-8 — Bloom + exposure.** `bloomEnabled = glowEnabled
  && bloomStrength > 0.01`; `bloomStrength = 0` when disabled;
  `bloomThreshold = (1.05 − 0.18 × min(strength, 1))` clamped
  [0.75, 1.15]; `exposure = 1.0` day / `1.08` night.
- **R181-9 — Fog options (trunk `WorldRenderer.syncAuroraFog`,
  :3262+).** Enabled when `fogDensity > 0.0005`. `distance =
  2.5` underwater / `28` above; `cutOffDistance = min(draw
  Distance × 1.15, CAMERA_FAR − 40)` (`CAMERA_FAR = 1100`);
  `maximumOpacity = 0.88` underwater else `clamp(density × 20,
  0.05, 0.72)`; `density = clamp(density × 0.06, 0.01, 0.25)`
  underwater else `clamp(density × 0.45, 0.001, 0.05)`;
  `height = camera height`; `inScatteringStart = 0` underwater
  / `18` above; `inScatteringSize = −1` underwater / `24`
  above; `fogColorFromIbl = dynamicSkyIbl && !underwater`;
  `color = fogHorizonColor`. The world view applies only when
  the quantised signature moves: `sig = (((enabled×31 +
  round(density×1000))×31 + round(falloff×1000))×31 +
  ((round(r×100)×31 + round(g×100))×31 + round(b×100)) +
  (underwater ? 997 : 0)` — mirrored as
  `MacAuroraFogOptions.signature`.
- **R181-10 — Bloom scaling (trunk `WorldRenderer.syncGlow`,
  :3235-3239).** Filament bloom strength = `frame.bloomStrength
  × 0.65`, clamped [0, 1]; bloom on = `glowOn &&
  settings.bloomStrength > 0.01`. Mirrored as
  `MacAuroraBloom.resolve`; the Glow adapter owns the
  `BloomOptions` itself.

## §4 — The pass (dome + quad)

`MacAuroraPass` mirrors `EnvironmentRenderer.updateAurora`
(`EnvironmentRenderer.kt:485+`) with the trunk's
`buildAuroraSky` (:428) / `buildGodRays` (:445) creation gates:

| Piece | Trunk | macOS |
|---|---|---|
| Aurora dome | `icosphere(2)` — inward-wound unit icosphere, 20 × 4² = 320 faces; bounding box ±1e6; `aurora_sky` instance; culling off; priority 1; no shadows | `MacAuroraPassBackend.createAuroraSkyPass()`; contract `MacAuroraMaterialContract.auroraSky*` |
| God-ray quad | 4-vertex fullscreen quad, positions (−1,−1,0)…(1,1,0), UVs (0,0)…(1,1), indices (0,1,2, 0,2,3); `god_rays` instance; bounding box ±1e6; culling off; priority 7; no shadows; layer mask `WATER_LAYER_SELECT` / `WATER_LAYER_VALUES` (out of the refraction pass) | `MacAuroraPassBackend.createGodRaysPass()`; contract `MacAuroraMaterialContract.godRays*` |
| Visibility gate | Add when `showSky && skyLayerVisible && material != null && entity != 0 && strength > 0.005`; remove otherwise; flags flip only on a real add/remove | `MacAuroraPass.updateAurora(frame:timeSeconds:aspect:showSky:)`; `isAuroraSkyActive` / `isGodRaysActive` |
| Dome uniforms | `uAuroraStrength`, `uAuroraPhase`, `uTime`, `uAuroraPrimary`, `uAuroraSecondary` | `setAuroraSkyUniforms(...)` every frame while in scene |
| Quad uniforms | `uSunScreenPos`, `uRayColor`, `uRayStrength`, `uTime`, `uAspect` (aspect clamped ≥ 0.2) | `setGodRaysUniforms(...)` every frame while in scene |
| Teardown | `destroy()` removes entities, destroys buffers + instances | `MacAuroraPass.destroy()` → `destroyAuroraPasses()` |
| Materials nullable | `auroraSkyMi` / `godRaysMi` nil when filamat compile fails → pass is a no-op for that half | `noteMaterialsAvailable(auroraSky:godRays:)` — creation only for compiled halves |

Per-frame call site (trunk `WorldRenderer.kt:1198-1211`):
evaluate once per frame after `syncEnvironment`, with
`waterHeight = region?.waterHeight ?? 20`, `aspect ≥ 0.2`,
`timeSeconds = elapsedSeconds`, `settings = auroraSettings`,
`glowEnabled = glowOn`; then `updateAurora(frame,
elapsedSeconds, safeAspect, showSkyLayer)` where `showSkyLayer
= renderDebugFilter.showSky && isolatedLocalId == nil`; then
`syncGlow()` and `syncAuroraFog(frame)`. The GLES backend
(`GlesEnvironmentPasses.kt:199-247`) consumes the same frame
(`uAuroraStrength` / `uAuroraPhase` / `uAuroraPrimary` /
`uAuroraSecondary` on the sky pass; `uFogColor` /
`uFogDensity` / `uFogHeightFalloff` / `uFogInscatterColor` on
the terrain pass) — recorded, not mirrored: macOS has no GLES
backend.

## §5 — The two `.mat` sources, verbatim

mac-seed holds no `.mat` / `.filamat` (O87-1 precedent) — the
sources are quoted here so the world-view chunk compiles the
same materials, and `MacAuroraMaterialContract` pins the names
the Swift side depends on.

### `aurora_sky.mat` (53 lines, trunk `c6c98df0`)

```
// Night and twilight sky aurora curtains drawn over the atmospheric sky dome.
material {
    name : aurora_sky,
    shadingModel : unlit,
    blending : add,
    culling : none,
    depthWrite : false,
    depthCulling : false,
    vertexDomain : device,
    variables : [
        direction
    ],
    parameters : [
        { type : float,  name : uAuroraStrength },
        { type : float,  name : uAuroraPhase },
        { type : float,  name : uTime },
        { type : float3, name : uAuroraPrimary },
        { type : float3, name : uAuroraSecondary }
    ]
}

vertex {
    void materialVertex(inout MaterialVertexInputs material) {
        material.direction = vec4(getPosition().xyz, 0.0);
        vec4 clip = getClipFromWorldMatrix() * vec4(getWorldCameraPosition() + getPosition().xyz, 1.0);
        material.worldPosition = clip.xyww;
    }
}

fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        vec3 d = normalize(variable_direction.xyz);
        float elev = clamp(d.z, 0.0, 1.0);
        if (elev <= 0.05 || materialParams.uAuroraStrength <= 0.005) {
            material.baseColor = vec4(0.0);
            return;
        }
        vec2 auv = d.xy / (elev + 0.32);
        float phase = materialParams.uAuroraPhase;
        float t = materialParams.uTime;
        float wave1 = sin(auv.x * 2.4 + phase + sin(auv.y * 1.8 - phase * 0.6));
        float wave2 = cos(auv.y * 3.1 - phase * 0.85 + sin(auv.x * 2.1 + phase * 0.4));
        float curtainA = exp(-abs(auv.y * 1.15 - 0.35 * wave1 - 0.18 * wave2) * 3.4);
        float curtainB = exp(-abs(auv.x * 0.95 + 0.42 * wave2 - 0.25 * wave1) * 3.8);
        float shimmer = 0.68 + 0.32 * sin(auv.x * 11.0 + auv.y * 7.0 + t * 0.9);
        float bandMask = smoothstep(0.06, 0.28, elev) * (1.0 - smoothstep(0.55, 0.96, elev));
        float auroraAmt = clamp((curtainA * 0.72 + curtainB * 0.55) * shimmer * bandMask, 0.0, 1.0);
        vec3 auroraCol = mix(materialParams.uAuroraPrimary, materialParams.uAuroraSecondary, smoothstep(0.14, 0.62, elev));
        float alpha = clamp(auroraAmt * materialParams.uAuroraStrength * 0.82, 0.0, 1.0);
        material.baseColor = vec4(auroraCol * alpha, alpha);
    }
}
```

### `god_rays.mat` (54 lines, trunk `c6c98df0`)

```
// Screen-space radial crepuscular god rays for sun and bright full moon shafts.
material {
    name : god_rays,
    shadingModel : unlit,
    blending : add,
    culling : none,
    depthWrite : false,
    depthCulling : false,
    flipUV : false,
    vertexDomain : device,
    requires : [
        uv0
    ],
    parameters : [
        { type : float2, name : uSunScreenPos },
        { type : float3, name : uRayColor },
        { type : float,  name : uRayStrength },
        { type : float,  name : uTime },
        { type : float,  name : uAspect }
    ]
}

vertex {
    void materialVertex(inout MaterialVertexInputs material) {
        vec4 p = getPosition();
        material.worldPosition = vec4(p.xy, 0.0, 1.0);
    }
}

fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        if (materialParams.uRayStrength <= 0.005) {
            material.baseColor = vec4(0.0);
            return;
        }
        vec2 uv = getUV0();
        vec2 delta = uv - materialParams.uSunScreenPos;
        vec2 aspectDelta = vec2(delta.x * materialParams.uAspect, delta.y);
        float dist = length(aspectDelta);
        float safeX = abs(aspectDelta.x) < 0.00001 ? 0.00001 : aspectDelta.x;
        float angle = atan(aspectDelta.y, safeX);
        float t = materialParams.uTime;
        float shafts1 = sin(angle * 11.0 + t * 0.22) * 0.5 + 0.5;
        float shafts2 = sin(angle * 23.0 - t * 0.15 + 1.3) * 0.5 + 0.5;
        float shafts3 = cos(angle * 7.0 + t * 0.09) * 0.5 + 0.5;
        float rayPattern = pow(shafts1 * 0.45 + shafts2 * 0.35 + shafts3 * 0.20, 2.2);
        float radialDecay = exp(-dist * 2.15) * (0.45 + 0.95 * rayPattern);
        float coreGlow = exp(-dist * 7.5) * 0.42;
        float verticalMask = smoothstep(0.0, 0.28, uv.y + 0.15);
        float intensity = clamp((radialDecay + coreGlow) * verticalMask * materialParams.uRayStrength * 0.52, 0.0, 0.85);
        material.baseColor = vec4(materialParams.uRayColor * intensity, intensity);
    }
}
```

## §6 — Test vectors

V181-1..3 are the trunk's own tests
(`core/.../AuroraAtmosphereTest.kt`, 162 lines) — the sample
builder is `Env.normalizeSky(mapOf("sunlight_color" to ...))`
+ `Env.skyState(sky, sunDir, moonDir)` + `EnvSample(sky, water
= Env.DEFAULT_WATER, state, estimated = false)`. They are the
first-build checks for `MacAuroraAtmosphere.evaluate`: the
same inputs must produce the same verdicts. V181-4..6 are
derived from the trunk code (not trunk-test-verified) and are
marked as first-build checks.

- **V181-1 — Sun god rays peak, zero behind / underwater.**
  Camera eye (128, 128, 25), center (138, 128, 26), up
  (0, 0, 1), FOV 60°, aspect 16/9, water 20 m, t = 4 s.
  Sun dir (0.97, 0.04, 0.22), sunlight (1.0, 0.85, 0.65),
  settings godRays 0.8 → `godRaysStrength > 0.25`,
  `sunScreenU` in [0.45, 0.55], `underwater == false`. Same
  camera, sun dir (−0.97, 0, 0.22) → `godRaysStrength == 0`
  (±1e-4). Same sun, eye z = 12 (underwater) → `underwater ==
  true`, `godRaysStrength == 0`, `auroraStrength == 0`,
  `fogDensity` (underwater) > `fogDensity` (dry).
- **V181-2 — Moon rays cool, aurora at night, none at noon.**
  Camera eye (128, 128, 30), center (138, 128, 32), up
  (0, 0, 1), aspect 1.5, water 20 m, t = 10 s. Night: sun dir
  (−0.92, 0, −0.39), moon dir (0.92, 0, 0.39), sunlight
  (0.20, 0.25, 0.40), settings skyAurora 0.7 / godRays 0.9 →
  `lightIsSun == false`, `godRaysStrength > 0.1`,
  `godRaysColor.b > godRaysColor.r`, `auroraStrength > 0.4`.
  High noon: sun dir (0.15, 0, 0.98), skyAurora 0.7,
  forcePreview false → `auroraStrength == 0` (±1e-4);
  forcePreview true → `auroraStrength == 0.7` (±1e-4).
- **V181-3 — Bloom + fog respect settings and the glow gate.**
  Camera eye (128, 128, 30), center (138, 128, 30), up
  (0, 0, 1), aspect 1.6, water 20 m, t = 0. Day sun dir
  (0.8, 0, 0.6). Settings bloom 1.2 / fog ×2.0, `glowEnabled =
  false` → `bloomEnabled == false`, `bloomStrength == 0`
  (±1e-4). Same settings, `glowEnabled = true`, fog ×0.0 →
  `bloomEnabled == true`, `bloomStrength == 1.2` (±1e-4),
  `fogDensity == 0` (±1e-5); and the no-glow frame's fog
  exceeds the zero-fog frame's.
- **V181-4 — Pass visibility gates (first-build check).**
  `MacAuroraPass.updateAurora` with `showSky = false` →
  both flags false, no backend uniform calls. With `showSky =
  true`, `skyLayerVisible = true`, frame `auroraStrength =
  0.004` → dome stays out; `0.006` → dome added once and
  uniforms pushed every frame after; strength back to `0.004`
  → dome removed once. Same for the god-ray quad with
  `godRaysStrength`. `hideAll()` / `destroy()` remove both
  and clear availability.
- **V181-5 — Fog options + signature (first-build check).**
  A dry frame with `fogDensity = 0.01`, `fogHeightFalloff =
  0.018`, horizon colour (0.5, 0.5, 0.6), `underwater =
  false`, draw distance 256 m, camera height 25 m, IBL on →
  `enabled`, `distance == 28`, `cutOffDistance ==
  min(256 × 1.15, 1060) == 294.4`, `maximumOpacity ==
  clamp(0.2, 0.05, 0.72) == 0.2`, `density == clamp(0.0045,
  0.001, 0.05) == 0.0045`, `height == 25`, `heightFalloff ==
  0.018`, `inScatteringStart == 18`, `inScatteringSize ==
  24`, `fogColorFromIbl == true`. Two identical frames →
  equal signatures; a frame with a moved density → a moved
  signature. Underwater frame → `distance == 2.5`,
  `maximumOpacity == 0.88`, `inScatteringStart == 0`,
  `inScatteringSize == −1`, `fogColorFromIbl == false`.
- **V181-6 — Bloom scaling (first-build check).** Frame
  `bloomStrength = 0.55`, settings bloom 0.55, `glowOn =
  true` → `(enabled == true, strength == 0.3575)`.
  `glowOn = false` → `(enabled == false, strength ==
  0.3575)` (the strength is still computed; the gate is the
  enabled flag). Settings bloom 0.0 → `(enabled == false,
  strength == 0.0)`.

## §7 — Decisions

- **D181-1 — Per-call normalize fallbacks.** The solver uses
  its own `normalizeOrDefault(_:fallback:)` with the trunk's
  per-call fallback ((1,0,0) fwd / (0,0,1) upHint / (0,−1,0)
  right / (0,0,1) camUp) — NOT `MacVec3.normalized()`, which
  always falls back to (1,0,0) and would silently corrupt the
  basis on a degenerate up vector.
- **D181-2 — `MacAuroraEnvInput` instead of an `EnvSample`
  mirror.** mac-seed has no Swift `EnvSample` yet, and the
  solver reads only 11 fields of it. The input struct pins
  exactly those fields with their trunk provenance, so the
  solver stays a line-for-line port and the adapter (F181-B2)
  has one place to fill in — no speculative full `EnvSample`
  mirror was invented.
- **D181-3 — Force-preview is session-only, in memory.**
  The store keeps `forcePreview` as a separate `@Published`
  flag, strips it in `update(_:)` before persisting, and
  forces it false on load — matching the trunk, which never
  persists it (`ViewerHost.kt:332` hardcodes `false`).
- **D181-4 — Aurora controls live in the AURORA pane, not
  the PHOTO TOOLS pane.** Android's PhotoTools drawer is a
  touch sheet; macOS has no drawer, and the force-preview
  chip belongs with the four sliders it governs. The PHOTO
  TOOLS pane is untouched; if Joe wants the chip there too,
  that is a follow-up, not a second copy of the controls.
- **D181-5 — Progressive streaming stored, not enforced.**
  The toggle is persisted because the trunk persists it, but
  the pane says plainly it changes nothing today — its
  enforcement is the SharedTextureStreamer /
  AdaptiveFrameGovernor follow-up (F181-B5). Nothing fakes
  streaming priority.
- **D181-6 — No `.mat` in mac-seed.** The O87-1 precedent:
  the material contract exists as the backend protocol +
  this spec until the world view brings the materials, never
  faked as a live material.
- **D181-7 — GLES half recorded, not mirrored.** The GLES
  backend consumes the same solver frame on Android, but
  macOS is Filament-on-Metal only; mirroring GLES passes
  into a shell with no GLES backend would be dead code.
- **D181-8 — Bloom slider gated on the glow store.** The
  pane takes `glowOn` from the Glow pane's store (the
  trunk's `glowOn`), so the slider disables exactly when
  the trunk's does.
- **D181-9 — Fog/bloom resolvers beside the solver.** They
  are pure functions of the frame (R181-9/R181-10), so they
  live in `AuroraAtmosphere.swift` with the solver rather
  than in a renderer that does not exist yet.
- **D181-10 — Colours as `[Float]` triples.** The frame
  holds `FloatArray` colours in the trunk; Swift mirrors
  them as `[Float]` (not SIMD3) so the port stays
  line-faithful and the vector checks compare element by
  element.

## §8 — Findings (incl. the kitchen sink)

- **F181-1 — The commit is a kitchen sink; only the aurora
  surface was mirrored.** `c6c98df0` (55 files) also lands an
  adaptive-optimization pipeline + spatial index. Carried,
  NOT folded in: `SharedRenderResourcePool.kt` (new, 569
  lines), `SharedTextureStreamer.kt` (new, 459 lines),
  `AdaptiveFrameGovernor.kt` (new, 165 lines),
  `BackgroundFramePrepWorker.kt` (new, 136 lines),
  `PriorityTextureLoadQueue.kt` (new, 117 lines),
  `SpatialOctree.kt` (new, 328 lines),
  `GlesPostBloomPass.kt` (new, 299 lines), plus the aurora
  commit's hunks in `SceneStore` (+287/−38),
  `AvatarRenderer` (+272/−153), `GpuTextures` (+258/−36),
  `SharedAvatarPoseCoordinator` (+243/−142),
  `SharedSceneCuller` (+185), `GlesWorldRenderer`
  (+669/−138), `WorldRenderer` (+389/−116),
  `GlesShaderLibrary` (+471/−88), `GlesTextureCache`
  (+269/−33), `GlesEnvironmentPasses` (+194/−47),
  `GlesGeometryCache` (+103/−35), `GlesDrawList` (+84/−2),
  `Geometry` (+115/−50), `AvatarRig` (+96/−11),
  `AssetFetcher` (+46/−7), `TextureData` (+221/−15),
  `TextureEviction` (+21/−2), `FrustumCuller` (+21),
  `NativeBufferPool` (+48/−13), `Particles` (+12/−9),
  `Models` (+10/−1), `CapabilityAssetCache` (+4/−2),
  `ViewerSession` (+109/−16), `RenderBackendProbe` (+5) and
  the tests `AdaptiveOptimizationPipelineTest` (new, 316),
  `SharedRenderResourcePoolTest` (new, 422),
  `SpatialOctreeAndSceneIndexTest` (new, 270),
  `GlesEngineTest` (+59/−1), `FilamentSharedCoreTest` (+1),
  `AvatarSystemTest` (+140), `CapabilityAssetCacheTest`
  (+20), `MeshFetcherTest` (+11),
  `TeleportSessionLifecycleTest` (+31). The next mirror
  cycle takes the adaptive pipeline as its target; this
  cycle records it and moves on.
- **F181-2 — TeleportModalSheet rework is NOT aurora.**
  The `TeleportModalSheet.kt` hunk (+144/−207) rides the
  same commit but reworks the teleport sheet; it is carried
  with the pipeline, not folded into the aurora chunk.
- **F181-3 — Aurora does NOT depend on the pipeline.** The
  solver is pure math on the environment sample; the
  Filament call site (`WorldRenderer:1198-1211`) evaluates
  it independently of `SharedRenderResourcePool`. The one
  coupling is `progressiveAvatarStreaming`, which only gates
  texture/decode priority in the streaming hunks (F181-B5).
  Nothing in this cycle's chunk waits on the pipeline.
- **F181-4 — Avatar hover-height keys ride along.** `Prefs.kt`
  also adds `avatarHoverHeight` / `setAvatarHoverHeight`
  (per-avatar UUID, −0.50…+0.50 m) and `strings.xml` adds the
  six `hover_height_*` strings. Not aurora — carried as a
  small follow-up, not folded in.
- **F181-5 — Stray screenshot NOT copied.** The commit adds
  `public/assets/aistudio/screenshot_1_b14490be.png`; it is a
  stray AI Studio asset and was deliberately not copied into
  mac-seed.
- **F181-6 — The trunk's `latestAuroraFrame` init calls
  `evaluate` at construction** (`GlesWorldRenderer.kt`, with
  default settings) so a frame exists before the first
  render; the Filament `WorldRenderer` keeps it nullable
  (`latestAuroraFrame: AuroraAtmosphereFrame? = null`,
  `:1198` area) and `syncGlow` falls back to
  `auroraSettings.bloomStrength` when it is null. The macOS
  pass has no equivalent yet — the world view decides the
  init shape when it lands (O181-2).
- **F181-7 — The moon is a 0.58× body.** `bodyScale` is 1.0
  for the sun and 0.58 for the moon (R181-3) — moon shafts
  are dimmer by decision in the trunk, not a bug to "fix"
  into parity with the sun.
- **F181-8 — `vectors.py` NOT extended this cycle.** The
  shared Apple vectors file has an append race with the
  parallel iOS leg (the cycle-180 precedent, F180-8); the
  vectors live in §6 instead, and the file extension is an
  open item (O181-4).

## §9 — Base follow-ups (F181-Bn)

- **F181-B1 — The solver belongs in linkpoint-base.** The
  aurora model lives in Android's app `core/` module, not in
  linkpoint-base (base-seed HEAD `c7a163f2` has no
  `AuroraAtmosphere` anywhere in `src/commonMain`). All
  shells should solve from one source of truth; the base
  landing is `AuroraAtmosphere` + `AuroraRenderSettings` in
  `commonMain`, after which the macOS Swift port is retired
  or reconciled against it. **Do NOT touch base-seed this
  cycle** (U-67 in flight; Session 2 flag blocks base-seed
  ops) — read-only reference only.
- **F181-B2 — `EnvSample` export for the adapter.** The
  adapter needs the §3 input fields exported from base with
  confirmed Kotlin/Native spellings (see the FIRST XCODE
  BUILD banner): `SkyState.lightDirection`, the derived
  `EnvSample.lightColor` / `ambientColor` getters, and
  `Sky.cloudPosDensity1`.
- **F181-B3 — `CameraPose` export.** The solver takes the
  shell's `MacCameraPose`; the adapter converts from the
  base `CameraPose` — confirm the export spelling, never
  re-derive the basis in Swift.
- **F181-B4 — `WorldRenderEngine.auroraSettings` contract.**
  The trunk's engine interface carries the `auroraSettings`
  var; the macOS session adapter needs the base-side slot
  defined before it can push settings into a session.
- **F181-B5 — Progressive streaming needs a home.** The
  trunk's streaming priority (`progressiveAvatarStreaming`)
  is enforced by the new app-side `SharedTextureStreamer` /
  `AdaptiveFrameGovernor` / `PriorityTextureLoadQueue`
  (F181-1), which live in Android's app `core/`, not base.
  The home decision (base vs per-shell) is the
  coordinator's; until it lands, the macOS toggle is stored
  but not enforced (D181-5).
- **F181-B6 — The GLES bloom pass is GLES-only.** The
  trunk's new `GlesPostBloomPass` consumes
  `aurora.bloomEnabled` on the GLES path; the Filament path
  uses `syncGlow`. No base work — recorded so nobody asks
  the macOS Filament path to mirror a GLES pass.

## §10 — Open items

- **O181-1 — First Xcode build.** No compile on this VM;
  the banner items (F181-B2/B3) are confirmed in the
  generated header before the adapter is written.
- **O181-2 — World-view wiring.** The per-frame drive
  (evaluate → `updateAurora` → `syncGlow` → `syncAuroraFog`,
  `WorldRenderer.kt:1198-1211`) and the `.mat` compile on
  Metal via filamat land with the world view (O85-1). The
  vectors V181-4..6 are its checks.
- **O181-3 — Session adapter.** The `ViewerHost`
  `auroraSettings` flow (collect → `LaunchedEffect` → engine
  var) becomes a macOS session adapter (`MacViewerSession`
  aurora slot, F181-B4); until then the pane persists only.
- **O181-4 — `vectors.py` section.** The shared Apple
  vectors file gets a cycle-181 section once the iOS leg's
  append race is resolved (F181-8).
- **O181-5 — Live night-sky check.** The aurora curtains and
  god-ray shafts have never been seen on Metal; the first
  world-view build needs a night/twilight region check
  against V181-2 (moon tint, aurora > 0.4) before the effect
  is called verified.
- **O181-6 — PhotoTools placement revisit.** If Joe wants
  the force-preview chip in the PHOTO TOOLS pane as well as
  the AURORA pane, that is a follow-up — no second copy of
  the controls was made (D181-4).

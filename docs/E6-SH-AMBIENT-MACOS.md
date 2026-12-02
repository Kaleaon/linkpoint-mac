# SH ambient (E-6) on macOS (design §6)

Mirror target: **E-6 SH AMBIENT — scene ambient is the raw sky
ambient by day** — the renderer-ready chunk for macOS. The
behaviour landed in Android (Kaleaon/Linkpoint-Android remote
`7e3addba`, local `6db0651`, session 259 COMPLETE; capture note
in the Android goal's `hidden_files/sh-ambient-e6-s259.md`).
This doc records what the macOS shell wires against, what it
owns, and what is still the next chunk — in macOS parameters,
as a translation of the shared behaviour, never a copy of
another platform's shell.

## The correction this cycle lands (read first)

The s225 "SH ambient design decision" framing was WRONG, and
the session-259 capture proved it — so there was no decision
to make, only a correction to apply:

- **The viewer has NO spherical-harmonics irradiance builder
  at all.** Irradiance is a cubemap:
  `LLReflectionMapManager::updateProbeFace` renders the default
  probe with sky/water/terrain/clouds only
  (`llreflectionmapmanager.cpp:783`), then `gIrradianceGenProgram`
  (`class2/interface/irradianceGenF.glsl:185-214`, 32-sample
  cosine-weighted hemisphere filter) writes the 16px
  `mIrradianceMaps` (:991-992). There is no SH builder to feed
  an ambient term into, and the SH irradiance colours carry no
  ambient term — matching `irradianceGenF`, which has no
  ambient/cloud term of its own.
- **The C++ `mSunAmbient` raise EXISTS but is a dead end:**
  `LLSettingsSky::calculateLightSettings`,
  `llsettingssky.cpp:1733-1738`:
  `mSunAmbient = ambient + (1-ambient)*cloudShadow*0.5` — but
  `getSunAmbient`/`getMoonAmbient` have NO caller outside
  `LLSettingsSky` at cf58687 (code-search result; no C++ caller,
  no shader uniform receives them). No water or IBL code path
  receives `mSunAmbient`.
- **The operative raise is SHADER-side:**
  `calcAtmosphericVars` / `calcAtmosphericVarsLinear`
  (`class1/windlight/atmosphericsFuncs.glsl:110-125`)
  recompute `tmpAmbient = amb_color +
  (1-amb_color)*cloud_shadow*0.5`, giving
  `amblit = pow(tmpAmbient, 0.9)*0.57`, which
  `softenLightF.glsl:163,174` feeds as the PBR irradiance seed.
  The bound `ambient_color` uniform is the RAW ambient
  (`getTotalAmbient()` = raw ambient, `llsettingssky.cpp:1758`;
  `llsettingsvo.cpp:725-747` applyToUniforms, `:793`
  applySpecial) — the raise is re-applied in-shader, never
  bound.
- **The probe scale is unraised:** `refParams.x` comes from the
  separate `reflection_probe_ambiance` setting
  (`llsettingssky.cpp:1822-1830`;
  `llreflectionmapmanager.cpp:1094, 1131-1134, 1208-1212`), NOT
  from ambient or `mSunAmbient` — no cloudShadow input. Second,
  weaker route: skyF/cloudsF bake the same raise into the
  sky/cloud colours (`class1/deferred/skyF.glsl:188-196`
  below-cloud only; `cloudsF.glsl:153-154, 178-183`) rendered
  into the probe cubemap — and during the irradiance pass the
  AMBIENT uniform is forced to 0 (`llsettingsvo.cpp:825-827`),
  so the baked-in raise there is only the
  `(1-0)*cloud_shadow*0.5` residual.
- **Water:** NO `ambient_color` uniform, NO `cloud_shadow`
  term — its ambient is `amblit` from
  `calcAtmosphericVarsLinear`. (Cite correction: the s259
  capture's `waterF.glsl:387/:526` cites are WRONG —
  `waterF.glsl` is 347 lines at cf58687. Session 260's
  re-read pins the actual usage at `:213-217`
  `calcAtmosphericVarsLinear` with the wave normal, `:293`
  `irradiance = 0`, `:299` `sampleReflectionProbesWater`
  (`reflectionProbeF.glsl:781-792`), `:301`
  `sampleReflectionProbes` — and the filled irradiance is never
  consumed in `main`, the colour uses radiance. The conclusion
  is unchanged; only the line numbers were wrong.)

## Base / Android surface wired against (read-only; base-seed untouched)

**Base is pre-E-6 — the gap this spec is written around.**
Base HEAD at this cycle: `f251ca87` (U-67 in flight; Session 2
flag blocks base-seed ops). Read-only pins from the local
base-seed (`src/commonMain/kotlin/app/linkpoint/core/env/Environment.kt`):

- `Sky.ambient` (:16) — the RAW sky ambient, parsed from the
  sky's `ambient` / `ambientColor` / `ambient_color` key.
  `Env.DEFAULT_SKY` ambient is `(0.25, 0.25, 0.25)`.
- `Env.skyState` (:233): `sunAmbient = sky.ambient +
  (1 - sky.ambient) * sky.cloudShadow * 0.5` — the C++
  `mSunAmbient` raise, fixture-pinned. `SkyState` (:29-35)
  still has NO `lightDiffuse` (pre-E-1 in base); `moonAmbient`
  is the fixed `(0.66*0.0125, 0.66*0.0125, 1.2*0.0125)` =
  `(0.00825, 0.00825, 0.015)`.
- `RegionEnvironment.kt:8` (base-seed, pre-E-6):
  `ambientColor = if (state.sunUp) state.sunAmbient else
  state.moonAmbient` — the OLD shape the trunk split replaces.
  The base has NOT landed the E-6 split; the macOS shell must
  not re-derive it from base fields until it does.

Reference implementation (Android trunk, remote `7e3addba`,
commit `6db0651`, 4 files, +58/−2):

- `core/.../env/RegionEnvironment.kt`:
  `EnvSample.ambientColor = if (state.sunUp) sky.ambient else
  state.moonAmbient` — the RAW sky ambient by day, moon ambient
  by night, unchanged. This is deliberately NOT
  `SkyState.sunAmbient`.
- `core/.../env/Environment.kt` — `SkyState.sunAmbient` keeps
  the C++ raise with a narrowed KDoc: it is the water-ambient
  input only.
- `app/.../world/EnvironmentRenderer.kt` — water feed:
  `uSurfaceAmbient` from `if (st.sunUp) st.sunAmbient else
  st.moonAmbient` (the RAISED value, incl. the underwater
  variant); lighting feed: `lighting.ambient =
  f3(s.ambientColor)` — the RAW value, feeding IBL intensity +
  reflections fingerprint.
- `core/src/test/.../EnvTest.kt` —
  `sceneAmbientIsRawAmbientUnderCloudShadow`: sky ambient
  `0.25`, `cloudShadow 0.5` → `sunAmbient 0.4375` raised,
  `ambientColor 0.25` raw. The golden this doc mirrors in
  §Test vectors.

## The split (one table)

| Consumer | Value | Why |
|---|---|---|
| Scene ambient → `Lighting.ambient` → IBL intensity + reflections fingerprint | RAW sky ambient by day (`Sky.ambient`); `moonAmbient` by night | The viewer's AMBIENT uniform is raw (`getTotalAmbient()`); the probe scale is unraised |
| Water `uSurfaceAmbient` (surface + underwater variants) | RAISED `sunAmbient` by day; `moonAmbient` by night | The trunk's flat analogue of the viewer's raised `amblit` for water; exact pow/0.57 shaping NOT reproduced — recorded deviation |
| SH irradiance colours | NO ambient term | `irradianceGenF` has no ambient/cloud term; the viewer has no SH builder at all |
| Lit materials (analytic `amblit`) | RESOLVER + WIRING LANDED (mirror cycles 57 + 59, `docs/AMBLIT-MACOS.md`) — the `.mat` sources + Filament calls wait on the world-view chunk | Session 260 DECIDED the Filament expression in design §6; the macOS resolver + session adapter landed in cycle 57, the wiring (`reamblit` bind + per-fragment term + `iblIntensity` consequence + probe-scale-aware fingerprint) landed in cycle 59 from the trunk's session-262 wiring |

## What this cycle landed (macOS shell)

- `Linkpoint/EnvironmentLight.swift` — the split, in the type
  that already holds the E-1 light state:
  - `rawAmbient` — new stored field, the raw sky ambient
    (`Sky.ambient`). The adapter reads it from the framework
    directly — never re-derived from `sunAmbient` by inverting
    the raise.
  - `sceneAmbient` — new computed property:
    `sunUp ? rawAmbient : moonAmbient`. The scene ambient the
    IBL sees; feeds `Lighting.ambient` → IndirectLight
    intensity + reflections fingerprint.
  - `sunAmbient` — KDoc narrowed: the C++ `mSunAmbient` raise,
    kept fixture-pinned as the WATER-ambient input only. Nothing
    except `waterAmbient` may read it.
  - `waterAmbient` — unchanged in value (`sunUp ? sunAmbient :
    moonAmbient`), doc corrected: E-6 is CLOSED, water KEEPS
    the raised value; the stale "design decision is pending"
    line is gone.
  - `resolve(...)` gains the `rawAmbient` parameter (after
    `sunAmbient`, the day-side ambient pair stays adjacent).
  - FIRST XCODE BUILD banner gains the E-6 adapter pin (two
    separate framework values, never one derived from the
    other).
- `docs/E1-SUN-MOON-LIGHT-MACOS.md` — the two stale E-6 lines
  corrected to the closed state (the "do NOT wire `sunAmbient`
  into the SH colours" bullet now says the raise reaches
  NEITHER the IBL NOR the SH colours; the "IBL intensity from
  ambient" remainder item now feeds from `sceneAmbient` and
  carries the session-260 supersession note). No other E-1
  content changed.
- `docs/E6-SH-AMBIENT-MACOS.md` — this parity spec.
- No new Swift file, so no pbxproj change: `EnvironmentLight.swift`
  was already in the Sources phase.

## macOS parameters honoured (translation, not a copy of iOS)

- **Filament on Metal, one IndirectLight.** The macOS world view
  feeds `sceneAmbient` into its IndirectLight intensity (and the
  reflections fingerprint) from the same `MacEnvironmentLight`
  value each sync — the same single feed Android's
  `EnvironmentRenderer` makes, expressed against the macOS
  Filament scene when it lands. The intensity is the luminance
  rule until the session-260 probe-scale rule wires in (see
  §Remainder).
- **Water material feeds.** The water material takes
  `uSurfaceAmbient = waterAmbient` (raised) from the same state
  each sync, surface and underwater variants alike — the
  underwater builder (`MacWaterUnderwaterParams.surfaceAmbient`,
  `WaterUnderwater.swift:97`) is already fed from this value's
  shape; the world view passes `waterAmbient`, never
  `sceneAmbient`. The two ambients differ under cloud shadow by
  construction — a chunk that "fixes" the difference by making
  them equal has misunderstood the split.
- **Multi-window desktop app.** The ambient state is per-region
  (one session → one region → one `MacEnvironmentLight`), so
  every world window shares the same value; each window's
  renderer applies it to its *own* IndirectLight and its own
  water material. No per-window ambient state, no per-window sky.
- **Menu bar, no settings surface for E-6.** There is no user
  setting here — the ambient follows the region's EEP sky and
  its cloud shadow. No new Settings pane.
- **Mouse + keyboard, no touch.** Nothing in E-6 takes input;
  recorded so a future chunk does not import a touch affordance
  for it.
- **Z-up world.** Unchanged from E-1 (`sunUp` is `z >= 0`).

## What must NOT be copied (pinned non-gaps)

- **Do NOT "fix" the split by feeding the raised ambient to
  the IBL.** The pre-E-6 trunk did (`lighting.ambient =
  sunAmbient`); the viewer does not — its probe scale is
  unraised. A brighter IBL under cloud shadow would diverge
  from the viewer.
- **Do NOT add an ambient term to the SH colours.** The viewer
  has no SH irradiance builder; `irradianceGenF` has no
  ambient/cloud term. The "SH should carry an ambient term"
  decision is CLOSED as a non-question. A future `DynamicSH`
  mirror must not add one.
- **Do NOT change water to the raw ambient.** Changing water
  to raw would make it LESS viewer-faithful — water's ambient
  is the raised `amblit` analogue. The exact pow/0.57 shaping
  is not reproduced; that is the recorded deviation, not a gap
  to close by re-shaping the value in Swift.
- **Do NOT re-derive the raw ambient from the raised one.**
  `raw = (sunAmbient - 0.5*cloudShadow) / (1 -
  0.5*cloudShadow)` inverts the raise only if you also know
  `cloudShadow`, and it couples the shell to the core's raise
  formula. The framework carries both values separately
  (`Sky.ambient` + `SkyState.sunAmbient`); the shell reads
  both.
- **Do NOT port the C++ `mSunAmbient` raise as a scene-ambient
  raise.** `getSunAmbient` has no caller outside `LLSettingsSky`
  at cf58687 — it is a dead end for objects. The trunk keeps
  the raise only because the fixture pins it and water uses it.
- **Do NOT express the amblit remainder as an emissive
  additive** (see §Remainder — session 260 settled this:
  emissive feeds the bloom-threshold path and amblit is dim
  irradiance, not emission).

## Test vectors (a future renderer chunk checks against these)

From Android `EnvTest.sceneAmbientIsRawAmbientUnderCloudShadow`
(`6db0651`), sky ambient `0.25`, `cloudShadow 0.5`,
`moonBrightness 0.5`:

1. **Golden (sun up, cloud shadow 0.5):** `sunAmbient =
   0.4375` raised (`0.25 + 0.75*0.5*0.5`); `sceneAmbient =
   0.25` raw; `waterAmbient = 0.4375` raised. The scene and
   water ambients DIFFER by `0.1875` — that difference IS the
   split.
2. **Day, no cloud shadow (`cloudShadow 0`):** `sunAmbient =
   rawAmbient` (`0.25`); scene and water ambients coincide.
   The split is invisible at zero cloud shadow — the vectors
   must use a nonzero `cloudShadow` to see it.
3. **Night (sun down, moon up):** `sceneAmbient = moonAmbient
   = (0.00825, 0.00825, 0.015)`; `waterAmbient = moonAmbient`
   (same value — no raise at night, the moon ambient is fixed).
4. **Neither up:** `sceneAmbient = moonAmbient` (the branch is
   `sunUp`, not "a body is up" — the moon ambient is the
   fallback whenever the sun is down, exactly as the trunk's
   `if (state.sunUp)`).
5. **Both up:** the sun wins — `sceneAmbient = rawAmbient`,
   `waterAmbient = sunAmbient` (same `sunUp` branch as the
   E-1 light selection).
6. **SH colours carry no ambient term:** no file in the macOS
   tree adds an ambient input to an SH evaluation, and no
   `DynamicSH` mirror exists yet to carry one. The future
   mirror must keep it that way.
7. **No consumer of `sunAmbient` except water:** the only
   read of the `sunAmbient` field in the tree is
   `waterAmbient` (plus its doc). A future renderer chunk that
   reads it for the IBL has broken the split.

`MacEnvironmentLight.resolve(...)` implements exactly this
branch over the caller's values; vectors 1–5 are checkable
against it without a renderer or a framework (directions +
stub ambients in, selected ambients out). Vectors 6–7 are
tree-shape checks the vectors script runs.

## Remainder (the NEXT chunk, not this one)

Recorded here so the next cycle — or the mirror coordinator —
can pick it up without re-deriving it. None of it is faked as
done:

1. **The analytic `amblit` term for LIT materials — DECIDED,
   resolver LANDED (cycle 57), wiring LANDED (cycle 59).** Session 260 (design §6, spec-capture
   browser-task:b4e4cbd9, 00:02–00:18 CST Dec 2; pinned
   cf58687) settled what session 259 left open: the viewer
   does NOT feed objects amblit AND probe additively — it
   MIXES them. `softenLightF.glsl:157`
   `calcAtmosphericVarsLinear(pos, gb.normal, light_dir,
   sunlit, amblit, additive, atten)`; `:163`
   `amblit_linear = amblit`; `:174` `irradiance =
   amblit_linear`; `:179` `sampleReflectionProbes(irradiance,
   radiance, tc, pos, gb.normal, gloss, false, amblit_linear)`.
   `sampleReflectionProbes` lives in
   `class3/deferred/reflectionProbeF.glsl:774-779` (`ambenv =
   amblit`; `doProbeSample` :735-747; non-classic →
   `sampleProbeAmbient` :634; `tapIrradianceMap` :569/:571:
   `col = textureLod(irradianceProbes, ...).rgb *
   refParams[i].x`; `col = mix(amblit, col, min(refParams[i].x,
   1.0))`). So **diffuse IBL = (1-s)·amblit + s²·probe**,
   `s = refParams[i].x` (irradiance scale; `refParams` doc: x
   irradiance, y radiance, z roughness, w reserved). The
   specular radiance path is separate (`tapRefMap` :531, probe ×
   `refParams[i].y`, no amblit term). `amblit` is PER-FRAGMENT:
   `ambientLighting(norm, light_dir)`
   (`atmosphericsFuncs.glsl:137-144`: `min(|dot|,1)*0.5`,
   squared, `1-that` — a scalar in [0.75, 1.0], 1.0 when the
   normal is perpendicular to the light, 0.75 when parallel)
   multiplies `amblit` in `calcAtmosphericVarsLinear` :152,
   called with the G-buffer normal in `softenLightF` :157
   (wave normal in waterF). Non-classic branch :154-159:
   `amblit = srgb_to_linear(amblit)`, then greyscale luminance
   `dot(amblit, (0.2126, 0.7152, 0.0722))`; `:163` `sunlit *=
   sky_sunlight_scale`, `:164` `amblit *= sky_ambient_scale`.
   Scales bound in `LLSettingsVOSky::applySpecial`
   (`llsettingsvo.cpp:804-806, 817-818`): `RenderSkySunlightScale`
   1.5, `RenderHDRSkySunlightScale` 1.5, `RenderSkyAmbientScale`
   1.5; `RenderSkyAutoAdjustAmbientScale` 0.75 (:799) scales
   the `ambient_color` uniform itself, not the scale. Legacy
   branch `softenLightF` :214/:219/:221/:224 — same mix via
   `sampleReflectionProbesLegacy`
   (`reflectionProbeF.glsl:842-864`). Other consumers:
   `pbralphaF` :187-189, `pbrmetallicroughnessF` :291-293,
   `materialF` :339-344, `alphaF` :257-273 (all the same
   seed+mix); `fullbrightShinyF` :73-86 (`ambenv` seeded 1.0,
   not amblit); `hazeF` :61-65 computes `amblit` then never
   uses it. Probe scale default PINNED (raw read of
   `llsettingssky.cpp`): `SETTING_REFLECTION_PROBE_AMBIANCE`
   key :253; `DEFAULT_AUTO_ADJUST_PROBE_AMBIANCE = 1.f`
   :259-261; `loadValuesFromLLSD` :2197-2213: absent key →
   `mCanAutoAdjust`, `mReflectionProbeAmbiance = 0`; present
   key → asset value; `getReflectionProbeAmbiance(auto_adjust)`
   :3394-3409 returns `sAutoAdjustProbeAmbiance` (1.0) when
   auto-adjusting, else the asset value — so `s = 1.0` for
   legacy/auto-adjust skies (the default, incl. the built-in
   default sky) and the asset value for EEP skies that carry
   the key. At `s = 1` the viewer diffuse IBL is pure probe
   and amblit contributes nothing.
2. **Filament expression (session 260 DECISION):** (a) the
   IndirectLight intensity carries the s² probe weight — the
   trunk's existing single-intensity structure (the specular
   follows the diffuse scale, as today; the viewer's separate
   `refParams.y` radiance scale is a recorded deviation, not
   implemented) — and (b) the amblit term enters `prim_lit.mat`
   (+ masked sibling) as a `postLightingColor` additive:
   `amblitFrag · (1-s) · baseColor/π`, where `amblitFrag =
   uAmblitGrey × ambientLightingFactor(material.normal,
   uAmblitLightDir)`, computed in-shader from per-frame
   uniforms (`uAmblitGrey`, `uAmblitLightDir`,
   `uAmblitWeight` — the precomputed 1 − s, NOT the raw probe
   scale; corrected in mirror cycle 57 — the cycle-54 text here
   said `uAmblitProbeScale`, which does not exist: the CPU
   resolver owns the mix). Rationale: `postLightingColor` is
   additive after the BRDF (s246 projector precedent), so it
   cannot double-count the IBL diffuse; at `s = 1` the
   additive vanishes and the material is pure probe — exactly
   the viewer at defaults. NOT emissive: emissive is the face's
   own emission and feeds the bloom-threshold path (s258
   `uGlow`) — amblit is dim irradiance, not emission, and must
   never trip bloom. NOT ambientOcclusion: it already carries
   the ORM occlusion and would scale the specular IBL too; the
   s² weight belongs on the global IndirectLight intensity.
   Wiring detail: `postLightingColor` is write-once in the
   current projector code (plain `=` inside the `uUseProjector`
   block) — the amblit term must ACCUMULATE into the same slot,
   not overwrite it. Classic mode: the trunk is non-classic
   only; the resolver keeps the classic RGB path for the
   record/mirror shells.
3. **Consequence for the macOS IBL wiring — LANDED (cycle 59).**
   `DynamicSH.iblIntensity(ambient)` — the Lumiya luminance×4
   rule — is SUPERSEDED by the probe-scale rule (intensity =
   s² at the IndirectLight; the noon SH coefficients themselves
   are untouched, but the `iblIntensity` pins + IndirectLight
   intensity + reflections fingerprint change, and the noon
   brightness calibration must be re-checked on device, not
   assumed). `Sky` gains `reflectionProbeAmbiance` (absent key
   → 1.0 auto-adjust) — still a base follow-up: the base has no
   such field yet, so the macOS adapter feeds the asset value
   (nil → 1.0) until then. The macOS mirror is
   `macIblIntensity` + `macIblFingerprint`
   (`Linkpoint/AmblitMaterial.swift`, cycle 59), wired from the
   trunk's session-262 landing; the trunk mapping is pure core
   `Amblit.kt` (`tmpAmbient` / `amblitRaw` /
   `ambientLightingFactor` / `amblitGreyPerFrame` + classic RGB
   / `probeMixWeights` / `mixAmblitProbe` /
   `probeScaleForAsset` / `resolveBind`) + `DynamicSH.iblIntensity`
   + `DynamicSH.fingerprint` + `Materials.reamblit` +
   `AmblitTest` / `DynamicSHTest` / `AmblitMaterialTest`. What
   still waits on the world-view chunk: the `.mat` sources, the
   Filament `setParameter` calls, the IndirectLight intensity
   application, and the live leg.
4. **Base E-6 landing.** The base `RegionEnvironment`
   `ambientColor` getter still returns the raised value
   (pre-E-6, see §Base above) and base `SkyState` still has no
   `lightDiffuse`. Until the base lands both, the macOS
   renderer has no framework value to read — `resolve(...)`
   is the shape, not the source.
5. **Directional-light entity + water feeds + IBL intensity.**
   The E-1 remainder items 2–4, now fed from this split:
   the one Filament `DIRECTIONAL` light, the water material
   feeds (`uLightColor` / `uLightDir` / `uSurfaceAmbient` from
   the same state each sync), and the IndirectLight intensity
   from `sceneAmbient` (probe-scale rule since remainder item 3
   landed in cycle 59 — `macIblIntensity`; the world-view
   application is still pending).

## Verification performed

- **Swift review (no Swift toolchain on this VM):** the proper
  mode-stack scanner (strings / interpolation / comments +
  `#if`/`#endif`) over every Swift file in the tree — balance
  clean; `resolve(...)` re-checked against the trunk
  `6db0651` diff line by line (`RegionEnvironment.kt`,
  `Environment.kt`, `EnvironmentRenderer.kt`, `EnvTest.kt`
  — read from the local Android tree at `6db0651`); the golden
  recomputed independently (`0.25 + 0.75*0.5*0.5 = 0.4375`).
- **Vectors:** `hidden_files/cycle54-macos-e6-vectors.py`
  (Apple goal) — run before the push; see the cycle record for
  the count.
- **Project file:** unchanged this cycle (no new Swift file);
  pbxproj referentially validated (all ids resolve;
  `EnvironmentLight.swift` still in the Sources phase).
- **Live grid:** local OpenSim (127.0.0.1:9000) up at cycle
  start (HTTP 404, the expected signature). No new grid call
  exists in this chunk (the ambient state arrives over the
  existing environment sync once `connect` is wired), so no
  live E-6 leg was possible or claimed. No live-socket
  MockGrid tests — excluded per the mirror rules.
- **Disk:** 52 GB free at start — BELOW the 55 GB floor; no
  downloads, no clones, no installs, source-only (API + local
  reads).
- **Base untouched:** base-seed read-only throughout (U-67 in
  flight there, tree dirty; Session 2 flag blocks base-seed
  ops). No WORK-QUEUE claim.

## Pending (honest, not hidden)

- **Apple proof pending — no Xcode on this VM.** Nothing in
  this repo has been compiled. The first Xcode build must
  confirm the items in `EnvironmentLight.swift`'s FIRST XCODE
  BUILD banner (base `SkyState.lightDiffuse` landing, export
  spellings, Z-up / Metal axis mapping, plus the E-6 adapter
  pin: `Sky.ambient` + `SkyState.sunAmbient` as two separate
  framework values) plus the cycle-1/2 items.
- **Base E-6 + E-1 landings are the blocker for the renderer
  chunk** (remainder item 4 above) — the macOS renderer cannot
  consume a `lightDiffuse` / raw ambient the framework does
  not yet export.
- **Amblit material wiring** (remainder items 1–3) — LANDED in
  mirror cycle 59 (`Linkpoint/AmblitMaterial.swift` + doc
  §Wiring in `docs/AMBLIT-MACOS.md`). What still waits on the
  world-view chunk: the `.mat` sources, the Filament
  `setParameter` calls, the IndirectLight intensity
  application, and the live leg. Do not wire it from this doc
  alone — the world view must confirm the FIRST XCODE BUILD
  pins in `AmblitMaterial.swift`.
- **No live session yet** — `ViewerSession.connect` is the
  session cycle's work; until it lands, no environment sync
  reaches the shell and the ambient state stays a shape + spec.
- **Renderer remainder** (above) is the next chunk: light
  entity, water feeds, IBL intensity, backlight — all specified
  here, none landed.

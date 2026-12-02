# Sun/moon light at night (E-1) on macOS (design §6)

Mirror target: **E-1 SUN/MOON LIGHT AT NIGHT** — the renderer-ready
chunk for macOS. The behaviour landed in Android
(Kaleaon/Linkpoint-Android remote `5ae59cff`, sessions 225–227;
record in the Android goal's
`hidden_files/sun-moon-light-e1-s225.md`). This doc records what
the macOS shell wires against, what it owns, and what is still the
next chunk — in macOS parameters, as a translation of the shared
behaviour, never a copy of another platform's shell.

## Base / Android surface wired against (read-only; base-seed untouched)

**Base is pre-E-1 — the gap this spec is written around.**
Base HEAD at this cycle: `e7c58b0` (U-59 in flight, tree dirty).
`src/commonMain/kotlin/app/linkpoint/core/env/Environment.kt`:

- `SkyState` (:29-35) has `lightDirection` but **no
  `lightDiffuse`** yet.
- `skyState` (:215-237) is still the pre-E-1 shape: `light = if
  (sunUp) sunDir else moonDir` (:227) — the neither-up case takes
  the below-horizon moon direction — and `moonBrightness = if
  (moonUp) sky.moonBrightness else 0.001` (:234), so a moon diffuse
  of 0.001x is fed where the viewer wants black. The E-1 base
  landing (add `lightDiffuse`, the neither-up branch) is an open
  dependency: the macOS renderer reads the light state from that
  landing, never re-derives the branch in Swift.

Reference implementation (Android, remote `5ae59cff`):

- `core/src/main/kotlin/app/linkpoint/core/env/Environment.kt`
  — `SkyState` (:60-70): `lightDirection` "towards whichever of
  sun / moon is up (the sun when both are); (0, 0, -1) when
  neither is up (viewer `getLightDirection` else-branch,
  `llsettingssky.cpp:1352-1367`)"; `lightDiffuse` "the sun
  diffuse when the sun is up, the moon diffuse when only the
  moon is up, black when neither is up (viewer `getLightDiffuse`
  + `setupHWLights` Light0 black, design §6, all-effects audit
  E-1)". `skyState` (:474-476): `light = if (sunUp) sunDir
  else if (moonUp) moonDir else (0, 0, -1)`; (:490-494):
  `sunDiffuse = attenuate(sunlightColor)`,
  `moonDiffuse = attenuate(sunlightColor) x moonBrightness`
  (0.001 fallback when the moon is down), `moonAmbient =
  (0.66*0.0125, 0.66*0.0125, 1.2*0.0125)`; (:495-496):
  `lightDiffuse = if (sunUp) sunDiffuse else if (moonUp)
  moonDiffuse else (0, 0, 0)`; glow 1.0 / `moonBrightness *
  0.25` / 0.0.
- `app/src/main/kotlin/app/linkpoint/viewer/world/EnvironmentRenderer.kt`
  — water feed (:317-318): `uLightColor` from `st.lightDiffuse`
  ("sun diffuse, moon diffuse, or black when neither body is
  up — lightDiffuse carries the branch"); `uLightDir` from
  `st.lightDirection` (:315); `uSurfaceAmbient` from `sunAmbient`
  if sun up else `moonAmbient` (:319); lighting feed (:333-336):
  `lighting.lightDir = st.lightDirection`,
  `lighting.lightColor = lightDiffuse`, `lighting.ambient` as
  above.
- `app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt`
  — the one directional light (:109-111, :144-150): built once
  as a Filament `DIRECTIONAL` light with `.intensity(SUN_INTENSITY)`,
  `.direction(-lightDir)`, `.castShadows(false)`; per sync
  (:542-548) `setDirection(sunEntity, -lightDir)` +
  `setColor(sunEntity, lightColor)` from the same `Lighting`
  the environment just updated. `SUN_INTENSITY = 3.0f` (:651).
- `app/src/main/kotlin/app/linkpoint/viewer/world/Materials.kt:18-25`
  — `Lighting(lightDir, lightColor, ambient, sky)`: the shared
  per-frame lighting value the renderer and the materials both
  read.
- `core/src/test/kotlin/app/linkpoint/core/SceneLightTest.kt`
  (5/5) — the test vectors this doc mirrors in §Test vectors.

Viewer pins (design §6, all-effects audit; pinned official
viewer `cf58687`): `getLightDirection` / `getLightDiffuse`
(`indra/llinventory/llsettingssky.cpp:1352-1384`); `setupHWLights`
(`pipeline.cpp` — neither-up black diffuses + direction
`(0, 1, 0, 0)` in the fixed-function path; the trunk follows the
shader-level −z rule for `lightDirection`, and the colour is
black in both paths so the direction difference is visually
moot); fixed 3.0f intensity matches the viewer non-classic
x3.0 (`deferredUtil:615`); `sceneLightStrength` divides ONLY
the forward backlight (`sumLightsSpecularV:47`,
`RenderSunDynamicRange` 3.5 overhead / 1.5 night).

## What this cycle landed (macOS shell)

- `Linkpoint/EnvironmentLight.swift` — framework-free:
  `MacEnvironmentLight` (Swift mirror of the E-1 `SkyState`
  light fields, field for field: `lightDirection`,
  `lightDiffuse`, `sunUp`/`moonUp`, `sunMoonGlowFactor`,
  `sunDiffuse`/`sunAmbient`, `moonDiffuse`/`moonAmbient`),
  `resolve(...)` (the pure E-1 selection branch over
  already-unit directions + core-computed diffuses — the core
  owns attenuation, the shell owns only the selection),
  `sunIntensity = 3.0`, `backlightDivisorOverhead = 3.5` /
  `backlightDivisorNight = 1.5` (recorded, NOT applied to this
  light), and `waterAmbient` (sun ambient while the sun is up,
  moon ambient otherwise). No renderer consumes it yet, by
  construction — it is labelled renderer-pending in its banner.
- `docs/E1-SUN-MOON-LIGHT-MACOS.md` — this parity spec.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file added
  (file ref + Sources build phase + group).

## macOS parameters honoured (translation, not a copy of iOS)

- **Filament on Metal, one directional light.** The macOS world
  view builds a single Filament `DIRECTIONAL` light entity
  (intensity `3.0`, non-physical normalized — never lux,
  `castShadows(false)` until E-7 lands), coloured with
  `lightDiffuse` and aimed with `-lightDirection` (Filament
  takes the direction the light *travels*). The entity stays in
  the scene in the neither-up case with a BLACK colour — it is
  never removed, so the dawn transition needs no rebuild, and
  a lit material with no light in the scene is black either way.
- **Water material feed.** The water material takes
  `uLightColor = lightDiffuse`, `uLightDir = lightDirection`,
  `uSurfaceAmbient = waterAmbient` from the same
  `MacEnvironmentLight` value each sync — the same three feeds
  Android's `EnvironmentRenderer` makes, expressed against the
  macOS water material when it lands.
- **Multi-window desktop app.** The light state is per-region
  (one session → one region → one `MacEnvironmentLight`), so
  every world window shares the same value; each window's
  renderer applies it to its *own* directional-light entity
  and its own water material. No per-window light state, no
  per-window sky.
- **Menu bar, no settings surface for E-1.** There is no user
  setting here — the light follows the region's EEP sky. The
  dynamic-sky IBL toggle (Settings window, ⌘,) is the only
  adjacent control and stays the session cycle's work.
- **Mouse + keyboard, no touch.** Nothing in E-1 takes input;
  recorded so a future chunk does not import a touch affordance
  from another platform's world view.
- **Z-up world.** Directions are Z-up throughout
  (`lightDirection.z >= 0` is "up"). The macOS Filament scene
  must confirm the same axis mapping on Metal on the first
  Xcode build (FIRST XCODE BUILD item in
  `EnvironmentLight.swift`).

## What must NOT be copied (pinned non-gaps)

- **Do NOT "fix" the 3.0f intensity.** It matches the official
  viewer's non-classic x3.0 (`deferredUtil:615`). A brighter or
  physical-lux value would diverge from the viewer.
- **Do NOT apply haze to objects (E-2 CLOSED).** The deferred
  viewer applies NO haze to objects at all (`pbrBaseLight`
  never touches `additive`/`atten`; `softenLightF` never calls
  `atmosFragLightingLinear`). The macOS lit path carries no
  haze term, matching the viewer. The forward-path
  `atmosLighting` question is open, not a gap.
- **Do NOT use the fixed-function neither-up direction.**
  `setupHWLights` uses `(0, 1, 0, 0)` + black; the trunk (and
  this spec) follow the shader-level rule `(0, 0, -1)` + black.
  The colour is black in both, so the difference is moot — do
  not "correct" one to the other.
- **Do NOT divide the sun by `sceneLightStrength`.** It divides
  ONLY the forward backlight (3.5 overhead / 1.5 night). The
  sun/moon light is never scaled by it, and neither are
  deferred punctual lights (E-3's territory).
- **Do NOT wire `sunAmbient` into the SH irradiance colours
  (E-6 CLOSED, session 259 — see
  `docs/E6-SH-AMBIENT-MACOS.md`).** The cloud-shadow raise
  reaches NEITHER the IBL intensity NOR the SH colours: the
  scene ambient is the raw sky ambient by day
  (`sceneAmbient`), and `sunAmbient` is the water-ambient
  input only. `DynamicSH.evalSample` takes no ambient input,
  and no SH ambient term is added.
- **Do NOT feed the 0.001x moon diffuse in the neither-up
  case.** The pre-E-1 trunk did; E-1 is black, exactly
  `(0, 0, 0)`.
- **Do NOT compute `lightDiffuse` in Swift from sunlight
  colour.** The attenuation (blue/haze density,
  transmittance, moon brightness) is the core's; the shell
  selects from the core's diffuses. Until base lands E-1,
  `resolve(...)` is fed by the test vectors only.

## Test vectors (a future renderer chunk checks against these)

From Android `SceneLightTest` (5/5), `DEFAULT_SKY`
(`moonBrightness` 0.5), `up = (0.3, 0.2, 0.9)`,
`down = (0.3, 0.2, -0.9)`, `norm(up) ≈ (0.3094, 0.2063, 0.9283)`:

1. **Sun up** (`sun = up, moon = down`): `sunUp` true,
   `moonUp` false; `lightDirection = norm(up)`;
   `lightDiffuse = sunDiffuse`; `lightDiffuse.sum() > 1.0`
   (daylight is bright); glow `1.0`.
2. **Moon only** (`sun = down, moon = up`): `sunUp` false,
   `moonUp` true; `lightDirection = norm(up)`;
   `lightDiffuse = moonDiffuse = sunDiffuse × 0.5`;
   `lightDiffuse.sum() < sunDiffuse.sum()` (moonlight is
   dimmer); glow `moonBrightness × 0.25 = 0.125`.
3. **Neither up** (`sun = down, moon = down`): both false;
   `lightDirection = (0, 0, -1)` exactly;
   `lightDiffuse = (0, 0, 0)` exactly; glow `0.0`.
4. **Both up** (`sun = up, moon = up`): the sun wins —
   `lightDirection = norm(up)`, `lightDiffuse = sunDiffuse`.
5. **Default sky** (no explicit directions): the sun is up;
   `lightDiffuse = sunDiffuse`.

`MacEnvironmentLight.resolve(...)` implements exactly this
branch over the caller's diffuses; vectors 1–4 are checkable
against it without a renderer or a framework (directions +
stub diffuses in, selected light out). Vector 5 needs the
core's `DEFAULT_SKY` and belongs to the base-landing chunk.

## Renderer-side remainder (the NEXT chunk, not this one)

Recorded here so the next cycle — or the mirror coordinator —
can pick it up without re-deriving it. None of it is faked as
done:

1. **Base E-1 landing.** `SkyState.lightDiffuse` + the
   neither-up branch in base `Env.skyState` (base-seed
   `src/commonMain/kotlin/app/linkpoint/core/env/Environment.kt:29-35,215-237`).
   Until it lands, the macOS renderer has no framework value
   to read — `resolve(...)` is the shape, not the source.
2. **Directional-light entity.** Build the one Filament
   `DIRECTIONAL` light per world window (intensity 3.0,
   `castShadows(false)`), update colour + `-lightDirection`
   each sync from the framework `SkyState` via an adapter
   (the adapter owns the Kotlin/Native export spellings —
   FIRST XCODE BUILD items in `EnvironmentLight.swift`).
3. **Water material feeds.** `uLightColor` / `uLightDir` /
   `uSurfaceAmbient` from the same state each sync, against
   the macOS water material.
4. **IBL intensity from ambient.** The IndirectLight intensity
   follows `Lighting.ambient` (luminance) as Android's does —
   fed from `sceneAmbient`, the RAW sky ambient by day
   (E-6 CLOSED, session 259 — see
   `docs/E6-SH-AMBIENT-MACOS.md`); the cloud-shadow raise
   reaches neither the IBL nor the SH colours. NOTE: design §6
   (session 260) has since DECIDED the amblit remainder —
   diffuse IBL = (1-s)·amblit + s²·probe — which SUPERSEDES
   the luminance rule for the intensity once the trunk's
   material wiring lands; the world-view chunk must wire the
   probe-scale rule then, not the old rule. Until then this
   item stands as the raw-ambient feed.
5. **Backlight (forward path only).** When a forward backlight
   exists, divide it by `RenderSunDynamicRange` (3.5 overhead
   / 1.5 night) — and by nothing else. There is no backlight
   in the deferred path; do not invent one.

## Verification performed

- **Swift review (no Swift toolchain on this VM):** brace/paren/
  bracket balance checked mechanically on all nine Swift files;
  the E-1 branch in `resolve(...)` re-checked against Android
  `Env.skyState` (:474-476, :495-496) line by line; `norm(up)`
  recomputed independently (≈ (0.3094, 0.2063, 0.9283)).
- **Project file:** pbxproj referentially validated (all ids
  resolve; the new file in the Sources build phase and the
  Linkpoint group).
- **Live grid:** local OpenSim (127.0.0.1:9000) up at cycle start
  (HTTP 404, the expected signature). No new grid call exists
  in this chunk (the light state arrives over the existing
  environment sync once `connect` is wired), so no live E-1 leg
  was possible or claimed. No live-socket MockGrid tests —
  excluded per the mirror rules.
- **Disk:** 55 GB free at start — exactly at the floor; no
  downloads, no clones, no installs.
- **Base untouched:** base-seed read-only throughout (U-59 in
  flight there, tree dirty).

## Pending (honest, not hidden)

- **Apple proof pending — no Xcode on this VM.** Nothing in this
  repo has been compiled. The first Xcode build must confirm
  the items in `EnvironmentLight.swift`'s FIRST XCODE BUILD
  banner (base `SkyState.lightDiffuse` landing, export
  spellings, Z-up / Metal axis mapping) plus the cycle-1/2
  items.
- **Base E-1 landing is the blocker for the renderer chunk**
  (remainder item 1 above) — the macOS renderer cannot consume
  a `lightDiffuse` the framework does not yet export.
- **No live session yet** — `ViewerSession.connect` is the
  session cycle's work; until it lands, no environment sync
  reaches the shell and the light state stays a shape + spec.
- **Renderer remainder** (above) is the next chunk: light
  entity, water feeds, IBL intensity, backlight — all specified
  here, none landed.

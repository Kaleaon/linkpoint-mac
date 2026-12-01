# Water fog (E-4) — macOS parity spec

**Target:** E-4 underwater/fog (design §6, underwater bullet),
LANDED in Linkpoint-Android remote main `06997212` (local
`d137723`, tree `dec335ab`; parent `1840ac32`; Android sessions
247/248, COMPLETE ~09:06 CST), TRANSLATED to macOS parameters
(never iOS code, never the Android form).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Cycle:** mirror cycle 32, 2026-12-01
**Result:** LANDED — Swift mirror + per-session refog binding
pushed to remote main (shas in `docs/MIRROR-CYCLE-32.md`).

## §1 What E-4 is

The underwater look for objects seen through water: the
camera-under-water detection (`eyeZ < waterHeight`), the modified
fog density (`fogMod`, BUG-233797/233798), `waterFogKS`, and the
`getWaterFogViewNoClip` math in world space — ported from the
official viewer at cf58687 (`waterFogF.glsl`, `llsettingsvo.cpp`,
`llsettingswater.cpp:378-401`, `llviewercamera.cpp:700-721`).

The fog term lands in `prim_blend.mat` + `prim_lit_mask.mat`
only — the two materials mapping to the viewer's alpha passes —
via per-frame `Materials.refog`; `prim_lit.mat` (opaque),
`terrain.mat` and `prim.mat` get no term, viewer-faithfully
(opaque objects are fogged through the water surface's
framebuffer sample, `waterF.glsl:282-283`). Above-water fragments
are unchanged (the viewer would run `atmosFragLighting` there;
the trunk has no such term — E-2 CLOSED). Shoreline/depth fade
is CLOSED as a non-gap (`SHORELINE_FADE` never defined, fade = 1).

Still open after E-4 (NOT this mirror): the
`gUnderWaterProgram` surface variant + the PBR glint
(`blurMultiplier` → roughness, incl. the ×2 bind) — recorded as
pending in §9, do not mirror them.

## §2 Surface table (base/Android, pinned at d137723)

All paths are in the Android trunk (`~/workspace/linkpoint-android`),
read via `git show d137723:<path>` — never the dirty working
tree (session 249's PBR-glint work is in flight there).

| Piece | File | Lines | macOS mirror |
|---|---|---|---|
| Constants F=0.98, clamp 0.3, height 20.0 | `core/src/main/kotlin/app/linkpoint/core/env/WaterFog.kt` | :41, :44, :47 | `MacWaterFog.fogF`, `.waterFogLightClamp`, `.defaultWaterHeight` |
| `cameraUnderWater` | `WaterFog.kt` | :57 | `MacWaterFog.cameraUnderWater` |
| `modifiedWaterFogDensity` | `WaterFog.kt` | :67-75 | `MacWaterFog.modifiedWaterFogDensity` |
| `waterFogKS` | `WaterFog.kt` | :76 | `MacWaterFog.waterFogKS` |
| `waterFogViewNoClip` | `WaterFog.kt` | :103-134 | `MacWaterFog.waterFogViewNoClip` (+ `Fog`) |
| `applyWaterFog` | `WaterFog.kt` | :136-151 | `MacWaterFog.applyWaterFog` |
| `srgbToLinear` | `core/.../env/DynamicSH.kt` | :104-105 | `macSrgbToLinear` |
| `Lighting` fog fields + defaults | `app/.../world/Materials.kt` | :25-43 | `MacWaterFogParams` (+ `.default`) |
| `Materials.refog` + `applyFogParams` | `Materials.kt` | :325-355 | `MacWaterFogMaterials.refog` + `MacWaterFogBackend.applyWaterFog` |
| `EnvironmentRenderer.update` fog sync | `app/.../world/EnvironmentRenderer.kt` | :338-350 | `macWaterFogParams` + `PunctualLightSessionAdapter.waterFogParams` |
| `WorldRenderer.syncLights` per-frame call | `app/.../world/WorldRenderer.kt` | :469-474 | world view drives `refog` once per rendered frame (see §4) |
| `prim_blend.mat` params + `waterFog` fn | `materials/prim_blend.mat` | :19-36, :47-93, :110-114 | §3 verbatim; Swift `macWaterFogUnlit` |
| `prim_lit_mask.mat` params + `postLighting` | `materials/prim_lit_mask.mat` | :82-98, :277-312 | §3 verbatim; Swift `macWaterFogPostLighting` |
| `prim_lit.mat` / `prim.mat` — NO fog term | `materials/prim_lit.mat`, `materials/prim.mat` | (absent) | §6 — deliberately absent, viewer-faithful |
| `WaterFogTest` (14 tests) | `core/src/test/kotlin/app/linkpoint/core/WaterFogTest.kt` | :29-143 | vectors A1–A14 (§8) |
| `WaterFogMaterialTest` (6 tests) | `app/src/test/kotlin/app/linkpoint/viewer/world/WaterFogMaterialTest.kt` | whole file | vectors B1–B6 (§8) |
| `Env.DEFAULT_WATER` | base-seed `src/commonMain/kotlin/app/linkpoint/core/env/Environment.kt` | :44-47 | `MacWaterFog.defaultFogColor` / `.defaultFogDensity` / `.defaultFogMod` |
| Water height source | `WorldRenderer.kt` | :735 (`session.region.value?.waterHeight ?: 20f`) | §4 — region handshake, default 20 |

Viewer pins (cf58687): `waterFogF.glsl` (144 lines),
`LLSettingsVOWater::applySpecial` (`llsettingsvo.cpp:1063+`,
fog apply at :1130-1131, KS at :1123),
`getModifiedWaterFogDensity` (`llsettingswater.cpp:378-401`),
`cameraUnderWater` (`llviewercamera.cpp:700-721`),
`DEFAULT_WATER_HEIGHT` (`indra_constants.h:158`),
`WATER_FOG_LIGHT_CLAMP` (`llsettingsvo.h:149`, defined
`llsettingsvo.cpp:916`).
`applySkyAndWaterFog` callers: `fullbrightF.glsl:92`
IS_ALPHA, `materialF.glsl:419` BLEND, `alphaF.glsl:305`,
`pbralphaF.glsl:214`, `pbrmetallicroughnessF.glsl:318`
ALPHA_BLEND — never on the opaque lit path.

## §3 The pinned GLSL term, VERBATIM

Extracted from Android `prim_blend.mat` / `prim_lit_mask.mat`
at committed `d137723` (read via `git show`). The vectors
script (§8, Part B) extracts these blocks from this doc and
from the trunk and diffs them — zero differences.

### §3.1 `prim_blend.mat` — parameter block (:19-36)

```
        { type : float,  name : uFullbright },
        { type : float4, name : uUvXform },
        { type : float,  name : uRotation },
        { type : sampler2d, name : uTexture },
        // Water fog (design §6, underwater bullet; session 247, E-4; pinned
        // waterFogF.glsl at cf58687): the viewer fogs objects in the alpha
        // passes only (fullbrightF IS_ALPHA, materialF BLEND, alphaF,
        // pbralphaF, pbrmetallicroughnessF ALPHA_BLEND) — this transparent
        // unlit material is that path. The fog colour is the parsed sRGB fog
        // colour (linearised in-shader, as the viewer does); the density is
        // already modified for the underwater state by the renderer; KS is
        // 1 / max(lightDir.z, 0.3).
        { type : float3, name : uWaterFogColor },
        { type : float,  name : uWaterFogDensity },
        { type : float,  name : uWaterFogKS },
        { type : float,  name : uWaterHeight },
        { type : float3, name : uEyePos }
    ],
```

### §3.2 `prim_blend.mat` — `srgbToLinear` + `waterFog` (:47-93)

```
    // sRGB→linear EOTF (design §6, sRGB bullet; pinned srgbF.glsl:26-42) —
    // the fog colour is linearised with it, exactly as the viewer does
    // (waterFogF.glsl:73, srgb_to_linear(kc.rgb)).
    vec3 srgbToLinear(vec3 c) {
        vec3 low = c / vec3(12.92);
        vec3 high = pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4));
        return mix(high, low, lessThanEqual(c, vec3(0.04045)));
    }

    // Water fog (design §6, underwater bullet; session 247, E-4):
    // getWaterFogViewNoClip + applyWaterFogViewLinear (waterFogF.glsl:40-73,
    // :103-110), ported to world space — the eye→fragment ray replaces the
    // eye-space pos, the plane is z = uWaterHeight. A fragment above the
    // plane is returned unchanged (the viewer would run atmosFragLighting
    // there; the trunk has no such term — E-2 CLOSED). Below the plane the
    // colour is multiplied by D and the linear fog colour × L is added.
    // The colour here is display-encoded (the hand-rolled model
    // gamma-encodes with pow 1/2.2), so the fog runs on the 2.2-linearised
    // colour and re-encodes — the same gamma pair the material already uses,
    // not the viewer's exact sRGB EOTF (a trunk adaptation).
    vec3 waterFog(vec3 color, vec3 fragPos) {
        if (fragPos.z > materialParams.uWaterHeight) return color;
        vec3 eyePos = materialParams.uEyePos;
        vec3 view = normalize(fragPos - eyePos);
        float es = -view.z;
        float e0 = max(materialParams.uWaterHeight - eyePos.z, 0.0);
        // Ray–plane entry: the intersection when the eye is above, the eye
        // itself when below (waterFogF.glsl:91). The denominator is clamped
        // so the below-eye branch — where t is discarded by the mix — can
        // never divide by zero.
        float t = (materialParams.uWaterHeight - eyePos.z) / min(view.z, -1e-6);
        vec3 int_v = mix(eyePos + view * t, eyePos, step(eyePos.z, materialParams.uWaterHeight));
        float depth = length(fragPos - int_v);
        float l = max(depth, 0.1);
        float kd = materialParams.uWaterFogDensity;
        float ks = materialParams.uWaterFogKS;
        float t1 = -kd * pow(0.98, ks * e0);
        float t2 = kd + ks * es;
        float t3 = pow(0.98, t2 * l) - 1.0;
        float L = pow(min(t1 / t2 * t3, 1.0), 1.0 / 1.7);
        float D = pow(0.98, l * kd);
        vec3 lin = pow(color, vec3(2.2));
        lin = lin * D + srgbToLinear(materialParams.uWaterFogColor) * L;
        return pow(lin, vec3(1.0 / 2.2));
    }
```

Call site (`:110-114`):

```
        vec3 finalColor = c.rgb * light + c.rgb * materialParams.uGlow;
        material.baseColor = vec4(waterFog(finalColor, getWorldPosition()), c.a);
```

### §3.3 `prim_lit_mask.mat` — parameter block (:82-98)

```
        // Always 1.0 in this chunk: the bound projector is excluded from the
        // spot shadow slots, so no shadow map exists for it yet.
        { type : float,  name : uProjShadow },
        { type : sampler2d, name : uProjMap },
        // Water fog (design §6, underwater bullet; session 247, E-4; pinned
        // waterFogF.glsl at cf58687): the viewer fogs objects in the alpha
        // passes only (alphaF, pbralphaF, pbrmetallicroughnessF ALPHA_BLEND)
        // — this masked lit material is that path. The fog colour is the
        // parsed sRGB fog colour (linearised in-shader, as the viewer does);
        // the density is already modified for the underwater state by the
        // renderer; KS is 1 / max(lightDir.z, 0.3).
        { type : float3, name : uWaterFogColor },
        { type : float,  name : uWaterFogDensity },
        { type : float,  name : uWaterFogKS },
        { type : float,  name : uWaterHeight },
        { type : float3, name : uEyePos }
    ],
```

### §3.4 `prim_lit_mask.mat` — `postLighting` hook (:277-312)

```
    // Water fog (design §6, underwater bullet; session 247, E-4):
    // getWaterFogViewNoClip + applyWaterFogViewLinear (waterFogF.glsl:40-73,
    // :103-110), ported to world space. This is Filament's postLighting hook
    // — the fog multiplies the lit colour by D and adds the linear fog colour
    // × L, which postLightingColor (additive only) cannot express. The colour
    // here is linear pre-tone-mapping, so the viewer formula applies
    // verbatim. A fragment above the plane is returned unchanged (the viewer
    // would run atmosFragLighting there; the trunk has no such term — E-2
    // CLOSED). Open flag: the hook's order vs postLightingColor (the s246
    // projector term) inside Filament 1.53.4 is not pinned — a textured spot
    // shining on an underwater masked face may escape the fog.
    void postLighting(inout vec4 color, vec2 uv) {
        vec3 fragPos = getWorldPosition();
        if (fragPos.z > materialParams.uWaterHeight) return;
        vec3 eyePos = materialParams.uEyePos;
        vec3 view = normalize(fragPos - eyePos);
        float es = -view.z;
        float e0 = max(materialParams.uWaterHeight - eyePos.z, 0.0);
        // Ray–plane entry: the intersection when the eye is above, the eye
        // itself when below (waterFogF.glsl:91). The denominator is clamped
        // so the below-eye branch — where t is discarded by the mix — can
        // never divide by zero.
        float t = (materialParams.uWaterHeight - eyePos.z) / min(view.z, -1e-6);
        vec3 int_v = mix(eyePos + view * t, eyePos, step(eyePos.z, materialParams.uWaterHeight));
        float depth = length(fragPos - int_v);
        float l = max(depth, 0.1);
        float kd = materialParams.uWaterFogDensity;
        float ks = materialParams.uWaterFogKS;
        float t1 = -kd * pow(0.98, ks * e0);
        float t2 = kd + ks * es;
        float t3 = pow(0.98, t2 * l) - 1.0;
        float L = pow(min(t1 / t2 * t3, 1.0), 1.0 / 1.7);
        float D = pow(0.98, l * kd);
        color.rgb = color.rgb * D + srgbToLinear(materialParams.uWaterFogColor) * L;
    }
```

The `srgbToLinear` in the masked material is the same
three-line EOTF (already present there for the PBR texture
decodes); the fog hook reuses it. The NoClip core — the five
lines `t1` / `t2` / `t3` / `L` / `D` — is identical in both
fogged materials.

## §4 Params / binding model

- `MacWaterFogParams` is the five uniforms as one value
  (`uWaterFogColor` sRGB, `uWaterFogDensity` already
  modified, `uWaterFogKS`, `uWaterHeight`, `uEyePos`).
  `.default` is `Env.DEFAULT_WATER` (fog colour (0.0156,
  0.149, 0.2509), density 2.0, fogMod 0.25, height 20.0)
  with the camera at the origin — the value before the
  first environment sync.
- `macWaterFogParams(...)` is the `EnvironmentRenderer.update`
  half: underwater detection, modified density, KS. The
  density is modified for the underwater state HERE, not
  per fragment.
- `PunctualLightSessionAdapter.waterFogParams(...)` is the
  session/light-sync entry point: the world view calls it
  once per rendered frame with the region water settings,
  the scene light direction's z, and the LIVE eye position
  (the focused world view's camera), and pushes the result
  through `MacWaterFogMaterials.refog`.
- `MacWaterFogMaterials.refog(params:backend:)` is the
  `Materials.refog` mirror: one call pushes the five
  uniforms into every blend + masked-lit instance. The
  `instances` map mixes opaque (`prim`) and blend
  (`primBlend`) instances; the trunk selects by the cache
  key's `true|` blend flag — the macOS backend does the
  same selection on its side (blend + masked-lit only).
  Instances created after a call start with the material
  defaults until the next frame's call; lag is at most one
  frame (the same contract as `reproject`).
- The fog has NO unbind: the uniforms are always defined
  (defaults from `Env.DEFAULT_WATER`); above water the
  plane gate returns the fragment unchanged. `reset()`
  only drops the holder's stored copy.
- The opaque lit, opaque unlit and terrain instances take
  NO fog uniforms: setting a parameter a material does
  not declare would spam Filament's log every frame, and
  the viewer fogs no opaque object directly.

## §5 Hand-computed goldens

Default water fog colour (0.0156, 0.149, 0.2509) → exact-EOTF
linear (0.001207, 0.019378, 0.051237). All cases: `h = 20`,
`kd = 2`, `ks = 1`, white fragment colour. `L` and `D` are the
trunk test's pinned values (delta 0.002 there); the exact-EOTF
outputs below differ from the trunk test's comment-rounded
outputs by ≤ 0.000021 — inside that delta (see O-WF-1).

- **F1** lit (`postLighting`), eye (0,0,30), frag (0,0,10):
  view (0,0,-1), es 1, e0 0, entry (0,0,20), depth 10, l 10;
  t1 −2, t2 3, t3 0.98^30−1 ≈ −0.454516, L ≈ 0.495478,
  D = 0.98^20 ≈ 0.667608 → out
  (0.668206, 0.677209, 0.692995).
- **F2** unlit (gamma pair), same geometry, white
  display-encoded: lin = (0.668206, 0.677209, 0.692995),
  re-encoded pow(1/2.2) → (0.832557, 0.837637, 0.846456).
- **F3** lit, eye (0,0,15), frag (0,0,10): e0 5, the ray
  starts at the eye, depth 5, l 5; t1 ≈ −1.807842,
  t3 ≈ −0.261431, L ≈ 0.337306, D = 0.98^10 ≈ 0.817073 →
  out (0.817480, 0.823609, 0.834356).
- **F4** above-water fragment (frag z = 25, eye (0,0,30)):
  returned unchanged — both functions.
- **F5** exactly at the plane (frag z = 20, eye (0,0,30)):
  NOT above the plane, so the fog applies (depth 0 → l 0.1,
  D ≈ 0.995967, L ≈ 0.038985) → lit ch0 ≈ 0.996014.
- **F6** unlit, eye (0,0,15), frag (0,0,10): lin =
  (0.817480, 0.823609, 0.834356), re-encoded →
  (0.912467, 0.915570, 0.920981).

Modified-density goldens: above water → raw 2.0;
underwater with the default fogMod 0.25 → 2^0.25 ≈
1.189207; fogMod 25 clamps to 10 → 2^10 = 1024; negative
density −1.0 with non-integer mod 0.5 → 1.0 (BUG-233797/
233798); negative density −2.0 with integer mod 2.0 → 4.0.
KS: lightDirZ 0.85 → 1/0.85; 0.1 or −0.5 → 1/0.3.

## §6 macOS parameters (translation, never an iOS copy)

- Per-SESSION binding, not per-window: one fog parameter
  set per session, shared by every world-view window of
  that session. One driving camera per frame (the
  active/focused world view); the multi-window multi-camera
  selection is a follow-up, not silently modelled.
- The eye is the LIVE camera, pushed per frame: keyboard-first
  camera moves (WASD/arrows + mouse drag in the resizable
  desktop window) re-fog immediately. The ~1/s environment
  cadence only refreshes the water settings, never the eye.
- The per-frame drive is CVDisplayLink dt once the world
  view lands — the same once-per-frame rule as the light
  sync and `reproject`.
- No `.mat` files in this repo this cycle (D-WF-2): the shell
  has no Filament engine and no world view; copying the full
  `prim_blend.mat` / `prim_lit_mask.mat` would claim the
  whole lit-PBR parity (KHR transforms, sRGB, ORM channels)
  that macOS has not mirrored. The term lands as the Swift
  model + the pinned GLSL in §3; the `.mat` sources land
  with the world-view chunk.
- The macOS shell has no environment sync yet: the adapter
  method takes the region water settings + light direction
  as plain values until the environment sync lands — the
  same feed-shim shape as the light objects.

## §7 Decisions

- **D-WF-1** Mirror the resolver in Double (the trunk's
  precision) and the per-fragment functions in Float (the
  shader's precision) — one implementation of each, sharing
  the private `macWaterFogNoClip` core, mirroring the
  identical five lines in both `.mat` files.
- **D-WF-2** No `.mat` files this cycle (see §6). The GLSL
  is pinned verbatim in §3 instead.
- **D-WF-3** The unlit function keeps the trunk's gamma pair
  (pow 2.2 / pow 1/2.2), not the exact sRGB EOTF — a trunk
  adaptation, carried verbatim.
- **D-WF-4** The Swift `waterFogViewNoClip` uses the
  Kotlin branch form for the ray–plane entry (`eye below →
  eye itself`, else the intersection); the Float
  per-fragment core uses the shader's branch-free form
  (`min(view.z, -1e-6)` denominator + `step` mix, spelled
  as a `<=` ternary — identical at the plane, where
  t = 0 makes both forms the eye itself).
- **D-WF-5** `MacWaterFogParams` carries `eyePos` inside the
  value (unlike Android's `Lighting`, where the eye is a
  separate `refog` argument) — the five uniforms travel as
  one value, like the 18-uniform projector params.
- **D-WF-6** No unbind push for fog (the uniforms are always
  defined; the plane gate is the off switch). `reset()`
  only drops the holder's stored copy.
- **D-WF-7** The adapter owns the per-frame builder
  (`waterFogParams`), not a new environment adapter: the
  environment sync does not exist in macOS yet, and the
  fog params derive from the same per-frame call that
  drives the light sync + `reproject`.

## §8 Test vectors

`hidden_files/test-vectors/cycle32-macos-water-fog-vectors.py`
in the Apple goal — Parts A–E (see the script header for
the per-vector list):

- **Part A** — the 14 `WaterFogTest` cases transliterated
  (A1 camera strictly below; A2 density unchanged above
  water / fogMod ≤ 0; A3 pow underwater 2^0.25; A4 mod
  clamps to 10; A5 negative density + non-integer mod → 1.0;
  A6 negative density + integer mod → 4.0; A7 KS clamps;
  A8 eye-above/frag-below 10 m goldens; A9 eye-below 5 m
  goldens; A10 path clamp 0.1; A11 denser attenuates more;
  A12 apply leaves above-water alone; A13 apply
  multiplies+adds below; A14 exactly at the plane).
- **Part B** — the §3 GLSL blocks extracted from this doc
  and from the trunk `.mat` files at `d137723`, diffed —
  zero differences; the NoClip five lines identical in
  both fogged materials; the opaque materials
  (`prim_lit.mat`, `prim.mat`) carry no fog term.
- **Part C** — Swift source pins (constants, resolver,
  params struct + defaults, per-fragment functions, backend
  protocol, holder, adapter method, opaque exclusion).
- **Part D** — the §5 Float goldens F1–F6 recomputed by an
  independent Python implementation (tolerance 1e-3 for
  Float rounding + the gamma pair).
- **Part E** — local OpenSim answering (HTTP 404 = grid
  listening).

Balance + pbxproj:
`hidden_files/test-vectors/cycle32-macos-check.py` (the
cycle-31 checker, re-run for cycle 32).

## §9 Open items

- **O-WF-1** The trunk test's comment linearises the default
  fog colour as (0.001207, 0.019419, 0.051265); the exact
  EOTF gives (0.001207, 0.019378, 0.051237) — a ~4e-5
  rounding difference in the comment, inside the test's
  0.002 delta. Not a defect; the doc's §5 goldens use the
  exact EOTF and match the trunk test within its delta.
- **O-WF-2** `gUnderWaterProgram` surface variant — still
  open after E-4, NOT mirrored (pending, not landed).
- **O-WF-3** PBR glint (`blurMultiplier` → roughness,
  incl. the ×2 bind) — still open after E-4, NOT mirrored
  (pending, not landed).
- **O-WF-4** `postLighting` hook order vs
  `postLightingColor` (the s246 projector term) inside
  Filament 1.53.4 is unpinned — a textured spot shining on
  an underwater masked face may escape the fog (carried
  from the trunk).
- **O-WF-5** The viewer's `MIN_DIST_TO_WATER` (0.2 m camera
  clamp above/below the surface) is NOT ported — the trunk
  camera may sit exactly at the plane.
- **O-WF-6** First Xcode build: backend `setParameter`
  spellings for the five uniforms, the `.mat` parameter
  blocks against §3, framework module name + interop pins,
  XCFramework link.
- **O-WF-7** The `.mat` sources land with the world-view
  chunk; the live fog leg (camera below the water plane in
  a region, blend + masked-lit faces fogged, opaque faces
  untouched) waits on it (Joe-gated).
- **O-WF-8** Multi-window multi-camera selection: one
  driving camera per frame for now; the focused-view
  selection rule is a follow-up.
- **O-WF-9** The environment sync itself does not exist in
  macOS yet — the adapter takes the water settings as plain
  values until it lands.

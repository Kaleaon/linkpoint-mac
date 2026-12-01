# PBR water glint + underwater surface variant — macOS

**Date:** 2026-12-01 (mirror cycle 37)
**Target:** E-4 remainder — PBR glint + `gUnderWaterProgram`
surface variant, LANDED in Kaleaon/Linkpoint-Android remote
main `95f6a0fc` (Dec 1, 2026, sessions 249/250). Cycle 32
already mirrored the E-4 water-fog half on macOS
(`docs/WATER-FOG-MACOS.md` records the glint + underwater
variant as still open there); this cycle is the glint +
underwater-variant remainder only.
**Core:** none — Android-trunk-only remainder; the base has
no glint resolver. base-seed NOT touched (U-67 in flight).
NO WORK-QUEUE claim.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — Swift glint resolver + underwater
params / per-fragment reference / swap holder + this spec
(see `docs/MIRROR-CYCLE-37.md` for the push). No `.mat`
files yet — those land with the world view — and no live
glint leg is claimed.

## §1 The glint resolver

`Linkpoint/WaterGlint.swift` (framework-free) is the
`WaterGlint.kt` half, in Double (the trunk's precision).
Pinned official viewer cf58687 (full
cf5868712b8a6cad93f7bdca550206a318f6c7fa): the sun term is
GGX `pbrPunctual`
(`indra/newview/app_settings/shaders/class1/deferred/
deferredUtil.glsl:457-517`) called from
`class3/environment/waterF.glsl:321`, with `metallic = 1.0`,
`perceptualRoughness = blurMultiplier`
(`waterF.glsl:289-291`), the C++ bind
`fmaxf(0, blurMultiplier) * 2`
(`indra/newview/lldrawpoolwater.cpp:254` — the only
`blurMultiplier` occurrence in the pool), and the `specular`
uniform bound as `WATER_SPECULAR <- light_diffuse` in
`renderPostDeferred` (the sun/moon light colour,
normalised then scaled by `1.5 + 6 * ground_proj_sq`).
There is NO Blinn-Phong exponent anywhere in the water
path — the old `pow(..., 220.0)` glint is gone.

- `glintRoughness(blurMultiplier)` = `2 * max(0, blur)`,
  clamped to [0, 1] (the trunk's recorded deviation: the
  viewer puts no upper clamp on it, but a perceptual
  roughness is definitionally 0..1 and the probe-lod
  computation needs a bounded value; no stock water setting
  exceeds 0.5).
- `probeLod(roughness, levels)` = `roughness * (levels - 1)`
  — the class3 formula (`class3/deferred/
  reflectionProbeF.glsl:749`: `lod =
  (1.0-glossiness)*reflection_lods`, consumed via
  `textureLod` in `tapRefMap`). `class2/deferred/
  reflectionProbeF.glsl` has NO lod — its water function
  samples `texture(environmentMap, env_vec)` with no LOD.
  The trunk applies the class3 formula to its single
  cubemap anyway: the cubemap mip chain IS the roughness
  chain, so `textureLod(uEnvironmentMap, reflectDir,
  roughness * (levels - 1))` with `levels - 1 = 6` for the
  64px/7-level cubemap.
- `waterSpecular(lightDiffuse, lightDirection)`:
  normalised (zero light stays zero) and scaled by
  `1.5 + 6 * ground_proj_sq`, where `ground_proj_sq` is the
  squared horizontal length of the NORMALISED light
  direction — 1.5x overhead, 7.5x at the horizon.
- `punctualNormal(normal, distance, viewDirZ)`: the
  distance-flattened punctual normal (`waterF.glsl:321`):
  `normalize(wavef + up * max(dist, 32.0) / 32.0 * (1.0 - vdu))`
  with `vdu = clamp(2 * viewDirZ, 0, 1)`. Overhead there is
  no flattening; grazing it grows with distance.
- `pbrPunctualSpec(specularColor, perceptualRoughness, n, v, l)`:
  the CPU reference of `pbrPunctual` for the water case
  (`metallic = 1.0`, purely specular): `spec =
  F * G * D / (4 * NdotL * NdotV)`, `nl = NdotL`, with the
  roughness floor `8/255` (`:468`), Schlick Fresnel
  (pow 5), Smith-Schlick-GGX geometry, GGX/Trowbridge-Reitz
  distribution.
- `macCubemapLevels(for:)` = `log2(size) + 1` (7 for the
  64px default) — the trunk's `DynamicCubemap.levelsFor`;
  no DynamicCubemap mirror exists in mac-seed yet, so the
  one function the glint needs lives here. (Swift's Int is
  64-bit: the count is done in Int32, or the level comes
  out negative — recorded in the code.)

## §2 The water.mat glint block (pinned text)

The shader-side port lives in the trunk's
`materials/water.mat` — the new parameters plus the GGX
block replacing the Blinn-Phong glint. The `.mat` source
itself lands with the world-view chunk; this text is the
pin to compile against (from `95f6a0fc`):

```
        { type : float,  name : uRoughness },
        { type : float,  name : uReflectionLod },
        { type : float3, name : uSpecular }
```

```
            skyReflection = toneMapSky(textureLod(materialParams_uEnvironmentMap, reflectDir, materialParams.uReflectionLod).rgb);
```

```
        float rough = max(materialParams.uRoughness, 8.0 / 255.0);
        float alphaRough = rough * rough;
        vec3 specColor = pow(materialParams.uSpecular, vec3(2.2));
        float vdu = clamp(2.0 * viewDir.z, 0.0, 1.0);
        vec3 puncN = normalize(normal + vec3(0.0, 0.0, 1.0) * (max(distanceToCamera, 32.0) / 32.0 * (1.0 - vdu)));
        vec3 lightDirN = normalize(materialParams.uLightDir);
        vec3 h = normalize(lightDirN + viewDir);
        float nDotL = clamp(dot(puncN, lightDirN), 0.001, 1.0);
        float nDotV = clamp(abs(dot(puncN, viewDir)), 0.001, 1.0);
        float nDotH = clamp(dot(puncN, h), 0.0, 1.0);
        float vDotH = clamp(dot(viewDir, h), 0.0, 1.0);
        float refl90 = clamp(max(max(specColor.r, specColor.g), specColor.b) * 25.0, 0.0, 1.0);
        vec3 fresnel = specColor + (vec3(refl90) - specColor) * pow(clamp(1.0 - vDotH, 0.0, 1.0), 5.0);
        float attL = 2.0 * nDotL / (nDotL + sqrt(alphaRough * alphaRough + (1.0 - alphaRough * alphaRough) * (nDotL * nDotL)));
        float attV = 2.0 * nDotV / (nDotV + sqrt(alphaRough * alphaRough + (1.0 - alphaRough * alphaRough) * (nDotV * nDotV)));
        float roughSq = alphaRough * alphaRough;
        float fDen = (nDotH * roughSq - nDotH) * nDotH + 1.0;
        float distr = roughSq / (3.14159265 * fDen * fDen);
        vec3 specTerm = fresnel * (attL * attV) * distr / (4.0 * nDotL * nDotV);
        vec3 punctual = clamp(nDotL * specTerm, vec3(0.0), vec3(10.0)) * materialParams.uLightColor;
        vec3 color = mix(refracted, skyReflection * radianceScale, reflectance) + punctual;
```

Notes carried from the trunk: `specularColor` is the
linearised WATER_SPECULAR (`uSpecular`, the scaled light
colour); the 2.2-gamma pair is the trunk's unlit
linearisation (s247 precedent), not the viewer's sRGB EOTF;
the punctual is clamped to 10 like the viewer (`:323`);
shadow/atten are 1.0 (no shadows yet, no attenuation) and
`uLightColor` plays the `sunlit_linear` role. The
EnvironmentRenderer binds `uRoughness` (from
`glintRoughness`), `uReflectionLod` (from `probeLod` with
`levelsFor()`), and `uSpecular` (from `waterSpecular`) on
every environment sync.

## §3 The underwater variant

`Linkpoint/WaterUnderwater.swift` is the trunk's
`materials/underwater.mat` half: the port of the viewer's
`gUnderWaterProgram`
(`class3/environment/underWaterF.glsl`, 87 lines; selected
in `lldrawpoolwater.cpp renderPostDeferred` when
`cameraUnderWater()`, sharing the `waterV` vertex shader
with `gWaterProgram`). The viewer variant is stripped — no
PBR, no atmospherics, no fresnel, no blur, no reflection
probes, no depth/shoreline fade — just bump distortion, the
exclusion mask, the framebuffer sample (or fog colour) and
water fog (`main()` :60-87).

- `MacWaterUnderwaterParams`: the seven uniforms as one
  value (uFogColor, uFogDensity, uFogKS, uWaterHeight,
  uCameraPos, uSurfaceAmbient, uLightColor) with the
  per-sync builder `macWaterUnderwaterParams` (density
  modified for the underwater state; the live camera
  pushed per sync).
- `macWaterUnderwaterColor`: the per-fragment Swift
  reference of the eye-below branch only — refracted fog
  colour (the same term `water.mat` uses) + the WaterFog
  fog term (ray starts at the eye, `l` is the
  eye-to-fragment distance) + opacity from the fog density
  along the view path (`clamp(1.0 - exp(-density * 0.6 /
  facing), 0.45, 0.97)`, facing clamped to 0.12 — viewed
  from below the surface is nearly opaque).
- `MacWaterUnderwaterMaterials` + `MacWaterUnderwaterBackend`:
  the swap holder — the seven uniforms ride every sync so
  the swap never shows stale values, and the water entity
  swaps material instances only when the eye crosses the
  plane (`eyeBelow != waterUnderwater`, the trunk's rule;
  the viewer selects per frame, the trunk at the sync
  cadence). Per-SESSION, not per-window (the same
  single-set shape as `MacWaterFogMaterials`).
- Recorded deviations (carried from the trunk): no bump
  fetch (no screenTex / exclusionTex in the trunk), no
  reflection / glint / fresnel; transparent blending kept
  (the viewer disables blending — it overwrites the
  framebuffer with its own screen sample; the trunk has no
  screen sample to overwrite with).

The full `underwater.mat` (90 lines) is pinned verbatim
below — the `.mat` file lands with the world-view chunk:

```
// The water surface seen from BELOW (design §6, water bullet; session 249,
// all-effects audit E-4): the trunk port of the viewer's gUnderWaterProgram
// (class3/environment/underWaterF.glsl, 87 lines; selected in
// lldrawpoolwater.cpp renderPostDeferred when cameraUnderWater(), sharing the
// waterV vertex shader with gWaterProgram). The viewer variant is stripped —
// no PBR, no atmospherics, no fresnel, no blur, no reflection probes, no
// depth/shoreline fade — just bump distortion, the exclusion mask, the
// framebuffer sample (or fog colour) and water fog (main() :60-87).
//
// Trunk translation: the trunk has no screenTex framebuffer copy and no
// exclusionTex, so there is nothing for the bump distortion to distort and
// no mask — this material has no bump fetch at all. What remains is the
// refracted fog colour (the same term water.mat uses, the trunk's analogue
// of the framebuffer sample) plus the WaterFog fog term in-shader
// (getWaterFogViewNoClip, waterFogF.glsl:40-73, ported from WaterFog.kt;
// the eye is always below the plane while this material is bound, so only
// that branch is implemented). No reflection, no glint, no fresnel.
// The viewer's water pass runs with blending DISABLED (it overwrites the
// framebuffer with its own screen sample); the trunk keeps its transparent
// blending (it has no screen sample to overwrite with) and reuses
// water.mat's fog-density opacity — recorded deviation. Bound by
// EnvironmentRenderer, which swaps the water entity's material instance to
// this one when the eye crosses the plane.
material {
    name : underwater,
    shadingModel : unlit,
    blending : transparent,
    culling : none,
    depthWrite : false,
    variables : [
        world
    ],
    parameters : [
        { type : float3, name : uFogColor },
        { type : float,  name : uFogDensity },
        { type : float,  name : uFogKS },
        { type : float,  name : uWaterHeight },
        { type : float3, name : uCameraPos },
        { type : float3, name : uSurfaceAmbient },
        { type : float3, name : uLightColor }
    ]
}

vertex {
    void materialVertex(inout MaterialVertexInputs material) {
        material.worldPosition = vec4(getPosition().xy, materialParams.uWaterHeight, 1.0);
        material.world = vec4(material.worldPosition.xyz, 0.0);
    }
}

fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        vec3 vWorld = variable_world.xyz;
        vec3 toCamera = materialParams.uCameraPos - vWorld;
        float distanceToCamera = length(toCamera);
        vec3 viewDir = toCamera / max(distanceToCamera, 0.0001);

        // Refracted colour: the water's fog tint, lit by what reaches the
        // surface — the same term water.mat uses.
        vec3 color = pow(clamp(materialParams.uFogColor
            * (materialParams.uSurfaceAmbient + materialParams.uLightColor * 0.6) * 1.6, 0.0, 1.0), vec3(1.0 / 2.2));

        // Water fog (WaterFog.getWaterFogViewNoClip, waterFogF.glsl:40-73,
        // world-space port): the eye is below the plane while this material
        // is bound, so the ray starts at the eye (int_v = eye) and l is the
        // eye-to-fragment distance. The fog colour is linearised with the
        // trunk's unlit 2.2-gamma pair (s247 precedent).
        vec3 view = -viewDir;
        float es = -view.z;
        float e0 = max(materialParams.uWaterHeight - materialParams.uCameraPos.z, 0.0);
        float l = max(distanceToCamera, 0.1);
        float kd = materialParams.uFogDensity;
        float ks = materialParams.uFogKS;
        float t1 = -kd * pow(0.98, ks * e0);
        float t2 = kd + ks * es;
        float t3 = pow(0.98, t2 * l) - 1.0;
        float fogL = pow(min(t1 / t2 * t3, 1.0), 1.0 / 1.7);
        float fogD = pow(0.98, l * kd);
        vec3 fogLinear = pow(materialParams.uFogColor, vec3(2.2));
        color = color * fogD + fogLinear * fogL;

        // Opacity from the fog density along the view path, as in water.mat.
        // Viewed from below viewDir.z is negative, so facing clamps to 0.12
        // and the surface is nearly opaque — the fog colour dominates.
        float facing = max(viewDir.z, 0.12);
        float opacity = clamp(1.0 - exp(-materialParams.uFogDensity * 0.6 / facing), 0.45, 0.97);
        material.baseColor = vec4(color, opacity);
    }
}
```

## §4 Decisions

- **D-GLINT-1:** the resolver is transliterated 1:1 from
  `WaterGlint.kt` (constants, the ×2 bind, the [0, 1]
  clamp, the probe-lod formula, the specular scale, the
  flattened normal, the GGX reference) — no macOS
  re-derivation. The Swift goldens match the trunk's
  `WaterGlintTest` values exactly (see §5).
- **D-GLINT-2:** the glint uniforms ride the ~1/s
  environment sync; the eye position for the punctual
  normal is the LIVE camera, pushed per frame like the
  fog's eye position.
- **D-UW-1:** the underwater variant is the eye-below
  branch only, with the trunk's recorded deviations kept
  (transparent blending, no bump fetch). The swap is
  evaluated at the sync cadence, never per frame.
- **D-UW-2:** the fog colour is linearised with the
  trunk's unlit 2.2-gamma pair (s247 precedent), not the
  viewer's exact sRGB EOTF — the same adaptation the fog
  term already makes.

## §5 Open items

- **O-GLINT-1:** the `.mat` sources (`water.mat` glint
  block, `underwater.mat` verbatim) land with the world
  view, which owns the Filament material build.
- **O-GLINT-2:** first Xcode build pins for the underwater
  backend (`setParameter` spellings, the
  `RenderableManager.setMaterialInstanceAt` C++ spelling —
  see the file's banner).
- **O-GLINT-3:** live leg — glint + underwater variant
  against the local OpenSim, Joe-gated.

## §6 Verification

Vectors `cycle37-macos-scriptdialogs-glint-vectors.py`
(in the Apple goal's `hidden_files/test-vectors/`): the
Swift resolver transliterated in Python against the
trunk's `WaterGlintTest` goldens (roughness 0.08 @ blur
0.04 / 0.0 / 1.0 @ 0.5 / 0.0 @ -1.0 / 1.0 @ 0.6 and 2.0;
levels 7 @ 64 / 1 @ 1; probe lod 0.48 / 0.0 / 6.0 / 0.0;
specular 0.78672/0.83740/0.96427 overhead and
3.93360/4.18702/4.82137 at the horizon; zero light stays
zero; punctual normal 0.20953/0.0/0.97780 at grazing 64 m
and unchanged overhead; GGX spec 1942.8094 overhead
smooth, 0.039789 rough, 0.000670/0.000586/0.000503
angled, floor equality); the underwater colour reference
against the `.mat` term (opacity clamp, fog dominance
from below); the swap rule (crossing flips, same side
does not); the `.mat` pin texts present verbatim in this
doc; pbxproj Sources == Swift files on disk. No matc, no
Filament engine here; no live leg — Joe-gated.

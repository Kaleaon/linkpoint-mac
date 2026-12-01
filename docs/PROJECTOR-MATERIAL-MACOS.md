# Spot-light projector material pass — macOS

**Mirror cycle 31, 2026-12-01.** Target: the E-3 material pass
(design §6), LANDED in Linkpoint-Android remote main `1840ac32`
(local `6175a1d`, tree `6fe3c806`; session 246 COMPLETE ~07:12
CST): the `postLighting` term in `prim_lit.mat` + the masked
sibling `prim_lit_mask.mat`, plus Filament spot-entity
suppression for the bound textured spot. Capture note:
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/`
(the cycle-29 "Pending mirror" note).

## §1 What the Android chunk is

`prim_lit.mat` / `prim_lit_mask.mat` — a `postLighting` term
gated on `uUseProjector`: `dlit × 3.25 × dist_atten × shadow`
diffuse + `amb_rgb × 3.25` ambiance, focus ramp, diffuse edge
fade, ambient radial falloff, texture linearised in-shader
(pinned `spotLightF.glsl` + `deferredUtil.glsl` at cf58687).
`Materials.reproject(projector, texture)` pushes one
projector's frustum + texture into every cached lit and
lit-masked instance (`uProjShadow` always 1.0); null unbinds.
`WorldRenderer.syncLights` prefetches each textured spot's
projection texture, selects the bound projector with
`selectBoundProjector` (first textured spot in closest-first
order whose texture is resident — closes the s244 open flag:
`GpuTextures` remembers the fetched width for
`PROJECTOR_LOD`), suppresses the bound light's Filament entity
(`continue` — left out of `keep`, so the stale sweep destroys
any entity it had), excludes it from the spot shadow slots,
and calls `reproject` every frame. Tests:
`ProjectorSelectTest` 6/6, `SpotProjectorMaterialTest` 9/9,
Lit 10/10, Occlusion 3/3, Srgb 5/5, Unlit 4/4; full `all` 62
classes, 473 passing, failures only the standing socket set.
Honest limits: single projector only (other textured spots
keep plain-cone entities); no specular lobe; shadow factor
1.0; texture V orientation unconfirmed; on-screen look
unverified; live OpenSim proof unattempted.

## §2 macOS mapping

| Android (Kotlin / GLSL) | macOS (Swift) | Notes |
|---|---|---|
| `prim_lit.mat` + `prim_lit_mask.mat` projector params (18) | `MacProjectorMaterialParams` (`Linkpoint/ProjectorMaterial.swift`) | Field for field; `float3` → `SIMD3<Float>`, `sampler2d uProjMap` → `texture: UUID` |
| `postLighting` term (GLSL) | `macProjectorPostLighting(params:worldPos:normal:baseColor:diffuseSample:ambianceSample:)` | Same math, reads the params as the shader reads its uniforms; §3 pins the GLSL verbatim |
| `Materials.reproject` | `MacLitProjectorMaterials.reproject(projector:texture:backend:)` + `macProjectorMaterialParams` | Per-session holder; `MacProjectorMaterialBackend` is the world view's seam (one call covers lit + lit-masked) |
| `syncLights` suppression (`continue` + stale sweep) | `MacFilamentLightSync.sync(..., suppressedLocalId:)` (`FilamentLights.swift`) | Default nil — existing callers unchanged |
| `syncLights` order (prefetch → select → winners-from-filtered → loop → reproject) | `PunctualLightSessionAdapter.filamentLightSpecsShadowWinnersAndProjector` | ONE fader tick; winners from specs minus the bound id |
| `GpuTexture` remembers width | `GpuTextureCache.widthsById` + `projectionTextureWidth(for:)` (`TextureEviction.swift`) | Admit-time memory; dropped on every removal path |
| `MacProjectionTextureSource` | unchanged (`SpotProjector.swift`) | The world view's source reads `cache.projectionTextureWidth(for:)` from the main actor |
| `selectBoundProjector` / `macSelectBoundProjector` | unchanged (`SpotProjector.swift`) | Already landed cycle 29; re-verified this cycle (vectors Part A) |
| `macFocusLodFor` / `macDiffuseEdgeFade` / `macAmbientRadialFalloff` | reused by `macProjectorPostLighting` | One implementation of each formula |
| — | `docs/PROJECTOR-MATERIAL-MACOS.md` (this file) + `docs/MIRROR-CYCLE-31.md` | Parity spec + cycle record |

Guards (deliberate trunk deviations, all mirrored): fov/2
coerced into the Filament cone range, half-angle capped just
below π/2, scale components coerced to ≥1e-6, range clamped
to ≥1e-3, `diffuseEdgeFade` with projLod ≤ 0 / edge ≤ 0
returns 1.0, no far clip (the viewer never tests z > 1).

## §3 The term (pinned GLSL — verbatim from Android `prim_lit.mat`)

The masked sibling carries the IDENTICAL term (pinned by
Android `SpotProjectorMaterialTest.maskedAndOpaqueCarryTheIdenticalTerm`;
the mask discard only touches the base-colour alpha). The
macOS `.mat` sources (`prim_lit.mat` / `prim_lit_mask.mat`
with this term) land with the world-view chunk — the shader
language is the same on Metal — and this section is the pin
they are checked against. The Swift term function
(`macProjectorPostLighting`) is the same text transliterated
line for line; the vectors (Part B) pin its arithmetic
against the hand-computed goldens in §5.

```glsl
        // Spot-light projector postLighting term (design §6, E-3 material
        // pass, session 246; pinned spotLightF.glsl + deferredUtil.glsl at
        // cf58687). The viewer runs one deferred pass per spot; the trunk is
        // forward, so the single bound projector's contribution is added here
        // as Filament's postLightingColor — after the lit BRDF, before tone
        // mapping — the forward analogue of the viewer's additive
        // light-buffer pass. The term is diffuse + ambiance only: the
        // viewer's pbrPunctual specular lobe has no forward analogue here
        // yet (open gap). The diffuse lobe is the Lambertian forward
        // analogue (albedo/π × NdotL); the light direction for that NdotL is
        // the projector ORIGIN (spotLightF:245), while the distance
        // attenuation and the focus ramp use the light CENTER
        // (clipProjectedLightVars: l_dist = −dot(center − pos, proj_n)).
        if (materialParams.uUseProjector > 0.5) {
            vec3 projPos = getWorldPosition();
            vec3 projToCenter = projPos - materialParams.uProjCenter;
            float projCenterDist = length(projToCenter);
            vec3 projRel = projPos - materialParams.uProjOrigin;
            float projZ = dot(projRel, materialParams.uProjAxis);
            // clipProjectedLightVars (deferredUtil:254-285): discard beyond
            // the influence size or before the projector near plane. There
            // is deliberately no far clip — the viewer never tests z > 1.
            if (projCenterDist < materialParams.uProjSize && projZ >= materialParams.uProjNear) {
                float projX = dot(projRel, materialParams.uProjRight);
                float projY = dot(projRel, materialParams.uProjUp);
                vec2 projTc = vec2(0.5) + 0.5 * vec2(
                    projX / (projZ * materialParams.uProjTanHalfFov * materialParams.uProjAspect),
                    projY / (projZ * materialParams.uProjTanHalfFov));
                // Cone test (spotLightF:295-297): proj_tc.x/y ∈ (0,1), strict.
                if (all(greaterThan(projTc, vec2(0.0))) && all(lessThan(projTc, vec2(1.0)))) {
                    // Focus ramp (getProjectedLightDiffuseColor,
                    // deferredUtil:454-467): lod 0 while l_dist ≤ focus,
                    // ramping to projLod at focus + range.
                    float projLdist = dot(projPos - materialParams.uProjCenter, materialParams.uProjAxis);
                    float projDiff = clamp((projLdist - materialParams.uProjFocus) / materialParams.uProjRange, 0.0, 1.0);
                    float projLod = projDiff * materialParams.uProjLod;
                    // Diffuse sample (getTexture2DLodDiffuse, :384-413):
                    // the projection texture is uploaded linear and decoded
                    // in-shader, like every other PBR texture in this file.
                    vec4 projPlcol = textureLod(materialParams_uProjMap, projTc, projLod);
                    projPlcol.rgb = srgbToLinear(projPlcol.rgb);
                    // Diffuse edge fade (:384-413): det = min(lod/(projLod·0.5), 1),
                    // edge = 0.25·det, fade = clamp(d/edge, 0, 1). lod 0 is the
                    // sharpest — no fade — so an edge of 0 returns 1.0 (the
                    // viewer's d/0 limit); projLod ≤ 0 likewise.
                    float projDet = materialParams.uProjLod > 0.0 ? min(projLod / (materialParams.uProjLod * 0.5), 1.0) : 1.0;
                    float projEdge = 0.25 * projDet;
                    float projDmin = min(0.5 - abs(projTc.x - 0.5), 0.5 - abs(projTc.y - 0.5));
                    float projEdgeFade = projEdge > 0.0 ? clamp(projDmin / projEdge, 0.0, 1.0) : 1.0;
                    vec3 projDlit = materialParams.uProjColor * projPlcol.rgb * projPlcol.a * projEdgeFade;
                    // Distance attenuation (calcLegacyDistanceAttenuation,
                    // deferredUtil:173-189): (1 − clamp((d+falloff)/(1+falloff)))² × 2.0.
                    float projDistN = projCenterDist / materialParams.uProjSize;
                    float projAtten = 1.0 - clamp((projDistN + materialParams.uProjFalloff) / (1.0 + materialParams.uProjFalloff), 0.0, 1.0);
                    float projDistAtten = projAtten * projAtten * 2.0;
                    // Half-vector light direction uses the ORIGIN (spotLightF:245).
                    vec3 projL = normalize(materialParams.uProjOrigin - projPos);
                    float projNl = max(dot(material.normal, projL), 0.0);
                    // PBR diffuse (spotLightF:319): intensity = dist_atten ×
                    // dlit × 3.25 × shadow; the forward BRDF is albedo/π × NdotL.
                    vec3 projDiffuse = projDlit * 3.25 * projDistAtten * materialParams.uProjShadow
                        * (material.baseColor.rgb / 3.14159265) * projNl;
                    // Ambiance (getProjectedLightAmbiance, :423-442): sampled at
                    // full projLod, NO focus ramp; radial falloff
                    // (getTexture2DLodAmbient, :355-380); amb_da = ambiance ×
                    // (1 + nl²·0.5+0.5), attenuated, capped at 1 − lit — the
                    // trunk's lit proxy is projNl, so ambiance adds nothing
                    // where the diffuse term already lights the fragment.
                    // Noise is 1.0 (no dither texture in the trunk).
                    vec4 projAmbTex = textureLod(materialParams_uProjMap, projTc, materialParams.uProjLod);
                    projAmbTex.rgb = srgbToLinear(projAmbTex.rgb);
                    vec2 projAmbOff = projTc - vec2(0.5);
                    float projRadial = clamp((0.25 - dot(projAmbOff, projAmbOff)) / 0.25, 0.0, 1.0);
                    vec3 projAmbRgb = projAmbTex.rgb * projAmbTex.a * projRadial;
                    float projAmbDa = materialParams.uProjAmbiance * (1.0 + (projNl * projNl * 0.5 + 0.5));
                    projAmbDa *= projDistAtten;
                    projAmbDa = min(projAmbDa, 1.0 - projNl);
                    // Ambiance (spotLightF:330): amb_rgb × 3.25, unshadowed.
                    vec3 projAmb = projAmbDa * materialParams.uProjColor * projAmbRgb * 3.25
                        * (material.baseColor.rgb / 3.14159265);
                    material.postLightingColor = vec4(projDiffuse + projAmb, 1.0);
                }
            }
        }
```

## §4 The params / binding model

`MacProjectorMaterialParams` is the 18 uniforms as one
value (`useProjector` is a built-value flag — always 1.0
when bound; unbinding is the absence of a value, not a
flag). `macProjectorMaterialParams(projector:texture:)`
builds it from a resolved `MacSpotProjector` (nil in →
nil out) and pins `shadow` to 1.0 and `color` to linear
colour × alpha. `MacLitProjectorMaterials` is the
per-session holder: `reproject(projector:texture:backend:)`
builds the params (never the caller — the call site
cannot bind a projector to a different texture by
accident), stores the binding, and drives the
`MacProjectorMaterialBackend` — the world view implements
it against its lit + lit-masked material instances (one
call covers both, as the trunk's loop over
`litInstances` + `litMaskedInstances` does). A nil
projector (or nil texture) unbinds: the stored binding
clears and the backend clears the term, so a region with
no resident textured spot never shows a stale projector.
`reset()` clears the binding without touching the
backend's instances (logout / teardown — the backend
destroys its instances itself). The world view drives
`reproject` once per rendered frame from the adapter's
combined per-frame call; a new material instance starts
unbound (the material default) until the next frame's
call, so the lag is at most one frame.

## §5 Hand-computed goldens (vectors Part B)

Identity projector (Part A): origin (0,0,−1), axis
(0,0,−1), right (1,0,0), up (0,1,0), tanHalfFov 1,
aspect 0.5, near 2, range 9, focus 2, ambiance 0.25,
projLod 8 (width 256), colour (1,1,1), falloff 0.375,
size 15, centre (0,0,0). Base colour (0.8, 0.4, 0.2),
both samples (0.5, 0.25, 0.125, 1.0) decoded.

Fragment (0,0,−5), the beam axis: centre distance 5,
`distN` = 1/3, `(1/3 + 3/8)/(11/8)` = 17/33,
`atten` = 16/33, `distAtten` = (16/33)² × 2 = 512/1089
≈ 0.470156. `l_dist` = 5, `projDiff` = (5−2)/9 = 1/3,
`projLod` = 8/3. `det` = (8/3)/4 = 2/3, `edge` = 1/6,
`dmin` = 0.5, `fade` = clamp(3, 0, 1) = 1. `dlit` =
(0.5, 0.25, 0.125).

- **B1, normal (0,0,1) → Nl = 1:** diffuse = dlit ×
  3.25 × 512/1089 × (base/π) × 1 = (0.194552,
  0.048638, 0.012159). `ambDa` = 0.25 × 2 × 512/1089
  = 256/1089, capped to 1 − Nl = 0 → ambiance (0,0,0).
  Total (0.194552, 0.048638, 0.012159).
- **B2, normal (0,0,−1) → Nl = 0:** diffuse 0.
  `ambDa` = 0.25 × 1.5 × 512/1089 = 192/1089 ≈
  0.176310, capped to 1 → ambiance = 0.176310 ×
  (0.5, 0.25, 0.125) × 3.25 × (base/π) = (0.072957,
  0.018239, 0.004560). Total (0.072957, 0.018239,
  0.004560).
- **B3–B5:** (0,0,−20) is beyond size (20 ≥ 15);
  (0,0,−2.5) is before near (projZ 1.5 < 2); (5,0,−5)
  is outside the cone (tc.u 1.75 > 1) — all add nothing.
- **B6, (0.5,0.25,−5), normal (0,0,1):** L =
  normalize((−0.5,−0.25,4)), Nl = 4/√16.3125 ≈
  0.990375, so BOTH terms contribute; total (0.195199,
  0.048800, 0.012200).
- **B9:** shadow 0.5 halves the diffuse (spotLightF:319)
  and leaves the ambiance untouched (:330).

## §6 Suppression + shadow slots

`MacFilamentLightSync.sync(specs:shadowWinners:suppressedLocalId:backend:)`
— the new parameter defaults to nil, so the cycle-19
callers are unchanged. A suppressed spec is skipped
BEFORE `keep.insert`, so it is left out of `keep` and
the stale sweep destroys any entity it had (the
Android `continue`). The adapter's combined per-frame
call,
`filamentLightSpecsShadowWinnersAndProjector`, runs ONE
fader tick (via `filamentLightSpecs`), builds the
candidates, prefetches (residency only), selects the
bound projector, and THEN selects the shadow winners
from the specs minus the bound id — the bound projector
is excluded from the spot shadow slots because no shadow
map exists for a suppressed entity, and the next spots
still win shadows. The world view hands the tuple to
`sync(..., suppressedLocalId: projector?.localId)` and
to `MacLitProjectorMaterials.reproject(projector:texture:)`
in the same frame — the suppression and the bind are the
two halves of one frame, and calling the combined method
is what keeps them in step. Do NOT call
`filamentLightSpecsAndShadowWinners` +
`spotProjectorCandidates` separately in one frame: each
call runs one fader tick, and two calls would advance
every fade by 2× the frame interval.

## §7 Cache width memory (closes the cycle-29 open flag)

`GpuTextureCache` remembers each held texture's decoded
width at admit time (`widthsById`, `admit(id:bytes:width:)` —
the width parameter defaults to nil so existing callers
are unchanged). `projectionTextureWidth(for:)` is the
half the world view's `MacProjectionTextureSource`
implementation reads (from the main actor, which owns
the cache): a nil means still downloading / decoding /
failed — the caller retries on the next sync and never
binds a projector on a guessed width. A re-admit without
a width DROPS any previously remembered width (fail
closed — a stale width must never be served). Every
removal path drops the width with the texture (`remove`,
the private `evict`, `reset`). FIRST XCODE BUILD pin:
the world view's upload path must pass the real decoded
width into `admit` — the Filament `Texture` itself
carries no decoded-pixel width once uploaded, so the
width must come from the decode, before the pixels are
released. Until the upload path supplies it, the source
answers nil and no projector binds.

## §8 Decisions

- **D-PM-1:** The Swift term takes DECODED samples; the
  sRGB→linear decode is a `.mat`-text pin (§3), not a
  Swift one — the world view's material decodes in-shader
  like every other PBR texture.
- **D-PM-2:** No `.mat` files in this repo this cycle. The
  shell has no Filament engine and no world view; copying
  the full `prim_lit.mat` / `prim_lit_mask.mat` would
  claim the whole lit-PBR parity (KHR transforms, sRGB,
  ORM channels) that macOS has not mirrored. The term
  lands as the Swift model + the pinned GLSL in §3; the
  `.mat` sources land with the world-view chunk.
- **D-PM-3:** Suppression is a defaulted parameter on the
  existing sync (`suppressedLocalId: Int64? = nil`), not
  a new sync — existing callers compile unchanged.
- **D-PM-4:** One combined per-frame adapter call (one
  fader tick; winners from specs-minus-bound). The old
  two-call shape is kept for inspection but must not be
  used on the live path.
- **D-PM-5:** Width memory fails closed — unknown width
  means no projector, and a re-admit without a width
  drops the old one.
- **D-PM-6:** The term returns `.zero` outside the
  influence (the shader never assigns
  `postLightingColor` there) instead of an optional —
  the caller adds the result unconditionally.
- **D-PM-7:** Binding is per-SESSION, not per-window
  (the same single-set shape as the light sync).
- **D-PM-8:** `uProjShadow` is always 1.0 — no shadow map
  exists for the bound projector yet; the diffuse
  multiplies by it, the ambiance does not.

## §9 Test vectors

`hidden_files/test-vectors/cycle31-macos-projector-material-vectors.py`
(Apple goal dir): **T1–T6** — Part A, the 6
`ProjectorSelectTest` cases transliterated (first
resident wins, non-resident skipped, point/textureless
skipped, no resident → nil, empty → nil, identity
frustum goldens). **T7–T12** — Part B goldens B1–B6
(§5). **T13** — focus-ramp lod 8/3. **T14** — edge fade
1 on-axis. **T15** — shadow scales the diffuse only.
**T16** — decode is a `.mat`-text pin, not Swift.
**T17** — params builder (18 uniforms, nil rules,
shadow 1.0, colour × alpha, unbind). **T18** —
suppression (sync skip + stale sweep + adapter
filter + frame model). **T19** — combined per-frame
call (one fader tick, returns projector + texture).
**T20** — cache width lifecycle (admit / re-admit /
remove / evict model). Plus **Part F** — local OpenSim
liveness. Balance + pbxproj:
`hidden_files/test-vectors/cycle31-macos-check.py`
(53 Swift files, 128 unique pbxproj ids, 106 Sources
entries == files on disk).

## §10 Open items (not faked)

- **O-PM-1:** Texture V orientation unconfirmed on
  screen (same caveat as the moon texture, s214).
- **O-PM-2:** `.mat` sources + matc + first Xcode build
  (backend `setParameter` spellings, the `.mat`
  parameter block against §3, the upload path passing
  the decoded width into `admit`).
- **O-PM-3:** Live projector leg vs local OpenSim
  (Joe-gated) — a textured spot in-world, the bound
  projector's term on a lit face, no double-count.
- **O-PM-4:** The viewer's pbrPunctual specular lobe has
  no forward analogue here yet.
- **O-PM-5:** Multi-window multi-camera projector
  selection (one driving camera per frame for now).
- **O-PM-6:** The base E-3 port (0x20/0x40 decode +
  `SimObject.light` / `lightImage` + `worldTransform`)
  is still the precondition for any live light leg —
  the adapter still takes plain-Swift snapshots.
- **G-PM-1:** The Android `reproject` iterates
  `litInstances + litMaskedInstances`; the macOS
  backend protocol covers both in one call — the
  world view must apply to BOTH material sets, not
  just the opaque one.

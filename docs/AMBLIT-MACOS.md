# Analytic amblit term (E-6 remainder) on macOS (design §6)

Mirror target: **E-6 REMAINDER — the analytic `amblit` term for
lit materials: pure resolver + Filament-expression decision** —
the renderer-ready chunk for macOS. The behaviour landed in
Android (Kaleaon/Linkpoint-Android remote `36412dcf`, local
`2fd1b7d`, session 260 COMPLETE; capture note in the Android
goal's `hidden_files/amblit-term-s260.md`). This doc records
what the macOS shell wires against, what it owns, and what is
still the next chunk — in macOS parameters, as a translation
of the shared behaviour, never a copy of another platform's
shell.

## The decision this cycle lands (read first)

The s259 "SH ambient design decision" framing was the WRONG
question, and session 260 settled the real one — the Filament
expression for the viewer's analytic `amblit` term:

- **The viewer MIXES amblit and probe irradiance, it does not
  add them** (spec-capture browser-task:b4e4cbd9, 00:02–00:18
  CST Dec 2; pinned cf58687). `softenLightF.glsl:174` seeds
  `irradiance = amblit_linear`, then `sampleReflectionProbes`
  (`class3/deferred/reflectionProbeF.glsl:774-779`, via
  `doProbeSample` :735-747 → `sampleProbeAmbient` :634 →
  `tapIrradianceMap` :569/:571) replaces it with
  `mix(amblit, probe * s, min(s, 1.0))` where `s = refParams[i].x`,
  the probe's irradiance scale — so diffuse IBL =
  `(1-s)·amblit + s²·probe` (s = 0 → pure amblit, s = 1 → pure
  probe). `adjustIrradiance` (`softenLightF.glsl:109-117`) is a
  no-op without HAS_SSAO. The legacy branch (`:214/:219/:221/:224`)
  uses the same mix via `sampleReflectionProbesLegacy`
  (`:842-864`).
- **`amblit` itself** (`calcAtmosphericVars` /
  `calcAtmosphericVarsLinear`,
  `class1/windlight/atmosphericsFuncs.glsl:110-125` / `:147-165`):
  `tmpAmbient = amb_color + (1 - amb_color) * cloud_shadow * 0.5`,
  `amblit = pow(tmpAmbient, 0.9) * 0.57`; the non-classic branch
  (`:154-159`) decodes it sRGB→linear and desaturates to
  greyscale luminance (`dot(amblit, (0.2126, 0.7152, 0.0722))`);
  `:164 amblit *= sky_ambient_scale`. It is PER-FRAGMENT:
  `ambientLighting(norm, light_dir)` (`:137-144`) scales it by
  the surface normal in `calcAtmosphericVarsLinear` `:152`.
- **Probe scale default** (trunk's raw read of
  `llsettingssky.cpp`): `reflection_probe_ambiance` (`:253`);
  `DEFAULT_AUTO_ADJUST_PROBE_AMBIANCE = 1.f` (`:259-261`);
  `getReflectionProbeAmbiance(auto_adjust)` (`:3394-3409`)
  returns 1.0 when auto-adjusting, else the asset value — so
  s = 1.0 for legacy/auto-adjust skies (the default, including
  the built-in default sky) and the asset value for EEP skies
  that carry the key. At s = 1 the viewer diffuse IBL is pure
  probe and amblit contributes nothing.
- **DECISION (Filament expression, session 260):** diffuse IBL =
  `(1-s)·amblit + s²·probe`, expressed as (a) the IndirectLight
  intensity carries the s² probe weight — the trunk's existing
  single-intensity structure (the specular follows the diffuse
  scale, as today; the viewer's separate `refParams.y` radiance
  scale is a recorded deviation, not implemented) — and (b) the
  amblit term enters `prim_lit.mat` (+ masked sibling) as a
  `postLightingColor` additive:
  `amblitFrag · (1-s) · baseColor/π`, where
  `amblitFrag = uAmblitGrey × ambientLightingFactor(material.normal,
  uAmblitLightDir)`, computed in-shader from per-frame uniforms.
  NOT emissive: emissive is the face's own emission and feeds
  the bloom-threshold path (s258 `uGlow`) — amblit is dim
  irradiance, not emission, and must never trip bloom. NOT
  `ambientOcclusion`: it already carries the ORM occlusion and
  would scale the specular IBL too; the s² weight belongs on
  the global IndirectLight intensity.
- **Consequence:** `DynamicSH.iblIntensity(ambient)` — the
  Lumiya luminance×4 rule — is SUPERSEDED by the probe-scale
  rule; `Sky` gains `reflectionProbeAmbiance` (absent key → 1.0
  auto-adjust). Wiring detail: `postLightingColor` is
  write-once in the current projector code (plain `=` inside
  the `uUseProjector` block) — the amblit term must ACCUMULATE
  into the same slot, not overwrite it.
- **Water cite correction (session 260):** the s259
  `waterF.glsl:387/:526` cites are WRONG — `waterF.glsl` is
  347 lines at cf58687. The actual amblit usage is `:213-217`
  `calcAtmosphericVarsLinear` with the wave normal, `:293`
  `irradiance = 0`, `:299` `sampleReflectionProbesWater`
  (`reflectionProbeF.glsl:781-792`), `:301`
  `sampleReflectionProbes` — and the filled irradiance is never
  consumed in `main` (the colour uses radiance).

## Android surface wired against (read-only; trunk read at local `2fd1b7d`)

The trunk mapping for this chunk is pure core `Amblit.kt` +
`AmblitTest`. The material wiring is Android session 262,
in flight in the trunk's local tree only — NOT on remote main
and NOT this cycle's target (see §Follow-up).

| Trunk surface | File:line (local `2fd1b7d`) | What it pins |
|---|---|---|
| `Amblit` object | `core/.../env/Amblit.kt:86` | The pure resolver namespace |
| `AMBLIT_EXPONENT` 0.9 | `Amblit.kt:89` | `pow(tmpAmbient, 0.9)` |
| `AMBLIT_SCALE` 0.57 | `Amblit.kt:92` | `* 0.57` |
| `SKY_AMBIENT_SCALE` 1.5 | `Amblit.kt:95` | `RenderSkyAmbientScale` default |
| `SKY_SUNLIGHT_SCALE` 1.5 | `Amblit.kt:99` | Record only — scales `sunlit`, not `amblit` |
| `PROBE_AMBIANCE_AUTO_ADJUST` 1.0 | `Amblit.kt:102` | `DEFAULT_AUTO_ADJUST_PROBE_AMBIANCE` |
| `LUMINANCE_WEIGHTS` (0.2126, 0.7152, 0.0722) | `Amblit.kt:105` | Greyscale luminance weights |
| `tmpAmbient` | `Amblit.kt:113` | `amb + (1-amb)*cs*0.5`, per channel |
| `amblitRaw` | `Amblit.kt:121` | `pow(tmp, 0.9)*0.57`, per channel |
| `ambientLightingFactor` | `Amblit.kt:131` | `1 - (min(\|dot\|,1)*0.5)²`, in [0.75, 1.0] |
| `amblitGreyPerFrame` | `Amblit.kt:146` | Non-classic grey: decode → luminance → ×1.5 |
| `amblitClassicPerFrame` | `Amblit.kt:164` | Classic RGB: raw ×1.5, no decode/grey |
| `ProbeMixWeights` | `Amblit.kt:174` | `(amblitWeight, probeWeight)` pair |
| `probeMixWeights` | `Amblit.kt:183` | `wMix = clamp(s,0,1)`; `(1-wMix, wMix*s)` |
| `mixAmblitProbe` | `Amblit.kt:192` | `(1-s)·amblit + s²·probe` per channel |
| `probeScaleForAsset` | `Amblit.kt:202` | Absent key → 1.0; present → asset value |
| `AmblitBind` | `Amblit.kt:224` | `(grey, amblitWeight, probeWeight)` |
| `resolveBind` | `Amblit.kt:226` | One resolver for grey + both weights |
| `DynamicSH.srgbToLinear` | `core/.../env/DynamicSH.kt:104` | `c/12.92` ≤ 0.04045, else `((c+0.055)/1.055)^2.4` |
| `AmblitTest` (16 tests) | `core/src/test/.../AmblitTest.kt:22-153` | Hand-computed vectors (see §Test vectors) |
| Design §6 E-6 remainder | `NEW-VERSION-DESIGN.md:499` | The decision text, incl. the Filament expression |

**Count discrepancy, recorded honestly:** the session-260
capture note says "AmblitTest 13/13", but the file at
`2fd1b7d` carries **16** `@Test` functions (lines 22, 29, 34,
39, 44, 51, 60, 65, 69, 73, 79, 95, 115, 121, 130, 147).
The vectors script counts 16 and recomputes every pinned
value in the file; the "13" is the capture note's count, not
the file's. No value in the file disagrees with the
recomputation.

## What cycle 59 landed (macOS shell) — the material wiring

Mirror cycle 59 (Dec 2, 2026): the trunk's session-262 wiring
(Kaleaon/Linkpoint-Android remote `f2016b31`, local `4e0e4e8`;
capture note in the Android goal's
`hidden_files/amblit-wiring-s262.md`). The resolver landed in
cycle 57; this cycle lands the wiring piece — `resolveBind` +
`uAmblit` uniforms + bind + `iblIntensity` consequence +
probe-scale-aware fingerprint. Trunk surface wired against
(read at local `4e0e4e8` via `git show`): `Materials.reamblit`
(`app/.../world/Materials.kt:438`),
`DynamicSH.iblIntensity` (`core/.../env/DynamicSH.kt:268`),
`DynamicSH.fingerprint` (`DynamicSH.kt`, SH quantum 0.002,
intensity quantum 0.01), `IndirectLightManager.update`
(probeScale, `IndirectLightManager.kt:66`),
`ReflectionsManager.update` (probe-scale fingerprint,
`ReflectionsManager.kt:73`), `WorldRenderer.syncEnvironment`
(`reamblit` after `relight`, `WorldRenderer.kt:887`),
`prim_lit.mat` + `prim_lit_mask.mat` (three uniforms +
accumulation block), `AmblitMaterialTest` (5 tests),
`DynamicSHTest.iblIntensityCarriesTheProbeWeight`,
`AmblitTest` resolveBind ×3, `Sky.reflectionProbeAmbiance`
(`Environment.kt:57`).

- `Linkpoint/AmblitMaterial.swift` (new) — the Swift mirror of
  the whole wiring surface:
  - `MacAmblitMaterialParams` (grey / lightDirection / weight)
    + `macAmblitMaterialParams(apply:)` — the one conversion
    from the adapter's `MacAmblitApply`, so the call site cannot
    bind a grey to a different weight. `probeWeight` is NOT a
    material uniform: it rides the IndirectLight intensity.
  - `macAmblitFactor` / `macAmblitTerm` — the per-fragment term,
    verbatim shader math: `grey × (1 − (min(|dot|, 1) × 0.5)²) ×
    weight × baseColor/π`, in Float precision (the shader's).
  - `MacAmblitMaterialBackend` protocol +
    `MacLitAmblitMaterials` — the `Materials.reamblit` half:
    one call pushes the three uniforms into every lit +
    lit-masked instance; `currentParams` / `isBound` / `reset()`
    mirror the projector binding holder. Per-SESSION, not
    per-window; the world view drives `reamblit` on the ~1/s
    environment cadence from the adapter's `syncAmblit` result,
    right after the relight step, unconditional on the
    dynamic-sky IBL flag. Instances created after a bind start
    with the material defaults (grey 0, weight 0 — the additive
    vanishes) until the next sync.
  - `macIblIntensity(ambient:probeScale:)` — the
    `DynamicSH.iblIntensity(ambient, probeScale)` mirror:
    Lumiya luminance×4 base (clamped [0.05, 4.0]) times the
    probe weight, clamped [0, 4.0]. The old 0.05 floor on the
    RESULT is gone: at s = 0 the intensity is 0.0.
  - `macIblFingerprint(sh:intensity:)` — the
    `DynamicSH.fingerprint` mirror (SH quantum 0.002, intensity
    quantum 0.01, absolute — the trunk's deliberate deviation
    from Lumiya's relative step). Wrapping arithmetic (`&*` /
    `&+`): the trunk's Kotlin `Long` wraps on overflow; Swift
    traps by default. `macIblQuantize` spells out Kotlin
    `Math.round` (half-up, `floor(x + 0.5)`) — Swift
    `.rounded()` is half-away-from-zero and differs at exactly
    .5 on negative values.
- `Linkpoint/AmblitSessionAdapter.swift` — the FIRST XCODE
  BUILD banner updated: the wiring is no longer "next chunk"
  (the cycle-57 banner said so); the three uniform spellings,
  the `postLightingColor` accumulation order, and the
  IndirectLight intensity application now point at
  `AmblitMaterial.swift`. The `Sky.reflectionProbeAmbiance`
  pin stays a base follow-up (follow-up 2 below).
- `Linkpoint.xcodeproj/project.pbxproj` — `AmblitMaterial.swift`
  in the group and the Sources phase (ids `B3`/`B4`, the next
  pair after Amblit `AF`/`B0`, adapter `B1`/`B2`).
- `docs/AMBLIT-MACOS.md` — this section + the wiring spec (§Wiring
  below) + vectors 21–31.
- `docs/E6-SH-AMBIENT-MACOS.md` — the remainder now records the
  wiring as LANDED (this cycle); remainder items 1–3 closed.
- `docs/MIRROR-CYCLE-59.md` — the cycle record.
- `README.md` — the cycle-59 entry.

## Wiring (§Wiring) — the pinned material source

The macOS repo carries NO `.mat` files (same as the glow chunk:
the `.mat` sources land with the world-view chunk, which owns
the Filament material build). The pinned material source is the
trunk's `prim_lit.mat` / `prim_lit_mask.mat` at committed
`4e0e4e8` (the macOS renderer uses the same compiled `.filamat`
set as Android) — the parameter block and the accumulation
block below are verbatim from that commit, and the cycle-59
vectors script pins them line for line (the trunk's
`AmblitMaterialTest` 5/5 transliterated).

Parameter block (both lit materials; the masked sibling's block
ends at its `uEyePos` line, the lit one's at `uProjMap`):

```
        { type : float,  name : uAmblitGrey },
        { type : float3, name : uAmblitLightDir },
        { type : float,  name : uAmblitWeight }
```

Accumulation block (after the projector block's plain `=`):

```
        float amblitDot = min(abs(dot(material.normal, materialParams.uAmblitLightDir)), 1.0) * 0.5;
        float amblitFactor = 1.0 - amblitDot * amblitDot;
        vec3 amblitTerm = materialParams.uAmblitGrey * amblitFactor * materialParams.uAmblitWeight
            * (material.baseColor.rgb / 3.14159265);
        material.postLightingColor += vec4(amblitTerm, 0.0);
```

Rules the block pins (the trunk's `AmblitMaterialTest`):

- Both lit materials declare all three uniforms; NO
  `uAmblitProbeScale` exists anywhere (the mix weight is
  precomputed on the CPU — the shader stays dumb).
- The accumulation comes AFTER the projector assignment
  (`material.postLightingColor = vec4(projDiffuse + projAmb,
  1.0);`) and `postLightingColor` is assigned exactly once
  (the projector) — nothing overwrites the slot.
- The normal factor is the viewer's `ambientLighting`
  (min(|dot|, 1) × 0.5, squared, 1 − that) on the (already
  normal-mapped) `material.normal`; the term is grey × factor
  × weight × baseColor/π.
- The block touches neither `material.emissive` (never trips
  bloom) nor `material.ambientOcclusion` (already carries the
  ORM occlusion) — it only touches `postLightingColor`.
- The unlit materials (`prim.mat`, `prim_blend.mat`) carry no
  `uAmblit` at all — fullbright faces stay untouched.

Fog-hook ordering (s246 open flag, CARRIED, not closed): in
the trunk's `prim_lit_mask.mat` the amblit accumulation (:305)
sits BEFORE the water-fog hook (:308), in the same slot as the
projector term — so the amblit term rides the same ordering
question as the projector term and adds no new one. The first
Xcode build must confirm the fog hook reads
`postLightingColor` after both.

## What this cycle landed (macOS shell)

- `Linkpoint/Amblit.swift` (new) — the Swift mirror of the
  whole `Amblit.kt` resolver, function for function:
  `tmpAmbient` / `amblitRaw` / `ambientLightingFactor` /
  `amblitGreyPerFrame` / `amblitClassicPerFrame` /
  `probeMixWeights` / `mixAmblitProbe` / `probeScaleForAsset`
  / `resolveBind` (+ `AmblitBind` / `ProbeMixWeights`), with
  the six constants verbatim. Double precision throughout,
  matching the trunk (`Double`/`DoubleArray`) — the test
  vectors are pinned to 1e-12 and a Float resolver could not
  hold them; the Filament-facing values leave as Float only
  at the adapter boundary. The sRGB→linear decode reuses
  `macSrgbToLinear` (`WaterFog.swift`, the
  `DynamicSH.srgbToLinear` EOTF) — one decode in the module,
  not a second copy. Classic RGB path kept for the record /
  mirror shells, as in the trunk.
- `Linkpoint/AmblitSessionAdapter.swift` (new) — the
  per-session adapter over the live environment:
  `syncAmblit(environment:cloudShadow:probeScaleAssetValue:)`
  resolves the probe scale (`probeScaleForAsset`), the bind
  (`environment.amblitBind`), and returns a `MacAmblitApply`
  (grey / amblitWeight / probeWeight as Float +
  `lightDirection` as `SIMD3<Float>`) ONLY when it differs
  from the last applied bind — nil means "nothing to apply
  this cadence" (~1/s environment cadence, the trunk's
  `WorldRenderer.syncEnvironment` / `Materials.reamblit`
  shape, unconditional on the dynamic-sky IBL flag).
  `indirectLightProbeWeight` exposes the s² weight for the
  IndirectLight intensity alongside the bind; `reset()`
  clears the applied state on logout / teardown. FIRST XCODE
  BUILD banner pins the framework spellings the world view
  must confirm (`Sky.reflectionProbeAmbiance`,
  `uAmblitGrey`/`uAmblitLightDir`/`uAmblitWeight`,
  IndirectLight intensity application, `postLightingColor`
  `+=` accumulation order, noon brightness re-check).
- `Linkpoint/EnvironmentLight.swift` — the integration:
  `amblitBind(cloudShadow:probeScale:)` resolves the bind
  from this state, with `sceneAmbient` as the ambient input
  (the trunk's `EnvSample.ambientColor`: raw sky ambient by
  day, moon ambient by night — the cloud-shadow raise is
  re-applied inside the resolver, so the raised `sunAmbient`
  must NOT be passed here; it is the water ambient, not the
  amblit input). FIRST XCODE BUILD banner gains the amblit
  adapter pin.
- `docs/E6-SH-AMBIENT-MACOS.md` — the remainder section now
  records the resolver as LANDED (this cycle) with the
  material wiring still owed; the stale `uAmblitProbeScale`
  uniform name in its remainder item 2 is corrected to
  `uAmblitWeight` (the settled name per `Amblit.kt`'s
  `resolveBind` KDoc — the probe scale never rides as a
  uniform; the CPU resolver owns the mix).
- `Linkpoint.xcodeproj/project.pbxproj` — the two new Swift
  files in the group and the Sources phase (ids `AF`/`B0`,
  `B1`/`B2`, the next pairs after GameControl `AD`/`AE`).
- `docs/AMBLIT-MACOS.md` — this parity spec.
- `README.md` — the cycle-57 entry.
- `docs/MIRROR-CYCLE-57.md` — the cycle record (second
  commit).

## macOS parameters honoured (translation, not a copy of iOS)

- **Filament on Metal, one IndirectLight.** The macOS world
  view multiplies its base IndirectLight intensity by the
  `probeWeight` (s²) from the same `MacAmblitApply` each sync
  and rebuilds the reflections fingerprint on the same sync —
  the same single-resolver shape as the trunk's
  `resolveBind`, expressed against the macOS Filament scene
  when it lands. The intensity is the probe-scale rule, NOT
  the old Lumiya luminance×4 rule (`DynamicSH.iblIntensity`
  is SUPERSEDED — the noon SH coefficients themselves are
  untouched, but the noon brightness calibration must be
  re-checked on device, not assumed).
- **Per-session, not per-window.** One scene's amblit state is
  shared by every world-view window of that session; each
  window's renderer applies it to its *own* IndirectLight and
  its own lit materials. No per-window amblit state, no
  per-window sky.
- **Menu bar, no settings surface for amblit.** There is no
  user setting here — the amblit follows the region's EEP sky,
  its cloud shadow, and its `reflection_probe_ambiance` key.
  No new Settings pane.
- **Mouse + keyboard, no touch.** Nothing in amblit takes
  input; recorded so a future chunk does not import a touch
  affordance for it.
- **Z-up world.** Unchanged from E-1 (`sunUp` is `z >= 0`);
  the light direction rides as-is into `uAmblitLightDir`.

## What must NOT be copied (pinned non-gaps)

- **Do NOT express the amblit term as emissive.** Emissive is
  the face's own emission and feeds the bloom-threshold path
  (s258 `uGlow`) — amblit is dim irradiance, not emission,
  and must never trip bloom. The additive goes in
  `postLightingColor`, after the BRDF.
- **Do NOT express it as `ambientOcclusion`.** It already
  carries the ORM occlusion and would scale the specular IBL
  too; the s² weight belongs on the global IndirectLight
  intensity.
- **Do NOT pass the raised `sunAmbient` as the amblit input.**
  `amblitBind` takes `sceneAmbient` (raw by day, moon by
  night); the cloud-shadow raise is re-applied inside the
  resolver. Passing `sunAmbient` would double-raise the
  ambient under cloud shadow.
- **Do NOT send the raw probe scale to the shader.** The
  uniforms are `uAmblitGrey` / `uAmblitLightDir` /
  `uAmblitWeight` (the precomputed 1 − s); there is no
  `uAmblitProbeScale` uniform. The CPU resolver owns the mix.
- **Do NOT overwrite `postLightingColor`.** The amblit term
  ACCUMULATES (`+=`) after the projector block's plain `=`;
  `postLightingColor` is still assigned exactly once (the
  projector). Overwriting it would drop the projector term.
- **Do NOT re-derive the probe scale or the grey in Swift
  from the sun ambient.** Shared behaviour travels via
  linkpoint-base; the shell reads `Sky.reflectionProbeAmbiance`
  and `Sky.cloudShadow` from the framework (via the session
  cycle) once the base lands them.
- **Do NOT add an ambient term to the SH colours.** Unchanged
  from cycle 54: the viewer has no SH irradiance builder;
  `irradianceGenF` has no ambient/cloud term.

## Test vectors (the vectors script recomputes every one)

From Android `AmblitTest` (`2fd1b7d`), all 16 tests, plus the
adapter vectors. Grey values use the trunk's
`srgb_to_linear` EOTF; tolerances 1e-12 unless noted.

1. **`tmpAmbient`, half cloud shadow:** ambient 0.25, cs 0.5
   → 0.4375 per channel (the same 0.4375 the s259 `EnvTest`
   pins for `sunAmbient` — the C++ raise and the shader
   `tmpAmbient` share the formula).
2. **`tmpAmbient`, no cloud shadow:** (0.1, 0.5, 0.9), cs 0 →
   unchanged.
3. **`tmpAmbient`, full cloud shadow:** 0.25, cs 1.0 → 0.625.
4. **`tmpAmbient` is per-channel:** (0.1, 0.5, 0.9), cs 0.5 →
   (0.325, 0.625, 0.925).
5. **`amblitRaw` pins:** `amblitRaw(0.4375)` =
   0.2708663822776884; `amblitRaw(0.25)` =
   0.16368951558707745.
6. **`ambientLightingFactor` pins:** perpendicular → 1.0;
   parallel / anti-parallel → 0.75; |dot| 0.5 → 0.9375
   (`1 - 0.25²`).
7. **`amblitGreyPerFrame`, no cloud:** ambient 0.25, cs 0 →
   0.034345707433052874.
8. **`amblitGreyPerFrame`, half cloud:** ambient 0.25, cs 0.5
   → 0.08944999032424292.
9. **`amblitGreyPerFrame`, full cloud:** ambient 0.25, cs 1.0
   → 0.1724679879013701.
10. **Classic keeps RGB:** `amblitClassicPerFrame(0.25, 0.5)`
    → 0.4062995734165326 per channel (raw × 1.5, no decode,
    no greyscale).
11. **`probeMixWeights` pins:** s = 1 → (0, 1); s = 0 → (1, 0);
    s = 0.5 → (0.5, 0.25) — the s² probe weight; s = 1.5 →
    (0, 1.5) — amblit already 0, the probe keeps its raw
    scale; s = −0.5 → (1, 0) — clamps to pure amblit.
12. **`mixAmblitProbe` pins:** amblit (0.1, 0.2, 0.3), probe
    (0.4, 0.5, 0.6), s = 0.5 → (0.15, 0.225, 0.30); s = 1 →
    pure probe; s = 0 → pure amblit.
13. **`probeScaleForAsset` pins:** nil → 1.0 (legacy /
    auto-adjust); 0.75 → 0.75.
14. **`resolveBind`, default sky is pure probe:** ambient 0.25,
    cs 0.2699, s = 1.0 → grey 0.06071076308473411,
    amblitWeight 0, probeWeight 1. The additive vanishes and
    the probe carries the diffuse.
15. **`resolveBind` weights follow the mix:** s = 0 → (1, 0);
    s = 0.5 → (0.5, 0.25); s = 2 → (0, 2.0); s = −0.5 →
    (1, 0).
16. **`resolveBind` grey is the per-frame grey:** for ambient
    (0.1, 0.5, 0.9), cs 0.5, s = 0.5, `bind.grey` equals
    `amblitGreyPerFrame` for the same ambient + cloud shadow.
17. **Adapter gating:** the first `syncAmblit` returns a bind;
    a second call with unchanged inputs returns nil; a
    changed cloud shadow / probe scale / environment returns a
    new bind; `reset()` makes the next call return a bind
    again. `indirectLightProbeWeight` is nil before the first
    sync and equals `probeWeight` after it.
18. **Adapter Float boundary:** the apply's grey / weights are
    the Double bind values cast to Float (round-trip within
    Float epsilon of the Double values); the light direction
    is the environment's `lightDirection` converted to
    `SIMD3<Float>` unchanged.
19. **`amblitBind` uses `sceneAmbient`, not `sunAmbient`:**
    under cloud shadow (cs 0.5, raw 0.25) the bind grey is the
    vector-8 value 0.08944999032424292 — the value for the RAW
    ambient — not the value a raised 0.4375 input would give.
20. **No material wiring in this chunk:** no `.mat` file is
    touched, no `uAmblit` uniform is bound in Swift, no
    `setParameter` call for an amblit uniform exists in the
    tree. The wiring is the follow-up (§Follow-up). — SUPERSEDED
    by cycle 59: the wiring landed (vectors 21–31 below); this
    vector is kept as the cycle-57 record, not the current state.

## Test vectors, cycle 59 — the material wiring

From Android `4e0e4e8` (`AmblitMaterialTest` 5/5,
`DynamicSHTest.iblIntensityCarriesTheProbeWeight`,
`AmblitTest` resolveBind ×3 — the last three re-confirmed here,
per the cycle-59 brief). Tolerances 1e-3 for the Float
intensity pins (the trunk's own tolerance), 1e-12 for the
Double resolveBind goldens, exact for the shader-source pins.

21. **Both lit materials declare the three uniforms** (trunk
    `prim_lit.mat` + `prim_lit_mask.mat` at `4e0e4e8`):
    `{ type : float,  name : uAmblitGrey }`,
    `{ type : float3, name : uAmblitLightDir }`,
    `{ type : float,  name : uAmblitWeight }` — and NO
    `uAmblitProbeScale` in either file. The macOS mirror is
    `MacAmblitMaterialParams` (grey / lightDirection / weight)
    + the doc §Wiring parameter block, verbatim.
22. **The term accumulates after the projector assignment:**
    `material.postLightingColor = vec4(projDiffuse + projAmb,
    1.0);` comes first, `material.postLightingColor +=
    vec4(amblitTerm, 0.0);` after it, in both lit materials —
    and `postLightingColor =` appears exactly once per file
    (the projector). The macOS mirror is `macAmblitTerm`,
    added by the caller into `postLightingColor` (`+=`).
23. **The term uses the viewer normal factor + baseColor/π:**
    `float amblitDot = min(abs(dot(material.normal,
    materialParams.uAmblitLightDir)), 1.0) * 0.5;`,
    `float amblitFactor = 1.0 - amblitDot * amblitDot;`,
    `vec3 amblitTerm = materialParams.uAmblitGrey *
    amblitFactor * materialParams.uAmblitWeight` +
    `(material.baseColor.rgb / 3.14159265)`. Numerics (Float):
    normal ⊥ lightDir, grey 0.06071076308473411, weight 1,
    baseColor (0.5, 0.5, 0.5) → term ≈ 0.009663 per channel
    (grey × 1.0 × 1 × 0.5/π); normal ∥ lightDir → factor 0.75,
    term ≈ 0.007247; weight 0 → exactly 0.
24. **The term is neither emissive nor occlusion:** the block
    between `float amblitDot = ` and the `+=` line contains
    neither `material.emissive` nor
    `material.ambientOcclusion`, in either lit material.
25. **Unlit materials carry no amblit term:** `prim.mat` and
    `prim_blend.mat` at `4e0e4e8` contain no `uAmblit`.
26. **`macIblIntensity` pins** (trunk `DynamicSHTest`,
    ambient (0.35, 0.38, 0.45), base 1.514704): s = 1 →
    1.5147; s = 0.5 → 0.3787 (a quarter); s = 0 → 0.0 exactly
    (the old 0.05 floor is GONE); s = 2 → 3.0294; s = 3 → 4.0
    (upper clamp); s = −0.5 → 0.0; night ambient (0.02, 0.02,
    0.05) at s = 0.5 → 0.0222. The base clamp [0.05, 4.0]
    still applies BEFORE the probe weight: ambient (0, 0, 0)
    at s = 1 → 0.05.
27. **Probe-scale-aware fingerprint:** `macIblFingerprint`
    with the same SH at the s = 1 intensity vs the s = 0.5
    intensity differs (a probe-scale move rebuilds); the same
    inputs give the same fingerprint (deterministic); the
    intensity quantum is 0.01 absolute (an intensity move of
    0.005 does NOT move the fingerprint, a move of 0.02
    does). Wrapping arithmetic: the function uses `&*` / `&+`
    (the trunk's Kotlin `Long` wraps; Swift traps by default).
28. **`reamblit` holder:** `MacLitAmblitMaterials.reamblit`
    stores the converted params (`grey` / `lightDirection` /
    `weight` from the apply — `probeWeight` is NOT a material
    param) and calls the backend once with them; `isBound` is
    false before the first call and true after; `reset()`
    clears without touching the backend. A second `reamblit`
    with an unchanged apply is the caller's choice to make —
    the gating lives in the adapter's `syncAmblit` (nil when
    unchanged), not here.
29. **Negative-zero probeWeight is a non-issue in Swift:**
    the trunk's trap (Kotlin data-class `==` / `Double.equals`
    treats −0.0 ≠ 0.0) does not transfer — Swift `Float ==`
    treats −0.0 == 0.0, so the adapter's `apply != appliedBind`
    gating can never diverge on a −0.0 probe weight. Recorded
    so a future port does not re-introduce the Kotlin trap.
30. **The 3 resolveBind vectors re-confirmed** (cycle-57
    vectors 14–16, recomputed here against the trunk's
    `4e0e4e8` tests): default sky (0.25, cs 0.2699, s = 1.0)
    → grey 0.06071076308473411, weights 0/1; s = 0 → (1, 0),
    s = 0.5 → (0.5, 0.25), s = 2 → (0, 2.0), s = −0.5 → (1,
    0); grey equals `amblitGreyPerFrame` for ambient (0.1,
    0.5, 0.9), cs 0.5, s = 0.5. `MacAmblit.resolveBind` is
    unchanged since cycle 57 (no diff in `Amblit.swift`).
31. **Adapter banner is no longer stale:** the
    `AmblitSessionAdapter.swift` FIRST XCODE BUILD banner no
    longer says the material wiring is the "next chunk" — it
    points at `AmblitMaterial.swift` (cycle 59). The
    `Sky.reflectionProbeAmbiance` pin stays a base follow-up
    (the base has no such field yet — probeScale defaults 1.0
    until then; recorded as a base follow-up, not faked).

`MacAmblit.resolveBind` implements exactly the trunk's
`resolveBind` over the caller's values; vectors 1–16 are
checkable against it without a renderer or a framework
(ambients + cloud shadow + probe scale in, bind out).
Vectors 17–20 are adapter / tree-shape checks the vectors
script runs.

## Verification performed

- **Swift review (no Swift toolchain on this VM):** the proper
  mode-stack scanner (strings / interpolation / comments +
  `#if`/`#endif`) over every Swift file in the tree — balance
  clean; `Amblit.swift` re-checked against the trunk
  `2fd1b7d` `Amblit.kt` function by function (all nine
  functions + both structs + six constants); every pinned
  value in `AmblitTest.kt` recomputed independently in Python
  (the vectors script's T2) and matched to 1e-12.
- **Cycle 59 wiring verification:** `AmblitMaterial.swift`
  checked against the trunk `4e0e4e8` wiring surface function
  by function (`Materials.reamblit`, `DynamicSH.iblIntensity`,
  `DynamicSH.fingerprint`, both `.mat` sources,
  `AmblitMaterialTest` 5/5, the `iblIntensity` probe-scale
  test, the three `resolveBind` tests); every pinned value
  recomputed independently in Python (the cycle-59 vectors
  script's T2) and matched; the 3 resolveBind vectors
  re-confirmed (cycle-57 vectors 14–16, unchanged source).
- **Vectors:** `hidden_files/cycle57-macos-amblit-vectors.py`
  (Apple goal) — run before the push; see the cycle record for
  the count. Cycle 59: `hidden_files/cycle59-macos-amblit-wiring-vectors.py`.
- **Project file:** the two new Swift files added to the group
  and the Sources phase (ids `AF`/`B0`, `B1`/`B2`); pbxproj
  referentially validated (all ids resolve; disk == project).
- **Live grid:** local OpenSim (127.0.0.1:9000) up at cycle
  start (HTTP 404, the expected signature). No new grid call
  exists in this chunk (the amblit state arrives over the
  existing environment sync once `connect` is wired), so no
  live amblit leg was possible or claimed. No live-socket
  MockGrid tests — excluded per the mirror rules.
- **Disk:** 52 GB free at start — BELOW the 55 GB floor; no
  downloads, no clones, no installs, source-only (API + local
  reads).
- **Base untouched:** base-seed read-only throughout (U-67 +
  U-52 AO overhaul in flight there, Session 2 flag blocks
  base-seed ops). No WORK-QUEUE claim. The iOS tree was not
  touched (the session-407 flag is an iOS-tree matter; this
  leg lands normally in the macOS repo).

## Follow-up (the NEXT chunk, not this one)

Recorded here so the next cycle — or the mirror coordinator —
can pick it up without re-deriving it. None of it is faked as
done:

1. **Material wiring — LANDED in mirror cycle 59.** The trunk's
   session-262 work (`uAmblitGrey` / `uAmblitLightDir` /
   `uAmblitWeight` in `prim_lit.mat` + masked sibling,
   accumulating into `postLightingColor` (`+=`) after the
   projector block; `EnvironmentRenderer` bind via
   `Materials.reamblit` from `syncEnvironment`;
   `DynamicSH.iblIntensity(ambient, probeScale)` — the Lumiya
   base × `probeMixWeights(probeScale).probeWeight`;
   `Sky.reflectionProbeAmbiance` (parse, lerp, default 1.0))
   is mirrored in `Linkpoint/AmblitMaterial.swift`
   (`MacAmblitMaterialParams` + `macAmblitTerm` +
   `MacLitAmblitMaterials.reamblit` + `macIblIntensity` +
   `macIblFingerprint`; doc §Wiring above carries the verbatim
   GLSL). What still waits on the world-view chunk: the `.mat`
   sources themselves, the Filament `setParameter` calls, the
   IndirectLight intensity application, and the live leg.
2. **Base `Sky.reflectionProbeAmbiance` landing.** Until the
   base framework exports it, the macOS adapter takes the
   asset value as a fed parameter (nil → 1.0 auto-adjust).
3. **Noon brightness calibration re-check on device** after
   the wiring — the `iblIntensity` rule changes; not assumed.
4. **First Xcode build** (the adapter banner pins):
   `Sky.reflectionProbeAmbiance` export spelling, the three
   uniform spellings, the IndirectLight intensity application,
   the `postLightingColor` accumulation order, plus the
   cycle-1/2 items.
5. **No live session yet** — `ViewerSession.connect` is the
   session cycle's work; until it lands, no environment sync
   reaches the shell and the amblit bind stays a shape + spec.

## Pending (honest, not hidden)

- **Apple proof pending — no Xcode on this VM.** Nothing in
  this repo has been compiled. The first Xcode build must
  confirm the items in `AmblitSessionAdapter.swift`'s FIRST
  XCODE BUILD banner plus the cycle-1/2 items.
- **Amblit material wiring** (follow-up item 1) — LANDED in
  mirror cycle 59 (`AmblitMaterial.swift` + doc §Wiring). What
  still waits on the world-view chunk: the `.mat` sources
  themselves, the Filament `setParameter` calls, the
  IndirectLight intensity application, and the live leg. Do
  not wire it from this doc alone — the world view must confirm
  the FIRST XCODE BUILD pins in `AmblitMaterial.swift`.
- **Base E-6 + E-1 landings are still the blocker for the
  renderer chunk** — the macOS renderer cannot consume a
  `lightDiffuse` / raw ambient / probe scale the framework
  does not yet export.

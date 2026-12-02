import Foundation
import simd

/// Analytic ambient light — the viewer's `amblit` term (design §6,
/// E-6 remainder; pinned official viewer cf58687 — spec-capture
/// browser-task:b4e4cbd9, 00:02–00:18 CST Dec 2, + the trunk's own
/// raw read of `llsettingssky.cpp` at the same commit).
///
/// The viewer does NOT feed objects amblit AND probe irradiance
/// additively — it MIXES them. `softenLightF.glsl:174` seeds
/// `irradiance = amblit_linear`, then `sampleReflectionProbes`
/// (`class3/deferred/reflectionProbeF.glsl:774-779`, via
/// `doProbeSample` :735-747 → `sampleProbeAmbient` :634 →
/// `tapIrradianceMap` :569/:571) replaces it with
/// `mix(amblit, probe * s, min(s, 1.0))` where `s = refParams[i].x`,
/// the probe's irradiance scale — so diffuse IBL =
/// `(1-s)·amblit + s²·probe` (s = 0 → pure amblit, s = 1 → pure
/// probe). `adjustIrradiance` (`softenLightF.glsl:109-117`) is a
/// no-op without HAS_SSAO. The legacy branch (`:214/:219/:221/:224`)
/// uses the same mix via `sampleReflectionProbesLegacy`
/// (`:842-864`).
///
/// `amblit` itself (`calcAtmosphericVars` /
/// `calcAtmosphericVarsLinear`,
/// `class1/windlight/atmosphericsFuncs.glsl:110-125` / `:147-165`):
/// `tmpAmbient = amb_color + (1 - amb_color) * cloud_shadow * 0.5`,
/// `amblit = pow(tmpAmbient, 0.9) * 0.57`; the non-classic branch
/// (`:154-159`) then decodes it sRGB→linear and desaturates it to
/// a greyscale luminance
/// (`dot(amblit, (0.2126, 0.7152, 0.0722))`); `:164 amblit *=`
/// `sky_ambient_scale`. It is PER-FRAGMENT:
/// `ambientLighting(norm, light_dir)` (`:137-144`) scales it by
/// the surface normal in `calcAtmosphericVarsLinear` `:152`.
///
/// Probe scale default (trunk's raw read, `llsettingssky.cpp`):
/// the `reflection_probe_ambiance` key
/// (`SETTING_REFLECTION_PROBE_AMBIANCE`, `:253`);
/// `DEFAULT_AUTO_ADJUST_PROBE_AMBIANCE = 1.f` (`:259-261`);
/// `getReflectionProbeAmbiance(auto_adjust)` (`:3394-3409`)
/// returns 1.0 when auto-adjusting, else the asset value — so
/// s = 1.0 for legacy/auto-adjust skies (the default, including
/// the built-in default sky) and the asset value for EEP skies
/// that carry the key. At s = 1 the viewer diffuse IBL is pure
/// probe and amblit contributes nothing.
///
/// This file is the pure resolver (per-frame part + the mix
/// weights + the bind resolver [`resolveBind`]); the per-fragment
/// normal factor lives in the material shader, and the material
/// bind is the world view's `reamblit` equivalent, fed from
/// `MacAmblitSessionAdapter` on the ~1/s environment cadence.
///
/// Precision: Double throughout, matching the trunk
/// (`Amblit.kt`, `Double`/`DoubleArray`) — the test vectors are
/// pinned to 1e-12 and a Float resolver could not hold them. The
/// Filament-facing values leave this file as Float only at the
/// adapter boundary (`MacAmblitApply`), never inside the maths.
///
/// The sRGB→linear decode reuses `macSrgbToLinear`
/// (`WaterFog.swift`, the `DynamicSH.srgbToLinear` EOTF) — one
/// decode in the module, not a second copy here.
enum MacAmblit {
    /// `pow(tmpAmbient, 0.9)` — `atmosphericsFuncs.glsl:125`.
    static let amblitExponent: Double = 0.9
    /// `* 0.57` — `atmosphericsFuncs.glsl:125`.
    static let amblitScale: Double = 0.57
    /// `sky_ambient_scale` — `RenderSkyAmbientScale`, default 1.5
    /// (`llsettingsvo.cpp:806`).
    static let skyAmbientScale: Double = 1.5
    /// `sky_sunlight_scale` — `RenderSkySunlightScale`, default
    /// 1.5 (`llsettingsvo.cpp:804`). Record only: it scales
    /// `sunlit`, not `amblit`.
    static let skySunlightScale: Double = 1.5
    /// `DEFAULT_AUTO_ADJUST_PROBE_AMBIANCE` —
    /// `llsettingssky.cpp:259-261`.
    static let probeAmbianceAutoAdjust: Double = 1.0
    /// Greyscale luminance weights —
    /// `calcAtmosphericVarsLinear` `:156`.
    static let luminanceWeights = SIMD3<Double>(0.2126, 0.7152, 0.0722)

    /// `tmpAmbient = amb_color + (1 - amb_color) * cloud_shadow *
    /// 0.5`, per channel (`atmosphericsFuncs.glsl:113`).
    /// `ambient` is the RAW sky ambient (the bound
    /// `ambient_color` uniform); `cloudShadow` is the sky's
    /// `cloud_shadow` (0..1).
    static func tmpAmbient(
        _ ambient: SIMD3<Double>, cloudShadow: Double
    ) -> SIMD3<Double> {
        ambient + (SIMD3<Double>(repeating: 1.0) - ambient) * cloudShadow * 0.5
    }

    /// `amblit = pow(tmpAmbient, 0.9) * 0.57`, per channel
    /// (`atmosphericsFuncs.glsl:125`) — still in display space;
    /// the non-classic branch decodes it afterwards
    /// ([`amblitGreyPerFrame`]).
    static func amblitRaw(_ tmpAmbient: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3<Double>(
            pow(tmpAmbient.x, amblitExponent) * amblitScale,
            pow(tmpAmbient.y, amblitExponent) * amblitScale,
            pow(tmpAmbient.z, amblitExponent) * amblitScale
        )
    }

    /// `ambientLighting(norm, light_dir)`
    /// (`atmosphericsFuncs.glsl:137-144`): `min(|dot|, 1) * 0.5`,
    /// squared, `1 - that` — a scalar in [0.75, 1.0]: 1.0 when the
    /// normal is perpendicular to the light direction, 0.75 when
    /// parallel or anti-parallel. Applied per fragment in the
    /// material shader; kept here pure so the tests share it.
    static func ambientLightingFactor(
        normal: SIMD3<Double>, lightDir: SIMD3<Double>
    ) -> Double {
        let dot = min(abs(simd_dot(normal, lightDir)), 1.0)
        let a = dot * 0.5
        return 1.0 - a * a
    }

    /// Non-classic per-frame amblit: sRGB→linear decode of
    /// [`amblitRaw`], then greyscale luminance, then `×
    /// sky_ambient_scale` (`calcAtmosphericVarsLinear` `:154-159`
    /// + `:164`). The normal factor is NOT applied here — the
    /// material shader multiplies it per fragment. Returns the
    /// single grey scalar the `uAmblitGrey` uniform carries.
    static func amblitGreyPerFrame(
        ambient: SIMD3<Double>,
        cloudShadow: Double,
        skyAmbientScale: Double = MacAmblit.skyAmbientScale
    ) -> Double {
        let raw = amblitRaw(tmpAmbient(ambient, cloudShadow: cloudShadow))
        let lum = luminanceWeights.x * macSrgbToLinear(raw.x)
            + luminanceWeights.y * macSrgbToLinear(raw.y)
            + luminanceWeights.z * macSrgbToLinear(raw.z)
        return lum * skyAmbientScale
    }

    /// Classic per-frame amblit: the raw RGB value `×
    /// sky_ambient_scale` — no sRGB decode, no greyscale
    /// (`calcAtmosphericVarsLinear` skips `:154-159` in classic
    /// mode; `:164` still applies). The trunk is non-classic
    /// only; kept for the record / mirror shells.
    static func amblitClassicPerFrame(
        ambient: SIMD3<Double>,
        cloudShadow: Double,
        skyAmbientScale: Double = MacAmblit.skyAmbientScale
    ) -> SIMD3<Double> {
        amblitRaw(tmpAmbient(ambient, cloudShadow: cloudShadow)) * skyAmbientScale
    }

    /// The two weights of the viewer mix
    /// `diffuse = (1-s)·amblit + s²·probe`.
    struct ProbeMixWeights: Equatable {
        var amblitWeight: Double
        var probeWeight: Double
    }

    /// Mix weights for probe scale `probeScale`
    /// (`tapIrradianceMap` `:569/:571`: `col = probe * s; col =
    /// mix(amblit, col, min(s, 1.0))`). The mix weight is clamped
    /// to [0, 1]; the pre-scale is the raw value, so s > 1 keeps
    /// scaling the probe up (`probeWeight = wMix * s`) while the
    /// amblit weight is already 0, and s < 0 clamps to pure
    /// amblit.
    static func probeMixWeights(_ probeScale: Double) -> ProbeMixWeights {
        let wMix = min(max(probeScale, 0.0), 1.0)
        return ProbeMixWeights(amblitWeight: 1.0 - wMix, probeWeight: wMix * probeScale)
    }

    /// The viewer mix itself, per channel: `(1-s)·amblit +
    /// s²·probe` (`tapIrradianceMap` `:569/:571`, with the
    /// [`probeMixWeights`] rule).
    static func mixAmblitProbe(
        amblit: SIMD3<Double>, probe: SIMD3<Double>, probeScale: Double
    ) -> SIMD3<Double> {
        let w = probeMixWeights(probeScale)
        return w.amblitWeight * amblit + w.probeWeight * probe
    }

    /// Probe scale for a sky asset: absent
    /// `reflection_probe_ambiance` key (legacy / auto-adjust sky)
    /// → [`probeAmbianceAutoAdjust`] (1.0); present key → the
    /// asset value (`loadValuesFromLLSD` `:2197-2213`).
    static func probeScaleForAsset(_ assetValue: Double?) -> Double {
        assetValue ?? probeAmbianceAutoAdjust
    }

    /// The per-frame amblit bind (design §6, E-6 remainder — the
    /// wiring chunk, Android session 262): the three values the
    /// lit materials need, resolved from one environment sample.
    /// `ambient` is the sample's raw ambient
    /// (`EnvSample.ambientColor` — raw sky ambient by day, moon
    /// ambient by night, i.e. `MacEnvironmentLight.sceneAmbient`
    /// on this shell); `cloudShadow` the sky's `cloud_shadow`;
    /// `probeScale` the sky's resolved
    /// `reflectionProbeAmbiance`.
    ///
    /// `grey` is [`amblitGreyPerFrame`] (the non-classic grey
    /// scalar for `uAmblitGrey`); `amblitWeight` is the mix weight
    /// for `uAmblitWeight` (1 at s = 0, 0 at s = 1 — at the
    /// default scale the additive vanishes and the material is
    /// pure probe, exactly the viewer at defaults);
    /// `probeWeight` is the same mix's probe weight, which the
    /// IndirectLight intensity carries — one resolver, so the
    /// shader additive and the IBL intensity can never disagree
    /// about the mix. The per-fragment normal factor lives in
    /// the material shader, and the light direction rides
    /// separately (`uAmblitLightDir` = the sample's light
    /// direction).
    struct AmblitBind: Equatable {
        var grey: Double
        var amblitWeight: Double
        var probeWeight: Double
    }

    static func resolveBind(
        ambient: SIMD3<Double>, cloudShadow: Double, probeScale: Double
    ) -> AmblitBind {
        let weights = probeMixWeights(probeScale)
        return AmblitBind(
            grey: amblitGreyPerFrame(ambient: ambient, cloudShadow: cloudShadow),
            amblitWeight: weights.amblitWeight,
            probeWeight: weights.probeWeight
        )
    }
}

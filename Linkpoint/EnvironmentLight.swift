import Foundation
import simd

// MARK: - FIRST XCODE BUILD: confirm the base export spellings
//
// This file is framework-free on purpose: it mirrors the E-1 light
// state in plain Swift and is NOT consumed by any renderer yet —
// macOS has no renderer, and no world view exists to apply it to.
// It is the renderer-ready shape the future world-view chunk wires
// the Filament directional light + water material against; see
// docs/E1-SUN-MOON-LIGHT-MACOS.md for the full parity spec and the
// test vectors a renderer chunk checks against.
//
// On the first Xcode build / the renderer chunk, confirm (in the
// adapter that will own the framework touch, not here):
//   * base `SkyState` gains `lightDiffuse` — at base HEAD e7c58b0
//     (U-59 in flight) it does NOT have it yet: the base `skyState`
//     is still pre-E-1 (`light = if (sunUp) sunDir else moonDir`,
//     moon 0.001x fallback). The macOS renderer must read the
//     light state from the E-1 base landing, never re-derive the
//     branch from sun/moon directions in Swift.
//   * `Env.skyState` / `SkyState` Kotlin/Native export spellings
//     (DoubleArray -> [Double]? / NSData? — confirm in the
//     generated header before writing the adapter).
//   * the Z-up convention: Android feeds Filament `-lightDir` as
//     the travel direction; the macOS Filament scene must confirm
//     the same axis mapping on Metal before the first lit frame.
//   * E-6 (session 259): the adapter reads the RAW ambient from
//     `Sky.ambient` (base `Environment.kt:16`) and the raised
//     ambient from `SkyState.sunAmbient` — two separate framework
//     values, never one derived from the other. `sceneAmbient`
//     feeds `Lighting.ambient` (IndirectLight intensity +
//     reflections fingerprint); `waterAmbient` feeds
//     `uSurfaceAmbient` (surface + underwater variants).
//   * Amblit (session 260 / mirror cycle 57): `amblitBind(...)`
//     below resolves the per-frame amblit bind from this state —
//     `sceneAmbient` is the ambient input (the trunk's
//     `EnvSample.ambientColor`: raw sky ambient by day, moon
//     ambient by night), `lightDirection` rides separately as
//     `uAmblitLightDir`. The `MacAmblitSessionAdapter` owns the
//     cadence + the applied-state gate; see
//     `docs/AMBLIT-MACOS.md` for the full parity spec. The
//     probe scale arrives as a parameter until the base `Sky`
//     exports `reflectionProbeAmbiance` (Android session 262
//     wiring, not yet landed) — never a Swift-side re-derivation.
// Do NOT work around a missing base field by computing
// lightDiffuse in Swift from sunlight colour: shared behaviour
// travels via linkpoint-base, always.

/// The one scene light (design §6, all-effects audit E-1) as the
/// macOS shell holds it — a Swift mirror of the E-1 `SkyState`
/// light fields, field for field. The sun when it is up, the moon
/// when only it is up, straight down and black when neither is up.
/// There is NO second directional light.
struct MacEnvironmentLight: Equatable {
    /// Direction towards the light, world space (Z up). Sun / moon /
    /// (0, 0, -1) when neither body is up (viewer `getLightDirection`
    /// else-branch, `llsettingssky.cpp:1352-1367`).
    var lightDirection: SIMD3<Float>
    /// The scene light colour: the sun diffuse when the sun is up,
    /// the moon diffuse when only the moon is up, black (0, 0, 0)
    /// when neither is up (viewer `getLightDiffuse` + `setupHWLights`
    /// Light0 black).
    var lightDiffuse: SIMD3<Float>
    /// Whether the sun / moon is above the horizon (z >= 0).
    var sunUp: Bool
    var moonUp: Bool
    /// Sun/moon glow factor: 1.0 sun up, moonBrightness * 0.25 moon
    /// only, 0.0 neither up.
    var sunMoonGlowFactor: Float
    /// Attenuated sunlight colour (the sun diffuse) and the
    /// cloud-shadow-raised ambient; the moon diffuse is attenuated
    /// sunlight x moon brightness.
    ///
    /// `sunAmbient` is the C++ `mSunAmbient` raise
    /// (`ambient + (1-ambient)*cloudShadow*0.5`,
    /// `llsettingssky.cpp:1733-1738`) — kept, fixture-pinned, as
    /// the WATER-ambient input only (design §6, E-6, session 259;
    /// see `sceneAmbient` below and
    /// `docs/E6-SH-AMBIENT-MACOS.md`). At cf58687
    /// `getSunAmbient` has NO caller outside `LLSettingsSky`, and
    /// the scene ambient the IBL sees is the RAW ambient — so
    /// nothing in the shell except `waterAmbient` (and the
    /// underwater variant's `uSurfaceAmbient`, fed from it) may
    /// read `sunAmbient`. Do NOT wire it into the IBL intensity,
    /// the reflections fingerprint, or any SH colour.
    var sunDiffuse: SIMD3<Float>
    var sunAmbient: SIMD3<Float>
    /// The RAW sky ambient (`Sky.ambient`, base
    /// `Environment.kt:16`) — the value the viewer binds as the
    /// AMBIENT uniform (`getTotalAmbient()`, raw,
    /// `llsettingssky.cpp:1758`). The cloud-shadow raise is
    /// re-applied in-shader for the analytic amblit term only and
    /// never bound, so by day the scene ambient is this value,
    /// not `sunAmbient`. The adapter that builds this struct from
    /// the framework reads it from `Sky.ambient` directly — never
    /// re-derive it from `sunAmbient` by inverting the raise.
    var rawAmbient: SIMD3<Float>
    var moonDiffuse: SIMD3<Float>
    var moonAmbient: SIMD3<Float>

    /// The fixed directional-light intensity (design §6). NOT a gap
    /// and NOT to be "fixed": it matches the official viewer's
    /// non-classic x3.0 (`deferredUtil:615`). Normalized
    /// (non-physical) — in the same family as the noon IBL
    /// intensity (~1.5) — never Filament physical lux.
    static let sunIntensity: Float = 3.0

    /// `sceneLightStrength` (`RenderSunDynamicRange`) divides ONLY
    /// the forward backlight — 3.5 overhead / 1.5 at night. It
    /// scales neither the sun nor deferred punctual lights, and it
    /// is NOT applied to this light. Kept here so a future
    /// backlight chunk reads the numbers from the same place.
    static let backlightDivisorOverhead: Float = 3.5
    static let backlightDivisorNight: Float = 1.5

    /// The E-1 branch, pure: given the already-unit sun/moon
    /// directions and the core-computed diffuses, select the one
    /// scene light. The core owns the attenuation (blue/haze
    /// density, transmittance, moon brightness); this function owns
    /// only the selection, so its test vectors check the branch,
    /// not the atmosphere maths. Directions are normalized with the
    /// core's 1e-9 epsilon; a degenerate direction counts as down.
    static func resolve(
        sunDirection: SIMD3<Float>,
        moonDirection: SIMD3<Float>,
        sunDiffuse: SIMD3<Float>,
        sunAmbient: SIMD3<Float>,
        rawAmbient: SIMD3<Float>,
        moonDiffuse: SIMD3<Float>,
        moonAmbient: SIMD3<Float>,
        moonBrightness: Float
    ) -> MacEnvironmentLight {
        func unit(_ v: SIMD3<Float>) -> SIMD3<Float>? {
            let n = simd_length(v)
            guard n > 1e-9 else { return nil }
            return v / n
        }
        // A degenerate direction has no up side; treat it as down
        // rather than crashing the selection. The core never hands
        // one over (its unit() falls back to the rotation), so this
        // is a shell-side guard, not core behaviour.
        let sunDir = unit(sunDirection) ?? SIMD3<Float>(0, 0, -1)
        let moonDir = unit(moonDirection) ?? SIMD3<Float>(0, 0, -1)
        let sunUp = sunDir.z >= 0
        let moonUp = moonDir.z >= 0
        let lightDirection: SIMD3<Float>
        let lightDiffuse: SIMD3<Float>
        let glow: Float
        if sunUp {
            lightDirection = sunDir
            lightDiffuse = sunDiffuse
            glow = 1.0
        } else if moonUp {
            lightDirection = moonDir
            lightDiffuse = moonDiffuse
            glow = moonBrightness * 0.25
        } else {
            lightDirection = SIMD3<Float>(0, 0, -1)
            lightDiffuse = SIMD3<Float>(0, 0, 0)
            glow = 0.0
        }
        return MacEnvironmentLight(
            lightDirection: lightDirection,
            lightDiffuse: lightDiffuse,
            sunUp: sunUp,
            moonUp: moonUp,
            sunMoonGlowFactor: glow,
            sunDiffuse: sunDiffuse,
            sunAmbient: sunAmbient,
            rawAmbient: rawAmbient,
            moonDiffuse: moonDiffuse,
            moonAmbient: moonAmbient
        )
    }

    /// The scene ambient the IBL sees (design §6, E-6, session
    /// 259 — the Android trunk's `EnvSample.ambientColor`): the
    /// RAW sky ambient by day, the fixed moon ambient by night.
    /// This is what feeds `Lighting.ambient` → the Filament
    /// IndirectLight intensity + the reflections fingerprint, so
    /// the cloud-shadow raise NO LONGER reaches the IBL — the
    /// viewer's probe scale (`refParams.x`) comes from the
    /// separate `reflection_probe_ambiance` setting, with no
    /// cloudShadow input. Deliberately NOT `sunAmbient`: that
    /// keeps the C++ `mSunAmbient` raise for the water ambient
    /// only. The SH irradiance colours carry no ambient term
    /// (matching `irradianceGenF.glsl:185-214`, which has no
    /// ambient/cloud term of its own) — no SH ambient term is
    /// added here or in any future `DynamicSH` mirror.
    var sceneAmbient: SIMD3<Float> { sunUp ? rawAmbient : moonAmbient }

    /// The water ambient for this state: sun ambient while the sun
    /// is up, moon ambient otherwise (Android
    /// `EnvironmentRenderer`: `if (st.sunUp) st.sunAmbient else
    /// st.moonAmbient`). E-6 CLOSED (session 259): the water
    /// ambient KEEPS the raised `sunAmbient` — the trunk's flat
    /// analogue of the viewer's raised `amblit` for water (water
    /// takes its ambient from `calcAtmosphericVarsLinear`, which
    /// re-applies the raise in-shader; the exact pow/0.57 shaping
    /// is not reproduced — recorded deviation). Changing water to
    /// the raw ambient would have made it LESS viewer-faithful.
    /// The underwater variant's `uSurfaceAmbient` is fed from
    /// this same value. `sceneAmbient` is the raw one; this one
    /// is the raised one — never swap them.
    var waterAmbient: SIMD3<Float> { sunUp ? sunAmbient : moonAmbient }

    /// The per-frame amblit bind for this state (design §6, E-6
    /// remainder — session 260 DECIDED, mirror cycle 57): the
    /// three values the lit materials need, resolved from this
    /// one environment sample. The ambient input is
    /// `sceneAmbient` — the trunk's `EnvSample.ambientColor`
    /// (raw sky ambient by day, moon ambient by night); the
    /// cloud-shadow raise is re-applied inside the resolver, so
    /// the raised `sunAmbient` must NOT be passed here (it is
    /// the water ambient, not the amblit input). `probeScale`
    /// is the sky's resolved `reflectionProbeAmbiance` (1.0
    /// auto-adjust for legacy skies); the light direction rides
    /// separately as `uAmblitLightDir` and is NOT part of the
    /// returned bind. See `docs/AMBLIT-MACOS.md`.
    func amblitBind(cloudShadow: Double, probeScale: Double) -> MacAmblit.AmblitBind {
        MacAmblit.resolveBind(
            ambient: SIMD3<Double>(sceneAmbient),
            cloudShadow: cloudShadow,
            probeScale: probeScale
        )
    }
}

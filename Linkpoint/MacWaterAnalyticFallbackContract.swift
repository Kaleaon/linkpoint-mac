import Foundation
import simd

// MARK: - Killer Frost water prims, analytic four-wave fallback port (cycle 97)
//
// The Filament MATERIAL-side contract for the analytic
// four-wave fallback (water.mat fragment, the `else`
// branch, lines 220-254) — the path that runs while the
// normal map has NOT been fetched and bound yet
// (`uUseNormalMap <= 0.5`), and the path the region
// water falls back to on the same terms. Read from the
// trunk's `water.mat` itself (blob `8f354694`, 19,686 B,
// in `20ed5243` — the same trunk commit cycle 96 read)
// and from `WaterPrimRenderer.kt` (blob `165842ea`,
// 26,760 B), fetched via the GitHub API by the macOS
// leg itself — never briefed from a summary alone; refs
// in `hidden_files/c96-ref-android/` (commit JSON, all 4
// fetched blobs SHA-verified: `water.mat` `8f354694`,
// `WaterPrimRenderer.kt` `165842ea`,
// `WaterPrimRender.kt` `4baba386`,
// `WaterTurbulenceMaterialTest.kt` `a87a1325`, plus the
// parent tree JSON proving the old `water.mat` blob).
// The cycle-96 finding D96-3 (the Windows bridge has no
// analytic fallback at all) is what this cycle pins on
// the macOS side: the four-wave tables + the slope loop
// + the footprint fade + the analytic fresnel, around
// the cycle-96 (1 + T) factor that already lives in
// `MacWaterTurbulenceContract.scaledSlope`.
//
// There is still NO Filament entity and NO water.mat on
// macOS, and the Filament world-view wiring (O87-1) is
// the pending home — so this file records the contract
// the future Filament water material must satisfy,
// TRANSLATED to macOS parameters (never an iOS copy):
// the uniform names + types, the wave tables, the
// footprint fade, the slope loop, the (1 + T) factor,
// the analytic fresnel, and the wake exclusion. It is
// pure model — no Filament, no Metal, no AppKit — so it
// compiles (when Xcode exists) and pins behaviour
// without touching any live Filament surface (there is
// none). The backend that owns the material instance
// applies this contract verbatim when the world view
// lands (O87-1); until then nothing on screen changes.
//
// Uniforms (water.mat parameter block, verbatim):
// - `uFrequency` (float4) — the four wave frequencies.
// - `uPhase` (float4) — the four wave phases.
// - `uAmplitude` (float4) — the four wave amplitudes.
// - `uDirection01` (float4) — waves 0-1 (x, y) pairs.
// - `uDirection23` (float4) — waves 2-3 (x, y) pairs.
// - `uTime` (float) — the S-scaled elapsed time
//   (`MacWaterPrimWind.scaledTime`, cycle 94). S moves
//   BOTH paths, through uTime only (the cycle-95
//   boundary stands: W/O never enter the fallback).
// - `uPixelAngle` (float) — the trunk's 60°-over-height
//   formula (`MacWaterPrimUniforms.pixelAngle`).
// - `uNormalScale` (float) — 0.06 at creation.
// - `uTurbulence` (float) — the T turbulence, cycle 96.
// - `uFresnelScale` / `uFresnelOffset` (float) — the
//   water settings (`MacWaterPrimUniforms.fresnelScale` /
//   `fresnelOffset`), resolved per sync from the
//   description.
//
// The wave tables (`WaterPrimRenderer.kt:312-317`,
// from the web renderer's WATER_WAVES in sky.ts — the
// same constants EnvironmentRenderer sets on the region
// water instance, per the trunk comment at
// `WaterPrimRenderer.kt:311-312`; bound once at
// creation, `mi.setParameter(...)` per sync in the
// trunk's `create`): the macOS per-sync supply already
// carries them (`MacWaterPrimUniforms.waveFrequency` /
// `wavePhase` / `waveAmplitude` / `waveDirection01` /
// `waveDirection23` / `waveNormalScale`, cycles 87/94)
// — this contract pins the SAME values as the
// material-side constants, and the vectors check the
// two copies are equal, so they cannot drift apart.
//
// The slope loop (water.mat fragment, the `else`
// branch, verbatim):
// `float footprint = distanceToCamera *
//   materialParams.uPixelAngle / max(viewDir.z, 0.1);`
// `vec2 slope = vec2(0.0);`
// `for (int i = 0; i < 4; i++) {`
// `    float weight = clamp(1.0 - footprint *
//       frequency[i] / 3.14159, 0.0, 1.0);`
// `    float arg = dot(direction[i], vWorld.xy) *
//       frequency[i] + materialParams.uTime * phase[i];`
// `    slope += direction[i] * amplitude[i] *
//       frequency[i] * cos(arg) * weight;`
// `}`
// A wave whose wavelength is shorter than two
// footprints would alias into speckle, so each wave
// fades out once it drops below that limit (the
// `.mat` comment at lines 231-233): the weight is 1
// while `footprint * frequency < PI`, falling linearly
// to 0 at `footprint * frequency == PI`. The constant
// is the `.mat` literal 3.14159, not Double.pi — the
// contract pins the literal so a re-spelling cannot
// move the fade by a rounding.
// `slope *= 1.0 + materialParams.uTurbulence;`
// (cycle 96 — applied AFTER the wave loop and BEFORE
// the normal is built; this contract calls
// `MacWaterTurbulenceContract.scaledSlope` for the
// factor rather than re-spelling it).
// `normal = normalize(vec3(-slope *
//   materialParams.uNormalScale, 1.0));`
// `normalIbl = normal;`
//
// The analytic fresnel (water.mat fragment, the
// `else` branch, verbatim — NOT the normal-mapped
// path's per-layer fresnel, which reads the RAW wave
// layers `wave1`/`wave2`/`wave3`):
// `float cosV = max(dot(normal, viewDir), 0.0);`
// `float f1 = clamp(materialParams.uFresnelOffset -
//   materialParams.uFresnelScale * cosV, 0.0, 1.0);`
// `reflectance = clamp(f1 * f1 * 4.0, 0.0, 1.0);`
// `radianceScale = 1.0;`
// At grazing angles (cosV → 0) f1 → uFresnelOffset and
// the reflectance saturates at 1; looking straight
// down (cosV → 1) it falls toward 0. The glint term is
// a flat 1.0 here — the normal-mapped path's
// `radianceScale` (from `normalize(wavef)`) does not
// apply to the fallback.
//
// The wake exclusion (water.mat fragment, lines
// 258-260): the wake slope is applied AFTER both
// branches — after the `if (uUseNormalMap > 0.5)` /
// `else` closes — and is NEVER scaled by T:
// `if (wakeSlope.x != 0.0 || wakeSlope.y != 0.0) {`
// `    normal = normalize(vec3(normal.xy + wakeSlope,
//       normal.z));`
// `    normalIbl = normalize(vec3(normalIbl.xy +
//       wakeSlope, normalIbl.z));`
// `}`
// The wake is accumulated BEFORE the branch
// (`displacerCut` calls, lines 148-152, filling
// `wakeSlope` while testing the cut rects) but
// applied after it — so a displacer wake perturbs
// the surface normal and the IBL normal identically
// in both paths, and T never touches it. A material
// that scaled the wake by (1 + T) would contradict
// the trunk shader (D97-3).
//
// T = 0 identity: with T = 0 the (1 + T) factor is 1,
// so the slope loop computes today's slope, the
// normal is today's normal, and the fresnel is
// today's fresnel — the fallback reproduces today's
// surface exactly, in both paths (the normal-mapped
// path's T = 0 identity is cycle 96's).
//
// macOS parameters: this file is pure model code — no
// window, no menu bar, no entitlements touch it — so
// there is nothing to translate across the iOS/macOS
// parameter split; the per-sync application lives in
// `MacWaterPrimRenderer.sync`, whose uniforms feed the
// macOS Filament-on-Metal backend when the world view
// lands (O87-1).
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The Filament material-side contract for the analytic
/// four-wave fallback (cycle 97, trunk `water.mat` blob
/// `8f354694`, `WaterPrimRenderer.kt` blob `165842ea`).
enum MacWaterAnalyticFallbackContract {

    /// `uFrequency` — float4, the four wave frequencies.
    static let frequencyParameterName = "uFrequency"
    /// `uPhase` — float4, the four wave phases.
    static let phaseParameterName = "uPhase"
    /// `uAmplitude` — float4, the four wave amplitudes.
    static let amplitudeParameterName = "uAmplitude"
    /// `uDirection01` — float4, waves 0-1 (x, y) pairs.
    static let direction01ParameterName = "uDirection01"
    /// `uDirection23` — float4, waves 2-3 (x, y) pairs.
    static let direction23ParameterName = "uDirection23"
    /// `uTime` — float, the S-scaled elapsed time.
    static let timeParameterName = "uTime"
    /// `uPixelAngle` — float, the trunk's 60°-over-height formula.
    static let pixelAngleParameterName = "uPixelAngle"
    /// `uNormalScale` — float, 0.06 at creation.
    static let normalScaleParameterName = "uNormalScale"
    /// `uFresnelScale` / `uFresnelOffset` — float, the water settings.
    static let fresnelScaleParameterName = "uFresnelScale"
    static let fresnelOffsetParameterName = "uFresnelOffset"
    /// The fallback runs only when `uUseNormalMap <= 0.5`
    /// (the cycle-95 gate, `MacWaterPrimMaterialContract`).
    static let normalMapGateThreshold: Float = 0.5

    /// The `.mat` literal 3.14159 (NOT Double.pi) — the
    /// footprint-fade divisor in the weight formula.
    static let pi: Float = 3.14159
    /// The four wave frequencies
    /// (`WaterPrimRenderer.kt:313`).
    static let frequencies: [Float] = [17.951958, 12.566371, 8.975979, 15.707963]
    /// The four wave phases (`WaterPrimRenderer.kt:314`).
    static let phases: [Float] = [1.73, 0.64, 1.27, 0.9]
    /// The four wave amplitudes
    /// (`WaterPrimRenderer.kt:315`).
    static let amplitudes: [Float] = [0.5, 0.5, 0.3, 0.4]
    /// The four wave directions, unpacked from
    /// `uDirection01` (waves 0-1) and `uDirection23`
    /// (waves 2-3) (`WaterPrimRenderer.kt:316-317`):
    /// (1, 0.3), (0.4, 0.75), (-0.5, 0.7), (0.63, -0.3).
    static let directions: [SIMD2<Float>] = [
        SIMD2<Float>(1, 0.3), SIMD2<Float>(0.4, 0.75),
        SIMD2<Float>(-0.5, 0.7), SIMD2<Float>(0.63, -0.3)
    ]
    /// `uNormalScale` at creation — the same value
    /// `MacWaterPrimUniforms.waveNormalScale` carries.
    static let normalScale: Float = 0.06
    /// The grazing-angle floor on `viewDir.z` in the
    /// footprint formula (`max(viewDir.z, 0.1)`).
    static let viewDirZFloor: Float = 0.1
    /// The wake slope is NEVER scaled by T — it is
    /// applied after both branches (water.mat:258-260).
    static let wakeSlopeScaledByTurbulence = false
    /// W and O NEVER enter the fallback — its wave
    /// directions are the fixed `uDirection01/23`
    /// tables (the cycle-95 boundary, restated here
    /// because the fallback is this contract's subject).
    static let analyticFallbackUsesWindKeys = false

    /// The ground footprint of one pixel, stretched at
    /// grazing angles: `distanceToCamera * uPixelAngle /
    /// max(viewDir.z, 0.1)`. The `max(..., 0.1)` floor
    /// keeps the footprint finite when the view ray is
    /// nearly horizontal.
    static func footprint(
        distanceToCamera: Float,
        pixelAngle: Float,
        viewDirZ: Float
    ) -> Float {
        distanceToCamera * pixelAngle / max(viewDirZ, viewDirZFloor)
    }

    /// One wave's fade weight at `footprint`:
    /// `clamp(1.0 - footprint * frequency / 3.14159, 0, 1)`.
    /// 1 while the wave is longer than two footprints,
    /// falling linearly to 0 at the aliasing limit.
    static func waveWeight(footprint: Float, frequency: Float) -> Float {
        min(max(1 - footprint * frequency / pi, 0), 1)
    }

    /// The analytic four-wave slope at `worldXY` and
    /// `timeSeconds`, per the water.mat recipe: per wave
    /// `weight = clamp(1 - footprint * frequency / PI)`,
    /// `arg = dot(direction, worldXY) * frequency +
    /// uTime * phase`, `slope += direction * amplitude *
    /// frequency * cos(arg) * weight` — then scaled by
    /// (1 + T) via `MacWaterTurbulenceContract.scaledSlope`
    /// (cycle 96), after the loop and before the normal
    /// is built. At T = 0 the returned slope is today's
    /// slope untouched.
    static func analyticSlope(
        worldXY: SIMD2<Float>,
        timeSeconds: Float,
        footprint: Float,
        turbulence: Float
    ) -> SIMD2<Float> {
        var slope = SIMD2<Float>(0, 0)
        for i in 0..<4 {
            let weight = waveWeight(footprint: footprint, frequency: frequencies[i])
            let arg = simd_dot(directions[i], worldXY) * frequencies[i]
                + timeSeconds * phases[i]
            slope += directions[i] * amplitudes[i] * frequencies[i] * cos(arg) * weight
        }
        return MacWaterTurbulenceContract.scaledSlope(slope, turbulence: turbulence)
    }

    /// The surface normal from a slope:
    /// `normalize(vec3(-slope * uNormalScale, 1.0))`.
    /// The IBL normal is the same vector (`normalIbl =
    /// normal` in the fallback — unlike the
    /// normal-mapped path, whose IBL normal is scaled
    /// by `uNormalScaleMap`).
    static func surfaceNormal(slope: SIMD2<Float>) -> SIMD3<Float> {
        simd_normalize(SIMD3<Float>(-slope * normalScale, 1))
    }

    /// The analytic fresnel from a normal and view
    /// direction: `cosV = max(dot(normal, viewDir), 0)`,
    /// `f1 = clamp(uFresnelOffset - uFresnelScale *
    /// cosV, 0, 1)`, `reflectance = clamp(f1 * f1 * 4,
    /// 0, 1)`, `radianceScale = 1.0`. The glint term
    /// is a flat 1.0 here — the normal-mapped path's
    /// wavef-derived `radianceScale` does not apply.
    static func analyticFresnel(
        normal: SIMD3<Float>,
        viewDir: SIMD3<Float>,
        fresnelOffset: Float,
        fresnelScale: Float
    ) -> (reflectance: Float, radianceScale: Float) {
        let cosV = max(simd_dot(normal, viewDir), 0)
        let f1 = min(max(fresnelOffset - fresnelScale * cosV, 0), 1)
        return (reflectance: min(max(f1 * f1 * 4, 0), 1), radianceScale: 1)
    }

    /// The wake slope applied after both branches:
    /// `normal = normalize(vec3(normal.xy + wakeSlope,
    /// normal.z))` — the same perturbation for the
    /// surface normal and the IBL normal, with NO (1 +
    /// T) factor. A zero wake leaves both normals
    /// untouched.
    static func applyWakeSlope(
        normal: SIMD3<Float>,
        normalIbl: SIMD3<Float>,
        wakeSlope: SIMD2<Float>
    ) -> (normal: SIMD3<Float>, normalIbl: SIMD3<Float>) {
        guard wakeSlope.x != 0 || wakeSlope.y != 0 else {
            return (normal: normal, normalIbl: normalIbl)
        }
        return (
            normal: simd_normalize(SIMD3<Float>(normal.x + wakeSlope.x, normal.y + wakeSlope.y, normal.z)),
            normalIbl: simd_normalize(SIMD3<Float>(normalIbl.x + wakeSlope.x, normalIbl.y + wakeSlope.y, normalIbl.z))
        )
    }
}

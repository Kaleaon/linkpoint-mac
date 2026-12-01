import Foundation
import simd

// MARK: - PBR water glint (design §6, water bullet; session 249, E-4 remainder)
//
// A framework-free Swift mirror of the Android trunk's glint
// resolver (`core/.../env/WaterGlint.kt`, landed remote main
// `95f6a0fc`, sessions 249/250) — the CPU side of the E-4
// remainder (cycle 32 landed the water-fog half only;
// `docs/WATER-FOG-MACOS.md` records the glint + underwater
// variant as still open there). Pinned official viewer
// cf58687 (full cf5868712b8a6cad93f7bdca550206a318f6c7fa):
// the sun term is GGX `pbrPunctual`
// (`indra/newview/app_settings/shaders/class1/deferred/
// deferredUtil.glsl:457-517`) called from
// `class3/environment/waterF.glsl:321`, with `metallic = 1.0`,
// `perceptualRoughness = blurMultiplier`
// (`waterF.glsl:289-291`), the C++ bind
// `fmaxf(0, blurMultiplier) * 2`
// (`indra/newview/lldrawpoolwater.cpp:254` — the only
// `blurMultiplier` occurrence in the pool), and the `specular`
// uniform bound as `WATER_SPECULAR <- light_diffuse` in
// `renderPostDeferred` (the sun/moon light colour,
// normalised then scaled by `1.5 + 6 * ground_proj_sq`).
// There is NO Blinn-Phong exponent anywhere in the water
// path — the old `pow(..., 220.0)` glint is gone.
//
// The probe mip is the class3 formula
// (`class3/deferred/reflectionProbeF.glsl:749-750`,
// `doProbeSample`: `lod = (1.0-glossiness)*reflection_lods`,
// consumed via `textureLod` in `tapRefMap`;
// `sampleReflectionProbesWater :781-791`, no automatic probes
// for water, void probe always included).
// `class2/deferred/reflectionProbeF.glsl` (81 lines) has NO
// lod at all — its water function samples
// `texture(environmentMap, env_vec)` with no LOD (`:47-52`);
// that is the probes-disabled form the trunk's W-3 env-map
// sample mirrors. The trunk applies the class3 lod formula
// to its single cubemap anyway: the trunk's cubemap mip chain
// IS the roughness chain (`DynamicCubemap`, levels as
// roughness), so
// `textureLod(uEnvironmentMap, reflectDir,
// roughness * (levels - 1))` with `levels - 1 = 6` for the
// 64px/7-level cubemap; the analytic `atmosphereColor`
// fallback takes no lod.
//
// The shader-side port lives in `materials/water.mat` (GGX
// `pbrPunctual` with the trunk's unlit 2.2-gamma pair for the
// `specular_linear` linearisation, `uLightColor` for the
// `sunlit_linear` role, 1.0 for shadow/atten) — the exact
// block text is pinned in docs/WATER-GLINT-MACOS.md, and the
// `.mat` sources themselves land with the world-view chunk,
// which owns the Filament material build (the same split as
// the fog term in WaterFog.swift). This file holds the pure
// CPU side: the bind, the lod, the specular colour, the
// distance-flattened punctual normal, and a CPU reference of
// the GGX spec term so the shader formula is pinned
// numerically (the vectors in the Apple goal's
// `hidden_files/test-vectors/`).
//
// macOS parameters (translation, never an iOS copy):
// - The binding is per-SESSION, not per-window: one glint
//   parameter set per session, shared by every world-view
//   window of that session (the same single-set shape as
//   `MacWaterFogMaterials` and the light sync). One driving
//   camera per frame (the active/focused world view).
// - The glint uniforms ride the ~1/s environment sync (the
//   trunk's `EnvironmentRenderer.update` half); the eye
//   position for the punctual normal is the LIVE camera,
//   pushed per frame like the fog's eye position.
// - No `.mat` has been compiled here (no matc, no Filament
//   engine), and no live glint leg has run — the resolver is
//   computed and verified, never executed.

/// Mip levels for a cubemap of edge [size] (`log2(size) + 1`;
/// 7 for the 64px default) — the probe-mip max level is
/// `levelsFor() - 1` (design §6, PBR glint; session 249).
/// The trunk's `DynamicCubemap.levelsFor` (`95f6a0fc`); no
/// DynamicCubemap mirror exists in mac-seed yet, so the one
/// function the glint needs lives here.
func macCubemapLevels(for size: Int = 64) -> Int {
    precondition(size >= 1 && size & (size - 1) == 0, "cubemap size must be a power of two >= 1, got \(size)")
    // The trunk counts 32-bit leading zeros
    // (`Integer.numberOfLeadingZeros`); Swift's Int is
    // 64-bit, so count in Int32 or the level comes out
    // negative.
    return 31 - Int32(size).leadingZeroBitCount + 1
}

/// The PBR water-glint resolver — the `WaterGlint.kt` half,
/// in Double (the trunk's precision).
enum MacWaterGlint {
    /// `pbrPunctual` roughness floor (`deferredUtil.glsl:468`).
    static let roughnessFloor: Double = 8.0 / 255.0

    /// The effective perceptual roughness: the C++ bind
    /// (`lldrawpoolwater.cpp:254`) is
    /// `2 * max(0, blurMultiplier)`. The viewer puts no upper
    /// clamp on it, but a perceptual roughness is
    /// definitionally 0..1 and the trunk's probe-lod
    /// computation needs a bounded value, so the trunk clamps
    /// to [0, 1] — a setting above 0.5 would saturate there
    /// (recorded deviation; no stock water setting does).
    static func glintRoughness(blurMultiplier: Double) -> Double {
        (2.0 * max(0.0, blurMultiplier)).clamped(to: 0.0...1.0)
    }

    /// The reflection-probe mip level
    /// (`reflectionProbeF.glsl:749`): `lod =
    /// (1 - gloss) * reflection_lods` with `1 - gloss =
    /// roughness` and `reflection_lods` the cubemap's max
    /// level, `levels - 1`.
    static func probeLod(roughness: Double, levels: Int) -> Double {
        precondition(levels >= 1, "cubemap levels must be >= 1, got \(levels)")
        return roughness * Double(levels - 1)
    }

    /// The viewer's `WATER_SPECULAR`
    /// (`lldrawpoolwater.cpp` `renderPostDeferred`):
    /// `light_diffuse` normalised (only when its length is >
    /// 0 — zero light stays zero) and scaled by
    /// `1.5 + 6 * ground_proj_sq`, where `ground_proj_sq` is
    /// the squared horizontal length of the NORMALISED light
    /// direction. So 1.5x overhead, 7.5x at the horizon.
    static func waterSpecular(lightDiffuse: SIMD3<Double>, lightDirection: SIMD3<Double>) -> SIMD3<Double> {
        let len = simd_length(lightDiffuse)
        guard len > 0 else { return .zero }
        let dirLen = simd_length(lightDirection)
        let groundProjSq: Double
        if dirLen > 0 {
            let x = lightDirection.x / dirLen
            let y = lightDirection.y / dirLen
            groundProjSq = x * x + y * y
        } else {
            groundProjSq = 0
        }
        let scale = (1.5 + 6.0 * groundProjSq) / len
        return lightDiffuse * scale
    }

    /// The distance-flattened punctual normal
    /// (`waterF.glsl:321`):
    /// `normalize(wavef + up * max(dist, 32.0) / 32.0 * (1.0 - vdu))`
    /// with `vdu = clamp(-dot(viewVec, up) * 2, 0, 1)` (`:398`,
    /// `:411`), `viewVec` the eye->surface vector and `up`
    /// the world +Z. In trunk terms (`viewDir` is
    /// surface->camera, so `-viewDir` is the eye->surface
    /// vector and `up = (0, 0, 1)`): `vdu = clamp(2 *
    /// viewDirZ, 0, 1)`, `dist` the eye distance. Overhead
    /// (`viewDirZ = 1`) there is no flattening; grazing
    /// (`viewDirZ = 0`) it grows with distance. The viewer's
    /// `dist = max(dist, 5.0)` clamp (`:426`) does not affect
    /// the factor (`max(dist, 32.0)` dominates), so it is not
    /// reproduced here.
    static func punctualNormal(normal: SIMD3<Double>, distance: Double, viewDirZ: Double) -> SIMD3<Double> {
        let vdu = (2.0 * viewDirZ).clamped(to: 0.0...1.0)
        let factor = max(distance, 32.0) / 32.0 * (1.0 - vdu)
        let v = SIMD3<Double>(normal.x, normal.y, normal.z + factor)
        return simd_normalize(v)
    }

    /// One GGX punctual evaluation: the spec term and `nl`
    /// (`pbrPunctual`).
    struct Punctual {
        var spec: SIMD3<Double>
        /// `NdotL`.
        var nl: Double
    }

    /// CPU reference of `pbrPunctual`
    /// (`deferredUtil.glsl:457-517`) for the water case
    /// (`metallic = 1.0`, so `diffuseColor = 0` and the term
    /// is purely specular): `specularColor` is the LINEAR
    /// specular colour (`specular_linear`),
    /// `perceptualRoughness` the effective roughness, `n` /
    /// `v` / `l` the flattened normal, surface->camera and
    /// surface->light directions. Returns
    /// `spec = F * G * D / (4 * NdotL * NdotV)` and
    /// `nl = NdotL`. The roughness floor (`:468`) applies
    /// here too.
    static func pbrPunctualSpec(
        specularColor: SIMD3<Double>,
        perceptualRoughness: Double,
        n: SIMD3<Double>,
        v: SIMD3<Double>,
        l: SIMD3<Double>
    ) -> Punctual {
        let rough = max(perceptualRoughness, roughnessFloor)
        let alphaRoughness = rough * rough
        let reflectance = max(max(specularColor.x, specularColor.y), specularColor.z)
        let reflectance90 = (reflectance * 25.0).clamped(to: 0.0...1.0)
        let h = simd_normalize(l + v)
        let nDotL = simd_dot(n, l).clamped(to: 0.001...1.0)
        let nDotV = abs(simd_dot(n, v)).clamped(to: 0.001...1.0)
        let nDotH = simd_dot(n, h).clamped(to: 0.0...1.0)
        let vDotH = simd_dot(v, h).clamped(to: 0.0...1.0)
        // Schlick Fresnel (pow 5 on 1 - VdotH).
        let fresnelPow = pow(1.0 - vDotH, 5.0)
        let f = SIMD3<Double>(
            specularColor.x + (reflectance90 - specularColor.x) * fresnelPow,
            specularColor.y + (reflectance90 - specularColor.y) * fresnelPow,
            specularColor.z + (reflectance90 - specularColor.z) * fresnelPow)
        // Smith-Schlick-GGX geometric occlusion.
        let r = alphaRoughness
        let attL = 2.0 * nDotL / (nDotL + sqrt(r * r + (1.0 - r * r) * (nDotL * nDotL)))
        let attV = 2.0 * nDotV / (nDotV + sqrt(r * r + (1.0 - r * r) * (nDotV * nDotV)))
        let g = attL * attV
        // GGX / Trowbridge-Reitz microfacet distribution.
        let roughnessSq = alphaRoughness * alphaRoughness
        let ff = (nDotH * roughnessSq - nDotH) * nDotH + 1.0
        let d = roughnessSq / (Double.pi * ff * ff)
        let denom = 4.0 * nDotL * nDotV
        return Punctual(spec: f * g * d / denom, nl: nDotL)
    }
}

private extension Double {
    /// Clamp to a closed range (the trunk's `coerceIn`).
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

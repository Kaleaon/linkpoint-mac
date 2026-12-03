import Foundation
import simd

// MARK: - Underwater water surface (design §6, water bullet; session 249, E-4 remainder)
//
// A framework-free Swift mirror of the Android trunk's
// `gUnderWaterProgram` surface variant
// (`materials/underwater.mat`, landed remote main `95f6a0fc`,
// sessions 249/250) — the second half of the E-4 remainder
// (cycle 32 landed the water-fog half only). The trunk port
// of the viewer's `gUnderWaterProgram`
// (`class3/environment/underWaterF.glsl`, 87 lines; selected
// in `lldrawpoolwater.cpp renderPostDeferred` when
// `cameraUnderWater()`, sharing the `waterV` vertex shader
// with `gWaterProgram`). The viewer variant is stripped —
// no PBR, no atmospherics, no fresnel, no blur, no
// reflection probes, no depth/shoreline fade — just bump
// distortion, the exclusion mask, the framebuffer sample (or
// fog colour) and water fog (`main()` :60-87).
//
// Trunk translation (carried verbatim): the trunk has no
// screenTex framebuffer copy and no exclusionTex, so there is
// nothing for the bump distortion to distort and no mask —
// this material has no bump fetch at all. What remains is
// the refracted fog colour (the same term `water.mat` uses,
// the trunk's analogue of the framebuffer sample) plus the
// WaterFog fog term in-shader (`getWaterFogViewNoClip`,
// `waterFogF.glsl:40-73`, ported from `WaterFog.kt`; the eye
// is always below the plane while this material is bound, so
// only that branch is implemented). No reflection, no glint,
// no fresnel. The viewer's water pass runs with blending
// DISABLED (it overwrites the framebuffer with its own
// screen sample); the trunk keeps its transparent blending
// (it has no screen sample to overwrite with) and reuses
// `water.mat`'s fog-density opacity — recorded deviation.
// Bound by `EnvironmentRenderer`, which swaps the water
// entity's material instance to this one when the eye
// crosses the plane.
//
// The `.mat` source itself (`materials/underwater.mat`, 90
// lines) is pinned verbatim in docs/WATER-GLINT-MACOS.md,
// and the `.mat` file lands with the world-view chunk, which
// owns the Filament material build (the same split as the
// fog term in WaterFog.swift). This file holds the pure CPU
// side: the nine uniforms as one value
// (`MacWaterUnderwaterParams`, the `EnvironmentRenderer`
// half), the per-frame builder, the per-fragment Swift
// reference of the underwater colour (the eye-below fog
// branch), and the per-session material-swap holder
// (`MacWaterUnderwaterMaterials`, driven through the
// `MacWaterUnderwaterBackend` protocol the world view
// implements against its water + underwater material
// instances).
//
// macOS parameters (translation, never an iOS copy):
// - The binding is per-SESSION, not per-window: one
//   underwater parameter set per session, shared by every
//   world-view window of that session (the same single-set
//   shape as `MacWaterFogMaterials`). One driving camera per
//   frame (the active/focused world view); the eye-crossing
//   swap is evaluated on the ~1/s environment sync cadence,
//   exactly like the trunk — the swap can lag a fast
//   camera crossing by up to one sync, never more.
// - The underwater uniforms ride every sync so the swap
//   never shows stale values (the trunk's rule).
// - No `.mat` has been compiled here (no matc, no Filament
//   engine), and no live underwater leg has run — the
//   variant is computed and verified, never executed.
//
// FIRST XCODE BUILD pins (world-view chunk, not this one):
// - Confirm the `MacWaterUnderwaterBackend` spellings against
//   the real Filament `MaterialInstance` (`setParameter` for
//   each of the nine uniforms; the swap call is
//   `RenderableManager.setMaterialInstanceAt(entity, 0,
//   instance)` — confirm the C++ spelling the way the
//   Filament 1.81 doc requires) and the `.mat` parameter
//   block against the text in the doc.

/// The nine `underwater.mat` uniforms as one value — the
/// `EnvironmentRenderer.update` underwater half. `fogColor`
/// is the parsed sRGB colour (the shader linearises it with
/// the trunk's unlit 2.2-gamma pair); `fogDensity` is already
/// modified for the underwater state by the builder below;
/// `ks` is `1 / max(lightDir.z, 0.3)`; `cameraPos` is the
/// LIVE camera, pushed per sync; `lightDirection` is the sun
/// direction (toward the sun) the prim renderer sets beside
/// `uVolumetric` every sync (cycle 111, trunk `09a2beda`) —
/// the region water never sets either (its `uVolumetric`
/// stays at the `.mat` default 0, so the gate never runs
/// and the unset direction is never normalized);
/// `volumetric` is the description's V key, 1 when set, 0
/// when absent (the region water's is always 0).
struct MacWaterUnderwaterParams: Equatable {
    /// `uFogColor` — sRGB as parsed from the water settings.
    var fogColor: SIMD3<Float>
    /// `uFogDensity` — already modified underwater.
    var density: Float
    /// `uFogKS` — `1 / max(lightDir.z, 0.3)`.
    var ks: Float
    /// `uWaterHeight` — region water height.
    var waterHeight: Float
    /// `uCameraPos` — the live camera, world space (Z up).
    var cameraPos: SIMD3<Float>
    /// `uSurfaceAmbient` — the ambient light colour.
    var surfaceAmbient: SIMD3<Float>
    /// `uLightColor` — the sun/moon light colour.
    var lightColor: SIMD3<Float>
    /// `uLightDir` — the sun direction (toward the sun),
    /// set beside `uVolumetric` every sync on a prim's
    /// underwater instance; the region water never sets
    /// it (`.zero` here — unset, never normalized, because
    /// the region `volumetric` below is always 0).
    var lightDirection: SIMD3<Float>
    /// `uVolumetric` — the V volumetric lighting (spec §3,
    /// 0/1): 1 brightens the fog where the eye looks
    /// toward the sun, 0 is today's fog exactly. The
    /// region water's is always 0.
    var volumetric: Float

    /// The `Env.DEFAULT_WATER` params with the camera at the
    /// origin — the value before the first environment sync.
    static let `default` = MacWaterUnderwaterParams(
        fogColor: SIMD3<Float>(
            Float(MacWaterFog.defaultFogColor.x),
            Float(MacWaterFog.defaultFogColor.y),
            Float(MacWaterFog.defaultFogColor.z)),
        density: Float(MacWaterFog.defaultFogDensity),
        ks: 1.0 / 0.85,
        waterHeight: Float(MacWaterFog.defaultWaterHeight),
        cameraPos: .zero,
        surfaceAmbient: SIMD3<Float>(repeating: 0),
        lightColor: SIMD3<Float>(repeating: 0),
        lightDirection: .zero,
        volumetric: 0)
}

/// Build the per-sync underwater params — the
/// `EnvironmentRenderer.update` half: the fog density is
/// modified for the underwater state here (the viewer's
/// `getModifiedWaterFogDensity`, applied in
/// `LLSettingsVOWater::applySpecial`), and the eye position
/// itself is pushed per sync by the swap holder, so the
/// variant tracks the live camera rather than the ~1/s
/// environment cadence. The region water never sets V
/// (cycle 111, trunk `09a2beda`): `volumetric` is always
/// 0 here, and the live `lightDirection` rides along
/// harmlessly — the gate never runs at 0, so the
/// direction is never normalized on the region instance.
func macWaterUnderwaterParams(
    fogColor: SIMD3<Double>,
    fogDensity: Double,
    fogMod: Double,
    lightDirZ: Double,
    lightDirection: SIMD3<Double>,
    cameraPos: SIMD3<Double>,
    waterHeight: Double,
    surfaceAmbient: SIMD3<Double>,
    lightColor: SIMD3<Double>
) -> MacWaterUnderwaterParams {
    let eyeBelow = MacWaterFog.cameraUnderWater(eyeZ: cameraPos.z, waterHeight: waterHeight)
    return MacWaterUnderwaterParams(
        fogColor: SIMD3<Float>(Float(fogColor.x), Float(fogColor.y), Float(fogColor.z)),
        density: Float(MacWaterFog.modifiedWaterFogDensity(density: fogDensity, fogMod: fogMod, underwater: eyeBelow)),
        ks: Float(MacWaterFog.waterFogKS(lightDirZ: lightDirZ)),
        waterHeight: Float(waterHeight),
        cameraPos: SIMD3<Float>(Float(cameraPos.x), Float(cameraPos.y), Float(cameraPos.z)),
        surfaceAmbient: SIMD3<Float>(Float(surfaceAmbient.x), Float(surfaceAmbient.y), Float(surfaceAmbient.z)),
        lightColor: SIMD3<Float>(Float(lightColor.x), Float(lightColor.y), Float(lightColor.z)),
        lightDirection: SIMD3<Float>(Float(lightDirection.x), Float(lightDirection.y), Float(lightDirection.z)),
        volumetric: 0)
}

// MARK: - Per-fragment underwater colour (the .mat half, Float precision)

/// The `underwater.mat` fragment colour (the eye-below
/// branch only — this material is bound only while the eye
/// is below the plane): the refracted fog colour (the same
/// term `water.mat` uses) plus the WaterFog fog term, with
/// the opacity from the fog density along the view path.
/// `color` is the display-encoded refracted colour BEFORE
/// the fog; the fog runs on the 2.2-linearised colour and
/// re-encodes — the same gamma pair the material already
/// uses, not the viewer's exact sRGB EOTF (a trunk
/// adaptation, the s247 precedent). Viewed from below
/// `viewDir.z` is negative, so `facing` clamps to 0.12 and
/// the surface is nearly opaque — the fog colour dominates.
/// Returns the colour and the opacity.
func macWaterUnderwaterColor(
    fragPos: SIMD3<Float>,
    params: MacWaterUnderwaterParams
) -> (color: SIMD3<Float>, opacity: Float) {
    let toCamera = params.cameraPos - fragPos
    let distanceToCamera = simd_length(toCamera)
    let viewDir = toCamera / max(distanceToCamera, 0.0001)
    // Refracted colour: the water's fog tint, lit by what
    // reaches the surface — the same term water.mat uses.
    var color = SIMD3<Float>(
        pow(min(max(params.fogColor.x * (params.surfaceAmbient.x + params.lightColor.x * 0.6) * 1.6, 0), 1), 1.0 / 2.2),
        pow(min(max(params.fogColor.y * (params.surfaceAmbient.y + params.lightColor.y * 0.6) * 1.6, 0), 1), 1.0 / 2.2),
        pow(min(max(params.fogColor.z * (params.surfaceAmbient.z + params.lightColor.z * 0.6) * 1.6, 0), 1), 1.0 / 2.2))
    // Water fog (WaterFog.getWaterFogViewNoClip, the
    // eye-below branch: the ray starts at the eye, l is the
    // eye-to-fragment distance).
    let view = -viewDir
    let es = -view.z
    let e0 = max(params.waterHeight - params.cameraPos.z, 0)
    let l = max(distanceToCamera, 0.1)
    let kd = params.density
    let t1 = -kd * pow(Float(0.98), params.ks * e0)
    let t2 = kd + params.ks * es
    let t3 = pow(Float(0.98), t2 * l) - 1.0
    let fogL = pow(min(t1 / t2 * t3, 1.0), 1.0 / 1.7)
    let fogD = pow(Float(0.98), l * kd)
    let fogLinear = SIMD3<Float>(
        Float(macSrgbToLinear(Double(params.fogColor.x))),
        Float(macSrgbToLinear(Double(params.fogColor.y))),
        Float(macSrgbToLinear(Double(params.fogColor.z))))
    var lin = SIMD3<Float>(pow(color.x, 2.2), pow(color.y, 2.2), pow(color.z, 2.2))
    // Volumetric lighting (cycle 111, trunk `09a2beda`):
    // the fog term — and ONLY the fog term — is brightened
    // where the eye looks toward the sun,
    // `fogLinear * fogL * (1 + V * volumetric)` with
    // `volumetric = max(dot(view, lightDir), 0)^2`; the
    // refracted tint (`lin * fogD`) is not modulated. The
    // gate is the trunk's (`V > 0.5`): at V = 0 the fog is
    // exactly today's fog, and the sun direction is never
    // normalized on the region instance (its V is always 0).
    // Per channel, via the contract — the same factor on
    // all three channels, as in the `.mat` line.
    let vTerm = params.volumetric > MacWaterVolumetricContract.gateThreshold
        ? MacWaterVolumetricContract.volumetricTerm(view: view, lightDir: params.lightDirection)
        : 0
    let vScale = MacWaterVolumetricContract.fogScale(volumetric: params.volumetric, term: vTerm)
    lin = lin * fogD + fogLinear * fogL * vScale
    color = SIMD3<Float>(pow(lin.x, 1.0 / 2.2), pow(lin.y, 1.0 / 2.2), pow(lin.z, 1.0 / 2.2))
    // Opacity from the fog density along the view path, as in
    // water.mat.
    let facing = max(viewDir.z, 0.12)
    let opacity = min(max(1.0 - exp(-params.density * 0.6 / facing), 0.45), 0.97)
    return (color, opacity)
}

// MARK: - Material binding (swap seam)

/// The world view's side of the underwater bind: the seam
/// `EnvironmentRenderer` drives. The world view implements
/// this against its water + underwater material instances
/// (one call covers the swap; the nine uniforms are pushed
/// on every sync so the swap never shows stale values).
/// Until the world view lands, the binding is computed and
/// verified, never executed.
protocol MacWaterUnderwaterBackend: AnyObject {
    /// Push the nine underwater uniforms into the
    /// underwater material instance.
    func applyWaterUnderwater(params: MacWaterUnderwaterParams)
    /// Swap the water entity's material instance: true
    /// binds the underwater variant, false binds the surface
    /// variant.
    func setWaterUnderwater(_ underwater: Bool)
}

/// The current underwater binding for the session's water
/// entity — the `EnvironmentRenderer` half of the variant
/// swap, in Swift form. Per-SESSION, not per-window (the
/// same single-set shape as the fog binding); the world view
/// drives `sync` once per environment sync (~1/s) from the
/// adapter's per-sync call, with the LIVE eye position. The
/// swap itself happens only when the eye crosses the plane
/// (the trunk's rule — the viewer's pool selects
/// `&gUnderWaterProgram` vs `&gWaterProgram` per frame; the
/// trunk swaps at the sync cadence).
final class MacWaterUnderwaterMaterials {
    /// The params currently bound into the underwater
    /// instance, or nil before the first sync's call.
    private(set) var currentParams: MacWaterUnderwaterParams?
    /// Whether the water entity currently shows the
    /// underwater variant.
    private(set) var waterUnderwater: Bool = false

    /// True once a sync's params have been pushed.
    var isBound: Bool { currentParams != nil }

    /// Push the per-sync underwater parameters + the live eye
    /// position into the underwater instance, and swap the
    /// water entity's material when the eye has crossed the
    /// plane since the last sync — the
    /// `EnvironmentRenderer.update` mirror.
    func sync(params: MacWaterUnderwaterParams, backend: MacWaterUnderwaterBackend) {
        currentParams = params
        backend.applyWaterUnderwater(params: params)
        let eyeBelow = params.cameraPos.z < params.waterHeight
        if eyeBelow != waterUnderwater {
            backend.setWaterUnderwater(eyeBelow)
            waterUnderwater = eyeBelow
        }
    }

    /// Clear the stored binding without touching the
    /// backend's instances (logout / teardown — the backend
    /// destroys its instances itself). The variant needs no
    /// unbind push: the swap is re-evaluated on the next
    /// sync, and the surface variant is the default.
    func reset() {
        currentParams = nil
        waterUnderwater = false
    }
}

import Foundation
import simd

// MARK: - Water fog (design §6, underwater bullet; E-4)
//
// A framework-free Swift mirror of the Android trunk's water-fog
// resolver + fog term (`core/.../env/WaterFog.kt`,
// `app/.../world/Materials.kt:refog`,
// `app/.../world/EnvironmentRenderer.kt:update`,
// `app/.../world/WorldRenderer.kt:syncLights`,
// `materials/prim_blend.mat` + `materials/prim_lit_mask.mat`,
// landed remote main `06997212`, session 247), translated into
// macOS parameters. Pinned official viewer cf58687 (full
// cf5868712b8a6cad93f7bdca550206a318f6c7fa):
// `waterFogF.glsl` (144 lines),
// `LLSettingsVOWater::applySpecial` (`llsettingsvo.cpp:1063+`),
// `getModifiedWaterFogDensity` (`llsettingswater.cpp:378-401`),
// `cameraUnderWater` (`llviewercamera.cpp:700-721`),
// `DEFAULT_WATER_HEIGHT` (`indra_constants.h:158`).
//
// The viewer's fog is an eye-space computation (`waterPlane` in eye
// space, `pos` the eye-space fragment position). This port works in
// world space (Z up, the trunk's convention): the eye→fragment ray
// replaces the eye-space `pos`, the plane is `z = waterHeight`, and
// `waterPlane.w > 0` (eye above) becomes the ray–plane intersection
// while the eye-below case starts the ray at the eye — the same two
// branches as the viewer (`waterFogF.glsl:91`: `int_v =
// waterPlane.w > 0.0 ? view * waterPlane.w/es : vec3(0.0)`).
//
// Where the term lands (viewer-faithful): the viewer's
// `applySkyAndWaterFog` is called ONLY in the alpha/blend passes
// (`fullbrightF.glsl:92` IS_ALPHA, `materialF.glsl:419` BLEND,
// `alphaF.glsl:305`, `pbralphaF.glsl:214`,
// `pbrmetallicroughnessF.glsl:318` ALPHA_BLEND) — never on the
// opaque lit path, whose objects are fogged through the water
// surface's framebuffer sample (`waterF.glsl:282-283`). So the
// trunk fogs `prim_blend.mat` + `prim_lit_mask.mat` only;
// `prim_lit.mat` (opaque), `terrain.mat` and `prim.mat` get no
// term. Above-water fragments are unchanged (the viewer would run
// `atmosFragLighting` there; the trunk has no such term — E-2
// CLOSED). Shoreline/depth fade is CLOSED as a non-gap
// (`SHORELINE_FADE` never defined, fade = 1).
//
// This file is the macOS lit-material model at the stage the shell
// is at: there is NO Filament engine in the shell yet (no world
// view, no `Engine`, no `MaterialInstance`) and no `.mat` files in
// this repo, so the term lands here as the pure resolver
// (`MacWaterFog`, Double — the `WaterFog.kt` half), the per-fragment
// functions (`macWaterFogUnlit` for the blend path,
// `macWaterFogPostLighting` for the masked lit `postLighting` hook
// — the `.mat` halves), the parameter builder
// (`macWaterFogParams`, the `EnvironmentRenderer.update` half) and
// the per-session binding holder (`MacWaterFogMaterials`, driven
// through the `MacWaterFogBackend` protocol the world view
// implements against its blend + masked-lit material instances).
// The `.mat` sources (`prim_blend.mat` / `prim_lit_mask.mat` with
// this term, verbatim GLSL — the shader language is the same on
// Metal) land with the world-view chunk, which owns the Filament
// material build; the doc (`docs/WATER-FOG-MACOS.md`) carries the
// exact term text to pin against. Do NOT claim a material parity
// the shell cannot execute yet: no `.mat` has been compiled here
// (no matc, no Filament engine), and no live fog leg has run.
//
// macOS parameters (translation, never an iOS copy):
// - The binding is per-SESSION, not per-window: one fog parameter
//   set per session, shared by every world-view window of that
//   session (the same single-set shape as
//   `PunctualLightSessionAdapter`'s faded set and
//   `MacFilamentLightSync`). One driving camera per frame (the
//   active/focused world view); the multi-window multi-camera
//   selection is a follow-up, not silently modelled.
// - The world view drives `refog` once per rendered frame
//   (CVDisplayLink dt once it lands), from the session adapter's
//   per-frame call — the same once-per-frame rule as the light
//   sync and `reproject`: a new material instance starts with
//   the material defaults until the next frame's call, so the lag
//   is at most one frame. The eye position is the LIVE camera
//   (keyboard-first camera moves re-fog immediately); the
//   ~1/s environment cadence only refreshes the water settings,
//   never the eye.
// - The fog has no unbind: the five uniforms are always defined
//   (defaults from `Env.DEFAULT_WATER`); above water the plane
//   gate returns the fragment unchanged, so there is nothing to
//   clear on logout — `reset()` only drops the holder's stored
//   copy (teardown destroys the backend's instances itself).
//
// Honest limits (carried from the Android chunk, session 247):
// - No `gUnderWaterProgram` surface variant and no PBR glint
//   (`blurMultiplier` → roughness, incl. the ×2 bind) — still
//   open after E-4, NOT mirrored here (pending, not landed).
// - Open flag: the `postLighting` hook's order vs
//   `postLightingColor` (the s246 projector term) inside
//   Filament 1.53.4 is not pinned — a textured spot shining on
//   an underwater masked face may escape the fog.
// - The trunk camera may sit exactly at the plane: the viewer's
//   `updateCameraLocation` keeps the camera 0.2 m
//   (`MIN_DIST_TO_WATER`) above/below the surface — NOT ported.
// - A zero-length eye→fragment ray is undefined (the trunk
//   divides by the ray length with no guard, as does the
//   shader's `normalize`); the caller never passes eye == frag.
// - On-screen look unverified (no device). Live OpenSim proof
//   unattempted.
//
// FIRST XCODE BUILD pins (world-view chunk, not this one):
// - Confirm the `MacWaterFogBackend` spellings against the real
//   Filament `MaterialInstance` (`setParameter` for each of the
//   five uniforms) and the `.mat` parameter blocks against the
//   term text in the doc.
// - The fog colour arrives sRGB as parsed and is linearised
//   in-shader (`srgbToLinear`, as the viewer does); the Swift
//   per-fragment functions take the sRGB colour in `params`
//   and linearise it themselves — the decode is a `.mat`-text
//   pin, not a second Swift one.

/// The sRGB→linear EOTF, per channel (`DynamicSH.srgbToLinear`,
/// `srgbF.glsl:26-42`): `c / 12.92` at or below 0.04045, else
/// `((c + 0.055) / 1.055)^2.4`. The fog colour is linearised with
/// it, exactly as the viewer does (`waterFogF.glsl:73`,
/// `srgb_to_linear(kc.rgb)`).
func macSrgbToLinear(_ c: Double) -> Double {
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
}

/// The water-fog resolver — the `WaterFog.kt` half, in Double
/// (the trunk's precision), world space (Z up).
enum MacWaterFog {
    /// The viewer's F constant (`waterFogF.glsl:111`, `F = 0.98`).
    static let fogF: Double = 0.98
    /// `WATER_FOG_LIGHT_CLAMP` (`llsettingsvo.h:149`, defined
    /// `llsettingsvo.cpp:916`).
    static let waterFogLightClamp: Double = 0.3
    /// `DEFAULT_WATER_HEIGHT` (`indra_constants.h:158`).
    static let defaultWaterHeight: Double = 20.0
    /// `Env.DEFAULT_WATER.fogColor` — sRGB as parsed.
    static let defaultFogColor = SIMD3<Double>(0.0156, 0.149, 0.2509)
    /// `Env.DEFAULT_WATER.fogDensity`.
    static let defaultFogDensity: Double = 2.0
    /// `Env.DEFAULT_WATER.fogMod`.
    static let defaultFogMod: Double = 0.25

    /// Camera-below-water detection (`cameraUnderWater`,
    /// `llviewercamera.cpp:700-721`): mirror pass or no region →
    /// false in the viewer; otherwise `origin.z <
    /// region->getWaterHeight()`. The trunk has no mirror pass, so
    /// this is just the height comparison — strictly below: the
    /// camera exactly at the plane is NOT under water.
    static func cameraUnderWater(eyeZ: Double, waterHeight: Double) -> Bool {
        eyeZ < waterHeight
    }

    /// `getModifiedWaterFogDensity` (`llsettingswater.cpp:378-401`):
    /// above water the raw density is returned unchanged; only
    /// when underwater AND `fogMod > 0` does it modify — the
    /// modifier is clamped to [0, 10] (:384), the density is set
    /// to 1.0 if it is negative and the modifier is non-integer
    /// (:394, BUG-233797/233798), then `density = pow(density,
    /// fogMod)` (:398).
    static func modifiedWaterFogDensity(density: Double, fogMod: Double, underwater: Bool) -> Double {
        guard underwater, fogMod > 0 else { return density }
        let mod = min(max(fogMod, 0.0), 10.0)
        var d = density
        if d < 0, mod.truncatingRemainder(dividingBy: 1.0) != 0 { d = 1.0 }
        return pow(d, mod)
    }

    /// `waterFogKS = 1 / max(light_dir.z, 0.3)`
    /// (`llsettingsvo.cpp:1123`).
    static func waterFogKS(lightDirZ: Double) -> Double {
        1.0 / max(lightDirZ, waterFogLightClamp)
    }

    /// The fog for one fragment: the linear fog colour scaled by
    /// L, and the D attenuation.
    struct Fog {
        /// Linear fog colour × L.
        var rgb: SIMD3<Double>
        /// D — the caller multiplies the fragment colour by this.
        var alpha: Double
    }

    /// `getWaterFogViewNoClip`, ported to world space
    /// (`waterFogF.glsl:40-73`). `fragPos`/`eyePos` are
    /// world-space positions (Z up); `density` is the (already
    /// modified) fog density; `ks` is `waterFogKS`; `fogColor`
    /// is the parsed sRGB fog colour — it is linearised here,
    /// exactly as the viewer does (`srgb_to_linear(kc.rgb)` at
    /// :73). Returns the linear fog colour times L, and D — the
    /// caller multiplies the fragment colour by D and adds the
    /// fog rgb (`applyWaterFogViewLinearNoClip` :94-100).
    ///
    /// World-space reading of the eye-space original: `view =
    /// normalize(pos)` is the eye→fragment ray; `es =
    /// -(dot(view, waterPlane.xyz))` is `-view.z` for the world
    /// up normal; `e0 = max(-waterPlane.w, 0)` is the eye depth
    /// below the surface, `max(waterHeight - eyeZ, 0)`; `int_v`
    /// is the ray–plane intersection when the eye is above, the
    /// eye itself when below; `depth` is the length from that
    /// entry point to the fragment and `l = max(depth, 0.1)`.
    static func waterFogViewNoClip(
        fragPos: SIMD3<Double>,
        eyePos: SIMD3<Double>,
        waterHeight: Double,
        density: Double,
        ks: Double,
        fogColor: SIMD3<Double>
    ) -> Fog {
        let view = simd_normalize(fragPos - eyePos)
        let es = -view.z
        let e0 = max(waterHeight - eyePos.z, 0.0)
        let intV: SIMD3<Double>
        if eyePos.z < waterHeight {
            intV = eyePos
        } else {
            intV = eyePos + view * ((waterHeight - eyePos.z) / view.z)
        }
        let depth = simd_length(fragPos - intV)
        let l = max(depth, 0.1)
        let kd = density
        let f = fogF
        let t1 = -kd * pow(f, ks * e0)
        let t2 = kd + ks * es
        let t3 = pow(f, t2 * l) - 1.0
        let light = pow(min(t1 / t2 * t3, 1.0), 1.0 / 1.7)
        let d = pow(f, l * kd)
        let linear = SIMD3<Double>(
            macSrgbToLinear(fogColor.x),
            macSrgbToLinear(fogColor.y),
            macSrgbToLinear(fogColor.z))
        return Fog(rgb: linear * light, alpha: d)
    }

    /// `applyWaterFogViewLinear` (`waterFogF.glsl:103-110`): a
    /// fragment above the water plane is returned unchanged;
    /// below it the NoClip fog applies (`color.rgb *= D;
    /// color.rgb += fogLinear * L`). `color` is the fragment
    /// colour in the caller's working space; the fog rgb is
    /// linear, as the viewer computes it. A fragment exactly at
    /// the plane is NOT above it, so the fog applies.
    static func applyWaterFog(
        color: SIMD3<Double>,
        fragPos: SIMD3<Double>,
        eyePos: SIMD3<Double>,
        waterHeight: Double,
        density: Double,
        ks: Double,
        fogColor: SIMD3<Double>
    ) -> SIMD3<Double> {
        guard fragPos.z <= waterHeight else { return color }
        let fog = waterFogViewNoClip(
            fragPos: fragPos, eyePos: eyePos, waterHeight: waterHeight,
            density: density, ks: ks, fogColor: fogColor)
        return color * fog.alpha + fog.rgb
    }
}

/// The five water-fog uniforms of the fogged materials
/// (`prim_blend.mat` + `prim_lit_mask.mat`), as one value — the
/// `Materials.refog` parameter push, in Swift form. `fogColor`
/// is the parsed sRGB colour (the shaders linearise it, as the
/// viewer does); `density` is already modified for the
/// underwater state by the builder below; `ks` is
/// `1 / max(lightDir.z, 0.3)`; `eyePos` is the LIVE camera,
/// pushed per frame.
struct MacWaterFogParams: Equatable {
    /// `uWaterFogColor` — sRGB as parsed from the water settings.
    var fogColor: SIMD3<Float>
    /// `uWaterFogDensity` — already modified underwater.
    var density: Float
    /// `uWaterFogKS` — `1 / max(lightDir.z, 0.3)`.
    var ks: Float
    /// `uWaterHeight` — region water height.
    var waterHeight: Float
    /// `uEyePos` — the live camera, world space (Z up).
    var eyePos: SIMD3<Float>

    /// The `Env.DEFAULT_WATER` params with the camera at the
    /// origin — the value before the first environment sync.
    static let `default` = MacWaterFogParams(
        fogColor: SIMD3<Float>(
            Float(MacWaterFog.defaultFogColor.x),
            Float(MacWaterFog.defaultFogColor.y),
            Float(MacWaterFog.defaultFogColor.z)),
        density: Float(MacWaterFog.defaultFogDensity),
        ks: 1.0 / 0.85,
        waterHeight: Float(MacWaterFog.defaultWaterHeight),
        eyePos: .zero)
}

/// Build the per-frame fog params — the
/// `EnvironmentRenderer.update` half (`:346-350`): the
/// per-sync fog uniforms for the alpha-path materials
/// (`prim_blend.mat` + `prim_lit_mask.mat`, via
/// `Materials.refog`). The density is modified for the
/// underwater state here — the viewer's
/// `getModifiedWaterFogDensity`, applied in
/// `LLSettingsVOWater::applySpecial`
/// (`llsettingsvo.cpp:1130-1131`) — and the eye position
/// itself is pushed per frame by `refog`, so the fog tracks
/// the live camera rather than the ~1/s sync cadence.
func macWaterFogParams(
    fogColor: SIMD3<Double>,
    fogDensity: Double,
    fogMod: Double,
    lightDirZ: Double,
    eyePos: SIMD3<Double>,
    waterHeight: Double
) -> MacWaterFogParams {
    let eyeBelow = MacWaterFog.cameraUnderWater(eyeZ: eyePos.z, waterHeight: waterHeight)
    return MacWaterFogParams(
        fogColor: SIMD3<Float>(Float(fogColor.x), Float(fogColor.y), Float(fogColor.z)),
        density: Float(MacWaterFog.modifiedWaterFogDensity(density: fogDensity, fogMod: fogMod, underwater: eyeBelow)),
        ks: Float(MacWaterFog.waterFogKS(lightDirZ: lightDirZ)),
        waterHeight: Float(waterHeight),
        eyePos: SIMD3<Float>(Float(eyePos.x), Float(eyePos.y), Float(eyePos.z)))
}

// MARK: - Per-fragment fog (the .mat halves, Float precision)

/// The NoClip core (`waterFogF.glsl:40-73`) shared by both
/// fogged materials — the same five lines in `prim_blend.mat`
/// and `prim_lit_mask.mat`. Returns (L, D): L scales the
/// linear fog colour, D attenuates the fragment colour.
/// The ray–plane entry follows the shader form: the
/// denominator is clamped (`min(view.z, -1e-6)`) so the
/// below-eye branch — where `t` is discarded by the mix —
/// can never divide by zero; the `<=` matches GLSL
/// `step(eyePos.z, waterHeight)` (1.0 when the eye is at or
/// below the plane).
private func macWaterFogNoClip(
    fragPos: SIMD3<Float>,
    eyePos: SIMD3<Float>,
    waterHeight: Float,
    density: Float,
    ks: Float
) -> (light: Float, attenuation: Float) {
    let view = simd_normalize(fragPos - eyePos)
    let es = -view.z
    let e0 = max(waterHeight - eyePos.z, 0)
    let t = (waterHeight - eyePos.z) / min(view.z, -1e-6)
    let intV = eyePos.z <= waterHeight ? eyePos : eyePos + view * t
    let depth = simd_length(fragPos - intV)
    let l = max(depth, 0.1)
    let kd = density
    let t1 = -kd * pow(Float(0.98), ks * e0)
    let t2 = kd + ks * es
    let t3 = pow(Float(0.98), t2 * l) - 1.0
    let light = pow(min(t1 / t2 * t3, 1.0), 1.0 / 1.7)
    let attenuation = pow(Float(0.98), l * kd)
    return (light, attenuation)
}

/// The `prim_blend.mat` fog term (`waterFog`, the unlit
/// transparent path): the fragment colour here is
/// display-encoded (the hand-rolled model gamma-encodes with
/// pow 1/2.2), so the fog runs on the 2.2-linearised colour
/// and re-encodes — the same gamma pair the material already
/// uses, not the viewer's exact sRGB EOTF (a trunk
/// adaptation). A fragment above the plane is returned
/// unchanged. `color` is the final lit colour BEFORE the fog
/// (`finalColor` in the shader).
func macWaterFogUnlit(color: SIMD3<Float>, fragPos: SIMD3<Float>, params: MacWaterFogParams) -> SIMD3<Float> {
    guard fragPos.z <= params.waterHeight else { return color }
    let (light, attenuation) = macWaterFogNoClip(
        fragPos: fragPos, eyePos: params.eyePos,
        waterHeight: params.waterHeight, density: params.density, ks: params.ks)
    let linearFog = SIMD3<Float>(
        Float(macSrgbToLinear(Double(params.fogColor.x))),
        Float(macSrgbToLinear(Double(params.fogColor.y))),
        Float(macSrgbToLinear(Double(params.fogColor.z))))
    var lin = SIMD3<Float>(pow(color.x, 2.2), pow(color.y, 2.2), pow(color.z, 2.2))
    lin = lin * attenuation + linearFog * light
    return SIMD3<Float>(pow(lin.x, 1.0 / 2.2), pow(lin.y, 1.0 / 2.2), pow(lin.z, 1.0 / 2.2))
}

/// The `prim_lit_mask.mat` fog term (Filament's `postLighting`
/// hook — the fog multiplies the lit colour by D and adds the
/// linear fog colour × L, which `postLightingColor` (additive
/// only) cannot express). The colour here is linear
/// pre-tone-mapping, so the viewer formula applies verbatim.
/// A fragment above the plane is returned unchanged.
/// Open flag (carried from the trunk): the hook's order vs
/// `postLightingColor` (the s246 projector term) inside
/// Filament 1.53.4 is not pinned — a textured spot shining on
/// an underwater masked face may escape the fog.
func macWaterFogPostLighting(color: SIMD3<Float>, fragPos: SIMD3<Float>, params: MacWaterFogParams) -> SIMD3<Float> {
    guard fragPos.z <= params.waterHeight else { return color }
    let (light, attenuation) = macWaterFogNoClip(
        fragPos: fragPos, eyePos: params.eyePos,
        waterHeight: params.waterHeight, density: params.density, ks: params.ks)
    let linearFog = SIMD3<Float>(
        Float(macSrgbToLinear(Double(params.fogColor.x))),
        Float(macSrgbToLinear(Double(params.fogColor.y))),
        Float(macSrgbToLinear(Double(params.fogColor.z))))
    return color * attenuation + linearFog * light
}

// MARK: - Material binding (refog seam)

/// The world view's side of the fog bind: the seam
/// `Materials.refog` drives. The world view implements this
/// against its blend + masked-lit material instances (one call
/// covers both, as the trunk's loop over the `true|`-keyed
/// `instances` + `litMaskedInstances` does); the opaque lit,
/// opaque unlit and terrain instances take NO fog uniforms —
/// setting a parameter a material does not declare would spam
/// Filament's log every frame, and the viewer fogs no opaque
/// object directly. Until the world view lands, the binding is
/// computed and verified, never executed.
protocol MacWaterFogBackend: AnyObject {
    /// Push the five fog uniforms into every blend +
    /// masked-lit material instance.
    func applyWaterFog(params: MacWaterFogParams)
}

/// The current fog binding for the session's fogged
/// materials — the `Materials` half of the fog pass, in Swift
/// form. Per-SESSION, not per-window (the same single-set
/// shape as the light sync); the world view drives `refog`
/// once per rendered frame from the adapter's per-frame call,
/// with the LIVE eye position. Instances created after a call
/// start with the material defaults until the next frame's
/// call, so the lag is at most one frame (the same contract
/// as `reproject`).
final class MacWaterFogMaterials {
    /// The params currently bound into the fogged materials,
    /// or nil before the first frame's call. Exposed for
    /// inspection and the doc's test vectors.
    private(set) var currentParams: MacWaterFogParams?

    /// True once a frame's params have been pushed.
    var isBound: Bool { currentParams != nil }

    /// Push the per-sync fog parameters + the live eye position
    /// into every blend / masked-lit instance — the
    /// `Materials.refog` mirror.
    func refog(params: MacWaterFogParams, backend: MacWaterFogBackend) {
        currentParams = params
        backend.applyWaterFog(params: params)
    }

    /// Clear the stored binding without touching the backend's
    /// instances (logout / teardown — the backend destroys its
    /// instances itself). The fog needs no unbind push: the
    /// uniforms are always defined, and the plane gate leaves
    /// above-water fragments unchanged.
    func reset() {
        currentParams = nil
    }
}

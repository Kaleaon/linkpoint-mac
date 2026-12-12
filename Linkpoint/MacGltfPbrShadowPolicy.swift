import Foundation
import simd

// Mirror cycle 467 (macOS) — Android PR #121 glTF 2.0 PBR +
// Sun/Moon PCF shadows, translated to desktop Filament/Metal.
//
// Android source (read exactly via PAT): PR #121 feature
// 738da60bec156a6c8f8e36a5c28d9eff4d0ab29c, merge 08aa6ce9,
// 8 files +1100/-77 "Add glTF 2.0 PBR shaders and Sun/Moon PCF
// shadows to OpenGL ES renderer" (GlesShaderLibrary,
// GlesEnvironmentPasses, GlesWorldRenderer, GlesDrawList,
// GraphicsSettingsSection, RenderBackendProbe,
// GlesSceneDiagnostics, GlesEngineTest).
//
// Translation rule: the GLES/GLSL implementation never copies.
// No GLSL, no ES 2.0/3.0 tiering, no mobile .filamat. On macOS
// the PBR surface is the Filament prim_lit family compiled for
// desktop/Metal under the cycle-466 MacMaterialPrecompile
// contract (canonical .mat sources, matc 81, desktop/Metal
// only), and Sun/Moon shadows are Filament's 4-cascade CSM
// already resolved by SunShadow.swift (macSunCascades,
// macResolveSunShadowSplits/Options, macBlurHappySize,
// macSunShadowsEnabled) — credited, not redone. What this file
// pins is the shared behaviour PR #121 added around those
// engines: per-face PBR resolution/params, alpha routing, slot
// + KHR-transform handling, culling, the shadow capability /
// gating surface, and the GLES single-map PCF numbers recorded
// as the divergence record (Filament does its own PCF; the
// GLES bias/kernel values are NOT applied on Metal).
//
// Desktop parameters: mouse + keyboard, resizable multi-window
// (one material/shadow set shared by every window, sized from
// the focused view's backing pixels), menu-bar Settings pane,
// macOS sandbox. No Xcode here — UNVERIFIED-ON-APPLE.

// MARK: - PBR face parameters (GlesDrawList draw-item shape)

/// The four glTF texture slots PR #121 carries per face, each
/// with its own KHR_texture_transform.
enum MacPbrSlot467 {
    case baseColor
    case normal
    case metallicRoughness
    case emissive
}

/// Per-face resolved PBR parameters — the macOS form of the
/// fields PR #121 added to `GlesDrawItem`, with the same
/// defaults: not PBR, metallic 0, roughness 0.85, emissive
/// black, single-sided, no slot maps, no KHR transforms.
/// Texture identity stays with the lit-instance key
/// (`MacLitFaceParameters`, LitMaterial.swift); this struct
/// carries presence + factors + transforms only.
struct MacGltfPbrFace467: Equatable {
    var isPbr: Bool = false
    var metallic: Float = 0
    var roughness: Float = 0.85
    var emissive: SIMD3<Float> = SIMD3<Float>(0, 0, 0)
    var doubleSided: Bool = false
    var hasNormalMap: Bool = false
    var hasMetallicRoughnessMap: Bool = false
    var hasEmissiveMap: Bool = false
    var baseTransform: MacUVTransform? = nil
    var normalTransform: MacUVTransform? = nil
    var metallicRoughnessTransform: MacUVTransform? = nil
    var emissiveTransform: MacUVTransform? = nil

    /// The KHR transform for a slot, nil when the material
    /// carries none for it.
    func transform(for slot: MacPbrSlot467) -> MacUVTransform? {
        switch slot {
        case .baseColor: return baseTransform
        case .normal: return normalTransform
        case .metallicRoughness: return metallicRoughnessTransform
        case .emissive: return emissiveTransform
        }
    }
}

// MARK: - Resolution (GlesWorldRenderer + RenderBackendProbe)

/// Whether a face attempts PBR resolution this frame, and
/// whether its material fetch is still pending (the frame
/// keeps rendering and retries — PR #121 sets
/// `anyPendingTextures` rather than blocking).
struct MacPbrResolution467: Equatable {
    var attemptsResolve: Bool
    var pendingFetch: Bool
}

/// PR #121 resolves a face only when it carries a material id
/// (non-null) or a material override; the fetcher is wired
/// through the backend probe (`materialFetcher =
/// materialFetcher`, both renderer constructions) and into
/// predictive preload (`peekMaterial`). A material-id face
/// whose fetch has neither landed nor failed is pending; an
/// override-only face never pends on a fetch.
func macPbrResolution467(
    hasMaterialID: Bool,
    hasOverride: Bool,
    fetched: Bool,
    fetchFailed: Bool
) -> MacPbrResolution467 {
    guard hasMaterialID || hasOverride else {
        return MacPbrResolution467(
            attemptsResolve: false, pendingFetch: false)
    }
    return MacPbrResolution467(
        attemptsResolve: true,
        pendingFetch: hasMaterialID && !fetched && !fetchFailed)
}

/// Diagnostics surface (GlesSceneDiagnostics): the applied
/// PBR alpha mode's name, nil for a non-PBR face — PR #121
/// replaced the hard-coded nil with the resolved value.
func macPbrAlphaModeName467(_ mode: MacAlphaMode?) -> String? {
    switch mode {
    case .opaque: return "OPAQUE"
    case .mask: return "MASK"
    case .blend: return "BLEND"
    case nil: return nil
    }
}

// MARK: - Alpha routing + colour (GlesWorldRenderer)

/// The queue decision for one face.
struct MacPbrAlphaRoute467: Equatable {
    var isTransparent: Bool
    var alphaCutoff: Float
    /// Alpha after the base-colour multiply, clamped 0...1.
    var alpha: Float
    /// Alpha handed to the draw: OPAQUE forces 1.
    var effectiveAlpha: Float
}

/// PR #121 alpha routing for a resolved PBR face: face alpha
/// is multiplied by the material base-colour alpha (clamped);
/// OPAQUE stays in the opaque queue with no cutoff and
/// effective alpha 1, MASK stays opaque with the material's
/// alphaCutoff, BLEND goes to the transparent queue with no
/// cutoff. Non-PBR faces keep the legacy BoM/alpha rule
/// (GraphicsQualitySettings.swift) — not restated here.
func macPbrAlphaRoute467(
    mode: MacAlphaMode,
    materialAlphaCutoff: Float,
    rawAlpha: Float,
    baseColorAlpha: Float
) -> MacPbrAlphaRoute467 {
    let alpha = Swift.min(
        Swift.max(rawAlpha * baseColorAlpha, 0), 1)
    switch mode {
    case .opaque:
        return MacPbrAlphaRoute467(
            isTransparent: false, alphaCutoff: 0,
            alpha: alpha, effectiveAlpha: 1)
    case .mask:
        return MacPbrAlphaRoute467(
            isTransparent: false,
            alphaCutoff: materialAlphaCutoff,
            alpha: alpha, effectiveAlpha: alpha)
    case .blend:
        return MacPbrAlphaRoute467(
            isTransparent: true, alphaCutoff: 0,
            alpha: alpha, effectiveAlpha: alpha)
    }
}

/// Face colour for a PBR face: TE colour multiplied by the
/// material base colour, component-wise. The jelly
/// (placeholder) colour (0.55, 0.62, 0.72) wins over both,
/// and a jelly face is never PBR: `isPbr` false, emissive
/// zeroed, slot textures suppressed (see slot gate below).
let macPbrJellyColor467 = SIMD3<Float>(0.55, 0.62, 0.72)

func macPbrFaceColor467(
    teColor: SIMD3<Float>,
    baseColor: SIMD3<Float>,
    isJelly: Bool
) -> SIMD3<Float> {
    if isJelly { return macPbrJellyColor467 }
    return teColor * baseColor
}

func macPbrIsPbr467(resolved: Bool, isJelly: Bool) -> Bool {
    resolved && !isJelly
}

// MARK: - Slot loading + binding

/// Slot textures (normal / metallic-roughness / emissive)
/// load only for a resolved PBR face that is not jelly.
/// Android additionally gates on ES 3.0; Metal has no such
/// tier, so the desktop gate is exactly these two conditions.
/// Avatar-owned faces resolve each slot id through the
/// appearance resolver first (PR #121, all three slots).
func macPbrSlotLoads467(isPbr: Bool, isJelly: Bool) -> Bool {
    isPbr && !isJelly
}

/// A missing slot map binds the white texture and clears its
/// map flag — the shader never samples an unbound slot. The
/// flag is what the material instance keys on.
func macPbrSlotFlag467(hasMap: Bool, textureBound: Bool) -> Bool {
    hasMap && textureBound
}

// MARK: - Shader-parameter semantics (Filament prim_lit inputs)
//
// PR #121's ES 3.0 fragment shader evaluates GGX/Schlick PBR
// by hand; on macOS Filament's prim_lit material owns the
// BRDF. The parameter semantics feeding it are shared and
// pinned here; the GLES-only tuning (direct-light scale 2.2,
// gamma 1/2.2 output, hemisphere ambient mixes) is recorded
// in the divergence record below and never applied on Metal.

/// Metallic factor clamp: 0...1.
func macPbrClampedMetallic467(_ metallic: Float) -> Float {
    Swift.min(Swift.max(metallic, 0), 1)
}

/// Roughness factor clamp: 0.04...1 (the glTF floor PR #121
/// applies before the GGX alpha).
func macPbrClampedRoughness467(_ roughness: Float) -> Float {
    Swift.min(Swift.max(roughness, 0.04), 1)
}

/// Metallic-roughness map combine: occlusion is the R
/// channel, roughness is G times the roughness factor,
/// metallic is B times the metallic factor, each then
/// clamped as above. Without the map, occlusion is 1 and the
/// bare factors (clamped) stand.
struct MacPbrMetallicRoughness467: Equatable {
    var occlusion: Float
    var roughness: Float
    var metallic: Float
}

func macPbrCombineMetallicRoughness467(
    mapSample: SIMD3<Float>?,
    metallicFactor: Float,
    roughnessFactor: Float
) -> MacPbrMetallicRoughness467 {
    guard let sample = mapSample else {
        return MacPbrMetallicRoughness467(
            occlusion: 1,
            roughness: macPbrClampedRoughness467(roughnessFactor),
            metallic: macPbrClampedMetallic467(metallicFactor))
    }
    return MacPbrMetallicRoughness467(
        occlusion: sample.x,
        roughness: macPbrClampedRoughness467(
            sample.y * roughnessFactor),
        metallic: macPbrClampedMetallic467(
            sample.z * metallicFactor))
}

/// sRGB-to-linear for one channel (IEC 61966-2-1 piecewise,
/// threshold 0.04045) — PR #121 linearises the emissive map
/// (and base colour) before lighting.
func macPbrSrgbToLinear467(_ c: Float) -> Float {
    c <= 0.04045 ? c / 12.92
        : pow((c + 0.055) / 1.055, 2.4)
}

/// Emissive term: the emissive factor, multiplied by the
/// linearised emissive-map sample when the map is present.
func macPbrEmissive467(
    factor: SIMD3<Float>,
    mapSample: SIMD3<Float>?
) -> SIMD3<Float> {
    guard let sample = mapSample else { return factor }
    return factor * SIMD3<Float>(
        macPbrSrgbToLinear467(sample.x),
        macPbrSrgbToLinear467(sample.y),
        macPbrSrgbToLinear467(sample.z))
}

/// Normal-map decode: tangent-space sample * 2 - 1, framed
/// by the derivative cotangent frame on GLES / Filament's
/// tangent frame on Metal; a double-sided back face flips
/// the geometric normal first (PR #121 `gl_FrontFacing`).
func macPbrDecodedNormal467(
    sample: SIMD3<Float>
) -> SIMD3<Float> {
    sample * 2 - SIMD3<Float>(1, 1, 1)
}

func macPbrGeometricNormalSign467(isFrontFacing: Bool) -> Float {
    isFrontFacing ? 1 : -1
}

/// KHR_texture_transform UV: scale, then rotate, then
/// offset — `uv * scale` rotated by (cos, sin) plus offset,
/// exactly PR #121's `khrUv`. The base-colour transform
/// applies only on the PBR path; slot transforms apply when
/// their map is present. A nil transform is identity.
func macPbrKhrUv467(
    uv: SIMD2<Float>,
    transform: MacUVTransform?
) -> SIMD2<Float> {
    guard let t = transform else { return uv }
    let scaled = SIMD2<Float>(uv.x * t.scaleU, uv.y * t.scaleV)
    let c = cos(t.rotation)
    let s = sin(t.rotation)
    return SIMD2<Float>(
        scaled.x * c - scaled.y * s + t.offsetU,
        scaled.x * s + scaled.y * c + t.offsetV)
}

/// The Filament materials the PBR surface renders through —
/// cycle-466 canonical set, desktop/Metal bundles. Masked
/// faces take the _mask variants (macLitVariant routing,
/// LitMaterial.swift); rigged faces the _skinned variants
/// (PR #121's RIGGED_MESH twin). No GLES program ids exist
/// on macOS.
let macPbrMaterialNames467 = [
    "prim_lit", "prim_lit_mask",
    "prim_lit_skinned", "prim_lit_skinned_mask",
]

// MARK: - Culling

/// Scene pass: back-face culling unless the pass is
/// transparent or the material is double-sided
/// (PR #121 `wantCull = !isTransparentPass && !doubleSided`).
func macPbrSceneCull467(
    isTransparentPass: Bool,
    doubleSided: Bool
) -> Bool {
    !isTransparentPass && !doubleSided
}

/// Shadow-depth pass: culling follows double-sided alone;
/// terrain casts uncullled. On macOS this is the Filament
/// shadow-caster material state, not a GL toggle.
func macPbrShadowCull467(doubleSided: Bool) -> Bool {
    !doubleSided
}

let macPbrTerrainShadowCull467 = false

// MARK: - Shadow capability surface (GraphicsSettingsSection)
//
// PR #121 gates the Lighting tab by backend: GLES 2.0 loses
// Sun/Moon entirely ("ES 3.0+" badge), GLES keeps single-map
// PCF but loses projectors ("Filament only" badge), Filament
// keeps everything. macOS is always the Filament/Metal leg:
// both shadow tiers enabled, no badges, no status pill, and
// the selected detail is the stored detail clamped 0...2.

struct MacShadowCapability467: Equatable {
    var sunMoonEnabled: Bool
    var projectorsEnabled: Bool
    var sunMoonSummary: String
    var projectorsSummary: String
    var sunMoonBadge: String?
    var projectorsBadge: String?
    var statusLine: String?

    /// The detail the UI shows selected: stored detail
    /// clamped 0...2 (desktop never degrades it).
    func effectiveSelectedDetail(rawDetail: Int) -> Int {
        Swift.min(Swift.max(rawDetail, 0), 2)
    }
}

let macShadowCapability467 = MacShadowCapability467(
    sunMoonEnabled: true,
    projectorsEnabled: true,
    sunMoonSummary:
        "4-cascade PCF directional Sun/Moon shadow maps",
    projectorsSummary:
        "Directional CSM + contact shadows + spot projectors",
    sunMoonBadge: nil,
    projectorsBadge: nil,
    statusLine: nil)

/// The three Lighting-tab options, detail value + label.
/// Option 0 is always enabled; 1/2 follow the capability.
let macShadowDetailOptions467: [(detail: Int, label: String)] = [
    (0, "None"),
    (1, "Sun / Moon"),
    (2, "Sun / Moon + Projectors"),
]

func macShadowOptionEnabled467(detail: Int) -> Bool {
    switch detail {
    case 0: return true
    case 1: return macShadowCapability467.sunMoonEnabled
    default: return macShadowCapability467.projectorsEnabled
    }
}

/// The shadow-map resolution-scale slider shows only when
/// the effective detail is at least 1 and Sun/Moon is
/// enabled (PR #121's slider gate).
func macShadowResolutionSliderVisible467(
    rawDetail: Int
) -> Bool {
    macShadowCapability467.effectiveSelectedDetail(
        rawDetail: rawDetail) >= 1
        && macShadowCapability467.sunMoonEnabled
}

// MARK: - Sun/Moon shadow pass gate + desktop tiers
//
// PR #121's GLES pass runs when: ES 3.0, shadowDetail >= 1
// (sunShadowsEnabled), battery saver off, depth program
// present, and the light direction is usable — length at
// least 1e-4 and normalised z above 0.03 (sun/moon below
// the horizon casts nothing). The desktop gate keeps the
// detail + light-shape conditions; the ES tier and the
// Android battery-saver kill do not exist on macOS (a
// laptop Low Power Mode flag is accepted for parity of
// shape, default off, and is a user pref, not an OS kill).

func macSunMoonShadowGate467(
    shadowDetail: Int,
    lowPowerSaverEnabled: Bool = false,
    lightDirection: SIMD3<Float>
) -> Bool {
    guard macSunShadowsEnabled(shadowDetail: shadowDetail),
          !lowPowerSaverEnabled else { return false }
    let length = simd_length(lightDirection)
    guard length >= 1e-4 else { return false }
    return lightDirection.z / length > 0.03
}

/// Desktop shadow tiers by detail: 0 none, 1 Sun/Moon CSM,
/// 2 CSM + contact shadows + spot projectors. Cascades are
/// the existing SunShadow.swift resolution (4), never the
/// GLES single map.
enum MacShadowTier467 {
    case none
    case sunMoonCsm
    case sunMoonCsmProjectors
}

func macShadowTier467(shadowDetail: Int) -> MacShadowTier467 {
    switch Swift.min(Swift.max(shadowDetail, 0), 2) {
    case 0: return .none
    case 1: return .sunMoonCsm
    default: return .sunMoonCsmProjectors
    }
}

/// Desktop shadow-map size: the existing resolver's square
/// size — max of macBlurHappySize over the focused view's
/// backing-pixel dimensions at the resolution scale. No
/// 2048 cap: a Retina multi-window desktop legitimately
/// exceeds the GLES clamp (recorded below); the scale pref
/// itself is clamped 0.5...1.5 by GraphicsQualitySettings.
func macShadowMapSize467(
    viewportWidth: Int,
    viewportHeight: Int,
    resolutionScale: Float
) -> Int {
    Swift.max(
        macBlurHappySize(x: viewportWidth, scale: resolutionScale),
        macBlurHappySize(x: viewportHeight, scale: resolutionScale))
}

/// Filament shadow bias starting point (SunShadow.swift
/// record): constantBias 0.001 world units, normalBias 1.0.
/// The viewer's RenderShadowBias/Offset and the GLES PCF
/// bias below are in other units and are not applied;
/// tuning is on-device.
let macShadowConstantBias467: Float = 0.001
let macShadowNormalBias467: Float = 1.0

// MARK: - GLES divergence record (PR #121, not applied)
//
// Recorded so the numbers are a lookup, not a re-derivation,
// and so a future GLES-parity question has the exact values.
// None of these drive the Metal path.

enum MacGlesPbrShadowRecord467 {
    /// Single directional map, orthographic half-extent 48 m
    /// around the camera focus, light distance 96 m, near 2,
    /// far 240 (2.5x light distance), texel-snapped light
    /// view, polygon offset (2.0, 4.0), depth24 with depth16
    /// fallback, nearest/clamp sampling, no compare mode.
    static let halfExtent: Float = 48
    static let lightDistance: Float = 96
    static let nearPlane: Float = 2
    static let farPlane: Float = 240
    static let polygonOffsetFactor: Float = 2.0
    static let polygonOffsetUnits: Float = 4.0
    /// Up vector switches to +Y when |dirZ| > 0.96.
    static let upSwitchAbsDirZ: Float = 0.96
    /// Map size: base dimension = viewport max clamped
    /// 512...2048, blurHappySize(base, scale) clamped
    /// 256...2048.
    static let baseDimMin = 512
    static let baseDimMax = 2048
    static let mapSizeMin = 256
    static let mapSizeMax = 2048
    /// PCF: 4 taps at (+/-0.5, +/-0.5) texel, slope bias
    /// max(0.0025 * (1 - ndl), 0.0025 * 0.35), strength
    /// 0.68, edge fade smoothstep(0.85, 1.0), outside the
    /// frustum or disabled = fully lit.
    static let pcfTapCount = 4
    static let pcfTapOffsetTexels: Float = 0.5
    static let pcfBias: Float = 0.0025
    static let pcfBiasFloorFraction: Float = 0.35
    static let pcfStrength: Float = 0.68
    static let pcfEdgeFadeStart: Float = 0.85
    /// GLES PBR tuning not carried to Metal: direct-light
    /// scale 2.2, gamma 1/2.2 output, F0 dielectric 0.04
    /// (Filament's own), roughness floor 0.04 (kept above).
    static let directLightScale: Float = 2.2
    static let dielectricF0: Float = 0.04

    /// The GLES map-size formula, for the record.
    static func mapSize(
        viewportWidth: Int,
        viewportHeight: Int,
        resolutionScale: Float
    ) -> Int {
        let base = Swift.min(
            Swift.max(
                Swift.max(viewportWidth, viewportHeight),
                baseDimMin),
            baseDimMax)
        let sized = macBlurHappySize(
            x: base, scale: resolutionScale)
        return Swift.min(
            Swift.max(sized, mapSizeMin), mapSizeMax)
    }

    /// The GLES PCF slope bias, for the record.
    static func pcfSlopeBias(ndl: Float) -> Float {
        Swift.max(
            pcfBias * (1 - ndl), pcfBias * pcfBiasFloorFraction)
    }
}

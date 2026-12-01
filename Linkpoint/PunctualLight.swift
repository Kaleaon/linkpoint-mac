import Foundation
import simd

/// Punctual (local) lights (design §6, E-3) as the macOS shell holds
/// them — a framework-free Swift mirror of the Android trunk's
/// `LightParams` / `LightImageParams`
/// (`core/src/main/kotlin/app/linkpoint/core/scene/LightParams.kt`,
/// 269 lines, landed remote main `e6774594`), which is itself the
/// decode + nearby-selection half of E-3. There is NO base-side
/// export for this yet: the decode lives in the Android trunk core,
/// not in linkpoint-base commonMain, and base `SimObject`
/// (`src/commonMain/kotlin/app/linkpoint/core/scene/Objects.kt:73-74`)
/// carries only `hasLight` (a render-cost flag), not the decoded
/// params. This file mirrors the Android surface so the macOS
/// renderer chunk has the same numbers to work from; the live
/// wiring that feeds it from the session's object updates is
/// `PunctualLightSessionAdapter.swift`, and the base export that
/// wiring needs is recorded as the open item there.
///
/// A light is an ExtraParams entry in ObjectUpdate, not a separate
/// field: `PARAMS_LIGHT = 0x20` (16 bytes) and
/// `PARAMS_LIGHT_IMAGE = 0x40` (28 bytes) — `llprimitive.h:194,198`;
/// `isValid` requires exactly those sizes
/// (`llprimitive.cpp:3180-3223`).
///
/// Wire layout of PARAMS_LIGHT (`LLLightParams::pack`,
/// `llprimitive.cpp:3248-3263`): colour as 4×U8 (LLColor4U — linear
/// colour, alpha = intensity; there is NO separate intensity
/// field), then radius, CUTOFF, falloff as little-endian F32 —
/// note the order is radius, cutoff, falloff, not radius, falloff,
/// cutoff. `unpack` (`:3267-3300`) reads the same order and routes
/// every scalar through its setter, so wire values ARE clamped to
/// the MIN/MAX bounds on receipt (radius 0/20, falloff 0/2, cutoff
/// 0/180); this parser mirrors that clamping.
///
/// Two default layers, do not conflate: the `LLLightParams`
/// constructor defaults (white, intensity 1, radius 10, falloff
/// 0.75, cutoff 0 — `llprimitive.cpp:3230-3245`) and the
/// `LIGHT_DEFAULT_*` constants (radius 5, falloff 1, cutoff 0 —
/// `llprimitive.cpp:138-154`), which are the Build-floater
/// initial values.
///
/// PARAMS_LIGHT_IMAGE (`LLLightImageParams::pack/unpack`,
/// `llprimitive.cpp:4119-4144`): projection-texture UUID
/// (most-significant byte first) followed by (fov, focus,
/// ambiance) as little-endian F32. Constructor default mParams =
/// (π/2, 0, 0) (`:4108-4116`). A light is a spot iff it has a
/// projection texture (`isLightSpotlight` =
/// `mLightTexture.notNull()`).
///
/// Traps NOT to copy (all corrected by the Android session-228
/// direct raw read of pinned official viewer `cf58687`):
/// the 6-cap is non-deferred-only; radius ≤ 0 does NOT exclude a
/// light; `mCutoff` is packed/stored but has NO renderer caller
/// (the forward path hard-codes SpotCutoff 90).
///
/// No Filament light entities are created here — decode +
/// selection only, exactly like the Android chunk. The renderer
/// remainder (Filament point/spot light entities, the candela
/// calibration, the resolve + sync model) landed in mirror
/// cycle 19: `FilamentLights.swift` +
/// `docs/FILAMENT-LIGHTS-MACOS.md`.

/// ExtraParams type for the 16-byte light block (`llprimitive.h:194`).
let macParamsLight: UInt16 = 0x20
/// ExtraParams type for the 28-byte projection block (`llprimitive.h:198`).
let macParamsLightImage: UInt16 = 0x40

/// `LLLightParams` MIN/MAX/DEFAULT bounds (`llprimitive.cpp:138-154`).
let macLightMinRadius: Float = 0
let macLightDefaultRadius: Float = 5
let macLightMaxRadius: Float = 20
let macLightMinFalloff: Float = 0
let macLightDefaultFalloff: Float = 1
let macLightMaxFalloff: Float = 2
let macLightMinCutoff: Float = 0
let macLightDefaultCutoff: Float = 0
let macLightMaxCutoff: Float = 180

/// Closest-lights cap, non-deferred mode only (`pipeline.cpp:10356`).
let macMaxLocalLights = 6
/// Candidate gate (`pipeline.cpp:10345`, `RenderLocalLightCount` default).
let macLocalLightCountDefault = 256
/// Falloff multiplier passed to the shaders in deferred mode (pipeline.cpp const).
let macDeferredLightFalloff: Float = 0.5
/// Deferred light-size scale: size = radius × 1.5 (forward path: × 1.0).
let macDeferredLightSizeScale: Float = 1.5
/// Intensity below which `calc_light_dist` excludes the light (`pipeline.cpp:10286`).
let macLightMinIntensity: Float = 0.001

// MARK: - Little-endian F32 / UUID wire helpers

func macReadF32LE(_ data: [UInt8], _ offset: Int) -> Float {
    let bits = UInt32(data[offset])
        | (UInt32(data[offset + 1]) << 8)
        | (UInt32(data[offset + 2]) << 16)
        | (UInt32(data[offset + 3]) << 24)
    return Float(bitPattern: bits)
}

func macWriteF32LE(_ out: inout [UInt8], _ offset: Int, _ value: Float) {
    let bits = value.bitPattern
    out[offset] = UInt8(bits & 0xFF)
    out[offset + 1] = UInt8((bits >> 8) & 0xFF)
    out[offset + 2] = UInt8((bits >> 16) & 0xFF)
    out[offset + 3] = UInt8((bits >> 24) & 0xFF)
}

func macReadUUID(_ data: [UInt8], _ offset: Int) -> UUID {
    // Most-significant byte first, as the viewer packs it.
    let bytes = (0..<16).map { data[offset + $0] }
    return UUID(uuid: (
        bytes[0], bytes[1], bytes[2], bytes[3],
        bytes[4], bytes[5], bytes[6], bytes[7],
        bytes[8], bytes[9], bytes[10], bytes[11],
        bytes[12], bytes[13], bytes[14], bytes[15]
    ))
}

func macWriteUUID(_ out: inout [UInt8], _ offset: Int, _ id: UUID) {
    let b = withUnsafeBytes(of: id.uuid) { Array($0) }
    for i in 0..<16 { out[offset + i] = b[i] }
}

// MARK: - Light params

/// One punctual light's parameters (design §6, E-3). Mirrors
/// Android `LightParams` (`LightParams.kt:106-148`) field for field.
struct MacLightParams: Equatable {
    /// Linear colour, 0...1 (wire: U8 channel / 255).
    var colorR: Float
    var colorG: Float
    var colorB: Float
    /// Colour alpha = intensity (viewer: no separate intensity field).
    var intensity: Float
    var radius: Float
    var falloff: Float
    var cutoff: Float

    /// `LLLightParams` constructor defaults (white, 1, 10, 0.75, 0).
    static let `default` = MacLightParams(
        colorR: 1, colorG: 1, colorB: 1, intensity: 1,
        radius: 10, falloff: 0.75, cutoff: 0)

    /// Parse a PARAMS_LIGHT (0x20) payload: 4×U8 colour, then
    /// radius, cutoff, falloff as little-endian F32. Nil when fewer
    /// than 16 bytes (the viewer's `isValid` requires size 16; a
    /// malformed block is dropped, never fatal to the object
    /// update). Scalars are clamped to the viewer's MIN/MAX bounds,
    /// as `unpack` does through the setters.
    static func parse(_ data: [UInt8]) -> MacLightParams? {
        guard data.count >= 16 else { return nil }
        return MacLightParams(
            colorR: Float(data[0]) / 255,
            colorG: Float(data[1]) / 255,
            colorB: Float(data[2]) / 255,
            intensity: Float(data[3]) / 255,
            radius: macReadF32LE(data, 4).clamped(to: macLightMinRadius...macLightMaxRadius),
            cutoff: macReadF32LE(data, 8).clamped(to: macLightMinCutoff...macLightMaxCutoff),
            falloff: macReadF32LE(data, 12).clamped(to: macLightMinFalloff...macLightMaxFalloff))
    }

    /// Encode the 16-byte PARAMS_LIGHT payload (inverse of `parse`).
    func encode() -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        func u8(_ v: Float) -> UInt8 {
            UInt8((v.clamped(to: 0...1) * 255 + 0.5).clamped(to: 0...255))
        }
        out[0] = u8(colorR)
        out[1] = u8(colorG)
        out[2] = u8(colorB)
        out[3] = u8(intensity)
        macWriteF32LE(&out, 4, radius)
        macWriteF32LE(&out, 8, cutoff)
        macWriteF32LE(&out, 12, falloff)
        return out
    }
}

/// Spot/projection parameters (design §6, E-3). Mirrors Android
/// `LightImageParams` (`LightParams.kt:150-192`).
struct MacLightImageParams: Equatable {
    var texture: UUID
    /// Projection field of view (radians; constructor default π/2).
    var fov: Float
    var focus: Float
    var ambiance: Float

    /// A light is a spot iff it has a projection texture (non-null UUID).
    var isSpotlight: Bool { texture != UUID(uuidString: "00000000-0000-0000-0000-000000000000")! }

    static let `default` = MacLightImageParams(
        texture: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        fov: Float.pi / 2, focus: 0, ambiance: 0)

    /// Parse a PARAMS_LIGHT_IMAGE (0x40) payload: texture UUID,
    /// then fov, focus, ambiance as little-endian F32. Nil when
    /// fewer than 28 bytes (the viewer's `isValid` requires size 28).
    static func parse(_ data: [UInt8]) -> MacLightImageParams? {
        guard data.count >= 28 else { return nil }
        return MacLightImageParams(
            texture: macReadUUID(data, 0),
            fov: macReadF32LE(data, 16),
            focus: macReadF32LE(data, 20),
            ambiance: macReadF32LE(data, 24))
    }

    /// Encode the 28-byte PARAMS_LIGHT_IMAGE payload (inverse of `parse`).
    func encode() -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 28)
        macWriteUUID(&out, 0, texture)
        macWriteF32LE(&out, 16, fov)
        macWriteF32LE(&out, 20, focus)
        macWriteF32LE(&out, 24, ambiance)
        return out
    }
}

private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - Attenuation and size

/// `calcLegacyDistanceAttenuation`
/// (`class1/deferred/deferredUtil.glsl:173`, 1-indexed raw):
/// dist_atten = 1 − clamp((distance+falloff)/(1+falloff), 0, 1),
/// squared, ×2.0. `distance` is the NORMALISED distance
/// (lightDist / size).
func macLegacyDistanceAttenuation(distance: Float, falloff: Float) -> Float {
    let t = 1 - ((distance + falloff) / (1 + falloff)).clamped(to: 0...1)
    return t * t * 2
}

/// Deferred light size = radius × 1.5; forward path size = radius.
func macLightSize(radius: Float, deferred: Bool) -> Float {
    radius * (deferred ? macDeferredLightSizeScale : 1)
}

// MARK: - Nearby selection

/// One light the scene knows about, as `macSelectNearbyLights` sees
/// it. Mirrors Android `LightCandidate` (`LightParams.kt:200-210`).
struct MacLightCandidate: Equatable {
    var localId: Int64
    var position: SIMD3<Float>
    var params: MacLightParams
    /// Render rotation (world transform) — the spot direction is
    /// rotation × (0, 0, −1). Identity until the base export
    /// lands (the feed shim has no world transform yet).
    var rotation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    /// Drawable ACTIVE in the viewer: the light is moving.
    var isMoving: Bool = false
    /// The light's object is selected in the build floater.
    var isSelected: Bool = false
}

/// One selected nearby light. Mirrors Android `NearbyLight`
/// (`LightParams.kt:212-219`).
struct MacNearbyLight: Equatable {
    var localId: Int64
    var position: SIMD3<Float>
    var params: MacLightParams
    /// Render rotation (world transform) — carried through to the
    /// Filament spec, where the spot direction is rotation ×
    /// (0, 0, −1). Identity until the base export lands.
    var rotation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    /// Viewer distance: 0 when the camera is inside the volume or
    /// the light is selected.
    var distance: Float
}

/// `calc_light_dist` (`pipeline.cpp:10280`, 1-indexed raw):
/// intensity below 0.001 → `maxDist` (excluded); selected → 0
/// (highest priority); otherwise
/// `max(|renderPos − cam| − radius, 0)`, with a moving light
/// getting a further `radius*0.25` shaved off that surface
/// distance. The trunk has no render position (interpolated
/// between updates), so the last decoded object position stands
/// in for it; the macOS shell does the same.
func macLightDistance(
    params: MacLightParams,
    position: SIMD3<Float>,
    cameraPosition: SIMD3<Float>,
    isMoving: Bool,
    isSelected: Bool,
    maxDist: Float
) -> Float {
    if params.intensity < macLightMinIntensity { return maxDist }
    if isSelected { return 0 }
    var dist = Swift.max(simd_length(position - cameraPosition) - params.radius, 0)
    if isMoving { dist = Swift.max(dist - params.radius * 0.25, 0) }
    return dist
}

/// `calcNearbyLights` (`pipeline.cpp:10327`, 1-indexed raw), pure
/// candidate selection without the viewer's frame state:
/// `RenderLocalLightCount` below 1 → no lights; maxDist =
/// `RenderFarClip` when deferred, else
/// `min(RenderFarClip, LIGHT_MAX_RADIUS*4)`; candidates are the
/// lights with distance < maxDist, closest first. The 6-cap
/// (`MAX_LOCAL_LIGHTS`) applies ONLY in non-deferred mode — in
/// deferred mode the viewer inserts every in-range light into
/// `mNearbyLights` and additionally batches the rest of `mLightSet`
/// through the fullscreen multi-light passes. The frame state this
/// lacks — the `LIGHT_FADE_TIME` fade in/out, the already-nearby
/// preference, the deferred swap — lives in `LightFade.swift`
/// (`MacNearbyLightFader`), driven per frame by
/// `PunctualLightSessionAdapter.updateFaded`. NOT modelled anywhere
/// yet: attachment/HUD/complex-avatar exclusions (no avatar or
/// attachment data reaches the registry).
func macSelectNearbyLights(
    candidates: [MacLightCandidate],
    cameraPosition: SIMD3<Float>,
    farClip: Float,
    deferred: Bool,
    localLightCount: Int = macLocalLightCountDefault
) -> [MacNearbyLight] {
    guard localLightCount >= 1 else { return [] }
    let maxDist = deferred ? farClip : Swift.min(farClip, macLightMaxRadius * 4)
    let scored = candidates.compactMap { candidate -> MacNearbyLight? in
        let d = macLightDistance(
            params: candidate.params,
            position: candidate.position,
            cameraPosition: cameraPosition,
            isMoving: candidate.isMoving,
            isSelected: candidate.isSelected,
            maxDist: maxDist)
        guard d < maxDist else { return nil }
        return MacNearbyLight(
            localId: candidate.localId,
            position: candidate.position,
            params: candidate.params,
            rotation: candidate.rotation,
            distance: d)
    }.sorted { $0.distance < $1.distance }
    return deferred ? scored : Array(scored.prefix(macMaxLocalLights))
}

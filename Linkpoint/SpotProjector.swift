import Foundation
import simd

// MARK: - Spot-light projector (design §6, E-3 projection texture / focus / ambiance)
//
// A framework-free Swift mirror of the Android trunk's
// `SpotProjector.kt` (`core/src/main/kotlin/app/linkpoint/core/scene/SpotProjector.kt`,
// landed remote main `5831c426`, sessions 244/245), translated into
// macOS parameters. The trunk is a FORWARD renderer (Filament
// forward + clustered shading) and so is the macOS shell (Filament
// on Metal); the mapping below is the same on both, because it is
// the viewer's mapping, not an Android one.
//
// The viewer builds a 4×4 projector matrix (`proj_mat`) from the
// prim's rotation, scale and image-block FOV; the trunk keeps the
// same frustum as an origin + orthonormal basis + tan(fov/2) +
// aspect, which is what the material-side `postLighting` term needs
// per fragment. `macProjectToTc` mirrors `clipProjectedLightVars`
// (`deferredUtil.glsl:254-285`) in world space; the focus ramp,
// edge fade and radial falloff mirror `getProjectedLightDiffuseColor`
// (:454-467), `getTexture2DLodDiffuse` (:384-413) and
// `getTexture2DLodAmbient` (:355-380).
//
// `l_dist` for the focus ramp is `dot(pos − center, axis)` — the
// signed distance along the beam from the LIGHT CENTER, not the
// projector origin (`clipProjectedLightVars`:
// `l_dist = −dot(center − pos, proj_n)`). The half-vector light
// direction, by contrast, uses the ORIGIN (`spotLightF.glsl:245`:
// `lv = proj_origin − pos`). Distance attenuation uses the
// center-based distance, as in `clipProjectedLightVars`.
//
// Texture V orientation is unconfirmed on screen (same caveat as
// the moon texture, s214): `v` increases with +up in the rotated
// prim frame, which matches the viewer's GL convention, but the
// fetch path has not been proven against a real projected texture
// yet.
//
// FLAG (from the s244 capture note — do NOT cite the struck pins):
// the s238/s241 `pipeline.cpp` / `llvovolume.cpp` line pins are
// STRUCK pending a re-pinning pass; the shader pins
// (`spotLightF`, `pointLightF`, `deferredUtil`) and the
// `llprimitive.cpp` pins are raw-verified session 244. The
// formulas and content stand (corroborated across captures and by
// the raw shader reads).
//
// NOT this chunk (honest limits, from the capture note):
// - The material-side `postLighting` term LANDED in mirror
//   cycle 31 (`ProjectorMaterial.swift` — the per-fragment
//   term as a pure function + the parameter builder + the
//   per-session binding holder; the `.mat` sources land with
//   the world-view chunk). The suppression half landed with
//   it: `MacFilamentLightSync.sync(..., suppressedLocalId:)`
//   skips the bound projector's entity, and the adapter's
//   `filamentLightSpecsShadowWinnersAndProjector` selects the
//   winners from the specs minus the bound id. Suppressing
//   without the term would make textured spots dark; keeping
//   the entity AND adding the term would double-count — the
//   two halves landed together, as this file always required.
// - `projLod` needs the fetched texture width — the
//   width-remembering half LANDED in cycle 31 too:
//   `GpuTextureCache` remembers the decoded width at admit
//   time (`widthsById`, `projectionTextureWidth(for:)`) and
//   drops it with the texture on every removal path. The
//   world view's upload path must still pass the real decoded
//   width into `admit` (FIRST XCODE BUILD pin) — until it
//   does, the source answers nil and no projector binds.
// - On-screen look unverified (no device). Live OpenSim proof
//   unattempted.
//
// macOS parameters (translation, never an iOS copy):
// - The sync is per-SESSION, not per-window: one projector
//   selection per session, shared by every world-view window of
//   that session (the same single-set shape as
//   `PunctualLightSessionAdapter`'s faded set). One driving
//   camera per frame (the active/focused world view); the
//   multi-window multi-camera selection is a follow-up, not
//   silently modelled.
// - Types are the macOS tree's: `SIMD3<Float>` positions,
//   `simd_quatf` render rotations, `Float` scalars. The
//   Android `Vec3` / `Quat` become `SIMD3<Float>` /
//   `simd_quatf`; `simd_act` is the rotation application.
// - Prim scale is NOT in the feed yet (`MacSceneLightObject`
//   carries no scale — the base E-3 export has no
//   `worldTransform` half). The resolver takes `scale` as a
//   parameter; the adapter's candidate builder takes a
//   `scales: [Int64: SIMD3<Float>]` map from the feed shim,
//   and a light with no scale entry yields NO candidate —
//   recorded, never defaulted, because a guessed scale would
//   silently distort the frustum.

/// One resolved spot-light projector (world space, linear colour).
/// Mirrors Android `SpotProjector` field for field.
struct MacSpotProjector: Equatable {
    var localId: Int64
    var texture: UUID
    /// Projector apex — the viewer's `setupSpotLight` origin.
    var origin: SIMD3<Float>
    /// Unit beam direction (the rotated prim −Z, = the spec's direction).
    var axis: SIMD3<Float>
    /// Unit right (the rotated prim +X).
    var right: SIMD3<Float>
    /// Unit up (the rotated prim +Y).
    var up: SIMD3<Float>
    /// tan(fov/2) after the Filament cone-range clamp.
    var tanHalfFov: Float
    /// scale.x / scale.y of the prim.
    var aspect: Float
    /// Distance origin → projector plane (= `dist` in `setupSpotLight`).
    var near: Float
    var far: Float
    /// far − near, clamped ≥ 1e-3.
    var range: Float
    var focus: Float
    var ambiance: Float
    /// log2(texture width); 0 when the width is ≤ 1.
    var projLod: Float
    /// Linear colour × alpha (the viewer's `getLightLinearColor`).
    var colorR: Float
    var colorG: Float
    var colorB: Float
    /// Distance-attenuation falloff for `calcLegacyDistanceAttenuation` (stored × 0.5).
    var falloff: Float
    /// Influence size = radius × 1.5.
    var size: Float
    /// Light position (the prim position = the viewer's light center).
    var center: SIMD3<Float>
}

/// Projected texture coordinates; `clipped` when the viewer would discard the fragment.
struct MacProjectedTc: Equatable {
    var u: Float
    var v: Float
    var clipped: Bool
}

/// Half-angle cap just below π/2 so the float `tan(π/2)`
/// sign-flip cannot make `dist` negative.
private let macProjectorHalfFovMaxRad: Float = macSpotConeMaxRad - 1e-3

/// Scale components coerced to ≥ 1e-6 (aspect guard; a zero scale is degenerate in the viewer).
private func macCoercedScale(_ scale: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3<Float>(Swift.max(scale.x, 1e-6), Swift.max(scale.y, 1e-6), Swift.max(scale.z, 1e-6))
}

/// fov/2 coerced into the Filament cone range (same clamp as `macSpotConeAngles`).
private func macClampedHalfFov(_ fov: Float) -> Float {
    Swift.min(Swift.max(fov / 2, macSpotConeMinRad), macProjectorHalfFovMaxRad)
}

/// Projector apex for a spot: the viewer's `setupSpotLight` origin.
/// `at_axis` = (0,0,−scaleZ/2) rotated by the prim rotation; `np` = position + `at_axis`;
/// `dist` = (scaleY/2)/tan(fov/2); `origin` = `np` − `at_axis`·`dist`.
func macProjectorOrigin(position: SIMD3<Float>, rotation: simd_quatf, scale: SIMD3<Float>, fov: Float) -> SIMD3<Float> {
    let s = macCoercedScale(scale)
    let at = simd_act(rotation, SIMD3<Float>(0, 0, -s.z * 0.5))
    let np = position + at
    let axis = simd_normalize(at)
    let dist = (s.y * 0.5) / tan(macClampedHalfFov(fov))
    return np - axis * dist
}

/// Projector range: `far − near` where `near = dist` and
/// `far = radius×1.5 + dist − scaleZ`, so `dist` cancels and the range is
/// `radius×1.5 − scaleZ`, clamped to ≥ 1e-3 (far ≤ near is degenerate in the viewer).
func macProjectorRange(radius: Float, scaleZ: Float) -> Float {
    Swift.max(radius * 1.5 - Swift.max(scaleZ, 1e-6), 1e-3)
}

/// Project a world position into the projector's texture space, mirroring
/// `clipProjectedLightVars`: clipped when the center-based distance is ≥
/// `size` or the point lies before the near plane (`depth < near` — the
/// viewer's `projected_point.z < 0`). There is deliberately NO far clip:
/// the viewer never tests `z > 1`; the size clip bounds the region instead.
/// The cone test (`u`/`v` ∈ (0,1)) is separate — see `macInsideCone`.
func macProjectToTc(projector: MacSpotProjector, worldPos: SIMD3<Float>) -> MacProjectedTc {
    let centerDist = simd_length(worldPos - projector.center)
    if centerDist >= projector.size { return MacProjectedTc(u: 0.5, v: 0.5, clipped: true) }
    let rel = worldPos - projector.origin
    let z = simd_dot(rel, projector.axis)
    if z < projector.near { return MacProjectedTc(u: 0.5, v: 0.5, clipped: true) }
    let x = simd_dot(rel, projector.right)
    let y = simd_dot(rel, projector.up)
    let u = 0.5 + 0.5 * (x / (z * projector.tanHalfFov * projector.aspect))
    let v = 0.5 + 0.5 * (y / (z * projector.tanHalfFov))
    return MacProjectedTc(u: u, v: v, clipped: false)
}

/// The shader cone test (`spotLightF.glsl:295-297`): `proj_tc.x/y ∈ (0,1)`, strict, plus not clipped.
func macInsideCone(_ tc: MacProjectedTc) -> Bool {
    !tc.clipped && tc.u > 0 && tc.u < 1 && tc.v > 0 && tc.v < 1
}

/// Focus ramp (`getProjectedLightDiffuseColor`, `deferredUtil.glsl:454-467`):
/// lod 0 while `lightDistance ≤ focus`, ramping linearly to `projLod` at
/// `focus + range`. `lightDistance` is the `l_dist` from `clipProjectedLightVars`.
/// A non-positive range is degenerate (the viewer divides by it); the limit
/// is 1 when past focus, 0 when not.
func macFocusLodFor(lightDistance: Float, focus: Float, range: Float, projLod: Float) -> Float {
    let diff: Float
    if range <= 0 {
        diff = lightDistance > focus ? 1 : 0
    } else {
        diff = Swift.min(Swift.max((lightDistance - focus) / range, 0), 1)
    }
    return diff * projLod
}

/// Diffuse edge fade (`getTexture2DLodDiffuse`, `deferredUtil.glsl:384-413`):
/// `ret *= clamp(d/edge, 0, 1)` with `dist = 0.5 − |tc−0.5|`,
/// `det = min(lod/(projLod·0.5), 1)`, `d = min(dist.x, dist.y)`,
/// `edge = 0.25·det`. lod 0 is the sharpest — no fade — so an edge of 0
/// returns 1.0 (the viewer's d/0 limit for d > 0); projLod ≤ 0 likewise.
func macDiffuseEdgeFade(u: Float, v: Float, lod: Float, projLod: Float) -> Float {
    if projLod <= 0 { return 1 }
    let det = Swift.min(lod / (projLod * 0.5), 1)
    let edge = 0.25 * det
    if edge <= 0 { return 1 }
    let dx = 0.5 - abs(u - 0.5)
    let dy = 0.5 - abs(v - 0.5)
    let d = Swift.min(dx, dy)
    return Swift.min(Swift.max(d / edge, 0), 1)
}

/// Ambient radial falloff (`getTexture2DLodAmbient`, `deferredUtil.glsl:355-380`):
/// `ret *= min(clamp((0.25−d)/0.25, 0, 1), 1)` where `d = dot(tc−0.5, tc−0.5)`.
func macAmbientRadialFalloff(u: Float, v: Float) -> Float {
    let dx = u - 0.5
    let dy = v - 0.5
    let d = dx * dx + dy * dy
    return Swift.min(Swift.max((0.25 - d) / 0.25, 0), 1)
}

/// `PROJECTOR_LOD` = log2(texture width); 0 for widths ≤ 1 (no texture yet).
func macProjectorLod(textureWidth: Int) -> Float {
    textureWidth <= 1 ? 0 : log2(Float(textureWidth))
}

/// Resolve a `MacFilamentLightSpec` + its `MacLightImageParams` into a projector.
/// Nil when the light is not a spot, carries no projection texture, or the
/// texture has not been fetched yet (`textureWidth == nil` — `projLod`
/// needs the fetched width, and the material pass can only bind a resident
/// texture anyway).
func macResolveSpotProjector(
    spec: MacFilamentLightSpec,
    image: MacLightImageParams,
    rotation: simd_quatf,
    scale: SIMD3<Float>,
    textureWidth: Int?
) -> MacSpotProjector? {
    guard spec.isSpot else { return nil }
    guard let texture = spec.projectionTexture else { return nil }
    guard let width = textureWidth else { return nil }
    let s = macCoercedScale(scale)
    let right = simd_normalize(simd_act(rotation, SIMD3<Float>(1, 0, 0)))
    let up = simd_normalize(simd_act(rotation, SIMD3<Float>(0, 1, 0)))
    let axis = simd_normalize(simd_act(rotation, SIMD3<Float>(0, 0, -1)))
    let tanHalf = tan(macClampedHalfFov(image.fov))
    let dist = (s.y * 0.5) / tanHalf
    let origin = macProjectorOrigin(position: spec.position, rotation: rotation, scale: scale, fov: image.fov)
    let size = spec.radius * 1.5
    let near = dist
    let far = size + dist - s.z
    return MacSpotProjector(
        localId: spec.localId,
        texture: texture,
        origin: origin,
        axis: axis,
        right: right,
        up: up,
        tanHalfFov: tanHalf,
        aspect: s.x / s.y,
        near: near,
        far: far,
        range: Swift.max(far - near, 1e-3),
        focus: image.focus,
        ambiance: image.ambiance,
        projLod: macProjectorLod(textureWidth: width),
        colorR: spec.colorR * spec.colorA,
        colorG: spec.colorG * spec.colorA,
        colorB: spec.colorB * spec.colorA,
        falloff: spec.lightFalloff,
        size: size,
        center: spec.position)
}

/// One textured spot as a projector candidate, in selection (closest-first) order.
struct MacProjectorCandidate {
    var spec: MacFilamentLightSpec
    var image: MacLightImageParams
    var rotation: simd_quatf
    var scale: SIMD3<Float>
}

/// The bound projector for the material-side `postLighting` term (design §6,
/// E-3 material pass; Android session 246): the FIRST candidate in selection order
/// whose projection texture is resident — `textureWidth` returns its fetched
/// width, or nil while downloading / decoding / failed. A forward material
/// carries one projector, so only the nearest textured spot gets the
/// texture-modulated term; the others keep their Filament spot entities
/// (plain cone — a documented deviation, better than dark). Nil when no
/// textured spot is resident yet.
func macSelectBoundProjector(
    candidates: [MacProjectorCandidate],
    textureWidth: (UUID) -> Int?
) -> MacSpotProjector? {
    for c in candidates {
        guard let texture = c.spec.projectionTexture else { continue }
        guard let width = textureWidth(texture) else { continue }
        return macResolveSpotProjector(spec: c.spec, image: c.image, rotation: c.rotation, scale: c.scale, textureWidth: width)
    }
    return nil
}

// MARK: - Prefetch seam (residency only)

/// The world view's side of the projector prefetch: the source of
/// fetched projection-texture widths. `projectionTextureWidth`
/// returns the fetched width when the texture is resident, nil
/// while downloading / decoding / failed — the caller retries on
/// the next sync (the same no-back-off policy as the other binds).
///
/// OPEN FLAG (from the Android capture note): `projLod` needs the
/// fetched texture width, and the fetcher releases decoded pixels
/// after upload — so the world-view implementation must REMEMBER
/// the width alongside the uploaded Filament texture (in
/// `GpuTextureCache` or beside it). Until that half lands, this
/// source answers nil for every id and no projector binds — the
/// resolver never invents a width. FIRST XCODE BUILD pin: confirm
/// the width-remembering store against the real Filament texture
/// type before wiring it.
protocol MacProjectionTextureSource: AnyObject {
    /// Fetched texture width when resident; nil while
    /// downloading / decoding / failed.
    func projectionTextureWidth(for id: UUID) -> Int?
    /// Mark a resident projector texture used this frame (eviction
    /// protection — the `GpuTextureCache.noteUsed` half of Android
    /// `GpuTextures.get`). Default is a no-op for sources that
    /// track residency elsewhere.
    func noteProjectorTextureUsed(_ id: UUID)
}

extension MacProjectionTextureSource {
    func noteProjectorTextureUsed(_ id: UUID) {}
}

/// Prefetch each textured spot's projection texture so the
/// material-side `postLighting` term can bind it when resident —
/// the macOS mirror of the Android `WorldRenderer.syncLights`
/// projector loop (`WorldRenderer.kt:386-398`). Residency only:
/// a resident texture is recorded (and marked used this frame,
/// for eviction protection); a nil width means still
/// downloading / decoding / failed and is retried on the next
/// sync — nothing is queued, back-offed, or faked here. The
/// returned map is what `macSelectBoundProjector` reads for
/// `PROJECTOR_LOD`, so the bound-projector resolve costs no
/// second fetch. Call once per sync, before selecting the bound
/// projector.
func macPrefetchProjectorTextures(
    specs: [MacFilamentLightSpec],
    source: MacProjectionTextureSource
) -> [UUID: Int] {
    var resident: [UUID: Int] = [:]
    resident.reserveCapacity(specs.count)
    for spec in specs {
        guard let tex = spec.projectionTexture else { continue }
        guard let width = source.projectionTextureWidth(for: tex) else { continue }
        source.noteProjectorTextureUsed(tex)
        resident[tex] = width
    }
    return resident
}

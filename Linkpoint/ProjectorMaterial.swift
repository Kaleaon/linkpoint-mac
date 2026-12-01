import Foundation
import simd

// MARK: - Spot-light projector material pass (design §6, E-3 material pass)
//
// A framework-free Swift mirror of the Android trunk's material-side
// `postLighting` term (`materials/prim_lit.mat` + the masked sibling
// `prim_lit_mask.mat`, `app/.../world/Materials.kt:reproject`,
// landed remote main `1840ac32`, session 246), translated into
// macOS parameters. The viewer runs one deferred pass per spot
// (`spotLightF.glsl` + `deferredUtil.glsl` at cf58687); the trunk
// is forward, so the single bound projector's contribution is added
// in the lit materials as Filament's `postLightingColor` — after
// the lit BRDF, before tone mapping — the forward analogue of the
// viewer's additive light-buffer pass.
//
// The term is diffuse + ambiance ONLY: the viewer's pbrPunctual
// specular lobe has no forward analogue here yet (open gap). The
// diffuse lobe is the Lambertian forward analogue (albedo/π ×
// NdotL); the light direction for that NdotL is the projector
// ORIGIN (`spotLightF:245`), while the distance attenuation and
// the focus ramp use the light CENTER (`clipProjectedLightVars`:
// `l_dist = −dot(center − pos, proj_n)`).
//
// This file is the macOS lit-material model at the stage the shell
// is at: there is NO Filament engine in the shell yet (no world
// view, no `Engine`, no `MaterialInstance`) and no `.mat` files in
// this repo, so the term lands here as the pure per-fragment
// function (`macProjectorPostLighting`, which reads the material
// params exactly as the shader reads its uniforms) + the
// parameter builder (`macProjectorMaterialParams`, the
// `Materials.reproject` half) + the per-session binding holder
// (`MacLitProjectorMaterials`, driven through the
// `MacProjectorMaterialBackend` protocol the world view
// implements against its lit + lit-masked material instances).
// The `.mat` sources (`prim_lit.mat` / `prim_lit_mask.mat` with
// this term, verbatim GLSL — the shader language is the same on
// Metal) land with the world-view chunk, which owns the Filament
// material build; the doc (`docs/PROJECTOR-MATERIAL-MACOS.md`)
// carries the exact term text to pin against. Do NOT claim a
// material parity the shell cannot execute yet: no `.mat` has
// been compiled here (no matc, no Filament engine), and no live
// projector leg has run.
//
// macOS parameters (translation, never an iOS copy):
// - The binding is per-SESSION, not per-window: one projector
//   selection + one material binding per session, shared by
//   every world-view window of that session (the same single-set
//   shape as `PunctualLightSessionAdapter`'s faded set and
//   `MacFilamentLightSync`). One driving camera per frame (the
//   active/focused world view); the multi-window multi-camera
//   selection is a follow-up, not silently modelled.
// - The world view drives `reproject` once per rendered frame
//   (CVDisplayLink dt once it lands), from the adapter's
//   combined per-frame call — the same once-per-frame rule as
//   the light sync: a new material instance starts unbound
//   (the material default) until the next frame's call, so the
//   lag is at most one frame.
// - `uProjShadow` is always 1.0 in this chunk: the bound
//   projector is excluded from the spot shadow slots, so no
//   shadow map exists for it yet (the shader multiplies the
//   diffuse by it and leaves the ambiance unshadowed).
//
// Honest limits (carried from the Android chunk, session 246):
// - Single projector only: only the nearest textured spot gets
//   the term; other textured spots keep their plain-cone Filament
//   entities (the suppression in `MacFilamentLightSync` covers
//   the bound one only).
// - No specular lobe in the term (the viewer's pbrPunctual
//   specular has no forward analogue here yet).
// - Texture V orientation unconfirmed on screen (same caveat as
//   the moon texture, s214).
// - On-screen look unverified (no device). Live OpenSim proof
//   unattempted.
//
// FIRST XCODE BUILD pins (world-view chunk, not this one):
// - Confirm the `MacProjectorMaterialBackend` spellings against
//   the real Filament `MaterialInstance` (`setParameter` for
//   each of the 18 uniforms + the `uProjMap` sampler) and the
//   `.mat` parameter block against the term text in the doc.
// - The projection texture is uploaded linear and decoded
//   sRGB→linear in-shader (like every other PBR texture in
//   `prim_lit.mat`); the Swift term function below takes the
//   DECODED samples as inputs — the decode itself is a
//   `.mat`-text pin, not a Swift one.

/// The 18 projector uniforms of the lit materials (`prim_lit.mat`
/// + `prim_lit_mask.mat`), as one value — the `Materials.reproject`
/// parameter push, in Swift form. `shadow` is always 1.0 in this
/// chunk (see the file header); `texture` is the bound projection
/// texture's asset id, carried beside the params because the
/// sampler is bound by id, not by value.
struct MacProjectorMaterialParams: Equatable {
    /// `uUseProjector` — always 1.0 for a built params value
    /// (unbinding is the absence of a value, not a flag).
    var useProjector: Bool { true }
    /// `uProjOrigin` — projector apex.
    var origin: SIMD3<Float>
    /// `uProjAxis` — unit beam direction.
    var axis: SIMD3<Float>
    /// `uProjRight` — unit right.
    var right: SIMD3<Float>
    /// `uProjUp` — unit up.
    var up: SIMD3<Float>
    /// `uProjTanHalfFov` — tan(fov/2) after the cone-range clamp.
    var tanHalfFov: Float
    /// `uProjAspect` — scale.x / scale.y.
    var aspect: Float
    /// `uProjNear` — distance origin → projector plane.
    var near: Float
    /// `uProjRange` — far − near, clamped ≥ 1e-3.
    var range: Float
    /// `uProjFocus` — focus distance.
    var focus: Float
    /// `uProjAmbiance` — ambiance strength.
    var ambiance: Float
    /// `uProjLod` — log2(texture width).
    var projLod: Float
    /// `uProjColor` — linear colour × alpha.
    var color: SIMD3<Float>
    /// `uProjFalloff` — distance-attenuation falloff (stored × 0.5).
    var falloff: Float
    /// `uProjSize` — influence size = radius × 1.5.
    var size: Float
    /// `uProjCenter` — light position.
    var center: SIMD3<Float>
    /// `uProjShadow` — always 1.0 (no shadow map for the bound
    /// projector yet); the diffuse term multiplies by it, the
    /// ambiance does not.
    var shadow: Float
    /// `uProjMap` — the bound projection texture's asset id.
    var texture: UUID
}

/// Build the material params for one resolved projector — the
/// `Materials.reproject` parameter push. Nil when there is no
/// bound projector (nothing to bind — the caller unbinds
/// instead); the texture id is the projector's own texture.
/// The caller supplies the texture id separately from the
/// resolver because residency is the sync's knowledge, not the
/// resolver's (`MacSpotProjector.texture` already IS that id —
/// the parameter exists so the call site cannot bind a
/// projector to a different texture by accident).
func macProjectorMaterialParams(
    projector: MacSpotProjector?,
    texture: UUID?
) -> MacProjectorMaterialParams? {
    guard let projector, let texture else { return nil }
    return MacProjectorMaterialParams(
        origin: projector.origin,
        axis: projector.axis,
        right: projector.right,
        up: projector.up,
        tanHalfFov: projector.tanHalfFov,
        aspect: projector.aspect,
        near: projector.near,
        range: projector.range,
        focus: projector.focus,
        ambiance: projector.ambiance,
        projLod: projector.projLod,
        color: SIMD3<Float>(projector.colorR, projector.colorG, projector.colorB),
        falloff: projector.falloff,
        size: projector.size,
        center: projector.center,
        shadow: 1,
        texture: texture)
}

/// The `postLighting` term for one fragment, as a pure function
/// — the `prim_lit.mat` / `prim_lit_mask.mat` term with the
/// uniforms read from `params` (exactly as the shader reads
/// them) and the two texture samples passed in decoded
/// (sRGB→linear, like every other PBR sample in the materials):
/// `diffuseSample` is the projection texture sampled at the
/// focus-ramped lod, `ambianceSample` the same texture sampled
/// at the full `projLod`. Returns the diffuse + ambiance
/// contribution (`postLightingColor` rgb); `.zero` when the
/// fragment is outside the projector's influence (beyond the
/// size clip, before the near plane, or outside the cone) —
/// the shader simply never assigns `postLightingColor` there.
///
/// The formulas reuse the cycle-29 helpers (`macFocusLodFor`,
/// `macDiffuseEdgeFade`, `macAmbientRadialFalloff`) so there is
/// one implementation of each; the rest is the shader text,
/// transliterated line for line (see the doc for the pinned
/// GLSL and the hand-computed goldens).
func macProjectorPostLighting(
    params: MacProjectorMaterialParams,
    worldPos: SIMD3<Float>,
    normal: SIMD3<Float>,
    baseColor: SIMD3<Float>,
    diffuseSample: SIMD4<Float>,
    ambianceSample: SIMD4<Float>
) -> SIMD3<Float> {
    // clipProjectedLightVars (deferredUtil:254-285): discard
    // beyond the influence size or before the projector near
    // plane. There is deliberately no far clip — the viewer
    // never tests z > 1.
    let toCenter = worldPos - params.center
    let centerDist = simd_length(toCenter)
    let rel = worldPos - params.origin
    let z = simd_dot(rel, params.axis)
    guard centerDist < params.size, z >= params.near else { return .zero }
    // Projected coords from the origin + basis (the viewer's
    // proj_mat); the cone test is strict, (0,1) on both axes
    // (spotLightF:295-297).
    let x = simd_dot(rel, params.right)
    let y = simd_dot(rel, params.up)
    let u = 0.5 + 0.5 * (x / (z * params.tanHalfFov * params.aspect))
    let v = 0.5 + 0.5 * (y / (z * params.tanHalfFov))
    guard u > 0, u < 1, v > 0, v < 1 else { return .zero }
    // Focus ramp (getProjectedLightDiffuseColor,
    // deferredUtil:454-467): lod 0 while l_dist ≤ focus,
    // ramping to projLod at focus + range. l_dist uses the
    // light CENTER, not the origin.
    let lDist = simd_dot(worldPos - params.center, params.axis)
    let lod = macFocusLodFor(lightDistance: lDist, focus: params.focus, range: params.range, projLod: params.projLod)
    // Diffuse sample (getTexture2DLodDiffuse, :384-413): the
    // projection texture is uploaded linear and decoded
    // in-shader; the samples arrive here already decoded.
    // Diffuse edge fade: det = min(lod/(projLod·0.5), 1),
    // edge = 0.25·det, fade = clamp(d/edge, 0, 1).
    let edgeFade = macDiffuseEdgeFade(u: u, v: v, lod: lod, projLod: params.projLod)
    let dlit = params.color * SIMD3<Float>(diffuseSample.x, diffuseSample.y, diffuseSample.z) * diffuseSample.w * edgeFade
    // Distance attenuation (calcLegacyDistanceAttenuation,
    // deferredUtil:173-189): (1 − clamp((d+falloff)/(1+falloff)))² × 2.0.
    let distN = centerDist / params.size
    let atten = 1 - min(max((distN + params.falloff) / (1 + params.falloff), 0), 1)
    let distAtten = atten * atten * 2
    // Half-vector light direction uses the ORIGIN (spotLightF:245).
    let lightDir = simd_normalize(params.origin - worldPos)
    let nl = max(simd_dot(normal, lightDir), 0)
    // PBR diffuse (spotLightF:319): intensity = dist_atten ×
    // dlit × 3.25 × shadow; the forward BRDF is albedo/π × NdotL.
    let diffuse = dlit * 3.25 * distAtten * params.shadow * (baseColor / Float.pi) * nl
    // Ambiance (getProjectedLightAmbiance, :423-442): sampled
    // at full projLod, NO focus ramp; radial falloff
    // (getTexture2DLodAmbient, :355-380); amb_da = ambiance ×
    // (1 + nl²·0.5+0.5), attenuated, capped at 1 − lit — the
    // trunk's lit proxy is nl, so ambiance adds nothing where
    // the diffuse term already lights the fragment.
    let radial = macAmbientRadialFalloff(u: u, v: v)
    let ambRgb = SIMD3<Float>(ambianceSample.x, ambianceSample.y, ambianceSample.z) * ambianceSample.w * radial
    var ambDa = params.ambiance * (1 + (nl * nl * 0.5 + 0.5))
    ambDa *= distAtten
    ambDa = min(ambDa, 1 - nl)
    // Ambiance (spotLightF:330): amb_rgb × 3.25, unshadowed.
    let ambiance = ambDa * params.color * ambRgb * 3.25 * (baseColor / Float.pi)
    return diffuse + ambiance
}

// MARK: - Material binding (reproject seam)

/// The world view's side of the projector bind: the seam
/// `Materials.reproject` drives. The world view implements this
/// against its lit + lit-masked material instances (one call
/// covers both, as the trunk's loop over `litInstances` +
/// `litMaskedInstances` does); until the world view lands, the
/// binding is computed and verified, never executed.
/// `params` nil means UNBIND — `uUseProjector` 0, the term adds
/// nothing (the material default; instances created after a
/// bind start unbound until the next frame's call).
protocol MacProjectorMaterialBackend: AnyObject {
    /// Push one projector's frustum + texture into every lit
    /// material instance, or unbind when `params` is nil.
    func applyProjector(params: MacProjectorMaterialParams?, texture: UUID?)
}

/// The current projector binding for the session's lit
/// materials — the `Materials` half of the material pass, in
/// Swift form. Per-SESSION, not per-window (the same
/// single-set shape as the light sync); the world view drives
/// `reproject` once per rendered frame from the adapter's
/// combined per-frame call. `reproject` with a nil projector
/// (or nil texture) unbinds: the stored binding clears and
/// the backend is told to clear the term, so a region with no
/// resident textured spot never shows a stale projector.
final class MacLitProjectorMaterials {
    /// The params currently bound into the lit materials, or
    /// nil when unbound. Exposed for inspection and the doc's
    /// test vectors.
    private(set) var currentParams: MacProjectorMaterialParams?
    /// The texture id currently bound, or nil when unbound.
    private(set) var currentTexture: UUID?

    /// True when a projector is currently bound.
    var isBound: Bool { currentParams != nil }

    /// Push one projector's frustum + texture into every lit
    /// material instance (or unbind when either is nil) — the
    /// `Materials.reproject` mirror. The params are built here
    /// (never by the caller) so the call site cannot bind a
    /// projector to a different texture by accident.
    func reproject(projector: MacSpotProjector?, texture: UUID?, backend: MacProjectorMaterialBackend) {
        let params = macProjectorMaterialParams(projector: projector, texture: texture)
        currentParams = params
        currentTexture = params?.texture
        backend.applyProjector(params: params, texture: params?.texture)
    }

    /// Clear the binding without touching the backend's
    /// instances (logout / teardown — the backend destroys
    /// its instances itself). Prefer `reproject(nil, nil)` on
    /// the live path so the backend clears the term too.
    func reset() {
        currentParams = nil
        currentTexture = nil
    }
}

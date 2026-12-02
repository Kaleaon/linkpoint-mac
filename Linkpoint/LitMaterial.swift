import Foundation
import simd

// MARK: - Lit-material selection + lit-instance key (design §6, E-5
// remainder; mirror cycle 51; Android trunk session 258, remote
// 8a01681a)
//
// A framework-free Swift mirror of the Android trunk's lit path
// (`app/.../world/Materials.kt`, `LitMaterial`, landed remote
// main `8a01681a`, session 258 — read at the trunk's E-5
// remainder landing; the local tree `b86dac8` is tree-identical
// to that remote commit, verified by tree-hash comparison),
// translated into macOS parameters. Authority is design §6; the
// trunk is the reference shape, the viewer pins govern.
//
// The viewer's shape (pinned official viewer cf58687): a glowing
// opaque face renders in BOTH the normal pool and the glow pass
// (`llvovolume.cpp:6940–6950` — the normal pass is registered
// first in the same loop iteration, so lit shading is preserved
// and the glow pass only adds to the destination alpha), while a
// glowing MASK face is routed to the alpha list instead
// (`canRenderAsMask` fails on glow, `llface.cpp:1192–1194` —
// "glowing masks are hard to implement - don't mask";
// `llvovolume.cpp:5972–5994`) and renders `PASS_ALPHA`, where
// the alpha pool second-draws it for bloom
// (`lldrawpoolalpha.cpp:832–846`). The trunk's Filament forward
// route expresses that shape as: glowing OPAQUE faces stay LIT
// with the TE glow as an emissive additive in `prim_lit.mat`
// (`emissive += c.rgb * uGlow`), so the fragment exceeds 1.0 and
// the Filament bloom threshold fires; glowing MASK faces go
// UNLIT, where `prim_blend` already carries `uGlow` — the trunk
// analogue of the alpha pool's second draw; BLEND is unchanged
// (UNLIT, `uGlow` already there); fullbright still UNLIT.
//
// This file is the macOS lit-material model at the stage the
// shell is at: there is NO Filament engine in the shell yet (no
// world view, no `Engine`, no `MaterialInstance`) and no `.mat`
// files in this repo, so the rule lands here as the pure
// variant function (`macLitVariant`) + the per-fragment
// additive (`macGlowEmissiveAdditive`, which reads the material
// params exactly as the shader reads its uniforms) + the
// instance-key builder (`macLitInstanceKey`, the
// `Materials.faceLit` half). The `.mat` sources
// (`prim_lit.mat` with the `uGlow` parameter + the
// `emissive += c.rgb * uGlow` line, verbatim GLSL — the shader
// language is the same on Metal; the masked sibling
// `prim_lit_mask.mat` declares NO `uGlow`, because glowing
// masks never reach it) land with the world-view chunk, which
// owns the Filament material build; the doc
// (`docs/GLOW-BLOOM-MACOS.md` §11) carries the exact term text
// to pin against. Do NOT claim a material parity the shell
// cannot execute yet: no `.mat` has been compiled here (no
// matc, no Filament engine), and no live glow leg has run.
//
// The lit-instance key gains the TE glow (the `MAP_EMISSIVE`
// batching analogue — `llvovolume.cpp:6127–6137` carries the
// emissive attribute on every vertex buffer when any face
// glows, so glowing and non-glowing faces stay in one batch):
// a glowing face must never share a lit instance with a
// non-glowing one, or the glow would leak. The key is built
// over the face parameters the world view supplies when it
// lands; the cache itself lives in the world view (the trunk's
// `Materials.litInstances`), which calls `macLitInstanceKey`
// exactly where the trunk calls `faceLit`. Until the world
// view lands, the key is computed and verified, never
// executed.
//
// macOS parameters (translation, never an iOS copy):
// - The instance cache is per-SESSION, not per-window: one lit
//   cache per session, shared by every world-view window of
//   that session (the same single-set shape as the projector
//   binding and the light sync). One driving camera per frame
//   (the active/focused world view).
// - Texture identity in the key is the asset UUID (the shell
//   carries UUIDs; the trunk keys on the Filament native
//   object handle). The world view resolves the UUID to its
//   handle when it creates the instance; the key's identity
//   contract — same key, same rendered face — is unchanged.
// - The masked sibling gets no `uGlow` parameter and no lit
//   key on the glow leg: a glowing mask is UNLIT before any
//   key is built, so no masked instance can ever carry glow.
//
// Open corner (stated, not guessed): whether a registered
// glTF MASK `PASS_GLTF_GLOW` is ever drawn — registered at
// `llvovolume.cpp:6944`, but the PBR pool draws glow only for
// the non-alpha-masked implementation
// (`lldrawpoolpbropaque.cpp:76–92`) and no other consumer was
// found. The shell does not route a glowing mask through the
// lit path on the registration rule alone.
//
// FIRST XCODE BUILD pins (world-view chunk, not this one):
// - Confirm the `uGlow` parameter spelling against the real
//   Filament `MaterialInstance` (`setParameter("uGlow", glow)`)
//   and the `.mat` parameter block against the term text in
//   the doc §11.
// - The lit fragment's `c` (face colour) is linear — the
//   additive is `c.rgb * uGlow` on the linear colour, exactly
//   as the trunk's `prim_lit.mat` does it.

/// The face alpha modes (design §6, step 6; pinned official
/// viewer cf58687, `llvovolume.cpp:5932–5935` forces OPAQUE and
/// MASK into the opaque PBR pool, BLEND keeps the alpha pool).
/// A Swift mirror of the core's `AlphaMode` (`GltfMaterial.kt:38`).
enum MacAlphaMode {
    case opaque
    case mask
    case blend
}

/// Which material a face renders with — a Swift mirror of the
/// trunk's `LitMaterial.LitVariant`.
enum MacLitVariant {
    /// The unlit material (`prim.mat` / `prim_blend.mat`) —
    /// fullbright, blended, avatar-placeholder, and glowing
    /// masked faces.
    case unlit
    /// The lit material (`prim_lit.mat`) — opaque faces,
    /// glowing or not (glowing ones carry `uGlow`).
    case opaque
    /// The masked lit material (`prim_lit_mask.mat`) — MASK
    /// faces with no glow (declares no `uGlow`).
    case masked
}

/// The face-alpha threshold for the OPAQUE leg: the trunk takes
/// the lit variant only when the face colour alpha is at least
/// 0.99 (`Materials.kt`, `LitMaterial.litVariant`).
let macLitOpaqueAlphaThreshold: Float = 0.99

/// The lit-variant rule — a Swift mirror of the trunk's
/// `LitMaterial.litVariant(app:blend:alphaMode:)` (session 258).
/// `fullbright` is the face's fullbright flag, `glow` its TE
/// glow (0 = none), `blend` the legacy blend flag, `faceAlpha`
/// the face colour alpha, `alphaMode` the glTF alpha mode.
/// - Fullbright is always UNLIT (lighting must not touch it).
/// - MASK with glow is UNLIT — "glowing masks are hard to
///   implement - don't mask" (`llface.cpp:1192–1194`); the
///   viewer routes such faces to the alpha list
///   (`llvovolume.cpp:5972–5994`).
/// - MASK without glow is MASKED.
/// - BLEND is always UNLIT (the alpha pool owns it).
/// - OPAQUE is OPAQUE only when not blended and the face alpha
///   is at least 0.99, else UNLIT — and a glowing opaque face
///   STAYS opaque (the both-passes shape, `llvovolume.cpp:
///   6940–6950`): the glow is an emissive additive, not an
///   exclusion.
func macLitVariant(
    fullbright: Bool,
    glow: Float,
    blend: Bool,
    faceAlpha: Float,
    alphaMode: MacAlphaMode
) -> MacLitVariant {
    if fullbright { return .unlit }
    switch alphaMode {
    case .mask:
        return glow > 0 ? .unlit : .masked
    case .blend:
        return .unlit
    case .opaque:
        return (!blend && faceAlpha >= macLitOpaqueAlphaThreshold) ? .opaque : .unlit
    }
}

/// The TE glow as an emissive additive on a lit fragment
/// (design §6, E-5; the trunk's `prim_lit.mat`: `emissive +=
/// c.rgb * materialParams.uGlow`). `faceColor` is the lit face
/// colour (linear, rgb); `glow` is the TE glow (0 = none).
/// Zero glow adds nothing. The fragment exceeds 1.0 exactly
/// when the face colour times the glow pushes it there — that
/// is what the Filament bloom threshold fires on.
func macGlowEmissiveAdditive(faceColor: SIMD3<Float>, glow: Float) -> SIMD3<Float> {
    faceColor * glow
}

/// A UV transform (offset / scale / rotation) — a Swift mirror
/// of the core's `TextureTransform` (`GltfMaterial.kt:44–48`),
/// defaults offset 0, scale 1, rotation 0.
struct MacUVTransform: Equatable {
    var offsetU: Float = 0
    var offsetV: Float = 0
    var scaleU: Float = 1
    var scaleV: Float = 1
    var rotation: Float = 0

    static let identity = MacUVTransform()
}

/// The face parameters the lit-instance key is built over — the
/// trunk's `Materials.faceLit` key fields (`Materials.kt`), in
/// Swift form. The world view supplies these when it lands;
/// until then the struct is the contract the key is verified
/// against. Texture slots carry the asset UUID (nil = no
/// texture); the trunk keys on the Filament native object
/// handle, which the world view resolves from the UUID.
struct MacLitFaceParameters: Equatable {
    /// The TE glow — FIRST in the key, so a glowing face never
    /// shares a lit instance with a non-glowing one.
    var glow: Float
    /// The face colour, including alpha.
    var color: SIMD4<Float>
    /// The base-colour texture's asset id, or nil.
    var texture: UUID?
    /// The face UV transform (repeat / offset / rotation).
    var repeatU: Float
    var repeatV: Float
    var offsetU: Float
    var offsetV: Float
    var rotation: Float
    /// The resolved PBR factors.
    var roughness: Float
    var metallic: Float
    /// The resolved base colour (linear, rgb).
    var baseColor: SIMD3<Float>
    /// The base-colour texture's KHR transform.
    var baseColorTransform: MacUVTransform
    /// The resolved emissive colour (linear, rgb).
    var emissive: SIMD3<Float>
    /// The normal texture's asset id, or nil, + its transform.
    var normalTexture: UUID?
    var normalTransform: MacUVTransform
    /// The metallic-roughness texture's asset id, or nil, + its
    /// transform.
    var mrTexture: UUID?
    var mrTransform: MacUVTransform
    /// The emissive texture's asset id, or nil, + its transform.
    var emissiveTexture: UUID?
    var emissiveTransform: MacUVTransform
    /// Double-sided rendering.
    var doubleSided: Bool
}

private func macLitKeyNumber(_ value: Float) -> String {
    String(value)
}

private func macLitKeyVec3(_ value: SIMD3<Float>) -> String {
    "\(macLitKeyNumber(value.x)),\(macLitKeyNumber(value.y)),\(macLitKeyNumber(value.z))"
}

private func macLitKeyVec4(_ value: SIMD4<Float>) -> String {
    "\(macLitKeyNumber(value.x)),\(macLitKeyNumber(value.y)),\(macLitKeyNumber(value.z)),\(macLitKeyNumber(value.w))"
}

private func macLitKeyUUID(_ value: UUID?) -> String {
    value?.uuidString ?? "nil"
}

private func macLitKeyTransform(_ value: MacUVTransform) -> String {
    "\(macLitKeyNumber(value.offsetU))|\(macLitKeyNumber(value.offsetV))|\(macLitKeyNumber(value.scaleU))|\(macLitKeyNumber(value.scaleV))|\(macLitKeyNumber(value.rotation))"
}

/// The lit-instance key — a Swift mirror of the trunk's
/// `Materials.faceLit` key (`Materials.kt`), field for field
/// in the trunk's order, with the TE glow FIRST (the
/// `MAP_EMISSIVE` batching analogue, `llvovolume.cpp:6127–
/// 6137`). Two faces with the same key are render-identical on
/// the lit path; any parameter that differs must change the
/// key. The masked sibling has its own key (no `uGlow`
/// parameter) — glowing masks never reach this builder, because
/// `macLitVariant` routes them UNLIT first.
func macLitInstanceKey(_ params: MacLitFaceParameters) -> String {
    "lit|\(macLitKeyNumber(params.glow))|\(macLitKeyVec4(params.color))|\(macLitKeyUUID(params.texture))|\(macLitKeyNumber(params.repeatU))|\(macLitKeyNumber(params.repeatV))|\(macLitKeyNumber(params.offsetU))|\(macLitKeyNumber(params.offsetV))|\(macLitKeyNumber(params.rotation))|\(macLitKeyNumber(params.roughness))|\(macLitKeyNumber(params.metallic))|\(macLitKeyVec3(params.baseColor))|\(macLitKeyTransform(params.baseColorTransform))|\(macLitKeyVec3(params.emissive))|\(macLitKeyUUID(params.normalTexture))|\(macLitKeyTransform(params.normalTransform))|\(macLitKeyUUID(params.mrTexture))|\(macLitKeyTransform(params.mrTransform))|\(macLitKeyUUID(params.emissiveTexture))|\(macLitKeyTransform(params.emissiveTransform))|\(params.doubleSided)"
}

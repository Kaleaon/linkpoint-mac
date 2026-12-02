import Foundation
import simd

// MARK: - Glow / bloom (design §6, E-5; mirror cycle 45) — macOS shell side
//
// Authority is design §6 (pinned official viewer cf58687 —
// spec-capture browser-task:29bf4cd3, 18:28–19:30 CST, all pins
// blob-verified at that commit) and the Android trunk reference
// (`core/scene/Glow.kt`, read at the trunk's E-5 landing — the
// Android working tree is dirty with the loop's unverified
// session-256 work, so no Android file was touched and no Android
// test result is cited here). This file mirrors that shape in Swift
// and owns only the macOS half: the viewer defaults, the pure
// resolvers, and the Filament bloom options the world view applies.
// It needs no framework and no session — it compiles without them.
//
// Viewer chain (`indra/newview/pipeline.cpp`, 11,561 lines):
// `renderFinalize` (`:8027`) runs `generateGlow(&mPostPingMap)`
// (`:8076`) and `combineGlow` (`:8081`) unconditionally every frame;
// the gate is inside `generateGlow` (`:7370`, `if (sRenderGlow)` —
// else it just clears `mGlow[1]`, so the combine adds black, a
// no-op). `sRenderGlow` is set in `LLViewerShaderMgr::setShaders()`
// (`llviewershadermgr.cpp:579`) from the `RenderGlow` setting, and
// forced false if the glow shaders fail to load.
//
// `generateGlow` (`:7367–7475`): the extract reads the TONEMAPPED
// final image (`mPostPingMap`, bound as `DIFFUSE_MAP`, `:7405–7408`)
// — NOT the deferred emissive buffer directly — and writes
// `mGlow[2]`; the blur ping-pongs `mGlow[0]`/`mGlow[1]` with
// `gGlowProgram`, first pass reading `mGlow[2]`, horizontal delta on
// even passes, vertical on odd, ending in `mGlow[1]`; `combineGlow`
// (`:7812–7831`) binds `DEFERRED_DIFFUSE` = the tonemapped image and
// `DEFERRED_EMISSIVE` = `mGlow[1]` and draws a screen triangle
// through `gGlowCombineProgram`. The combine shader is
// `class1/interface/glowcombineF.glsl` (38 lines, all lowercase —
// the `class1/effects/glowCombineF.glsl` path 404s at cf58687) and
// is a pure per-pixel addition: `frag_color =
// texture(diffuseRect, tc) + texture(emissiveRect, tc)` — no
// strength, clamping or tonemapping.
//
// Extract (`class1/effects/glowExtractF.glsl`, 63 lines): `lum =
// smoothstep(minLuminance, minLuminance + 1, dot(col.rgb,
// lumWeights))`, `warmth` the same shape over the max weighted
// channel; `frag_color.a = max(col.a, mix(lum, warmth,
// warmthAmount) * maxExtractAlpha)`. The `minLuminance` uniform is
// HARDCODED to 9999 (`pipeline.cpp:7381`) — the
// `RenderGlowMinLuminance` setting (default 9999,
// `settings.xml:9018`) is never read and is effectively inert — so
// at the defaults lum and warmth are 0 and the extract alpha is
// just the image alpha. The brightness auto-glow path never
// triggers at the defaults; the glow that reaches the blur is the
// image alpha, which the separate PASS_GLOW pass sets from the
// per-face TE glow (see below). The noise/dither path binds
// `mTrueNoiseMap` — a PROCEDURAL 128×128 texture
// (`ll_frand()*2-1`, `GL_RGB16F`, `TFO_POINT`), created in
// `createGLBuffers` — not an asset and not IMG_BLOOM1, so there is
// no default UUID for it; it is on by default (`RenderGlowNoise`
// = 1).
//
// Object side: a face registers into PASS_GLOW (or PASS_GLTF_GLOW)
// when `!is_alpha && sRenderGlow && te->getGlow() > 0.f`
// (`llvovolume.cpp:6940–6950`, in `genDrawInfo`; `PASS_GLTF_GLOW`
// `:6944` when `gltf_mat`, `PASS_GLOW` `:6948` otherwise) — glow
// does NOT need fullbright. The normal pass is registered FIRST in
// the same loop iteration, so a glowing opaque face renders in BOTH
// passes and lit shading is preserved; `is_alpha` faces get no glow
// pass. The TE glow becomes the alpha of the per-vertex emissive
// attribute (`LLColor4U(0, 0, 0, glow)`, `llface.cpp:2133–2171`,
// glow scaled 0–255), and `rebuildGeom`
// (`llvovolume.cpp:5917–5920`) only sets an `emissive` flag — the
// `MAP_EMISSIVE` OR-ing into all eight vertex masks happens at
// `:6127–6137`, to preserve batching. The PBR opaque path does NOT
// consume TE glow: `pbropaqueV.glsl` has no emissive vertex input
// and `pbropaqueF.glsl:103–104/:119–120` emissive is material
// `emissiveColor * emissiveMap` only (alpha 0) — TE glow's rendering
// path is the separate glow pass, not the PBR emissive output. The
// `TYPE_EMISSIVE`-alpha → image-alpha formula is PINNED (session 258
// spec-capture, browser-task:a4cc2a35): legacy
// `gDeferredEmissiveProgram` writes `a = diffuse texture alpha ×
// vertex alpha` (`emissiveF.glsl:36`) with an additive, alpha-only blend
// (`lldrawpoolsimple.cpp:45–71`); PBR `gPBRGlowProgram` writes `frag
// alpha = max-channel of emissiveColor × srgb(emissiveMap) × vertex
// alpha` (`pbrglowF.glsl:57–61, :65–66`), drawn only for the
// non-alpha-masked PBR pool (`lldrawpoolpbropaque.cpp:76–92`); alpha
// faces are second-drawn into the alpha channel by the alpha pool
// (`lldrawpoolalpha.cpp:832–846`). Tonemap passes alpha through and
// the extract reads it (`glowExtractF.glsl:60–61`). NOT verified at
// cf58687 (stated, not guessed): whether a registered glTF MASK
// `PASS_GLTF_GLOW` is ever drawn — the trunk does not guess it, and
// neither does this shell (see `LitMaterial.swift`).
//
// macOS mapping (Filament route DECIDED — the open design question
// is closed): Filament 1.81's built-in bloom (`View.setBloomOptions`,
// `Options.h:271–383` at v1.81.0), NOT a custom extract/blur/combine
// chain. Mapping, all from the viewer defaults below:
// - `RenderGlow` → `BloomOptions.enabled` (+ the post-processing
//   gate — bloom only runs with post-processing on, so the view is
//   post-processed iff glow is on, exactly like the viewer's
//   `sRenderGlow` gate inside `generateGlow`).
// - `RenderGlowStrength` 0.325 → `strength` (Filament range 0–1).
// - `RenderGlowResolutionPow` 9 → `resolution` =
//   `macGlowBufferResolution` = 512 (Filament: minor-axis
//   resolution, silently clamped to `[2^levels, min(original,
//   4096)]`).
// - `RenderGlowIterations` 2 → `levels` = kernel passes = 4
//   (Filament: "number of successive blurs", 3–12; the resolver
//   clamps into that range).
// - Combine is pure addition → `blendMode` ADD (Filament:
//   "modulated by the strength parameter and added to the scene").
// - `threshold` = true: Filament applies "a threshold at 1.0 on the
//   source image" (`Options.h:251–253`). That is what makes the
//   mapping work: the trunk's unlit materials already add `uGlow`
//   to the fragment colour (`prim.mat:54`), so a glowing face
//   exceeds 1.0 and the threshold picks it up — the analogue of the
//   viewer's alpha-driven extract, which has no Filament
//   counterpart. The mismatch is recorded honestly: Filament blooms
//   ANY pixel over 1.0, not only glow faces, while the viewer
//   blooms only the glow alpha (auto-glow inert at the defaults).
//   The trunk's materials tone-map in-shader (`toneMapSky`) and
//   stay ≤ 1.0 without the `uGlow` additive, so in practice the
//   threshold fires on glowing faces; on-device tuning is owed,
//   not faked. The macOS shell has no Filament materials yet — the
//   same `uGlow` additive is the world view's job when its
//   materials land, and the mismatch carries over unchanged.
// - `RenderGlowWidth` 1.3 has NO Filament analogue — Filament's
//   blur spread comes from `resolution` + `levels`, not a sample
//   width; the viewer `delta = width / glow_res` (halved when
//   `pow < 9`) is kept here for the record and for the mirror
//   shells. There is NO width knob in the Settings pane.
// - `RenderGlowHDR` 0 → the viewer glow buffers are `GL_RGBA`;
//   Filament bloom works on its own HDR buffer — no shell action.
// - The noise/dither path has no Filament analogue (no noise input
//   on `BloomOptions`) and is dropped.
// - Tone mapping: the trunk's materials already output
//   display-ready colour, so the view uses `ToneMapping.LINEAR`
//   when post-processing is on — the post chain must not tone-map
//   twice. Same rule for the macOS world view when it lands.
// - `RenderGlowMinLuminance` is inert in the viewer (hardcoded
//   9999) and is carried here only as the default, so a future
//   settings UI cannot "fix" it into doing something the viewer
//   does not do. The Settings pane shows it read-only, never as
//   an editable field.

/// The viewer's `RenderGlow` default (`settings.xml:8970`, cf58687).
let macGlowDefault = true

/// The viewer's `RenderGlowIterations` default (`settings.xml:8981`).
let macGlowIterationsDefault = 2

/// The viewer's `RenderGlowLumWeights` default (`settings.xml:8992`).
let macGlowLumWeightsDefault = SIMD3<Float>(1, 0, 0)

/// The viewer's `RenderGlowMaxExtractAlpha` default
/// (`settings.xml:9007`).
let macGlowMaxExtractAlphaDefault: Float = 0.25

/// The viewer's `RenderGlowMinLuminance` default
/// (`settings.xml:9018`). INERT: `generateGlow` hardcodes 9999
/// (`pipeline.cpp:7381`) and never reads the setting — carried as
/// the default only (see the file header).
let macGlowMinLuminanceDefault: Float = 9999

/// The viewer's `RenderGlowResolutionPow` default
/// (`settings.xml:9029`).
let macGlowResolutionPowDefault = 9

/// The viewer's `RenderGlowHDR` default (`settings.xml:9040`).
let macGlowHDRDefault = false

/// The viewer's `RenderGlowStrength` default (`settings.xml:9051`).
let macGlowStrengthDefault: Float = 0.325

/// The viewer's `RenderGlowWarmthAmount` default
/// (`settings.xml:9062`).
let macGlowWarmthAmountDefault: Float = 0

/// The viewer's `RenderGlowWarmthWeights` default
/// (`settings.xml:9073`).
let macGlowWarmthWeightsDefault = SIMD3<Float>(1, 0.5, 0.7)

/// The viewer's `RenderGlowWidth` default (`settings.xml:9088`).
/// Kept for the record (the blur delta) — NO Filament analogue,
/// no Settings knob.
let macGlowWidthDefault: Float = 1.3

/// The viewer's `RenderGlowNoise` default (`settings.xml:9099`).
/// Dropped in the Filament route (no noise input on
/// `BloomOptions`) — carried as the default only.
let macGlowNoiseDefault = true

/// The twelve `RenderGlow*` settings, all at their viewer defaults.
/// A Swift mirror of Android `GlowSettings`, field for field,
/// default for default.
struct MacGlowSettings: Codable, Equatable {
    var enabled: Bool = macGlowDefault
    var iterations: Int = macGlowIterationsDefault
    var lumWeights: SIMD3<Float> = macGlowLumWeightsDefault
    var maxExtractAlpha: Float = macGlowMaxExtractAlphaDefault
    var minLuminance: Float = macGlowMinLuminanceDefault
    var resolutionPow: Int = macGlowResolutionPowDefault
    var hdr: Bool = macGlowHDRDefault
    var strength: Float = macGlowStrengthDefault
    var warmthAmount: Float = macGlowWarmthAmountDefault
    var warmthWeights: SIMD3<Float> = macGlowWarmthWeightsDefault
    var width: Float = macGlowWidthDefault
    var noise: Bool = macGlowNoiseDefault

    static let viewerDefaults = MacGlowSettings()

    // Codable for SIMD3<Float>: encode as [x, y, z] arrays, the
    // same shape the base `Vec3` serialises to.
    enum CodingKeys: String, CodingKey {
        case enabled, iterations, lumWeights, maxExtractAlpha,
             minLuminance, resolutionPow, hdr, strength,
             warmthAmount, warmthWeights, width, noise
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        iterations = try container.decode(Int.self, forKey: .iterations)
        lumWeights = try Self.decodeVec3(container, key: .lumWeights)
        maxExtractAlpha = try container.decode(Float.self, forKey: .maxExtractAlpha)
        minLuminance = try container.decode(Float.self, forKey: .minLuminance)
        resolutionPow = try container.decode(Int.self, forKey: .resolutionPow)
        hdr = try container.decode(Bool.self, forKey: .hdr)
        strength = try container.decode(Float.self, forKey: .strength)
        warmthAmount = try container.decode(Float.self, forKey: .warmthAmount)
        warmthWeights = try Self.decodeVec3(container, key: .warmthWeights)
        width = try container.decode(Float.self, forKey: .width)
        noise = try container.decode(Bool.self, forKey: .noise)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(iterations, forKey: .iterations)
        try container.encode([lumWeights.x, lumWeights.y, lumWeights.z], forKey: .lumWeights)
        try container.encode(maxExtractAlpha, forKey: .maxExtractAlpha)
        try container.encode(minLuminance, forKey: .minLuminance)
        try container.encode(resolutionPow, forKey: .resolutionPow)
        try container.encode(hdr, forKey: .hdr)
        try container.encode(strength, forKey: .strength)
        try container.encode(warmthAmount, forKey: .warmthAmount)
        try container.encode([warmthWeights.x, warmthWeights.y, warmthWeights.z], forKey: .warmthWeights)
        try container.encode(width, forKey: .width)
        try container.encode(noise, forKey: .noise)
    }

    private static func decodeVec3(
        _ container: KeyedDecodingContainer<CodingKeys>,
        key: CodingKeys
    ) throws -> SIMD3<Float> {
        let values = try container.decode([Float].self, forKey: key)
        guard values.count == 3 else {
            throw DecodingError.dataCorruptedError(
                forKey: key, in: container,
                debugDescription: "Expected 3 floats for a glow weight vector, got \(values.count).")
        }
        return SIMD3<Float>(values[0], values[1], values[2])
    }
}

/// The Filament-side bloom options for one sync. `levels` is the
/// viewer kernel pass count clamped into Filament's 3–12 range;
/// `threshold` is always true (see the file header — the 1.0
/// threshold is the mechanism that selects glowing faces);
/// `blendAdditive` is always true (the viewer's combine is a pure
/// addition). A Swift mirror of Android `GlowBloomOptions`.
struct MacGlowBloomOptions: Equatable {
    var enabled: Bool
    var strength: Float
    var resolution: Int
    var levels: Int
    var threshold: Bool
    var blendAdditive: Bool
}

/// Filament's `BloomOptions.levels` range (`Options.h:219–225`,
/// v1.81.0).
let macGlowFilamentLevelsMin = 3
let macGlowFilamentLevelsMax = 12

/// The viewer's glow-buffer resolution (`createGLBuffers`,
/// `pipeline.cpp`): `glow_res = llmax(1, llmin(512, 1 <<
/// RenderGlowResolutionPow))`. NOTE: `generateGlow` itself clamps
/// to 1024 (`:7421–7422`) — the buffers are allocated at the
/// 512-clamped size, so the buffer clamp is the one the shell uses;
/// the 1024 clamp only feeds the blur `delta` (see
/// `macGlowBlurDelta`).
func macGlowBufferResolution(resolutionPow: Int) -> Int {
    max(1, min(512, 1 << resolutionPow.clamped(to: 0...30)))
}

/// The viewer's blur kernel pass count (`generateGlow`,
/// `pipeline.cpp:7424`): `kernel = RenderGlowIterations * 2` — 4
/// passes at the default.
func macGlowBlurPassCount(iterations: Int) -> Int {
    iterations * 2
}

/// The viewer's blur sample delta (`generateGlow`,
/// `pipeline.cpp:7425–7431`): `delta = RenderGlowWidth /
/// glow_res`, halved when `glowResPow < 9`. `glow_res` here uses
/// the `generateGlow` clamp (1024), not the buffer clamp (512) —
/// at the default pow 9 both are 512, so the delta is `1.3 / 512`.
func macGlowBlurDelta(width: Float, resolutionPow: Int) -> Float {
    let glowRes = max(1, min(1024, 1 << resolutionPow.clamped(to: 0...30)))
    let delta = width / Float(glowRes)
    return resolutionPow < 9 ? delta * 0.5 : delta
}

private func macSmoothstep(edge0: Float, edge1: Float, x: Float) -> Float {
    let t = ((x - edge0) / (edge1 - edge0)).clamped(to: 0...1)
    return t * t * (3 - 2 * t)
}

/// The extract's luminance term (`glowExtractF.glsl:48`): `lum =
/// smoothstep(minLuminance, minLuminance + 1, dot(col.rgb,
/// lumWeights))`. At the default `minLuminance` 9999 this is 0 for
/// any real colour — the auto-glow path never triggers (see the file
/// header).
func macGlowExtractLuminance(
    colour: SIMD3<Float>,
    lumWeights: SIMD3<Float>,
    minLuminance: Float
) -> Float {
    macSmoothstep(
        edge0: minLuminance, edge1: minLuminance + 1,
        x: simd_dot(colour, lumWeights))
}

/// The extract's warmth term (`glowExtractF.glsl:49`): `warmth =
/// smoothstep(minLuminance, minLuminance + 1, max(col.r *
/// warmthWeights.r, max(col.g * warmthWeights.g, col.b *
/// warmthWeights.b)))`. Also 0 at the default `minLuminance`.
func macGlowExtractWarmth(
    colour: SIMD3<Float>,
    warmthWeights: SIMD3<Float>,
    minLuminance: Float
) -> Float {
    macSmoothstep(
        edge0: minLuminance, edge1: minLuminance + 1,
        x: max(colour.x * warmthWeights.x,
               max(colour.y * warmthWeights.y,
                   colour.z * warmthWeights.z)))
}

/// The extract's output alpha (`glowExtractF.glsl:61`):
/// `frag_color.a = max(col.a, mix(lum, warmth, warmthAmount) *
/// maxExtractAlpha)`. At the defaults (`minLuminance` 9999 → lum =
/// warmth = 0) this is just the image alpha — the glow that reaches
/// the blur is the PASS_GLOW alpha.
func macGlowExtractAlpha(
    imageAlpha: Float,
    luminance: Float,
    warmth: Float,
    maxExtractAlpha: Float,
    warmthAmount: Float
) -> Float {
    let mixed = luminance + (warmth - luminance) * warmthAmount
    return max(imageAlpha, mixed * maxExtractAlpha)
}

/// The app-side resolver: viewer `RenderGlow*` settings → the
/// Filament bloom options the view applies (see the file header
/// for the mapping and its honest mismatch). Pure — the app
/// decides whether the result is worth re-applying. A Swift mirror
/// of Android `resolveGlowBloom`.
func macResolveGlowBloom(
    enabled: Bool,
    settings: MacGlowSettings = .viewerDefaults
) -> MacGlowBloomOptions {
    MacGlowBloomOptions(
        enabled: enabled,
        strength: settings.strength.clamped(to: 0...1),
        resolution: macGlowBufferResolution(resolutionPow: settings.resolutionPow),
        levels: macGlowBlurPassCount(iterations: settings.iterations)
            .clamped(to: macGlowFilamentLevelsMin...macGlowFilamentLevelsMax),
        threshold: true,
        blendAdditive: true
    )
}

// MARK: - Emissive alpha + PASS_GLOW (design §6, E-5 remainder;
// mirror cycle 51; Android trunk session 258, remote 8a01681a)
//
// The cycle-45 piece carried the post-process half (the bloom
// options + the extract resolvers). The remainder is the object
// half: which faces register into the glow pass, how the TE glow
// is encoded, and which faces may still mask. The trunk mapping
// is the Filament forward route: a glowing OPAQUE face stays on
// the LIT material with the TE glow as an emissive additive (see
// `LitMaterial.swift` — `uGlow`), so the fragment exceeds 1.0
// and the bloom threshold fires; a glowing MASK face goes UNLIT,
// where `prim_blend` already carries `uGlow` — the trunk
// analogue of the alpha pool's second draw
// (`lldrawpoolalpha.cpp:832–846`).

/// The PASS_GLOW / PASS_GLTF_GLOW registration rule (design §6,
/// E-5; session 258 spec-capture, browser-task:a4cc2a35; pinned
/// official viewer cf58687, `llvovolume.cpp:6940–6950` in
/// `genDrawInfo`): a face registers into the glow pass when it is
/// not an alpha face, glow rendering is on, and its TE glow is
/// positive. `isAlpha` is the viewer's `is_alpha` — the face's
/// pool type is `POOL_ALPHA` (`:6626`), extended for Blinn-Phong
/// transparency (`:6650–6652`) and set for glTF
/// `ALPHA_MODE_BLEND` (`:6663–6664`). A glTF MASK face is NOT
/// `is_alpha`, so it registers too — but whether that
/// registration is ever drawn is UNVERIFIED (the PBR pool draws
/// glow only for the non-alpha-masked implementation,
/// `lldrawpoolpbropaque.cpp:83`; no other consumer was found), so
/// the shell does not route a glowing mask through the lit path
/// on this rule alone (see `LitMaterial.swift`). A Swift mirror
/// of Android `isGlowFace`. The `glowOn` leg is the adapter's
/// `glowOn` (`MacGlowSessionAdapter`) at the world-view call site.
func macIsGlowFace(isAlpha: Bool, glowOn: Bool, glow: Float) -> Bool {
    !isAlpha && glowOn && glow > 0
}

/// The TE glow as the `TYPE_EMISSIVE` vertex-attribute alpha
/// (design §6, E-5; pinned `llface.cpp:2133–2171`,
/// `rebuild_emissive`): `glow = (U8)llclamp((S32)(tep->getGlow()
/// * 255), 0, 255)` — the `(S32)` cast truncates toward zero, so
/// 0.5 encodes as 127, not 128. The attribute's RGB is `(0, 0,
/// 0)`; only the alpha carries glow. A Swift mirror of Android
/// `glowAlphaByte`.
func macGlowAlphaByte(glow: Float) -> Int {
    Swift.min(Swift.max(Int(glow * 255), 0), 255)
}

/// The glow leg of `LLFace::canRenderAsMask` (design §6, E-5;
/// pinned `llface.cpp:1162`, glow test `:1192–1194`): "glowing
/// masks are hard to implement - don't mask". The full rule has
/// two more conjuncts — face alpha `== 1.0` and the texture being
/// an alpha mask — which are caller-side; this pins the glow leg
/// only. A face that fails it is routed to the alpha list instead
/// (`llvovolume.cpp:5972–5994`). A Swift mirror of Android
/// `canRenderAsMask` (the glow leg only — the name says so).
func macCanRenderAsMaskGlowLeg(glow: Float) -> Bool {
    glow == 0
}

// MARK: - Clamping helpers (file-local)
//
// `Glow.swift` clamps floats and ints (`strength` into 0...1, the
// resolution power into 0...30, the levels into Filament's 3...12).
// The tree's only other `clamped(to:)` helpers are `private
// extension`s — Float in `PunctualLight.swift`, Double in
// `WaterGlint.swift` — so they are invisible here, and there is no
// Int version anywhere in the repo; without these the file does not
// compile. Found by the cycle-46 verification: the vectors
// transliterate the formulas in Python and the balance scanner only
// counts delimiters, so neither caught the missing symbols. Each
// file defines its own, per the tree's pattern.
private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

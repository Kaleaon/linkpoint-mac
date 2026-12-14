import Foundation

// Mirror cycle 554 (macOS) — lit-shader normal ordering +
// exposure-independent emissive contract.
// Android source: PR #546, merge
// 7fc0b2a0f9e8a061bcbe2a160845a2e65a76fff3 ("Fix normal map
// ordering and use exposure-independent emissive in lit
// shaders", head ec0104f0cd5dbb212d136758d407b14de4cc7756,
// base 671827d3ae528b39da0315f4abba740feb7fc3d4, 14 files:
// 6 .mat + 6 recompiled .filamat + GlowFaceMaterialTest edit +
// new LitShaderContractTest). Semantics mirrored, exactly:
//  - All six lit PBR shaders (static + GPU-skinned x opaque /
//    masked / blended) assign the tangent-space normal BEFORE
//    prepareMaterial(material): Filament transforms
//    material.normal to world-space shading_normal inside
//    prepareMaterial, so a later assignment is ignored by
//    directional + IBL lighting. Order in material(): TE UV
//    transform, gated normal sample, prepareMaterial, then the
//    rest. Gate: static materialParams.uUseNormalMap > 0.5,
//    skinned materialParams.useNormalMap > 0.5; sample is
//    linear (never srgbToLinear), through
//    khrUv(uv, uKhrNormalXform, uKhrNormalRotation), decoded
//    normalize(rgb * 2.0 - 1.0). No map: material.normal stays
//    the geometric normal (flat-normal fallback).
//  - material.emissive = vec4(emissive, 0.0) in all six: the
//    exposure weight 0.0 makes glTF emissive + TextureEntry
//    glow independent of Sunny-16 camera exposure so they can
//    reach Filament's 1.0 bloom threshold (weight 1.0 rendered
//    them near black). Glow additive precedes the assignment:
//    static opaque c.rgb * uGlow, static blend
//    c.rgb * c.a * uGlow, static mask none (glowing masks are
//    routed unlit, cycle 51 LitMaterial), skinned opaque/mask
//    c.rgb * glowStrength, skinned blend
//    c.rgb * c.a * glowStrength.
//
// macOS translation, never an Android/iOS copy: this repo has
// no .mat sources and no Filament engine yet (LitMaterial,
// cycle 51), and Filament-on-Metal material bundles are built
// per-platform, so the Android .filamat binaries are NOT
// mirrored. What lands is the enforceable contract the macOS
// material build must satisfy when the world-view chunk brings
// the six .mat sources in: a catalogue of the six shaders with
// their exact gate/sampler/glow terms, a source audit that
// fails a shader violating ordering/linearity/exposure rules,
// and the pure normal-decode / glow-additive / bloom-reach
// arithmetic. Desktop parameters: the audit runs once per
// session (shared by every world window, like the lit-instance
// cache), its verdict surfaces in the material inspector
// sidebar of the key window and a View-menu status item
// (present but disabled until materials load), and .mat source
// access at build time follows macOS sandbox/file conventions
// (bundled resources, no user-file access needed). Prior work
// credited and untouched: LitMaterial (c51 variant/key/glow),
// Glow/GlowSettings, AmblitMaterial, ProjectorMaterial,
// MacMaterialPrecompile.
//
// Defects in the Android slice deliberately not copied:
//  - LitShaderContractTest matched substrings anywhere in the
//    file, so a comment quoting the right line could pass a
//    broken shader, and it checked only the first
//    material.normal match. The audit here strips comments and
//    requires exactly one normal assignment, exactly one
//    prepareMaterial call, and exactly one emissive assignment.
//  - Its linear-sample check was per-line, missing a
//    srgbToLinear wrapped across lines; the audit here checks
//    the whole statement around each sampler use.
//  - normalize(rgb * 2.0 - 1.0) is NaN for a flat mid-grey
//    texel (0.5, 0.5, 0.5); the decode contract falls back to
//    the geometric tangent-space normal (0, 0, 1) instead.
//  - Non-finite gate/glow inputs propagated silently; they are
//    rejected here (gate closed, additive zero).
// Pure contract only: no .mat sources, no matc, no Filament
// wiring yet (catch-up G-554-mac-1). UNVERIFIED-ON-APPLE.

/// One of the six lit PBR shaders in the Android PR #546 set.
public enum MacLitShader554: String, CaseIterable {
    case primLit = "prim_lit.mat"
    case primLitMask = "prim_lit_mask.mat"
    case primLitBlend = "prim_lit_blend.mat"
    case primLitSkinned = "prim_lit_skinned.mat"
    case primLitSkinnedMask = "prim_lit_skinned_mask.mat"
    case primLitSkinnedBlend = "prim_lit_skinned_blend.mat"

    public var isSkinned: Bool {
        switch self {
        case .primLit, .primLitMask, .primLitBlend: return false
        case .primLitSkinned, .primLitSkinnedMask, .primLitSkinnedBlend: return true
        }
    }

    public var isBlend: Bool {
        self == .primLitBlend || self == .primLitSkinnedBlend
    }

    /// Exact normal-map gate expression in the shader source.
    public var normalGate: String {
        isSkinned
            ? "materialParams.useNormalMap > 0.5"
            : "materialParams.uUseNormalMap > 0.5"
    }

    /// Exact normal-map sampler name in the shader source.
    public var normalSampler: String {
        isSkinned ? "materialParams_normalMap" : "materialParams_uNormalMap"
    }

    /// Exact glow additive statement, or nil where the shader
    /// carries no glow term (static mask: glowing masks route
    /// unlit per cycle 51, so prim_lit_mask has no uGlow).
    public var glowStatement: String? {
        switch self {
        case .primLit: return "emissive += c.rgb * materialParams.uGlow;"
        case .primLitMask: return nil
        case .primLitBlend: return "emissive += c.rgb * c.a * materialParams.uGlow;"
        case .primLitSkinned, .primLitSkinnedMask:
            return "emissive += c.rgb * materialParams.glowStrength;"
        case .primLitSkinnedBlend:
            return "emissive += c.rgb * c.a * materialParams.glowStrength;"
        }
    }

    /// Exposure weight written into material.emissive.w.
    /// 0.0 = exposure-independent (PR #546); 1.0 was the defect.
    public var emissiveExposureWeight: Double { 0.0 }
}

public enum MacLitShaderViolation554: String, Equatable {
    case missingMaterialEntryPoint
    case missingNormalGate
    case normalAssignmentCountNotOne
    case prepareMaterialCountNotOne
    case gateNotBeforeNormalAssignment
    case normalAssignmentNotBeforePrepare
    case normalSampleNotLinear
    case normalDecodeMissing
    case normalUvTransformMissing
    case emissiveAssignmentCountNotOne
    case emissiveWeightNotZero
    case glowStatementMissingOrAfterEmissive
    case missingSource
}

public enum MacLitShaderContract554 {
    /// Filament bloom threshold the emissive must reach.
    public static let bloomThreshold = 1.0

    /// Gate decision: strictly greater than 0.5, finite only.
    public static func useNormalMap(flag: Double) -> Bool {
        flag.isFinite && flag > 0.5
    }

    /// Tangent-space normal decode: normalize(rgb * 2 - 1),
    /// with the flat-texel / non-finite fallback to (0, 0, 1)
    /// instead of the shader's NaN.
    public static func decodeNormal(
        r: Double, g: Double, b: Double
    ) -> (x: Double, y: Double, z: Double) {
        guard r.isFinite, g.isFinite, b.isFinite else { return (0, 0, 1) }
        let x = r * 2.0 - 1.0
        let y = g * 2.0 - 1.0
        let z = b * 2.0 - 1.0
        let length = (x * x + y * y + z * z).squareRoot()
        guard length > 0, length.isFinite else { return (0, 0, 1) }
        return (x / length, y / length, z / length)
    }

    /// TE glow additive for a shader, mirroring its exact term:
    /// blend scales by face alpha, static mask adds nothing.
    /// Non-finite inputs add nothing rather than NaN emissive.
    public static func glowAdditive(
        shader: MacLitShader554,
        colorR: Double, colorG: Double, colorB: Double,
        alpha: Double, glow: Double
    ) -> (r: Double, g: Double, b: Double) {
        guard shader.glowStatement != nil,
              colorR.isFinite, colorG.isFinite, colorB.isFinite,
              alpha.isFinite, glow.isFinite
        else { return (0, 0, 0) }
        let scale = shader.isBlend ? alpha * glow : glow
        return (colorR * scale, colorG * scale, colorB * scale)
    }

    /// With exposure weight 0.0 the emissive reaches bloom iff
    /// any channel meets the 1.0 threshold, independent of
    /// camera exposure. Non-finite channels never reach it.
    public static func reachesBloom(r: Double, g: Double, b: Double) -> Bool {
        [r, g, b].contains { $0.isFinite && $0 >= bloomThreshold }
    }

    // MARK: - Source audit

    /// Strip // and /* */ comments so quoted contract text in a
    /// comment cannot satisfy the audit (Android test defect).
    public static func stripComments(_ source: String) -> String {
        var out = ""
        var i = source.startIndex
        while i < source.endIndex {
            let next = source.index(after: i)
            if source[i] == "/", next < source.endIndex, source[next] == "/" {
                while i < source.endIndex, source[i] != "\n" {
                    i = source.index(after: i)
                }
            } else if source[i] == "/", next < source.endIndex, source[next] == "*" {
                i = source.index(after: next)
                while i < source.endIndex {
                    let n = source.index(after: i)
                    if source[i] == "*", n < source.endIndex, source[n] == "/" {
                        i = source.index(after: n)
                        break
                    }
                    i = n
                }
                out += " "
            } else {
                out.append(source[i])
                i = next
            }
        }
        return out
    }

    private static func occurrences(of needle: String, in haystack: String) -> [Int] {
        var result: [Int] = []
        var searchFrom = haystack.startIndex
        while let range = haystack.range(of: needle, range: searchFrom..<haystack.endIndex) {
            result.append(haystack.distance(from: haystack.startIndex, to: range.lowerBound))
            searchFrom = range.upperBound
        }
        return result
    }

    /// Audit one .mat source against the PR #546 contract.
    /// Empty result = compliant.
    public static func audit(
        source: String, shader: MacLitShader554
    ) -> [MacLitShaderViolation554] {
        let src = stripComments(source)
        var violations: [MacLitShaderViolation554] = []

        guard let entry = src.range(of: "void material(inout MaterialInputs material)") else {
            return [.missingMaterialEntryPoint]
        }
        let body = String(src[entry.lowerBound...])

        let gates = occurrences(of: "if (\(shader.normalGate))", in: body)
        if gates.isEmpty { violations.append(.missingNormalGate) }

        let normals = occurrences(of: "material.normal =", in: body)
        if normals.count != 1 { violations.append(.normalAssignmentCountNotOne) }

        let prepares = occurrences(of: "prepareMaterial(material);", in: body)
        if prepares.count != 1 { violations.append(.prepareMaterialCountNotOne) }

        if let gate = gates.first, let normal = normals.first, gate >= normal {
            violations.append(.gateNotBeforeNormalAssignment)
        }
        if let normal = normals.first, let prepare = prepares.first, normal >= prepare {
            violations.append(.normalAssignmentNotBeforePrepare)
        }

        // Linear sampling: no statement using the normal sampler
        // may pass through srgbToLinear, even across lines.
        for statement in body.split(separator: ";") {
            let text = String(statement)
            if text.contains(shader.normalSampler), text.contains("texture("),
               text.contains("srgbToLinear") {
                violations.append(.normalSampleNotLinear)
                break
            }
        }
        if !body.contains("texture(\(shader.normalSampler), nuv).rgb * 2.0 - 1.0") {
            violations.append(.normalDecodeMissing)
        }
        if !body.contains("khrUv(uv, materialParams.uKhrNormalXform, materialParams.uKhrNormalRotation)") {
            violations.append(.normalUvTransformMissing)
        }

        let emissives = occurrences(of: "material.emissive =", in: body)
        if emissives.count != 1 { violations.append(.emissiveAssignmentCountNotOne) }
        if !body.contains("material.emissive = vec4(emissive, 0.0);")
            || body.contains("material.emissive = vec4(emissive, 1.0);") {
            violations.append(.emissiveWeightNotZero)
        }

        if let glow = shader.glowStatement {
            let glowAt = occurrences(of: glow, in: body).first
            if glowAt == nil || (emissives.first != nil && glowAt! >= emissives.first!) {
                violations.append(.glowStatementMissingOrAfterEmissive)
            }
        }
        return violations
    }

    /// Audit the full six-shader set; a missing source is a
    /// violation, never silently skipped. Result keyed by
    /// shader, only non-compliant shaders present.
    public static func auditAll(
        sources: [MacLitShader554: String]
    ) -> [MacLitShader554: [MacLitShaderViolation554]] {
        var result: [MacLitShader554: [MacLitShaderViolation554]] = [:]
        for shader in MacLitShader554.allCases {
            guard let source = sources[shader] else {
                result[shader] = [.missingSource]
                continue
            }
            let violations = audit(source: source, shader: shader)
            if !violations.isEmpty { result[shader] = violations }
        }
        return result
    }

    // MARK: - macOS surface descriptors

    /// View-menu status item: present but disabled until the
    /// material set has loaded and been audited this session.
    public static func menuStatus(audited: Bool, compliant: Bool) -> (title: String, enabled: Bool) {
        if !audited { return ("Lit Shader Contract: Not Audited", false) }
        return compliant
            ? ("Lit Shader Contract: Compliant (6/6)", true)
            : ("Lit Shader Contract: Violations Found", true)
    }

    /// Material-inspector sidebar summary for the key window.
    public static func inspectorSummary(
        violations: [MacLitShader554: [MacLitShaderViolation554]]
    ) -> String {
        if violations.isEmpty {
            return "All 6 lit shaders assign normals before prepareMaterial and use exposure-independent emissive."
        }
        let names = violations.keys.map(\.rawValue).sorted().joined(separator: ", ")
        return "Lit shader contract violations in: \(names)."
    }
}

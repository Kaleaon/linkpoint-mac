import Foundation

// MARK: - macOS weather_precip material policy (mirror cycle 438)
//
// Android PR63 (e3118ece, issue #47) fixed
// app/src/main/assets/materials/weather_precip.mat so it
// compiles under Filament 1.81.0 filamat-android GLSL ES 3.00:
//   * `flipUV : false` added — UV0 carries signed quad corners
//     in [-0.5, +0.5]^2 and UV1 carries per-drop seeds; a UV
//     flip would corrupt both.
//   * Vertex stage reads `material.uv0` / `material.uv1`
//     instead of `getUV0()` / `getUV1()`, which exist only in
//     the fragment stage.
//   * The local `active` was renamed `dropActive` in both
//     stages — `active` is a reserved keyword in GLSL ES 3.00.
//   * A regression test pins the header, the 11 WeatherRenderer
//     uniforms with types, and the three hazards above; the
//     fragment still premultiplies RGB by finalAlpha.
//
// macOS translation — NOT a copy. There is no weather_precip
// material or WeatherRenderer in the mac shell yet, and the
// Filament Metal view itself is still pending (cycle 437), so
// this lands the material contract + a source validator the
// future material bundle is checked against, expressed in
// macOS parameters:
//   * The .mat source language is GLSL regardless of backend:
//     matc cross-compiles it to Metal, so the GLSL ES 3.00
//     reserved-word and stage-availability hazards apply at
//     authoring time exactly as on Android — a material that
//     only fails on one platform's matc is a parity bug.
//   * flipUV stays false and is never compensated in-shader:
//     Metal's UV origin differs from OpenGL's, but the signed
//     corner/seed encoding is data, not texture sampling, so
//     the material flag — not a shader flip — governs it.
//   * Multi-window: one compiled material is shared, but each
//     window's world view owns its own material instance,
//     because uCameraPos (and therefore near/far fade) is
//     per-window camera state; density/kind/tint are shared
//     weather state fed identically to every instance.
//   * No menu-bar or Settings surface is added here: precip
//     follows region weather, it is not a user toggle in the
//     Android contract either.
// Base untouched (U-67); nothing compiles a real material yet
// — honestly dormant, never faked parity.

/// The pinned weather_precip.mat contract (Android PR63).
enum MacWeatherPrecipMaterialPolicy {
    static let materialName = "weather_precip"
    static let shadingModel = "unlit"
    static let blending = "transparent"
    static let vertexDomain = "world"
    static let depthCulling = true
    static let depthWrite = false
    static let doubleSided = true
    /// Signed UV0 corners / UV1 seeds must survive unflipped.
    static let flipUV = false
    static let requires = ["uv0", "uv1"]

    /// The 11 WeatherRenderer uniforms, name -> Filament type,
    /// in declaration order.
    static let parameters: [(name: String, type: String)] = [
        ("uCameraPos", "float3"),
        ("uVolumeSize", "float3"),
        ("uTime", "float"),
        ("uDensity", "float"),
        ("uKind", "float"),
        ("uFallSpeed", "float"),
        ("uWindDrift", "float2"),
        ("uDropSize", "float2"),
        ("uSwayAmp", "float"),
        ("uTint", "float3"),
        ("uLightningBoost", "float"),
    ]

    /// Fragment output line: premultiplied alpha for Filament
    /// transparent blending.
    static let premultiplyLine =
        "material.baseColor = vec4(litTint * finalAlpha, finalAlpha);"

    /// Per-window instance parameters (camera-dependent) vs
    /// shared weather parameters fed to every window instance.
    static let perWindowParameters = ["uCameraPos"]
    static var sharedParameters: [String] {
        parameters.map(\.name).filter { !perWindowParameters.contains($0) }
    }

    enum Violation: Equatable {
        case missingFlipUVFalse
        case vertexUsesFragmentOnlyUVGetter(String)
        case vertexMissingMaterialUV(String)
        case reservedActiveKeyword(stage: String)
        case missingParameter(name: String, type: String)
        case missingPremultiply
        case missingRequiresUV
    }

    /// Validate .mat source text against the PR63 contract.
    /// String-level, matching Android's regression test: this
    /// guards authoring hazards, it does not replace matc.
    static func validate(source: String) -> [Violation] {
        var violations: [Violation] = []
        let vertex = section(of: source, from: "vertex {", to: "fragment {")
        let fragment = section(of: source, from: "fragment {", to: nil)

        if !contains(source, pattern: #"flipUV\s*:\s*false"#) {
            violations.append(.missingFlipUVFalse)
        }
        if !contains(source, pattern: #"requires\s*:\s*\[\s*uv0\s*,\s*uv1\s*\]"#) {
            violations.append(.missingRequiresUV)
        }
        for getter in ["getUV0(", "getUV1("] where vertex.contains(getter) {
            violations.append(.vertexUsesFragmentOnlyUVGetter(getter))
        }
        for field in ["material.uv0", "material.uv1"]
        where !vertex.contains(field) {
            violations.append(.vertexMissingMaterialUV(field))
        }
        // Word-boundary: dropActive is fine, bare `active` is not.
        if contains(vertex, pattern: #"\bactive\b"#) {
            violations.append(.reservedActiveKeyword(stage: "vertex"))
        }
        if contains(fragment, pattern: #"\bactive\b"#) {
            violations.append(.reservedActiveKeyword(stage: "fragment"))
        }
        for parameter in parameters {
            let pattern = #"type\s*:\s*"# + parameter.type
                + #"\s*,\s*name\s*:\s*"# + parameter.name + #"\b"#
            if !contains(source, pattern: pattern) {
                violations.append(
                    .missingParameter(name: parameter.name, type: parameter.type))
            }
        }
        if !fragment.contains(premultiplyLine) {
            violations.append(.missingPremultiply)
        }
        return violations
    }

    private static func contains(_ text: String, pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func section(
        of source: String, from start: String, to end: String?
    ) -> String {
        guard let startRange = source.range(of: start) else { return "" }
        let rest = source[startRange.upperBound...]
        if let end, let endRange = rest.range(of: end) {
            return String(rest[..<endRange.lowerBound])
        }
        return String(rest)
    }
}

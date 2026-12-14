import Foundation

// Mirror cycle 554 (macOS) — pinned vectors for
// MacLitShaderContract554 (Android PR #546). Replica-checked
// off-device; UNVERIFIED-ON-APPLE until an Xcode/Appetize run
// executes them (G-554-mac-2).

public enum MacLitShaderContract554Vectors {
    /// A compliant synthetic shader body for a catalogue entry,
    /// built from its exact gate/sampler/glow terms.
    private static func compliantSource(_ shader: MacLitShader554) -> String {
        var src = """
        fragment {
            void material(inout MaterialInputs material) {
                vec2 uv = getUV0() - vec2(0.5);
                if (\(shader.normalGate)) {
                    vec2 nuv = khrUv(uv, materialParams.uKhrNormalXform, materialParams.uKhrNormalRotation);
                    material.normal = normalize(texture(\(shader.normalSampler), nuv).rgb * 2.0 - 1.0);
                }
                prepareMaterial(material);
                vec3 emissive = vec3(0.0);
        """
        if let glow = shader.glowStatement {
            src += "\n        \(glow)"
        }
        src += """

                material.emissive = vec4(emissive, 0.0);
            }
        }
        """
        return src
    }

    public static func pinnedVectors554() -> [(String, Bool)] {
        var v: [(String, Bool)] = []
        let all = MacLitShader554.allCases

        v.append(("catalogue has six shaders", all.count == 6))
        v.append(("three static, three skinned",
                  all.filter { !$0.isSkinned }.count == 3
                      && all.filter(\.isSkinned).count == 3))
        v.append(("static gate spelling",
                  MacLitShader554.primLit.normalGate == "materialParams.uUseNormalMap > 0.5"))
        v.append(("skinned gate spelling",
                  MacLitShader554.primLitSkinnedMask.normalGate == "materialParams.useNormalMap > 0.5"))
        v.append(("static sampler spelling",
                  MacLitShader554.primLitBlend.normalSampler == "materialParams_uNormalMap"))
        v.append(("skinned sampler spelling",
                  MacLitShader554.primLitSkinnedBlend.normalSampler == "materialParams_normalMap"))
        v.append(("static mask has no glow term",
                  MacLitShader554.primLitMask.glowStatement == nil))
        v.append(("skinned mask keeps glow term",
                  MacLitShader554.primLitSkinnedMask.glowStatement
                      == "emissive += c.rgb * materialParams.glowStrength;"))
        v.append(("all exposure weights zero",
                  all.allSatisfy { $0.emissiveExposureWeight == 0.0 }))

        // Gate arithmetic.
        v.append(("gate open above 0.5", MacLitShaderContract554.useNormalMap(flag: 1.0)))
        v.append(("gate closed at 0.5", !MacLitShaderContract554.useNormalMap(flag: 0.5)))
        v.append(("gate closed at 0", !MacLitShaderContract554.useNormalMap(flag: 0.0)))
        v.append(("gate closed on NaN", !MacLitShaderContract554.useNormalMap(flag: .nan)))

        // Normal decode.
        let flat = MacLitShaderContract554.decodeNormal(r: 0.5, g: 0.5, b: 1.0)
        v.append(("flat normal decodes to +Z", flat.x == 0 && flat.y == 0 && flat.z == 1))
        let grey = MacLitShaderContract554.decodeNormal(r: 0.5, g: 0.5, b: 0.5)
        v.append(("mid-grey texel falls back, not NaN",
                  grey.x == 0 && grey.y == 0 && grey.z == 1))
        let nan = MacLitShaderContract554.decodeNormal(r: .nan, g: 0.5, b: 1.0)
        v.append(("non-finite texel falls back", nan.z == 1))
        let tilted = MacLitShaderContract554.decodeNormal(r: 1.0, g: 0.5, b: 0.5)
        v.append(("tilted normal unit length",
                  abs(tilted.x - 1.0) < 1e-12 && tilted.y == 0 && tilted.z == 0))

        // Glow additive per exact term.
        let opaque = MacLitShaderContract554.glowAdditive(
            shader: .primLit, colorR: 0.5, colorG: 0.25, colorB: 0.0, alpha: 0.5, glow: 2.0)
        v.append(("opaque glow ignores alpha", opaque.r == 1.0 && opaque.g == 0.5))
        let blend = MacLitShaderContract554.glowAdditive(
            shader: .primLitBlend, colorR: 0.5, colorG: 0.25, colorB: 0.0, alpha: 0.5, glow: 2.0)
        v.append(("blend glow scales by alpha", blend.r == 0.5 && blend.g == 0.25))
        let mask = MacLitShaderContract554.glowAdditive(
            shader: .primLitMask, colorR: 1, colorG: 1, colorB: 1, alpha: 1, glow: 1)
        v.append(("static mask glow adds nothing", mask.r == 0 && mask.g == 0 && mask.b == 0))
        let badGlow = MacLitShaderContract554.glowAdditive(
            shader: .primLit, colorR: 1, colorG: 1, colorB: 1, alpha: 1, glow: .infinity)
        v.append(("non-finite glow adds nothing", badGlow.r == 0))

        // Bloom reach at exposure weight 0.
        v.append(("emissive at threshold blooms",
                  MacLitShaderContract554.reachesBloom(r: 1.0, g: 0, b: 0)))
        v.append(("emissive below threshold does not",
                  !MacLitShaderContract554.reachesBloom(r: 0.99, g: 0.5, b: 0.5)))
        v.append(("NaN emissive does not bloom",
                  !MacLitShaderContract554.reachesBloom(r: .nan, g: 0, b: 0)))

        // Audit: compliant set passes whole.
        var sources: [MacLitShader554: String] = [:]
        for shader in all { sources[shader] = compliantSource(shader) }
        v.append(("compliant six pass auditAll",
                  MacLitShaderContract554.auditAll(sources: sources).isEmpty))
        for shader in all {
            v.append(("\(shader.rawValue) compliant",
                      MacLitShaderContract554.audit(source: compliantSource(shader), shader: shader).isEmpty))
        }

        // Audit: the pre-#546 ordering defect is caught.
        let lateNormal = """
        void material(inout MaterialInputs material) {
            prepareMaterial(material);
            if (materialParams.uUseNormalMap > 0.5) {
                vec2 nuv = khrUv(uv, materialParams.uKhrNormalXform, materialParams.uKhrNormalRotation);
                material.normal = normalize(texture(materialParams_uNormalMap, nuv).rgb * 2.0 - 1.0);
            }
            emissive += c.rgb * materialParams.uGlow;
            material.emissive = vec4(emissive, 0.0);
        }
        """
        v.append(("normal after prepareMaterial caught",
                  MacLitShaderContract554.audit(source: lateNormal, shader: .primLit)
                      .contains(.normalAssignmentNotBeforePrepare)))

        // Audit: exposure weight 1.0 is caught.
        let exposed = compliantSource(.primLit)
            .replacingOccurrences(of: "vec4(emissive, 0.0)", with: "vec4(emissive, 1.0)")
        v.append(("emissive weight 1.0 caught",
                  MacLitShaderContract554.audit(source: exposed, shader: .primLit)
                      .contains(.emissiveWeightNotZero)))

        // Audit: comment-quoted contract text does not pass.
        let commented = """
        // material.normal = normalize(texture(materialParams_uNormalMap, nuv).rgb * 2.0 - 1.0);
        // material.emissive = vec4(emissive, 0.0);
        void material(inout MaterialInputs material) {
            prepareMaterial(material);
        }
        """
        let commentedViolations = MacLitShaderContract554.audit(source: commented, shader: .primLit)
        v.append(("comment-quoted lines do not pass",
                  commentedViolations.contains(.normalAssignmentCountNotOne)
                      && commentedViolations.contains(.emissiveWeightNotZero)))

        // Audit: sRGB-decoded normal sample is caught even when
        // the decode wraps across lines.
        let srgbNormal = compliantSource(.primLit).replacingOccurrences(
            of: "material.normal = normalize(texture(materialParams_uNormalMap, nuv).rgb * 2.0 - 1.0);",
            with: "material.normal = normalize(srgbToLinear(\n texture(materialParams_uNormalMap, nuv).rgb) * 2.0 - 1.0);")
        v.append(("sRGB normal sample caught across lines",
                  MacLitShaderContract554.audit(source: srgbNormal, shader: .primLit)
                      .contains(.normalSampleNotLinear)))

        // Audit: a second normal assignment after prepare is
        // caught by count, not just first-match ordering.
        let twice = compliantSource(.primLit).replacingOccurrences(
            of: "material.emissive = vec4(emissive, 0.0);",
            with: "material.normal = vec3(0.0);\n        material.emissive = vec4(emissive, 0.0);")
        v.append(("second normal assignment caught",
                  MacLitShaderContract554.audit(source: twice, shader: .primLit)
                      .contains(.normalAssignmentCountNotOne)))

        // Audit: missing source is a violation, never skipped.
        var partial = sources
        partial.removeValue(forKey: .primLitSkinnedBlend)
        v.append(("missing shader reported",
                  MacLitShaderContract554.auditAll(sources: partial)[.primLitSkinnedBlend]
                      == [.missingSource]))

        // macOS surface descriptors.
        v.append(("menu disabled before audit",
                  MacLitShaderContract554.menuStatus(audited: false, compliant: false).enabled == false))
        v.append(("menu compliant title",
                  MacLitShaderContract554.menuStatus(audited: true, compliant: true).title
                      == "Lit Shader Contract: Compliant (6/6)"))
        v.append(("inspector summary names violators",
                  MacLitShaderContract554.inspectorSummary(
                      violations: [.primLit: [.emissiveWeightNotZero]])
                      .contains("prim_lit.mat")))

        return v
    }
}

import Foundation

// Golden vectors for mirror cycle 576 (Android PR #582 terrain
// projector shadow-map uniforms, #580). Pure self-check; mirrored
// by the python replica run at landing time. UNVERIFIED-ON-APPLE.

enum MacProjectorShadow576TestVectors {
    static func selfCheck() -> [String] {
        var failed: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failed.append(name) }
        }
        typealias P = MacProjectorShadow576
        let all: Set<String> = [
            P.paramUseShadowMap, P.paramLightSpaceMatrix,
            P.paramShadowMap, P.paramShadowFallback,
        ]
        let identity: [Double] = (0..<16).map {
            $0 % 5 == 0 ? 1 : 0
        }

        // Uniform + material contract.
        check("uniforms", P.requiredUniforms.map(\.name) == [
            "uUseProjShadowMap", "uProjLightSpaceMatrix",
            "uProjShadowMap", "uProjShadow"])
        check("uniform-types", P.requiredUniforms.map(\.type) == [
            "float", "mat4", "sampler2d", "float"])
        check("materials", P.requiredMaterials == [
            "prim_lit", "prim_lit_mask", "prim_lit_blend", "terrain"])
        check("missing-none", P.missingUniforms(declared: all).isEmpty)
        // The #580 terrain: only the analytic fallback declared.
        check("missing-terrain-580",
              P.missingUniforms(declared: [P.paramShadowFallback]) == [
                "uUseProjShadowMap", "uProjLightSpaceMatrix",
                "uProjShadowMap"])
        check("catalog-complete", P.catalogComplete([
            "prim_lit": all, "prim_lit_mask": all,
            "prim_lit_blend": all, "terrain": all]))
        check("catalog-stale-terrain", P.staleMaterials(catalog: [
            "prim_lit": all, "prim_lit_mask": all,
            "prim_lit_blend": all,
            "terrain": [P.paramShadowFallback]]) == ["terrain"])
        check("catalog-absent", P.staleMaterials(catalog: [:])
              == P.requiredMaterials)

        // Matrix validation: exactly 16 finite, nothing else.
        check("matrix-ok", P.validatedMatrix(identity) == identity)
        check("matrix-short", P.validatedMatrix([1, 0, 0]) == nil)
        check("matrix-long",
              P.validatedMatrix(identity + [0]) == nil)
        var nanMatrix = identity; nanMatrix[3] = .nan
        check("matrix-nan", P.validatedMatrix(nanMatrix) == nil)
        var infMatrix = identity; infMatrix[0] = .infinity
        check("matrix-inf", P.validatedMatrix(infMatrix) == nil)
        check("matrix-nil", P.validatedMatrix(nil) == nil)

        // #580 regression: stale terrain writes no trio, no crash,
        // fallback still written, diagnostic surfaced.
        let stale = P.bindingPlan(
            declared: [P.paramShadowFallback],
            hasDepthTexture: true, lightSpaceMatrix: identity,
            lowPowerMode: false, site: .reprojectBind)
        check("stale-writes", stale.writes == [
            .float(name: "uProjShadow", value: 1)])
        check("stale-skipped", stale.skippedMissing == [
            "uUseProjShadowMap", "uProjLightSpaceMatrix",
            "uProjShadowMap"])
        check("stale-disabled", !stale.shadowMapEnabled)
        check("stale-diagnostic",
              stale.diagnosticKey == P.staleMaterialDiagnosticKey)

        // Partial trio: still writes none of the trio.
        let partial = P.bindingPlan(
            declared: [P.paramUseShadowMap, P.paramShadowFallback],
            hasDepthTexture: true, lightSpaceMatrix: identity,
            lowPowerMode: false, site: .reprojectBind)
        check("partial-writes", partial.writes == [
            .float(name: "uProjShadow", value: 1)])
        check("partial-skipped", partial.skippedMissing == [
            "uProjLightSpaceMatrix", "uProjShadowMap"])

        // Nothing declared: no writes at all.
        let none = P.bindingPlan(
            declared: [], hasDepthTexture: true,
            lightSpaceMatrix: identity, lowPowerMode: false,
            site: .terrainRegistration)
        check("none-writes", none.writes.isEmpty)
        check("none-skipped", none.skippedMissing.count == 4)

        // Enabled bind: gate 1, matrix, depth texture, fallback.
        let on = P.bindingPlan(
            declared: all, hasDepthTexture: true,
            lightSpaceMatrix: identity, lowPowerMode: false,
            site: .reprojectBind)
        check("on-enabled", on.shadowMapEnabled)
        check("on-writes", on.writes == [
            .float(name: "uUseProjShadowMap", value: 1),
            .matrix(name: "uProjLightSpaceMatrix",
                    elements: identity),
            .texture(name: "uProjShadowMap", source: .depthMap),
            .float(name: "uProjShadow", value: 1)])
        check("on-clean", on.skippedMissing.isEmpty
              && on.diagnosticKey == nil)

        // Disabled paths bind the white fallback, gate 0, no mat4:
        // no texture, no matrix, Low Power Mode, init sites.
        for (name, plan) in [
            ("no-tex", P.bindingPlan(
                declared: all, hasDepthTexture: false,
                lightSpaceMatrix: identity, lowPowerMode: false,
                site: .reprojectBind)),
            ("no-matrix", P.bindingPlan(
                declared: all, hasDepthTexture: true,
                lightSpaceMatrix: nil, lowPowerMode: false,
                site: .reprojectBind)),
            ("nan-matrix", P.bindingPlan(
                declared: all, hasDepthTexture: true,
                lightSpaceMatrix: nanMatrix, lowPowerMode: false,
                site: .reprojectBind)),
            ("low-power", P.bindingPlan(
                declared: all, hasDepthTexture: true,
                lightSpaceMatrix: identity, lowPowerMode: true,
                site: .reprojectBind)),
            ("register", P.bindingPlan(
                declared: all, hasDepthTexture: true,
                lightSpaceMatrix: identity, lowPowerMode: false,
                site: .terrainRegistration)),
            ("unbind", P.bindingPlan(
                declared: all, hasDepthTexture: false,
                lightSpaceMatrix: nil, lowPowerMode: false,
                site: .textureDestroyUnbind)),
        ] {
            check("off-\(name)", !plan.shadowMapEnabled
                  && plan.writes == [
                    .float(name: "uUseProjShadowMap", value: 0),
                    .texture(name: "uProjShadowMap",
                             source: .fallbackWhite),
                    .float(name: "uProjShadow", value: 1)])
        }
        check("site-fallback-init",
              MacProjectorShadowSite576.terrainRegistration
                .requiresFallbackTextureInit
              && MacProjectorShadowSite576.litParamsInit
                .requiresFallbackTextureInit
              && MacProjectorShadowSite576.textureDestroyUnbind
                .requiresFallbackTextureInit
              && !MacProjectorShadowSite576.reprojectBind
                .requiresFallbackTextureInit)

        // PCF replica.
        check("pcf-consts", P.shadowMapSize == 512
              && P.texelSize == 1.0 / 512.0
              && P.pcfOffsets.count == 4)
        let uv = P.shadowUV(ndcX: 0, ndcY: 0)
        check("uv-centre", uv.0 == 0.5 && uv.1 == 0.5)
        func factor(use: Double = 1, fb: Double = 1,
                    w: Double = 2, uv: (Double, Double)? = (0.5, 0.5),
                    z: Double = 0.5, ndl: Double = 1,
                    depths: [Double]) -> Double {
            P.shadowFactor(useShadowMap: use, fallback: fb,
                           clipW: w, uv: uv, ndcZ: z, nDotL: ndl,
                           sampledDepths: depths)
        }
        // Reversed-Z: sampled <= refDepth is lit.
        check("pcf-all-lit",
              factor(depths: [0.4, 0.4, 0.4, 0.4]) == 1)
        check("pcf-all-shadow",
              factor(depths: [0.6, 0.6, 0.6, 0.6]) == 0)
        check("pcf-half",
              factor(depths: [0.4, 0.6, 0.4, 0.6]) == 0.5)
        check("pcf-quarter",
              factor(depths: [0.4, 0.6, 0.6, 0.6]) == 0.25)
        // Bias floor 0.001 * 0.5 lifts ref to 0.5005 at NdotL 1.
        check("pcf-bias-floor",
              factor(depths: [0.5004, 0.5004, 0.5004, 0.5004]) == 1)
        check("pcf-bias-floor-edge",
              factor(depths: [0.5006, 0.5006, 0.5006, 0.5006]) == 0)
        // Slope bias at NdotL 0: 0.005 * 0.5 = 0.0025.
        check("pcf-bias-slope",
              factor(ndl: 0,
                     depths: [0.5024, 0.5024, 0.5024, 0.5024]) == 1)
        // Fallback paths: gate off, behind, outside, bad inputs.
        check("pcf-gate-off",
              factor(use: 0.5, depths: [0, 0, 0, 0]) == 1)
        check("pcf-behind",
              factor(w: 0, depths: [0, 0, 0, 0]) == 1)
        check("pcf-outside",
              factor(uv: (1.2, 0.5), depths: [0, 0, 0, 0]) == 1)
        check("pcf-nan-depth",
              factor(depths: [.nan, 0, 0, 0]) == 1)
        check("pcf-short-depths", factor(depths: [0, 0]) == 1)
        check("pcf-fallback-value",
              factor(use: 0, fb: 0.3, depths: [0, 0, 0, 0]) == 0.3)
        check("fallback-nan", P.validatedFallback(.nan) == 1)
        check("fallback-clamp", P.validatedFallback(2) == 1
              && P.validatedFallback(-1) == 0)

        // macOS parameters.
        check("mac-params", P.metalVariantRequired
              && P.baseArchitectures == ["macosArm64", "macosX64"]
              && P.perWindowInstances && !P.keyWindowGate
              && P.catalogValidationPerSession
              && !P.windowResizeRebindsShadowMap)

        return failed
    }
}

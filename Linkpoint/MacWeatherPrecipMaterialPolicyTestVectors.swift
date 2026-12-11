import Foundation

// Mirror cycle 438 pinned vectors: the macOS analogue of
// Android's WeatherPrecipMaterialTest (PR63, 2 tests) split
// into per-hazard checks plus the mac-only per-window/shared
// parameter split. Pure string validation — no Filament, no
// matc, no socket. Run from a debug harness / first Xcode
// test target; on this VM verified by the python mirror in
// the cycle record (no Xcode — Apple proof pending).

enum MacWeatherPrecipMaterialPolicyTestVectors {
    /// Minimal source satisfying the whole PR63 contract.
    static let goodSource = """
        material {
            name : weather_precip,
            shadingModel : unlit,
            blending : transparent,
            vertexDomain : world,
            depthCulling : true,
            depthWrite : false,
            doubleSided : true,
            flipUV : false,
            requires : [ uv0, uv1 ],
            parameters : [
                { type : float3, name : uCameraPos },
                { type : float3, name : uVolumeSize },
                { type : float, name : uTime },
                { type : float, name : uDensity },
                { type : float, name : uKind },
                { type : float, name : uFallSpeed },
                { type : float2, name : uWindDrift },
                { type : float2, name : uDropSize },
                { type : float, name : uSwayAmp },
                { type : float3, name : uTint },
                { type : float, name : uLightningBoost },
            ],
        }
        vertex {
            void materialVertex(inout MaterialVertexInputs material) {
                vec2 corner = material.uv0;
                vec2 seed = material.uv1;
                float dropActive = step(seed.x, clamp(materialParams.uDensity, 0.0, 1.0));
            }
        }
        fragment {
            void material(inout MaterialInputs material) {
                prepareMaterial(material);
                vec2 c = getUV0() * 2.0;
                vec2 seed = getUV1();
                float dropActive = step(seed.x, clamp(materialParams.uDensity, 0.0, 1.0));
                float finalAlpha = clamp(dropActive, 0.0, 0.85);
                vec3 litTint = materialParams.uTint;
                material.baseColor = vec4(litTint * finalAlpha, finalAlpha);
            }
        }
        """

    static func pinnedVectors438() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Policy = MacWeatherPrecipMaterialPolicy

        // 1. Contract constants match Android's header test.
        out["headerContract"] = Policy.materialName == "weather_precip"
            && Policy.shadingModel == "unlit"
            && Policy.blending == "transparent"
            && Policy.vertexDomain == "world"
            && Policy.depthCulling && !Policy.depthWrite
            && Policy.doubleSided && !Policy.flipUV
            && Policy.requires == ["uv0", "uv1"]
            && Policy.parameters.count == 11

        // 2. A PR63-conformant source validates clean —
        // fragment getUV0()/getUV1() and dropActive included.
        out["goodSourceClean"] = Policy.validate(source: goodSource).isEmpty

        // 3. flipUV true (or absent) is rejected: signed
        // corners/seeds would be corrupted.
        let flipped = goodSource.replacingOccurrences(
            of: "flipUV : false", with: "flipUV : true")
        out["flipUVRejected"] = Policy.validate(source: flipped)
            .contains(.missingFlipUVFalse)

        // 4. Vertex-stage getUV0()/getUV1() rejected (they are
        // fragment-only in Filament).
        let vertexGetter = goodSource.replacingOccurrences(
            of: "vec2 corner = material.uv0;",
            with: "vec2 corner = getUV0();")
        let getterViolations = Policy.validate(source: vertexGetter)
        out["vertexGetterRejected"] = getterViolations
            .contains(.vertexUsesFragmentOnlyUVGetter("getUV0("))
            && getterViolations.contains(.vertexMissingMaterialUV("material.uv0"))

        // 5. Bare `active` rejected in each stage (GLSL ES
        // 3.00 reserved), while dropActive passes (check 2).
        var vertexActive = goodSource
        if let range = vertexActive.range(of: "float dropActive") {
            vertexActive.replaceSubrange(range, with: "float active")
        }
        out["vertexActiveRejected"] = Policy.validate(source: vertexActive)
            .contains(.reservedActiveKeyword(stage: "vertex"))
        let fragmentActive = goodSource.replacingOccurrences(
            of: "float finalAlpha = clamp(dropActive, 0.0, 0.85);",
            with: "float active = 1.0;\n                float finalAlpha = clamp(active, 0.0, 0.85);")
        out["fragmentActiveRejected"] = Policy.validate(source: fragmentActive)
            .contains(.reservedActiveKeyword(stage: "fragment"))

        // 6. A renamed/retyped uniform breaks the
        // WeatherRenderer contract and is caught.
        let wrongType = goodSource.replacingOccurrences(
            of: "{ type : float2, name : uWindDrift }",
            with: "{ type : float3, name : uWindDrift }")
        out["parameterTypePinned"] = Policy.validate(source: wrongType)
            .contains(.missingParameter(name: "uWindDrift", type: "float2"))

        // 7. Dropping premultiplication is caught.
        let noPremultiply = goodSource.replacingOccurrences(
            of: Policy.premultiplyLine,
            with: "material.baseColor = vec4(litTint, finalAlpha);")
        out["premultiplyPinned"] = Policy.validate(source: noPremultiply)
            .contains(.missingPremultiply)

        // 8. macOS split: uCameraPos is per-window instance
        // state; the other 10 are shared weather state.
        out["perWindowSplit"] = Policy.perWindowParameters == ["uCameraPos"]
            && Policy.sharedParameters.count == 10
            && !Policy.sharedParameters.contains("uCameraPos")

        return out
    }
}

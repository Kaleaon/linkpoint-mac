import Foundation

// Mirror cycle 519 (macOS): Android PR #392 lit blend.
// UNVERIFIED-ON-APPLE: no Xcode on this VM; vectors
// pinned, balance-checked, replica-checked.

enum MacLitBlend519TestVectors {
    static func pinnedVectors519() -> [String: Bool] {
        typealias P = MacLitBlend519
        var out: [String: Bool] = [:]

        out["catalogDelta"] = P.coreMaterialCount == 14
            && P.optionalMaterialCount == 8
            && P.canonicalMaterialCount == 22
            && P.maxLitBlendInstances == 256
            && P.maxLitSkinnedBlendInstances == 128
        out["contracts"] =
            P.litBlendContract.isCore
            && !P.litSkinnedBlendContract.isCore
            && P.litBlendContract.shadingModel == "lit"
            && P.litSkinnedBlendContract.blending
                == "transparent"
            && !P.litBlendContract.depthWrite
            && !P.litSkinnedBlendContract.depthWrite
            && P.litBlendContract.transparency == .defaultMode
            && P.litBlendContract.premultipliedBaseColor
            && P.litBlendContract.requires
                == ["uv0", "tangents"]
        out["attachResync"] = P.attachForcesSkinnedResync(
            "prim_lit_skinned_blend")
            && !P.attachForcesSkinnedResync("prim_lit_blend")

        // Strict transparency parse (Android silently
        // defaults unknown values; here nil).
        out["transparencyParse"] =
            P.parseTransparency("default") == .defaultMode
            && P.parseTransparency("twoPassesOneSide")
                == .twoPassesOneSide
            && P.parseTransparency("two_passes_two_sides")
                == .twoPassesTwoSides
            && P.parseTransparency("TWOPASSESoneside")
                == .twoPassesOneSide
            && P.parseTransparency("twoPasses") == nil
            && P.parseTransparency("") == nil

        // Allow gate: Low Power / CONSERVE / thermal.
        out["allowGate"] = P.allowLitBlend(
            lowPowerMode: false, conserveTier: false)
            && !P.allowLitBlend(
                lowPowerMode: true, conserveTier: false)
            && !P.allowLitBlend(
                lowPowerMode: false, conserveTier: true)
            && !P.allowLitBlend(
                lowPowerMode: false, conserveTier: false,
                thermalThrottled: true)

        // Variant routing (PR #392 LitMaterialTest cases).
        out["blendVariant"] = P.litVariant(
            fullbright: false, glow: 0, legacyBlend: false,
            faceAlpha: 0.5, alphaMode: .blend) == .blend
            && P.litVariant(
                fullbright: false, glow: 0.5,
                legacyBlend: true, faceAlpha: 0.5,
                alphaMode: .blend) == .blend
            && P.litVariant(
                fullbright: true, glow: 0, legacyBlend: true,
                faceAlpha: 0.5, alphaMode: .blend) == .unlit
            && P.litVariant(
                fullbright: false, glow: 0, legacyBlend: true,
                faceAlpha: 0.5, alphaMode: .blend,
                allowLitBlend: false) == .unlit
        out["maskVariant"] = P.litVariant(
            fullbright: false, glow: 0, legacyBlend: false,
            faceAlpha: 1, alphaMode: .mask) == .masked
            && P.litVariant(
                fullbright: false, glow: 0.5,
                legacyBlend: false, faceAlpha: 1,
                alphaMode: .mask) == .unlit
        out["opaqueVariant"] = P.litVariant(
            fullbright: false, glow: 0.5, legacyBlend: false,
            faceAlpha: 0.99, alphaMode: .opaque) == .opaque
            && P.litVariant(
                fullbright: false, glow: 0, legacyBlend: false,
                faceAlpha: 0.98, alphaMode: .opaque) == .unlit
            && P.litVariant(
                fullbright: false, glow: 0, legacyBlend: true,
                faceAlpha: 1, alphaMode: .opaque) == .unlit
        out["nanSanitised"] = P.litVariant(
            fullbright: false, glow: .nan, legacyBlend: false,
            faceAlpha: 1, alphaMode: .mask) == .masked
            && P.sanitisedUnit(.infinity, default: 1) == 1
            && P.sanitisedUnit(2, default: 0) == 1
            && P.sanitisedUnit(-1, default: 0) == 0

        // Shader selection.
        out["selectBlend"] = P.selectShader(
            alphaKind: .blend, isBlended: true,
            fullbright: false) == .blendLit
            && P.selectShader(
                alphaKind: .blend, isBlended: true,
                fullbright: true) == .unlitBlend
            && P.selectShader(
                alphaKind: .blend, isBlended: true,
                fullbright: false,
                allowLitBlend: false) == .unlitBlend
        out["selectHud"] = P.selectShader(
            alphaKind: .blend, isBlended: true,
            fullbright: false, hud: true) == .unlitBlend
            && P.selectShader(
                alphaKind: .opaque, isBlended: false,
                fullbright: false, hud: true) == .unlitOpaque
        out["selectMaskHiddenOpaque"] = P.selectShader(
            alphaKind: .hidden, isBlended: false,
            fullbright: false) == .hidden
            && P.selectShader(
                alphaKind: .mask, isBlended: false,
                fullbright: false) == .maskedLit
            && P.selectShader(
                alphaKind: .mask, isBlended: false,
                fullbright: false, glow: 0.5) == .unlitBlend
            && P.selectShader(
                alphaKind: .opaque, isBlended: false,
                fullbright: false) == .opaqueLit
            && P.selectShader(
                alphaKind: .opaque, isBlended: false,
                fullbright: true) == .unlitOpaque
        out["materialNames"] = P.materialName(
            shader: .blendLit, gpuSkinned: false)
            == "prim_lit_blend"
            && P.materialName(
                shader: .blendLit, gpuSkinned: true)
                == "prim_lit_skinned_blend"
            && P.materialName(
                shader: .unlitBlend, gpuSkinned: true)
                == "prim_unlit_skinned"
            && P.materialName(
                shader: .unlitBlend, gpuSkinned: false)
                == "prim_blend"

        // CPU-skinning fallback table.
        out["cpuSkinning"] = !P.requiresCpuSkinning(
            shader: .blendLit, hasMaskedSkinnedShader: false,
            hasBlendSkinnedShader: true,
            hasUnlitSkinnedShader: false)
            && !P.requiresCpuSkinning(
                shader: .blendLit,
                hasMaskedSkinnedShader: false,
                hasBlendSkinnedShader: false,
                hasUnlitSkinnedShader: true)
            && P.requiresCpuSkinning(
                shader: .blendLit,
                hasMaskedSkinnedShader: false,
                hasBlendSkinnedShader: false,
                hasUnlitSkinnedShader: false)
            && P.requiresCpuSkinning(
                shader: .maskedLit,
                hasMaskedSkinnedShader: false,
                hasBlendSkinnedShader: true,
                hasUnlitSkinnedShader: true)
            && !P.requiresCpuSkinning(
                shader: .opaqueLit,
                hasMaskedSkinnedShader: false,
                hasBlendSkinnedShader: false,
                hasUnlitSkinnedShader: false)

        // Blend-path recognition, priority, camera-inside.
        out["blendPaths"] = P.isBlendShaderPath("prim_blend")
            && P.isBlendShaderPath("prim_lit_blend")
            && P.isBlendShaderPath("prim_unlit_skinned")
            && P.isBlendShaderPath("prim_lit_skinned_blend")
            && !P.isBlendShaderPath("prim_lit")
        out["transparentPriority"] = P.usesTransparentPriority(
            shaderPaths: ["prim_lit", "prim_lit_blend"],
            hud: false)
            && !P.usesTransparentPriority(
                shaderPaths: ["prim_lit_blend"], hud: true)
            && !P.usesTransparentPriority(
                shaderPaths: ["prim_lit"], hud: false)
        out["cameraInside"] = P.shouldHideCameraInside(
            shaderPaths: ["prim_lit_blend", "prim_blend",
                          "hidden"],
            isAvatarOrAttachment: false,
            cameraInsideBounds: true)
            && P.shouldHideCameraInside(
                shaderPaths: ["prim_lit_skinned_blend"],
                isAvatarOrAttachment: false,
                cameraInsideBounds: true)
            && !P.shouldHideCameraInside(
                shaderPaths: ["prim_lit_blend", "prim_lit"],
                isAvatarOrAttachment: false,
                cameraInsideBounds: true)
            && !P.shouldHideCameraInside(
                shaderPaths: ["prim_lit_blend"],
                isAvatarOrAttachment: true,
                cameraInsideBounds: true)
            && !P.shouldHideCameraInside(
                shaderPaths: ["prim_lit_blend"],
                isAvatarOrAttachment: false,
                cameraInsideBounds: false)
            && !P.shouldHideCameraInside(
                shaderPaths: [],
                isAvatarOrAttachment: false,
                cameraInsideBounds: true)
            && !P.shouldHideCameraInside(
                shaderPaths: ["hidden"],
                isAvatarOrAttachment: false,
                cameraInsideBounds: true)
        out["blendResync"] = P.needsBlendResync(
            appliedAllowLitBlend: true,
            currentAllowLitBlend: false,
            appliedShaderPaths: ["prim_lit_blend"])
            && !P.needsBlendResync(
                appliedAllowLitBlend: true,
                currentAllowLitBlend: true,
                appliedShaderPaths: ["prim_lit_blend"])
            && !P.needsBlendResync(
                appliedAllowLitBlend: true,
                currentAllowLitBlend: false,
                appliedShaderPaths: ["prim_lit"])

        // Fragment terms.
        out["effectiveAlpha"] = P.effectiveAlpha(
            faceAlpha: 0.5, baseColorAlpha: 0.5) == 0.25
            && P.effectiveAlpha(
                faceAlpha: .nan, baseColorAlpha: 0.5) == 0.5
            && P.effectiveAlpha(
                faceAlpha: 2, baseColorAlpha: 1) == 1
        let premultiplied = P.premultipliedRgb(
            red: 1, green: 0.5, blue: 0, alpha: 0.5)
        out["premultiply"] = premultiplied.red == 0.5
            && premultiplied.green == 0.25
            && premultiplied.blue == 0
        let glowAdd = P.glowEmissiveAdditive(
            red: 1, green: 0.5, blue: 0, alpha: 0.5,
            glow: 0.5)
        out["glowAdditive"] = glowAdd.red == 0.25
            && glowAdd.green == 0.125
            && glowAdd.blue == 0
            && P.glowEmissiveAdditive(
                red: 1, green: 1, blue: 1, alpha: 1,
                glow: .nan).red == 0

        return out
    }
}

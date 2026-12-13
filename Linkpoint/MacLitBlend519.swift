import Foundation

// Mirror cycle 519 (macOS): Android PR #392 lit transparent
// blend PBR materials (merge c4e8460f, head ad872d78, base
// 4d6b9f65, 16 files +709/-53, PAT-read exactly). Non-
// fullbright AlphaMode.BLEND faces (glass, tinted windows,
// translucent hair/garments) route to prim_lit_blend /
// prim_lit_skinned_blend (lit, transparent, depthWrite
// false, premultiplied baseColor, IBL/normal/projector/
// amblit/underwater-fog) instead of unlit prim_blend,
// with a Battery Saver / CONSERVE-tier fallback to unlit.
//
// Credited, not duplicated: LitMaterial.swift (cycle 51
// macLitVariant — BLEND was always unlit there; this policy
// is the PR #392 delta over it, the live function is not
// rewritten here), MacMaterialPrecompilePolicy466 (20-
// material catalog; PR #392 makes it 22 — byte sizes for
// the two new Metal bundles are NOT invented here, matc
// measurement is catch-up), MacStagedMaterialPreload471
// (13 core / 7 optional partition; PR #392 makes it
// 14 / 8), MacThermalHeadroom509, MacAntiAliasing515 /
// MacScreenSpaceReflections516 (throttle-gate shape).
//
// macOS translation (never an iOS/Android copy): Swift +
// SwiftUI, Filament on Metal, macosArm64/macosX64. The
// material set and instance caches are per-SESSION, shared
// by every world window (multi-window shell); the allow
// gate is global across windows, driven by Low Power Mode
// (the macOS Battery Saver analogue) + adaptive-governor
// CONSERVE tier + thermal throttling (cycle 509 — Android
// has no thermal arm in this gate; stricter here, never
// looser). Settings/View-menu surface, when wired, shows
// the requested state; the gate only resolves the route.
// No live Filament/Metal renderer seam exists in this
// shell yet, so this is policy + contract only.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

public enum MacLitBlend519 {

    // MARK: Catalog delta (PR #392 over cycles 466/471)

    public static let litBlendMaterialName = "prim_lit_blend"
    public static let litSkinnedBlendMaterialName =
        "prim_lit_skinned_blend"
    /// prim_lit_blend joins the core set (13 -> 14);
    /// prim_lit_skinned_blend joins the optional set
    /// (7 -> 8). Canonical catalog total 20 -> 22.
    public static let coreMaterialCount = 14
    public static let optionalMaterialCount = 8
    public static let canonicalMaterialCount = 22
    /// Bounded instance caches (Android
    /// DEFAULT_MAX_LIT_BLEND_INSTANCES /
    /// DEFAULT_MAX_LIT_SKINNED_BLEND_INSTANCES).
    public static let maxLitBlendInstances = 256
    public static let maxLitSkinnedBlendInstances = 128

    /// Attaching the optional skinned-blend material forces
    /// a skinned-mesh re-sync, extending the cycle-471
    /// skinned set (Android attachOptionalMaterial).
    public static func attachForcesSkinnedResync(
        _ name: String
    ) -> Bool {
        name == litSkinnedBlendMaterialName
    }

    // MARK: Material contract (.mat header, both materials)

    public enum Transparency: String, Equatable {
        case defaultMode = "default"
        case twoPassesOneSide = "twoPassesOneSide"
        case twoPassesTwoSides = "twoPassesTwoSides"
    }

    /// Strict transparency parse. Android's
    /// mapTransparencyMode silently maps any unknown value
    /// to DEFAULT, so a typo'd .mat compiles with the wrong
    /// transparency mode and no signal; here an unknown
    /// value is nil and the caller must reject the source.
    /// Accepted spellings match Android's (camelCase and
    /// snake_case, case-insensitive).
    public static func parseTransparency(
        _ raw: String
    ) -> Transparency? {
        switch raw.lowercased() {
        case "default":
            return .defaultMode
        case "twopassesoneside", "two_passes_one_side":
            return .twoPassesOneSide
        case "twopassestwosides", "two_passes_two_sides":
            return .twoPassesTwoSides
        default:
            return nil
        }
    }

    public struct MaterialContract: Equatable {
        public var name: String
        public var isCore: Bool
        public var shadingModel: String
        public var blending: String
        public var depthWrite: Bool
        public var transparency: Transparency
        /// Filament transparent blending is premultiplied
        /// (ONE, ONE_MINUS_SRC_ALPHA): the shader writes
        /// baseColor = vec4(c.rgb * c.a, c.a).
        public var premultipliedBaseColor: Bool
        public var requires: [String]

        public init(name: String, isCore: Bool,
                    shadingModel: String, blending: String,
                    depthWrite: Bool,
                    transparency: Transparency,
                    premultipliedBaseColor: Bool,
                    requires: [String]) {
            self.name = name
            self.isCore = isCore
            self.shadingModel = shadingModel
            self.blending = blending
            self.depthWrite = depthWrite
            self.transparency = transparency
            self.premultipliedBaseColor =
                premultipliedBaseColor
            self.requires = requires
        }
    }

    public static let litBlendContract = MaterialContract(
        name: litBlendMaterialName, isCore: true,
        shadingModel: "lit", blending: "transparent",
        depthWrite: false, transparency: .defaultMode,
        premultipliedBaseColor: true,
        requires: ["uv0", "tangents"])
    public static let litSkinnedBlendContract =
        MaterialContract(
            name: litSkinnedBlendMaterialName, isCore: false,
            shadingModel: "lit", blending: "transparent",
            depthWrite: false, transparency: .defaultMode,
            premultipliedBaseColor: true,
            requires: ["uv0", "tangents"])

    // MARK: Allow gate (Battery Saver / CONSERVE fallback)

    /// Android isLitBlendAllowed: !batterySaver &&
    /// tier != CONSERVE. macOS: Low Power Mode is the
    /// Battery Saver analogue; thermal throttling
    /// (cycle 509) also falls back — transparent lit
    /// shading is fragment-overdraw-heavy in every world
    /// window at once on this shell.
    public static func allowLitBlend(
        lowPowerMode: Bool,
        conserveTier: Bool,
        thermalThrottled: Bool = false
    ) -> Bool {
        !lowPowerMode && !conserveTier && !thermalThrottled
    }

    // MARK: Variant + shader routing

    /// PR #392 LitVariant: UNLIT / OPAQUE / MASKED / BLEND.
    public enum Variant: String, Equatable {
        case unlit
        case opaque
        case masked
        case blend
    }

    /// Sanitised unit value: non-finite reads as the
    /// caller's default, finite values clamp to 0...1.
    /// Android propagates NaN glow/alpha unsanitised.
    public static func sanitisedUnit(
        _ value: Float, default fallback: Float
    ) -> Float {
        guard value.isFinite else { return fallback }
        return min(max(value, 0), 1)
    }

    /// The PR #392 litVariant rule over cycle 51's
    /// macLitVariant: fullbright always unlit; MASK with
    /// glow unlit, without glow masked; BLEND is lit-blend
    /// when allowed, else unlit; OPAQUE lit only when not
    /// legacy-blended and face alpha >= 0.99.
    public static func litVariant(
        fullbright: Bool,
        glow: Float,
        legacyBlend: Bool,
        faceAlpha: Float,
        alphaMode: MacAlphaMode,
        allowLitBlend allowed: Bool = true
    ) -> Variant {
        if fullbright { return .unlit }
        switch alphaMode {
        case .mask:
            return sanitisedUnit(glow, default: 0) > 0
                ? .unlit : .masked
        case .blend:
            return allowed ? .blend : .unlit
        case .opaque:
            let alpha = sanitisedUnit(faceAlpha, default: 1)
            return (!legacyBlend && alpha >= 0.99)
                ? .opaque : .unlit
        }
    }

    /// Resolved face-alpha kinds (Android ResolvedAlphaKind
    /// as consumed by selectFilamentFaceShader).
    public enum AlphaKind: String, Equatable {
        case hidden
        case opaque
        case mask
        case blend
    }

    public enum Shader: String, Equatable {
        case hidden
        case opaqueLit
        case maskedLit
        case blendLit
        case unlitOpaque
        case unlitBlend
    }

    /// Android selectFilamentFaceShader with the PR #392
    /// BLEND_LIT arm. HUD faces always unlit; HIDDEN uses
    /// masked discard; MASK fullbright/glowing routes to
    /// unlit blend; BLEND routes lit-blend only when not
    /// fullbright and allowed.
    public static func selectShader(
        alphaKind: AlphaKind,
        isBlended: Bool,
        fullbright: Bool,
        glow: Float = 0,
        hud: Bool = false,
        allowLitBlend allowed: Bool = true
    ) -> Shader {
        if hud {
            return isBlended ? .unlitBlend : .unlitOpaque
        }
        switch alphaKind {
        case .hidden:
            return .hidden
        case .opaque:
            return fullbright ? .unlitOpaque : .opaqueLit
        case .mask:
            return (fullbright
                || sanitisedUnit(glow, default: 0) > 0)
                ? .unlitBlend : .maskedLit
        case .blend:
            return (!fullbright && allowed)
                ? .blendLit : .unlitBlend
        }
    }

    /// Material name for a shader on the GPU-skinned or
    /// plain path (Android instanceForWithLabel labels).
    public static func materialName(
        shader: Shader, gpuSkinned: Bool
    ) -> String {
        switch shader {
        case .hidden, .maskedLit:
            return gpuSkinned
                ? "prim_lit_skinned_mask" : "prim_lit_mask"
        case .opaqueLit:
            return gpuSkinned ? "prim_lit_skinned" : "prim_lit"
        case .blendLit:
            return gpuSkinned
                ? litSkinnedBlendMaterialName
                : litBlendMaterialName
        case .unlitOpaque:
            return gpuSkinned ? "prim_unlit_skinned" : "prim"
        case .unlitBlend:
            return gpuSkinned
                ? "prim_unlit_skinned" : "prim_blend"
        }
    }

    /// Android faceRequiresCpuSkinning: CPU skinning only
    /// when no GPU skinned shader can serve the face.
    /// BLEND_LIT falls back to GPU unlit-skinned when the
    /// blend material has not attached yet, so CPU is
    /// required only when both are missing.
    public static func requiresCpuSkinning(
        shader: Shader,
        hasMaskedSkinnedShader: Bool,
        hasBlendSkinnedShader: Bool,
        hasUnlitSkinnedShader: Bool
    ) -> Bool {
        switch shader {
        case .hidden, .maskedLit:
            return !hasMaskedSkinnedShader
        case .blendLit:
            return !hasBlendSkinnedShader
                && !hasUnlitSkinnedShader
        case .unlitOpaque, .unlitBlend:
            return !hasUnlitSkinnedShader
        case .opaqueLit:
            return false
        }
    }

    // MARK: Blend-path recognition (priority / camera)

    /// Android isBlendShaderPath: all four blend paths
    /// take transparent render priority.
    public static func isBlendShaderPath(
        _ path: String
    ) -> Bool {
        path == "prim_blend"
            || path == litBlendMaterialName
            || path == "prim_unlit_skinned"
            || path == litSkinnedBlendMaterialName
    }

    /// Transparent priority when any non-HUD face is on a
    /// blend path (Android PRIORITY_TRANSPARENT_AND_
    /// PARTICLES vs PRIORITY_OPAQUE_WORLD).
    public static func usesTransparentPriority(
        shaderPaths: [String], hud: Bool
    ) -> Bool {
        !hud && shaderPaths.contains(where: isBlendShaderPath)
    }

    /// Camera-inside-alpha eligible paths. Android's
    /// BLEND_SHADER_PATHS omits prim_lit_skinned_blend, so
    /// a rigged translucent mesh object (not an avatar)
    /// would stay visible with the camera inside it while
    /// its unskinned twin hides; included here.
    public static let cameraInsideBlendPaths: Set<String> = [
        "prim_blend",
        litBlendMaterialName,
        litSkinnedBlendMaterialName,
    ]

    /// Hide decision given the caller's bounds test
    /// (geometry stays with the renderer): every face
    /// blend-or-hidden, at least one blend face, never an
    /// avatar/attachment, camera inside the bounds.
    public static func shouldHideCameraInside(
        shaderPaths: [String],
        isAvatarOrAttachment: Bool,
        cameraInsideBounds: Bool
    ) -> Bool {
        if isAvatarOrAttachment { return false }
        if shaderPaths.isEmpty { return false }
        guard shaderPaths.allSatisfy({
            cameraInsideBlendPaths.contains($0)
                || $0 == "hidden"
        }) else { return false }
        guard shaderPaths.contains(where: {
            cameraInsideBlendPaths.contains($0)
        }) else { return false }
        return cameraInsideBounds
    }

    /// A gate flip re-applies only objects with a blend
    /// face (Android blendTierChanged resync tracking).
    public static func needsBlendResync(
        appliedAllowLitBlend: Bool,
        currentAllowLitBlend: Bool,
        appliedShaderPaths: [String]
    ) -> Bool {
        appliedAllowLitBlend != currentAllowLitBlend
            && appliedShaderPaths.contains(
                where: isBlendShaderPath)
    }

    // MARK: Fragment terms (premultiply / alpha / glow)

    /// Effective alpha: TE face alpha times glTF
    /// baseColorFactor alpha (PR #392 applyLitParams),
    /// sanitised and clamped.
    public static func effectiveAlpha(
        faceAlpha: Float, baseColorAlpha: Float
    ) -> Float {
        sanitisedUnit(faceAlpha, default: 1)
            * sanitisedUnit(baseColorAlpha, default: 1)
    }

    /// Premultiplied baseColor rgb for transparent
    /// blending: c.rgb * c.a per channel, sanitised.
    public static func premultipliedRgb(
        red: Float, green: Float, blue: Float, alpha: Float
    ) -> (red: Float, green: Float, blue: Float) {
        let a = sanitisedUnit(alpha, default: 1)
        return (sanitisedUnit(red, default: 1) * a,
                sanitisedUnit(green, default: 1) * a,
                sanitisedUnit(blue, default: 1) * a)
    }

    /// Glow emissive additive in both blend shaders:
    /// emissive += c.rgb * c.a * uGlow.
    public static func glowEmissiveAdditive(
        red: Float, green: Float, blue: Float,
        alpha: Float, glow: Float
    ) -> (red: Float, green: Float, blue: Float) {
        let g = sanitisedUnit(glow, default: 0)
        let premultiplied = premultipliedRgb(
            red: red, green: green, blue: blue, alpha: alpha)
        return (premultiplied.red * g,
                premultiplied.green * g,
                premultiplied.blue * g)
    }
}

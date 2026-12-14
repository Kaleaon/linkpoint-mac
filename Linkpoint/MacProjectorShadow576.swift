import Foundation

// MARK: - Projector shadow-map uniforms, macOS (mirror cycle 576)
//
// Origin: Android PR #582 (merge 8a021e53, under Android head
// a68d13fb) fixing #580. `forEachLitAndMaskedInstance` also writes
// the shared terrain instance, but `terrain.mat` never declared
// the dedicated projector depth shadow-map uniforms
// (`uUseProjShadowMap`, `uProjLightSpaceMatrix`, `uProjShadowMap`)
// that prim_lit* gained earlier, so the first unconditional
// `setParameter("uUseProjShadowMap", ...)` on the terrain instance
// hit Filament's native precondition and crashed doFrame. The fix
// declares the three uniforms in terrain.mat, adds 2x2 PCF
// reversed-Z sampling to the terrain projector diffuse term, and
// guards every shadow-uniform write behind `Material.hasParameter`
// (ProjectorShadowBindingLogic), routing registration, lit-params
// init, texture-destroy unbind and reproject through one helper so
// the terrain shadow sampler starts bound to the white fallback.
//
// macOS translation, never an Android/iOS copy: the mac shell has
// no terrain .mat/.filamat of its own yet (ProjectorMaterial.swift
// still pins `uProjShadow` = 1.0, "no shadow map for the bound
// term"), so this chunk is the binding + sampling contract the
// Metal host must honour when the world view lands. Desktop
// parameters: material instances are per window/scene (a binding
// plan is computed per instance, in every window, key or not —
// rendering is not key-window gated), catalog validation runs
// once per session over the bundled materials, the .filamat must
// be the Metal variant for macosArm64/macosX64 (never the Android
// Vulkan bundle), bundles are read-only inside the app sandbox
// (no file IO, no entitlement change), Low Power Mode is the
// desktop analogue of Android Battery Saver for disabling the
// shadow-map term, and a stale-material diagnostic surfaces in
// the Graphics settings pane — there is no menu item, this is
// render-internal. Window resize never rebinds the shadow map.
// No protocol behaviour is invented. UNVERIFIED-ON-APPLE.

/// Which texture a shadow-sampler write binds.
enum MacProjectorShadowTexture576: String, Equatable {
    case depthMap
    case fallbackWhite
}

/// One guarded uniform write, in binding order.
enum MacProjectorShadowWrite576: Equatable {
    case float(name: String, value: Double)
    case matrix(name: String, elements: [Double])
    case texture(name: String, source: MacProjectorShadowTexture576)
}

/// Every site that touches projector shadow uniforms. All four
/// route through the same guarded plan — the origin crash came
/// from sites writing uniforms directly.
enum MacProjectorShadowSite576: String, Equatable {
    case terrainRegistration
    case litParamsInit
    case textureDestroyUnbind
    case reprojectBind

    /// Registration/init/unbind must leave the sampler bound to
    /// the white fallback before the next frame; a reproject bind
    /// may replace it with the real depth map.
    var requiresFallbackTextureInit: Bool { self != .reprojectBind }
}

struct MacProjectorShadowPlan576: Equatable {
    var writes: [MacProjectorShadowWrite576]
    /// Declared-check failures, in required-uniform order. The
    /// origin silently skipped these; mac surfaces them so a
    /// stale bundle is diagnosable instead of invisible.
    var skippedMissing: [String]
    var shadowMapEnabled: Bool
    var diagnosticKey: String?
}

enum MacProjectorShadow576 {
    // Uniform contract pinned from Android PR #582.
    static let paramUseShadowMap = "uUseProjShadowMap"        // float
    static let paramLightSpaceMatrix = "uProjLightSpaceMatrix" // mat4
    static let paramShadowMap = "uProjShadowMap"              // sampler2d
    static let paramShadowFallback = "uProjShadow"            // float

    static let requiredUniforms: [(name: String, type: String)] = [
        (paramUseShadowMap, "float"),
        (paramLightSpaceMatrix, "mat4"),
        (paramShadowMap, "sampler2d"),
        (paramShadowFallback, "float"),
    ]

    /// Every lit material that receives projector writes —
    /// terrain included. Terrain missing the trio was #580.
    static let requiredMaterials = [
        "prim_lit", "prim_lit_mask", "prim_lit_blend", "terrain",
    ]

    // Shader sampling constants pinned from terrain.mat (#582).
    static let shadowMapSize = 512
    static let texelSize = 1.0 / 512.0
    static let pcfOffsets: [(Double, Double)] = [
        (-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5),
    ]
    static let useGateThreshold = 0.5
    static let biasSlope = 0.005
    static let biasFloor = 0.001

    // macOS parameters (not iOS/Android).
    static let metalVariantRequired = true
    static let baseArchitectures = ["macosArm64", "macosX64"]
    static let perWindowInstances = true
    static let keyWindowGate = false
    static let catalogValidationPerSession = true
    static let windowResizeRebindsShadowMap = false
    static let diagnosticSurfaceKey = "shell_graphics_projector_shadow"
    static let staleMaterialDiagnosticKey =
        "shell_projector_shadow_stale_material"

    /// Required uniforms a material fails to declare, in
    /// required order. Empty means the bundle is current.
    static func missingUniforms(declared: Set<String>) -> [String] {
        requiredUniforms.map(\.name).filter { !declared.contains($0) }
    }

    /// Materials in the catalog that are stale (missing any
    /// required uniform) or absent entirely, in required order.
    static func staleMaterials(
        catalog: [String: Set<String>]
    ) -> [String] {
        requiredMaterials.filter { name in
            guard let declared = catalog[name] else { return true }
            return !missingUniforms(declared: declared).isEmpty
        }
    }

    static func catalogComplete(
        _ catalog: [String: Set<String>]
    ) -> Bool {
        staleMaterials(catalog: catalog).isEmpty
    }

    /// A light-space matrix is usable only as exactly 16 finite
    /// elements. The origin accepted `size >= 16` unchecked, so a
    /// NaN/infinite matrix would reach the shader; mac rejects it
    /// and falls back instead.
    static func validatedMatrix(_ raw: [Double]?) -> [Double]? {
        guard let raw, raw.count == 16,
              raw.allSatisfy({ $0.isFinite }) else { return nil }
        return raw
    }

    /// The one guarded binding plan every site uses. If any of
    /// the shadow-map trio is undeclared, none of the trio is
    /// written (never Filament's precondition crash); the
    /// analytic `uProjShadow` fallback is still written when
    /// declared. Enabled only with a depth texture, a valid
    /// matrix, and Low Power Mode off; otherwise the sampler is
    /// bound to the white fallback and the gate written 0.
    static func bindingPlan(
        declared: Set<String>,
        hasDepthTexture: Bool,
        lightSpaceMatrix: [Double]?,
        lowPowerMode: Bool,
        site: MacProjectorShadowSite576
    ) -> MacProjectorShadowPlan576 {
        let trio = [paramUseShadowMap, paramLightSpaceMatrix,
                    paramShadowMap]
        let missingTrio = trio.filter { !declared.contains($0) }
        var skipped = missingTrio
        if !declared.contains(paramShadowFallback) {
            skipped.append(paramShadowFallback)
        }
        var writes: [MacProjectorShadowWrite576] = []
        var enabled = false
        if missingTrio.isEmpty {
            let matrix = validatedMatrix(lightSpaceMatrix)
            enabled = hasDepthTexture && matrix != nil && !lowPowerMode
                && site == .reprojectBind
            if enabled, let matrix {
                writes.append(.float(name: paramUseShadowMap, value: 1))
                writes.append(.matrix(name: paramLightSpaceMatrix,
                                      elements: matrix))
                writes.append(.texture(name: paramShadowMap,
                                       source: .depthMap))
            } else {
                writes.append(.float(name: paramUseShadowMap, value: 0))
                writes.append(.texture(name: paramShadowMap,
                                       source: .fallbackWhite))
            }
        }
        if declared.contains(paramShadowFallback) {
            writes.append(.float(name: paramShadowFallback, value: 1))
        }
        return MacProjectorShadowPlan576(
            writes: writes,
            skippedMissing: skipped,
            shadowMapEnabled: enabled,
            diagnosticKey: skipped.isEmpty
                ? nil : staleMaterialDiagnosticKey)
    }

    /// Analytic fallback factor, validated: the origin always
    /// writes 1.0; anything non-finite also resolves to 1.0
    /// (fully lit) rather than poisoning the diffuse term.
    static func validatedFallback(_ raw: Double) -> Double {
        guard raw.isFinite else { return 1 }
        return min(max(raw, 0), 1)
    }

    /// Render-target UV from light-space NDC, as in the shader:
    /// `uvToRenderTargetUV(ndc.xy * 0.5 + 0.5)` (the host applies
    /// the render-target flip; this is the pre-flip value).
    static func shadowUV(ndcX: Double, ndcY: Double)
        -> (Double, Double) {
        (ndcX * 0.5 + 0.5, ndcY * 0.5 + 0.5)
    }

    /// CPU replica of the terrain.mat PCF term: gate on
    /// uUseProjShadowMap > 0.5, behind-projector (w <= 0) and
    /// out-of-frustum fragments keep the analytic fallback,
    /// bias = max(0.005 * (1 - NdotL), 0.001) * ndcZ, reversed-Z
    /// step(sampled, refDepth) over the 2x2 taps, averaged.
    /// Non-finite inputs fall back instead of sampling garbage
    /// (GLSL step() on NaN is undefined).
    static func shadowFactor(
        useShadowMap: Double,
        fallback: Double,
        clipW: Double,
        uv: (Double, Double)?,
        ndcZ: Double,
        nDotL: Double,
        sampledDepths: [Double]
    ) -> Double {
        let fb = validatedFallback(fallback)
        guard useShadowMap.isFinite,
              useShadowMap > useGateThreshold,
              clipW.isFinite, clipW > 0,
              let uv, uv.0.isFinite, uv.1.isFinite,
              uv.0 >= 0, uv.0 <= 1, uv.1 >= 0, uv.1 <= 1,
              ndcZ.isFinite, nDotL.isFinite,
              sampledDepths.count == pcfOffsets.count,
              sampledDepths.allSatisfy({ $0.isFinite })
        else { return fb }
        let clampedNDotL = min(max(nDotL, 0), 1)
        let bias = max(biasSlope * (1 - clampedNDotL), biasFloor) * ndcZ
        let refDepth = ndcZ + bias
        let lit = sampledDepths.filter { refDepth >= $0 }.count
        return Double(lit) * 0.25
    }
}

import Foundation
import simd

// MARK: - Mirror cycle 440 (macOS): shared WaterMaterialDriver
//
// Android PR61 merge cd40b9cb1656423855ad607c738889000666d9db
// (parents 46ea14d6+2c319446, 9 files +521/-553, read exactly
// via PAT gh.py GH_LIMIT=1000000, STATUS 200): a new shared
// WaterMaterialDriver.kt (+319) dedupes EnvironmentRenderer
// (+44/-268) and WaterPrimRenderer (+54/-220); WorldRenderer
// +14/-6 gains bindWaterEnvironmentMap forwarding to both;
// five guard tests repoint at the driver (TextureLifecycle,
// WaterCaustics, WaterDynamicWaves, WaterRefraction,
// WaterVolumetric). Base untouched (U-67).
//
// macOS translation, never a copy: there is no live Filament
// Metal world view in the shell yet, so the driver is the pure
// state machine + ordered uniform-write plan behind a backend
// protocol (the MacEnvironmentRenderer / MacWaterPrimRenderer
// precedent: shell computes, backend owns GPU handles). One
// driver instance per water plane (region water, or one Killer
// Frost prim); multi-window macOS shares the session-level
// driver state and each window's view applies the same plan —
// no per-window driver, no menu-bar/Settings surface, mouse +
// keyboard input untouched, in-memory handles only (no
// entitlement change). Existing MacEnvironmentRenderer /
// MacWaterPrimRenderer bind state machines stay until the
// world view lands and adopts this driver (catch-up, not
// silently rewired here).
//
// No Xcode compile exists on this VM — Apple proof pending,
// UNVERIFIED-ON-APPLE.

/// Per-sync surface + underwater parameters. Field order and
/// defaults are Android's WaterSurfaceParams exactly:
/// normalMapNext defaults to normalMapCurrent, waterBlend 0,
/// refractionMode/depth/dispersion nil, turbulence 0,
/// dynamicWaves true, caustics 0, volumetricLighting false,
/// displacers empty.
struct MacWaterSurfaceParams {
    var fogColorR: Float
    var fogColorG: Float
    var fogColorB: Float
    var fogDensity: Float
    var fogModifier: Double
    var fresnelScale: Float
    var fresnelOffset: Float
    var timeSeconds: Float
    var pixelAngle: Float
    var waterHeight: Float
    var waveDir1X: Float
    var waveDir1Y: Float
    var waveDir2X: Float
    var waveDir2Y: Float
    var normalScaleMapX: Float
    var normalScaleMapY: Float
    var normalScaleMapZ: Float
    var normalMapCurrent: UUID
    var normalMapNext: UUID
    var waterBlend: Float = 0
    var blurMultiplier: Double
    var refractionAbove: Float
    var refractionBelow: Float
    var refractionMode: MacRefractionMode? = nil
    var refractionDepth: Float? = nil
    var dispersion: Float? = nil
    var turbulence: Float = 0
    var dynamicWaves: Bool = true
    var caustics: Float = 0
    var volumetricLighting: Bool = false
    var displacers: [MacWaterPrimRender.MacWaterDisplacerCutGeometry] = []
    var displacerTarget: MacDisplacerCut

    init(
        fogColorR: Float, fogColorG: Float, fogColorB: Float,
        fogDensity: Float, fogModifier: Double,
        fresnelScale: Float, fresnelOffset: Float,
        timeSeconds: Float, pixelAngle: Float, waterHeight: Float,
        waveDir1X: Float, waveDir1Y: Float,
        waveDir2X: Float, waveDir2Y: Float,
        normalScaleMapX: Float, normalScaleMapY: Float,
        normalScaleMapZ: Float,
        normalMapCurrent: UUID, normalMapNext: UUID? = nil,
        waterBlend: Float = 0,
        blurMultiplier: Double,
        refractionAbove: Float, refractionBelow: Float,
        refractionMode: MacRefractionMode? = nil,
        refractionDepth: Float? = nil,
        dispersion: Float? = nil,
        turbulence: Float = 0,
        dynamicWaves: Bool = true,
        caustics: Float = 0,
        volumetricLighting: Bool = false,
        displacers: [MacWaterPrimRender.MacWaterDisplacerCutGeometry] = [],
        displacerTarget: MacDisplacerCut
    ) {
        self.fogColorR = fogColorR
        self.fogColorG = fogColorG
        self.fogColorB = fogColorB
        self.fogDensity = fogDensity
        self.fogModifier = fogModifier
        self.fresnelScale = fresnelScale
        self.fresnelOffset = fresnelOffset
        self.timeSeconds = timeSeconds
        self.pixelAngle = pixelAngle
        self.waterHeight = waterHeight
        self.waveDir1X = waveDir1X
        self.waveDir1Y = waveDir1Y
        self.waveDir2X = waveDir2X
        self.waveDir2Y = waveDir2Y
        self.normalScaleMapX = normalScaleMapX
        self.normalScaleMapY = normalScaleMapY
        self.normalScaleMapZ = normalScaleMapZ
        self.normalMapCurrent = normalMapCurrent
        self.normalMapNext = normalMapNext ?? normalMapCurrent
        self.waterBlend = waterBlend
        self.blurMultiplier = blurMultiplier
        self.refractionAbove = refractionAbove
        self.refractionBelow = refractionBelow
        self.refractionMode = refractionMode
        self.refractionDepth = refractionDepth
        self.dispersion = dispersion
        self.turbulence = turbulence
        self.dynamicWaves = dynamicWaves
        self.caustics = caustics
        self.volumetricLighting = volumetricLighting
        self.displacers = displacers
        self.displacerTarget = displacerTarget
    }

    /// Prim-renderer optional forwarding, Android exact:
    /// turbulence `p.turbulence ?: 0f`, dynamicWaves
    /// `p.dynamicWaves != false`, caustics `p.caustics ?: 0f`,
    /// volumetricLighting `p.volumetricLighting == true`.
    static func primOptionals(
        turbulence: Float?, dynamicWaves: Bool?,
        caustics: Float?, volumetricLighting: Bool?
    ) -> (turbulence: Float, dynamicWaves: Bool,
          caustics: Float, volumetricLighting: Bool) {
        (turbulence ?? 0, dynamicWaves != false,
         caustics ?? 0, volumetricLighting == true)
    }
}

/// Which material instance a write targets.
enum MacWaterInstance: Equatable {
    case water
    case underwater
}

/// Sampler a bind uses: the general repeating/mipmap sampler,
/// or clampLinear (linear/linear/clamp-to-edge, one level) —
/// uRefractionMap always clampLinear, never repeating.
enum MacWaterSamplerKind: Equatable {
    case general
    case clampLinear
}

/// Placeholder bound when no real texture is applied.
enum MacWaterPlaceholder: Equatable {
    case white
    case whiteCubemap
}

/// One ordered driver action for the backend to apply to the
/// Filament Metal material instances / entity.
enum MacWaterDriverAction {
    /// Android setAtmosphereUniforms(waterMi, sample) — the
    /// atmosphere block, always first in update().
    case atmosphereUniforms
    case setFloats(MacWaterInstance, String, [Float])
    /// Bind texture (nil + placeholder = placeholder bind).
    case bindSampler(String, texture: AnyObject?,
                     placeholder: MacWaterPlaceholder?,
                     sampler: MacWaterSamplerKind)
    /// materials.applyDisplacers over cutsForLevel output.
    case applyDisplacers([MacWaterPrimRender.MacWaterDisplacerCutGeometry])
    /// setMaterialInstanceAt(entity, 0, underwater ? underwaterMi : waterMi)
    case swapMaterial(underwater: Bool)
    /// destroyMaterialInstance(waterMi) then (underwaterMi).
    case destroyInstances

    var name: String {
        switch self {
        case .atmosphereUniforms: return "atmosphere"
        case .setFloats(_, let n, _): return n
        case .bindSampler(let n, _, _, _): return n
        case .applyDisplacers: return "applyDisplacers"
        case .swapMaterial(let u): return u ? "swap:underwater" : "swap:water"
        case .destroyInstances: return "destroy"
        }
    }
}

/// The Filament Metal side, owned by the future world view.
protocol MacWaterMaterialBackend: AnyObject {
    func applyWaterDriverActions(_ actions: [MacWaterDriverAction])
}

/// Shared driver for one water plane: owns the water +
/// underwater instance state, all sampler bindings
/// (uNormalMap/uNormalMap2/uEnvironmentMap/uRefractionMap),
/// every shared uniform write, and the underwater swap.
final class MacWaterMaterialDriver {
    private let backend: MacWaterMaterialBackend
    /// gpuTextures.get(id) — nil until the upload lands.
    private let textureProvider: (UUID) -> AnyObject?

    private(set) var isUnderwater = false
    private var appliedNormalMap: UUID?
    private var appliedNormalMapTex: AnyObject?
    private var appliedNormalMap2: UUID?
    private var appliedNormalMap2Tex: AnyObject?
    private var normalMapEnabled = false
    private var appliedEnvironmentMap: AnyObject?
    private var appliedRefractionMap: AnyObject?

    /// Creation-time writes, Android init block exact and in
    /// order (wave tables, placeholders, explicit matc
    /// defaults), then seed binds for instances created
    /// mid-session (nil seeds write nothing: resolve(nil,nil)
    /// is unchanged).
    init(
        backend: MacWaterMaterialBackend,
        textureProvider: @escaping (UUID) -> AnyObject?,
        initialEnvironmentMap: AnyObject? = nil,
        initialRefractionMap: AnyObject? = nil
    ) {
        self.backend = backend
        self.textureProvider = textureProvider
        var actions: [MacWaterDriverAction] = [
            .setFloats(.water, "uFrequency", [17.951958, 12.566371, 8.975979, 15.707963]),
            .setFloats(.water, "uPhase", [1.73, 0.64, 1.27, 0.9]),
            .setFloats(.water, "uAmplitude", [0.5, 0.5, 0.3, 0.4]),
            .setFloats(.water, "uDirection01", [1, 0.3, 0.4, 0.75]),
            .setFloats(.water, "uDirection23", [-0.5, 0.7, 0.63, -0.3]),
            .setFloats(.water, "uNormalScale", [0.06]),
            .setFloats(.water, "uSunUp", [1]),
            .bindSampler("uNormalMap", texture: nil, placeholder: .white, sampler: .general),
            .bindSampler("uNormalMap2", texture: nil, placeholder: .white, sampler: .general),
            .setFloats(.water, "uUseNormalMap", [0]),
            .setFloats(.water, "uWaterBlend", [0]),
            .bindSampler("uEnvironmentMap", texture: nil, placeholder: .whiteCubemap, sampler: .general),
            .setFloats(.water, "uUseEnvironmentMap", [0]),
            .bindSampler("uRefractionMap", texture: nil, placeholder: .white, sampler: .clampLinear),
            .setFloats(.water, "uUseRefraction", [0]),
            .setFloats(.water, "uRefractionOffset", [0]),
            .setFloats(.water, "uRefractionEta", [0]),
            .setFloats(.water, "uRefractionDispersion", [0]),
            .setFloats(.water, "uRefractionDepth", [1]),
            .setFloats(.water, "uDynamicWaves", [1]),
            .setFloats(.water, "uTurbulence", [0]),
            .setFloats(.water, "uCaustics", [0]),
            .setFloats(.water, "uDisplacerCount", [0]),
            .setFloats(.underwater, "uLightDir", [0, 0, 1]),
            .setFloats(.underwater, "uVolumetric", [0]),
        ]
        actions += environmentBindActions(initialEnvironmentMap)
        actions += refractionBindActions(initialRefractionMap)
        backend.applyWaterDriverActions(actions)
    }

    private func environmentBindActions(
        _ texture: AnyObject?
    ) -> [MacWaterDriverAction] {
        let bind = resolveEnvironmentMapBind(
            texture: texture, applied: appliedEnvironmentMap)
        guard bind.changed else { return [] }
        appliedEnvironmentMap = texture
        return [
            .bindSampler("uEnvironmentMap", texture: bind.texture,
                         placeholder: bind.texture == nil ? .whiteCubemap : nil,
                         sampler: .general),
            .setFloats(.water, "uUseEnvironmentMap",
                       [bind.useEnvironmentMap ? 1 : 0]),
        ]
    }

    private func refractionBindActions(
        _ texture: AnyObject?
    ) -> [MacWaterDriverAction] {
        // Android reuses resolveEnvironmentMapBind here too.
        let bind = resolveEnvironmentMapBind(
            texture: texture, applied: appliedRefractionMap)
        guard bind.changed else { return [] }
        appliedRefractionMap = texture
        return [
            .bindSampler("uRefractionMap", texture: bind.texture,
                         placeholder: bind.texture == nil ? .white : nil,
                         sampler: .clampLinear),
            .setFloats(.water, "uUseRefraction",
                       [bind.useEnvironmentMap ? 1 : 0]),
        ]
    }

    /// Identity-gated reflections cubemap bind; nil restores
    /// the white cubemap placeholder, flag 0.
    func bindEnvironmentMap(_ texture: AnyObject?) {
        let actions = environmentBindActions(texture)
        if !actions.isEmpty { backend.applyWaterDriverActions(actions) }
    }

    /// Identity-gated refraction bind, always clampLinear.
    func bindRefractionMap(_ texture: AnyObject?) {
        let actions = refractionBindActions(texture)
        if !actions.isEmpty { backend.applyWaterDriverActions(actions) }
    }

    /// Push every water + underwater uniform for this sync,
    /// bind normal maps, swap the entity material when
    /// wantUnderwater changes. Write order is Android's
    /// update() order. entityInstanceValid mirrors
    /// renderableManager.getInstance(entity) != 0: the swap
    /// write is skipped for an invalid instance, but the
    /// applied state still flips (Android exact).
    func update(
        light: MacEnvironmentLight,
        camera: SIMD3<Float>,
        params: MacWaterSurfaceParams,
        wantUnderwater: Bool,
        entityInstanceValid: Bool = true
    ) {
        var a: [MacWaterDriverAction] = [.atmosphereUniforms]
        func w(_ name: String, _ values: [Float]) {
            a.append(.setFloats(.water, name, values))
        }
        func u(_ name: String, _ values: [Float]) {
            a.append(.setFloats(.underwater, name, values))
        }
        let ld = light.lightDirection
        let lc = light.lightDiffuse
        let am = light.sunUp ? light.sunAmbient : light.moonAmbient
        w("uFogColor", [params.fogColorR, params.fogColorG, params.fogColorB])
        w("uFogDensity", [params.fogDensity])
        w("uFresnelScale", [params.fresnelScale])
        w("uFresnelOffset", [params.fresnelOffset])
        w("uLightDir", [ld.x, ld.y, ld.z])
        w("uLightColor", [lc.x, lc.y, lc.z])
        w("uSurfaceAmbient", [am.x, am.y, am.z])
        w("uCameraPos", [camera.x, camera.y, camera.z])
        w("uTime", [params.timeSeconds])
        w("uPixelAngle", [params.pixelAngle])
        w("uWaterHeight", [params.waterHeight])
        a.append(.applyDisplacers(MacWaterPrimRender.cutsForLevel(
            params.displacers, waterLevel: params.waterHeight,
            want: params.displacerTarget,
            max: MacWaterPrimRender.maxDisplacers)))
        w("uWaveDir1", [params.waveDir1X, params.waveDir1Y])
        w("uWaveDir2", [params.waveDir2X, params.waveDir2Y])
        w("uNormalScaleMap", [params.normalScaleMapX,
                              params.normalScaleMapY,
                              params.normalScaleMapZ])
        w("uWaterBlend", [params.waterBlend])
        w("uTurbulence", [params.turbulence])
        w("uDynamicWaves", [params.dynamicWaves ? 1 : 0])
        w("uCaustics", [params.caustics])
        a += normalBindActions(currentId: params.normalMapCurrent,
                               nextId: params.normalMapNext)
        let rough = MacWaterGlint.glintRoughness(
            blurMultiplier: params.blurMultiplier)
        w("uRoughness", [Float(rough)])
        // Android DynamicCubemap.levelsFor() is non-optional
        // (64px default -> 7); mac levelsFor() is Optional,
        // default size always valid.
        let levels = MacDynamicCubemap.levelsFor() ?? 7
        w("uReflectionLod", [Float(MacWaterGlint.probeLod(
            roughness: rough, levels: levels))])
        let spec = MacWaterGlint.waterSpecular(
            lightDiffuse: SIMD3<Double>(Double(lc.x), Double(lc.y), Double(lc.z)),
            lightDirection: SIMD3<Double>(Double(ld.x), Double(ld.y), Double(ld.z)))
        w("uSpecular", [Float(spec.x), Float(spec.y), Float(spec.z)])
        let refraction = MacWaterRefractionContract.resolve(
            refractionAbove: params.refractionAbove,
            refractionBelow: params.refractionBelow,
            mode: params.refractionMode,
            depth: params.refractionDepth,
            dispersion: params.dispersion,
            eyeBelowWater: camera.z < params.waterHeight)
        w("uRefractionOffset", [refraction.offsetScale])
        w("uRefractionEta", [refraction.eta ?? 0])
        w("uRefractionDispersion", [refraction.dispersion])
        w("uRefractionDepth", [refraction.depthMeters])
        // All 9 underwater uniforms ride every sync.
        u("uFogColor", [params.fogColorR, params.fogColorG, params.fogColorB])
        u("uFogDensity", [Float(MacWaterFog.modifiedWaterFogDensity(
            density: Double(params.fogDensity),
            fogMod: params.fogModifier, underwater: true))])
        u("uFogKS", [Float(MacWaterFog.waterFogKS(
            lightDirZ: Double(ld.z)))])
        u("uWaterHeight", [params.waterHeight])
        u("uCameraPos", [camera.x, camera.y, camera.z])
        u("uSurfaceAmbient", [am.x, am.y, am.z])
        u("uLightColor", [lc.x, lc.y, lc.z])
        u("uLightDir", [ld.x, ld.y, ld.z])
        u("uVolumetric", [params.volumetricLighting ? 1 : 0])
        if wantUnderwater != isUnderwater {
            if entityInstanceValid {
                a.append(.swapMaterial(underwater: wantUnderwater))
            }
            isUnderwater = wantUnderwater
        }
        backend.applyWaterDriverActions(a)
    }

    /// resolveWaterNormalBind: current not ready -> no map
    /// path; next not ready -> current bound to both slots.
    static func resolveNormalBind(
        currentId: UUID, nextId: UUID,
        currentReady: Bool, nextReady: Bool
    ) -> (useNormalMap: Bool, currentId: UUID?, nextId: UUID?) {
        if !currentReady { return (false, nil, nil) }
        return (true, currentId, nextReady ? nextId : currentId)
    }

    private func normalBindActions(
        currentId: UUID, nextId: UUID
    ) -> [MacWaterDriverAction] {
        let cur = textureProvider(currentId)
        let nxt = nextId != currentId ? textureProvider(nextId) : cur
        let bind = Self.resolveNormalBind(
            currentId: currentId, nextId: nextId,
            currentReady: cur != nil, nextReady: nxt != nil)
        var a: [MacWaterDriverAction] = []
        if bind.useNormalMap, let cur {
            let nxtTex = nxt ?? cur
            if appliedNormalMap != bind.currentId
                || appliedNormalMapTex !== cur {
                a.append(.bindSampler("uNormalMap", texture: cur,
                                      placeholder: nil, sampler: .general))
                appliedNormalMap = bind.currentId
                appliedNormalMapTex = cur
            }
            if appliedNormalMap2 != bind.nextId
                || appliedNormalMap2Tex !== nxtTex {
                a.append(.bindSampler("uNormalMap2", texture: nxtTex,
                                      placeholder: nil, sampler: .general))
                appliedNormalMap2 = bind.nextId
                appliedNormalMap2Tex = nxtTex
            }
            if !normalMapEnabled {
                a.append(.setFloats(.water, "uUseNormalMap", [1]))
                normalMapEnabled = true
            }
        } else if normalMapEnabled {
            a.append(.bindSampler("uNormalMap", texture: nil,
                                  placeholder: .white, sampler: .general))
            a.append(.bindSampler("uNormalMap2", texture: nil,
                                  placeholder: .white, sampler: .general))
            a.append(.setFloats(.water, "uUseNormalMap", [0]))
            normalMapEnabled = false
            appliedNormalMap = nil
            appliedNormalMapTex = nil
            appliedNormalMap2 = nil
            appliedNormalMap2Tex = nil
        }
        return a
    }

    /// Rebind/unbind normal samplers referencing oldTexture
    /// before the backend destroys it.
    func onBeforeDestroyTexture(
        _ oldTexture: AnyObject, replacement: AnyObject?
    ) {
        guard appliedNormalMapTex === oldTexture
            || appliedNormalMap2Tex === oldTexture else { return }
        var a: [MacWaterDriverAction] = []
        if appliedNormalMapTex === oldTexture {
            a.append(.bindSampler(
                "uNormalMap", texture: replacement,
                placeholder: replacement == nil ? .white : nil,
                sampler: .general))
            appliedNormalMapTex = replacement
            if replacement == nil { appliedNormalMap = nil }
        }
        if appliedNormalMap2Tex === oldTexture {
            a.append(.bindSampler(
                "uNormalMap2", texture: replacement,
                placeholder: replacement == nil ? .white : nil,
                sampler: .general))
            appliedNormalMap2Tex = replacement
            if replacement == nil { appliedNormalMap2 = nil }
        }
        if replacement == nil && normalMapEnabled {
            a.append(.setFloats(.water, "uUseNormalMap", [0]))
            normalMapEnabled = false
        }
        backend.applyWaterDriverActions(a)
    }

    func destroy() {
        backend.applyWaterDriverActions([.destroyInstances])
    }
}

/// Source guard mirroring PR61's five repointed guard tests:
/// the driver owns the writes, region/prim renderers only
/// forward params, WorldRenderer forwards binds to both and
/// unbinds before reflections uninstall.
enum MacWaterMaterialDriverGuard {
    static func validate(
        driver: String, region: String, prim: String, world: String
    ) -> [String] {
        var v: [String] = []
        func need(_ ok: Bool, _ label: String) {
            if !ok { v.append(label) }
        }
        need(driver.contains("uCaustics"), "driver uCaustics")
        need(driver.contains("uDynamicWaves"), "driver uDynamicWaves")
        need(driver.contains("uVolumetric"), "driver uVolumetric")
        need(driver.contains("bindRefractionMap"), "driver bindRefractionMap")
        need(driver.contains("clampLinear"), "driver clampLinear")
        need(!driver.contains("uRefractionMap\", texture: bind.texture, placeholder: nil, sampler: .general"),
             "driver refraction never general sampler")
        need(!region.contains("setParameter(\"uRefractionMap\""),
             "region delegates uRefractionMap")
        need(!prim.contains("setParameter(\"uRefractionMap\""),
             "prim delegates uRefractionMap")
        need(region.contains("WaterMaterialDriver") || region.contains("MacWaterMaterialDriver"),
             "region uses driver")
        need(prim.contains("caustics"), "prim forwards caustics")
        need(prim.contains("volumetricLighting"), "prim forwards volumetric")
        need(world.contains("bindWaterEnvironmentMap"),
             "world bindWaterEnvironmentMap")
        if let unbind = world.range(of: "bindWaterEnvironmentMap(null)")
            ?? world.range(of: "bindWaterEnvironmentMap(nil)"),
           let uninstall = world.range(of: "uninstall") {
            need(unbind.lowerBound < uninstall.lowerBound,
                 "unbind before uninstall")
        }
        return v
    }
}

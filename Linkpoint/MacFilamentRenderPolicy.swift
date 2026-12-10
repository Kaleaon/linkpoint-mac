import Foundation

// MARK: - Filament render policy (mirror cycles 369 + 414)
//
// Pure-Swift mirror of the trunk's `FilamentRenderPolicy`
// (`core/src/main/kotlin/app/linkpoint/core/scene/
// FilamentRenderPolicy.kt` at Android `853f4c00`, 202 lines;
// cycle 414 adds the `96331384` sky world-vertex-domain
// priority/dome-shell hierarchy)
// — the pure policy resolvers for Filament 1.81
// post-processing, atmospheric view fog, and reversed-Z
// sky-dome clipping invariants. Same guards, same caps,
// same magic numbers, translated to macOS parameters:
//
// - The trunk's `RenderDebugFilter` is `MacRenderDebugFilter`
//   (`MacSharedSceneCuller.swift`); the trunk's
//   `AuroraRenderSettings` / `AuroraAtmosphereFrame` are
//   `MacAuroraRenderSettings` / `MacAuroraAtmosphereFrame`
//   (`AuroraAtmosphere.swift`); the trunk's `resolveGlowBloom`
//   / `GlowSettings` are `macResolveGlowBloom` /
//   `MacGlowSettings` (`Glow.swift`) — all already mirrored,
//   so this file resolves against them instead of
//   re-deriving the glow math.
// - Kotlin `coerceIn` is Swift `.clamped(to:)`; Kotlin
//   `Float.POSITIVE_INFINITY` is `Float.infinity`; Kotlin
//   `getOrElse` is the `safe:` subscript with a default.
// - The policy is pure: it decides plans, it never touches
//   a Filament `View`. The world view applies a plan through
//   the Metal backend when it lands; until then the plans
//   are consumed by `MacAuroraPass.updateAurora` (effective
//   strengths) and the diagnostics formatter. No live
//   call site resolves a post-process plan yet — the world
//   view is not built (O369-1).
// - Apple proof pending — no Xcode compile on this VM.

/// Resolved Filament 1.81 post-processing & bloom
/// configuration (trunk `FilamentPostProcessPlan`,
/// `FilamentRenderPolicy.kt:7-23`).
struct MacFilamentPostProcessPlan: Equatable {
    var postProcessingEnabled: Bool
    var bloomEnabled: Bool
    var bloomStrength: Float
    var bloomResolution: Int
    var bloomLevels: Int
    var bloomThreshold: Bool
    var bloomHighlightClamp: Float
    var bloomAnamorphism: Float
    var bloomLensFlare: Bool
    var bloomAdditive: Bool
    var toneMappingLabel: String
}

/// Resolved Filament 1.81 `View.FogOptions` configuration
/// (trunk `FilamentViewFogPlan`,
/// `FilamentRenderPolicy.kt:25-55`).
///
/// Linkpoint world space is Z-up, whereas Filament's
/// built-in `View.FogOptions` assumes Y-up
/// (`worldPosition.y - fog.height`) and applies across
/// unlit/device-domain layers. Therefore view fog is
/// disabled by default (underwater fog is already handled
/// in Z-up shaders) and, even when explicitly enabled for
/// diagnostics, disables Y-up height falloff, IBL fog color
/// injection, and radial in-scattering so it cannot create
/// a screen-covering white haze oval.
struct MacFilamentViewFogPlan: Equatable {
    var enabled: Bool
    var distance: Float
    var cutOffDistance: Float
    var maximumOpacity: Float
    var density: Float
    var height: Float
    var heightFalloff: Float
    var inScatteringStart: Float
    var inScatteringSize: Float
    var fogColorFromIbl: Bool
    var colorR: Float
    var colorG: Float
    var colorB: Float
}

/// Pure policy resolvers for Filament-specific
/// post-processing, atmospheric view fog, and reversed-Z
/// sky-dome clipping invariants (trunk
/// `FilamentRenderPolicy`, `FilamentRenderPolicy.kt:57-202`).
enum MacFilamentRenderPolicy {
    /// Filament 1.81 uses a reversed-Z depth buffer
    /// (`1.0` = near plane, `0.0` = far plane). Sky-dome,
    /// cloud, star, and aurora shaders must pin clip-space
    /// Z to `0.0` (far plane), NEVER `clip.w`
    /// (`z/w = 1.0`, near plane)
    /// (`FilamentRenderPolicy.kt:62`).
    static let reversedZFarPlaneNDC: Float = 0.0

    /// Maximum highlight radiance fed into Filament's bloom
    /// mip chain to prevent white-oval blowouts
    /// (`FilamentRenderPolicy.kt:65`).
    static let maxBloomHighlightClamp: Float = 4.0

    /// Upper bound on Filament additive bloom strength so
    /// bright skies/faces never veil the viewport
    /// (`FilamentRenderPolicy.kt:68`).
    static let maxFilamentBloomStrength: Float = 0.28

    /// Tighter 3-level Gaussian pyramid keeps glow localized
    /// on emissive prims instead of filling the screen
    /// (`FilamentRenderPolicy.kt:71` —
    /// `GLOW_FILAMENT_LEVELS_MIN`, mirrored as
    /// `macGlowFilamentLevelsMin` in `Glow.swift`).
    static let safeFilamentBloomLevels: Int = macGlowFilamentLevelsMin

    /// Conservative cap on additive crepuscular god-ray
    /// intensity in Filament so it cannot wash out the
    /// screen (`FilamentRenderPolicy.kt:74`).
    static let maxFilamentGodRaysStrength: Float = 0.45

    // MARK: Render priority & dome depth shell hierarchy
    // (mirror cycle 414, Android 96331384)
    //
    // Filament renderable priority 0...7. Every sky layer is
    // `vertexDomain: world`, camera-centred in its vertex
    // shader (`getWorldCameraPosition() + p * radius`), with
    // `depthWrite: false` + `depthCulling: true`, so native
    // projection and the reversed-Z depth buffer occlude it
    // behind terrain/prims/avatars — no device-domain
    // `clip.xyww` pin. Radii are strictly inside the trunk
    // camera far plane (`WorldRenderer.CAMERA_FAR` = 1100 m,
    // mirrored as `macSunCameraFar` in `SunShadow.swift`)
    // and beyond the 512 m maximum draw distance. On macOS
    // the Metal backend applies the same values when the
    // world view lands; until then they are pinned data
    // (see `docs/MIRROR-CYCLE-414.md`).

    /// Opaque sky dome draws first in the opaque pass
    /// (trunk `PRIORITY_SKY`).
    static let prioritySky = 0
    /// Additive stars & sky-aurora curtains draw first in
    /// the transparent pass, behind clouds (trunk
    /// `PRIORITY_STARS_AND_AURORA`).
    static let priorityStarsAndAurora = 1
    /// Overhead Z-up cloud layer, over stars/aurora and
    /// behind water/prims (trunk `PRIORITY_CLOUDS`).
    static let priorityClouds = 2
    /// Default opaque terrain, prims, and avatars (trunk
    /// `PRIORITY_OPAQUE_WORLD`).
    static let priorityOpaqueWorld = 4
    /// Region water, underwater surface, and custom water
    /// prims/walls (trunk `PRIORITY_WATER`).
    static let priorityWater = 5
    /// Alpha-blended prims and camera-facing particles,
    /// over water (trunk
    /// `PRIORITY_TRANSPARENT_AND_PARTICLES`).
    static let priorityTransparentAndParticles = 6
    /// Crepuscular god-ray shafts draw last in the
    /// transparent pass, depth-occluded by world geometry
    /// (trunk `PRIORITY_GOD_RAYS`).
    static let priorityGodRays = 7

    /// Atmospheric sky dome radius (trunk
    /// `SKY_DOME_RADIUS_METERS`; `sky.mat` vertex shader).
    /// Supersedes cycle 369's single 1050 m dome: 96331384
    /// splits the shell so each layer depth-sorts against
    /// the next.
    static let skyDomeRadiusMeters: Float = 1060
    /// Stars + aurora dome radius (trunk
    /// `STARS_AURORA_DOME_RADIUS_METERS`; `stars.mat` /
    /// `aurora_sky.mat`).
    static let starsAuroraDomeRadiusMeters: Float = 1050
    /// Cloud dome radius (trunk
    /// `CLOUDS_DOME_RADIUS_METERS`; `clouds.mat`).
    static let cloudsDomeRadiusMeters: Float = 1040
    /// God-rays dome radius (trunk
    /// `GOD_RAYS_DOME_RADIUS_METERS`; `god_rays.mat`).
    static let godRaysDomeRadiusMeters: Float = 1030

    /// Resolve safe Filament post-processing and bloom
    /// options from viewer glow settings, Aurora frame
    /// parameters, and live 3D diagnostic overrides
    /// (`FilamentRenderPolicy.kt:80-129`).
    static func resolvePostProcess(
        glowOn: Bool,
        auroraSettings: MacAuroraRenderSettings,
        auroraFrame: MacAuroraAtmosphereFrame?,
        filter: MacRenderDebugFilter = MacRenderDebugFilter()
    ) -> MacFilamentPostProcessPlan {
        let requestedStrength = auroraFrame?.bloomStrength ?? auroraSettings.bloomStrength
        let bloomActive = glowOn
            && filter.showFilamentBloom
            && auroraSettings.bloomStrength > 0.01
            && requestedStrength > 0.01
        if !bloomActive {
            return MacFilamentPostProcessPlan(
                postProcessingEnabled: false,
                bloomEnabled: false,
                bloomStrength: 0,
                bloomResolution: macGlowBufferResolution(resolutionPow: macGlowResolutionPowDefault),
                bloomLevels: safeFilamentBloomLevels,
                bloomThreshold: true,
                bloomHighlightClamp: maxBloomHighlightClamp,
                bloomAnamorphism: 1.0,
                bloomLensFlare: false,
                bloomAdditive: true,
                toneMappingLabel: "OFF"
            )
        }
        let safeStrength = (requestedStrength * 0.35).clamped(to: 0.02...maxFilamentBloomStrength)
        let base = macResolveGlowBloom(
            enabled: true,
            settings: MacGlowSettings(strength: safeStrength)
        )
        return MacFilamentPostProcessPlan(
            postProcessingEnabled: true,
            bloomEnabled: true,
            bloomStrength: min(base.strength, maxFilamentBloomStrength),
            bloomResolution: min(base.resolution, 384),
            bloomLevels: safeFilamentBloomLevels,
            bloomThreshold: true,
            bloomHighlightClamp: maxBloomHighlightClamp,
            bloomAnamorphism: 1.0,
            bloomLensFlare: false,
            bloomAdditive: base.blendAdditive,
            toneMappingLabel: "LINEAR"
        )
    }

    /// Resolve Filament `View.FogOptions`.
    ///
    /// Disabled by default for Z-up worlds
    /// (`filter.showFilamentViewFog == false`) and always
    /// disabled underwater (where dedicated Z-up water-fog
    /// shaders handle attenuation). When explicitly enabled
    /// via Diagnostics, enforces Z-up-safe parameters:
    /// `heightFalloff = 0`, `fogColorFromIbl = false`, and
    /// `inScatteringSize = -1`
    /// (`FilamentRenderPolicy.kt:131-174`).
    static func resolveViewFog(
        auroraFrame: MacAuroraAtmosphereFrame,
        drawDistanceMeters: Float,
        cameraFar: Float,
        filter: MacRenderDebugFilter = MacRenderDebugFilter()
    ) -> MacFilamentViewFogPlan {
        let enabled = filter.showFilamentViewFog
            && !auroraFrame.underwater
            && auroraFrame.fogDensity > 0.0005
        if !enabled {
            return MacFilamentViewFogPlan(
                enabled: false,
                distance: 0,
                cutOffDistance: Float.infinity,
                maximumOpacity: 0,
                density: 0,
                height: 0,
                heightFalloff: 0,
                inScatteringStart: 0,
                inScatteringSize: -1,
                fogColorFromIbl: false,
                colorR: 0,
                colorG: 0,
                colorB: 0
            )
        }
        return MacFilamentViewFogPlan(
            enabled: true,
            distance: 36,
            cutOffDistance: (drawDistanceMeters * 1.10).clamped(
                to: 64...(cameraFar - 40).clamped(min: 64)),
            maximumOpacity: (auroraFrame.fogDensity * 14).clamped(to: 0.04...0.45),
            density: (auroraFrame.fogDensity * 0.25).clamped(to: 0.0005...0.012),
            // Filament View.FogOptions treats `height` as
            // world Y; disable height falloff so Z-up region
            // movement along Y never saturates fog density.
            height: 0,
            heightFalloff: 0,
            inScatteringStart: 0,
            inScatteringSize: -1,
            // Never inject bright HDR IBL cubemap radiance
            // into fog color.
            fogColorFromIbl: false,
            colorR: (auroraFrame.fogHorizonColor[safe: 0] ?? 0.6).clamped(to: 0...1),
            colorG: (auroraFrame.fogHorizonColor[safe: 1] ?? 0.7).clamped(to: 0...1),
            colorB: (auroraFrame.fogHorizonColor[safe: 2] ?? 0.85).clamped(to: 0...1)
        )
    }

    /// Effective dynamic resolution enablement combining
    /// user graphics setting and diagnostic filter
    /// (`FilamentRenderPolicy.kt:176-180`).
    static func resolveDynamicResolutionEnabled(
        userEnabled: Bool,
        filter: MacRenderDebugFilter = MacRenderDebugFilter()
    ) -> Bool {
        userEnabled && filter.enableDynamicResolution
    }

    /// Bounded Filament god-ray strength that respects
    /// diagnostic isolation and avoids white-oval washout
    /// (`FilamentRenderPolicy.kt:182-191`).
    static func resolveGodRaysStrength(
        rawStrength: Float,
        showSky: Bool,
        filter: MacRenderDebugFilter = MacRenderDebugFilter()
    ) -> Float {
        if !showSky || !filter.showSky || !filter.showGodRays || filter.isolatedLocalId != nil {
            return 0
        }
        if !rawStrength.isFinite || rawStrength <= 0.005 {
            return 0
        }
        return (rawStrength * 0.65).clamped(to: 0...maxFilamentGodRaysStrength)
    }

    /// Bounded Filament sky-aurora strength respecting live
    /// diagnostic toggles
    /// (`FilamentRenderPolicy.kt:193-201`).
    static func resolveSkyAuroraStrength(
        rawStrength: Float,
        showSky: Bool,
        filter: MacRenderDebugFilter = MacRenderDebugFilter()
    ) -> Float {
        if !showSky || !filter.showSky || !filter.showSkyAurora || filter.isolatedLocalId != nil {
            return 0
        }
        if !rawStrength.isFinite || rawStrength <= 0.005 {
            return 0
        }
        return rawStrength.clamped(to: 0...1)
    }
}

// MARK: - Sky material contracts (mirror cycle 414, Android 96331384)

/// One sky-layer Filament material contract, as data — the
/// render state the macOS Metal backend must satisfy when
/// it builds the material, pinned so a backend typo fails
/// loudly here instead of silently in-shader. All layers
/// are unlit, `culling: none`, `depthWrite: false`,
/// `depthCulling: true`, `vertexDomain: world`, on a
/// camera-centred dome (unit icosphere subdivision 2,
/// bounding box ±1e6, culling off, no shadows — the
/// trunk's `EnvironmentRenderer.buildSky/buildClouds/
/// buildStars/buildAuroraSky/buildGodRays`).
struct MacSkyLayerContract: Equatable {
    var materialName: String
    /// Filament blending: "opaque" / "add" / "transparent".
    var blending: String
    var vertexDomain: String
    var depthWrite: Bool
    var depthCulling: Bool
    var priority: Int
    var domeRadiusMeters: Float
}

/// The five world-domain sky layers at Android `96331384`
/// (`sky.mat` / `stars.mat` / `aurora_sky.mat` /
/// `clouds.mat` / `god_rays.mat`, all verified by blob
/// fetch this cycle). The new `water.mat` /
/// `underwater.mat` are NOT dome layers: they carry no
/// `vertexDomain` line (Filament's world default), write
/// world-space surface positions, and draw at
/// `priorityWater` — pinned by name only here; their
/// parameter contracts stay with the water contracts.
enum MacSkyMaterialContract {
    static let sky = MacSkyLayerContract(
        materialName: "sky", blending: "opaque",
        vertexDomain: "world", depthWrite: false,
        depthCulling: true,
        priority: MacFilamentRenderPolicy.prioritySky,
        domeRadiusMeters: MacFilamentRenderPolicy.skyDomeRadiusMeters)
    static let stars = MacSkyLayerContract(
        materialName: "stars", blending: "add",
        vertexDomain: "world", depthWrite: false,
        depthCulling: true,
        priority: MacFilamentRenderPolicy.priorityStarsAndAurora,
        domeRadiusMeters: MacFilamentRenderPolicy.starsAuroraDomeRadiusMeters)
    static let auroraSky = MacSkyLayerContract(
        materialName: "aurora_sky", blending: "add",
        vertexDomain: "world", depthWrite: false,
        depthCulling: true,
        priority: MacFilamentRenderPolicy.priorityStarsAndAurora,
        domeRadiusMeters: MacFilamentRenderPolicy.starsAuroraDomeRadiusMeters)
    static let clouds = MacSkyLayerContract(
        materialName: "clouds", blending: "transparent",
        vertexDomain: "world", depthWrite: false,
        depthCulling: true,
        priority: MacFilamentRenderPolicy.priorityClouds,
        domeRadiusMeters: MacFilamentRenderPolicy.cloudsDomeRadiusMeters)
    static let godRays = MacSkyLayerContract(
        materialName: "god_rays", blending: "add",
        vertexDomain: "world", depthWrite: false,
        depthCulling: true,
        priority: MacFilamentRenderPolicy.priorityGodRays,
        domeRadiusMeters: MacFilamentRenderPolicy.godRaysDomeRadiusMeters)

    /// Back-to-front shell order.
    static let allLayers = [sky, stars, auroraSky, clouds, godRays]

    /// New at 96331384, world-default domain, priority 5.
    static let waterMaterialName = "water"
    static let underwaterMaterialName = "underwater"
}

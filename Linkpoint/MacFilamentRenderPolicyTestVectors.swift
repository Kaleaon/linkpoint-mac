import Foundation

// MARK: - Filament render policy test vectors (mirror cycle 369, Android 853f4c00)
//
// Golden vectors mirroring the trunk's
// `FilamentRenderPolicyTest`
// (`core/src/test/kotlin/app/linkpoint/core/
// FilamentRenderPolicyTest.kt` at Android `853f4c00`,
// 248 lines) — same cases, same inputs, same expected
// values, translated to macOS parameters:
//
// - The trunk's JUnit asserts become pure-Swift checks in
//   `checkAll()`, which returns one failure string per
//   failed vector (empty = all pass). macOS has no test
//   target in this repo, so the vectors live as data +
//   a checker the first Xcode run (or a Swift script
//   harness) can execute — the same pattern the trunk's
//   vectors use on the Apple side (`vectors.py` in the
//   Apple goal's `hidden_files` runs the equivalent
//   checks from Python; this file is the Swift source of
//   truth it checks against).
// - One deliberate translation: the V6 formatter golden
//   uses backend label "Filament (Metal)" where the trunk
//   pins "Filament (OpenGL ES)" — the GLES leg has no
//   macOS analogue, and the label is the one macOS
//   emits. Every numeric golden is verbatim.
// - Apple proof pending — no Xcode compile on this VM;
//   the vectors are verified here by the Python mirror
//   in the cycle record (`docs/MIRROR-CYCLE-369.md`).

/// Golden vectors for `MacFilamentRenderPolicy`,
/// `MacRenderDebugFilter`, and
/// `MacRenderPipelineTelemetryFormatter`.
enum MacFilamentRenderPolicyTestVectors {
    /// Run every vector; returns failure descriptions,
    /// empty when all pass.
    static func checkAll() -> [String] {
        var failures: [String] = []
        failures += checkViewFogDisabledByDefault()
        failures += checkViewFogOptInIsZUpSafe()
        failures += checkPostProcessBounds()
        failures += checkGodRaysAuroraAndDynamicResolution()
        failures += checkFilterReportsOverrides()
        failures += checkTelemetryMarkdown()
        failures += checkSkyWorldVertexDomain()
        return failures
    }

    // MARK: - Sample frame (trunk `sampleAuroraFrame`)

    /// The trunk's `sampleAuroraFrame` defaults, field for
    /// field (`FilamentRenderPolicyTest.kt:16-49`).
    static func sampleFrame(
        fogDensity: Float = 0.025,
        underwater: Bool = false,
        bloomStrength: Float = 0.9,
        godRaysStrength: Float = 0.85,
        auroraStrength: Float = 0.7
    ) -> MacAuroraAtmosphereFrame {
        MacAuroraAtmosphereFrame(
            godRaysStrength: godRaysStrength,
            sunScreenU: 0.5,
            sunScreenV: 0.5,
            godRaysColor: [1, 0.95, 0.85],
            lightIsSun: true,
            sunAlignment: 0.9,
            auroraStrength: auroraStrength,
            auroraPhase: 0.25,
            auroraPrimaryColor: [0.14, 0.92, 0.60],
            auroraSecondaryColor: [0.56, 0.24, 0.90],
            fogDensity: fogDensity,
            fogHeightFalloff: 0.03,
            fogHorizonColor: [0.75, 0.82, 0.95],
            fogInscatterColor: [1, 0.95, 0.9],
            fogInscatterPower: 24,
            underwater: underwater,
            bloomEnabled: bloomStrength > 0.01,
            bloomStrength: bloomStrength,
            bloomThreshold: 0.85,
            exposure: 1.0
        )
    }

    // MARK: - V1: view fog disabled by default, always off underwater

    static func checkViewFogDisabledByDefault() -> [String] {
        var failures: [String] = []
        let frame = sampleFrame(fogDensity: 0.04, underwater: false)
        let defaultPlan = MacFilamentRenderPolicy.resolveViewFog(
            auroraFrame: frame,
            drawDistanceMeters: 128,
            cameraFar: 1100,
            filter: MacRenderDebugFilter()
        )
        if defaultPlan.enabled {
            failures.append("V1: Y-up Filament View.FogOptions must be disabled by default")
        }
        if abs(defaultPlan.heightFalloff) > 0.0001 {
            failures.append("V1: default plan heightFalloff must be 0, got \(defaultPlan.heightFalloff)")
        }
        if defaultPlan.fogColorFromIbl {
            failures.append("V1: IBL fog color injection must be off by default")
        }
        if defaultPlan.inScatteringSize >= 0 {
            failures.append("V1: radial in-scattering must be disabled by default")
        }

        let underwaterOptIn = MacFilamentRenderPolicy.resolveViewFog(
            auroraFrame: sampleFrame(fogDensity: 0.08, underwater: true),
            drawDistanceMeters: 128,
            cameraFar: 1100,
            filter: MacRenderDebugFilter(showFilamentViewFog: true)
        )
        if underwaterOptIn.enabled {
            failures.append("V1: Filament View.FogOptions must stay disabled underwater")
        }
        return failures
    }

    // MARK: - V2: diagnostic view-fog opt-in is Z-up safe

    static func checkViewFogOptInIsZUpSafe() -> [String] {
        var failures: [String] = []
        let plan = MacFilamentRenderPolicy.resolveViewFog(
            auroraFrame: sampleFrame(fogDensity: 0.5, underwater: false),
            drawDistanceMeters: 128,
            cameraFar: 1100,
            filter: MacRenderDebugFilter(showFilamentViewFog: true)
        )
        if !plan.enabled {
            failures.append("V2: diagnostic view-fog opt-in must enable the plan")
        }
        if abs(plan.heightFalloff) > 0.0001 {
            failures.append("V2: heightFalloff must stay 0 in Z-up world space, got \(plan.heightFalloff)")
        }
        if abs(plan.height) > 0.0001 {
            failures.append("V2: height must stay 0 in Z-up world space, got \(plan.height)")
        }
        if plan.fogColorFromIbl {
            failures.append("V2: fogColorFromIbl must stay false")
        }
        if plan.inScatteringSize >= 0 {
            failures.append("V2: inScatteringSize must stay negative")
        }
        if !(0.04...0.45).contains(plan.maximumOpacity) {
            failures.append("V2: maximumOpacity must stay bounded <= 0.45, got \(plan.maximumOpacity)")
        }
        if !(0.0005...0.012).contains(plan.density) {
            failures.append("V2: density must stay bounded <= 0.012, got \(plan.density)")
        }
        // Exact clamp goldens: 0.5 * 14 = 7 -> 0.45; 0.5 * 0.25 = 0.125 -> 0.012.
        if abs(plan.maximumOpacity - 0.45) > 0.0001 {
            failures.append("V2: maximumOpacity golden is 0.45, got \(plan.maximumOpacity)")
        }
        if abs(plan.density - 0.012) > 0.0001 {
            failures.append("V2: density golden is 0.012, got \(plan.density)")
        }
        return failures
    }

    // MARK: - V3: post-process bounds bloom and disables cleanly

    static func checkPostProcessBounds() -> [String] {
        var failures: [String] = []
        let extremeSettings = MacAuroraRenderSettings(bloomStrength: 1.5)
        let extremeFrame = sampleFrame(bloomStrength: 1.5)

        let active = MacFilamentRenderPolicy.resolvePostProcess(
            glowOn: true,
            auroraSettings: extremeSettings,
            auroraFrame: extremeFrame,
            filter: MacRenderDebugFilter()
        )
        if !active.postProcessingEnabled || !active.bloomEnabled {
            failures.append("V3: extreme bloom input must still produce an active plan")
        }
        if active.bloomStrength > MacFilamentRenderPolicy.maxFilamentBloomStrength + 0.00001 {
            failures.append("V3: bloom strength must be capped at \(MacFilamentRenderPolicy.maxFilamentBloomStrength), got \(active.bloomStrength)")
        }
        if abs(active.bloomStrength - 0.28) > 0.0001 {
            failures.append("V3: bloom strength golden is 0.28 (1.5 * 0.35 clamped), got \(active.bloomStrength)")
        }
        if abs(active.bloomHighlightClamp - MacFilamentRenderPolicy.maxBloomHighlightClamp) > 0.001 {
            failures.append("V3: highlightClamp golden is 4.0, got \(active.bloomHighlightClamp)")
        }
        if active.bloomLevels != MacFilamentRenderPolicy.safeFilamentBloomLevels {
            failures.append("V3: bloom levels golden is 3, got \(active.bloomLevels)")
        }
        if abs(active.bloomAnamorphism - 1.0) > 0.001 {
            failures.append("V3: bloom anamorphism golden is 1.0, got \(active.bloomAnamorphism)")
        }
        if active.bloomLensFlare {
            failures.append("V3: lens flare must stay disabled")
        }
        if active.bloomResolution > 384 {
            failures.append("V3: bloom resolution must stay bounded <= 384, got \(active.bloomResolution)")
        }
        if active.bloomResolution != 384 {
            failures.append("V3: bloom resolution golden is 384 (512 clamped), got \(active.bloomResolution)")
        }

        let disabledByFilter = MacFilamentRenderPolicy.resolvePostProcess(
            glowOn: true,
            auroraSettings: extremeSettings,
            auroraFrame: extremeFrame,
            filter: MacRenderDebugFilter(showFilamentBloom: false)
        )
        if disabledByFilter.postProcessingEnabled || disabledByFilter.bloomEnabled {
            failures.append("V3: showFilamentBloom=false must disable post-processing")
        }
        if abs(disabledByFilter.bloomStrength) > 0.0001 {
            failures.append("V3: disabled plan bloom strength must be 0, got \(disabledByFilter.bloomStrength)")
        }

        let disabledByUser = MacFilamentRenderPolicy.resolvePostProcess(
            glowOn: false,
            auroraSettings: extremeSettings,
            auroraFrame: extremeFrame,
            filter: MacRenderDebugFilter()
        )
        if disabledByUser.postProcessingEnabled || disabledByUser.bloomEnabled {
            failures.append("V3: glowOn=false must disable post-processing")
        }
        return failures
    }

    // MARK: - V4: god rays, aurora, dynamic resolution bounds

    static func checkGodRaysAuroraAndDynamicResolution() -> [String] {
        var failures: [String] = []
        let cappedRays = MacFilamentRenderPolicy.resolveGodRaysStrength(
            rawStrength: 1.0,
            showSky: true,
            filter: MacRenderDebugFilter()
        )
        if cappedRays <= 0 || cappedRays > MacFilamentRenderPolicy.maxFilamentGodRaysStrength + 0.00001 {
            failures.append("V4: god-ray strength must be in (0, 0.45], got \(cappedRays)")
        }
        if abs(cappedRays - 0.45) > 0.0001 {
            failures.append("V4: god-ray strength golden is 0.45 (1.0 * 0.65 clamped), got \(cappedRays)")
        }
        if abs(MacFilamentRenderPolicy.resolveGodRaysStrength(
            rawStrength: 0.8,
            showSky: true,
            filter: MacRenderDebugFilter(showGodRays: false)
        )) > 0.0001 {
            failures.append("V4: showGodRays=false must zero god-ray strength")
        }
        if abs(MacFilamentRenderPolicy.resolveGodRaysStrength(
            rawStrength: Float.nan,
            showSky: true,
            filter: MacRenderDebugFilter()
        )) > 0.0001 {
            failures.append("V4: NaN god-ray strength must resolve to 0")
        }
        if abs(MacFilamentRenderPolicy.resolveSkyAuroraStrength(
            rawStrength: 0.75,
            showSky: true,
            filter: MacRenderDebugFilter(showSkyAurora: false)
        )) > 0.0001 {
            failures.append("V4: showSkyAurora=false must zero aurora strength")
        }
        if abs(MacFilamentRenderPolicy.resolveSkyAuroraStrength(
            rawStrength: 0.75,
            showSky: true,
            filter: MacRenderDebugFilter(isolatedLocalId: 42)
        )) > 0.0001 {
            failures.append("V4: isolatedLocalId must zero aurora strength")
        }
        if !MacFilamentRenderPolicy.resolveDynamicResolutionEnabled(
            userEnabled: true, filter: MacRenderDebugFilter()) {
            failures.append("V4: dynamic resolution must be enabled by default")
        }
        if MacFilamentRenderPolicy.resolveDynamicResolutionEnabled(
            userEnabled: true,
            filter: MacRenderDebugFilter(enableDynamicResolution: false)) {
            failures.append("V4: enableDynamicResolution=false must disable dynamic resolution")
        }
        return failures
    }

    // MARK: - V5: filter reports active overrides for every Filament pass toggle

    static func checkFilterReportsOverrides() -> [String] {
        var failures: [String] = []
        if MacRenderDebugFilter().hasActiveOverrides {
            failures.append("V5: default filter must report no active overrides")
        }
        let cases: [(String, MacRenderDebugFilter)] = [
            ("showCloudsAndStars=false", MacRenderDebugFilter(showCloudsAndStars: false)),
            ("showSkyAurora=false", MacRenderDebugFilter(showSkyAurora: false)),
            ("showGodRays=false", MacRenderDebugFilter(showGodRays: false)),
            ("showFilamentBloom=false", MacRenderDebugFilter(showFilamentBloom: false)),
            ("showFilamentViewFog=true", MacRenderDebugFilter(showFilamentViewFog: true)),
            ("enableDynamicResolution=false", MacRenderDebugFilter(enableDynamicResolution: false)),
        ]
        for (label, filter) in cases {
            if !filter.hasActiveOverrides {
                failures.append("V5: \(label) must report an active override")
            }
        }
        return failures
    }

    // MARK: - V6: diagnostics markdown includes the telemetry section

    static func checkTelemetryMarkdown() -> [String] {
        var failures: [String] = []
        let telemetry = MacRenderPipelineTelemetry(
            backendLabel: "Filament (Metal)",
            postProcessingEnabled: true,
            toneMapping: "LINEAR",
            bloomEnabled: true,
            bloomStrength: 0.19,
            bloomLevels: 3,
            bloomHighlightClamp: 4.0,
            viewFogEnabled: false,
            viewFogIblColor: false,
            dynamicResolutionEnabled: true,
            maxRenderScalePercent: 100,
            auroraSkyActive: false,
            godRaysActive: true,
            godRaysStrength: 0.15,
            refractionPassActive: false
        )
        let md = MacRenderPipelineTelemetryFormatter.markdownLines(telemetry).joined(separator: "\n")
        if !md.contains("## Render Pipeline & Post-Processing Telemetry") {
            failures.append("V6: markdown must contain the telemetry section header")
        }
        if !md.contains("Filament (Metal)") {
            failures.append("V6: markdown must contain the Metal backend label")
        }
        if !md.contains("highlightClamp=`4.00`") {
            failures.append("V6: markdown must contain highlightClamp=`4.00`")
        }
        if !md.contains("**Filament View Fog:** enabled=`false`, iblColor=`false`") {
            failures.append("V6: markdown must contain the view-fog line")
        }
        return failures
    }

    // MARK: - V7: sky world-vertex-domain shell (cycle 414, Android 96331384)

    static func checkSkyWorldVertexDomain() -> [String] {
        var failures: [String] = []
        // Priority hierarchy, back to front.
        let priorities = [
            MacFilamentRenderPolicy.prioritySky,
            MacFilamentRenderPolicy.priorityStarsAndAurora,
            MacFilamentRenderPolicy.priorityClouds,
            MacFilamentRenderPolicy.priorityOpaqueWorld,
            MacFilamentRenderPolicy.priorityWater,
            MacFilamentRenderPolicy.priorityTransparentAndParticles,
            MacFilamentRenderPolicy.priorityGodRays,
        ]
        if priorities != [0, 1, 2, 4, 5, 6, 7] {
            failures.append("V7: priority hierarchy must be 0,1,2,4,5,6,7")
        }
        // Dome shell: strictly nested, inside CAMERA_FAR
        // 1100, beyond the 512 m max draw distance.
        let radii = [
            MacFilamentRenderPolicy.skyDomeRadiusMeters,
            MacFilamentRenderPolicy.starsAuroraDomeRadiusMeters,
            MacFilamentRenderPolicy.cloudsDomeRadiusMeters,
            MacFilamentRenderPolicy.godRaysDomeRadiusMeters,
        ]
        if radii != [1060, 1050, 1040, 1030] {
            failures.append("V7: dome radii must be 1060,1050,1040,1030")
        }
        for radius in radii where !(radius > 512 && radius < 1100) {
            failures.append("V7: dome radius \(radius) outside 512..<1100")
        }
        // Every sky layer: world domain, depth-culled, no
        // depth write.
        for layer in MacSkyMaterialContract.allLayers {
            if layer.vertexDomain != "world" {
                failures.append("V7: \(layer.materialName) must be vertexDomain world")
            }
            if !layer.depthCulling || layer.depthWrite {
                failures.append("V7: \(layer.materialName) must depth-cull without depth write")
            }
        }
        if MacSkyMaterialContract.sky.blending != "opaque"
            || MacSkyMaterialContract.clouds.blending != "transparent" {
            failures.append("V7: sky opaque / clouds transparent blending")
        }
        // Aurora/god-rays contracts agree with the policy.
        if MacAuroraMaterialContract.auroraSkyPriority != 1
            || MacAuroraMaterialContract.godRaysPriority != 7
            || MacAuroraMaterialContract.auroraSkyVertexDomain != "world"
            || MacAuroraMaterialContract.godRaysVertexDomain != "world"
            || !MacAuroraMaterialContract.auroraSkyDepthCulling
            || !MacAuroraMaterialContract.godRaysDepthCulling
            || MacAuroraMaterialContract.godRaysIcosphereSubdivision != 2 {
            failures.append("V7: aurora/god-rays contract must match policy shell")
        }
        return failures
    }
}

import Foundation

// MARK: - Aurora / god rays (mirror cycle 181, Android c6c98df0)
//
// A pure-Swift mirror of the Android trunk's aurora atmosphere
// model — `core/env/AuroraAtmosphere.kt` (new in commit
// `c6c98df0240e3a160b5a2f161b986698dfb8363a`, "feat(graphics):
// add atmospheric aurora and god rays", landed 13:40:47 CST
// Dec 5, 2026; parent `b9b7629c`, remote head of
// Kaleaon/Linkpoint-Android at cycle start). The trunk file is
// 260 lines; this file ports it line for line — same constants,
// same clamps, same evaluation order — so the two shells solve
// the same frame from the same inputs. The full surface table
// with file:line pins, the test vectors, and the carried
// kitchen-sink list live in `docs/AURORA-GOD-RAYS-MACOS.md`.
//
// What this file IS: the solver (`MacAuroraAtmosphere.
// evaluate`), the settings shape (`MacAuroraRenderSettings`),
// the per-frame result (`MacAuroraAtmosphereFrame`), and the two
// pure consumers of that result — the Filament fog-options
// resolver (`MacAuroraFogOptions`, the trunk's
// `WorldRenderer.syncAuroraFog`) and the bloom scaler
// (`MacAuroraBloom`, the trunk's `WorldRenderer.syncGlow`
// aurora half). The sky-dome + god-ray pass itself
// (`updateAurora` + the two `.mat` files) lives in
// `AuroraPass.swift`: this file computes values, the pass owns
// GPU handles — the `MacWaterPrimRendererBackend` precedent.
//
// What this file is NOT: a renderer. There is no Filament world
// view in the shell yet (O85-1), so nothing here touches the
// framework and nothing here draws. The solver runs the moment a
// world view exists to feed it an environment sample; until then
// the vectors in the spec doc are the check, run by hand.
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - FIRST XCODE BUILD: confirm the base export spellings
//
// The adapter that builds `MacAuroraEnvInput` from the base
// `EnvSample` (F181-B2) must confirm, in the generated
// Kotlin/Native header, before writing the adapter:
//   * `SkyState.lightDirection` — DoubleArray export spelling
//     ([Double]? / NSData?).
//   * `EnvSample.lightColor` / `ambientColor` — derived getters
//     (`sunDiffuse` by day, `moonDiffuse` by night; `sky.ambient`
//     by day, `moonAmbient` by night); confirm they export at all
//     as Kotlin properties, or read the two branches from
//     `SkyState` + `Sky` and re-derive in the adapter (the
//     branches are pinned in the spec doc, never guessed).
//   * `Sky.cloudPosDensity1` — DoubleArray export spelling; the
//     solver reads index 2 only (default 0.35 when absent).
//   * `MacCameraPose` vs the base `CameraPose` — the solver takes
//     the shell's `MacCameraPose` (eye / center / up / fovYDegrees,
//     Z-up); the adapter converts, it never re-derives the basis.
// Do NOT work around a missing base field by computing any of
// these in Swift from other values: shared behaviour travels via
// linkpoint-base, always.

// MARK: - Settings shape (trunk `AuroraRenderSettings`)

/// The aurora / god-ray / fog / bloom configuration, field for
/// field with the trunk's `AuroraRenderSettings`
/// (`AuroraAtmosphere.kt:14-44`): same fields, same defaults,
/// same ranges. `skyAuroraForcePreview` is SESSION-ONLY — the
/// trunk never persists it (`ViewerHost.kt` hardcodes `false`
/// at init; `Prefs.kt` has no key for it), so the store forces
/// it back to `false` on load (see `AuroraSettings.swift`).
/// `progressiveAvatarStreaming` is a session/streaming
/// preference, not a shader knob: it is stored here because the
/// trunk stores it here (`Prefs.kt`), but its enforcement is the
/// SharedTextureStreamer / AdaptiveFrameGovernor follow-up
/// (queued, F181-B5) — this file never acts on it.
struct MacAuroraRenderSettings: Codable, Equatable {
    /// Sun/moon radial god rays shader pass toggle.
    var godRaysEnabled: Bool = true
    /// Crepuscular ray intensity multiplier in [0, 1].
    var godRaysIntensity: Float = 0.65
    /// Night/twilight northern lights sky dome aurora toggle.
    var skyAuroraEnabled: Bool = true
    /// Northern lights sky curtain intensity multiplier in [0, 1].
    var skyAuroraIntensity: Float = 0.55
    /// When true, displays sky aurora regardless of sun elevation
    /// (useful in PhotoTools). Session-only, never persisted.
    var skyAuroraForcePreview: Bool = false
    /// Atmospheric fog density multiplier in [0, 2]
    /// (1.0 = region EEP baseline).
    var fogDensityMultiplier: Float = 1.0
    /// Bloom/glow post-processing strength in [0, 1.5].
    var bloomStrength: Float = 0.55
    /// Prioritize self & nearby avatars ahead of distant scenery
    /// during streaming.
    var progressiveAvatarStreaming: Bool = true

    static let `default` = MacAuroraRenderSettings()

    /// The trunk's `normalized()`: clamps the four ranged fields
    /// into their ranges; the toggles and the force-preview flag
    /// pass through unchanged.
    func normalized() -> MacAuroraRenderSettings {
        var next = self
        next.godRaysIntensity = godRaysIntensity.clamped(to: 0...1)
        next.skyAuroraIntensity = skyAuroraIntensity.clamped(to: 0...1)
        next.fogDensityMultiplier = fogDensityMultiplier.clamped(to: 0...2)
        next.bloomStrength = bloomStrength.clamped(to: 0...1.5)
        return next
    }
}

// MARK: - Solver inputs (the `EnvSample` fields the solver reads)

/// Exactly the `EnvSample` fields `AuroraAtmosphere.evaluate`
/// reads — nothing more. The adapter builds this from the base
/// `EnvSample` when the export lands (F181-B2); until then the
/// fields are pinned here with their trunk provenance so the
/// solver stays a line-for-line port and the adapter has one
/// place to fill in.
///
/// Field map (trunk `core/env/RegionEnvironment.kt` for
/// `EnvSample`, `core/env/Environment.kt` for `Sky` /
/// `SkyState` / `Water`):
///   * `lightDirection` — `SkyState.lightDirection` (towards
///     whichever of sun / moon is up; (0, 0, -1) when neither
///     is up). `EnvSample.lightDirection` is the same value.
///   * `sunUp` — `SkyState.sunUp`.
///   * `lightColor` — `EnvSample.lightColor`: `sunDiffuse` by
///     day, `moonDiffuse` by night.
///   * `ambientColor` — `EnvSample.ambientColor`: the RAW sky
///     ambient (`Sky.ambient`) by day, the fixed moon ambient
///     by night — deliberately NOT `SkyState.sunAmbient`
///     (the cloud-shadow raise, which has no caller outside
///     `LLSettingsSky`).
///   * `hazeDensity` / `hazeHorizon` — `Sky.hazeDensity` /
///     `Sky.hazeHorizon`.
///   * `blueHorizon` — `Sky.blueHorizon`.
///   * `cloudPosDensity1` — `Sky.cloudPosDensity1` (vec4); the
///     solver reads index 2 only, defaulting to 0.35.
///   * `waterFogColor` / `waterFogDensity` / `waterFogMod` —
///     `Water.fogColor` / `Water.fogDensity` / `Water.fogMod`.
struct MacAuroraEnvInput: Equatable {
    var lightDirection: [Double]
    var sunUp: Bool
    var lightColor: [Double]
    var ambientColor: [Double]
    var hazeDensity: Double
    var hazeHorizon: Double
    var blueHorizon: [Double]
    var cloudPosDensity1: [Double]
    var waterFogColor: [Double]
    var waterFogDensity: Double
    var waterFogMod: Double

    init(
        lightDirection: [Double] = [0, 0, -1],
        sunUp: Bool = true,
        lightColor: [Double] = [1, 1, 1],
        ambientColor: [Double] = [0.25, 0.25, 0.25],
        hazeDensity: Double = 0.7,
        hazeHorizon: Double = 0.19,
        blueHorizon: [Double] = [0.4954, 0.4954, 0.6399],
        cloudPosDensity1: [Double] = [5.0, 0.001, -0.4799, 0.2699],
        waterFogColor: [Double] = [0.015, 0.15, 0.25],
        waterFogDensity: Double = 0.15,
        waterFogMod: Double = 0.0
    ) {
        self.lightDirection = lightDirection
        self.sunUp = sunUp
        self.lightColor = lightColor
        self.ambientColor = ambientColor
        self.hazeDensity = hazeDensity
        self.hazeHorizon = hazeHorizon
        self.blueHorizon = blueHorizon
        self.cloudPosDensity1 = cloudPosDensity1
        self.waterFogColor = waterFogColor
        self.waterFogDensity = waterFogDensity
        self.waterFogMod = waterFogMod
    }
}

// MARK: - Per-frame result (trunk `AuroraAtmosphereFrame`)

/// Per-frame solved atmosphere, crepuscular god-ray, sky-aurora,
/// fog, and bloom parameters — the trunk's
/// `AuroraAtmosphereFrame` (`AuroraAtmosphere.kt:46-69`), field
/// for field. Colours are linear RGB Float triples, in the
/// trunk's `FloatArray` order.
struct MacAuroraAtmosphereFrame: Equatable {
    var godRaysStrength: Float
    var sunScreenU: Float
    var sunScreenV: Float
    var godRaysColor: [Float]
    var lightIsSun: Bool
    var sunAlignment: Float
    var auroraStrength: Float
    var auroraPhase: Float
    var auroraPrimaryColor: [Float]
    var auroraSecondaryColor: [Float]
    var fogDensity: Float
    var fogHeightFalloff: Float
    var fogHorizonColor: [Float]
    var fogInscatterColor: [Float]
    var fogInscatterPower: Float
    var underwater: Bool
    var bloomEnabled: Bool
    var bloomStrength: Float
    var bloomThreshold: Float
    var exposure: Float
}

// MARK: - Solver (trunk `AuroraAtmosphere.evaluate`)

/// Pure-Swift solver for Aurora-Viewer visual effects — a
/// line-for-line port of `AuroraAtmosphere.evaluate`
/// (`AuroraAtmosphere.kt:92-246`):
///   * screen-space sun & moon crepuscular god-ray projection,
///     elevation envelope, and cloud modulation
///   * night & twilight sky aurora visibility curve and curtain
///     phase
///   * height-aware + directional Mie-inscatter atmospheric fog
///   * unified bloom & exposure parameters for ES 3.0/2.0 and
///     Filament
///
/// The port keeps the trunk's evaluation order and every magic
/// number verbatim; where the trunk's `MacVec3.normalized()`
/// would silently substitute the wrong fallback (it always
/// returns (1, 0, 0) on a degenerate vector), the solver uses
/// `normalizeOrDefault` with the trunk's per-call fallback
/// (D181-1). Z-up region coordinates throughout, like the trunk.
enum MacAuroraAtmosphere {
    /// Aurora curtain colours (`AuroraAtmosphere.kt:89-91`).
    static let auroraEmerald: [Float] = [0.14, 0.92, 0.60]
    static let auroraViolet: [Float] = [0.56, 0.24, 0.90]
    static let moonRayTint: [Float] = [0.68, 0.80, 1.00]

    static func evaluate(
        sample: MacAuroraEnvInput,
        cameraPose: MacCameraPose,
        aspectRatio: Float,
        waterHeight: Float,
        timeSeconds: Float,
        settings: MacAuroraRenderSettings = .default,
        glowEnabled: Bool = true
    ) -> MacAuroraAtmosphereFrame {
        let cfg = settings.normalized()
        let underwater = cameraPose.eye.z < waterHeight

        // Active directional light vector (normalized, Z-up).
        let rawLx = Float(sample.lightDirection[safe: 0] ?? 0)
        let rawLy = Float(sample.lightDirection[safe: 1] ?? 0)
        let rawLz = Float(sample.lightDirection[safe: 2] ?? 0)
        let lLen = sqrt(rawLx * rawLx + rawLy * rawLy + rawLz * rawLz).clamped(min: 1e-5)
        let lx = rawLx / lLen
        let ly = rawLy / lLen
        let lz = rawLz / lLen

        // Camera orthonormal basis in Z-up region coordinates.
        let fwd = normalizeOrDefault(cameraPose.center - cameraPose.eye, fallback: MacVec3(1, 0, 0))
        let upHint = normalizeOrDefault(cameraPose.up, fallback: MacVec3(0, 0, 1))
        let right = normalizeOrDefault(fwd.cross(upHint), fallback: MacVec3(0, -1, 0))
        let camUp = normalizeOrDefault(right.cross(fwd), fallback: MacVec3(0, 0, 1))

        let forwardDot = fwd.x * lx + fwd.y * ly + fwd.z * lz
        let rightDot = right.x * lx + right.y * ly + right.z * lz
        let upDot = camUp.x * lx + camUp.y * ly + camUp.z * lz

        // Project light direction to normalized screen coordinates
        // [0, 1] (clamped safely off-screen).
        let safeAspect = aspectRatio.clamped(to: 0.35...4.0)
        let fovRad = (cameraPose.fovYDegrees.clamped(to: 25...120) * Float.pi / 180.0)
        let tanHalfY = max(tan(fovRad * 0.5), 0.1)
        let tanHalfX = tanHalfY * safeAspect
        let projDenom = max(forwardDot, 0.12)
        let ndcX = (rightDot / (projDenom * tanHalfX)).clamped(to: -1.6...1.6)
        let ndcY = (upDot / (projDenom * tanHalfY)).clamped(to: -1.6...1.6)
        let sunScreenU = ndcX * 0.5 + 0.5
        let sunScreenV = ndcY * 0.5 + 0.5

        // Crepuscular god rays envelope:
        //   - Requires forward hemisphere alignment (smooth ramp
        //     from dot 0.15 to 0.95)
        //   - Smooth horizon fade as light sets below horizon;
        //     gentle boost near golden-hour grazing angles
        //   - Modulated by cloud cover so moderate clouds
        //     accentuate shafts without vanishing in clear skies
        let alignment = smoothstep(0.12, 0.96, forwardDot)
        let horizonFade = smoothstep(-0.08, 0.12, lz)
        let goldenHourBoost = 1.0 + 0.35 * (1.0 - smoothstep(0.08, 0.65, abs(lz)))
        let cloudCoverage = Float(sample.cloudPosDensity1[safe: 2] ?? 0.35).clamped(to: 0...1)
        let cloudAccent = 0.78 + 0.32 * smoothstep(0.05, 0.55, cloudCoverage)
            * (1 - 0.55 * smoothstep(0.75, 1, cloudCoverage))
        let bodyScale: Float = sample.sunUp ? 1.0 : 0.58
        let offScreenDist = max(max(abs(ndcX) - 1.0, abs(ndcY) - 1.0), 0)
        let offScreenFade = 1.0 - smoothstep(0.0, 0.6, offScreenDist)

        let godRaysStrength: Float
        if !cfg.godRaysEnabled || underwater || cfg.godRaysIntensity <= 0.001 {
            godRaysStrength = 0
        } else {
            godRaysStrength = (cfg.godRaysIntensity * alignment * horizonFade
                * goldenHourBoost * cloudAccent * bodyScale * offScreenFade)
                .clamped(to: 0...1.0)
        }

        let sunColor = sample.lightColor
        let godRaysColor: [Float]
        if sample.sunUp {
            // Warm atmospheric gold blended with the region's
            // actual EEP sunlight color.
            godRaysColor = [
                (Float(sunColor[safe: 0] ?? 1) * 0.78 + 0.28).clamped(to: 0.35...1.25),
                (Float(sunColor[safe: 1] ?? 1) * 0.72 + 0.20).clamped(to: 0.28...1.15),
                (Float(sunColor[safe: 2] ?? 1) * 0.58 + 0.10).clamped(to: 0.18...1.05),
            ]
        } else {
            godRaysColor = [
                (moonRayTint[0] * 0.75 + Float(sunColor[safe: 0] ?? 1) * 0.35).clamped(to: 0.35...1.0),
                (moonRayTint[1] * 0.75 + Float(sunColor[safe: 1] ?? 1) * 0.35).clamped(to: 0.45...1.0),
                (moonRayTint[2] * 0.80 + Float(sunColor[safe: 2] ?? 1) * 0.30).clamped(to: 0.60...1.1),
            ]
        }

        // Sky aurora (northern lights) visibility: emerges
        // naturally during twilight & night, or whenever
        // PhotoTools force-preview is toggled on.
        let sunZ: Float = sample.sunUp ? lz : -abs(lz)
        let nightVisibility: Float
        if cfg.skyAuroraForcePreview {
            nightVisibility = 1.0
        } else {
            let twilightCurve = 1.0 - smoothstep(-0.10, 0.16, sunZ)
            nightVisibility = sample.sunUp ? twilightCurve : max(twilightCurve, 0.85)
        }
        let auroraStrength: Float
        if !cfg.skyAuroraEnabled || underwater || cfg.skyAuroraIntensity <= 0.001 {
            auroraStrength = 0
        } else {
            auroraStrength = (cfg.skyAuroraIntensity * nightVisibility).clamped(to: 0...1.0)
        }
        var auroraPhase = (timeSeconds * 0.18).truncatingRemainder(dividingBy: 2.0 * Float.pi)
        if auroraPhase < 0 { auroraPhase += 2.0 * Float.pi }

        // Atmospheric distance + height fog parameters.
        let hazeBase = Float(sample.hazeDensity.clamped(to: 0.05...2.5)) * 0.0042
            + Float(sample.hazeHorizon.clamped(to: 0...1.5)) * 0.0018
        let fogDensity: Float
        if underwater {
            fogDensity = Float(MacWaterFog.modifiedWaterFogDensity(
                density: sample.waterFogDensity,
                fogMod: sample.waterFogMod,
                underwater: true)).clamped(to: 0.02...4.0)
        } else {
            fogDensity = (hazeBase * cfg.fogDensityMultiplier).clamped(to: 0...0.035)
        }
        let fogHeightFalloff: Float = underwater
            ? 0.0
            : (0.012 + 0.006 * cfg.fogDensityMultiplier).clamped(to: 0.004...0.03)

        let fogHorizonColor: [Float]
        if underwater {
            fogHorizonColor = [
                Float(sample.waterFogColor[safe: 0] ?? 0).clamped(to: 0...1),
                Float(sample.waterFogColor[safe: 1] ?? 0).clamped(to: 0...1),
                Float(sample.waterFogColor[safe: 2] ?? 0).clamped(to: 0...1),
            ]
        } else {
            let bh = sample.blueHorizon
            let amb = sample.ambientColor
            let dayMix: Float = sample.sunUp ? 0.76 : 0.42
            fogHorizonColor = [
                (Float(bh[safe: 0] ?? 0) * dayMix + Float(amb[safe: 0] ?? 0) * (1 - dayMix)).clamped(to: 0.02...1),
                (Float(bh[safe: 1] ?? 0) * dayMix + Float(amb[safe: 1] ?? 0) * (1 - dayMix)).clamped(to: 0.03...1),
                (Float(bh[safe: 2] ?? 0) * dayMix + Float(amb[safe: 2] ?? 0) * (1 - dayMix)).clamped(to: 0.05...1),
            ]
        }

        let fogInscatterColor: [Float] = [
            godRaysColor[0].clamped(to: 0.15...1.15),
            godRaysColor[1].clamped(to: 0.15...1.15),
            godRaysColor[2].clamped(to: 0.15...1.15),
        ]
        let fogInscatterPower: Float = sample.sunUp ? 6.5 : 5.0

        let effectiveBloomEnabled = glowEnabled && cfg.bloomStrength > 0.01
        let effectiveBloomStrength: Float = effectiveBloomEnabled ? cfg.bloomStrength : 0
        let bloomThreshold = (1.05 - 0.18 * min(effectiveBloomStrength, 1.0)).clamped(to: 0.75...1.15)
        let exposure: Float = sample.sunUp ? 1.0 : 1.08

        return MacAuroraAtmosphereFrame(
            godRaysStrength: godRaysStrength,
            sunScreenU: sunScreenU,
            sunScreenV: sunScreenV,
            godRaysColor: godRaysColor,
            lightIsSun: sample.sunUp,
            sunAlignment: alignment,
            auroraStrength: auroraStrength,
            auroraPhase: auroraPhase,
            auroraPrimaryColor: auroraEmerald,
            auroraSecondaryColor: auroraViolet,
            fogDensity: fogDensity,
            fogHeightFalloff: fogHeightFalloff,
            fogHorizonColor: fogHorizonColor,
            fogInscatterColor: fogInscatterColor,
            fogInscatterPower: fogInscatterPower,
            underwater: underwater,
            bloomEnabled: effectiveBloomEnabled,
            bloomStrength: effectiveBloomStrength,
            bloomThreshold: bloomThreshold,
            exposure: exposure
        )
    }

    /// The trunk's `smoothstep` (`AuroraAtmosphere.kt:248-252`,
    /// internal): the Hermite edge, with the degenerate
    /// edge0 == edge1 branch preserved.
    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        if edge0 == edge1 { return x < edge0 ? 0 : 1 }
        let t = ((x - edge0) / (edge1 - edge0)).clamped(to: 0...1)
        return t * t * (3 - 2 * t)
    }

    /// The trunk's `normalizeOrDefault`
    /// (`AuroraAtmosphere.kt:263-266`): normalize, or the
    /// caller-supplied fallback when the vector is degenerate.
    /// NOT `MacVec3.normalized()` — that always falls back to
    /// (1, 0, 0), which is the right fallback for `fwd` only and
    /// the wrong one for `upHint` (0, 0, 1), `right` (0, -1, 0),
    /// and `camUp` (0, 0, 1) (D181-1).
    static func normalizeOrDefault(_ v: MacVec3, fallback: MacVec3) -> MacVec3 {
        let len = sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
        return len > 1e-5 ? MacVec3(v.x / len, v.y / len, v.z / len) : fallback
    }
}

// MARK: - Fog consumer (trunk `WorldRenderer.syncAuroraFog`)

/// The Filament fog options one aurora frame resolves to — a
/// pure mirror of the trunk's `WorldRenderer.syncAuroraFog`
/// (`WorldRenderer.kt`, landed in c6c98df0): the quantised
/// signature gate (the world view applies only when the
/// signature moves) and the `View.FogOptions` mapping. The
/// world view owns the Filament `View` and applies the resolved
/// options; this struct only computes them. `CAMERA_FAR` is the
/// trunk's `WorldRenderer.CAMERA_FAR` (1100 m).
struct MacAuroraFogOptions: Equatable {
    var enabled: Bool
    /// `FogOptions.distance` — 2.5 m underwater, 28 m above.
    var distance: Float
    /// `FogOptions.cutOffDistance` — draw distance × 1.15,
    /// capped at `CAMERA_FAR - 40`.
    var cutOffDistance: Float
    /// `FogOptions.maximumOpacity`.
    var maximumOpacity: Float
    /// `FogOptions.density`.
    var density: Float
    /// `FogOptions.height` — the camera height.
    var height: Float
    /// `FogOptions.heightFalloff`.
    var heightFalloff: Float
    /// `FogOptions.inScatteringStart` — 0 underwater, 18 above.
    var inScatteringStart: Float
    /// `FogOptions.inScatteringSize` — -1 underwater, 24 above.
    var inScatteringSize: Float
    /// `FogOptions.fogColorFromIbl` — dynamic-sky IBL on, and
    /// not underwater.
    var fogColorFromIbl: Bool
    /// `FogOptions.color` — the frame's fog horizon colour.
    var color: [Float]

    static let cameraFar: Float = 1100

    /// The trunk's quantised signature: the world view keeps the
    /// last applied signature and applies only when it moves
    /// (`syncAuroraFog` returns early on `sig ==
    /// lastAppliedFogHash`). Density ×1000, falloff ×1000,
    /// colours ×100, rounded to integers.
    static func signature(for frame: MacAuroraAtmosphereFrame) -> Int {
        let enabled = frame.fogDensity > 0.0005 ? 1 : 0
        let qDensity = Int((frame.fogDensity * 1000).rounded())
        let qFalloff = Int((frame.fogHeightFalloff * 1000).rounded())
        let qR = Int(((frame.fogHorizonColor[safe: 0] ?? 0) * 100).rounded())
        let qG = Int(((frame.fogHorizonColor[safe: 1] ?? 0) * 100).rounded())
        let qB = Int(((frame.fogHorizonColor[safe: 2] ?? 0) * 100).rounded())
        return (((enabled * 31 + qDensity) * 31 + qFalloff)) * 31
            + ((qR * 31 + qG) * 31 + qB) + (frame.underwater ? 997 : 0)
    }

    /// Resolve the fog options for one frame. `drawDistanceMeters`
    /// is the shell's draw distance; `cameraHeight` is the eye
    /// height (the trunk's `camPos[2]`); `dynamicSkyIbl` is the
    /// session's dynamic-sky IBL flag.
    static func resolve(
        frame: MacAuroraAtmosphereFrame,
        drawDistanceMeters: Float,
        cameraHeight: Float,
        dynamicSkyIbl: Bool
    ) -> MacAuroraFogOptions {
        let enabled = frame.fogDensity > 0.0005
        let distance: Float = frame.underwater ? 2.5 : 28
        let cutOffDistance = min(drawDistanceMeters * 1.15, cameraFar - 40)
        let maximumOpacity: Float = frame.underwater
            ? 0.88
            : (frame.fogDensity * 20).clamped(to: 0.05...0.72)
        let density: Float = frame.underwater
            ? (frame.fogDensity * 0.06).clamped(to: 0.01...0.25)
            : (frame.fogDensity * 0.45).clamped(to: 0.001...0.05)
        return MacAuroraFogOptions(
            enabled: enabled,
            distance: distance,
            cutOffDistance: cutOffDistance,
            maximumOpacity: maximumOpacity,
            density: density,
            height: cameraHeight,
            heightFalloff: frame.fogHeightFalloff,
            inScatteringStart: frame.underwater ? 0 : 18,
            inScatteringSize: frame.underwater ? -1 : 24,
            fogColorFromIbl: dynamicSkyIbl && !frame.underwater,
            color: frame.fogHorizonColor
        )
    }
}

// MARK: - Bloom consumer (trunk `WorldRenderer.syncGlow`, aurora half)

/// The bloom half of the trunk's `syncGlow`: the aurora frame's
/// bloom strength is scaled by 0.65 into the Filament
/// `BloomOptions` strength, and bloom is on only while glow is
/// on AND the aurora bloom strength is above 0.01. The Glow
/// adapter owns the `BloomOptions` itself (`Glow.swift` /
/// `GlowSessionAdapter.swift`); this is the pure scaling rule
/// it applies to the aurora frame.
enum MacAuroraBloom {
    static func resolve(
        frame: MacAuroraAtmosphereFrame,
        settings: MacAuroraRenderSettings,
        glowOn: Bool
    ) -> (enabled: Bool, strength: Float) {
        let enabled = glowOn && settings.bloomStrength > 0.01
        let strength = (frame.bloomStrength * 0.65).clamped(to: 0...1)
        return (enabled, strength)
    }
}

// MARK: - Small helpers (this file's own, not trunk exports)
//
// The tree's convention: each file carries its own `private`
// copies (`Glow.swift`, `SunShadow.swift`,
// `MacPredictiveTexturePreloader.swift` all re-declare them),
// so these stay file-scoped and never collide at link time.

private extension Float {
    /// The trunk's `coerceIn` on Float.
    func clamped(to range: ClosedRange<Float>) -> Float {
        min(max(self, range.lowerBound), range.upperBound)
    }

    /// The trunk's `coerceAtLeast` on Float.
    func clamped(min lower: Float) -> Float {
        max(self, lower)
    }
}

private extension Double {
    /// The trunk's `coerceIn` on Double.
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private extension Array {
    /// The trunk's `getOrElse(index) { default }` — a safe
    /// indexed read that returns `defaultValue` when the index
    /// is out of range, so the solver never traps on a short
    /// array from a future base export.
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

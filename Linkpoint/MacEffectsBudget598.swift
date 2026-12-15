import Foundation

// Mirror cycle 598 (macOS): Android PR #765
// (de425195) "unify light/particle/weather budgets
// explicitly" — SharedEffectsBudgetResolver plus
// explicit ceilings on GraphicsPreset / DeviceTier /
// AdaptiveFrameGovernor, wired into both Android
// renderers.
//
// macOS translation, never an iOS/Android copy:
// - One renderer here (Filament on Metal), so there
//   is a single local-light budget; Android's GLES
//   arm has no mac twin and is not carried.
// - Battery Saver reads as macOS Low Power Mode;
//   thermal throttling is the .throttled tier of
//   MacThermalHeadroom509 (ProcessInfo.thermalState
//   serious/critical), passed in as a flag.
// - Multi-window: the budget is per-process and
//   shared by every window. It is never multiplied
//   by window count — three windows do not get
//   three weather systems. The menu-bar status line
//   reads `menuLabel`.
// - Credited, untouched: MacGraphicsPreset (preset
//   ladder, no effect ceilings until now),
//   MacAdaptiveFrameGovernor (particle budget only),
//   MacThermalHeadroom509. None unified preset +
//   device tier + governor + Low Power/thermal into
//   one explicit light/particle/weather budget —
//   that was the gap.
// - Policy only: no Metal-loop wiring is faked.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacEffectsBudget598 {
    static let defaultLightFarClipMeters: Float = 256
    static let defaultShelterCheckIntervalNs: Int64 =
        350_000_000
    /// Shelter checks never stretch past 10 s, however
    /// large a governor scale a caller hands in.
    static let maxShelterCheckIntervalNs: Int64 =
        10_000_000_000
    static let minLocalLights = 1
    static let maxLocalLights = 24
    static let weatherDropCapacity = 1024
    static let minDrawDistanceMeters: Float = 32
    static let maxDrawDistanceMeters: Float = 512
    static let effectiveDrawFloorMeters: Float = 64

    private static let conserveLightScale: Float = 0.25
    private static let conserveMaxParticles = 384
    private static let conserveParticleStepDivisor = 3
    private static let conserveShelterScale: Float = 4

    /// Explicit per-preset ceilings (Android #765
    /// GraphicsPreset, Filament arm), by preset level
    /// 0...6 (Low...Ultra). Levels clamp.
    struct Ceilings: Equatable {
        var maxLocalLights: Int
        var maxParticles: Int
        var maxWeatherDrops: Int
    }

    static func presetCeilings(level: Int) -> Ceilings {
        switch min(max(level, 0), 6) {
        case 0: return Ceilings(maxLocalLights: 6,
                                maxParticles: 256,
                                maxWeatherDrops: 256)
        case 1: return Ceilings(maxLocalLights: 10,
                                maxParticles: 512,
                                maxWeatherDrops: 384)
        case 2: return Ceilings(maxLocalLights: 16,
                                maxParticles: 1024,
                                maxWeatherDrops: 640)
        case 3: return Ceilings(maxLocalLights: 20,
                                maxParticles: 1280,
                                maxWeatherDrops: 768)
        default: return Ceilings(maxLocalLights: 24,
                                 maxParticles: 1536,
                                 maxWeatherDrops: 1024)
        }
    }

    /// Hardware ceilings (Android DeviceTierDefaults).
    /// The caller classifies the Mac (e.g. fanless /
    /// low-memory = constrained); this policy never
    /// guesses hardware.
    enum DeviceTier: Equatable {
        case constrained
        case standard
        case highEnd

        var ceilings: Ceilings {
            switch self {
            case .constrained:
                return Ceilings(maxLocalLights: 6,
                                maxParticles: 256,
                                maxWeatherDrops: 256)
            case .standard:
                return Ceilings(maxLocalLights: 16,
                                maxParticles: 1024,
                                maxWeatherDrops: 640)
            case .highEnd:
                return Ceilings(maxLocalLights: 24,
                                maxParticles: 1536,
                                maxWeatherDrops: 1024)
            }
        }
    }

    /// Governor inputs, with Android's per-tier
    /// defaults (full / balanced / conserve). A caller
    /// with a live MacAdaptiveFrameGovernor snapshot
    /// overrides maxParticles / particleStepDivisor;
    /// the light/weather scales are the fields #765
    /// added to the snapshot.
    struct Governor: Equatable {
        var localLightScale: Float
        var allowProjectorPrefetch: Bool
        var weatherDropScale: Float
        var shelterIntervalScale: Float
        var maxParticles: Int
        var particleStepDivisor: Int
        var drawDistanceScale: Float

        static let full = Governor(
            localLightScale: 1, allowProjectorPrefetch: true,
            weatherDropScale: 1, shelterIntervalScale: 1,
            maxParticles: 1536, particleStepDivisor: 1,
            drawDistanceScale: 1)
        static let balanced = Governor(
            localLightScale: 0.5,
            allowProjectorPrefetch: true,
            weatherDropScale: 0.5, shelterIntervalScale: 2,
            maxParticles: 768, particleStepDivisor: 2,
            drawDistanceScale: 0.8)
        static let conserve = Governor(
            localLightScale: 0.25,
            allowProjectorPrefetch: false,
            weatherDropScale: 0, shelterIntervalScale: 4,
            maxParticles: 384, particleStepDivisor: 3,
            drawDistanceScale: 0.6)
    }

    struct Resolved: Equatable {
        var maxLocalLights: Int
        var maxLightRangeMeters: Float
        var allowProjectorPrefetch: Bool
        var maxParticles: Int
        var particleStepDivisor: Int
        var maxWeatherDrops: Int
        var allowWeather: Bool
        var allowWeatherShelterQuery: Bool
        var weatherShelterCheckIntervalNs: Int64
        var hardThrottled: Bool

        /// Menu-bar / View-menu status line.
        var menuLabel: String {
            let weather = allowWeather
                ? "weather \(maxWeatherDrops)" : "weather off"
            return "Effects: lights \(maxLocalLights), "
                + "particles \(maxParticles), \(weather)"
        }
    }

    /// Non-finite scales fall back to the tier default
    /// instead of propagating: Android feeds NaN into
    /// roundToInt, which throws — not copied.
    private static func scale(_ raw: Float,
                              fallback: Float) -> Float {
        guard raw.isFinite else { return fallback }
        return min(max(raw, 0), 1)
    }

    private static func rounded(_ value: Float) -> Int {
        // Kotlin roundToInt: ties to even.
        Int(value.rounded(.toNearestOrEven))
    }

    static func clampDrawDistance(_ meters: Float) -> Float {
        guard meters.isFinite else { return 128 }
        return min(max(meters, minDrawDistanceMeters),
                   maxDrawDistanceMeters)
    }

    static func effectiveDrawDistance(
        userMeters: Float, scale rawScale: Float
    ) -> Float {
        let user = clampDrawDistance(userMeters)
        let safe = rawScale.isFinite
            ? min(max(rawScale, 0.1), 1) : 1
        if safe >= 0.999 { return user }
        let floor = min(user, effectiveDrawFloorMeters)
        return max(user * safe, floor)
    }

    /// The unified resolution. Base ceilings are
    /// min(preset, device tier) for EVERY tier —
    /// Android applies the tier ceiling only to
    /// CONSTRAINED, so a STANDARD device on the Ultra
    /// preset silently exceeds its stated hardware
    /// ceiling; that inconsistency is not copied.
    /// Governor scales then apply, and Low Power Mode
    /// or thermal throttling hard-overrides to the
    /// conserve arm immediately (weather and projector
    /// prefetch off, lights quartered, particles
    /// capped) without waiting for the governor.
    static func resolve(
        presetLevel: Int,
        deviceTier: DeviceTier,
        drawDistanceMeters: Float,
        governor: Governor,
        lowPowerMode: Bool = false,
        thermalThrottling: Bool = false,
        lightFarClipMeters: Float =
            defaultLightFarClipMeters,
        baseShelterCheckIntervalNs: Int64 =
            defaultShelterCheckIntervalNs
    ) -> Resolved {
        let preset = presetCeilings(level: presetLevel)
        let tier = deviceTier.ceilings
        let baseLights = min(preset.maxLocalLights,
                             tier.maxLocalLights)
        let baseParticles = min(preset.maxParticles,
                                tier.maxParticles)
        let baseDrops = min(preset.maxWeatherDrops,
                            tier.maxWeatherDrops)

        let hard = lowPowerMode || thermalThrottling
        var lightScale = scale(governor.localLightScale,
                               fallback: 1)
        var dropScale = scale(governor.weatherDropScale,
                              fallback: 1)
        var governorParticles = max(governor.maxParticles, 0)
        var divisor = max(governor.particleStepDivisor, 1)
        var shelterScale = governor.shelterIntervalScale
            .isFinite
            ? max(governor.shelterIntervalScale, 1) : 1
        if hard {
            lightScale = min(lightScale, conserveLightScale)
            dropScale = 0
            governorParticles = min(governorParticles,
                                    conserveMaxParticles)
            divisor = max(divisor,
                          conserveParticleStepDivisor)
            shelterScale = max(shelterScale,
                               conserveShelterScale)
        }

        let lights = baseLights <= 0 ? 0 : min(
            max(rounded(Float(baseLights) * lightScale),
                minLocalLights),
            maxLocalLights)

        let clampedDraw = clampDrawDistance(
            drawDistanceMeters)
        let farClip = lightFarClipMeters.isFinite
            ? max(lightFarClipMeters, 1)
            : defaultLightFarClipMeters
        let lightRange = min(
            effectiveDrawDistance(
                userMeters: clampedDraw,
                scale: governor.drawDistanceScale),
            clampedDraw, farClip)

        let drops = (dropScale <= 0 || baseDrops <= 0)
            ? 0
            : min(max(rounded(Float(baseDrops) * dropScale),
                      1),
                  weatherDropCapacity)
        let allowWeather = !hard && drops > 0

        let baseInterval = baseShelterCheckIntervalNs > 0
            ? baseShelterCheckIntervalNs
            : defaultShelterCheckIntervalNs
        let interval = min(
            Int64(Double(baseInterval)
                  * Double(shelterScale)),
            maxShelterCheckIntervalNs)

        return Resolved(
            maxLocalLights: lights,
            maxLightRangeMeters: lightRange,
            allowProjectorPrefetch:
                !hard && governor.allowProjectorPrefetch,
            maxParticles: max(
                min(baseParticles, governorParticles), 0),
            particleStepDivisor: divisor,
            maxWeatherDrops: drops,
            allowWeather: allowWeather,
            allowWeatherShelterQuery: allowWeather,
            weatherShelterCheckIntervalNs: interval,
            hardThrottled: hard)
    }

    /// Active weather drops against allocated capacity
    /// (Android WeatherRenderer.resolveActiveDropCount):
    /// shrink the draw, never reallocate the buffer.
    static func activeDropCount(maxDrops: Int,
                                capacity: Int
                                    = weatherDropCapacity
    ) -> Int {
        min(max(maxDrops, 0), max(capacity, 0))
    }

    /// Index count for the drop draw (6 per drop),
    /// clamped before multiplying so it cannot overflow.
    static func weatherIndexCount(maxDrops: Int) -> Int {
        activeDropCount(maxDrops: maxDrops) * 6
    }

    /// Multi-window rule: one shared budget per
    /// process, identical however many windows are
    /// open. Window count is sanitized, never used
    /// as a multiplier.
    static func sharedBudget(_ resolved: Resolved,
                             windowCount: Int) -> Resolved {
        _ = max(windowCount, 1)
        return resolved
    }
}

// Golden checks for mirror cycle 598 (Android PR
// #765 unified effects budgets, de425195). Pure data
// + self-check; mirrored by the python replica run
// at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacEffectsBudget598TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias B = MacEffectsBudget598

        // Preset ceilings, Android table (Filament arm).
        check(B.presetCeilings(level: 0).maxLocalLights == 6
              && B.presetCeilings(level: 0).maxParticles == 256
              && B.presetCeilings(level: 0).maxWeatherDrops
                  == 256, "preset-low")
        check(B.presetCeilings(level: 2).maxLocalLights == 16
              && B.presetCeilings(level: 2).maxParticles == 1024
              && B.presetCeilings(level: 2).maxWeatherDrops
                  == 640, "preset-mid")
        check(B.presetCeilings(level: 6).maxLocalLights == 24
              && B.presetCeilings(level: 6).maxParticles == 1536
              && B.presetCeilings(level: 6).maxWeatherDrops
                  == 1024, "preset-ultra")
        check(B.presetCeilings(level: 99)
              == B.presetCeilings(level: 6), "preset-clamp-hi")
        check(B.presetCeilings(level: -3)
              == B.presetCeilings(level: 0), "preset-clamp-lo")

        // Low preset caps from frame one (Android test:
        // 6 lights, 64 m range, 256 particles/drops).
        let low = B.resolve(presetLevel: 0,
                            deviceTier: .highEnd,
                            drawDistanceMeters: 64,
                            governor: .full)
        check(low.maxLocalLights == 6, "low-lights")
        check(low.maxLightRangeMeters == 64, "low-range")
        check(low.maxParticles == 256, "low-particles")
        check(low.maxWeatherDrops == 256
              && low.allowWeather, "low-weather")

        // Constrained tier caps an Ultra preset
        // (Android test values).
        let capped = B.resolve(presetLevel: 6,
                               deviceTier: .constrained,
                               drawDistanceMeters: 512,
                               governor: .full)
        check(capped.maxLocalLights == 6, "capped-lights")
        check(capped.maxParticles == 256, "capped-particles")
        check(capped.maxWeatherDrops == 256, "capped-drops")
        // Tier ceiling applies to standard too (Android
        // defect not copied): Ultra on standard = 16.
        let standard = B.resolve(presetLevel: 6,
                                 deviceTier: .standard,
                                 drawDistanceMeters: 512,
                                 governor: .full)
        check(standard.maxLocalLights == 16
              && standard.maxParticles == 1024
              && standard.maxWeatherDrops == 640,
              "standard-ceiling")

        // High presets on high-end keep full fidelity.
        for level in [4, 5, 6] {
            let r = B.resolve(presetLevel: level,
                              deviceTier: .highEnd,
                              drawDistanceMeters: 256,
                              governor: .full)
            check(r.maxLocalLights == 24
                  && r.maxParticles == 1536
                  && r.maxWeatherDrops == 1024
                  && r.allowProjectorPrefetch
                  && r.allowWeather
                  && r.allowWeatherShelterQuery,
                  "full-fidelity-\(level)")
        }

        // Governor tiers scale monotonically.
        let full = B.resolve(presetLevel: 6,
                             deviceTier: .highEnd,
                             drawDistanceMeters: 512,
                             governor: .full)
        let balanced = B.resolve(presetLevel: 6,
                                 deviceTier: .highEnd,
                                 drawDistanceMeters: 512,
                                 governor: .balanced)
        let conserve = B.resolve(presetLevel: 6,
                                 deviceTier: .highEnd,
                                 drawDistanceMeters: 512,
                                 governor: .conserve)
        check(full.maxLocalLights == 24
              && balanced.maxLocalLights == 12
              && conserve.maxLocalLights == 6,
              "governor-lights")
        check(balanced.maxParticles == 768
              && conserve.maxParticles == 384,
              "governor-particles")
        check(balanced.maxWeatherDrops == 512
              && conserve.maxWeatherDrops == 0
              && !conserve.allowWeather
              && !conserve.allowWeatherShelterQuery
              && !conserve.allowProjectorPrefetch,
              "governor-weather")
        check(full.weatherShelterCheckIntervalNs
                  == 350_000_000
              && balanced.weatherShelterCheckIntervalNs
                  == 700_000_000
              && conserve.weatherShelterCheckIntervalNs
                  == 1_400_000_000, "shelter-interval")
        check(full.maxLightRangeMeters == 256,
              "range-far-clip")
        check(conserve.maxLightRangeMeters
              <= full.maxLightRangeMeters, "range-conserve")
        let near = B.resolve(presetLevel: 6,
                             deviceTier: .highEnd,
                             drawDistanceMeters: 200,
                             governor: .conserve)
        check(near.maxLightRangeMeters == 120,
              "range-conserve-near")

        // Low Power Mode / thermal throttling override
        // immediately (Android battery-saver values:
        // 6 lights, 384 particles, divisor 3, no
        // weather/prefetch/shelter).
        for hard in [B.resolve(presetLevel: 6,
                               deviceTier: .highEnd,
                               drawDistanceMeters: 512,
                               governor: .full,
                               lowPowerMode: true),
                     B.resolve(presetLevel: 6,
                               deviceTier: .highEnd,
                               drawDistanceMeters: 512,
                               governor: .full,
                               thermalThrottling: true)] {
            check(hard.hardThrottled
                  && hard.maxLocalLights == 6
                  && hard.maxParticles == 384
                  && hard.particleStepDivisor == 3
                  && hard.maxWeatherDrops == 0
                  && !hard.allowWeather
                  && !hard.allowWeatherShelterQuery
                  && !hard.allowProjectorPrefetch,
                  "hard-throttle")
        }

        // Ties-to-even rounding (Kotlin roundToInt):
        // 10 lights * 0.25 = 2.5 -> 2, not 3.
        var quarter = B.Governor.full
        quarter.localLightScale = 0.25
        let tied = B.resolve(presetLevel: 1,
                             deviceTier: .highEnd,
                             drawDistanceMeters: 128,
                             governor: quarter)
        check(tied.maxLocalLights == 2, "ties-to-even")

        // Non-finite inputs sanitize, never trap
        // (Android NaN roundToInt defect not copied).
        var nanGov = B.Governor.full
        nanGov.localLightScale = .nan
        nanGov.weatherDropScale = .infinity
        nanGov.shelterIntervalScale = .nan
        nanGov.drawDistanceScale = .nan
        let nan = B.resolve(presetLevel: 2,
                            deviceTier: .standard,
                            drawDistanceMeters: .nan,
                            governor: nanGov,
                            lightFarClipMeters: .nan,
                            baseShelterCheckIntervalNs: -5)
        check(nan.maxLocalLights == 16, "nan-lights")
        check(nan.maxWeatherDrops == 640, "nan-drops")
        check(nan.maxLightRangeMeters == 128, "nan-range")
        check(nan.weatherShelterCheckIntervalNs
              == 350_000_000, "nan-interval")

        // Shelter interval caps at 10 s.
        var huge = B.Governor.full
        huge.shelterIntervalScale = 1e9
        let cappedInterval = B.resolve(
            presetLevel: 2, deviceTier: .standard,
            drawDistanceMeters: 128, governor: huge)
        check(cappedInterval.weatherShelterCheckIntervalNs
              == B.maxShelterCheckIntervalNs,
              "interval-cap")

        // Weather drop clamping (Android renderer
        // contract) + index count.
        check(B.activeDropCount(maxDrops: -10) == 0,
              "drops-neg")
        check(B.activeDropCount(maxDrops: 256) == 256,
              "drops-256")
        check(B.activeDropCount(maxDrops: 4096) == 1024,
              "drops-cap")
        check(B.activeDropCount(maxDrops: 512,
                                capacity: 256) == 256,
              "drops-capacity")
        check(B.weatherIndexCount(maxDrops: 1024) == 6144,
              "drops-index")
        check(B.weatherIndexCount(maxDrops: Int.max)
              == 6144, "drops-index-overflow")

        // Multi-window: shared, never multiplied.
        check(B.sharedBudget(full, windowCount: 3) == full,
              "shared-windows")
        check(B.sharedBudget(full, windowCount: 0) == full,
              "shared-zero-windows")
        check(full.menuLabel.contains("lights 24"),
              "menu-label")
        check(conserve.menuLabel.contains("weather off"),
              "menu-label-off")

        return failed
    }
}

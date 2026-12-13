import Foundation

// Mirror cycle 514 (macOS): Android PR #386 SSAO slice.
// Vectors pin keys/labels/default, the 7-rung preset mapping,
// resolve() parameter tables + battery/thermal guards,
// saved-preset legacy fallback, nearest-preset distance, and
// menu state. UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacSsao514TestVectors {
    static func pinnedVectors514() -> [String: Bool] {
        typealias Q = MacSsaoQuality514
        typealias P = MacSsao514
        var out: [String: Bool] = [:]

        out["keys"] = Q.allCases.map(\.key) == ["off", "low", "medium", "high"]
        out["labels"] = Q.allCases.map(\.label) == ["Off", "Low", "Medium", "High"]
        out["shortLabels"] = Q.allCases.map(\.shortLabel) == ["Off", "Low", "Med", "High"]
        out["defaultMedium"] = Q.default == .medium
        out["byKeyExact"] = Q.byKey("high") == .high && Q.byKey("off") == .off
        out["byKeyCaseInsensitive"] = Q.byKey("HIGH") == .high && Q.byKey("Low") == .low
        out["byKeyNilLegacy"] = Q.byKey(nil) == .medium
        out["byKeyUnknown"] = Q.byKey("ultra") == .medium && Q.byKey("") == .medium
        out["prefsKey"] = P.prefsKey == "ssao_quality"
        out["savedPresetKey"] = P.savedPresetKey == "ssao"

        // 7-rung ladder: off, low, medium, medium, high, high, high.
        out["presetMapping"] = MacGraphicsPreset.allCases.map {
            P.presetQuality(for: $0)
        } == [.off, .low, .medium, .medium, .high, .high, .high]

        let off = P.resolve(requested: .off, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveOff"] = !off.enabled && off.quality == .off
            && off.resolution == 0.5 && off.radius == 0.30
            && off.intensity == 0 && off.bilateralThreshold == 0.05
            && off.filamentQualityLevel == .low
            && off.disabledReason == .requestedOff

        let low = P.resolve(requested: .low, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveLow"] = low.enabled && low.resolution == 0.5
            && low.radius == 0.30 && low.intensity == 0.85
            && low.bilateralThreshold == 0.08
            && low.filamentQualityLevel == .low
            && low.disabledReason == .none

        let med = P.resolve(requested: .medium, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveMedium"] = med.enabled && med.resolution == 0.5
            && med.radius == 0.35 && med.intensity == 1.0
            && med.bilateralThreshold == 0.05
            && med.filamentQualityLevel == .medium

        let high = P.resolve(requested: .high, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveHigh"] = high.enabled && high.resolution == 1.0
            && high.radius == 0.40 && high.intensity == 1.15
            && high.bilateralThreshold == 0.04
            && high.filamentQualityLevel == .high

        // Guards force Off with Android's Off parameters.
        let saver = P.resolve(requested: .high, batterySaverEnabled: true, thermalThrottling: false)
        out["batterySaverForcesOff"] = !saver.enabled && saver.quality == .off
            && saver.intensity == 0 && saver.disabledReason == .batterySaver
            && saver.disabledReason.explanation != nil
        let thermal = P.resolve(requested: .medium, batterySaverEnabled: false, thermalThrottling: true)
        out["thermalForcesOff"] = !thermal.enabled
            && thermal.disabledReason == .thermalThrottling
        let both = P.resolve(requested: .low, batterySaverEnabled: true, thermalThrottling: true)
        out["bothGuards"] = !both.enabled
            && both.disabledReason == .batterySaverAndThermal
        let offGuarded = P.resolve(requested: .off, batterySaverEnabled: true, thermalThrottling: false)
        out["offUnderGuardReason"] = offGuarded.disabledReason == .batterySaver

        out["codecRoundTrip"] = Q.allCases.allSatisfy {
            P.decodeSavedPresetValue(P.encodeSavedPresetValue($0)) == $0
        }
        out["codecLegacyMissing"] = P.decodeSavedPresetValue(nil) == .medium

        out["nearestDistance"] = P.nearestPresetDistance(preset: .off, snapshot: .high) == 1.2
            && P.nearestPresetDistance(preset: .medium, snapshot: .medium) == 0
            && P.nearestPresetDistance(preset: .low, snapshot: .medium) == 0.4

        let menu = P.menuItems(requested: .medium)
        out["menuItems"] = menu.count == 4
            && menu.map(\.title) == ["Off", "Low", "Medium", "High"]
            && menu.filter(\.isChecked).map(\.quality) == [.medium]
            && menu.allSatisfy(\.isEnabled)

        return out
    }
}

import Foundation

// Mirror cycle 515 (macOS): Android PR #386 anti-aliasing slice.
// Vectors pin keys/labels/default, the 7-rung preset mapping
// (FXAA x4 then TAA x3), resolve() guard/fallback tables,
// saved-preset legacy fallback, nearest-preset distance, and
// menu state under Battery Saver. UNVERIFIED-ON-APPLE: no
// Xcode on this VM; vectors pinned, not executed.

enum MacAntiAliasing515TestVectors {
    static func pinnedVectors515() -> [String: Bool] {
        typealias M = MacAntiAliasingMode515
        typealias P = MacAntiAliasing515
        var out: [String: Bool] = [:]

        out["keys"] = M.allCases.map(\.key) == ["none", "fxaa", "taa", "msaa_4x"]
        out["labels"] = M.allCases.map(\.label) == ["Off", "FXAA", "TAA", "MSAA 4x"]
        out["shortLabels"] = M.allCases.map(\.shortLabel) == ["Off", "FXAA", "TAA", "MSAA 4x"]
        out["defaultFxaa"] = M.default == .fxaa
        out["byKeyExact"] = M.byKey("taa") == .taa && M.byKey("msaa_4x") == .msaa4x
        out["byKeyCaseInsensitive"] = M.byKey("FXAA") == .fxaa && M.byKey("None") == .none
        out["byKeyNilLegacy"] = M.byKey(nil) == .fxaa
        out["byKeyUnknown"] = M.byKey("msaa_8x") == .fxaa && M.byKey("") == .fxaa
        out["prefsKey"] = P.prefsKey == "anti_aliasing_mode"
        out["savedPresetKey"] = P.savedPresetKey == "aa"

        // 7-rung ladder: FXAA, FXAA, FXAA, FXAA, TAA, TAA, TAA.
        out["presetMapping"] = MacGraphicsPreset.allCases.map {
            P.presetMode(for: $0)
        } == [.fxaa, .fxaa, .fxaa, .fxaa, .taa, .taa, .taa]

        let off = P.resolve(requested: .none, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveOff"] = !off.fxaaEnabled && !off.taaEnabled
            && off.msaaSampleCount == 1 && !off.msaaEnabled
            && off.taaFeedback == nil && !off.requiresPostProcessing
            && off.filamentAntiAliasing == .none
            && off.effectiveMode == .none
            && off.disabledReason == .requestedOff

        let fxaa = P.resolve(requested: .fxaa, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveFxaa"] = fxaa.fxaaEnabled && !fxaa.taaEnabled
            && fxaa.msaaSampleCount == 1 && !fxaa.requiresPostProcessing
            && fxaa.filamentAntiAliasing == .fxaa
            && fxaa.effectiveMode == .fxaa
            && fxaa.disabledReason == .none

        let taa = P.resolve(requested: .taa, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveTaa"] = !taa.fxaaEnabled && taa.taaEnabled
            && taa.msaaSampleCount == 1 && taa.taaFeedback == 0.04
            && taa.requiresPostProcessing
            && taa.filamentAntiAliasing == .none
            && taa.effectiveMode == .taa

        let msaa = P.resolve(requested: .msaa4x, batterySaverEnabled: false, thermalThrottling: false)
        out["resolveMsaa"] = !msaa.fxaaEnabled && !msaa.taaEnabled
            && msaa.msaaSampleCount == 4 && msaa.msaaEnabled
            && !msaa.requiresPostProcessing
            && msaa.effectiveMode == .msaa4x

        // TAA without an active post pass: reachable MSAA 4x
        // safety net, and requiresPostProcessing still tells
        // the wiring to keep post on (Android taaWithoutPost).
        let taaNoPost = P.resolve(
            requested: .taa, postProcessingActive: false,
            batterySaverEnabled: false, thermalThrottling: false)
        out["taaWithoutPostFallsBackMsaa"] = !taaNoPost.taaEnabled
            && taaNoPost.msaaSampleCount == 4
            && taaNoPost.requiresPostProcessing
            && taaNoPost.effectiveMode == .msaa4x
            && taaNoPost.taaFeedback == nil

        // Guards: TAA off, MSAA back to 1 sample, FXAA stays.
        let saverTaa = P.resolve(requested: .taa, batterySaverEnabled: true, thermalThrottling: false)
        out["batterySaverTaaOff"] = !saverTaa.taaEnabled && !saverTaa.fxaaEnabled
            && saverTaa.msaaSampleCount == 1
            && !saverTaa.requiresPostProcessing
            && saverTaa.effectiveMode == .none
            && saverTaa.disabledReason == .batterySaver
            && saverTaa.disabledReason.explanation != nil
        let saverMsaa = P.resolve(requested: .msaa4x, batterySaverEnabled: true, thermalThrottling: false)
        out["batterySaverMsaaOff"] = saverMsaa.msaaSampleCount == 1
            && !saverMsaa.msaaEnabled
            && saverMsaa.disabledReason == .batterySaver
        let saverFxaa = P.resolve(requested: .fxaa, batterySaverEnabled: true, thermalThrottling: false)
        out["batterySaverFxaaStays"] = saverFxaa.fxaaEnabled
            && saverFxaa.effectiveMode == .fxaa
            && saverFxaa.disabledReason == .none
        let thermalMsaa = P.resolve(requested: .msaa4x, batterySaverEnabled: false, thermalThrottling: true)
        out["thermalMsaaOff"] = thermalMsaa.msaaSampleCount == 1
            && thermalMsaa.disabledReason == .thermalThrottling
        let thermalFxaa = P.resolve(requested: .fxaa, batterySaverEnabled: false, thermalThrottling: true)
        out["thermalFxaaStays"] = thermalFxaa.fxaaEnabled
            && thermalFxaa.disabledReason == .none
        let both = P.resolve(requested: .taa, batterySaverEnabled: true, thermalThrottling: true)
        out["bothGuards"] = !both.taaEnabled && both.msaaSampleCount == 1
            && both.disabledReason == .batterySaverAndThermal
        let offGuarded = P.resolve(requested: .none, batterySaverEnabled: true, thermalThrottling: false)
        out["offUnderGuardReason"] = offGuarded.disabledReason == .requestedOff

        out["codecRoundTrip"] = M.allCases.allSatisfy {
            P.decodeSavedPresetValue(P.encodeSavedPresetValue($0)) == $0
        }
        out["codecLegacyMissing"] = P.decodeSavedPresetValue(nil) == .fxaa

        out["nearestDistance"] = P.nearestPresetDistance(preset: .fxaa, snapshot: .fxaa) == 0
            && P.nearestPresetDistance(preset: .fxaa, snapshot: .taa) == 0.5
            && P.nearestPresetDistance(preset: .none, snapshot: .msaa4x) == 0.5

        let menu = P.menuItems(requested: .taa, batterySaverEnabled: false)
        out["menuItems"] = menu.count == 4
            && menu.map(\.title) == ["Off", "FXAA", "TAA", "MSAA 4x"]
            && menu.filter(\.isChecked).map(\.mode) == [.taa]
            && menu.allSatisfy(\.isEnabled)
        let saverMenu = P.menuItems(requested: .taa, batterySaverEnabled: true)
        out["menuBatterySaverGating"] = saverMenu.filter(\.isChecked).map(\.mode) == [.taa]
            && saverMenu.filter { !$0.isEnabled }.map(\.mode) == [.taa, .msaa4x]
            && saverMenu.filter(\.isEnabled).map(\.mode) == [.none, .fxaa]

        return out
    }
}

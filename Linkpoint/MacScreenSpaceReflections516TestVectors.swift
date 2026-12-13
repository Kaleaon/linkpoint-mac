import Foundation

// Mirror cycle 516 (macOS): Android PR #386 SSR slice.
// Vectors pin default/keys, the 7-rung preset mapping
// (off x4 then on x3), resolve() guard/IBL/backend/post
// tables and parameter constants, the combined
// requires-post OR with cycle 515, saved-preset legacy
// fallback, nearest-preset distance, and toggle state
// (requested stays checked under guards). UNVERIFIED-ON-
// APPLE: no Xcode on this VM; vectors pinned, not executed.

enum MacScreenSpaceReflections516TestVectors {
    static func pinnedVectors516() -> [String: Bool] {
        typealias P = MacScreenSpaceReflections516
        var out: [String: Bool] = [:]

        out["defaultOff"] = P.default == false
        out["prefsKey"] = P.prefsKey == "ssr_enabled"
        out["savedPresetKey"] = P.savedPresetKey == "ssr"
        out["parameterConstants"] = P.thickness == 0.10
            && P.bias == 0.01 && P.maxDistance == 3.0
            && P.stride == 2.0

        // 7-rung ladder: off, off, off, off, on, on, on.
        out["presetMapping"] = MacGraphicsPreset.allCases.map {
            P.presetEnabled(for: $0)
        } == [false, false, false, false, true, true, true]

        let on = P.resolve(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: false, thermalThrottling: false)
        out["resolveOn"] = on.ssrEnabled && on.requiresPostProcessing
            && on.thickness == 0.10 && on.bias == 0.01
            && on.maxDistance == 3.0 && on.stride == 2.0
            && on.disabledReason == .none

        let off = P.resolve(
            requested: false, dynamicSkyIbl: true,
            batterySaverEnabled: false, thermalThrottling: false)
        out["resolveOff"] = !off.ssrEnabled
            && !off.requiresPostProcessing
            && off.thickness == nil && off.bias == nil
            && off.maxDistance == nil && off.stride == nil
            && off.disabledReason == .requestedOff

        // No dynamic-sky IBL: SSR stays off, no post forced.
        let noIbl = P.resolve(
            requested: true, dynamicSkyIbl: false,
            batterySaverEnabled: false, thermalThrottling: false)
        out["needsDynamicSkyIbl"] = !noIbl.ssrEnabled
            && !noIbl.requiresPostProcessing
            && noIbl.disabledReason == .needsDynamicSkyIbl
            && noIbl.disabledReason.explanation != nil

        // Non-Filament backend (Android GLES): stored, never
        // applied, and the reason outranks the other guards.
        let noFilament = P.resolve(
            requested: true, dynamicSkyIbl: false,
            filamentBackendActive: false,
            batterySaverEnabled: true, thermalThrottling: true)
        out["requiresFilamentBackend"] = !noFilament.ssrEnabled
            && !noFilament.requiresPostProcessing
            && noFilament.disabledReason == .requiresFilamentBackend

        // Guards pause SSR with no substitute effect and no
        // post forced (Android throttle semantics).
        let saver = P.resolve(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: true, thermalThrottling: false)
        out["batterySaverPauses"] = !saver.ssrEnabled
            && !saver.requiresPostProcessing
            && saver.thickness == nil
            && saver.disabledReason == .batterySaver
        let thermal = P.resolve(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: false, thermalThrottling: true)
        out["thermalPauses"] = !thermal.ssrEnabled
            && !thermal.requiresPostProcessing
            && thermal.disabledReason == .thermalThrottling
            && thermal.disabledReason.explanation != nil
        let both = P.resolve(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: true, thermalThrottling: true)
        out["bothGuards"] = !both.ssrEnabled
            && both.disabledReason == .batterySaverAndThermal
        // Guard reason outranks needs-IBL (Android summary
        // priority: backend, battery saver, then IBL).
        let saverNoIbl = P.resolve(
            requested: true, dynamicSkyIbl: false,
            batterySaverEnabled: true, thermalThrottling: false)
        out["guardOutranksIbl"] = saverNoIbl.disabledReason == .batterySaver

        // Wanted but post pass inactive: not enabled, yet
        // requiresPostProcessing tells the wiring to keep
        // post on (divergence from Android, which enables
        // SSR regardless of the post flag).
        let noPost = P.resolve(
            requested: true, dynamicSkyIbl: true,
            postProcessingActive: false,
            batterySaverEnabled: false, thermalThrottling: false)
        out["postInactiveNotEnabled"] = !noPost.ssrEnabled
            && noPost.requiresPostProcessing
            && noPost.thickness == nil
            && noPost.disabledReason == .postProcessingInactive

        // Combined requires-post OR with cycle 515's AA half.
        let taa = MacAntiAliasing515.resolve(
            requested: .taa,
            batterySaverEnabled: false, thermalThrottling: false)
        let fxaa = MacAntiAliasing515.resolve(
            requested: .fxaa,
            batterySaverEnabled: false, thermalThrottling: false)
        out["combinedRequiresPost"] =
            P.combinedRequiresPostProcessing(antiAliasing: taa, ssr: off)
            && P.combinedRequiresPostProcessing(antiAliasing: fxaa, ssr: on)
            && P.combinedRequiresPostProcessing(antiAliasing: taa, ssr: on)
            && !P.combinedRequiresPostProcessing(antiAliasing: fxaa, ssr: off)

        out["codecRoundTrip"] =
            P.decodeSavedPresetValue(P.encodeSavedPresetValue(true)) == true
            && P.decodeSavedPresetValue(P.encodeSavedPresetValue(false)) == false
        out["codecLegacyMissing"] = P.decodeSavedPresetValue(nil) == false

        out["nearestDistance"] = P.nearestPresetDistance(preset: true, snapshot: true) == 0
            && P.nearestPresetDistance(preset: false, snapshot: false) == 0
            && P.nearestPresetDistance(preset: true, snapshot: false) == 0.6
            && P.nearestPresetDistance(preset: false, snapshot: true) == 0.6

        // Toggle: requested stays checked and enabled under
        // guards / missing IBL, summary explains the pause.
        let toggleOn = P.toggleState(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: false, thermalThrottling: false)
        out["toggleOn"] = toggleOn.isChecked && toggleOn.isEnabled
            && toggleOn.title == "Screen-Space Reflections (SSR)"
            && toggleOn.summary == P.summaryOn
        let toggleOff = P.toggleState(
            requested: false, dynamicSkyIbl: true,
            batterySaverEnabled: false, thermalThrottling: false)
        out["toggleOff"] = !toggleOff.isChecked && toggleOff.isEnabled
            && toggleOff.summary == P.summaryOff
        let toggleSaver = P.toggleState(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: true, thermalThrottling: false)
        out["toggleBatterySaverChecked"] = toggleSaver.isChecked
            && toggleSaver.isEnabled
            && toggleSaver.summary.contains("Battery Saver")
        let toggleThermal = P.toggleState(
            requested: true, dynamicSkyIbl: true,
            batterySaverEnabled: false, thermalThrottling: true)
        out["toggleThermalChecked"] = toggleThermal.isChecked
            && toggleThermal.isEnabled
            && toggleThermal.summary.contains("thermally")
        let toggleNoIbl = P.toggleState(
            requested: true, dynamicSkyIbl: false,
            batterySaverEnabled: false, thermalThrottling: false)
        out["toggleNoIblChecked"] = toggleNoIbl.isChecked
            && toggleNoIbl.isEnabled
            && toggleNoIbl.summary.contains("Dynamic Sky")
        let toggleNoFilament = P.toggleState(
            requested: true, dynamicSkyIbl: true,
            filamentBackendActive: false,
            batterySaverEnabled: false, thermalThrottling: false)
        out["toggleNoFilamentDisabled"] = toggleNoFilament.isChecked
            && !toggleNoFilament.isEnabled
            && toggleNoFilament.summary.contains("Filament")

        out["phototoolsCopy"] = P.phototoolsTitle
            == "Screen-Space Reflections (SSR)"
            && P.phototoolsSummary.contains("Dynamic Sky IBL")

        return out
    }
}

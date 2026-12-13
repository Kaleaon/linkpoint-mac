import Foundation

// MARK: - Anti-aliasing policy (mirror cycle 515, Android PR #386) — macOS
//
// Android PR #386 "Enable Filament 1.81.1 SSAO, anti-aliasing
// (FXAA/TAA/MSAA), and SSR with quality tiers and UI overrides"
// (merge dbda1e280d9b738d1e0c9e4ce3e8c982eea79fa3, feature head
// 56499656d1e7f413433607f1639a460c62076206, 14 files), read
// exactly via PAT gh.py (GH_LIMIT=1000000, STATUS 200; per-file
// patches). Cycle 514 mirrored the SSAO slice (MacSsao514);
// this cycle mirrors the AA slice. SSR remains remainder.
//
// Prior mac credit, untouched, not duplicated:
// GraphicsQualitySettings.swift (cycle 116: the 7-step
// MacGraphicsPreset ladder, snapshot, saved-preset codec,
// battery saver, ProcessInfo.thermalState throttling),
// MacThermalHeadroom509 (cycle 509 thermal tiers), and
// MacSsao514 (cycle 514). MacRefractionToneMapping mentions
// FXAA only as part of the post chain. No anti-aliasing mode
// type, preset mapping, or Filament AA profile existed —
// that was the gap. Cycle-511 staged work untouched.
//
// macOS translation, not an iOS copy: Swift + SwiftUI (Xcode),
// Filament on Metal. The setting is global and applies to
// every world window's Filament view (multi-window resizable
// desktop; no per-window override invented). Presentation is
// a Settings-window picker plus a View-menu submenu with
// checkmarks, mouse + Full Keyboard Access operable; no touch
// target, safe area, or app-lifecycle parameter. No
// entitlement or file-access change: the value persists in
// the existing preferences domain under Android's key.
// Policy-only: no Filament view wiring is faked (see doc
// catch-up). UNVERIFIED-ON-APPLE (no Xcode on this VM).

/// Anti-aliasing mode mapped to Filament's `View.antiAliasing`,
/// `View.temporalAntiAliasingOptions`, and
/// `View.multiSampleAntiAliasingOptions` (Android
/// `AntiAliasingMode`). Keys, labels, ordinal order, and the
/// FXAA default are Android's verbatim, so a value carried
/// over from Android resolves to the same mode here.
enum MacAntiAliasingMode515: Int, CaseIterable, Equatable {
    case none = 0
    case fxaa = 1
    case taa = 2
    case msaa4x = 3

    var key: String {
        switch self {
        case .none: return "none"
        case .fxaa: return "fxaa"
        case .taa: return "taa"
        case .msaa4x: return "msaa_4x"
        }
    }

    var label: String {
        switch self {
        case .none: return "Off"
        case .fxaa: return "FXAA"
        case .taa: return "TAA"
        case .msaa4x: return "MSAA 4x"
        }
    }

    var shortLabel: String { label }

    static let `default` = MacAntiAliasingMode515.fxaa

    /// Android `byKey`: case-insensitive key match, anything
    /// else (including nil, i.e. a legacy preset written
    /// before PR #386) falls back to the FXAA default — never
    /// to Off, so upgrading does not silently lose AA.
    static func byKey(_ key: String?) -> MacAntiAliasingMode515 {
        guard let key else { return .default }
        return allCases.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }
            ?? .default
    }
}

enum MacAntiAliasing515 {
    /// Android `Prefs.antiAliasingMode` key.
    static let prefsKey = "anti_aliasing_mode"

    /// Key inside a saved graphics preset object (Android
    /// `SavedGraphicsPresetCodec` writes `"aa"` alongside
    /// `"ssao"` / `"ssr"`; the SSR key is remainder).
    static let savedPresetKey = "aa"

    /// AA mode each rung of the existing 7-step
    /// MacGraphicsPreset ladder carries (Android
    /// GraphicsPreset.antiAliasingMode): FXAA on Low, Low-Mid,
    /// Mid, and Mid-High; TAA on High, High-Ultra, and Ultra.
    /// No rung carries Off or MSAA 4x — those are user
    /// overrides only.
    static func presetMode(for preset: MacGraphicsPreset) -> MacAntiAliasingMode515 {
        switch preset {
        case .low, .lowMid, .mid, .midHigh: return .fxaa
        case .high, .highUltra, .ultra: return .taa
        }
    }

    /// Filament `View.AntiAliasing` value the wiring slice
    /// assigns: FXAA only when FXAA is the effective mode,
    /// NONE otherwise (Android `syncQualityPostOptions`).
    enum FilamentAntiAliasing: String, Equatable {
        case none
        case fxaa
    }

    /// Why a requested TAA/MSAA mode resolved down, for the
    /// Settings pane / menu copy. Android collapses battery
    /// saver and thermal throttling into one `throttled` Bool
    /// in resolve, and gates only on battery saver in the
    /// settings UI; macOS keeps the reason so the UI can say
    /// which guard is active (same split as MacSsao514).
    enum DisabledReason: Equatable {
        case none
        case requestedOff
        case batterySaver
        case thermalThrottling
        case batterySaverAndThermal

        var explanation: String? {
            switch self {
            case .none, .requestedOff:
                return nil
            case .batterySaver:
                // Android settings_graphics_aa_summary_battery_saver.
                return "TAA and MSAA paused while Battery Saver is active"
            case .thermalThrottling:
                return "TAA and MSAA are paused while the Mac is thermally throttling."
            case .batterySaverAndThermal:
                return "TAA and MSAA are paused while Battery Saver is on and the Mac is thermally throttling."
            }
        }
    }

    /// Resolved Filament AA values (Android
    /// QualityPostOptionsProfile AA fields).
    struct Profile: Equatable {
        var requested: MacAntiAliasingMode515
        var fxaaEnabled: Bool
        var taaEnabled: Bool
        /// 4 for MSAA 4x (or the TAA-without-post fallback),
        /// 1 otherwise; Filament MSAA is enabled iff > 1.
        var msaaSampleCount: Int
        /// TAA feedback Android sets when TAA is enabled
        /// (0.04); nil when TAA is off, because Android only
        /// writes the field in the enabled branch and the
        /// Filament default is not invented here.
        var taaFeedback: Float?
        /// True when TAA is wanted (requested, not throttled):
        /// the wiring slice must keep post-processing on with
        /// a neutral Linear tonemapper (Android syncGlow
        /// `qualityRequiresPost`), even if glow/grading are
        /// off. Android ORs SSR into this flag; SSR is
        /// remainder, so here it is the AA contribution only.
        var requiresPostProcessing: Bool
        var disabledReason: DisabledReason

        var filamentAntiAliasing: FilamentAntiAliasing {
            fxaaEnabled ? .fxaa : .none
        }

        var msaaEnabled: Bool { msaaSampleCount > 1 }

        /// The mode actually in effect after guards/fallback.
        var effectiveMode: MacAntiAliasingMode515 {
            if taaEnabled { return .taa }
            if msaaEnabled { return .msaa4x }
            if fxaaEnabled { return .fxaa }
            return .none
        }
    }

    /// Android `resolveQualityPostOptions` AA half, verbatim:
    /// battery saver or thermal throttling disables TAA and
    /// MSAA (sample count 1) but FXAA stays on when requested;
    /// a throttled TAA request does not fall back to FXAA.
    /// TAA requires an active post-processing pass:
    /// `requiresPostProcessing` tells the wiring to keep post
    /// on, and if the caller still reports post inactive the
    /// reachable safety net is 4x MSAA (Android's fallback,
    /// pinned by its taaWithoutPost test) rather than TAA
    /// without post — it is input-driven, not a dead branch.
    static func resolve(
        requested: MacAntiAliasingMode515,
        postProcessingActive: Bool = true,
        batterySaverEnabled: Bool,
        thermalThrottling: Bool
    ) -> Profile {
        let throttled = batterySaverEnabled || thermalThrottling
        let wantTaa = !throttled && requested == .taa
        let taaEnabled = wantTaa && postProcessingActive
        let fxaaEnabled = requested == .fxaa
        let msaaSampleCount: Int
        if throttled {
            msaaSampleCount = 1
        } else if requested == .msaa4x {
            msaaSampleCount = 4
        } else if wantTaa && !postProcessingActive {
            msaaSampleCount = 4
        } else {
            msaaSampleCount = 1
        }

        let reason: DisabledReason
        let guardApplies = requested == .taa || requested == .msaa4x
        if guardApplies && batterySaverEnabled && thermalThrottling {
            reason = .batterySaverAndThermal
        } else if guardApplies && batterySaverEnabled {
            reason = .batterySaver
        } else if guardApplies && thermalThrottling {
            reason = .thermalThrottling
        } else if requested == .none {
            reason = .requestedOff
        } else {
            reason = .none
        }

        return Profile(
            requested: requested,
            fxaaEnabled: fxaaEnabled,
            taaEnabled: taaEnabled,
            msaaSampleCount: msaaSampleCount,
            taaFeedback: taaEnabled ? 0.04 : nil,
            requiresPostProcessing: wantTaa,
            disabledReason: reason)
    }

    /// Saved-preset codec half: encode writes the mode key;
    /// decode of a missing/unknown value is the legacy
    /// fallback to FXAA (Android `optString("aa",
    /// DEFAULT.key)` + `byKey`).
    static func encodeSavedPresetValue(_ mode: MacAntiAliasingMode515) -> String {
        mode.key
    }

    static func decodeSavedPresetValue(_ raw: String?) -> MacAntiAliasingMode515 {
        MacAntiAliasingMode515.byKey(raw)
    }

    /// AA contribution to Android `nearestPresetLevel`
    /// distance: flat 0.5 on mismatch (not per ordinal step,
    /// unlike SSAO's 0.4/step), 0 on match. Android
    /// `matchingPreset` likewise requires exact AA equality.
    static func nearestPresetDistance(
        preset: MacAntiAliasingMode515,
        snapshot: MacAntiAliasingMode515
    ) -> Float {
        preset == snapshot ? 0 : 0.5
    }

    // MARK: - macOS presentation descriptors

    /// Settings-window picker + View-menu submenu share one
    /// option list (Android exposes the override in Graphics
    /// settings and in Phototools snapshot overrides; the
    /// Phototools half is remainder).
    static let settingsTitle = "Anti-Aliasing"
    static let menuTitle = "Anti-Aliasing"
    // Android settings_graphics_aa_summary.
    static let settingsHelp =
        "Smooths jagged edges using FXAA, temporal TAA, or 4x MSAA on Filament"

    struct MenuItem: Equatable {
        var mode: MacAntiAliasingMode515
        var title: String
        var isChecked: Bool
        var isEnabled: Bool
    }

    /// View-menu submenu state, coherent with resolve and
    /// with Android's settings chips: under Battery Saver
    /// the TAA and MSAA items are disabled (Off and FXAA stay
    /// selectable, matching fxaaEnabled surviving the guard),
    /// while the requested mode stays checked so the user's
    /// choice is not lost when the guard lifts. Thermal
    /// throttling does not disable menu items (Android gates
    /// the UI on battery saver only); resolve still pauses
    /// TAA/MSAA under thermal, and Settings shows the reason.
    static func menuItems(
        requested: MacAntiAliasingMode515,
        batterySaverEnabled: Bool
    ) -> [MenuItem] {
        MacAntiAliasingMode515.allCases.map { mode in
            MenuItem(
                mode: mode,
                title: mode.label,
                isChecked: mode == requested,
                isEnabled: !(batterySaverEnabled && (mode == .taa || mode == .msaa4x)))
        }
    }
}

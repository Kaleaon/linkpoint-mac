import Foundation

// MARK: - SSAO policy (mirror cycle 514, Android PR #386) — macOS
//
// Android PR #386 "Enable Filament 1.81.1 SSAO, anti-aliasing
// (FXAA/TAA/MSAA), and SSR with quality tiers and UI overrides"
// (merge dbda1e280d9b738d1e0c9e4ce3e8c982eea79fa3, feature head
// 56499656d1e7f413433607f1639a460c62076206, 14 files), read
// exactly via PAT gh.py (GH_LIMIT=1000000, STATUS 200).
//
// This cycle mirrors ONE bounded slice: the SSAO quality
// policy/settings/preset half. The AA half (AntiAliasingMode
// none/fxaa/taa/msaa_4x, TAA-requires-post-processing, MSAA
// fallback) and the SSR half (dynamicSkyIbl gate, thickness
// 0.10 / bias 0.01 / maxDistance 3.0 / stride 2.0) are recorded
// as remainder in docs/MIRROR-CYCLE-514.md, not half-copied.
//
// Prior mac credit, untouched, not duplicated:
// GraphicsQualitySettings.swift (cycle 116: the 7-step
// MacGraphicsPreset ladder, MacGraphicsQualitySnapshot,
// MacSavedGraphicsPresetCodec, battery saver, thermal
// throttling from ProcessInfo.thermalState) and
// MacThermalHeadroom509 (cycle 509 thermal tiers). Amblit /
// material ambientOcclusion is the ORM occlusion channel, a
// different thing from screen-space AO; MacClientAo is the
// Animation Overrider. No SSAO quality type, preset mapping,
// or AmbientOcclusionOptions profile existed — that is the gap.
//
// macOS translation, not an iOS copy: Swift + SwiftUI (Xcode),
// Filament on Metal. The setting is global and applies to every
// world window's Filament view (multi-window resizable desktop;
// a per-window override is not invented here). Presentation is
// a Settings-window picker plus a View-menu submenu with
// checkmarks, mouse + Full Keyboard Access operable; there is
// no touch target, safe area, or app-lifecycle parameter.
// No entitlement or file-access change: the value persists in
// the existing preferences domain under Android's key.
// Policy-only: no Filament view wiring is faked (see doc
// catch-up). UNVERIFIED-ON-APPLE (no Xcode on this VM).

/// SSAO quality tier mapped to Filament's
/// `View.AmbientOcclusionOptions` (Android `SsaoQuality`).
/// Keys, labels, short labels, ordinal order, and the MEDIUM
/// default are Android's verbatim, so a value carried over
/// from Android resolves to the same tier here.
enum MacSsaoQuality514: Int, CaseIterable, Equatable {
    case off = 0
    case low = 1
    case medium = 2
    case high = 3

    var key: String {
        switch self {
        case .off: return "off"
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        }
    }

    var label: String {
        switch self {
        case .off: return "Off"
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    var shortLabel: String {
        switch self {
        case .medium: return "Med"
        default: return label
        }
    }

    static let `default` = MacSsaoQuality514.medium

    /// Android `byKey`: case-insensitive key match, anything
    /// else (including nil, i.e. a legacy preset written
    /// before PR #386) falls back to the MEDIUM default —
    /// never to Off, so upgrading does not silently lose AO.
    static func byKey(_ key: String?) -> MacSsaoQuality514 {
        guard let key else { return .default }
        return allCases.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }
            ?? .default
    }
}

enum MacSsao514 {
    /// Android `Prefs.ssaoQuality` key (`ssao_quality`).
    static let prefsKey = "ssao_quality"

    /// Key inside a saved graphics preset object (Android
    /// `SavedGraphicsPresetCodec` writes `"ssao"` alongside
    /// `"aa"` / `"ssr"`; the AA/SSR keys are remainder).
    static let savedPresetKey = "ssao"

    /// SSAO tier each rung of the existing 7-step
    /// MacGraphicsPreset ladder carries (Android
    /// GraphicsPreset.ssaoQuality): Low off, Low-Mid low,
    /// Mid/Mid-High medium, High/High-Ultra/Ultra high.
    static func presetQuality(for preset: MacGraphicsPreset) -> MacSsaoQuality514 {
        switch preset {
        case .low: return .off
        case .lowMid: return .low
        case .mid, .midHigh: return .medium
        case .high, .highUltra, .ultra: return .high
        }
    }

    /// Filament `View.QualityLevel` for the AO pass. Android
    /// maps OFF to LOW in the renderer (the options object is
    /// disabled anyway); kept verbatim so the wiring slice
    /// does not re-decide it.
    enum FilamentQualityLevel: String, Equatable {
        case low
        case medium
        case high
    }

    /// Why a requested tier resolved to Off, for the Settings
    /// pane / menu disabled-state copy. Android collapses
    /// both guards into one `throttled` Bool; macOS keeps the
    /// reason so the UI can say which guard is active.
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
                return "Ambient occlusion is paused while Battery Saver is on."
            case .thermalThrottling:
                return "Ambient occlusion is paused while the Mac is thermally throttling."
            case .batterySaverAndThermal:
                return "Ambient occlusion is paused while Battery Saver is on and the Mac is thermally throttling."
            }
        }
    }

    /// Resolved Filament AmbientOcclusionOptions values
    /// (Android QualityPostOptionsProfile SSAO fields).
    struct Profile: Equatable {
        var quality: MacSsaoQuality514
        var enabled: Bool
        /// AO buffer resolution scale: 0.5 except High 1.0.
        /// On a Retina drawable this is relative to the
        /// drawable size, as in Filament; the values are
        /// Android's and are not re-tuned for Retina here.
        var resolution: Float
        var radius: Float
        var intensity: Float
        var bilateralThreshold: Float
        var filamentQualityLevel: FilamentQualityLevel
        var disabledReason: DisabledReason
    }

    /// Android `resolveQualityPostOptions` SSAO half:
    /// Battery Saver or thermal throttling forces Off;
    /// otherwise the requested tier's parameters apply
    /// verbatim (resolution / radius / intensity /
    /// bilateralThreshold tables from the PR diff).
    static func resolve(
        requested: MacSsaoQuality514,
        batterySaverEnabled: Bool,
        thermalThrottling: Bool
    ) -> Profile {
        let throttled = batterySaverEnabled || thermalThrottling
        let effective: MacSsaoQuality514 = throttled ? .off : requested

        let resolution: Float = effective == .high ? 1.0 : 0.5
        let radius: Float
        switch effective {
        case .off, .low: radius = 0.30
        case .medium: radius = 0.35
        case .high: radius = 0.40
        }
        let intensity: Float
        switch effective {
        case .off: intensity = 0
        case .low: intensity = 0.85
        case .medium: intensity = 1.0
        case .high: intensity = 1.15
        }
        let bilateralThreshold: Float
        switch effective {
        case .off, .medium: bilateralThreshold = 0.05
        case .low: bilateralThreshold = 0.08
        case .high: bilateralThreshold = 0.04
        }
        let level: FilamentQualityLevel
        switch effective {
        case .off, .low: level = .low
        case .medium: level = .medium
        case .high: level = .high
        }
        let reason: DisabledReason
        if batterySaverEnabled && thermalThrottling {
            reason = .batterySaverAndThermal
        } else if batterySaverEnabled {
            reason = .batterySaver
        } else if thermalThrottling {
            reason = .thermalThrottling
        } else if requested == .off {
            reason = .requestedOff
        } else {
            reason = .none
        }
        return Profile(
            quality: effective,
            enabled: effective != .off,
            resolution: resolution,
            radius: radius,
            intensity: intensity,
            bilateralThreshold: bilateralThreshold,
            filamentQualityLevel: level,
            disabledReason: reason)
    }

    /// Saved-preset codec half: encode writes the tier key;
    /// decode of a missing/unknown value is the legacy
    /// fallback to MEDIUM (Android `optString("ssao",
    /// DEFAULT.key)` + `byKey`).
    static func encodeSavedPresetValue(_ quality: MacSsaoQuality514) -> String {
        quality.key
    }

    static func decodeSavedPresetValue(_ raw: String?) -> MacSsaoQuality514 {
        MacSsaoQuality514.byKey(raw)
    }

    /// SSAO contribution to Android `nearestPresetLevel`
    /// distance: 0.4 per ordinal step between tiers.
    static func nearestPresetDistance(
        preset: MacSsaoQuality514,
        snapshot: MacSsaoQuality514
    ) -> Float {
        Float(abs(preset.rawValue - snapshot.rawValue)) * 0.4
    }

    // MARK: - macOS presentation descriptors

    /// Settings-window picker + View-menu submenu share one
    /// option list (Android exposes the override in Graphics
    /// settings "Lighting & Shadows" and in Phototools
    /// snapshot overrides; the Phototools half is remainder).
    static let settingsTitle = "Ambient Occlusion (SSAO)"
    static let menuTitle = "Ambient Occlusion"
    static let settingsHelp =
        "Screen-space ambient occlusion darkens creases and contact areas. "
        + "Higher tiers cost GPU time in every world window."

    struct MenuItem: Equatable {
        var quality: MacSsaoQuality514
        var title: String
        var isChecked: Bool
        var isEnabled: Bool
    }

    /// View-menu submenu state: the requested tier is checked
    /// even while a power/thermal guard pauses the effect
    /// (the guard is transient; unchecking would lose the
    /// user's choice), and items stay enabled so the choice
    /// can be changed during the pause. The explanation
    /// string from `resolve` is shown in Settings instead.
    static func menuItems(requested: MacSsaoQuality514) -> [MenuItem] {
        MacSsaoQuality514.allCases.map { quality in
            MenuItem(
                quality: quality,
                title: quality.label,
                isChecked: quality == requested,
                isEnabled: true)
        }
    }
}

import Foundation

// MARK: - Screen-space reflections policy (mirror cycle 516, Android PR #386) — macOS
//
// Android PR #386 "Enable Filament 1.81.1 SSAO, anti-aliasing
// (FXAA/TAA/MSAA), and SSR with quality tiers and UI overrides"
// (merge dbda1e280d9b738d1e0c9e4ce3e8c982eea79fa3, feature head
// 56499656d1e7f413433607f1639a460c62076206, base
// 1b188f0068d1c536332b76c0c0b6f2d30a7efe79, 14 files
// +802/-11), read exactly via PAT gh.py (GH_LIMIT=1000000,
// STATUS 200; PR body + per-file patches). Cycle 514 mirrored
// the SSAO slice (MacSsao514) and cycle 515 the AA slice
// (MacAntiAliasing515, 052daa85 + record 9cf72043, credited
// here, not duplicated); this cycle mirrors the remaining SSR
// slice, closing PR #386's policy surface on macOS.
//
// Android SSR semantics (from the diff): a Bool toggle,
// default false everywhere (`Prefs.ssr_enabled`,
// GraphicsQualitySnapshot.ssrEnabled, renderer field); preset
// ladder carries it off on Low/Low-Mid/Mid/Mid-High and on on
// High/High-Ultra/Ultra; saved-preset codec key "ssr", legacy
// missing -> false; matchingPreset requires exact equality;
// nearestPresetLevel adds a flat 0.6 on mismatch.
// resolveQualityPostOptions: effective SSR =
// !throttled && requested && dynamicSkyIbl, where throttled =
// batterySaver || thermalThrottling — no fallback effect is
// substituted when a guard pauses SSR (unlike throttled TAA,
// which also gets no FXAA fallback; cycle 515). Parameters
// are the conservative constants thickness 0.10, bias 0.01,
// maxDistance 3.0, stride 2.0, written to Filament's
// ScreenSpaceReflectionsOptions only in the enabled branch.
// requiresPostProcessing = wantTaa || effectiveSsr, and
// syncGlow keeps view.isPostProcessingEnabled with a neutral
// Linear tonemapper while it is true. UI: Graphics settings
// (Lighting & Shadows) switch + Phototools snapshot override,
// gated on the Filament backend (Android !isGlesActive; the
// GLES renderer stores ssrEnabled but never applies it),
// dynamicSkyIbl, and Battery Saver.
//
// Prior mac credit, untouched: GraphicsQualitySettings.swift
// (cycle 116 ladder/snapshot/codec/battery/thermal),
// MacThermalHeadroom509, MacSsao514, MacAntiAliasing515. No
// SSR type, preset mapping, or Filament SSR profile existed
// on the mac remote — that was the gap. Cycle-511 staged work
// untouched; this lands atop remote head 9cf72043.
//
// macOS translation, not an iOS copy: Swift + SwiftUI
// (Xcode), Filament on Metal over linkpoint-base
// macosArm64/macosX64. The setting is global and applies to
// every world window's Filament view (multi-window resizable
// desktop; no per-window override invented). Presentation is
// a Settings-window toggle plus a View-menu item with a
// checkmark, mouse + Full Keyboard Access operable; no touch
// target, safe-area, or app-lifecycle parameter. No
// entitlement, sandbox, or file-access change: the value
// persists in the existing preferences domain under Android's
// key. Policy-only: no Filament view wiring is faked (see doc
// catch-up). UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacScreenSpaceReflections516 {
    /// Android `Prefs.ssrEnabled` key; default false.
    static let prefsKey = "ssr_enabled"
    static let `default` = false

    /// Key inside a saved graphics preset object (Android
    /// `SavedGraphicsPresetCodec` writes `"ssr"` alongside
    /// `"aa"` / `"ssao"`).
    static let savedPresetKey = "ssr"

    /// SSR value each rung of the existing 7-step
    /// MacGraphicsPreset ladder carries (Android
    /// GraphicsPreset.ssrEnabled): off Low through Mid-High,
    /// on High, High-Ultra, and Ultra.
    static func presetEnabled(for preset: MacGraphicsPreset) -> Bool {
        switch preset {
        case .low, .lowMid, .mid, .midHigh: return false
        case .high, .highUltra, .ultra: return true
        }
    }

    /// Android's conservative SSR constants, applied by the
    /// wiring slice only when SSR is enabled (Android writes
    /// the fields only in the enabled branch).
    static let thickness: Float = 0.10
    static let bias: Float = 0.01
    static let maxDistance: Float = 3.0
    static let stride: Float = 2.0

    /// Why a requested SSR resolved off, for the Settings
    /// pane / menu copy. Android collapses battery saver and
    /// thermal throttling into one `throttled` Bool in
    /// resolve, gates its settings UI on battery saver only
    /// (thermal throttling is invisible there — the switch
    /// still reads "Active" while resolve has SSR off), and
    /// masks the requested state into `checked`. macOS keeps
    /// the reason, thermal included, and keeps the requested
    /// state checked (same split as MacSsao514 /
    /// MacAntiAliasing515).
    enum DisabledReason: Equatable {
        case none
        case requestedOff
        case requiresFilamentBackend
        case batterySaver
        case thermalThrottling
        case batterySaverAndThermal
        case needsDynamicSkyIbl
        case postProcessingInactive

        var explanation: String? {
            switch self {
            case .none, .requestedOff:
                return nil
            case .requiresFilamentBackend:
                // Android settings_graphics_ssr_summary_gles.
                return "Screen-space reflections require the Filament PBR engine"
            case .batterySaver:
                // Android settings_graphics_ssr_summary_battery_saver.
                return "Paused while Battery Saver is active to protect frame pacing"
            case .thermalThrottling:
                return "Paused while the Mac is thermally throttling to protect frame pacing."
            case .batterySaverAndThermal:
                return "Paused while Battery Saver is on and the Mac is thermally throttling."
            case .needsDynamicSkyIbl:
                // Android settings_graphics_ssr_summary_needs_ibl.
                return "Enable Atmospheric / Dynamic Sky Lighting above to activate SSR"
            case .postProcessingInactive:
                return "Waiting for the post-processing pass SSR requires."
            }
        }
    }

    /// Resolved Filament SSR values (Android
    /// QualityPostOptionsProfile SSR fields).
    struct Profile: Equatable {
        var requested: Bool
        var ssrEnabled: Bool
        /// Parameter fields are nil when SSR is off, because
        /// Android only writes them in the enabled branch and
        /// the Filament defaults are not invented here (same
        /// pattern as cycle 515's taaFeedback).
        var thickness: Float?
        var bias: Float?
        var maxDistance: Float?
        var stride: Float?
        /// True when SSR is wanted (requested, Filament
        /// backend, dynamic-sky IBL on, not throttled): the
        /// wiring slice must keep post-processing on with a
        /// neutral Linear tonemapper (Android syncGlow
        /// `qualityRequiresPost`), even if glow/grading are
        /// off. Android ORs wantTaa into this flag; see
        /// `combinedRequiresPostProcessing`.
        var requiresPostProcessing: Bool
        var disabledReason: DisabledReason
    }

    /// Android `resolveQualityPostOptions` SSR half:
    /// battery saver or thermal throttling pauses SSR with
    /// no substitute effect, SSR needs dynamic-sky IBL (so
    /// reflection rays have an IBL fallback), and a
    /// non-Filament backend never applies it (Android GLES
    /// stores the toggle as a silent no-op; macOS has no
    /// GLES renderer, so the gate is the Filament-Metal
    /// backend being active).
    ///
    /// One deliberate divergence from Android: Android's
    /// effective SSR ignores `postProcessingActive` (only
    /// TAA is gated on it), relying on syncGlow running
    /// first to turn post on; a caller resolving SSR alone
    /// could enable it without a post pass. Here
    /// `ssrEnabled` additionally requires the post pass,
    /// while `requiresPostProcessing` still tells the
    /// wiring to keep post on — the same shape cycle 515
    /// pinned for TAA, minus any fallback.
    static func resolve(
        requested: Bool,
        dynamicSkyIbl: Bool,
        filamentBackendActive: Bool = true,
        postProcessingActive: Bool = true,
        batterySaverEnabled: Bool,
        thermalThrottling: Bool
    ) -> Profile {
        let throttled = batterySaverEnabled || thermalThrottling
        let wanted = requested && filamentBackendActive
            && dynamicSkyIbl && !throttled
        let enabled = wanted && postProcessingActive

        let reason: DisabledReason
        if !requested {
            reason = .requestedOff
        } else if !filamentBackendActive {
            reason = .requiresFilamentBackend
        } else if batterySaverEnabled && thermalThrottling {
            reason = .batterySaverAndThermal
        } else if batterySaverEnabled {
            reason = .batterySaver
        } else if thermalThrottling {
            reason = .thermalThrottling
        } else if !dynamicSkyIbl {
            reason = .needsDynamicSkyIbl
        } else if !postProcessingActive {
            reason = .postProcessingInactive
        } else {
            reason = .none
        }

        return Profile(
            requested: requested,
            ssrEnabled: enabled,
            thickness: enabled ? thickness : nil,
            bias: enabled ? bias : nil,
            maxDistance: enabled ? maxDistance : nil,
            stride: enabled ? stride : nil,
            requiresPostProcessing: wanted,
            disabledReason: reason)
    }

    /// Android `qualityRequiresPost` in full:
    /// `wantTaa || effectiveSsr`. Cycle 515 landed the AA
    /// contribution, this cycle the SSR contribution; the
    /// wiring slice ORs them exactly here so glow/grading
    /// being off never drops the post pass under TAA or SSR.
    static func combinedRequiresPostProcessing(
        antiAliasing: MacAntiAliasing515.Profile,
        ssr: Profile
    ) -> Bool {
        antiAliasing.requiresPostProcessing || ssr.requiresPostProcessing
    }

    /// Saved-preset codec half: encode writes the Bool;
    /// decode of a missing value is the legacy fallback to
    /// false (Android `optBoolean("ssr", false)`), so a
    /// preset written before PR #386 does not gain SSR.
    static func encodeSavedPresetValue(_ enabled: Bool) -> Bool {
        enabled
    }

    static func decodeSavedPresetValue(_ raw: Bool?) -> Bool {
        raw ?? false
    }

    /// SSR contribution to Android `nearestPresetLevel`
    /// distance: flat 0.6 on mismatch, 0 on match (AA is
    /// 0.5, SSAO 0.4 per ordinal step). Android
    /// `matchingPreset` likewise requires exact SSR equality.
    static func nearestPresetDistance(
        preset: Bool,
        snapshot: Bool
    ) -> Float {
        preset == snapshot ? 0 : 0.6
    }

    // MARK: - macOS presentation descriptors

    /// Settings-window toggle + View-menu item share one
    /// descriptor (Android exposes the override in Graphics
    /// settings and in Phototools snapshot overrides; the
    /// Phototools surface is wiring remainder, its copy is
    /// pinned below).
    static let settingsTitle = "Screen-Space Reflections (SSR)"
    static let menuTitle = "Screen-Space Reflections (SSR)"
    // Android settings_graphics_ssr_summary_on / _off; the
    // off copy drops Android's "on mobile GPUs" (macOS).
    static let summaryOn =
        "Active — reflects nearby surfaces over glossy PBR floors and water"
    static let summaryOff =
        "Off — uses sky IBL reflections only (faster)"
    // Android world_phototools_quality_ssr_title / _summary.
    static let phototoolsTitle = "Screen-Space Reflections (SSR)"
    static let phototoolsSummary =
        "Boosts reflections for snapshots (requires Dynamic Sky IBL)"

    struct ToggleState: Equatable {
        var title: String
        /// The requested state, unmasked: Android's
        /// `checked = filament && skyIbl && !batterySaver
        /// && ssrEnabled` hides the user's choice whenever a
        /// guard is active, so the switch reads Off and
        /// cannot be pre-armed; macOS keeps it checked and
        /// explains the pause via `summary`.
        var isChecked: Bool
        /// Only a non-Filament backend disables the toggle
        /// (SSR can never apply there). Battery saver,
        /// thermal throttling, and dynamic-sky IBL being off
        /// pause the effect without disabling the control, so
        /// the choice survives the guard lifting — Android
        /// disables on all three (and never shows thermal).
        var isEnabled: Bool
        var summary: String
    }

    static func toggleState(
        requested: Bool,
        dynamicSkyIbl: Bool,
        filamentBackendActive: Bool = true,
        batterySaverEnabled: Bool,
        thermalThrottling: Bool
    ) -> ToggleState {
        let profile = resolve(
            requested: requested,
            dynamicSkyIbl: dynamicSkyIbl,
            filamentBackendActive: filamentBackendActive,
            batterySaverEnabled: batterySaverEnabled,
            thermalThrottling: thermalThrottling)
        let summary: String
        if let explanation = profile.disabledReason.explanation {
            summary = explanation
        } else if profile.ssrEnabled {
            summary = summaryOn
        } else {
            summary = summaryOff
        }
        return ToggleState(
            title: settingsTitle,
            isChecked: requested,
            isEnabled: filamentBackendActive,
            summary: summary)
    }
}

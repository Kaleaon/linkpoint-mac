import Foundation
import SwiftUI
import AppKit
import Observation

// MARK: - Accessibility settings (U-74, design §14) — macOS shell side
//
// The design entry (NEW-VERSION-DESIGN.md §14, U-74, ABSENT): "full
// input remapping (keyboard + controller, hold↔toggle), UI text
// scaling, colourblind presets (protan/deutan/tritan) that recolour
// cues rather than filtering the screen, high-contrast outlines,
// live voice captions, reduced motion. Shell. Medium." U-60's text
// client is the screen-reader half; this is the in-client half.
//
// Sources (all read live this session, read-only): the U-74 survey
// (Apple session 347, `session347-u74-survey.md` — F347.1–F347.11,
// T1–T7, O347.1–O347.7); the Windows WinUI 3 shell spec
// (`u74-accessibility-spec.md`, §§0–15 — the M2 row shape this file
// translates); the U-74 base-claim pre-stage (the five-field core
// format this file recommends, §6.1 — the claim governs when it
// lands; this file writes the format text so the C-ABI
// getter/setter round-trips through it later); the C-ABI pre-stage
// (`lp_accessibility_get_settings` / `lp_accessibility_set_settings`,
// PROPOSED-ONLY, +2 freeze — recorded in `docs/ACCESSIBILITY-MACOS.md`,
// never asserted in code).
//
// This file owns only the macOS half: the settings model (a Swift
// mirror of the recommended five-field format), the per-account
// file (the D56.5 pattern — the core owns the format, the shell
// owns the file), the colourblind cue-swap resolver at the
// token-role adapter level, and the text-scale factor. It does NOT
// touch the framework, does NOT claim a WORK-QUEUE item, and does
// NOT land a base half. The session push (`lp_accessibility_set_settings`)
// and the Director smoothing gate land with the base half / the
// U-66 follow-up; the `onChange` seam in the Settings pane is
// where they will hook in.
//
// macOS decisions (D-A11Y-* — full list in `docs/ACCESSIBILITY-MACOS.md`):
// - D-A11Y-1: text scale `system` = 1.0 on macOS. There is no
//   Dynamic Type on macOS (survey F347.4 / O347.2) — the shell
//   multiplier IS the mechanism here. Large 1.25, Extra Large
//   1.50 (spec §2.1 shell values).
// - D-A11Y-2: ONE Okabe-Ito cue mapping for all three presets
//   (spec D-U74-3 carried) — the preset records the user's type;
//   per-type tuning is a follow-up (O-U74-4).
// - D-A11Y-3: the cue-swap happens at the `MacResolvedTheme`
//   adapter level (spec D-U74-4 carried). The resolver in this
//   file is defined and verified; NO M2 host on macOS renders a
//   cue yet (there is no chat view — `TextModeView` rows carry no
//   name colours, and the M2 radar is a text list, K-U74-6) — the
//   preset applies per cue as its host lands (spec §3 rule).
// - D-A11Y-6: the fresh-install reduce-motion initial value comes
//   from `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`
//   (the AppKit analogue of spec D-U74-10's Windows
//   animation-effects read; first-Xcode-build pin T-A11Y-1).
// - D-A11Y-12: keyboard action labels are the exact
//   `GameControlAction` strings from base `GameControl.kt` (read
//   at the local base-seed HEAD). The Windows spec §4.5 example
//   label "Walk forward" is NOT one of them — macOS uses
//   "Advance forward" / "Advance back". Run/sprint has no
//   `GameControlAction` label (running is the `isRunning` flag in
//   `translateKeyboard`) — there is no run row (O-A11Y-8).

/// UI text scaling — the shell multiplier (survey O347.2: macOS
/// has no Dynamic Type, so the shell carries the scale).
enum MacAccessibilityTextScale: String, Codable, CaseIterable, Equatable {
    case system
    case large
    case extraLarge = "extra_large"

    /// The multiplier applied to shell text sizes (spec §2.1
    /// shell values: 1.25 / 1.50; `system` is 1.0 on macOS —
    /// there is no system text-size setting for apps to follow).
    var factor: CGFloat {
        switch self {
        case .system: return 1.0
        case .large: return 1.25
        case .extraLarge: return 1.50
        }
    }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }
}

/// Colourblind preset — the survey's enum (F347.5), stored as the
/// `colourblind` key. One Okabe-Ito mapping for all three presets
/// in v1 (D-A11Y-2).
enum MacColourblindPreset: String, Codable, CaseIterable, Equatable {
    case off
    case protan
    case deutan
    case tritan

    var displayName: String {
        switch self {
        case .off: return "Off"
        case .protan: return "Protanopia"
        case .deutan: return "Deuteranopia"
        case .tritan: return "Tritanopia"
        }
    }
}

/// The accessibility settings as the macOS shell holds them — a
/// Swift mirror of the recommended five-field format (spec §6.1,
/// base-claim pre-stage §6.1 — the claim governs when it lands).
/// The remap table is NOT a field here (K-U74-1): it lives in the
/// shell-owned controller mappings file (`AccessibilityRemap.swift`).
struct MacAccessibilitySettings: Codable, Equatable {
    /// Colourblind preset (default `off`).
    var colourblind: MacColourblindPreset = .off
    /// High contrast (default `false`). DISABLED in M2 — no
    /// Ktheme variant minted (spec §2.3). The value is stored
    /// and never applied while disabled; the pane shows the
    /// toggle disabled with the honest line.
    var highContrast: Bool = false
    /// Text scale (default `system`).
    var textScale: MacAccessibilityTextScale = .system
    /// Reduce motion (default `false`; fresh-install initial
    /// value comes from the system setting — D-A11Y-6).
    var reduceMotion: Bool = false
    /// Captions mode — `unavailable` in v1, always. The field
    /// exists so a future captions claim has somewhere to put
    /// the mode; the shell never writes another value in v1
    /// (spec §6.1).
    var captionsMode: String = "unavailable"

    static let viewerDefaults = MacAccessibilitySettings()

    /// The multiplier for the current text scale (D-A11Y-1).
    var textScaleFactor: CGFloat { textScale.factor }

    /// A base point size scaled by the current text scale
    /// (spec §2.1, computed live in spec §10 T2/T3: 16 pt →
    /// 20.0 Large, 24.0 Extra Large; chat 14 pt → 17.5 / 21.0;
    /// caption 12 pt → 15.0 / 18.0).
    func scaledFontSize(_ base: CGFloat) -> CGFloat { base * textScaleFactor }

    /// The recommended file format, line for line (spec §6.1):
    /// the version header, then one `key=value` line per field,
    /// in the spec's order. The closing `"""` on its own line
    /// leaves the trailing newline the core's `appendLine`
    /// writes — the two serializations are byte-identical for
    /// the same value, so the C-ABI getter/setter round-trips
    /// through this text when the base half lands.
    func serialize() -> String {
        """
        # linkpoint-accessibility-settings v1
        colourblind=\(colourblind.rawValue)
        high_contrast=\(highContrast)
        text_scale=\(textScale.rawValue)
        reduce_motion=\(reduceMotion)
        captions_mode=\(captionsMode)
        """
    }

    /// Parses the format with the core's tolerant rules
    /// (TextModeSettings pattern): blank lines, `#` comments
    /// and unknown keys are ignored; a missing or unparseable
    /// value fails safe to its default — `colourblind` fails
    /// safe to `off`, `text_scale` to `system`, the booleans to
    /// `false`, `captions_mode` to `unavailable`. A bad file can
    /// never silently blind the client or silently enable a
    /// preset (spec §6.1). There is no `largeType` migration on
    /// macOS: no `largeType` key exists anywhere in mac-seed.
    static func parse(_ text: String) -> MacAccessibilitySettings {
        var colourblind = viewerDefaults.colourblind
        var highContrast = viewerDefaults.highContrast
        var textScale = viewerDefaults.textScale
        var reduceMotion = viewerDefaults.reduceMotion
        var captionsMode = viewerDefaults.captionsMode
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "colourblind":
                colourblind = MacColourblindPreset(rawValue: value.lowercased()) ?? .off
            case "high_contrast":
                highContrast = value.lowercased() == "true" || value == "1"
            case "text_scale":
                textScale = MacAccessibilityTextScale(rawValue: value.lowercased()) ?? .system
            case "reduce_motion":
                reduceMotion = value.lowercased() == "true" || value == "1"
            case "captions_mode":
                // v1 knows one mode only: any value fails safe to
                // `unavailable` (never let a hand-edited file claim
                // captions exist).
                captionsMode = "unavailable"
            default:
                continue
            }
        }
        return MacAccessibilitySettings(
            colourblind: colourblind,
            highContrast: highContrast,
            textScale: textScale,
            reduceMotion: reduceMotion,
            captionsMode: captionsMode
        )
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the accessibility settings file for one account: loads
/// the stored settings (or the viewer defaults when nothing is
/// stored), persists every change in the recommended v1 format.
/// File-based, not UserDefaults — the TextMode/Director precedent:
/// the file is one the user can read, copy, or hand-edit, and the
/// C-ABI getter/setter will serialise this exact text when the
/// base half lands.
///
/// Home: `~/Library/Application Support/Linkpoint/Accessibility/<account>/accessibility-settings.txt`
/// (the sandboxed container's Application Support — allowed
/// without an entitlement, the diagnostics precedent).
@MainActor
@Observable
final class MacAccessibilitySettingsStore {
    private(set) var settings: MacAccessibilitySettings

    /// The account these settings belong to (full name) — the
    /// directory name, so two accounts on one Mac keep separate
    /// accessibility settings.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("accessibility-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacAccessibilitySettings.parse(text)
        } else {
            self.settings = Self.freshDefaults()
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the defaults
    /// when it has none. A nil account clears back to the
    /// defaults — another account's settings must never leak
    /// into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("accessibility-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacAccessibilitySettings.parse(text)
        } else {
            settings = Self.freshDefaults()
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session adapter picks the
    /// new value up on the next apply (or the caller applies it
    /// right away — see `AccessibilitySettingsView`). With no
    /// account (signed out) the value still updates in memory
    /// but is not written anywhere — there is no account to file
    /// it under. No file is created while the values are the
    /// defaults on a fresh install (D-U67-6 precedent — a
    /// disabled control must not write state that pretends to
    /// be live); the first live change creates it.
    func update(_ newValue: MacAccessibilitySettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    /// Fresh-install defaults: the viewer defaults, except
    /// reduce motion, which initialises from the macOS system
    /// setting (D-A11Y-6 — the AppKit analogue of spec D-U74-10).
    /// The system setting is never re-read over a stored value.
    static func freshDefaults() -> MacAccessibilitySettings {
        var defaults = MacAccessibilitySettings.viewerDefaults
        defaults.reduceMotion = Self.systemReduceMotion
        return defaults
    }

    /// The macOS reduce-motion system setting
    /// (`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`).
    /// TODO(first-Xcode-build) T-A11Y-1: confirm on a real Mac
    /// that this reads the System Settings → Accessibility →
    /// Display → Reduce motion value (the API is AppKit; the
    /// behaviour is unproven in this shell until the first build).
    static var systemReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Accessibility")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Same sanitiser as the text-mode / macro / Director /
    /// camera stores — the stores must agree, so an account maps
    /// to the same directory name in each.
    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    private func save() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("accessibility", "could not save accessibility settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - Colourblind cue-swap (Okabe-Ito, spec §3 / D-U74-3 / D-U74-4)
//
// The preset recolours CUES, never the screen (design entry,
// survey F347.5): the Okabe-Ito palette is designed
// colour-blind-safe — its eight colours stay mutually
// distinguishable under protanopia, deuteranopia AND tritanopia
// by construction — so v1 ships ONE mapping applied by all three
// presets. The swap happens at the token-role adapter level:
// cue roles resolve against the `MacResolvedTheme` slots, and the
// preset replaces the role's colour with the Okabe-Ito value;
// turning the preset off restores the roles exactly (the stored
// colours are never rewritten — F347.5: the palette is applied
// while painting, never to the stored colour). iOS/macOS system
// Colour Filters are NOT the landing (survey F347.5) — they filter
// the whole screen including the 3D world, which the design entry
// forbids.
//
// The palette (Okabe-Ito, published — Wong 2011): black #000000,
// orange #E69F00, sky blue #56B4E9, bluish green #009E73, yellow
// #F0E442, blue #0072B2, vermillion #D55E00, reddish purple
// #CC79A7. Only the five colours the cue table assigns are
// exposed here; the other three (black, yellow, reddish purple)
// are the palette's, not this cycle's — a later cue may claim
// them, never by inventing a new hex.

/// A cue the colourblind preset recolours, with its host, its
/// milestone, and the redundancy that carries its meaning when
/// colour is removed (spec §3 — colour is never the only cue).
enum MacAccessibilityCue: String, CaseIterable {
    case chatOtherAvatar
    case chatSelf
    case chatObject
    case chatSystem
    case radarFriend
    case radarStranger
    case speakingIndicator
    case voiceLevelMeter
    case nameTag
    case cameraPresetActive
    case minimapMarker

    /// Where the cue lives (spec §3 host column).
    var host: String {
        switch self {
        case .chatOtherAvatar, .chatSelf, .chatObject, .chatSystem: return "Chat"
        case .radarFriend, .radarStranger: return "Radar / 3D view"
        case .speakingIndicator, .voiceLevelMeter: return "Voice participants list"
        case .nameTag: return "3D nameplates"
        case .cameraPresetActive: return "Camera presets UI"
        case .minimapMarker: return "Minimap (U-79)"
        }
    }

    /// The milestone at which the cue's host exists (spec §3 /
    /// §9). M2 cues have a host today; M3/M4 cues apply when
    /// their host lands — no second toggle, no per-cue setting.
    /// On macOS the M2 chat host does NOT exist yet (no chat
    /// view — D-A11Y-3), so the M2 rows below are the defined
    /// mapping, applied when the chat surface lands.
    var milestone: String {
        switch self {
        case .chatOtherAvatar, .chatSelf, .chatObject, .chatSystem: return "M2"
        case .radarFriend, .radarStranger, .nameTag, .cameraPresetActive: return "M3"
        case .speakingIndicator, .voiceLevelMeter: return "M4"
        case .minimapMarker: return "Future (U-79)"
        }
    }

    /// The shape / label that carries the meaning with colour
    /// removed (spec §3 redundancy column).
    var redundancy: String {
        switch self {
        case .chatOtherAvatar: return "Name text itself"
        case .chatSelf: return "\"You\" prefix / outgoing role"
        case .chatObject: return "Object name + object role"
        case .chatSystem: return "Italic type style (never colour)"
        case .radarFriend: return "Filled circle + friend label"
        case .radarStranger: return "Hollow diamond + name"
        case .speakingIndicator: return "Speaker icon + \"speaking\" label"
        case .voiceLevelMeter: return "Segmented bar (level = segments)"
        case .nameTag: return "Trust-rank glyph + label"
        case .cameraPresetActive: return "\"ACTIVE\" text (never colour alone)"
        case .minimapMarker: return "Shape + label per marker"
        }
    }
}

/// The Okabe-Ito cue mapping, resolved against a theme (spec §3).
enum MacAccessibilityCueColors {
    /// Orange #E69F00.
    static let okabeOrange = MacRGB(argb: 0xFFE69F00)
    /// Sky blue #56B4E9.
    static let okabeSkyBlue = MacRGB(argb: 0xFF56B4E9)
    /// Bluish green #009E73.
    static let okabeBluishGreen = MacRGB(argb: 0xFF009E73)
    /// Blue #0072B2.
    static let okabeBlue = MacRGB(argb: 0xFF0072B2)
    /// Vermillion #D55E00.
    static let okabeVermillion = MacRGB(argb: 0xFFD55E00)

    /// The cue's colour under a preset: the Okabe-Ito value when
    /// the preset is on, the theme role when it is off. The
    /// system cue is never recoloured (its redundancy is italic
    /// type, never colour — spec §3). The default column is the
    /// current token role, unchanged by this spec: chat other
    /// avatar = Accent (`primary`), chat self = Success (`ok`),
    /// chat object = Accent (`primary`), system = Muted (`ink2`).
    static func color(
        for cue: MacAccessibilityCue,
        preset: MacColourblindPreset,
        theme: MacResolvedTheme
    ) -> MacRGB {
        guard preset != .off else {
            switch cue {
            case .chatOtherAvatar: return theme.primary
            case .chatSelf: return theme.ok
            case .chatObject: return theme.primary
            case .chatSystem: return theme.ink2
            case .radarFriend: return theme.ok
            case .radarStranger: return theme.warn
            case .speakingIndicator: return theme.primary
            case .voiceLevelMeter: return theme.info
            case .nameTag: return theme.primary
            case .cameraPresetActive: return theme.ok
            case .minimapMarker: return theme.primary
            }
        }
        // One mapping for all three presets (D-A11Y-2).
        switch cue {
        case .chatOtherAvatar: return okabeBlue
        case .chatSelf: return okabeBluishGreen
        case .chatObject: return okabeOrange
        case .chatSystem: return theme.ink2
        case .radarFriend: return okabeBluishGreen
        case .radarStranger: return okabeVermillion
        case .speakingIndicator: return okabeOrange
        case .voiceLevelMeter: return okabeSkyBlue
        case .nameTag: return okabeBlue
        case .cameraPresetActive: return okabeBluishGreen
        case .minimapMarker: return okabeBlue
        }
    }
}

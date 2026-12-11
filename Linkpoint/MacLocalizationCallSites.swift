import Foundation

// MARK: - Localization call-site migration (mirror 458 / 457B)
//
// Android PR #115 sub-chunk B for macOS, building on 457A
// (MacLocalizationPolicy, remote 484c9b39, record 499610bf).
// Translation to macOS parameters, never an iOS copy: the surfaces
// are the menu bar (CommandMenu), multi-window titles, Settings
// panes, and mouse + keyboard wording.
//
// How the wiring works: SwiftUI title/help/accessibility literals
// are LocalizedStringKey lookups against Localizable.xcstrings, so
// extracting every non-exempt literal into the catalog wires those
// call sites without rewriting 305 files — a fr/ja translation
// added to the catalog now reaches Text/Button/Toggle/Picker/
// Section/TextField/Label/CommandMenu/.help/.navigationTitle/
// .accessibilityLabel/.accessibilityHint automatically, and a
// missing translation falls back to the English source value,
// never to blank. Interpolated literals extract as %@ format keys
// (170 of them); literal % extracts as %%. Non-SwiftUI surfaces
// (menu actions, keyboard-shortcut titles) use localized(_:)
// below, i.e. String(localized:); plurals use plural(key:count:)
// over 457A's pinned entries, whose one/other forms also landed
// in the catalog as plural variations (en only; fr/ja owed).
//
// Coverage scan (457A guardrail analogue, exempt tokens/units
// excluded, *TestVectors.swift and MacLocalizationPolicy.swift
// excluded as non-UI): 1,817 call sites scanned, 1,741 non-exempt
// literal sites + 11 macLocalizedString key calls. Before: 11 /
// 1,752 localized (0.63%). After extraction: 1,752 / 1,753
// (99.94%, >= the 95% floor); the one remaining hardcoded site is
// a deliberately escaped interpolation in a .help string, counted
// honestly rather than extracted as a broken key. Catalog:
// 357 -> 1,858 keys (1,493 extracted en source keys + 8 plurals).
// No Xcode here: Apple proof pending, UNVERIFIED-ON-APPLE.

enum MacLocalizationCallSites {
    static let scannedCallSites = 1817
    static let nonExemptLiteralSites = 1741
    static let macLocalizedStringCalls = 11
    static let exemptSites = 75
    static let remainingHardcodedSites = 1
    static let extractedUniqueKeys = 1493
    static let interpolatedKeys = 170
    static let catalogKeysBefore = 357
    static let catalogKeysAfter = 1858
    static let pluralCatalogKeys = 8

    /// Per-kind scan counts, pinned so a future scan that drifts
    /// is a visible manifest change, not silent coverage loss.
    static let sitesByKind: [(kind: String, count: Int)] = [
        ("Text", 563), ("help", 445), ("Button", 342),
        ("Section", 112), ("Toggle", 91), ("TextField", 86),
        ("accessibilityLabel", 70), ("Picker", 54),
        ("accessibilityHint", 21), ("navigationTitle", 14),
        ("CommandMenu", 12), ("Label", 5), ("SecureField", 2),
    ]

    /// Menu-bar titles now in the catalog (macOS-only surface;
    /// "MCP" is an exempt technical token, not extracted).
    static let menuTitles = [
        "Account", "Conversations", "Panels", "Voice", "GPU",
        "View", "Teleport", "Moderation", "Camera", "Director",
        "Window",
    ]

    static var localizedSites: Int {
        nonExemptLiteralSites + macLocalizedStringCalls
    }

    static var coverage: Double {
        MacLocalizationPolicy.coverage(
            localized: localizedSites,
            hardcoded: remainingHardcodedSites)
    }

    static var meetsCoverageTarget: Bool {
        MacLocalizationPolicy.meetsCoverageTarget(
            localized: localizedSites,
            hardcoded: remainingHardcodedSites)
    }

    /// String(localized:) for non-SwiftUI macOS surfaces (menu
    /// actions, keyboard-shortcut titles, window titles set in
    /// code). Missing key returns the key itself — a visible
    /// gap, never blank (457A fallback policy).
    static func localized(_ key: String) -> String {
        String(localized: String.LocalizationValue(key))
    }

    /// Plural lookup over 457A's pinned PR #115 entries:
    /// one iff count == 1, positional %1$d substituted.
    /// Unknown key returns the key itself.
    static func plural(key: String, count: Int) -> String {
        guard let entry = MacLocalizationPolicy.pinnedPlurals
            .first(where: { $0.key == key }) else { return key }
        return MacLocalizationPolicy.format(
            entry.text(forCount: count), args: [String(count)])
    }

    /// Debug pseudo-locale QA (Android en-rXA analogue): route a
    /// catalog value through 457A's deterministic pseudo-
    /// localization so truncation in menu/Settings layouts shows.
    static func pseudoLocalizedForQA(_ key: String) -> String {
        MacLocalizationPolicy.pseudoLocalized(localized(key))
    }
}

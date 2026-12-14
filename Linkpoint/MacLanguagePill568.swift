// Linkpoint for macOS — language pill / picker contract
// (mirror cycle 568).
//
// Origin: Android PR #569, merge fd60d7fb7e1e24407d171d01cfbfb93d80d00e6e
// (brief's 16c066df is the #573 merge — corrected from the PR
// record). Mirrored chunk: the 9-language catalog (autonyms,
// pill codes, search keywords, RTL flag), tag normalization,
// active-language resolution, searchable picker with a System
// default row, login top-bar globe pill, Settings language
// panel, and persisted selection. Android-only mechanics
// (LocaleManager, attachBaseContext, locale-config XML, bundle
// splits, ModalBottomSheet, 48dp touch targets) are not copied.
// The existing U-63 LanguageSettings.swift pane/preference is
// not replaced; this is the #569 pill/picker contract that
// feeds it. #540 transactions/offline/routes remainder, #573
// test infrastructure and #487 gyro remain owed.
//
// macOS translation: mouse + keyboard (click the toolbar pill,
// arrow keys move in the picker, Return commits, Escape clears
// search then closes, type-to-search in the autofocused search
// field), multi-window resizable UI (language is app-global:
// every window's pill reflects the one selection, the picker
// sheet attaches to the key window only, sheet is resizable
// with a minimum size), menu bar (View > Language… and the
// Settings window, Command-comma, Language pane — both open
// the same picker), sandbox file access (selection persists in
// the app container's UserDefaults; no file is read or written
// outside the sandbox). No iOS touch, single-window, safe-area
// or bottom-sheet parameters. Arabic mirrors app chrome
// right-to-left; the 3D viewport and minimap are never mirrored.
//
// Origin defects NOT copied:
//  1. normalizeTag mapped any unknown tag to "" (System
//     default), silently conflating "unsupported" with "follow
//     system" and discarding the stored value. Here unknown
//     normalizes to nil, resolution reports it, and the stored
//     raw value is preserved until the user picks a language.
//  2. Primary-language matching resolved zh-Hant / zh-TW to
//     zh-Hans (wrong script). Here Traditional-Chinese tags
//     are unsupported (nil), never Simplified.
//  3. isRtl fell back to the system language's RTL set even
//     when the resolved UI language was English, so chrome
//     could mirror around LTR text. Here RTL follows the
//     resolved active language only.
//  4. Picker search was raw substring matching: query "en"
//     matched French/German keywords containing "en". Here
//     1-2 letter queries match code/tag exactly and longer
//     queries match word prefixes (diacritic-folded), with
//     substring matching kept for spaceless native scripts.
//  5. The sheet's query was rememberSaveable, so a stale
//     search greeted the next open. Here opening the picker
//     always resets query and highlights the selected row.

import Foundation

public struct MacAppLanguage568: Equatable {
    public let tag: String
    public let pillCode: String
    public let nativeName: String
    public let searchKeywords: [String]
    public let isRTL: Bool
    public init(tag: String, pillCode: String, nativeName: String,
                searchKeywords: [String], isRTL: Bool = false) {
        self.tag = tag; self.pillCode = pillCode
        self.nativeName = nativeName
        self.searchKeywords = searchKeywords; self.isRTL = isRTL
    }
}

public enum MacLanguageResolutionSource568: Equatable {
    case explicit, system, fallback
}

public struct MacLanguageResolution568: Equatable {
    public let language: MacAppLanguage568
    public let source: MacLanguageResolutionSource568
    /// True when a non-empty stored tag is not in the catalog
    /// (defect 1) — surfaced, never silently treated as system.
    public let unsupportedSelectedTag: Bool
}

public enum MacLanguagePill568 {
    public static let systemDefaultTag = ""
    public static let persistenceKey = "app_language_tag"
    public static let catalog: [MacAppLanguage568] = [
        .init(tag: "en", pillCode: "EN", nativeName: "English",
              searchKeywords: ["English", "en"]),
        .init(tag: "es", pillCode: "ES", nativeName: "Español",
              searchKeywords: ["Spanish", "Espanol", "Español", "es"]),
        .init(tag: "fr", pillCode: "FR", nativeName: "Français",
              searchKeywords: ["French", "Francais", "Français", "fr"]),
        .init(tag: "de", pillCode: "DE", nativeName: "Deutsch",
              searchKeywords: ["German", "Deutsch", "de"]),
        .init(tag: "pt", pillCode: "PT", nativeName: "Português",
              searchKeywords: ["Portuguese", "Portugues", "Português", "pt"]),
        .init(tag: "ja", pillCode: "JA", nativeName: "日本語",
              searchKeywords: ["Japanese", "Nihongo", "日本語", "ja"]),
        .init(tag: "ko", pillCode: "KO", nativeName: "한국어",
              searchKeywords: ["Korean", "Hangul", "한국어", "ko"]),
        .init(tag: "zh-Hans", pillCode: "ZH", nativeName: "简体中文",
              searchKeywords: ["Chinese", "Simplified Chinese",
                               "简体中文", "中文", "zh", "zh-Hans", "zh-CN"]),
        .init(tag: "ar", pillCode: "AR", nativeName: "العربية",
              searchKeywords: ["Arabic", "العربية", "ar"], isRTL: true),
    ]
    public static var fallback: MacAppLanguage568 { catalog[0] }

    /// Canonical tag, "" for system default, nil for unsupported.
    public static func normalizeTag(_ raw: String?) -> String? {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return systemDefaultTag }
        return byTag(trimmed)?.tag
    }

    public static func byTag(_ raw: String?) -> MacAppLanguage568? {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        let parts = trimmed.replacingOccurrences(of: "_", with: "-")
            .split(separator: "-").map { $0.lowercased() }
        guard let primary = parts.first else { return nil }
        if primary == "zh" {
            // Simplified only; Traditional is unsupported (defect 2).
            if parts.contains("hant") || parts.contains("tw")
                || parts.contains("hk") || parts.contains("mo") {
                return nil
            }
            return catalog.first { $0.tag == "zh-Hans" }
        }
        return catalog.first {
            $0.tag.split(separator: "-").first.map(String.init) == primary
        }
    }

    public static func resolve(selectedTag: String?,
                               systemTag: String?) -> MacLanguageResolution568 {
        let selected = (selectedTag ?? "")
            .trimmingCharacters(in: .whitespaces)
        if !selected.isEmpty {
            if let lang = byTag(selected) {
                return .init(language: lang, source: .explicit,
                             unsupportedSelectedTag: false)
            }
            if let lang = byTag(systemTag) {
                return .init(language: lang, source: .system,
                             unsupportedSelectedTag: true)
            }
            return .init(language: fallback, source: .fallback,
                         unsupportedSelectedTag: true)
        }
        if let lang = byTag(systemTag) {
            return .init(language: lang, source: .system,
                         unsupportedSelectedTag: false)
        }
        return .init(language: fallback, source: .fallback,
                     unsupportedSelectedTag: false)
    }

    public static func pillCode(selectedTag: String?,
                                systemTag: String?) -> String {
        resolve(selectedTag: selectedTag, systemTag: systemTag)
            .language.pillCode
    }

    /// RTL follows the resolved language only (defect 3).
    public static func isRTL(selectedTag: String?,
                             systemTag: String?) -> Bool {
        resolve(selectedTag: selectedTag, systemTag: systemTag)
            .language.isRTL
    }

    public static func systemDefaultNativeName(systemTag: String?,
                                               systemDisplayName: String?) -> String {
        if let lang = byTag(systemTag) { return lang.nativeName }
        let display = (systemDisplayName ?? "")
            .trimmingCharacters(in: .whitespaces)
        return display.isEmpty ? fallback.nativeName : display
    }

    private static func folded(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive],
                  locale: Locale(identifier: "en_US_POSIX"))
            .trimmingCharacters(in: .whitespaces)
    }

    /// (includeSystemDefault, matching languages) for a query.
    public static func filter(query: String, systemDefaultLabel: String,
                              systemTag: String?)
        -> (Bool, [MacAppLanguage568]) {
        let q = folded(query)
        if q.isEmpty { return (true, catalog) }
        let systemNative = systemDefaultNativeName(
            systemTag: systemTag, systemDisplayName: nil)
        let systemMatch = folded(systemDefaultLabel).hasPrefix(q)
            || folded(systemNative).hasPrefix(q)
            || "system default".hasPrefix(q)
            || folded(systemNative).contains(q)
        let matched = catalog.filter { lang in
            if q.count <= 2 {
                return folded(lang.pillCode) == q
                    || folded(lang.tag) == q
                    || folded(lang.tag.split(separator: "-").first
                        .map(String.init) ?? "") == q
                    || folded(lang.nativeName).contains(q)
            }
            let words = (lang.searchKeywords + [lang.nativeName])
                .flatMap { folded($0).split(separator: " ").map(String.init) }
            return words.contains { $0.hasPrefix(q) }
                || folded(lang.nativeName).contains(q)
        }
        return (systemMatch, matched)
    }

    /// Value to persist for a picker choice; nil = refuse to
    /// write (unsupported), leaving the stored value untouched.
    public static func persistedValue(forChoiceTag tag: String) -> String? {
        normalizeTag(tag)
    }

    // macOS shell parameters.
    public static let pillSymbolName = "globe"
    public static let pillMinHeight: Double = 28
    public static let menuTitle = "Language…"
    public static let settingsPaneTitle = "Language"
    public static let pickerMinWidth: Double = 420
    public static let pickerMinHeight: Double = 480
    public static let searchFieldAutofocus = true
    public static let mirrorsViewportForRTL = false
    public static func pillAccessibilityLabel(selectedTag: String?,
                                              systemTag: String?) -> String {
        "Language: "
            + resolve(selectedTag: selectedTag, systemTag: systemTag)
                .language.nativeName
    }
}

/// Keyboard-first picker state for the key window's sheet.
public struct MacLanguagePickerState568: Equatable {
    public var query: String = ""
    public var highlightedRow: Int = 0
    public init() {}

    /// Opening always resets the search (defect 5) and
    /// highlights the currently selected row.
    public mutating func open(selectedTag: String, systemTag: String?,
                              systemDefaultLabel: String) {
        query = ""
        let rows = Self.rows(query: "", selectedTag: selectedTag,
                             systemTag: systemTag,
                             systemDefaultLabel: systemDefaultLabel)
        highlightedRow = rows.firstIndex { $0.isSelected } ?? 0
    }

    public struct Row: Equatable {
        public let tag: String
        public let primaryLabel: String
        public let secondaryLabel: String?
        public let isSelected: Bool
    }

    public static func rows(query: String, selectedTag: String,
                            systemTag: String?,
                            systemDefaultLabel: String) -> [Row] {
        let (showSystem, langs) = MacLanguagePill568.filter(
            query: query, systemDefaultLabel: systemDefaultLabel,
            systemTag: systemTag)
        var out: [Row] = []
        if showSystem {
            out.append(Row(
                tag: MacLanguagePill568.systemDefaultTag,
                primaryLabel: systemDefaultLabel,
                secondaryLabel: MacLanguagePill568
                    .systemDefaultNativeName(systemTag: systemTag,
                                             systemDisplayName: nil),
                isSelected: selectedTag.isEmpty))
        }
        out += langs.map {
            Row(tag: $0.tag, primaryLabel: $0.nativeName,
                secondaryLabel: nil,
                isSelected: selectedTag.lowercased() == $0.tag.lowercased())
        }
        return out
    }

    public mutating func moveHighlight(by delta: Int, rowCount: Int) {
        guard rowCount > 0 else { highlightedRow = 0; return }
        highlightedRow = ((highlightedRow + delta) % rowCount + rowCount)
            % rowCount
    }

    /// Escape: clear a non-empty query first, else dismiss.
    public mutating func escape() -> Bool {
        if query.isEmpty { return true }
        query = ""; highlightedRow = 0
        return false
    }
}

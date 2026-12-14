// Mirror cycle 586 (macOS) — 11-language locale catalog,
// canonical BCP-47 tags, legacy-tag migration, and the
// translation parity / anti-English-passthrough gate.
// macOS translation of Android PR #649 ("Complete 10
// locale packs, align BCP-47 tags, and add CI translation
// parity gate", head 212ed7bc, in Android main 73d869cb).
//
// Android semantics, exactly:
//  1. Catalog is 11 languages: en plus ar, de, es, fr,
//     it, ja, ko, pt-BR, ru, zh-CN. Italian (it/IT/
//     Italiano) and Russian (ru/RU/Русский) are new;
//     canonical tags move pt -> pt-BR and zh-Hans ->
//     zh-CN to match the generated locale config.
//     Native names are autonyms so a user stranded in an
//     unfamiliar UI language can still find their own.
//  2. Legacy persisted tags migrate, never reset to
//     English: pt, pt_BR -> pt-BR; zh-Hans, zh-Hans-CN
//     -> zh-CN. Empty tag = system default.
//  3. Parity gate over every non-English pack: full
//     string-key parity, full plural-key parity,
//     placeholder parity, CLDR plural quantities for
//     Italian (one/many/other) and Russian
//     (one/few/many/other), 1:1 directory-to-tag parity,
//     and anti-English-passthrough for strings and
//     plural items against an audited allowlist split
//     into universal [global] tokens and per-locale
//     cognates/loanwords. A negative test proves copied
//     English fails. Android audit: 2,747 strings and
//     60 plurals per pack — those are Android's counts,
//     recorded here as the origin reference, NOT claimed
//     as macOS catalog counts.
//  4. Picker search matches native name, English name,
//     short code, and keywords (native-script and
//     English filtering for Italian/Russian included).
//
// Credited, not redone: LanguageSettings.swift /
// MacLocalizationPolicy.swift /
// MacLocalizationRestorePolicy486.swift own the existing
// macOS language preference, resolver ladder (zh-CN ->
// zh-Hans catalogue, pt-PT reads pt-BR there), and
// restore policy; Localizable.xcstrings is the live
// catalog and project knownRegions is still en/fr/ja/
// Base. This file adds the #649 catalog + gate as one
// policy; it does NOT claim the eight missing macOS
// catalogs exist, and knownRegions must not be widened
// until they land (catch-up G-586-mac-1).
//
// macOS parameters (mouse + keyboard, multi-window
// resizable, menu bar, sandbox/entitlements, file
// conventions; Swift + SwiftUI, Filament/Metal; never
// an iOS/Android copy): catalog tag zh-CN maps to the
// macOS zh-Hans.lproj convention, pt-BR to pt-BR.lproj;
// the picker lives in Settings (Cmd-,) with a search
// field, Return commits and Escape cancels; a language
// change is app-wide across every window (announced
// once, in the key window), never per-window; writing
// AppleLanguages takes effect on relaunch, so the UI
// must say so instead of pretending a live switch;
// Arabic flips layout direction per window while the
// menu bar follows the system. No touch, safe-area,
// single-window, or Android values-* directory
// assumption anywhere.
//
// Defects not copied: Android byTag falls back to a
// primary-language match, so pt-PT silently becomes
// pt-BR and zh-TW/zh-Hant silently becomes zh-CN — a
// script swap. Here those resolve as explicitly
// unsupported (the existing LanguageSettings ladder may
// still serve them a catalogue; the picker must not
// relabel the user's choice). Unknown tags there
// collapse to system-default, indistinguishable from
// "follow system" — here unsupported is its own case.
// Passthrough comparison there is exact-string, so
// whitespace/case variants slip through — here values
// are trimmed and case-folded before comparison, and
// violations are returned sorted, never in dictionary
// order. UNVERIFIED-ON-APPLE.

import Foundation

enum MacLocaleCatalog586 {
    /// Android origin audit counts (PR #649), for reference
    /// only — macOS packs are gated against macOS English.
    static let androidReferenceStringCount = 2_747
    static let androidReferencePluralCount = 60

    struct Entry: Equatable {
        let tag: String
        let shortCode: String
        let nativeName: String
        let englishName: String
        let searchKeywords: [String]
        let isRTL: Bool
        /// macOS bundle directory base name ("zh-Hans" for
        /// the zh-CN catalog tag, per Apple convention).
        let lprojName: String
        /// CLDR quantities pinned by PR #649; nil where the
        /// PR does not pin a set (gate then requires only
        /// that every plural carries "other").
        let pluralCategories: [String]?
    }

    /// Android order, verbatim tags/codes/autonyms.
    static let all: [Entry] = [
        Entry(tag: "en", shortCode: "EN", nativeName: "English",
              englishName: "English",
              searchKeywords: ["English", "en"], isRTL: false,
              lprojName: "en", pluralCategories: nil),
        Entry(tag: "es", shortCode: "ES", nativeName: "Español",
              englishName: "Spanish",
              searchKeywords: ["Spanish", "Espanol", "Español", "es"],
              isRTL: false, lprojName: "es", pluralCategories: nil),
        Entry(tag: "fr", shortCode: "FR", nativeName: "Français",
              englishName: "French",
              searchKeywords: ["French", "Francais", "Français", "fr"],
              isRTL: false, lprojName: "fr", pluralCategories: nil),
        Entry(tag: "de", shortCode: "DE", nativeName: "Deutsch",
              englishName: "German",
              searchKeywords: ["German", "Deutsch", "de"],
              isRTL: false, lprojName: "de", pluralCategories: nil),
        Entry(tag: "it", shortCode: "IT", nativeName: "Italiano",
              englishName: "Italian",
              searchKeywords: ["Italian", "Italiano", "it"],
              isRTL: false, lprojName: "it",
              pluralCategories: ["one", "many", "other"]),
        Entry(tag: "pt-BR", shortCode: "PT", nativeName: "Português",
              englishName: "Portuguese (Brazil)",
              searchKeywords: ["Portuguese", "Portugues", "Português",
                               "Brazilian Portuguese", "pt", "pt-BR"],
              isRTL: false, lprojName: "pt-BR", pluralCategories: nil),
        Entry(tag: "ru", shortCode: "RU", nativeName: "Русский",
              englishName: "Russian",
              searchKeywords: ["Russian", "Russkiy", "Русский", "ru"],
              isRTL: false, lprojName: "ru",
              pluralCategories: ["one", "few", "many", "other"]),
        Entry(tag: "ja", shortCode: "JA", nativeName: "日本語",
              englishName: "Japanese",
              searchKeywords: ["Japanese", "Nihongo", "日本語", "ja"],
              isRTL: false, lprojName: "ja", pluralCategories: nil),
        Entry(tag: "ko", shortCode: "KO", nativeName: "한국어",
              englishName: "Korean",
              searchKeywords: ["Korean", "Hangul", "한국어", "ko"],
              isRTL: false, lprojName: "ko", pluralCategories: nil),
        Entry(tag: "zh-CN", shortCode: "ZH", nativeName: "简体中文",
              englishName: "Chinese (Simplified)",
              searchKeywords: ["Chinese", "Simplified Chinese",
                               "简体中文", "中文", "zh", "zh-Hans", "zh-CN"],
              isRTL: false, lprojName: "zh-Hans", pluralCategories: nil),
        Entry(tag: "ar", shortCode: "AR", nativeName: "العربية",
              englishName: "Arabic",
              searchKeywords: ["Arabic", "العربية", "ar"],
              isRTL: true, lprojName: "ar", pluralCategories: nil),
    ]

    static var defaultEntry: Entry { all[0] }
    static var nonEnglish: [Entry] { Array(all.dropFirst()) }

    enum Resolution: Equatable {
        case systemDefault
        case supported(String)   // canonical tag
        case unsupported(String) // normalized, kept verbatim
    }

    /// Legacy persisted tags that migrate (PR #649), keyed
    /// by lowercased, underscore-normalized form.
    static let legacyMigrations: [String: String] = [
        "pt": "pt-BR",
        "zh-hans": "zh-CN",
        "zh-hans-cn": "zh-CN",
        "zh": "zh-CN",
    ]

    /// Primary languages whose regional variants resolve to
    /// the catalog entry. pt and zh are deliberately absent:
    /// pt-PT and zh-TW/zh-Hant must not be relabelled.
    static let regionalPrimaries: Set<String> = [
        "en", "es", "fr", "de", "it", "ru", "ja", "ko", "ar",
    ]

    static func normalize(_ raw: String?) -> Resolution {
        let trimmed = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .systemDefault }
        let dashed = trimmed.replacingOccurrences(of: "_", with: "-")
        let lower = dashed.lowercased()
        if let migrated = legacyMigrations[lower] {
            return .supported(migrated)
        }
        if let exact = all.first(where: { $0.tag.lowercased() == lower }) {
            return .supported(exact.tag)
        }
        let primary = lower.split(separator: "-").first.map(String.init) ?? lower
        if regionalPrimaries.contains(primary),
           let entry = all.first(where: { $0.tag == primary }) {
            return .supported(entry.tag)
        }
        return .unsupported(dashed)
    }

    static func entry(forTag tag: String) -> Entry? {
        if case .supported(let canonical) = normalize(tag) {
            return all.first { $0.tag == canonical }
        }
        return nil
    }

    /// Active entry: explicit choice, else first supported
    /// system preferred language (macOS ordered list), else
    /// English. Unsupported choices fall through, never
    /// silently relabelled.
    static func resolveActive(selectedTag: String?,
                              systemPreferred: [String]) -> Entry {
        if let picked = entry(forTag: selectedTag ?? "") { return picked }
        for tag in systemPreferred {
            if let hit = entry(forTag: tag) { return hit }
        }
        return defaultEntry
    }

    static func pillCode(selectedTag: String?,
                         systemPreferred: [String]) -> String {
        resolveActive(selectedTag: selectedTag,
                      systemPreferred: systemPreferred).shortCode
    }

    static func isRTL(selectedTag: String?,
                      systemPreferred: [String]) -> Bool {
        resolveActive(selectedTag: selectedTag,
                      systemPreferred: systemPreferred).isRTL
    }

    /// Picker filter. macOS search field: case- and
    /// diacritic-insensitive ("espanol" finds Español,
    /// "russkiy"/"Русский" find Russian).
    static func filter(query: String, systemDefaultLabel: String,
                       systemPreferred: [String])
        -> (includeSystemDefault: Bool, matches: [Entry]) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return (true, all) }
        func hit(_ haystack: String) -> Bool {
            haystack.range(of: q, options: [.caseInsensitive,
                                            .diacriticInsensitive]) != nil
        }
        let systemNative = resolveActive(selectedTag: nil,
                                         systemPreferred: systemPreferred)
            .nativeName
        let includeSystem = hit(systemDefaultLabel) || hit(systemNative)
            || hit("system default")
        let matches = all.filter { entry in
            hit(entry.nativeName) || hit(entry.englishName)
                || hit(entry.shortCode) || hit(entry.tag)
                || entry.searchKeywords.contains(where: hit)
        }
        return (includeSystem, matches)
    }

    // MARK: - Parity / anti-passthrough gate

    struct Catalog {
        let tag: String
        /// key -> translated value
        let strings: [String: String]
        /// key -> CLDR category -> value
        let plurals: [String: [String: String]]
    }

    struct Allowlist: Equatable {
        var global: Set<String> = []
        var perLocale: [String: Set<String>] = [:]

        /// Parses the audited allowlist format: `[global]`
        /// and `[<tag>]` / `[<name>.lproj]` sections, one
        /// key per line, `#` comments. Android's
        /// `[values-*]` spelling is accepted and mapped
        /// (values-pt-rBR -> pt-BR, values-zh-rCN -> zh-CN)
        /// so the audited file can be shared verbatim.
        static func parse(_ text: String) -> Allowlist {
            var out = Allowlist()
            var section = "global"
            for rawLine in text.split(separator: "\n") {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                if line.isEmpty || line.hasPrefix("#") { continue }
                if line.hasPrefix("[") && line.hasSuffix("]") {
                    section = String(line.dropFirst().dropLast())
                        .trimmingCharacters(in: .whitespaces)
                    continue
                }
                if section == "global" {
                    out.global.insert(line)
                } else {
                    out.perLocale[canonicalSection(section),
                                  default: []].insert(line)
                }
            }
            return out
        }

        static func canonicalSection(_ section: String) -> String {
            var name = section
            if name.hasPrefix("values-") {
                name = String(name.dropFirst("values-".count))
                name = name.replacingOccurrences(of: "-r", with: "-")
            }
            if name.hasSuffix(".lproj") {
                name = String(name.dropLast(".lproj".count))
            }
            if case .supported(let tag) = normalize(name) { return tag }
            // zh-Hans.lproj is the macOS directory for zh-CN.
            if name.lowercased() == "zh-hans" { return "zh-CN" }
            return name
        }
    }

    /// Positional placeholders in either spelling:
    /// Android %1$s / %2$d and Apple %1$@ / %2$lld, plus
    /// bare %@ / %d. Returned sorted for comparison;
    /// %% is a literal percent, never a placeholder.
    static func placeholders(in value: String) -> [String] {
        var found: [String] = []
        let chars = Array(value)
        var i = 0
        while i < chars.count {
            if chars[i] != "%" { i += 1; continue }
            if i + 1 < chars.count && chars[i + 1] == "%" { i += 2; continue }
            var j = i + 1
            var token = "%"
            while j < chars.count && chars[j].isNumber {
                token.append(chars[j]); j += 1
            }
            if j < chars.count && chars[j] == "$" {
                token.append("$"); j += 1
            }
            while j < chars.count && "lhqztj".contains(chars[j]) {
                token.append(chars[j]); j += 1
            }
            if j < chars.count && "@diouxXeEfFgGaAcCsSp".contains(chars[j]) {
                token.append(chars[j])
                found.append(token)
                i = j + 1
            } else {
                i += 1
            }
        }
        return found.sorted()
    }

    private static func folded(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func hasLetters(_ value: String) -> Bool {
        value.unicodeScalars.contains {
            CharacterSet.letters.contains($0)
        }
    }

    /// Full gate. `lprojNames` are the bundle directories
    /// actually present; directory-to-tag parity is 1:1
    /// against the catalog (en included). Violations are
    /// deterministic, sorted strings.
    static func validate(reference: Catalog, locales: [Catalog],
                         lprojNames: [String],
                         allowlist: Allowlist) -> [String] {
        var violations: [String] = []

        let expectedDirs = Set(all.map { $0.lprojName })
        let actualDirs = Set(lprojNames)
        for missing in expectedDirs.subtracting(actualDirs).sorted() {
            violations.append("dir-missing:\(missing).lproj")
        }
        for extra in actualDirs.subtracting(expectedDirs).sorted() {
            violations.append("dir-extra:\(extra).lproj")
        }

        let byTag = Dictionary(locales.map { ($0.tag, $0) },
                               uniquingKeysWith: { first, _ in first })
        for entry in nonEnglish {
            guard let catalog = byTag[entry.tag] else {
                violations.append("catalog-missing:\(entry.tag)")
                continue
            }
            let allowed = allowlist.global
                .union(allowlist.perLocale[entry.tag] ?? [])
            for key in Set(reference.strings.keys)
                .subtracting(catalog.strings.keys).sorted() {
                violations.append("string-missing:\(entry.tag):\(key)")
            }
            for key in Set(catalog.strings.keys)
                .subtracting(reference.strings.keys).sorted() {
                violations.append("string-extra:\(entry.tag):\(key)")
            }
            for (key, refValue) in reference.strings {
                guard let value = catalog.strings[key] else { continue }
                if placeholders(in: value) != placeholders(in: refValue) {
                    violations.append("placeholder:\(entry.tag):\(key)")
                }
                if hasLetters(refValue), folded(value) == folded(refValue),
                   !allowed.contains(key) {
                    violations.append("passthrough:\(entry.tag):\(key)")
                }
            }
            for key in Set(reference.plurals.keys)
                .subtracting(catalog.plurals.keys).sorted() {
                violations.append("plural-missing:\(entry.tag):\(key)")
            }
            for key in Set(catalog.plurals.keys)
                .subtracting(reference.plurals.keys).sorted() {
                violations.append("plural-extra:\(entry.tag):\(key)")
            }
            for (key, refItems) in reference.plurals {
                guard let items = catalog.plurals[key] else { continue }
                if let pinned = entry.pluralCategories {
                    if Set(items.keys) != Set(pinned) {
                        violations.append(
                            "plural-categories:\(entry.tag):\(key)")
                    }
                } else if items["other"] == nil {
                    violations.append(
                        "plural-categories:\(entry.tag):\(key)")
                }
                let refOther = refItems["other"] ?? ""
                for (category, value) in items {
                    if placeholders(in: value)
                        != placeholders(in: refOther) {
                        violations.append(
                            "plural-placeholder:\(entry.tag):\(key):\(category)")
                    }
                    if hasLetters(refOther),
                       folded(value) == folded(refOther),
                       !allowed.contains(key) {
                        violations.append(
                            "plural-passthrough:\(entry.tag):\(key):\(category)")
                    }
                }
            }
        }
        return violations.sorted()
    }

    // MARK: - macOS presentation

    struct Presentation: Equatable {
        let settingsShortcut: String      // Cmd-,
        let applyScope: String            // all windows
        let requiresRelaunch: Bool        // AppleLanguages
        let announceOnceInKeyWindow: Bool
        let layoutDirection: String       // ltr / rtl
        let commitKey: String             // Return
        let cancelKey: String             // Escape
    }

    static func presentation(selectedTag: String?,
                             systemPreferred: [String]) -> Presentation {
        Presentation(
            settingsShortcut: "⌘,",
            applyScope: "all-windows",
            requiresRelaunch: true,
            announceOnceInKeyWindow: true,
            layoutDirection: isRTL(selectedTag: selectedTag,
                                   systemPreferred: systemPreferred)
                ? "rtl" : "ltr",
            commitKey: "Return",
            cancelKey: "Escape")
    }

    /// Regions to claim in knownRegions only once every
    /// catalog actually ships; today the project honestly
    /// claims en/fr/ja/Base (see header).
    static var plannedKnownRegions: [String] {
        all.map { $0.lprojName } + ["Base"]
    }
    static let claimedKnownRegionsNow = ["en", "fr", "ja", "Base"]
}

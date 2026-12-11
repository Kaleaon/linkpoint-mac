import Foundation

// MARK: - Localization catalog / coverage / plurals policy (mirror 457A)
//
// Android PR #115 (feature 18899931, merge e3216501) localized the
// Compose UI into five domain resource files and added a CI
// guardrail (UiLocalizationCoverageTest) plus debug pseudo-locales
// (isPseudoLocalesEnabled = true, en-rXA). Sub-chunk A mirrors the
// catalog + coverage guardrail + plurals/format/fallback policy
// only; rewiring macOS call-sites is 457B.
//
// Existing macOS i18n credited, not replaced: LanguageSettings.swift
// already owns the preference, the resolve ladder (MacLanguageResolver,
// en/fr/ja shipped), per-account persistence, the Settings LANGUAGE
// pane, and macLocalizedString(_:vars:) over Localizable.xcstrings
// (357 keys: the 346-key core inventory in en/fr/ja plus 11 macos.*
// supplement keys, en only). This file adds the PR #115 contract
// layer on top, expressed in macOS parameters (menu-bar/Settings
// window, mouse + keyboard wording — never Android "tap" copy and
// never an iOS copy). No Xcode here: Apple proof pending,
// UNVERIFIED-ON-APPLE.

/// The five Android domain catalogs, with their exact PR #115 entry
/// counts pinned as the inventory the mac catalog must reach parity
/// with in 457B (754 strings + 8 plurals = 762 entries).
enum MacLocalizationDomain: String, CaseIterable {
    case shell
    case world
    case settings
    case social
    case commerce

    var androidFile: String { "strings_\(rawValue).xml" }

    var androidStringCount: Int {
        switch self {
        case .shell: return 226
        case .world: return 154
        case .settings: return 159
        case .social: return 157
        case .commerce: return 58
        }
    }

    var androidPluralCount: Int {
        switch self {
        case .shell, .settings: return 0
        case .world: return 4
        case .social: return 3
        case .commerce: return 1
        }
    }

    static var androidTotalStrings: Int {
        allCases.reduce(0) { $0 + $1.androidStringCount }
    }
    static var androidTotalPlurals: Int {
        allCases.reduce(0) { $0 + $1.androidPluralCount }
    }
}

/// One plural entry: both `one` and `other` are mandatory (the
/// Android guardrail fails a plurals entry missing either).
struct MacPluralEntry: Equatable {
    let key: String
    let domain: MacLocalizationDomain
    let one: String
    let other: String

    func text(forCount count: Int) -> String {
        MacLocalizationPolicy.quantity(forCount: count) == .one ? one : other
    }
}

enum MacPluralQuantity: String {
    case one
    case other
}

enum MacLocalizationPolicy {
    // Existing mac catalog (LanguageSettings.swift / xcstrings).
    static let existingMacCatalogKeys = 357
    static let existingCoreKeys = 346
    static let existingMacSupplementKeys = 11
    static let shippedLocales = ["en", "fr", "ja"]

    /// Android guardrail floor: localized / (localized + hardcoded
    /// non-exempt English literals) must stay >= 95%.
    static let minimumCoverage = 0.95

    /// Debug pseudo-locale (Android en-rXA): accented, bracketed,
    /// lengthened English so truncation/hardcoding shows in QA.
    static let pseudoLocaleCode = "en-XA"

    /// The 8 PR #115 plurals, verbatim except the one touch-verb
    /// entry translated to macOS mouse wording ("tap play" ->
    /// "click play"). Keys use the mac catalog's dot convention.
    static let pinnedPlurals: [MacPluralEntry] = [
        MacPluralEntry(key: "commerce.upload.cost_linden", domain: .commerce,
                       one: "L$%1$d", other: "L$%1$d"),
        MacPluralEntry(key: "social.chat.group_notice_count", domain: .social,
                       one: "%1$d notice", other: "%1$d notices"),
        MacPluralEntry(key: "social.chat.group_notices_button", domain: .social,
                       one: "Notices (%1$d)", other: "Notices (%1$d)"),
        MacPluralEntry(key: "social.radar.nearby_count_header", domain: .social,
                       one: "%1$d nearby (this region) · 20m say / 96m shout rings",
                       other: "%1$d nearby (this region) · 20m say / 96m shout rings"),
        MacPluralEntry(key: "world.gestures.active_subtitle", domain: .world,
                       one: "%1$d active · click play to use a gesture in-world",
                       other: "%1$d active · click play to use a gesture in-world"),
        MacPluralEntry(key: "world.gestures.active_section", domain: .world,
                       one: "Active Gestures (%1$d)", other: "Active Gestures (%1$d)"),
        MacPluralEntry(key: "world.gestures.inventory_section", domain: .world,
                       one: "Inventory Gestures (%1$d)",
                       other: "Inventory Gestures (%1$d)"),
        MacPluralEntry(key: "world.gesture.step_count", domain: .world,
                       one: "%1$d step", other: "%1$d steps"),
    ]

    /// English plural rule as Android/CLDR applies it here: `one`
    /// iff count == 1, `other` otherwise (0 included).
    static func quantity(forCount count: Int) -> MacPluralQuantity {
        count == 1 ? .one : .other
    }

    // MARK: Format policy — numbered positional args only

    /// Positional arguments in order of appearance: `%1$s` -> (1,"s").
    /// `%%` is an escaped percent, never an argument.
    static func positionalArguments(in text: String) -> [(index: Int, type: Character)] {
        var out: [(Int, Character)] = []
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            if chars[i] == "%", i + 1 < chars.count {
                if chars[i + 1] == "%" { i += 2; continue }
                var j = i + 1
                var digits = ""
                while j < chars.count, chars[j].isNumber {
                    digits.append(chars[j]); j += 1
                }
                if !digits.isEmpty, j + 1 < chars.count, chars[j] == "$",
                   "sdfoxegac".contains(chars[j + 1]), let n = Int(digits) {
                    out.append((n, chars[j + 1]))
                    i = j + 2
                    continue
                }
            }
            i += 1
        }
        return out
    }

    /// The guardrail's unnumbered-specifier ban: a bare `%s`/`%d`/…
    /// (not `%%`, not `%1$s`) makes reordering in translation unsafe.
    static func hasUnnumberedFormatSpecifier(_ text: String) -> Bool {
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            if chars[i] == "%", i + 1 < chars.count {
                let next = chars[i + 1]
                if next == "%" { i += 2; continue }
                if "sdfoxegac".contains(next) { return true }
            }
            i += 1
        }
        return false
    }

    /// Substitutes `%n$s`/`%n$d` from 1-based args and `%%` -> `%`.
    /// A missing argument leaves its specifier visible (a catalog
    /// gap is never silently blanked); extra args are ignored.
    static func format(_ text: String, args: [String]) -> String {
        var out = ""
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            if chars[i] == "%", i + 1 < chars.count {
                if chars[i + 1] == "%" { out.append("%"); i += 2; continue }
                var j = i + 1
                var digits = ""
                while j < chars.count, chars[j].isNumber {
                    digits.append(chars[j]); j += 1
                }
                if !digits.isEmpty, j + 1 < chars.count, chars[j] == "$",
                   "sdfoxegac".contains(chars[j + 1]), let n = Int(digits) {
                    if n >= 1, n <= args.count {
                        out += args[n - 1]
                    } else {
                        out += String(chars[i...j + 1])
                    }
                    i = j + 2
                    continue
                }
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    // MARK: Fallback policy

    /// Exact locale -> parent language -> English -> the key itself
    /// (visible gap, never blank). Mirrors macLocalizedString's
    /// documented rule and MacLanguageResolver's ladder; the catalog
    /// is key -> locale -> text.
    static func resolve(key: String, locale: String,
                        catalog: [String: [String: String]]) -> String {
        guard let entry = catalog[key] else { return key }
        if let exact = entry[locale] { return exact }
        let parent = locale.split(separator: "-").first.map(String.init) ?? locale
        if let byParent = entry[parent] { return byParent }
        if let english = entry["en"] { return english }
        return key
    }

    /// Deterministic pseudo-localization for QA builds: bracketed,
    /// vowel-accented, padded ~30% so fixed-width menu/Settings
    /// layouts that would truncate real translations show it.
    /// Format specifiers pass through untouched.
    static func pseudoLocalized(_ text: String) -> String {
        let accents: [Character: Character] = [
            "a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú",
            "A": "Á", "E": "É", "I": "Í", "O": "Ó", "U": "Ú",
        ]
        var body = ""
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            if chars[i] == "%" {
                // Copy the whole specifier verbatim.
                var j = i + 1
                while j < chars.count, chars[j].isNumber || chars[j] == "$" { j += 1 }
                if j < chars.count { j += 1 }
                body += String(chars[i..<min(j, chars.count)])
                i = j
                continue
            }
            body.append(accents[chars[i]] ?? chars[i])
            i += 1
        }
        let pad = String(repeating: "~", count: max(1, text.count / 3))
        return "[\(body) \(pad)]"
    }

    // MARK: Coverage guardrail

    /// Technical/debug tokens exempt from the hardcoded-English count
    /// (Android guardrail list, verbatim).
    static let exemptExactTokens: Set<String> = [
        "L$", "FPS", "HUD", "GLES", "PBR", "UUID", "SLURL", "MCP", "AO", "RLVa",
        "EEP", "BOM", "LSL", "LOD", "VRAM", "RGB", "XYZ", "X", "Y", "Z", "W",
        "2D", "3D", "360°", "UI", "IM", "ID", "IP", "URL", "HTTP", "HTTPS",
        "UDP", "TCP", "DNS", "API", "JSON", "GLSL", "GLB", "DAE", "PNG", "JPEG",
        "J2K", "WAV", "OGG", "BVH", "ANIM", "COLLADA", "glTF", "MFA", "TOTP",
        "1x", "2x", "4x", "MS", "KB", "MB", "GB", "Hz", "dB", "m", "km", "s",
        "A", "B", "C", "D", "L1", "L2", "R1", "R2", "LB", "RB", "LT", "RT",
        "D-Pad", "L3", "R3", "Start", "Select",
    ]

    static let exemptUnits: Set<String> = [
        "m", "s", "ms", "px", "dp", "KB", "MB", "GB", "FPS", "Hz", "dB", "x", "X", "Y", "Z", "L",
    ]

    /// Whether a hardcoded UI literal counts against coverage:
    /// empty / exempt token / symbol-only / interpolation-plus-units
    /// literals do not; any other English word does.
    static func isNonExemptEnglishLiteral(_ raw: String) -> Bool {
        var literal = ""
        var hasInterpolation = false
        let chars = Array(raw)
        var i = 0
        while i < chars.count {
            if chars[i] == "\\", i + 1 < chars.count, chars[i + 1] == "(" {
                hasInterpolation = true
                var depth = 1
                i += 2
                while i < chars.count, depth > 0 {
                    if chars[i] == "(" { depth += 1 }
                    if chars[i] == ")" { depth -= 1 }
                    i += 1
                }
                continue
            }
            literal.append(chars[i])
            i += 1
        }
        let trimmed = literal.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || exemptExactTokens.contains(trimmed) { return false }
        let words = trimmed.split { !$0.isLetter }.map(String.init)
        if words.isEmpty { return false }
        if hasInterpolation, words.allSatisfy({ exemptUnits.contains($0) }) { return false }
        return true
    }

    static func coverage(localized: Int, hardcoded: Int) -> Double {
        let total = localized + hardcoded
        guard total > 0 else { return 0 }
        return Double(localized) / Double(total)
    }

    static func meetsCoverageTarget(localized: Int, hardcoded: Int) -> Bool {
        coverage(localized: localized, hardcoded: hardcoded) >= minimumCoverage
    }

    // MARK: Catalog guardrail

    /// Duplicate `kind:key` ids across domain files (sorted), the
    /// Android guardrail's duplicate-free rule.
    static func duplicateIds(_ entries: [(kind: String, key: String)]) -> [String] {
        var seen: Set<String> = []
        var dupes: Set<String> = []
        for entry in entries {
            let id = "\(entry.kind):\(entry.key)"
            if seen.contains(id) { dupes.insert(id) } else { seen.insert(id) }
        }
        return dupes.sorted()
    }

    /// Guardrail issues for a plural set: empty one/other, or an
    /// unnumbered format specifier in either form.
    static func pluralIssues(_ plurals: [MacPluralEntry]) -> [String] {
        var issues: [String] = []
        for plural in plurals {
            if plural.one.isEmpty { issues.append("\(plural.key):missing-one") }
            if plural.other.isEmpty { issues.append("\(plural.key):missing-other") }
            if hasUnnumberedFormatSpecifier(plural.one)
                || hasUnnumberedFormatSpecifier(plural.other) {
                issues.append("\(plural.key):unnumbered-format")
            }
        }
        return issues
    }
}

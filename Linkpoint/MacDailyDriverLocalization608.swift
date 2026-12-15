import Foundation

// Mirror cycle 608 (macOS): Apple PR #187 daily-driver
// localization ratchet. Newest Apple 3654c92f..7cb45eae
// is one trivial test-compile fix (bindSession agentId,
// Transferable availability) — nothing to mirror — so
// the queued #187 fallback is taken. iOS origin (merge
// b55a251c, head 6b287404, 17f +9747/-1478); Windows
// c607 bc78b0c1 landed it locally. Prior macOS catalog /
// coverage / call-sites / restore / locale-catalog /
// localized-context work (457A/486/572/586) is credited,
// not re-landed; this is the #187 delta: a 13-surface
// daily-driver registry with per-surface coverage, a
// hardcoded ratchet, and an offender scan.
//
// macOS translation, never an iOS copy: mouse+keyboard,
// menu bar, multi-window resizable desktop, macOS
// sandbox. Surfaces live in distinct windows (main,
// auxiliary, Settings, login) plus the app-global menu
// bar; each window carries its own locale context, the
// menu bar follows the key window, login (pre-auth)
// uses the system locale rather than an account locale,
// and the catalog bundle is read-only under sandbox —
// locale packs live in the app container, never written
// into the bundle. Policy only; no call-site rewiring
// is faked. UNVERIFIED-ON-APPLE (no Xcode here).
//
// Defects in #187, NOT copied: claimed-but-unmigrated
// views (LocalChat/Friends claimed, absent from diff);
// 16-vs-14-vs-11 guarded-view counts; localized markers
// counted inside string literals; raw/multiline strings
// breaking comment stripping; scan missing literal
// forms; parity only for extractor-visible keys;
// plural test over/under-constraining; no placeholder
// parity for ordinary keys; capped offender sampling.

enum MacDailyDriverLocalization608 {
    static let shippedLocales = ["en", "fr", "ja"]
    static let minimumCoveragePermille = 950
    static let rtlParents: Set<String> = ["ar", "he", "fa", "ur"]

    enum Surface: String, CaseIterable {
        case localChat, messages, friends, inventory
        case outfits, voiceMixer, minimap, worldMap
        case gridSearch, designPackShells
        case dockedSessionWindow, appShellAndMenuBar, login

        enum WindowKind { case main, auxiliary, settings, menuBar, login }
        var windowKind: WindowKind {
            switch self {
            case .appShellAndMenuBar: return .menuBar
            case .login: return .login
            case .dockedSessionWindow, .voiceMixer,
                 .minimap, .worldMap: return .auxiliary
            case .designPackShells: return .settings
            default: return .main
            }
        }
    }

    struct SurfaceReport: Equatable {
        var surface: Surface
        var claimedMigrated: Bool
        var localizedCalls: Int
        var hardcodedOffenders: [String]
        var unscopedLookups: Int
        var coveragePermille: Int {
            let total = localizedCalls + hardcodedOffenders.count
            if total == 0 { return 0 }
            return localizedCalls * 1000 / total
        }
    }

    struct RegistryAudit: Equatable {
        var missing: [Surface]
        var duplicates: [Surface]
        var claimedButUnmigrated: [Surface]
        var emptySurfaces: [Surface]
        var unscopedSurfaces: [Surface]
        var hardcodedTotal: Int
        var localizedTotal: Int
        var offenders: [String]
        var coveragePermille: Int {
            let total = localizedTotal + hardcodedTotal
            if total == 0 { return 0 }
            return localizedTotal * 1000 / total
        }
        var passes: Bool {
            missing.isEmpty && duplicates.isEmpty
                && claimedButUnmigrated.isEmpty
                && emptySurfaces.isEmpty
                && unscopedSurfaces.isEmpty
                && hardcodedTotal == 0 && localizedTotal > 0
        }
    }

    /// Every one of the 13 surfaces exactly once, each
    /// with >=1 localized call, zero hardcoded, zero
    /// unscoped lookups. A surface claimed migrated but
    /// with no localized call or any hardcoded offender
    /// is named — the #187 headline defect. Offenders
    /// are reported uncapped, sorted.
    static func auditRegistry(
        _ reports: [SurfaceReport]) -> RegistryAudit {
        var counts: [Surface: Int] = [:]
        for r in reports { counts[r.surface, default: 0] += 1 }
        let missing = Surface.allCases.filter { counts[$0] == nil }
        let duplicates = Surface.allCases.filter {
            (counts[$0] ?? 0) > 1
        }
        let claimed = reports.filter {
            $0.claimedMigrated
                && ($0.localizedCalls == 0
                    || !$0.hardcodedOffenders.isEmpty)
        }.map { $0.surface }
        let empty = reports.filter {
            $0.localizedCalls == 0
                && $0.hardcodedOffenders.isEmpty
        }.map { $0.surface }
        let unscoped = reports.filter {
            $0.unscopedLookups > 0
        }.map { $0.surface }
        return RegistryAudit(
            missing: missing, duplicates: duplicates,
            claimedButUnmigrated: claimed,
            emptySurfaces: empty, unscopedSurfaces: unscoped,
            hardcodedTotal: reports.reduce(0) {
                $0 + $1.hardcodedOffenders.count
            },
            localizedTotal: reports.reduce(0) {
                $0 + $1.localizedCalls
            },
            offenders: reports.flatMap {
                $0.hardcodedOffenders
            }.sorted())
    }

    /// Ratchet: hardcoded may only fall, coverage stays
    /// at/above the 950 permille floor and never below
    /// the previous coverage. 0/0 never passes.
    static func ratchetPasses(previousHardcoded: Int,
                              previousCoveragePermille: Int,
                              current: RegistryAudit) -> Bool {
        if current.localizedTotal == 0 { return false }
        if current.hardcodedTotal > previousHardcoded {
            return false
        }
        if current.coveragePermille
            < minimumCoveragePermille { return false }
        return current.coveragePermille
            >= previousCoveragePermille
    }

    // MARK: - Source scan

    struct ScanResult: Equatable {
        var localizedCalls: Int
        var unscopedLookups: Int
        var hardcodedOffenders: [String]
    }

    /// UI constructs whose first string literal is
    /// user-facing copy on macOS (incl. menu-bar and
    /// keyboard-shortcut surfaces: CommandMenu, .help,
    /// .keyboardShortcut is not copy and is excluded).
    static let uiConstructs = [
        "Text", "Button", "Label", "Toggle", "Picker",
        "TextField", "SecureField", "Menu", "CommandMenu",
        "CommandGroup", "Section", "GroupBox", "Tab",
        ".navigationTitle", ".help", ".accessibilityLabel",
        ".accessibilityHint", ".windowTitle",
    ]
    static let localizedMarkers = [
        "macLocalizedString(", "String(localized:",
        "LocalizedStringKey(", "Text(LocalizedStringKey",
    ]
    static let exemptExactTokens: Set<String> = [
        "Linkpoint", "Second Life", "OpenSim", "OK",
        "URL", "UUID", "FPS", "—", "·", "%", "⌘", "⌥",
    ]

    static func isExemptLiteral(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return true }
        if exemptExactTokens.contains(s) { return true }
        if !s.contains(where: { $0.isLetter }) { return true }
        if s.hasPrefix("http://") || s.hasPrefix("https://") {
            return true
        }
        // Dotted catalog keys are references, not copy.
        if isDottedKey(s) { return true }
        return false
    }

    static func isDottedKey(_ s: String) -> Bool {
        if s.contains(" ") || !s.contains(".") { return false }
        return s.allSatisfy {
            $0.isLowercase || $0.isNumber || $0 == "."
                || $0 == "_" || $0 == "-"
        } && !s.hasPrefix(".") && !s.hasSuffix(".")
            && !s.contains("..")
    }

    /// Strip // and /* */ comments while respecting
    /// ordinary, multiline and raw (#"..."#) strings,
    /// so a comment marker inside a literal survives
    /// and code inside a comment is never scanned.
    static func stripComments(_ src: String) -> String {
        let chars = Array(src)
        var out: [Character] = []
        var i = 0
        func peek(_ n: Int) -> Character? {
            i + n < chars.count ? chars[i + n] : nil
        }
        while i < chars.count {
            let c = chars[i]
            if c == "/" && peek(1) == "/" {
                while i < chars.count && chars[i] != "\n" {
                    i += 1
                }
                continue
            }
            if c == "/" && peek(1) == "*" {
                var depth = 1
                i += 2
                while i < chars.count && depth > 0 {
                    if chars[i] == "/" && peek(1) == "*" {
                        depth += 1; i += 2
                    } else if chars[i] == "*"
                                && peek(1) == "/" {
                        depth -= 1; i += 2
                    } else { i += 1 }
                }
                out.append(" ")
                continue
            }
            // Raw string: #+ "..." #+
            if c == "#" {
                var hashes = 0
                var j = i
                while j < chars.count && chars[j] == "#" {
                    hashes += 1; j += 1
                }
                if j < chars.count && chars[j] == "\"" {
                    var k = j + 1
                    while k < chars.count {
                        if chars[k] == "\"" {
                            var h = 0
                            var m = k + 1
                            while m < chars.count
                                    && chars[m] == "#" {
                                h += 1; m += 1
                            }
                            if h >= hashes { k = m; break }
                        }
                        k += 1
                    }
                    out.append(contentsOf: chars[i..<min(k, chars.count)])
                    i = k
                    continue
                }
            }
            if c == "\"" {
                if peek(1) == "\"" && peek(2) == "\"" {
                    var k = i + 3
                    while k + 2 < chars.count
                            && !(chars[k] == "\""
                                 && chars[k + 1] == "\""
                                 && chars[k + 2] == "\"") {
                        k += 1
                    }
                    let end = min(k + 3, chars.count)
                    out.append(contentsOf: chars[i..<end])
                    i = end
                    continue
                }
                var k = i + 1
                while k < chars.count {
                    if chars[k] == "\\" { k += 2; continue }
                    if chars[k] == "\"" || chars[k] == "\n" {
                        break
                    }
                    k += 1
                }
                let end = min(k + 1, chars.count)
                out.append(contentsOf: chars[i..<end])
                i = end
                continue
            }
            out.append(c)
            i += 1
        }
        return String(out)
    }

    /// Blank string-literal contents (quotes kept) so a
    /// localized marker written inside a literal is
    /// never counted as a localized call.
    static func blankLiterals(_ src: String) -> String {
        var out: [Character] = []
        var inString = false
        var prev: Character = " "
        for c in src {
            if c == "\"" && prev != "\\" {
                inString.toggle()
                out.append(c)
            } else if inString && c != "\n" {
                out.append(" ")
            } else {
                out.append(c)
            }
            prev = c
        }
        return String(out)
    }

    static func occurrences(of needle: String,
                            in haystack: String) -> Int {
        if needle.isEmpty { return 0 }
        var count = 0
        var rest = haystack[...]
        while let r = rest.range(of: needle) {
            count += 1
            rest = rest[r.upperBound...]
        }
        return count
    }

    /// Scan one Swift source file. Hardcoded offenders
    /// are UI-construct literals (incl. verbatim:) that
    /// are not exempt; NSLocalizedString without an
    /// explicit table/bundle in the same call is the
    /// banned unscoped form.
    static func scan(source: String) -> ScanResult {
        let stripped = stripComments(source)
        let blanked = blankLiterals(stripped)
        var localized = 0
        for marker in localizedMarkers {
            localized += occurrences(of: marker, in: blanked)
        }
        var unscoped = 0
        var rest = blanked[...]
        while let r = rest.range(of: "NSLocalizedString(") {
            let call = rest[r.upperBound...]
            let tail = call.prefix(
                while: { $0 != ")" }).prefix(160)
            if tail.contains("tableName:")
                || tail.contains("bundle:") {
                localized += 1
            } else {
                unscoped += 1
            }
            rest = rest[r.upperBound...]
        }
        var offenders: [String] = []
        for construct in uiConstructs {
            for form in ["\(construct)(\"",
                         "\(construct)(verbatim: \""] {
                var tail = stripped[...]
                while let r = tail.range(of: form) {
                    let after = tail[r.upperBound...]
                    if let close = after.firstIndex(of: "\"") {
                        let literal = String(
                            after[..<close])
                        if !isExemptLiteral(literal) {
                            offenders.append(literal)
                        }
                        tail = after[after.index(after: close)...]
                    } else { break }
                }
            }
        }
        return ScanResult(localizedCalls: localized,
                          unscopedLookups: unscoped,
                          hardcodedOffenders: offenders.sorted())
    }

    // MARK: - Catalog parity

    struct CatalogEntry: Equatable {
        var key: String
        var values: [String: String]
    }

    static func placeholders(in text: String) -> [String] {
        var found: [String] = []
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            if chars[i] == "%" {
                if i + 1 < chars.count && chars[i + 1] == "%" {
                    i += 2; continue
                }
                var j = i + 1
                var token = "%"
                while j < chars.count
                        && (chars[j].isNumber || chars[j] == "$"
                            || chars[j] == "l" || chars[j] == "h"
                            || chars[j] == ".") {
                    token.append(chars[j]); j += 1
                }
                if j < chars.count
                    && "@diufFeEgGxXoOscC".contains(chars[j]) {
                    token.append(chars[j])
                    found.append(token)
                    i = j + 1
                    continue
                }
            }
            i += 1
        }
        return found.sorted()
    }

    /// Every referenced key registered (not only
    /// extractor-visible ones), keys dotted and
    /// duplicate-free, non-empty en/fr/ja (plus any
    /// extra registered locale) with placeholder parity
    /// against en for ordinary keys too.
    static func catalogIssues(
        entries: [CatalogEntry],
        referencedKeys: [String]) -> [String] {
        var issues: [String] = []
        var seen: Set<String> = []
        for e in entries {
            if !isDottedKey(e.key) {
                issues.append("bad-key:\(e.key)")
            }
            if seen.contains(e.key) {
                issues.append("duplicate:\(e.key)")
            }
            seen.insert(e.key)
            let locales = Set(shippedLocales)
                .union(e.values.keys)
            for locale in locales.sorted() {
                let v = e.values[locale] ?? ""
                if v.trimmingCharacters(
                    in: .whitespaces).isEmpty {
                    issues.append("empty:\(e.key):\(locale)")
                } else if locale != "en",
                          let en = e.values["en"],
                          placeholders(in: v)
                            != placeholders(in: en) {
                    issues.append(
                        "placeholders:\(e.key):\(locale)")
                }
            }
        }
        for key in referencedKeys where !seen.contains(key) {
            issues.append("unregistered:\(key)")
        }
        return issues.sorted()
    }

    /// Full per-locale CLDR categories for shipped
    /// locales, count placeholder in every form —
    /// neither the %lld-only nor one/other-only test.
    static func requiredPluralCategories(
        locale: String) -> [String] {
        switch parentLocale(locale) {
        case "ja": return ["other"]
        case "fr": return ["many", "one", "other"]
        default: return ["one", "other"]
        }
    }

    static func pluralIssues(
        key: String,
        forms: [String: [String: String]]) -> [String] {
        var issues: [String] = []
        for locale in shippedLocales {
            let byCategory = forms[locale] ?? [:]
            for category in requiredPluralCategories(
                locale: locale) {
                let text = byCategory[category] ?? ""
                if text.isEmpty {
                    issues.append(
                        "plural-missing:\(key):\(locale):\(category)")
                } else if placeholders(in: text).isEmpty {
                    issues.append(
                        "plural-no-count:\(key):\(locale):\(category)")
                }
            }
        }
        return issues.sorted()
    }

    // MARK: - Locale resolution / windows

    static func parentLocale(_ locale: String) -> String {
        let normalized = locale.replacingOccurrences(
            of: "_", with: "-")
        return normalized.split(separator: "-").first
            .map(String.init) ?? normalized
    }

    static func isRTL(locale: String) -> Bool {
        rtlParents.contains(parentLocale(locale))
    }

    /// Exact -> parent -> en; never returns the key.
    static func resolve(entry: CatalogEntry,
                        locale: String) -> String? {
        if let v = entry.values[locale], !v.isEmpty {
            return v
        }
        let parent = parentLocale(locale)
        if let v = entry.values[parent], !v.isEmpty {
            return v
        }
        if let v = entry.values["en"], !v.isEmpty {
            return v
        }
        return nil
    }

    /// macOS window locale rule: menu bar follows the
    /// key window, login uses system locale pre-auth,
    /// every other window keeps its own context even
    /// when it is not key (resizable multi-window).
    static func effectiveLocale(
        surface: Surface, windowLocale: String,
        keyWindowLocale: String, systemLocale: String,
        accountLocale: String?) -> String {
        switch surface.windowKind {
        case .menuBar: return keyWindowLocale
        case .login: return systemLocale
        case .main, .auxiliary, .settings:
            return windowLocale.isEmpty
                ? (accountLocale ?? systemLocale)
                : windowLocale
        }
    }

    /// Sandbox: catalog reads from the bundle, writes
    /// (locale packs, caches) only in the container.
    static func mayWriteCatalog(
        location: String) -> Bool {
        location == "appContainer"
    }
}

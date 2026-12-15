// Mirror cycle 599 (macOS) — canonical string-catalog
// ordering guardrail. Android PR #773, merge b91e7bcd
// "Enforce canonical string sorting and split top 4
// Kotlin hub files" (115 files, +38776/-37012).
//
// Residue audit: the hub splits (ViewerHost /
// MoreScreens / LoginScreen / Prefs) are signature-
// preserving moves with lazy delegation wrappers — no
// behaviour to mirror. The HUD pref keys were only
// moved inside PrefsKeyRegistry (already registered);
// the it/ru world_planet_leave* translations already
// existed at the PR base; the claimed AndroidManifest
// dedup, MapScreen snapshotAgentZ change, and
// ViewerHostShoppingUnpackerController are not in the
// diff at all. The one genuine behavioural residue is
// the guardrail: deterministic alphabetical key order
// in every string catalog, dynamic catalog discovery
// instead of a hardcoded file list, and a check that
// fails CI / pre-commit when order drifts.
//
// macOS translation (mouse+keyboard, multi-window
// resizable, menu bar, sandbox/file conventions;
// Swift+SwiftUI, Filament/Metal; never an iOS copy):
// the catalog is the single bundled
// Localizable.xcstrings (plus any sibling .xcstrings
// discovered dynamically in the app bundle's
// Resources — sandbox-safe, read-only, never written
// in place), keys ordered by Unicode scalar so the
// result does not depend on locale collation, plural
// variations tagged like Android <plurals>. The audit
// is per-bundle and shared by every window, never
// re-run or multiplied per window; its summary is a
// menu-bar status label. Credited untouched:
// MacLocaleCatalog586 (per-locale completeness) and
// MacLocalizationPolicy (duplicate kind:key ids,
// plural completeness) — neither enforces key order
// or discovers catalog files; that was the gap. The
// live catalog at landing is already canonical
// (1,889 keys, en complete, fr/ja 348 each), so this
// lands the contract, not a re-sort.
//
// Defects not copied: Android --check only tests
// order, so a catalog carrying section comments or
// blank lines passes --check yet --fix silently
// deletes them (check and fix disagree) — here
// isCanonical requires the exact canonical sequence,
// duplicates included. Android discovery accepts any
// strings*.xml (backups included) under any values*
// directory (values-night included) — here discovery
// is exact .xcstrings suffix, bare file names only,
// hidden files excluded. Android's source-scanning
// tests omit NoticesScreen.kt and
// PrefsNotificationMigration.kt from their scans —
// discovery here has no hand-maintained file list to
// drift. UNVERIFIED-ON-APPLE.

import Foundation

enum MacStringCatalogOrder599 {
    /// One catalog entry: xcstrings key plus kind.
    /// `variations` localizations are `.plural`, plain
    /// `stringUnit` localizations are `.string`,
    /// mirroring Android <string> vs <plurals>.
    enum Kind: String, Equatable {
        case string
        case plural
    }

    struct Entry: Equatable {
        let key: String
        let kind: Kind
        init(_ key: String, _ kind: Kind = .string) {
            self.key = key
            self.kind = kind
        }
        var id: String { "\(kind.rawValue):\(key)" }
    }

    /// The catalog that must always be present in the
    /// bundle, mirroring Android's strings.xml assert.
    static let requiredCatalog = "Localizable.xcstrings"

    /// Unicode-scalar lexicographic order: deterministic
    /// on every Mac regardless of locale collation,
    /// matching the byte order Xcode writes.
    static func precedes(_ a: Entry, _ b: Entry) -> Bool {
        let aScalars = Array(a.key.unicodeScalars)
        let bScalars = Array(b.key.unicodeScalars)
        for i in 0..<min(aScalars.count, bScalars.count)
        where aScalars[i] != bScalars[i] {
            return aScalars[i] < bScalars[i]
        }
        if aScalars.count != bScalars.count {
            return aScalars.count < bScalars.count
        }
        return a.kind.rawValue < b.kind.rawValue
    }

    /// Adjacent inversions, Android violation format:
    /// "kind:key after kind:prevKey".
    static func outOfOrder(_ entries: [Entry]) -> [String] {
        var violations: [String] = []
        guard entries.count > 1 else { return violations }
        for i in 1..<entries.count
        where precedes(entries[i], entries[i - 1]) {
            violations.append(
                "\(entries[i].id) after \(entries[i - 1].id)")
        }
        return violations
    }

    /// Duplicate kind:key ids, sorted. Android's sorter
    /// never checks these; its test suite does.
    static func duplicates(_ entries: [Entry]) -> [String] {
        var seen: Set<String> = []
        var dupes: Set<String> = []
        for entry in entries {
            if !seen.insert(entry.id).inserted {
                dupes.insert(entry.id)
            }
        }
        return dupes.sorted()
    }

    /// The canonical sequence a fix would write.
    static func canonicalOrder(_ entries: [Entry]) -> [Entry] {
        entries.sorted(by: precedes)
    }

    /// Check and fix agree: canonical means the exact
    /// canonical sequence with no duplicates — not
    /// merely "no adjacent inversion".
    static func isCanonical(_ entries: [Entry]) -> Bool {
        duplicates(entries).isEmpty
            && entries == canonicalOrder(entries)
    }

    /// Dynamic discovery over bare bundle file names:
    /// exact .xcstrings suffix, hidden files and path
    /// separators excluded, sorted deterministically.
    /// Returns nil when the required catalog is absent.
    static func discoverCatalogs(
        fileNames: [String]) -> [String]? {
        let found = fileNames.filter { name in
            name.hasSuffix(".xcstrings")
                && !name.hasPrefix(".")
                && !name.contains("/")
                && name.count > ".xcstrings".count
        }.sorted()
        guard found.contains(requiredCatalog) else {
            return nil
        }
        return found
    }

    /// Whole-bundle audit: discovery plus per-catalog
    /// order, violations sorted for stable reporting.
    /// Shared by all windows; run once per bundle.
    static func audit(
        fileNames: [String],
        entriesByCatalog: [String: [Entry]]) -> [String] {
        guard let catalogs = discoverCatalogs(
            fileNames: fileNames) else {
            return ["catalog-missing:\(requiredCatalog)"]
        }
        var violations: [String] = []
        for catalog in catalogs {
            let entries = entriesByCatalog[catalog] ?? []
            for dupe in duplicates(entries) {
                violations.append(
                    "duplicate:\(catalog):\(dupe)")
            }
            for inversion in outOfOrder(entries) {
                violations.append(
                    "out-of-order:\(catalog):\(inversion)")
            }
        }
        return violations.sorted()
    }

    /// Menu-bar status label for the audit outcome.
    static func menuLabel(
        violations: [String], keyCount: Int) -> String {
        if violations.isEmpty {
            return "String catalog: canonical "
                + "(\(keyCount) keys)"
        }
        return "String catalog: \(violations.count) "
            + "ordering issue(s) — see "
            + requiredCatalog
    }
}

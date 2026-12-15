// Golden checks for mirror cycle 599 (Android PR
// #773 canonical string sorting, b91e7bcd). Pure data
// + self-check; mirrored by the python replica run
// at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacStringCatalogOrder599TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacStringCatalogOrder599
        typealias E = P.Entry

        // Android test values: sorted triple passes,
        // reversed pair reports the exact violation.
        let sorted = [E("a_first"), E("m_items", .plural),
                      E("z_last")]
        check(P.outOfOrder(sorted).isEmpty, "sorted-ok")
        check(P.isCanonical(sorted), "sorted-canonical")
        let unsorted = [E("z_last"), E("a_first")]
        check(P.outOfOrder(unsorted)
              == ["string:a_first after string:z_last"],
              "unsorted-violation")
        check(!P.isCanonical(unsorted), "unsorted-not-canonical")
        check(P.canonicalOrder(unsorted)
              == [E("a_first"), E("z_last")], "canonical-fix")

        // Same key, kind breaks the tie (Android
        // (name, tag) order): plural before string.
        check(P.precedes(E("k", .plural), E("k", .string)),
              "kind-tiebreak")
        check(P.outOfOrder([E("k", .string), E("k", .plural)])
              == ["plural:k after string:k"], "kind-inversion")

        // Prefix keys and scalar (not locale) order:
        // uppercase sorts before lowercase.
        check(P.precedes(E("Leave"), E("Leave world?")),
              "prefix-order")
        check(P.precedes(E("Zebra"), E("apple")),
              "scalar-case-order")
        check(P.outOfOrder([]).isEmpty
              && P.isCanonical([]), "empty-ok")
        check(P.isCanonical([E("only")]), "single-ok")

        // Duplicates fail canonical even when ordered
        // (Android sorter defect not copied).
        let dupes = [E("a"), E("a"), E("b")]
        check(P.duplicates(dupes) == ["string:a"], "dupe-found")
        check(P.outOfOrder(dupes).isEmpty, "dupe-ordered")
        check(!P.isCanonical(dupes), "dupe-not-canonical")

        // Dynamic discovery: exact suffix, sorted,
        // required catalog enforced, hidden/backup/
        // path names excluded (Android defect).
        check(P.discoverCatalogs(fileNames: [
            "Localizable.xcstrings", "Info.plist",
            "Menu.xcstrings", ".hidden.xcstrings",
            "strings.xml", "sub/Other.xcstrings",
            ".xcstrings",
        ]) == ["Localizable.xcstrings", "Menu.xcstrings"],
              "discovery")
        check(P.discoverCatalogs(
            fileNames: ["Menu.xcstrings"]) == nil,
              "discovery-missing-required")

        // Whole-bundle audit, sorted violations.
        let clean = P.audit(
            fileNames: ["Localizable.xcstrings"],
            entriesByCatalog: [
                "Localizable.xcstrings": sorted])
        check(clean.isEmpty, "audit-clean")
        let dirty = P.audit(
            fileNames: ["Localizable.xcstrings"],
            entriesByCatalog: [
                "Localizable.xcstrings": dupes + unsorted])
        check(dirty == [
            "duplicate:Localizable.xcstrings:string:a",
            "out-of-order:Localizable.xcstrings:"
                + "string:a_first after string:z_last",
        ], "audit-dirty")
        check(P.audit(fileNames: [],
                      entriesByCatalog: [:])
              == ["catalog-missing:Localizable.xcstrings"],
              "audit-missing")

        // Menu-bar labels.
        check(P.menuLabel(violations: [], keyCount: 1889)
              == "String catalog: canonical (1889 keys)",
              "menu-clean")
        check(P.menuLabel(violations: dirty, keyCount: 5)
              .contains("2 ordering issue(s)"), "menu-dirty")
        return failed
    }
}

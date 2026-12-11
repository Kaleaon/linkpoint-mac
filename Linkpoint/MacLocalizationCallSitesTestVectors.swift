import Foundation

// Mirror cycle 458 / 457B (macOS): call-site extraction manifest,
// coverage guardrail, menu-bar titles, plural + String(localized:)
// wiring vectors. Apple proof pending, UNVERIFIED-ON-APPLE.

enum MacLocalizationCallSitesTestVectors {
    static func pinnedVectors458() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias C = MacLocalizationCallSites

        // Scan manifest pinned to the 458 extraction.
        check("scannedTotal",
              C.sitesByKind.reduce(0) { $0 + $1.count }
              == C.scannedCallSites && C.scannedCallSites == 1817)
        check("siteAccounting",
              C.nonExemptLiteralSites + C.exemptSites
              + C.remainingHardcodedSites == C.scannedCallSites)
        check("catalogGrowth",
              C.catalogKeysBefore == 357
              && C.catalogKeysAfter == C.catalogKeysBefore
              + C.extractedUniqueKeys + C.pluralCatalogKeys
              && C.catalogKeysAfter == 1858)
        check("interpolatedSubset",
              C.interpolatedKeys == 170
              && C.interpolatedKeys < C.extractedUniqueKeys)

        // Coverage guardrail: >= 95% after, far below before.
        check("coverageAfter", C.meetsCoverageTarget
              && C.coverage > 0.999 && C.coverage < 1.0)
        check("coverageBeforeBelowFloor",
              !MacLocalizationPolicy.meetsCoverageTarget(
                  localized: C.macLocalizedStringCalls,
                  hardcoded: C.nonExemptLiteralSites))
        check("localizedSites", C.localizedSites == 1752)

        // Menu-bar surface (macOS parameters, not iOS copy).
        check("menuTitles",
              C.menuTitles.count == 11
              && C.menuTitles.contains("Teleport")
              && !C.menuTitles.contains("MCP"))
        check("menuKindCount",
              C.sitesByKind.first { $0.kind == "CommandMenu" }?.count
              == 12)

        // Plural wiring over 457A pinned entries.
        check("pluralOne",
              C.plural(key: "social.chat.group_notice_count",
                       count: 1) == "1 notice")
        check("pluralOther",
              C.plural(key: "social.chat.group_notice_count",
                       count: 3) == "3 notices")
        check("pluralZeroIsOther",
              C.plural(key: "world.gesture.step_count",
                       count: 0) == "0 steps")
        check("pluralMacWording",
              C.plural(key: "world.gestures.active_subtitle",
                       count: 2)
              == "2 active · click play to use a gesture in-world")
        check("pluralUnknownKeyVisible",
              C.plural(key: "no.such.key", count: 1) == "no.such.key")
        check("pluralCatalogCount",
              C.pluralCatalogKeys
              == MacLocalizationPolicy.pinnedPlurals.count)

        // Pseudo-locale QA keeps specifiers, brackets the value.
        let pseudo = MacLocalizationPolicy.pseudoLocalized("Settings")
        check("pseudoBracketed",
              pseudo.hasPrefix("[") && pseudo.hasSuffix("]"))
        check("pseudoSpecifierKept",
              MacLocalizationPolicy.pseudoLocalized("%@ notices")
              .contains("%@"))

        return failures
    }
}

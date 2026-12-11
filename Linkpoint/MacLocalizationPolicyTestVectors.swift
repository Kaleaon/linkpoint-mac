import Foundation

// Mirror cycle 457A (macOS): Android PR #115 localization catalog /
// coverage guardrail / plurals-format-fallback vectors (feature
// 18899931). Call-site rewiring is 457B. Apple proof pending,
// UNVERIFIED-ON-APPLE.

enum MacLocalizationPolicyTestVectors {
    static func pinnedVectors457A() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacLocalizationPolicy

        // Domain inventory pinned to PR #115 exactly.
        check("domainFiles",
              MacLocalizationDomain.allCases.map(\.androidFile)
              == ["strings_shell.xml", "strings_world.xml",
                  "strings_settings.xml", "strings_social.xml",
                  "strings_commerce.xml"])
        check("domainCounts",
              MacLocalizationDomain.shell.androidStringCount == 226
              && MacLocalizationDomain.world.androidStringCount == 154
              && MacLocalizationDomain.settings.androidStringCount == 159
              && MacLocalizationDomain.social.androidStringCount == 157
              && MacLocalizationDomain.commerce.androidStringCount == 58)
        check("domainTotals",
              MacLocalizationDomain.androidTotalStrings == 754
              && MacLocalizationDomain.androidTotalPlurals == 8)
        check("existingMacCatalog",
              P.existingMacCatalogKeys == 357
              && P.existingCoreKeys + P.existingMacSupplementKeys == 357
              && P.shippedLocales == ["en", "fr", "ja"])

        // Plurals: 8 pinned, both forms, guardrail-clean.
        check("pluralCount", P.pinnedPlurals.count == 8)
        check("pluralIssuesClean", P.pluralIssues(P.pinnedPlurals).isEmpty)
        check("pluralQuantity",
              P.quantity(forCount: 1) == .one
              && P.quantity(forCount: 0) == .other
              && P.quantity(forCount: 2) == .other
              && P.quantity(forCount: -1) == .other)
        let notices = P.pinnedPlurals[1]
        check("pluralText",
              notices.text(forCount: 1) == "%1$d notice"
              && notices.text(forCount: 3) == "%1$d notices")
        check("pluralMacWording",
              P.pinnedPlurals[4].one.contains("click play")
              && !P.pinnedPlurals.contains { $0.one.contains("tap") })
        check("pluralIssueDetection",
              P.pluralIssues([MacPluralEntry(key: "x", domain: .shell,
                                             one: "", other: "%d things")])
              == ["x:missing-one", "x:unnumbered-format"])

        // Format policy: positional only, %% escape, visible gaps.
        check("positionalArgs",
              P.positionalArguments(in: "%2$s of %1$d (%%)").map(\.index) == [2, 1]
              && P.positionalArguments(in: "plain").isEmpty)
        check("unnumberedBan",
              P.hasUnnumberedFormatSpecifier("%s left")
              && P.hasUnnumberedFormatSpecifier("%d left")
              && !P.hasUnnumberedFormatSpecifier("%1$s left")
              && !P.hasUnnumberedFormatSpecifier("100%%"))
        check("formatSubstitution",
              P.format("%2$s: %1$d%%", args: ["50", "Charge"]) == "Charge: 50%")
        check("formatMissingArgVisible",
              P.format("%1$s %2$s", args: ["only"]) == "only %2$s")
        check("formatExtraArgsIgnored",
              P.format("%1$s", args: ["a", "b"]) == "a")

        // Fallback: exact -> parent -> English -> key itself.
        let catalog = ["greet": ["en": "Hello", "fr": "Bonjour"],
                       "bye": ["fr": "Au revoir"]]
        check("fallbackExact",
              P.resolve(key: "greet", locale: "fr", catalog: catalog) == "Bonjour")
        check("fallbackParent",
              P.resolve(key: "greet", locale: "fr-CA", catalog: catalog) == "Bonjour")
        check("fallbackEnglish",
              P.resolve(key: "greet", locale: "ja", catalog: catalog) == "Hello")
        check("fallbackKeyVisible",
              P.resolve(key: "bye", locale: "ja", catalog: catalog) == "bye"
              && P.resolve(key: "nope", locale: "en", catalog: catalog) == "nope")

        // Pseudo-locale: bracketed/accented/padded, specifiers intact.
        let pseudo = P.pseudoLocalized("Open %1$s now")
        check("pseudoLocale",
              P.pseudoLocaleCode == "en-XA"
              && pseudo.hasPrefix("[Ópén %1$s nów ")
              && pseudo.hasSuffix("]") && pseudo.count > "Open %1$s now".count)

        // Coverage guardrail: >= 95%, exemptions as Android.
        check("coverageFloor",
              P.minimumCoverage == 0.95
              && P.meetsCoverageTarget(localized: 95, hardcoded: 5)
              && !P.meetsCoverageTarget(localized: 94, hardcoded: 6)
              && !P.meetsCoverageTarget(localized: 0, hardcoded: 0))
        check("exemptLiterals",
              !P.isNonExemptEnglishLiteral("FPS")
              && !P.isNonExemptEnglishLiteral("L$")
              && !P.isNonExemptEnglishLiteral("360°")
              && !P.isNonExemptEnglishLiteral("\\(count) m")
              && !P.isNonExemptEnglishLiteral(""))
        check("nonExemptLiterals",
              P.isNonExemptEnglishLiteral("Open inventory")
              && P.isNonExemptEnglishLiteral("\\(name) is online"))

        // Duplicate-free catalog rule.
        check("duplicates",
              P.duplicateIds([("string", "a"), ("plurals", "a"),
                              ("string", "b"), ("string", "a")])
              == ["string:a"]
              && P.duplicateIds([("string", "a"), ("string", "b")]).isEmpty)

        return failures
    }
}

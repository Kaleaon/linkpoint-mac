// Golden checks for mirror cycle 608 (Apple PR #187
// daily-driver localization ratchet, macOS parameters).
// Pure data + self-check; mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacDailyDriverLocalization608TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias L = MacDailyDriverLocalization608

        func cleanReports() -> [L.SurfaceReport] {
            L.Surface.allCases.map {
                L.SurfaceReport(
                    surface: $0, claimedMigrated: true,
                    localizedCalls: 4,
                    hardcodedOffenders: [],
                    unscopedLookups: 0)
            }
        }

        // Registry: 13 surfaces, clean passes.
        check(L.Surface.allCases.count == 13, "surfaces-13")
        let clean = L.auditRegistry(cleanReports())
        check(clean.passes, "registry-clean")
        check(clean.localizedTotal == 52, "registry-total")
        check(clean.coveragePermille == 1000, "registry-cov")
        check(!L.auditRegistry([]).passes, "registry-empty")
        check(L.auditRegistry([]).missing.count == 13,
              "registry-empty-missing")

        // Claimed-but-unmigrated is named (the #187 defect).
        var claimed = cleanReports()
        claimed[0].localizedCalls = 0
        claimed[1].hardcodedOffenders = ["Hello"]
        let claimedAudit = L.auditRegistry(claimed)
        check(claimedAudit.claimedButUnmigrated
              == [.localChat, .messages], "claimed-named")
        check(!claimedAudit.passes, "claimed-fails")
        check(claimedAudit.offenders == ["Hello"],
              "offenders-uncapped")

        // Duplicate / missing / unscoped.
        var dup = cleanReports()
        dup.append(dup[0])
        check(L.auditRegistry(dup).duplicates == [.localChat],
              "duplicate-named")
        var unscoped = cleanReports()
        unscoped[2].unscopedLookups = 1
        check(L.auditRegistry(unscoped).unscopedSurfaces
              == [.friends], "unscoped-named")

        // Ratchet: fall ok, rise no, floor, 0/0.
        check(L.ratchetPasses(previousHardcoded: 3,
                              previousCoveragePermille: 950,
                              current: clean), "ratchet-ok")
        var worse = cleanReports()
        worse[0].hardcodedOffenders = ["A", "B"]
        worse[0].localizedCalls = 100
        check(!L.ratchetPasses(
                previousHardcoded: 1,
                previousCoveragePermille: 950,
                current: L.auditRegistry(worse)),
              "ratchet-rise-no")
        check(!L.ratchetPasses(
                previousHardcoded: 0,
                previousCoveragePermille: 0,
                current: L.auditRegistry([])),
              "ratchet-zero-no")

        // Scan: markers in literals/comments never count.
        let src = """
        // Text("comment copy") macLocalizedString("x.y")
        let a = Text(macLocalizedString("chat.title"))
        let b = Text("Send message")
        let c = Text("String(localized: fake)")
        let d = Button(verbatim: "Quit now") {}
        let e = Text("Linkpoint")
        let f = NSLocalizedString("k", comment: "")
        let g = NSLocalizedString("k", tableName: "Main",
                                  comment: "")
        /* Text("block copy") */
        let h = Text("chat.title")
        """
        let scan = L.scan(source: src)
        check(scan.localizedCalls == 2, "scan-localized")
        check(scan.unscopedLookups == 1, "scan-unscoped")
        check(scan.hardcodedOffenders
              == ["Quit now", "Send message",
                  "String(localized: fake)"],
              "scan-offenders")

        // Raw / multiline strings survive stripping.
        let raw = "let s = #\"// not comment\"#\n"
            + "let t = Text(\"Real copy\")"
        check(L.scan(source: raw).hardcodedOffenders
              == ["Real copy"], "scan-raw-string")
        check(L.isExemptLiteral("https://example.org"),
              "exempt-url")
        check(!L.isExemptLiteral("Hello there"),
              "exempt-copy-no")

        // Catalog parity incl. ordinary placeholders.
        let good = L.CatalogEntry(
            key: "chat.send",
            values: ["en": "Send %@", "fr": "Envoyer %@",
                     "ja": "%@ を送信"])
        check(L.catalogIssues(entries: [good],
                              referencedKeys: ["chat.send"])
              .isEmpty, "catalog-good")
        let bad = L.CatalogEntry(
            key: "chat.send",
            values: ["en": "Send %@", "fr": "Envoyer"])
        check(L.catalogIssues(entries: [bad],
                              referencedKeys: ["chat.missing"])
              == ["empty:chat.send:ja",
                  "placeholders:chat.send:fr",
                  "unregistered:chat.missing"],
              "catalog-bad")
        check(L.placeholders(in: "%1$@ has %lld %%")
              == ["%1$@", "%lld"], "placeholders")

        // Plurals: full CLDR categories per locale.
        check(L.requiredPluralCategories(locale: "fr-CA")
              == ["many", "one", "other"], "plural-fr")
        check(L.requiredPluralCategories(locale: "ja")
              == ["other"], "plural-ja")
        let forms: [String: [String: String]] = [
            "en": ["one": "%lld item",
                   "other": "%lld items"],
            "fr": ["one": "%lld élément",
                   "many": "%lld éléments",
                   "other": "%lld éléments"],
            "ja": ["other": "%lld 件"],
        ]
        check(L.pluralIssues(key: "inv.count",
                             forms: forms).isEmpty,
              "plural-good")
        var short = forms
        short["fr"] = ["one": "élément", "other": "%lld"]
        check(L.pluralIssues(key: "inv.count", forms: short)
              == ["plural-missing:inv.count:fr:many",
                  "plural-no-count:inv.count:fr:one"],
              "plural-bad")

        // Resolution exact -> parent -> en, never key.
        let entry = L.CatalogEntry(
            key: "a.b",
            values: ["en": "Hello", "fr": "Bonjour"])
        check(L.resolve(entry: entry, locale: "fr-CA")
              == "Bonjour", "resolve-parent")
        check(L.resolve(entry: entry, locale: "de-DE")
              == "Hello", "resolve-en")
        check(L.resolve(
                entry: L.CatalogEntry(key: "a.b", values: [:]),
                locale: "fr") == nil, "resolve-never-key")
        check(L.isRTL(locale: "ar-EG"), "rtl-ar")
        check(!L.isRTL(locale: "fr"), "rtl-fr-no")

        // macOS window rules.
        check(L.effectiveLocale(
                surface: .appShellAndMenuBar,
                windowLocale: "fr", keyWindowLocale: "ja",
                systemLocale: "en", accountLocale: "fr")
              == "ja", "menu-follows-key")
        check(L.effectiveLocale(
                surface: .login, windowLocale: "fr",
                keyWindowLocale: "ja", systemLocale: "en",
                accountLocale: "fr") == "en",
              "login-system")
        check(L.effectiveLocale(
                surface: .inventory, windowLocale: "fr",
                keyWindowLocale: "ja", systemLocale: "en",
                accountLocale: "ja") == "fr",
              "aux-window-own")
        check(L.Surface.login.windowKind == .login,
              "kind-login")
        check(!L.mayWriteCatalog(location: "bundle"),
              "sandbox-bundle-ro")
        check(L.mayWriteCatalog(location: "appContainer"),
              "sandbox-container")
        return failed
    }
}

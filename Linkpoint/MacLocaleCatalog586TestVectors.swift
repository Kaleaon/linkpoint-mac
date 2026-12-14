// Golden checks for mirror cycle 586 (Android PR #649
// 11-language catalog / BCP-47 alignment / parity gate).
// Pure data + self-check; mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacLocaleCatalog586TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias C = MacLocaleCatalog586

        // Catalog verbatim.
        check(C.all.count == 11, "catalog-count")
        check(C.nonEnglish.count == 10, "catalog-nonenglish")
        check(C.all.map { $0.tag } == ["en", "es", "fr", "de", "it",
                                       "pt-BR", "ru", "ja", "ko",
                                       "zh-CN", "ar"], "catalog-order")
        check(C.entry(forTag: "it")?.nativeName == "Italiano"
              && C.entry(forTag: "it")?.shortCode == "IT", "catalog-it")
        check(C.entry(forTag: "ru")?.nativeName == "Русский"
              && C.entry(forTag: "ru")?.shortCode == "RU", "catalog-ru")
        check(C.entry(forTag: "zh-CN")?.lprojName == "zh-Hans",
              "catalog-zh-lproj")
        check(C.entry(forTag: "pt-BR")?.lprojName == "pt-BR",
              "catalog-pt-lproj")
        check(C.entry(forTag: "ar")?.isRTL == true
              && C.entry(forTag: "en")?.isRTL == false, "catalog-rtl")
        check(C.entry(forTag: "it")?.pluralCategories
              == ["one", "many", "other"], "plural-it")
        check(C.entry(forTag: "ru")?.pluralCategories
              == ["one", "few", "many", "other"], "plural-ru")
        check(C.androidReferenceStringCount == 2_747
              && C.androidReferencePluralCount == 60, "android-counts")

        // Legacy migration, never reset to English.
        check(C.normalize("pt") == .supported("pt-BR"), "legacy-pt")
        check(C.normalize("pt_BR") == .supported("pt-BR"), "legacy-pt-br")
        check(C.normalize("zh-Hans") == .supported("zh-CN"), "legacy-hans")
        check(C.normalize("zh-Hans-CN") == .supported("zh-CN"),
              "legacy-hans-cn")
        check(C.normalize(" PT-br ") == .supported("pt-BR"), "norm-case")
        check(C.normalize("") == .systemDefault
              && C.normalize(nil) == .systemDefault, "norm-system")
        check(C.normalize("es-MX") == .supported("es"), "norm-regional")
        check(C.normalize("fr-CA") == .supported("fr"), "norm-fr-ca")
        // Defects not copied: no silent relabel / script swap.
        check(C.normalize("pt-PT") == .unsupported("pt-PT"), "no-pt-pt")
        check(C.normalize("zh-TW") == .unsupported("zh-TW"), "no-zh-tw")
        check(C.normalize("zh-Hant") == .unsupported("zh-Hant"),
              "no-zh-hant")
        check(C.normalize("xx") == .unsupported("xx"), "no-unknown")

        // Resolution: choice > system list > English.
        check(C.resolveActive(selectedTag: "ru",
                              systemPreferred: ["fr"]).tag == "ru",
              "resolve-choice")
        check(C.resolveActive(selectedTag: "",
                              systemPreferred: ["pt-PT", "it"]).tag == "it",
              "resolve-system-list")
        check(C.resolveActive(selectedTag: "xx",
                              systemPreferred: ["xx"]).tag == "en",
              "resolve-fallback")
        check(C.pillCode(selectedTag: "zh-Hans",
                         systemPreferred: []) == "ZH", "pill-legacy")
        check(C.isRTL(selectedTag: "ar-EG", systemPreferred: []),
              "rtl-regional")

        // Picker search: native, English, diacritic-folded.
        check(C.filter(query: "Русский", systemDefaultLabel: "System",
                       systemPreferred: ["en"]).matches
              .map { $0.tag } == ["ru"], "search-native-ru")
        check(C.filter(query: "italian", systemDefaultLabel: "System",
                       systemPreferred: ["en"]).matches
              .map { $0.tag } == ["it"], "search-english-it")
        check(C.filter(query: "espanol", systemDefaultLabel: "System",
                       systemPreferred: ["en"]).matches
              .map { $0.tag } == ["es"], "search-diacritic")
        let allFilter = C.filter(query: "", systemDefaultLabel: "System",
                                 systemPreferred: ["en"])
        check(allFilter.includeSystemDefault
              && allFilter.matches.count == 11, "search-empty")

        // Placeholders, both spellings; %% is literal.
        check(C.placeholders(in: "%1$s has %2$d") == ["%1$s", "%2$d"],
              "ph-android")
        check(C.placeholders(in: "%1$@ has %2$lld") == ["%1$@", "%2$lld"],
              "ph-apple")
        check(C.placeholders(in: "100%% done") == [], "ph-literal")

        // Allowlist parse, incl. shared Android sections.
        let allow = C.Allowlist.parse("""
            # audited
            [global]
            brand_name
            [values-it]
            menu_label
            [zh-Hans.lproj]
            cognate_key
            """)
        check(allow.global == ["brand_name"], "allow-global")
        check(allow.perLocale["it"] == ["menu_label"], "allow-it")
        check(allow.perLocale["zh-CN"] == ["cognate_key"], "allow-zh")

        // Parity gate: clean packs pass; copied English fails
        // (the PR's negative test), as do missing keys,
        // placeholder drift, wrong CLDR sets, dir mismatch.
        let reference = C.Catalog(
            tag: "en",
            strings: ["hello": "Hello %1$s", "brand_name": "Linkpoint"],
            plurals: ["items": ["one": "%1$d item",
                                "other": "%1$d items"]])
        func pack(_ tag: String, hello: String,
                  categories: [String]) -> C.Catalog {
            var items: [String: String] = [:]
            for category in categories {
                items[category] = "%1$d oggetti-\(category)"
            }
            return C.Catalog(tag: tag,
                             strings: ["hello": hello,
                                       "brand_name": "Linkpoint"],
                             plurals: ["items": items])
        }
        let dirs = C.all.map { $0.lprojName }
        var clean: [C.Catalog] = []
        for entry in C.nonEnglish {
            clean.append(pack(entry.tag, hello: "Ciao %1$s",
                              categories: entry.pluralCategories
                                  ?? ["other"]))
        }
        check(C.validate(reference: reference, locales: clean,
                         lprojNames: dirs, allowlist: allow) == [],
              "gate-clean")

        var copied = clean
        copied[4] = pack("it", hello: " HELLO %1$s ",
                         categories: ["one", "many", "other"])
        check(C.validate(reference: reference, locales: copied,
                         lprojNames: dirs, allowlist: allow)
              == ["passthrough:it:hello"], "gate-negative")

        var broken = clean
        broken[6] = C.Catalog(tag: "ru", strings: ["hello": "Привет"],
                              plurals: ["items": ["one": "%1$d",
                                                  "other": "%1$d"]])
        let brokenResult = C.validate(reference: reference,
                                      locales: broken,
                                      lprojNames: dirs.dropLast()
                                          .map { $0 },
                                      allowlist: allow)
        check(brokenResult.contains("string-missing:ru:brand_name"),
              "gate-missing-key")
        check(brokenResult.contains("placeholder:ru:hello"),
              "gate-placeholder")
        check(brokenResult.contains("plural-categories:ru:items"),
              "gate-cldr-ru")
        check(brokenResult.contains("dir-missing:ar.lproj"),
              "gate-dir")
        check(brokenResult == brokenResult.sorted(), "gate-sorted")

        // macOS presentation + honest region claim.
        let pres = C.presentation(selectedTag: "ar",
                                  systemPreferred: ["en"])
        check(pres.settingsShortcut == "⌘,"
              && pres.applyScope == "all-windows"
              && pres.requiresRelaunch
              && pres.announceOnceInKeyWindow
              && pres.layoutDirection == "rtl"
              && pres.commitKey == "Return"
              && pres.cancelKey == "Escape", "presentation")
        check(C.claimedKnownRegionsNow == ["en", "fr", "ja", "Base"],
              "regions-honest")
        check(C.plannedKnownRegions.count == 12
              && C.plannedKnownRegions.contains("zh-Hans")
              && C.plannedKnownRegions.contains("pt-BR"),
              "regions-planned")

        return failed
    }
}

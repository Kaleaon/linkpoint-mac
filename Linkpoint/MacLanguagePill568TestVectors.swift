// Test vectors for MacLanguagePill568 (mirror cycle 568).
// Pure value checks; run from a debug harness on macOS.
// UNVERIFIED-ON-APPLE until an Xcode/Appetize run executes them.

import Foundation

public enum MacLanguagePill568TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ condition: Bool) {
            if !condition { failures.append(name) }
        }
        typealias P = MacLanguagePill568

        check("catalog-count", P.catalog.count == 9)
        check("autonyms", P.catalog.map(\.nativeName) == [
            "English", "Español", "Français", "Deutsch", "Português",
            "日本語", "한국어", "简体中文", "العربية"])
        check("pill-codes", P.catalog.map(\.pillCode) == [
            "EN", "ES", "FR", "DE", "PT", "JA", "KO", "ZH", "AR"])
        check("only-ar-rtl",
              P.catalog.filter(\.isRTL).map(\.tag) == ["ar"])

        check("normalize-empty", P.normalizeTag(nil) == ""
              && P.normalizeTag("  ") == "")
        check("normalize-regional", P.normalizeTag("es-MX") == "es"
              && P.normalizeTag("pt_BR") == "pt"
              && P.normalizeTag("zh-CN") == "zh-Hans"
              && P.normalizeTag("zh-Hans-CN") == "zh-Hans"
              && P.normalizeTag("ar-SA") == "ar")
        check("normalize-unknown-nil",
              P.normalizeTag("xx-UNKNOWN") == nil)
        check("normalize-zh-hant-nil",
              P.normalizeTag("zh-Hant") == nil
              && P.normalizeTag("zh-TW") == nil
              && P.normalizeTag("zh-HK") == nil)

        let explicit = P.resolve(selectedTag: "ja", systemTag: "fr-FR")
        check("resolve-explicit", explicit.language.tag == "ja"
              && explicit.source == .explicit
              && !explicit.unsupportedSelectedTag)
        let system = P.resolve(selectedTag: "", systemTag: "fr-FR")
        check("resolve-system", system.language.tag == "fr"
              && system.source == .system)
        let fallback = P.resolve(selectedTag: "", systemTag: "nb-NO")
        check("resolve-fallback", fallback.language.tag == "en"
              && fallback.source == .fallback)
        let unsupported = P.resolve(selectedTag: "zh-Hant",
                                    systemTag: "es-ES")
        check("resolve-unsupported-flagged",
              unsupported.language.tag == "es"
              && unsupported.unsupportedSelectedTag)

        check("pill-system", P.pillCode(selectedTag: "",
                                        systemTag: "fr-FR") == "FR")
        check("pill-explicit", P.pillCode(selectedTag: "ar",
                                          systemTag: "en-US") == "AR")
        check("rtl-ar", P.isRTL(selectedTag: "ar", systemTag: "en-US"))
        check("rtl-not-system-only",
              !P.isRTL(selectedTag: "", systemTag: "fa-IR"))
        check("system-native",
              P.systemDefaultNativeName(systemTag: "es-MX",
                                        systemDisplayName: nil) == "Español")
        check("system-native-display-fallback",
              P.systemDefaultNativeName(systemTag: "nb-NO",
                                        systemDisplayName: "norsk")
                == "norsk")

        let all = P.filter(query: "", systemDefaultLabel: "System default",
                           systemTag: "en-US")
        check("filter-empty", all.0 && all.1.count == 9)
        let en = P.filter(query: "en", systemDefaultLabel: "System default",
                          systemTag: "en-US")
        check("filter-en-exact", en.1.map(\.tag) == ["en"])
        let spanish = P.filter(query: "Spanish",
                               systemDefaultLabel: "System default",
                               systemTag: "en-US")
        check("filter-spanish", !spanish.0
              && spanish.1.map(\.tag) == ["es"])
        let foldedQ = P.filter(query: "espanol",
                               systemDefaultLabel: "System default",
                               systemTag: "en-US")
        check("filter-diacritic-folded", foldedQ.1.map(\.tag) == ["es"])
        let ja = P.filter(query: "日本語",
                          systemDefaultLabel: "System default",
                          systemTag: "en-US")
        check("filter-japanese", !ja.0 && ja.1.map(\.tag) == ["ja"])
        let ar = P.filter(query: "العربية",
                          systemDefaultLabel: "System default",
                          systemTag: "en-US")
        check("filter-arabic", !ar.0 && ar.1.map(\.tag) == ["ar"])
        let sys = P.filter(query: "system",
                           systemDefaultLabel: "System default",
                           systemTag: "en-US")
        check("filter-system", sys.0)
        let none = P.filter(query: "klingon",
                            systemDefaultLabel: "System default",
                            systemTag: "en-US")
        check("filter-none", !none.0 && none.1.isEmpty)

        check("persist-canonical", P.persistedValue(forChoiceTag: "ja")
              == "ja" && P.persistedValue(forChoiceTag: "") == "")
        check("persist-refuses-unknown",
              P.persistedValue(forChoiceTag: "zh-Hant") == nil)

        var picker = MacLanguagePickerState568()
        picker.query = "klingon"
        picker.open(selectedTag: "de", systemTag: "en-US",
                    systemDefaultLabel: "System default")
        check("picker-open-resets", picker.query.isEmpty)
        let rows = MacLanguagePickerState568.rows(
            query: "", selectedTag: "de", systemTag: "en-US",
            systemDefaultLabel: "System default")
        check("picker-rows", rows.count == 10
              && rows[0].tag == "" && rows[0].secondaryLabel == "English")
        check("picker-highlight-selected",
              rows[picker.highlightedRow].tag == "de"
              && rows[picker.highlightedRow].isSelected)
        picker.moveHighlight(by: 1, rowCount: rows.count)
        check("picker-move-down",
              rows[picker.highlightedRow].tag == "pt")
        picker.moveHighlight(by: -2, rowCount: rows.count)
        check("picker-move-up",
              rows[picker.highlightedRow].tag == "fr")
        picker.highlightedRow = 0
        picker.moveHighlight(by: -1, rowCount: rows.count)
        check("picker-wrap", picker.highlightedRow == rows.count - 1)
        picker.query = "ja"
        check("picker-escape-clears-first", !picker.escape()
              && picker.query.isEmpty)
        check("picker-escape-dismisses", picker.escape())

        check("mac-params", P.pillMinHeight == 28
              && P.searchFieldAutofocus && !P.mirrorsViewportForRTL
              && P.persistenceKey == "app_language_tag")
        check("pill-a11y", P.pillAccessibilityLabel(
            selectedTag: "es", systemTag: "en-US")
            == "Language: Español")
        return failures
    }
}

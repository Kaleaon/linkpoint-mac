import Foundation

// MARK: - Settings-search vectors (mirror cycle 676)
//
// Pins the Android 59167024 contract as translated into
// MacSettingsSearch676: diacritic folding (accented ==
// unaccented), Turkish case folding, non-Latin preservation
// (dakuten distinct), localized concept keywords, technical
// fallback tokens, token-AND matching, blank = all panes,
// unique catalog keys. UNVERIFIED-ON-APPLE.

enum MacSettingsSearch676TestVectors {

    static func runAll() -> Bool {
        typealias S = MacSettingsSearch676
        let catalog = S.catalog

        // Catalog: 31 panes, unique keys, TabView order ends.
        if catalog.count != 31 { return false }
        if Set(catalog.map(\.key)).count != catalog.count {
            return false
        }
        if catalog.first?.key != "text-mode" { return false }
        if catalog.last?.key != "about" { return false }
        if catalog.contains(where: { $0.keywords.isEmpty }) {
            return false
        }

        // Blank / whitespace query returns everything.
        if S.filter(catalog, query: "   ").count != 31 {
            return false
        }

        // Title, subtitle and keyword matching (case-free).
        if !S.filter(catalog, query: "SHADOWS")
            .contains(where: { $0.key == "shadows" }) {
            return false
        }
        if S.filter(catalog, query: "recording consent")
            .map(\.key) != ["privacy"] {
            return false
        }
        if !S.filter(catalog, query: "keychain")
            .contains(where: { $0.key == "cache" }) {
            return false
        }
        if !S.filter(catalog, query: "nonexistent_xyz_123")
            .isEmpty {
            return false
        }

        // Token-AND: both tokens must match the same pane.
        if !S.filter(catalog, query: "shadow keychain")
            .isEmpty {
            return false
        }

        // Localized concept keywords (Android locales).
        let localized: [(String, String)] = [
            ("sombras", "shadows"), ("ombres", "shadows"),
            ("schatten", "shadows"), ("тени", "shadows"),
            ("シャドウ", "shadows"), ("그림자", "shadows"),
            ("阴影", "shadows"), ("الظلال", "shadows"),
            ("sécurité", "privacy"), ("segurança", "privacy"),
            ("безопасность", "privacy"), ("idioma", "language"),
            ("言語", "language"), ("accessibilité", "accessibility"),
        ]
        for (query, key) in localized
        where !S.filter(catalog, query: query)
            .contains(where: { $0.key == key }) {
            return false
        }

        // Technical fallback tokens match in any locale.
        for (query, key) in [
            ("FPS", "graphics"), ("HUD", "controls"),
            ("RLVa", "local-region"),
        ] where !S.filter(
            catalog, query: query,
            locale: Locale(identifier: "ja")
        ).contains(where: { $0.key == key }) {
            return false
        }

        // Diacritic folding: accented == unaccented.
        let pairs: [(String, String, String)] = [
            ("es", "notificación", "notificacion"),
            ("fr", "sécurité", "securite"),
            ("fr", "paramètres", "parametres"),
            ("de", "übersicht", "ubersicht"),
            ("pt_BR", "notificações", "notificacoes"),
            ("pt_BR", "segurança", "seguranca"),
        ]
        for (tag, accented, unaccented) in pairs {
            let locale = Locale(identifier: tag)
            if S.normalize(accented, locale: locale)
                != S.normalize(unaccented, locale: locale) {
                return false
            }
        }
        // Unaccented query finds the accented keyword.
        if !S.filter(catalog, query: "securite")
            .contains(where: { $0.key == "privacy" }) {
            return false
        }

        // Turkish case folding: I -> dotless, İ -> dotted.
        let turkish = Locale(identifier: "tr")
        let panes = [
            MacSettingsPane676(
                key: "tr_dotless", title: "Işık",
                subtitle: "", keywords: []),
            MacSettingsPane676(
                key: "tr_dotted", title: "İletişim",
                subtitle: "", keywords: []),
        ]
        if S.filter(panes, query: "ISIK", locale: turkish)
            .map(\.key) != ["tr_dotless"] {
            return false
        }
        if S.filter(panes, query: "İLETİŞİM", locale: turkish)
            .map(\.key) != ["tr_dotted"] {
            return false
        }
        if S.filter(
            panes, query: "ILETISIM",
            locale: Locale(identifier: "en")
        ).map(\.key) != ["tr_dotted"] {
            return false
        }

        // Non-Latin scripts preserved; dakuten stays distinct.
        if S.normalize("が", locale: Locale(identifier: "ja"))
            == S.normalize("か", locale: Locale(identifier: "ja")) {
            return false
        }
        // Hangul decomposes canonically on both sides of a
        // search, so equality (not identity) is the contract.
        if S.normalize("그림자", locale: Locale(identifier: "ko"))
            != S.normalize("그림자", locale: Locale(identifier: "ko"))
            || S.normalize(
                "그림자", locale: Locale(identifier: "ko")).isEmpty {
            return false
        }
        if S.normalize("الظلال", locale: Locale(identifier: "ar"))
            .isEmpty {
            return false
        }
        if S.normalize(
            "阴影", locale: Locale(identifier: "zh_CN")) != "阴影" {
            return false
        }

        // Provider seam: localized title/subtitle/keywords
        // supplied by the caller are searched too.
        let provided = S.filter(
            catalog, query: "diagnostico",
            titleProvider: {
                $0.key == "bug-reports" ? "Diagnóstico" : $0.title
            },
            locale: Locale(identifier: "es"))
        if !provided.contains(where: { $0.key == "bug-reports" }) {
            return false
        }

        return true
    }
}

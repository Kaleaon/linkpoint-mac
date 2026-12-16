import Foundation
import SwiftUI

// MARK: - Settings search (mirror cycle 676, macOS leg)
//
// Origin: Android 797e8664..59167024 (PR #1183 + #1187) —
// Settings panel search now matches localized titles,
// subtitles and per-panel keywords across all 10 Tier-1
// locales, with diacritic-folding normalization (accented
// and unaccented queries match identically), locale-aware
// case folding (Turkish dotted/dotless I), non-Latin script
// preservation (Japanese dakuten stays distinct), and
// English/technical fallback tokens (RLVa, FPS, HUD) that
// match in every locale. The chat_im_* string translations
// in the same range are Android resource work, not mirrored
// here. Apple b836bf0a..269d3045 is a 55-commit Stitch train
// already containing macOS-targeted work in the Apple repo;
// nothing from it is copied into this repo (repo rule).
//
// macOS translation, never an Android/iOS copy: the mac
// Settings window is a 31-pane TabView with no search at
// all. This adds a Search pane (first tab, keyboard-first:
// type to filter, Return opens the first match, Esc via the
// clear button resets) over a descriptor catalog of the
// real panes, and tags every pane so a result selects it
// in the same window. Normalization mirrors Android's
// contract exactly: locale lowercase, canonical (NFD)
// decomposition, then strip only the Combining Diacritical
// Marks block (U+0300...U+036F) — so dakuten (U+3099),
// Arabic and CJK survive untouched and Hangul
// decomposes canonically on both sides of a search. The filter
// takes title/subtitle/keyword providers so localized pane
// titles plug in as the panes gain them; today most mac
// pane titles are still hardcoded English (existing debt,
// not hidden by this chunk), so the catalog also carries
// localized concept keywords for the panes Android covers
// (shadows, privacy/security, language, accessibility)
// plus the technical fallback tokens.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

/// One searchable Settings pane.
public struct MacSettingsPane676: Equatable {
    public var key: String
    public var title: String
    public var subtitle: String
    public var keywords: [String]

    public init(
        key: String, title: String, subtitle: String,
        keywords: [String]
    ) {
        self.key = key
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
    }
}

public enum MacSettingsSearch676 {

    /// Android `normalizeSettingsSearchText`: locale-aware
    /// lowercase, NFD decomposition, strip combining
    /// diacritical marks U+0300...U+036F only.
    public static func normalize(
        _ text: String, locale: Locale = .current
    ) -> String {
        let lowered = text.lowercased(with: locale)
        let decomposed =
            lowered.decomposedStringWithCanonicalMapping
        var scalars = String.UnicodeScalarView()
        for scalar in decomposed.unicodeScalars
        where !(0x0300...0x036F).contains(Int(scalar.value)) {
            scalars.append(scalar)
        }
        return String(scalars)
    }

    /// Android `filterSettingsPanels`: blank query returns
    /// every pane in catalog order; otherwise every
    /// whitespace-separated query token must appear in the
    /// normalized title + subtitle + localized keywords +
    /// catalog keywords.
    public static func filter(
        _ panes: [MacSettingsPane676],
        query: String,
        titleProvider: (MacSettingsPane676) -> String = { $0.title },
        subtitleProvider: (MacSettingsPane676) -> String = {
            $0.subtitle
        },
        keywordsProvider: (MacSettingsPane676) -> String = { _ in "" },
        locale: Locale = .current
    ) -> [MacSettingsPane676] {
        let tokens = normalize(
            query.trimmingCharacters(in: .whitespacesAndNewlines),
            locale: locale
        )
        .split(whereSeparator: { $0.isWhitespace })
        .map(String.init)
        .filter { !$0.isEmpty }
        if tokens.isEmpty { return panes }
        return panes.filter { pane in
            var searchable = titleProvider(pane)
            searchable += " " + subtitleProvider(pane)
            let localized = keywordsProvider(pane)
            if !localized.isEmpty {
                searchable += " " + localized
            }
            for keyword in pane.keywords {
                searchable += " " + keyword
            }
            let normalized = normalize(searchable, locale: locale)
            return tokens.allSatisfy { normalized.contains($0) }
        }
    }

    /// The 31 real Settings panes, in TabView order. Keys
    /// are the TabView selection tags wired in LinkpointApp.
    public static let catalog: [MacSettingsPane676] = [
        .init(
            key: "text-mode", title: "Text Mode",
            subtitle: "Text-only viewer mode",
            keywords: ["text", "terminal", "accessibility"]),
        .init(
            key: "camera", title: "Camera",
            subtitle: "Camera presets and movement",
            keywords: ["camera", "orbit", "zoom", "fov", "view"]),
        .init(
            key: "lod", title: "LOD",
            subtitle: "Level of detail factor",
            keywords: ["lod", "detail", "mesh", "draw distance"]),
        .init(
            key: "voice-processing", title: "Voice Processing",
            subtitle: "Microphone processing",
            keywords: ["voice", "microphone", "mic", "audio"]),
        .init(
            key: "privacy", title: "Privacy",
            subtitle: "Recording consent",
            keywords: [
                "privacy", "recording", "consent", "security",
                "sécurité", "seguridad", "sicherheit", "sicurezza",
                "segurança", "безопасность", "セキュリティ", "보안",
                "安全", "الخصوصية",
            ]),
        .init(
            key: "graphics", title: "Graphics",
            subtitle: "Quality, presets, battery saver, V-Sync",
            keywords: [
                "graphics", "fps", "quality", "battery saver",
                "vsync", "eco", "gráficos", "graphismes", "grafik",
                "grafica", "gráficos", "графика", "グラフィックス",
                "그래픽", "图形", "الرسومات",
            ]),
        .init(
            key: "language", title: "Language",
            subtitle: "Interface language",
            keywords: [
                "language", "locale", "idioma", "langue", "sprache",
                "lingua", "idioma", "язык", "言語", "언어", "语言",
                "اللغة",
            ]),
        .init(
            key: "shadows", title: "Shadows",
            subtitle: "Shadow detail",
            keywords: [
                "shadows", "shadow", "sombras", "ombres", "schatten",
                "ombre", "sombras", "тени", "シャドウ", "그림자",
                "阴影", "الظلال",
            ]),
        .init(
            key: "network", title: "Network",
            subtitle: "Bandwidth and streaming",
            keywords: ["network", "bandwidth", "connection", "wifi"]),
        .init(
            key: "cache", title: "Cache",
            subtitle: "Disk cache and saved passwords",
            keywords: [
                "cache", "disk", "storage", "password", "keychain",
                "backup",
            ]),
        .init(
            key: "chat", title: "Chat",
            subtitle: "Omnifilter and command line",
            keywords: ["chat", "omnifilter", "cmdline", "filter"]),
        .init(
            key: "bug-reports", title: "Bug Reports",
            subtitle: "Automatic bug reporting",
            keywords: ["bug", "report", "diagnostics", "crash"]),
        .init(
            key: "appearance", title: "Appearance",
            subtitle: "Layout packs and colour themes",
            keywords: ["appearance", "theme", "layout", "colour"]),
        .init(
            key: "accessibility", title: "Accessibility",
            subtitle: "Text size, contrast, colourblind",
            keywords: [
                "accessibility", "contrast", "text size",
                "colourblind", "accesibilidad", "accessibilité",
                "barrierefreiheit", "accessibilità",
                "acessibilidade", "доступность", "アクセシビリティ",
                "접근성", "无障碍", "إمكانية الوصول",
            ]),
        .init(
            key: "glow", title: "Glow",
            subtitle: "Glow and bloom",
            keywords: ["glow", "bloom", "brightness"]),
        .init(
            key: "aurora", title: "Aurora",
            subtitle: "God rays",
            keywords: ["aurora", "god rays", "light shafts"]),
        .init(
            key: "adaptive-optimization",
            title: "Adaptive Optimization",
            subtitle: "Performance governor",
            keywords: ["adaptive", "optimization", "performance", "fps"]),
        .init(
            key: "animation-override", title: "Animation Override",
            subtitle: "Built-in animation overrider",
            keywords: ["animation", "ao", "override", "stands"]),
        .init(
            key: "poser", title: "Poser",
            subtitle: "Bone posing and photo studio",
            keywords: ["poser", "pose", "bones", "photo"]),
        .init(
            key: "photo-tools", title: "Photo Tools",
            subtitle: "Depth of field and effects",
            keywords: ["photo", "depth of field", "dof", "snapshot"]),
        .init(
            key: "game-controller", title: "Game Controller",
            subtitle: "Joystick support",
            keywords: ["gamepad", "joystick", "controller"]),
        .init(
            key: "controls", title: "Controls",
            subtitle: "Keyboard and controller input",
            keywords: ["controls", "keyboard", "input", "hud"]),
        .init(
            key: "movement", title: "Movement",
            subtitle: "Movement control style",
            keywords: ["movement", "walk", "fly", "joystick"]),
        .init(
            key: "animation-overrider", title: "Animation Overrider",
            subtitle: "Client-side AO sets",
            keywords: ["animation", "ao", "overrider", "sets"]),
        .init(
            key: "controller-mapping", title: "Controller Mapping",
            subtitle: "Gamepad mapping visualizer",
            keywords: ["controller", "mapping", "gamepad", "sticks"]),
        .init(
            key: "viewer-mode", title: "Viewer Mode",
            subtitle: "Simplified or extended mode",
            keywords: ["viewer mode", "simplified", "onboarding"]),
        .init(
            key: "render-mode", title: "Render Mode",
            subtitle: "Avatar complexity management",
            keywords: ["render", "complexity", "avatars", "jellydolls"]),
        .init(
            key: "media", title: "Media",
            subtitle: "Object media auto-play",
            keywords: ["media", "video", "auto-play", "parcel"]),
        .init(
            key: "updates", title: "Updates",
            subtitle: "Check for updates",
            keywords: ["updates", "version", "upgrade"]),
        .init(
            key: "local-region", title: "Local Region",
            subtitle: "On-device region simulator",
            keywords: ["local region", "simulator", "offline", "rlva"]),
        .init(
            key: "about", title: "About",
            subtitle: "Version and disclosures",
            keywords: ["about", "version", "licence", "tpv"]),
    ]
}

/// The Search pane: first tab of the Settings window.
/// Typing filters the pane catalog; Return (or clicking a
/// result) selects that pane in the same window. The clear
/// button and the empty-state reset mirror Android's
/// search-bar clear / empty-state behaviour, in macOS
/// parameters (list + buttons, full keyboard access).
public struct MacSettingsSearchPane676: View {
    @Binding public var selection: String
    @State private var query = ""

    public init(selection: Binding<String>) {
        self._selection = selection
    }

    private var results: [MacSettingsPane676] {
        MacSettingsSearch676.filter(
            MacSettingsSearch676.catalog, query: query)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("Search settings", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        if let first = results.first {
                            selection = first.key
                        }
                    }
                    .accessibilityLabel("Search settings")
                if !query.isEmpty {
                    Button("Clear") { query = "" }
                        .accessibilityLabel("Clear settings search")
                }
            }
            if results.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No settings match your search.")
                    Button("Clear search") { query = "" }
                }
                .frame(
                    maxWidth: .infinity, maxHeight: .infinity,
                    alignment: .topLeading)
            } else {
                List(results, id: \.key) { pane in
                    Button {
                        selection = pane.key
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pane.title)
                            Text(pane.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        "Open \(pane.title) settings")
                }
                .listStyle(.inset)
            }
        }
        .padding()
        .frame(minWidth: 420, minHeight: 320)
    }
}

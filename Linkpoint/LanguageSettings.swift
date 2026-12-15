import Foundation
import SwiftUI
import Observation

// MARK: - Language preference — i18n (U-63, design §14) — macOS shell side
//
// The shared core owns the shape, the resolve ladder, the grid code,
// the UpdateAgentLanguage cap POST, and the locale seam
// (linkpoint-base `core/i18n/` — read at base remote main f251ca87,
// re-verified mirror cycle 66; local base-seed 9ab9dd4 carries
// byte-identical i18n blobs — only `LocaleApple.kt` differs there,
// and this file now mirrors the remote CFLocale actual):
//
//     LanguagePreference.kt  — `# linkpoint-language-preference v1`,
//                              stored catalogue code, "default" = system
//     LanguageResolver.kt    — exact → parent → same-language region
//                              → English; zh-CN → zh-Hans, zh-TW →
//                              zh-Hant, pt-PT reads pt-BR, no/nn → nb
//     StringKeys.kt          — the 346-key canonical inventory
//     StringsTable.kt        — the fr/ja translations (hand-written
//                              first-pass, D63.5)
//
// This file owns only the macOS half, in macOS parameters:
//   * the Swift mirror of the preference + the resolve ladder
//     (so the pane can show what the core will resolve, and the
//     vectors can check the ladder without a built framework);
//   * per-account persistence under
//     `~/Library/Application Support/Linkpoint/Language/` — the
//     shell owns the file, the core owns the format (D56.5);
//   * the Settings-window LANGUAGE pane (menu bar, ⌘, — the iOS
//     app has no menu bar and no Settings window; its U-63 UI is
//     a Preferences screen instead). Mouse + keyboard first: Tab
//     moves through the controls in order, Return commits, Escape
//     closes the Settings window (standard macOS behaviour). No
//     touch targets, no safe areas, no sheets — a resizable
//     desktop window pane;
//   * the app-level push adapter (the closure seam the session
//     cycle fills when a live ViewerSession exists);
//   * the shell's `t()` equivalent (`macLocalizedString`) for
//     reading the String Catalog (Localizable.xcstrings — the
//     full 346-key inventory generated from the core, plus eight
//     macos.* supplement keys for this pane's own chrome).
//
// What this file is NOT, and what it never fakes:
//   * It never imports LinkpointBase and never calls a core
//     symbol. The session push lives in
//     `LanguageSessionAdapter.swift` (`LinkpointBaseLanguageAdapter`),
//     behind the adapter seam below — until the session cycle
//     attaches it, every push is recorded as STAGED, never as
//     pushed.
//   * It does NOT re-translate or "fix" the fr/ja strings:
//     they are the core's hand-written first-pass (D63.5),
//     consumed verbatim by the catalogue generator; native-
//     speaker review is owed, not this cycle's to do.
//   * It does NOT decide any §12 open item (appearance-
//     parameter names, EventQueue error strings, German as
//     first community catalogue — all follow-ups).
//   * The purge flag is never cleared here: the shell clears it
//     (via `markLanguageCachePurged`) only after it has actually
//     purged its inventory-name cache (EXT-8308) — and the macOS
//     shell has no inventory-name cache yet, so the flag stays
//     set until the cache lands (see the pane's honest line).
//
// FIRST XCODE BUILD items: none in this file — it is
// Foundation/SwiftUI-only and vector-verified. The framework
// spellings live in LanguageSessionAdapter.swift's banner.

// MARK: - Section availability (D-LANG-7)
//
// The one capabilities key for the whole section (language-section
// spec §8, D-LANG-7 — the MotionInterpolation
// `macMotionInterpolationAvailable` precedent): `true` in M2,
// because the LANGUAGE controls are live (D-LANG-2). This is the
// SHELL-side map key, not a base getter — D-U63-C3 forbids
// `lp_language_capabilities_json`; per-call session gating is
// reported by `LP_NOT_LINKED` on the verbs, not by this key.
let macLanguageAvailable: Bool = true

// MARK: - The preference (Swift mirror of core LanguagePreference)

/// The UI-language preference as the macOS shell holds it — a Swift
/// mirror of base `LanguagePreference`, field for field, default for
/// default. Send it to the core through
/// `LinkpointBaseLanguageAdapter.applyPreference(_:)`; never hand the
/// shell's copy to the session directly.
///
/// The stored value is the catalogue code — `"default"` means the
/// system language (Aurora's convention) — never a display name.
struct MacLanguagePreference: Equatable {
    /// The saved catalogue code (`"default"` = the system language).
    var language: String = Self.defaultCode
    /// Whether the agent language is public to scripts
    /// (`llGetAgentLanguage`). A privacy-visible choice, not just a
    /// UI one.
    var languageIsPublic: Bool = true
    /// Set when the resolved language changes; the shell clears it
    /// after purging the inventory-name cache (EXT-8308).
    var purgeCacheOnNextStartup: Bool = false

    /// The stored code for "follow the system language".
    static let defaultCode = "default"

    static let viewerDefaults = MacLanguagePreference()

    /// The core's file format, line for line
    /// (`LanguagePreference.serialize`): the version header, then
    /// one `key=value` line per field, in the core's order. The
    /// closing `"""` on its own line leaves the trailing newline
    /// the core's `appendLine` writes — the two serializations are
    /// byte-identical for the same value.
    func serialize() -> String {
        """
        # linkpoint-language-preference v1
        language=\(language)
        language_is_public=\(languageIsPublic)
        purge_cache_on_next_startup=\(purgeCacheOnNextStartup)
        """
    }

    /// Parses the core's file format with the core's tolerant rules
    /// (`LanguagePreference.parse`): blank lines, `#` comments and
    /// unknown keys are ignored; an unknown `language` code is kept
    /// verbatim — the resolver fails it to English, and keeping it
    /// preserves the choice for when a catalogue for it arrives; an
    /// empty `language=` falls back to `"default"`; an unparseable
    /// `language_is_public` fails safe to public, an unparseable
    /// purge value fails safe to no purge.
    static func parse(_ text: String?) -> MacLanguagePreference {
        var language: String? = nil
        var languageIsPublic = true
        var purgeCacheOnNextStartup = false
        for rawLine in (text ?? "").components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "language":
                language = value.isEmpty ? nil : value
            case "language_is_public":
                languageIsPublic = parseBool(value, default: true)
            case "purge_cache_on_next_startup":
                purgeCacheOnNextStartup = parseBool(value, default: false)
            default:
                continue
            }
        }
        return MacLanguagePreference(
            language: language ?? defaultCode,
            languageIsPublic: languageIsPublic,
            purgeCacheOnNextStartup: purgeCacheOnNextStartup)
    }

    /// "true"/"1" → true, "false"/"0" → false, anything else → the
    /// caller's default (the core's fail-safe, per key).
    private static func parseBool(_ value: String, default fallback: Bool) -> Bool {
        switch value.lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return fallback
        }
    }
}

// MARK: - The resolve ladder (Swift mirror of core LanguageResolver)

/// The language resolve ladder + grid code, transcribed from base
/// `LanguageResolver` (Aurora's selection model, session 335
/// survey, F335.1) so the shell can show what the core will resolve
/// without a built framework. The core is the authority: any drift
/// between this mirror and the core is a bug in the mirror, and the
/// vectors check every case in `LanguageResolverTest` against both.
///
/// The ladder takes the available set as a parameter and never
/// hardcodes three languages: a community catalogue (German first)
/// joins by being added to the available set, with no code change
/// here — the shipped catalogues in this chunk are en/fr/ja.
enum MacLanguageResolver {
    /// Catalogue codes with a shipped translation in this chunk.
    static let supported: [String] = ["en", "fr", "ja"]

    /// Community catalogue codes Aurora ships at release (known,
    /// unshipped here — the resolver knows them, coverage reports
    /// them absent).
    static let community: [String] = [
        "de", "es", "it", "nb", "pl", "pt-BR", "pt-PT", "ru", "tr",
        "uk", "zh-Hans", "zh-Hant",
    ]

    /// The native name shown in a Preferences list (`日本語 (ja)` —
    /// Aurora's convention). Proper nouns, so the same in every
    /// language; unknown codes echo the code itself.
    static func nativeName(_ code: String) -> String {
        switch code {
        case "en": return "English (US)"
        case "en-GB": return "English (UK)"
        case "en-AU": return "English (AU)"
        case "fr": return "Français"
        case "ja": return "日本語"
        case "de": return "Deutsch"
        case "es": return "Español"
        case "it": return "Italiano"
        case "nb": return "Norsk (bokmål)"
        case "pl": return "Polski"
        case "pt-BR": return "Português (Brasil)"
        case "pt-PT": return "Português (Portugal)"
        case "ru": return "Русский"
        case "tr": return "Türkçe"
        case "uk": return "Українська"
        case "zh-Hans": return "中文 (简体)"
        case "zh-Hant": return "中文 (繁體)"
        default: return code
        }
    }

    /// Normalizes a BCP 47 code: `_` → `-`, language subtag
    /// lowercase, 4-letter script Titlecase, 2-letter region
    /// UPPERCASE (`en_US.UTF-8` → `en-US`, `zh_hans` → `zh-Hans`).
    /// Junk → `"en"`.
    static func normalize(_ code: String) -> String {
        var base = code
        if let dot = base.firstIndex(of: ".") { base = String(base[..<dot]) }
        if let at = base.firstIndex(of: "@") { base = String(base[..<at]) }
        base = base.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-")
        if base.isEmpty || base == "C" || base.lowercased() == "posix" { return "en" }
        let parts = base.split(separator: "-").map(String.init).filter { !$0.isEmpty }
        if parts.isEmpty { return "en" }
        var out: [String] = []
        for (i, p) in parts.enumerated() {
            if i == 0 {
                out.append(p.lowercased())
            } else if p.count == 4 {
                out.append(p.lowercased().uppercasingFirstLetter)
            } else if p.count == 2 {
                out.append(p.uppercased())
            } else {
                out.append(p.lowercased())
            }
        }
        return out.joined(separator: "-")
    }

    /// The pinned regional mappings (F335.1): `zh-CN`/`zh-SG` →
    /// `zh-Hans`, `zh-TW`/`zh-HK`/`zh-MO` → `zh-Hant` (scripts
    /// never swapped); `pt-AO`/`pt-MZ` → `pt-PT`; `no`/`nn` → `nb`
    /// (Bokmål); `en-AU` tries `en-GB` before `en`; `en-NZ`/`IE`/
    /// `ZA`/`IN`/`SG`/`HK`/`MY`/`MT` select `en-GB`; `en-CA`
    /// selects `en`. Anything else passes through.
    static func mapRegional(_ code: String) -> String {
        switch normalize(code) {
        case "zh-CN", "zh-SG": return "zh-Hans"
        case "zh-TW", "zh-HK", "zh-MO": return "zh-Hant"
        case "pt-AO", "pt-MZ": return "pt-PT"
        case "no", "nn": return "nb"
        case "en-AU": return "en-GB"
        case "en-NZ", "en-IE", "en-ZA", "en-IN", "en-SG", "en-HK", "en-MY", "en-MT": return "en-GB"
        case "en-CA": return "en"
        default: return normalize(code)
        }
    }

    /// Resolves `preference` against `systemLanguage` and
    /// `available`. `"default"` follows the system language;
    /// anything else is the saved choice and wins. Falls back
    /// exact → parent → same-language region → English. Never
    /// returns a code outside `available` except `"en"` when even
    /// that is absent (it never is).
    static func resolve(
        preference: String,
        systemLanguage: String,
        available: [String] = supported
    ) -> String {
        let wanted = mapRegional(preference == MacLanguagePreference.defaultCode ? systemLanguage : preference)
        if available.contains(wanted) { return wanted }
        var cur = wanted
        while cur.contains("-") {
            cur = cur.split(separator: "-").dropLast().joined(separator: "-")
            if available.contains(cur) { return cur }
        }
        let primary = wanted.split(separator: "-").first.map(String.init) ?? wanted
        if let same = available.first(where: {
            ($0.split(separator: "-").first.map(String.init) ?? $0).lowercased() == primary.lowercased()
        }) {
            return same
        }
        if available.contains("en") { return "en" }
        return available.first ?? "en"
    }

    /// The grid code for a resolved language (F335.3): the first
    /// subtag (`zh-Hans`/`zh-Hant` → `zh`, `pt-BR` → `pt`) — the
    /// grid gets the Legacy Viewer code, which scripts compare
    /// with `llGetAgentLanguage`.
    static func gridCode(_ resolvedLanguage: String) -> String {
        normalize(resolvedLanguage).split(separator: "-").first.map(String.init)?.lowercased() ?? "en"
    }
}

private extension String {
    /// The first character uppercased, the rest untouched
    /// (Kotlin's `replaceFirstChar { it.uppercaseChar() }`).
    var uppercasingFirstLetter: String {
        guard let first = first else { return self }
        return String(first).uppercased() + dropFirst()
    }
}

/// The macOS system language, from the same source the core's Apple
/// actual reads (`CFLocaleCopyCurrent` — `LocaleApple.kt`, base
/// remote main f251ca87): the current locale's identifier, `_`
/// normalised to `-` (`en_US` → `en-US`), or `"en"` when there is
/// none. The shell's resolved-language preview and the core's
/// resolve therefore read the same value.
///
/// Cycle-66 correction: the core actual moved off
/// `NSLocale.preferredLanguages` (the Kotlin 2.4.21 `platform.
/// Foundation` binding exposes `NSLocale` with no usable members —
/// Appetize CI, 2026-12-01) to CFLocale at the C layer, and this
/// mirror moved with it; the old `Locale.preferredLanguages.first`
/// spelling is gone. Swift ARC owns the `CFLocaleCopyCurrent`
/// result, so no explicit `CFRelease` is needed here (the Kotlin
/// actual releases it by hand — same object, different owner).
/// TODO(first-Xcode-build): confirm the `CFLocaleGetIdentifier`
/// Swift spelling (`CFString?` vs `CFString`) — the guards above
/// accept either shape.
func macSystemLanguage() -> String {
    guard let locale = CFLocaleCopyCurrent() as CFLocale? else { return "en" }
    guard let raw = CFLocaleGetIdentifier(locale) as CFString? else { return "en" }
    let code = (raw as String).replacingOccurrences(of: "_", with: "-")
    return code.isEmpty ? "en" : code
}

// MARK: - Persistence (per account, D56.5)

/// Owns the language-preference file for one account: loads the
/// stored preference (or the viewer defaults when nothing is
/// stored), persists every change in the core's v1 format. The
/// store is deliberately file-based, not UserDefaults: the file is
/// a core-format file the user can read, copy, or hand-edit.
///
/// D-U67-6's rule, same as the recording-consent store: init only
/// READS — a fresh install creates no file and no key. The file
/// appears the first time the language is changed (or the session
/// cycle syncs the session's text back — see
/// `syncFromSessionText`).
@MainActor
@Observable
final class MacLanguagePreferenceStore {
    private(set) var preference: MacLanguagePreference

    /// The account this preference belongs to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate language preferences.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var preferenceURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.preferenceURL = directory?.appendingPathComponent("language-preference.txt")
        if let url = preferenceURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.preference = MacLanguagePreference.parse(text)
        } else {
            self.preference = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the viewer
    /// defaults when it has none. A nil account clears back to the
    /// defaults — another account's preference must never leak into
    /// this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.preferenceURL = directory?.appendingPathComponent("language-preference.txt")
        if let url = preferenceURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            preference = MacLanguagePreference.parse(text)
        } else {
            preference = .viewerDefaults
        }
    }

    /// Replace the preference and persist it immediately. Called
    /// from the Settings window; the session adapter pushes the new
    /// value into a live session when its handler is attached (see
    /// `LanguageSettingsView` `onChange`). With no account (signed
    /// out) the value still updates in memory but is not written
    /// anywhere — there is no account to file it under.
    func update(_ newValue: MacLanguagePreference) {
        guard newValue != preference else { return }
        preference = newValue
        save()
    }

    /// Back to the viewer defaults (system language, public, no
    /// purge pending), persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    /// Write the session's own serialized preference back into the
    /// store (the session cycle calls this after attaching the
    /// adapter, with `LinkpointBaseLanguageAdapter.preferenceText()`).
    /// This is how the purge flag the core sets when the resolved
    /// language changes survives relogin: the shell's file would
    /// otherwise still say `purge_cache_on_next_startup=false`
    /// while the session says true, and the intent would be lost
    /// on the next login. The text is the core's own serialization,
    /// parsed with the core's tolerant rules — never hand-built.
    func syncFromSessionText(_ text: String) {
        update(MacLanguagePreference.parse(text))
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Language")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// The account-directory sanitiser is SHARED with the
    /// voice-processing (U-62), macro (U-59), text-mode (U-60) and
    /// recording-consent (U-67) stores — called here, not
    /// re-implemented, so an account maps to the same directory
    /// name in all five.
    static func sanitizedAccount(_ account: String) -> String {
        MacVoiceProcessingSettingsStore.sanitizedAccount(account)
    }

    private func save() {
        guard let directory, let preferenceURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try preference.serialize().write(
                to: preferenceURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("language", "could not save language preference \(preferenceURL.path)", error: error)
        }
    }
}

// MARK: - The shell's t() — reading the String Catalog

/// The shell's equivalent of the core's `t()` (`StringsTable.text`):
/// looks a key up in the app's String Catalog
/// (`Localizable.xcstrings`) in the user's current locale, with the
/// core fallback rule — a missing translation falls back to
/// English, never to blank (a missing key returns the key itself,
/// so a catalogue gap is visible, never silent). Variables are
/// `{name}`-substituted, the core's convention. Future screens
/// (chat, inventory, ...) consume the 346 core keys through this;
/// the Language pane consumes its eight `macos.*` keys through it.
func macLocalizedString(_ key: String, vars: [String: String] = [:]) -> String {
    var out = String(localized: String.LocalizationValue(key))
    for (name, value) in vars {
        out = out.replacingOccurrences(of: "{\(name)}", with: value)
    }
    return out
}

// MARK: - Session adapter (the once-per-login push seam)

/// Whether the language preference has been pushed for the current
/// login. STAGED is the honest state until the session cycle
/// attaches the handler: the preference is stored locally and the
/// push is recorded as waiting, never as done.
enum MacLanguagePushState: Equatable {
    /// No push attempted for this login.
    case notPushed
    /// Handler nil — no live session yet. The value is stored
    /// locally only.
    case staged
    /// The handler ran once for this login.
    case pushed
}

/// The per-session language adapter. It owns only shell state: the
/// push state for the current login and the status line the Settings
/// pane shows. It invents no live value: until the session cycle
/// attaches the `languagePushHandler`, every push reports STAGED and
/// starts nothing.
///
/// The handler is the session cycle's seam to the core's
/// `updateLanguagePreference` (U-63, `ViewerSession.kt:2334`) via
/// `LinkpointBaseLanguageAdapter.applyPreference` — the core then
/// launches the `updateAgentLanguage` cap POST itself when the
/// resolved language changes, and sets the purge flag. It is a
/// closure, not a session type, so this file stays framework-free
/// and compiles against the current framework: no core symbol is
/// spelled here. When a live session exists, the session cycle sets
/// the handler from it and calls `pushOnLogin` once per login; the
/// picker-flip path calls `pushNow`.
///
/// Write order (the core's, `ViewerSession.kt:2334-2343`): a flip
/// with a live session → store key written, then the preference
/// applied immediately (last-write-wins, never blocks on the
/// network — the POST is launched on the session scope); a flip
/// pre-login → store key only, applied at the next login — always,
/// even when the stored value is the default (explicit push, no
/// "skip if default" cleverness); logout clears the session flag
/// with the session (the store key persists; the next login
/// re-pushes it).
@Observable
final class MacLanguageAdapter {
    /// The push state for the current login.
    private(set) var pushState: MacLanguagePushState = .notPushed

    /// The one-line status the Settings pane shows.
    private(set) var statusLine: String =
        "Language: stored locally — the session push arrives when a live session is attached."

    /// The session cycle's push seam: the core's
    /// `updateLanguagePreference`, wrapped by
    /// `LinkpointBaseLanguageAdapter`. Nil until a live session
    /// exists — the adapter never calls a push it has not been
    /// given.
    @ObservationIgnored var languagePushHandler: ((MacLanguagePreference) -> Void)?

    /// The login this push state belongs to (the session cycle's
    /// token — e.g. the login timestamp). A repeat `pushOnLogin`
    /// with the same token is a no-op: exactly one push per login.
    @ObservationIgnored private var pushedLoginToken: String?

    /// Push the stored preference once for this login. Call after
    /// the session exists (and after attaching the handler). With
    /// no handler the push is recorded STAGED — the value stays
    /// stored locally and is pushed at the next login that has one.
    func pushOnLogin(preference: MacLanguagePreference, loginToken: String) {
        guard loginToken != pushedLoginToken else { return }
        pushedLoginToken = loginToken
        if let handler = languagePushHandler {
            handler(preference)
            if pushState != .pushed { pushState = .pushed }
            if statusLine != "Language: pushed to the session for this login." { statusLine = "Language: pushed to the session for this login." }
        } else {
            if pushState != .staged { pushState = .staged }
            if statusLine != "Language: stored locally — the session push arrives when a live session is attached." { statusLine = "Language: stored locally — the session push arrives when a live session is attached." }
        }
    }

    /// Push a flipped value right now (picker flipped with a live
    /// session). With no handler the flip is recorded STAGED: the
    /// store key is already written by the store, and the value is
    /// pushed at the next login.
    func pushNow(preference: MacLanguagePreference) {
        if let handler = languagePushHandler {
            handler(preference)
            if pushState != .pushed { pushState = .pushed }
            if statusLine != "Language: pushed to the live session." { statusLine = "Language: pushed to the live session." }
        } else {
            if pushState != .staged { pushState = .staged }
            if statusLine != "Language: stored locally — the session push arrives when a live session is attached." { statusLine = "Language: stored locally — the session push arrives when a live session is attached." }
        }
    }

    /// A new login starts a new push: the old token is forgotten
    /// so the next `pushOnLogin` pushes again, and the state resets
    /// (the session flag was cleared with the old session).
    func noteLoggedOut() {
        pushedLoginToken = nil
        if pushState != .notPushed { pushState = .notPushed }
        if statusLine != "Language: stored locally — the session push arrives when a live session is attached." { statusLine = "Language: stored locally — the session push arrives when a live session is attached." }
    }

    /// Compose the spec's Apply status line (language-section spec
    /// §3, D-LANG-3/4/5): "Interface language saved for this
    /// account — <native name> (<resolved code>). <grid line>."
    /// The grid line is "The grid is told now." when the push
    /// just landed in a live session, "The grid is told when you
    /// connect." otherwise (pre-login or staged). Call AFTER
    /// `pushNow` / `pushOnLogin`, so `pushState` already says
    /// which it is. With no account the preference is
    /// launch-only — the line says so instead of claiming an
    /// account save.
    func noteApplied(preference: MacLanguagePreference, resolvedCode: String, account: String?) {
        let name = "\(MacLanguageResolver.nativeName(resolvedCode)) (\(resolvedCode))"
        if account != nil {
            let gridLine = pushState == .pushed
                ? "The grid is told now."
                : "The grid is told when you connect."
            if statusLine != "Interface language saved for this account — \(name). \(gridLine)" { statusLine = "Interface language saved for this account — \(name). \(gridLine)" }
        } else {
            if statusLine != "Interface language set for this launch — \(name). Sign in to keep it per account." { statusLine = "Interface language set for this launch — \(name). Sign in to keep it per account." }
        }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its U-63 UI is a Preferences screen
// instead). Mouse + keyboard first: Tab moves through the controls
// in order, Return submits Apply (`.keyboardShortcut
// (.defaultAction)`), Escape closes the Settings window (standard
// macOS behaviour — the Settings scene's window handles it, no
// custom code). The picker is a radio group — all four choices
// visible, arrow-key navigable, no popup to open — the desktop
// shape, not a phone sheet. No touch targets, no safe areas, no
// sheets — a resizable desktop window pane, like the rest of the
// app's settings. This is the SEVENTH pane of the Settings window
// (after Graphics).
//
// D-LANG-3 (own Apply button, language-section spec §5): the
// picker and the toggle edit a DRAFT, never the store. Apply
// writes the per-account file FIRST, then pushes into a live
// session (write-then-update, the voice-processing precedent),
// then the status line says what happened. Nothing is persisted
// or pushed by merely moving the picker — a pre-login Settings
// has no session to apply to, and an unapplied draft is never
// mistaken for a saved preference.
//
// D-LANG-4 (live switch, no restart): the core's `t()` re-resolves
// per call, so routed notices arrive in the new language at once;
// the pane itself re-renders its preview + status line on Apply.
// The rest of the shell chrome still follows the system language
// — the honest line says so, and the app-level locale seam is a
// follow-up (docs/LANGUAGE-SECTION-MACOS.md §D-LANG-4). No
// "restart to apply" line is ever shown.
//
// The pane's labels come from the String Catalog
// (`macLocalizedString`) — the eleven `macos.language.*` keys,
// English-only until a native speaker translates them (fr/ja fall
// back to English, the core rule). The picker rows are native
// names (`Français`, `日本語`) — proper nouns, the same in every
// language, from `MacLanguageResolver.nativeName`, never a
// catalogue lookup. The "System language" row shows the resolved
// native name in parentheses (spec T5).

struct LanguageSettingsView: View {
    var store: MacLanguagePreferenceStore
    var adapter: MacLanguageAdapter

    /// Called on Apply (and on Reset) so the session cycle can
    /// push the new preference into a live session (the adapter's
    /// `pushNow`). Nil until a session exists — the preference
    /// still persists locally without one. Never called by merely
    /// moving the picker or the toggle (D-LANG-3).
    var onChange: ((MacLanguagePreference) -> Void)? = nil

    /// The unapplied draft (D-LANG-3). `nil` means "in sync with
    /// the store" — Apply is disabled then. The draft resets
    /// whenever the store changes under it (account switch, the
    /// session cycle syncing the session's text back), so another
    /// account's draft never leaks into this pane.
    @State private var draft: MacLanguagePreference? = nil

    var body: some View {
        Form {
            Section {
                Picker(
                    macLocalizedString("macos.language.picker_label"),
                    selection: languageBinding()
                ) {
                    Text("\(macLocalizedString("macos.language.system_default")) (\(systemDefaultDisplayName))")
                        .tag(MacLanguagePreference.defaultCode)
                    ForEach(MacLanguageResolver.supported, id: \.self) { code in
                        Text(MacLanguageResolver.nativeName(code)).tag(code)
                    }
                }
                .pickerStyle(.radioGroup)
                .help(macLocalizedString("macos.language.system_default_help"))
                Text("Using: \(resolvedDisplayName).")
                    .foregroundStyle(.secondary)
                if let account = store.account {
                    Text("Settings for \(account).")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to keep these settings per account — changes now apply to this launch only.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle(
                    macLocalizedString("macos.language.public_to_scripts"),
                    isOn: publicBinding()
                )
                .help(macLocalizedString("macos.language.public_to_scripts_help"))
            }

            Section {
                Text(macLocalizedString("macos.language.honest_line_1"))
                    .foregroundStyle(.secondary)
                Text(macLocalizedString("macos.language.honest_line_2"))
                    .foregroundStyle(.secondary)
            }

            if store.preference.purgeCacheOnNextStartup {
                Section {
                    Text(macLocalizedString("macos.language.purge_pending"))
                    Text("The macOS shell has no inventory-name cache yet, so there is nothing to purge here — the flag stays set until the cache lands, and is never cleared without a real purge.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button(macLocalizedString("macos.language.apply")) {
                    applyDraft()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft == nil)
                .help("Save the language choice for this account and tell the grid.")
            } footer: {
                Text(adapter.statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button(macLocalizedString("macos.language.reset")) {
                    store.resetToViewerDefaults()
                    draft = nil
                    onChange?(.viewerDefaults)
                    let resolved = MacLanguageResolver.resolve(
                        preference: MacLanguagePreference.defaultCode,
                        systemLanguage: macSystemLanguage())
                    adapter.noteApplied(
                        preference: .viewerDefaults,
                        resolvedCode: resolved,
                        account: store.account)
                }
                .help("Restore the default: follow the system language, public to scripts.")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
        .onChange(of: store.preference) { _, _ in draft = nil }
        .onChange(of: store.account) { _, _ in draft = nil }
    }

    /// What the core will resolve for the STORED preference, in
    /// the pane's own words: the native name plus the code, read
    /// from the same system language the core's Apple actual
    /// reads — so the preview and the session agree. Uses the
    /// draft while one is open, so the preview shows what Apply
    /// will save.
    private var resolvedDisplayName: String {
        let resolved = MacLanguageResolver.resolve(
            preference: (draft ?? store.preference).language,
            systemLanguage: macSystemLanguage())
        return "\(MacLanguageResolver.nativeName(resolved)) (\(resolved))"
    }

    /// The "System language" row's parenthetical (spec T5): what
    /// "default" resolves to against this Mac's system language —
    /// independent of the draft, so the row always names the
    /// language "follow the system" actually means here.
    private var systemDefaultDisplayName: String {
        let resolved = MacLanguageResolver.resolve(
            preference: MacLanguagePreference.defaultCode,
            systemLanguage: macSystemLanguage())
        return "\(MacLanguageResolver.nativeName(resolved)) (\(resolved))"
    }

    /// Apply (D-LANG-3, spec §5 order): persist the per-account
    /// file FIRST, then push into a live session, then the status
    /// line. A failed file write surfaces in the log and stops
    /// here — the session value is not changed when the file did
    /// not persist (the store's `update` writes before the
    /// `onChange` push runs). Pre-login there is no session: the
    /// file is written, the push is staged, and the status line
    /// says "The grid is told when you connect."
    private func applyDraft() {
        guard let next = draft else { return }
        store.update(next)
        onChange?(next)
        let resolved = MacLanguageResolver.resolve(
            preference: next.language,
            systemLanguage: macSystemLanguage())
        adapter.noteApplied(
            preference: next, resolvedCode: resolved, account: store.account)
        draft = nil
    }

    /// A binding onto the DRAFT language code (D-LANG-3): moving
    /// the picker edits the draft only — the store, the file, and
    /// the session are untouched until Apply. The stored value is
    /// always the catalogue code (`"default"` / `"en"` / `"fr"` /
    /// `"ja"`), never the resolved code and never a label
    /// (spec §4, K-LANG-4).
    private func languageBinding() -> Binding<String> {
        Binding(
            get: { (draft ?? store.preference).language },
            set: { newValue in
                var next = draft ?? store.preference
                next.language = newValue
                draft = next
            }
        )
    }

    /// A binding onto the DRAFT public-to-scripts flag: same
    /// draft-only rule as the language code.
    private func publicBinding() -> Binding<Bool> {
        Binding(
            get: { (draft ?? store.preference).languageIsPublic },
            set: { newValue in
                var next = draft ?? store.preference
                next.languageIsPublic = newValue
                draft = next
            }
        )
    }
}

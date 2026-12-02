import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift
// and the other *SessionAdapter.swift files) that touches the
// generated framework for U-63. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/I18N-MACOS.md — it has NOT been compiled against a built
// framework (no Xcode on this VM; base Apple targets UNVERIFIED),
// and no live `ViewerSession` exists in the shell yet (cycle 1), so
// no live session exists to construct this adapter with. The adapter
// takes the session as an init parameter on purpose: it cannot be
// used before a session exists, and it never opens a UDP circuit or
// a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `LinkpointBase.LanguagePreference(language:languageIsPublic:
//     purgeCacheOnNextStartup:)` — Kotlin data class
//     (`LanguagePreference.kt:21`), three fields, defaults
//     `"default"` / `true` / `false` (defaults do NOT cross into
//     Swift, so all three are passed explicitly here);
//   * `session.updateLanguagePreference(preference:)` —
//     (ViewerSession.kt:2334) — a plain (non-suspend) function: it
//     sets the preference, sets the purge flag when the resolved
//     language changes, and launches the cap POST on the session
//     scope itself;
//   * `session.loadLanguagePreference(text:)` (:2344) — takes a
//     nullable String; confirm the Swift spelling accepts nil;
//   * `session.resolvedLanguage()` (:2322) — returns the resolved
//     catalogue code for the current preference + this host's
//     system language;
//   * `session.languagePreference.value` — `StateFlow<
//     LanguagePreference>` read (ViewerSession.kt:537-538); the
//     `.value` read follows the text-mode adapter's
//     `session.textModeSettings.value` pattern — confirm the
//     StateFlow export spelling and that `.language` /
//     `.languageIsPublic` / `.purgeCacheOnNextStartup` read as
//     spelled here;
//   * `session.languagePreferenceText()` (:2351) and
//     `session.markLanguageCachePurged()` (:2354) — the purge-flag
//     pair (EXT-8308);
//   * `session.updateAgentLanguage()` (:2368) is SUSPEND — the
//     core launches it from `updateLanguagePreference`
//     (preference change) and from `startCaps` (login / region
//     change, :1077). The shell calls it DIRECTLY only to force
//     a re-POST after a public-only flip (D-U63-C4 — see
//     `repostAgentLanguage`, below); no other shell path calls
//     it. TODO(first-Xcode-build): confirm the suspend export
//     spelling used there — the trailing-closure call is written
//     against the standard Kotlin/Native shape
//     (`updateAgentLanguage(completionHandler:)` with a
//     `(KotlinBoolean?, Error?) -> Void` completion for a
//     `suspend fun` returning Boolean); if the generated header
//     spells the result `Bool?` instead, correct the closure
//     signature in `repostAgentLanguage` and nowhere else.
// Do NOT work around a mismatch by re-implementing the resolve
// ladder, the cap POST, or the preference format in Swift: shared
// behaviour travels via linkpoint-base, always. The shell hands the
// core the stored code and reads back the RESULT.

import LinkpointBase

// MARK: - The adapter

/// The U-63 half of the base session, behind a class the session
/// cycle drives once a session is connected. Constructed with the
/// live `ViewerSession` — never before one exists.
///
/// Threading: the core sends the UpdateAgentLanguage POST on the
/// session's own scope (`updateLanguagePreference` launches it
/// when the resolved language changes; `startCaps` calls it after
/// login / region change). This adapter adds no thread of its own
/// and never blocks on the network: `applyPreference` returns as
/// soon as the core has the new preference — the POST is the
/// session's work, and a failed POST is silent by design (the grid
/// keeps the last language either way; a region that does not offer
/// the cap returns false. OpenSim 0.9.3.0 DOES offer
/// UpdateAgentLanguage once requested — the U-63 live leg proved
/// it, so the POST is live there, not a no-op; the old "does not
/// offer the cap" line was the stale K-LANG-3 claim, corrected in
/// the docs in cycle 27 and here in cycle 66).
///
/// Purge rule (EXT-8308): `markPurged` is called ONLY after the
/// shell has actually purged its inventory-name cache. The macOS
/// shell has no inventory-name cache yet — the session cycle must
/// NOT call `markPurged` until the cache lands. Clearing the flag
/// without a purge would silently drop the retranslation the flag
/// exists to trigger.
final class LinkpointBaseLanguageAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Preference

    /// Push the shell's preference into the core
    /// (`ViewerSession.updateLanguagePreference`). The shell
    /// persists it (`MacLanguagePreferenceStore`); the core owns
    /// the shape, the resolve, the purge flag, and the cap POST.
    /// Call on connect (after `loadStoredPreference`, below) and
    /// after every Settings-window Apply while connected.
    /// Settings are per-account and survive disconnect — the core
    /// never clears them, so the session cycle re-applies the
    /// stored value on every connect.
    ///
    /// D-U63-C4 / K-LANG-9 (language-section spec §5 step 4): the
    /// core posts only on a RESOLVED-language change, so a
    /// public-only flip needs the shell to force the re-POST —
    /// the bridge does NOT do this (Main.kt :2146 calls only
    /// `updateLanguagePreference`), and the macOS shell must not
    /// reproduce the bridge gap. The old preference + resolved
    /// code are captured BEFORE applying, then compared: same
    /// resolved language + changed `languageIsPublic` →
    /// `repostAgentLanguage()`.
    func applyPreference(_ preference: MacLanguagePreference) {
        let oldPreference = currentPreference()
        let oldResolved = resolvedLanguage()
        session.updateLanguagePreference(preference: LinkpointBase.LanguagePreference(
            language: preference.language,
            languageIsPublic: preference.languageIsPublic,
            purgeCacheOnNextStartup: preference.purgeCacheOnNextStartup))
        if resolvedLanguage() == oldResolved
            && preference.languageIsPublic != oldPreference.languageIsPublic {
            repostAgentLanguage()
        }
    }

    /// Force the `UpdateAgentLanguage` cap POST after a
    /// public-only flip (D-U63-C4): the resolved language did not
    /// change, so `updateLanguagePreference` launched no POST and
    /// the grid would never learn the new `language_is_public`.
    /// The core owns the POST; this only re-invokes it. A failed
    /// POST is silent by design (the grid keeps the last
    /// language) — the completion is deliberately ignored.
    func repostAgentLanguage() {
        session.updateAgentLanguage { _, _ in }
    }

    /// Load the stored preference from the shell's per-account
    /// file text into the session (`ViewerSession.
    /// loadLanguagePreference`). Null/blank text loads the
    /// defaults. Call once, on connect, before `applyPreference` —
    /// the file is the shell's record; the session starts empty.
    func loadStoredPreference(text: String?) {
        session.loadLanguagePreference(text: text)
    }

    /// The core's current preference, read on demand
    /// (`ViewerSession.languagePreference`). The session cycle
    /// reads this after attaching so the store can sync the
    /// purge flag back (`MacLanguagePreferenceStore.
    /// syncFromSessionText`) — the two can disagree until the
    /// cycle syncs, because the core sets the flag and the file
    /// does not know yet.
    func currentPreference() -> MacLanguagePreference {
        let core = session.languagePreference.value
        return MacLanguagePreference(
            language: core.language,
            languageIsPublic: core.languageIsPublic,
            purgeCacheOnNextStartup: core.purgeCacheOnNextStartup)
    }

    /// The resolved UI-language catalogue code for the current
    /// preference + this host's system language
    /// (`ViewerSession.resolvedLanguage`).
    func resolvedLanguage() -> String {
        session.resolvedLanguage()
    }

    /// Serializes the session's current preference for the
    /// shell's per-account file (`ViewerSession.
    /// languagePreferenceText`). The session cycle writes this
    /// back through the store after attaching, so the purge flag
    /// survives relogin.
    func preferenceText() -> String {
        session.languagePreferenceText()
    }

    // MARK: Cache purge (EXT-8308)

    /// Whether the session wants its inventory-name cache purged
    /// on the next startup — the flag the core sets when the
    /// resolved language changes. Read by the session cycle after
    /// attaching; the Settings pane shows it from the store.
    var purgePending: Bool {
        session.languagePreference.value.purgeCacheOnNextStartup
    }

    /// Clears the cache-purge flag after the shell has purged the
    /// inventory-name cache (`ViewerSession.
    /// markLanguageCachePurged`). Do NOT call until a real purge
    /// has happened — the macOS shell has no inventory-name cache
    /// yet, so this stays uncalled until the cache lands.
    func markPurged() {
        session.markLanguageCachePurged()
    }
}

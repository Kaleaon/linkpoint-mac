import Foundation

// Mirror cycle 620 test vectors: @Observable batch 6
// (4 settings stores). Pure checks plus isolated-suite /
// signed-out store instances; no sockets, no shared
// defaults, signed-out file stores write nothing.

@MainActor
enum MacObservable620TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy620.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy620.migratedAfterBatch == 23)
        check("remaining-approx",
            MacObservablePolicy620.remainingApprox == 73)
        check("suppress-equal-persisted",
            MacObservablePolicy620.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true,
                errorPendingRetry: false))
        check("no-suppress-error-retry",
            !MacObservablePolicy620.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true,
                errorPendingRetry: true))
        check("no-suppress-unequal",
            !MacObservablePolicy620.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true,
                errorPendingRetry: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy620.mayIgnore(
                isReadByView: true))

        let suite = "linkpoint.c620.vectors"
        guard let defaults = UserDefaults(suiteName: suite)
        else { return failures + ["suite"] }
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        // Accessibility: signed out, equal update is a
        // no-op, a flip applies in memory only.
        let accessibility = MacAccessibilitySettingsStore()
        check("accessibility-no-account",
            accessibility.account == nil)
        let accessibilityBefore = accessibility.settings
        accessibility.update(accessibilityBefore)
        check("accessibility-equal-noop",
            accessibility.settings == accessibilityBefore)
        var accessibilityNext = accessibilityBefore
        accessibilityNext.highContrast =
            !accessibilityBefore.highContrast
        accessibility.update(accessibilityNext)
        check("accessibility-flip",
            accessibility.settings == accessibilityNext)
        accessibility.setAccount(nil)
        check("accessibility-setaccount-nil-noop",
            accessibility.account == nil)

        // Client AO: signed out, equal update no-op,
        // toggle flips, error stays nil on success.
        let clientAo = MacClientAoStore()
        check("clientao-no-account",
            clientAo.account == nil)
        check("clientao-no-error",
            clientAo.lastError == nil)
        clientAo.update(clientAo.profile)
        check("clientao-equal-noop",
            clientAo.profile == .viewerDefaults)
        clientAo.setEnabled(!clientAo.profile.enabled)
        check("clientao-toggle",
            clientAo.profile.enabled
                != MacClientAoProfile.viewerDefaults.enabled)
        check("clientao-error-reset",
            clientAo.lastError == nil)
        clientAo.setAccount(nil)
        check("clientao-setaccount-nil-noop",
            clientAo.account == nil)

        // Language: signed out, equal update and equal
        // session sync are no-ops.
        let language = MacLanguagePreferenceStore()
        check("language-no-account",
            language.account == nil)
        language.update(language.preference)
        check("language-equal-noop",
            language.preference == .viewerDefaults)
        language.setAccount(nil)
        check("language-setaccount-nil-noop",
            language.account == nil)

        // Graphics: isolated defaults, signed out, equal
        // update no-op, absent-preset delete no-op.
        let graphics = MacGraphicsQualitySettingsStore(
            defaults: defaults)
        check("graphics-no-account",
            graphics.account == nil)
        graphics.update(graphics.settings)
        check("graphics-equal-noop",
            graphics.settings == .trunkDefaults)
        graphics.deleteSavedPreset(named: "absent-c620")
        check("graphics-delete-absent-noop",
            graphics.savedPresets.isEmpty)
        graphics.setAccount(nil)
        check("graphics-setaccount-nil-noop",
            graphics.account == nil)
        return failures
    }
}

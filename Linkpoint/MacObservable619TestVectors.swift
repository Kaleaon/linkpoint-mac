import Foundation

// Mirror cycle 619 test vectors: @Observable batch 5
// (4 settings stores). Pure checks plus isolated-suite /
// signed-out store instances; no sockets, no shared
// defaults, signed-out file stores write nothing.

@MainActor
enum MacObservable619TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy619.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy619.migratedAfterBatch == 19)
        check("remaining-approx",
            MacObservablePolicy619.remainingApprox == 77)
        check("suppress-equal-persisted",
            MacObservablePolicy619.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unequal",
            !MacObservablePolicy619.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true))
        check("never-ignore-ui-read",
            !MacObservablePolicy619.mayIgnore(
                isReadByView: true))

        let suite = "linkpoint.c619.vectors"
        guard let defaults = UserDefaults(suiteName: suite)
        else { return failures + ["suite"] }
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        // Adaptive: flip persists, equal is a no-op,
        // out-of-range fps normalizes before compare.
        let adaptive = MacAdaptiveOptimizationSettingsStore(
            defaults: defaults)
        check("adaptive-default", adaptive.settings.enabled)
        var adaptiveNext = adaptive.settings
        adaptiveNext.enabled = false
        adaptive.update(adaptiveNext)
        check("adaptive-flip", !adaptive.settings.enabled)
        adaptive.update(adaptive.settings)
        check("adaptive-equal-noop",
            !adaptive.settings.enabled)
        adaptive.resetToViewerDefaults()
        check("adaptive-reset", adaptive.settings.enabled)

        // World input / recording: signed out holds
        // defaults, equal updates are no-ops, account nil.
        let worldInput = MacWorldInputSettingsStore()
        check("worldinput-no-account",
            worldInput.account == nil)
        worldInput.update(worldInput.settings)
        check("worldinput-equal-noop",
            worldInput.settings == .viewerDefaults)
        worldInput.setAccount(nil)
        check("worldinput-setaccount-nil-noop",
            worldInput.account == nil)

        let recording = MacRecordingConsentStore()
        check("recording-no-account",
            recording.account == nil)
        recording.update(recording.consent)
        check("recording-equal-noop",
            recording.consent == .viewerDefaults)
        recording.setAccount(nil)
        check("recording-setaccount-nil-noop",
            recording.account == nil)

        // Photo: signed out, defaults, equal update keeps
        // the loaded value exactly.
        let photo = MacPhotoSettingsStore(defaults: defaults)
        check("photo-no-account", photo.account == nil)
        photo.update(photo.settings)
        check("photo-equal-noop",
            photo.settings == .viewerDefaults)
        photo.setAccount(nil)
        check("photo-setaccount-nil-noop",
            photo.account == nil)
        return failures
    }
}

import Foundation

// Mirror cycle 618 test vectors: @Observable batch 4
// (4 settings stores). Pure checks plus isolated-suite
// store instances; no sockets, no shared defaults,
// signed-out file stores write nothing.

@MainActor
enum MacObservable618TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy618.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy618.migratedAfterBatch == 15)
        check("remaining-approx",
            MacObservablePolicy618.remainingApprox == 81)
        check("suppress-equal-persisted",
            MacObservablePolicy618.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unequal",
            !MacObservablePolicy618.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true))
        check("never-ignore-ui-read",
            !MacObservablePolicy618.mayIgnore(
                isReadByView: true))

        let suite = "linkpoint.c618.vectors"
        guard let defaults = UserDefaults(suiteName: suite)
        else { return failures + ["suite"] }
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        // Media playback: flip persists, equal is a no-op.
        let media = MacMediaPlaybackSettingsStore(
            defaults: defaults)
        check("media-default", media.settings.mediaAutoPlayEnable)
        var mediaNext = media.settings
        mediaNext.mediaAutoPlayEnable = false
        media.update(mediaNext)
        check("media-flip", !media.settings.mediaAutoPlayEnable)
        media.update(media.settings)
        check("media-equal-noop",
            !media.settings.mediaAutoPlayEnable)
        media.resetToViewerDefaults()
        check("media-reset", media.settings.mediaAutoPlayEnable)

        // Movement: signed out holds defaults, equal
        // updates are no-ops, account starts nil.
        let movement = MacMovementControlStore(
            defaults: defaults)
        check("movement-no-account", movement.account == nil)
        movement.updateStyle(movement.movementControlStyle)
        check("movement-style-equal-noop",
            movement.movementControlStyle == .viewerDefault)
        movement.updateMode(movement.joystickHorizontalMode)
        check("movement-mode-equal-noop",
            movement.joystickHorizontalMode == .viewerDefault)

        // Game control / voice: signed out, defaults,
        // equal update keeps the loaded value exactly.
        let game = MacGameControlSettingsStore()
        check("game-no-account", game.account == nil)
        game.update(game.settings)
        check("game-equal-noop",
            game.settings == .viewerDefaults)
        game.setAccount(nil)
        check("game-setaccount-nil-noop", game.account == nil)

        let voice = MacVoiceProcessingSettingsStore()
        check("voice-no-account", voice.account == nil)
        voice.update(voice.settings)
        check("voice-equal-noop",
            voice.settings == .viewerDefaults)
        voice.setAccount(nil)
        check("voice-setaccount-nil-noop", voice.account == nil)
        return failures
    }
}

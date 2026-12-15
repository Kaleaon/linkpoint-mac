import Foundation

// Mirror cycle 616 test vectors: @Observable batch 2
// (6 settings stores). Pure checks plus isolated-suite
// store instances; no sockets, no shared defaults.

@MainActor
enum MacObservable616TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy616.batchStores.count == 6)
        check("migrated-after",
            MacObservablePolicy616.migratedAfterBatch == 7)
        check("remaining-approx",
            MacObservablePolicy616.remainingApprox == 89)
        check("suppress-equal-persisted",
            MacObservablePolicy616.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unequal",
            !MacObservablePolicy616.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unpersisted",
            !MacObservablePolicy616.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: false))
        check("ignore-internal",
            MacObservablePolicy616.mayIgnore(
                isReadByView: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy616.mayIgnore(
                isReadByView: true))

        let suite = "linkpoint.c616.vectors"
        guard let defaults = UserDefaults(suiteName: suite)
        else { return failures + ["suite"] }
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        // Hud: flip persists, equal update is a no-op.
        let hud = HudSettingsStore(
            account: "Vector Tester", defaults: defaults)
        check("hud-default", hud.settings.showHudAttachments)
        var hudNext = hud.settings
        hudNext.showHudAttachments = false
        hud.update(hudNext)
        check("hud-flip", !hud.settings.showHudAttachments)
        hud.update(hud.settings)
        check("hud-equal-noop",
            !hud.settings.showHudAttachments)
        hud.resetToViewerDefaults()
        check("hud-reset", hud.settings.showHudAttachments)

        // Glow / Diagnostics / AO / Poser: equal update
        // keeps the loaded value exactly.
        let glow = MacGlowSettingsStore(defaults: defaults)
        let glowBefore = glow.settings
        glow.update(glowBefore)
        check("glow-equal-noop", glow.settings == glowBefore)

        let diag = DiagnosticsSettingsStore(
            defaults: defaults)
        let diagBefore = diag.settings
        diag.update(diagBefore)
        check("diag-equal-noop", diag.settings == diagBefore)
        check("diag-endpoint",
            !diag.effectiveEndpoint.isEmpty)

        let ao = AnimationOverrideSettingsStore(
            defaults: defaults)
        check("ao-no-account", ao.account == nil)
        ao.update(ao.settings)
        check("ao-equal-noop",
            ao.settings == .viewerDefaults)

        let poser = PoserSettingsStore(defaults: defaults)
        check("poser-no-account", poser.account == nil)
        poser.update(poser.settings)
        check("poser-equal-noop",
            poser.settings == .viewerDefaults)

        // Aurora: forcePreview is session-only tracked
        // state, stripped from persisted settings.
        let aurora = MacAuroraSettingsStore(
            defaults: defaults)
        check("aurora-preview-off", !aurora.forcePreview)
        aurora.forcePreview = true
        check("aurora-effective-folds",
            aurora.effectiveSettings.skyAuroraForcePreview)
        check("aurora-stored-stripped",
            !aurora.settings.skyAuroraForcePreview)
        aurora.resetToViewerDefaults()
        check("aurora-reset", !aurora.forcePreview)
        return failures
    }
}

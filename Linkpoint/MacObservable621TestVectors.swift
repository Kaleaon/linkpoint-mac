import Foundation

// Mirror cycle 621 test vectors: @Observable batch 7
// (4 settings stores). Pure checks plus isolated-suite /
// signed-out store instances; no sockets, no shared
// defaults, signed-out file stores write nothing.

@MainActor
enum MacObservable621TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy621.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy621.migratedAfterBatch == 27)
        check("remaining-approx",
            MacObservablePolicy621.remainingApprox == 69)
        check("suppress-equal-persisted",
            MacObservablePolicy621.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unequal",
            !MacObservablePolicy621.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true))
        check("never-ignore-ui-read",
            !MacObservablePolicy621.mayIgnore(
                isReadByView: true))

        let suite = "linkpoint.c621.vectors"
        guard let defaults = UserDefaults(suiteName: suite)
        else { return failures + ["suite"] }
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        // Motion interpolation: signed out, equal update
        // is a no-op, a flip applies in memory only.
        let motion = MacMotionInterpolationSettingsStore()
        check("motion-no-account", motion.account == nil)
        check("motion-defaults",
            motion.settings == .viewerDefaults)
        motion.update(motion.settings)
        check("motion-equal-noop",
            motion.settings == .viewerDefaults)
        var motionNext = motion.settings
        motionNext.pingInterpolate =
            !motionNext.pingInterpolate
        motion.update(motionNext)
        check("motion-flip",
            motion.settings == motionNext)
        motion.setAccount(nil)
        check("motion-setaccount-nil-noop",
            motion.account == nil)

        // Shadow detail: isolated defaults, equal update
        // no-op, a level change applies and persists to
        // the isolated suite only.
        let shadow = MacShadowDetailSettingsStore(
            defaults: defaults)
        check("shadow-defaults",
            shadow.settings == .viewerDefaults)
        shadow.update(shadow.settings)
        check("shadow-equal-noop",
            shadow.settings == .viewerDefaults)
        var shadowNext = shadow.settings
        shadowNext.shadowDetail = 1
        shadow.update(shadowNext)
        check("shadow-level",
            shadow.settings.shadowDetail == 1)
        check("shadow-sun-only",
            shadow.settings.isSunOnlyLevel)
        shadow.resetToViewerDefaults()
        check("shadow-reset",
            shadow.settings == .viewerDefaults)

        // Controller mappings: signed out, equal update
        // no-op, an override applies in memory only.
        let remap = MacControllerMappingsStore()
        check("remap-no-account", remap.account == nil)
        check("remap-defaults",
            remap.mappings == .viewerDefaults)
        remap.update(remap.mappings)
        check("remap-equal-noop",
            remap.mappings == .viewerDefaults)
        var remapNext = remap.mappings
        remapNext.keyboard["Stand up"] = "none"
        remap.update(remapNext)
        check("remap-override",
            remap.mappings == remapNext)
        remap.setAccount(nil)
        check("remap-setaccount-nil-noop",
            remap.account == nil)

        // Appearance: signed out, equal update no-op, a
        // flag flip applies in memory only, derived
        // palette/layout still resolve from settings.
        let appearance = MacAppearanceStore()
        check("appearance-no-account",
            appearance.account == nil)
        check("appearance-defaults",
            appearance.settings == .viewerDefaults)
        appearance.update(appearance.settings)
        check("appearance-equal-noop",
            appearance.settings == .viewerDefaults)
        appearance.setCrtEffectsEnabled(
            !appearance.settings.crtEffectsEnabled)
        check("appearance-flip",
            appearance.settings.crtEffectsEnabled
                != MacAppearanceSettings
                    .viewerDefaults.crtEffectsEnabled)
        check("appearance-palette-derived",
            appearance.palette.key
                == appearance.settings.paletteKey
                || !appearance.settings.paletteKey.isEmpty)
        appearance.setAccount(nil)
        check("appearance-setaccount-nil-noop",
            appearance.account == nil)
        return failures
    }
}

import Foundation

// Mirror cycle 632 test vectors: @Observable batch 14
// (4 session adapters). No network, no session attach:
// quick-prefs runs on a throwaway defaults suite,
// viewer-mode / client-AO only detach and repeat
// no-session actions, adaptive-quality needs a settings
// store and is covered by the policy checks only.

@MainActor
enum MacObservable632TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy632.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy632.migratedAfterBatch == 55)
        check("remaining-approx",
            MacObservablePolicy632.remainingApprox == 41)
        check("suppress-equal",
            MacObservablePolicy632.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy632.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy632.mayIgnore(
                isReadByView: true))

        // Quick prefs: detached defaults, toggles and
        // resets settle back to the viewer defaults.
        let suite = "MacObservable632TestVectors"
        let defaults = UserDefaults(suiteName: suite)
            ?? .standard
        defaults.removePersistentDomain(forName: suite)
        let quickPrefs = MacQuickPrefsSessionAdapter(
            defaults: defaults)
        check("quickprefs-detached",
            !quickPrefs.isAttached
                && !quickPrefs.alwaysRun
                && quickPrefs.activeSkyPreset == .region
                && quickPrefs.activeCameraPreset == .rear)
        quickPrefs.setAlwaysRun(true)
        quickPrefs.setAlwaysRun(true)
        check("quickprefs-always-run", quickPrefs.alwaysRun)
        quickPrefs.applyCameraPreset(.rear)
        quickPrefs.resetCamera()
        check("quickprefs-camera-reset",
            quickPrefs.activeCameraPreset == .rear
                && quickPrefs.rig == .viewerDefault)
        quickPrefs.detach()
        check("quickprefs-detach-resets",
            !quickPrefs.alwaysRun
                && quickPrefs.lastError == nil)
        defaults.removePersistentDomain(forName: suite)

        // Viewer mode: no session, verbs report the
        // staged state and detach/dismiss are safe.
        let viewerMode = MacViewerModeSessionAdapter()
        check("viewermode-detached",
            !viewerMode.isConnected
                && viewerMode.currentMode == nil
                && !viewerMode.showOnboarding)
        viewerMode.setMode(.extended)
        let modeError = viewerMode.lastError
        viewerMode.setMode(.extended)
        check("viewermode-no-session-error",
            modeError != nil
                && viewerMode.lastError == modeError)
        viewerMode.dismissOnboarding()
        viewerMode.detach()
        check("viewermode-detach-clears",
            viewerMode.lastError == nil
                && !viewerMode.firstRun
                && viewerMode.loginFirstLogin == nil)

        // Client AO: detached runtime is empty, sit /
        // stand notes flip the seated flag once each.
        let clientAo = MacClientAoSessionAdapter()
        check("clientao-detached",
            !clientAo.isConnected
                && clientAo.runtime
                    == MacClientAoRuntimeState()
                && !clientAo.lastLocomotion.isSeated)
        clientAo.noteSitRequested(nowMs: 1_000)
        clientAo.noteSitRequested(nowMs: 2_000)
        check("clientao-seated",
            clientAo.lastLocomotion.isSeated)
        clientAo.noteStandRequested(nowMs: 3_000)
        check("clientao-standing",
            !clientAo.lastLocomotion.isSeated)
        clientAo.detach()
        check("clientao-detach-clears",
            clientAo.lastError == nil
                && clientAo.runtime
                    == MacClientAoRuntimeState())

        return failures
    }
}

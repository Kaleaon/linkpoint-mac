import Foundation

// Mirror cycle 637 test vectors: @Observable batch 19
// (4 stores). No network, no session attach: adapters are
// exercised handler-less (staged), the monitor start/stop
// only. MacAutoBugReporter is not constructed here — its
// init restores from the diagnostics store on disk; its
// migration is pinned by the policy checks + wrapper grep.

@MainActor
enum MacObservable637TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy637.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy637.migratedAfterBatch == 75)
        check("remaining-approx",
            MacObservablePolicy637.remainingApprox == 21)
        check("suppress-equal",
            MacObservablePolicy637.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy637.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy637.mayIgnore(
                isReadByView: true))

        // Language: handler-less pushes stage, repeat login
        // token is a no-op, logout resets repeatably.
        let language = MacLanguageAdapter()
        check("language-detached",
            language.pushState == .notPushed)
        language.pushNow(preference: MacLanguagePreference())
        language.pushNow(preference: MacLanguagePreference())
        check("language-staged",
            language.pushState == .staged)
        language.pushOnLogin(
            preference: MacLanguagePreference(), loginToken: "t1")
        language.pushOnLogin(
            preference: MacLanguagePreference(), loginToken: "t1")
        check("language-one-push-per-login",
            language.pushState == .staged)
        language.noteLoggedOut()
        language.noteLoggedOut()
        check("language-repeat-logout",
            language.pushState == .notPushed)

        // Recording consent: same staged/reset contract.
        let consent = MacRecordingConsentAdapter()
        check("consent-detached",
            consent.pushState == .notPushed)
        consent.pushNow(consent: true)
        consent.pushNow(consent: true)
        check("consent-staged",
            consent.pushState == .staged)
        consent.noteLoggedOut()
        consent.noteLoggedOut()
        check("consent-repeat-logout",
            consent.pushState == .notPushed)

        // Display/power monitor: telemetry readable detached,
        // battery-saver flag folds in, start/stop repeatable.
        let monitor = MacDisplayPowerMonitor()
        check("monitor-detached",
            monitor.telemetry.refreshRateHz > 0
                && !monitor.telemetry.powerState
                    .appBatterySaver)
        monitor.updateAppBatterySaver(true)
        monitor.updateAppBatterySaver(true)
        check("monitor-battery-saver",
            monitor.telemetry.powerState.appBatterySaver)
        monitor.start()
        monitor.start()
        monitor.stop()
        monitor.stop()
        check("monitor-repeat-start-stop",
            monitor.telemetry.refreshRateHz > 0)
        return failures
    }
}

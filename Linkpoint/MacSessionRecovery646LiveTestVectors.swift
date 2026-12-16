import Foundation

// Mirror cycle 646 test vectors: live-wiring state machine
// (exactly-once ingest/retry, background/offline deferral,
// dismissal, recovered transient). No window, no session.

enum MacSessionRecovery646LiveTestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias Snap = MacSessionRecovery645.Snapshot
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        let core = MacSessionRecovery646Core()
        check("idle-hidden", !core.bannerVisible(now: t0))

        let failed = Snap(phase: .failed, attempts: 3,
                          maxRetries: 3, canRetry: true)
        check("ingest-once", core.ingest(failed, now: t0)
            && !core.ingest(failed, now: t0))
        check("failed-visible", core.bannerVisible(now: t0)
            && core.presentation.retryMenuEnabled)

        // Offline retry defers without burning the episode.
        var offline = failed
        offline.isOnline = false
        core.ingest(offline, now: t0)
        check("offline-defers",
            core.requestRetry(appActive: true) == .deferredOffline
            && core.pendingRetry)
        check("offline-no-flush",
            !core.flushDeferredRetry(appActive: true))
        core.ingest(failed, now: t0)
        check("online-flush-once",
            core.flushDeferredRetry(appActive: true)
            && !core.flushDeferredRetry(appActive: true))
        check("retry-exactly-once",
            core.requestRetry(appActive: true) == .denied)

        // Background deferral on a fresh episode.
        core.ingest(Snap(phase: .reconnecting, attempts: 1,
                         maxRetries: 3), now: t0)
        check("attempt-banner", core.bannerVisible(now: t0)
            && core.presentation.showsProgress)
        core.ingest(failed, now: t0)
        check("background-defers",
            core.requestRetry(appActive: false)
                == .deferredBackground)
        check("background-flush-once",
            core.flushDeferredRetry(appActive: true)
            && core.requestRetry(appActive: true) == .denied)

        // Dismissal is per-episode; a new failure re-shows.
        core.dismiss()
        check("dismissed-hidden", !core.bannerVisible(now: t0))
        core.ingest(Snap(phase: .reconnecting, attempts: 1,
                         maxRetries: 3), now: t0)
        core.ingest(failed, now: t0)
        check("new-episode-reshows", core.bannerVisible(now: t0))

        // Recovered is transient.
        core.ingest(Snap(phase: .recovered), now: t0)
        check("recovered-visible", core.bannerVisible(now: t0))
        check("recovered-expires", !core.bannerVisible(
            now: t0.addingTimeInterval(
                MacSessionRecovery646Core
                    .recoveredTransientSeconds + 1)))

        // Waiting-for-network presentation while offline.
        core.ingest(Snap(phase: .reconnecting, attempts: 2,
                         maxRetries: 3, isOnline: false), now: t0)
        check("waiting-network",
            core.presentation.messageKey
                == "session.recovery.waiting_network"
            && !core.presentation.showsProgress)

        core.reset()
        check("reset-idle", !core.bannerVisible(now: t0)
            && !core.pendingRetry)
        return failures
    }
}

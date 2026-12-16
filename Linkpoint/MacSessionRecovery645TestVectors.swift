import Foundation

// Mirror cycle 645 test vectors: base session-recovery
// contract (f9daa792..4d4101fc) in macOS presentation
// form. No network, no session.

enum MacSessionRecovery645TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias R = MacSessionRecovery645

        check("budgets", R.maxEventQueueRecoveries == 3
            && R.capsRecoveryMaxRetries == 3
            && R.circuitRecoveryMaxRetries == 2
            && R.eventQueueMaxConsecutiveFailures == 5
            && R.eventQueueRetryBaseDelayMs == 1_000)

        check("recovering-maps-reconnecting",
            R.shellState(baseRecovering: true,
                         current: .connected) == .reconnecting)
        check("recovering-end-connected",
            R.shellState(baseRecovering: false,
                         current: .reconnecting) == .connected)
        check("recovering-end-preserves-others",
            R.shellState(baseRecovering: false,
                         current: .loggingOut) == .loggingOut
            && R.shellState(baseRecovering: false,
                            current: .disconnected)
                == .disconnected)

        let idle = R.presentation(R.Snapshot())
        check("idle-hidden", !idle.bannerVisible
            && !idle.retryMenuEnabled && idle.messageKey == nil)

        let detecting = R.presentation(R.Snapshot(
            phase: .detecting, maxRetries: 3))
        check("detecting-banner", detecting.bannerVisible
            && detecting.messageKey == "session.reconnecting"
            && detecting.showsProgress
            && !detecting.dismissible
            && !detecting.retryMenuEnabled)

        let attempt = R.presentation(R.Snapshot(
            phase: .reconnecting, attempts: 2, maxRetries: 3))
        check("attempt-key", attempt.messageKey
            == "session.reconnecting.attempt")

        let offline = R.presentation(R.Snapshot(
            phase: .reconnecting, attempts: 2, maxRetries: 3,
            isOnline: false))
        check("offline-waiting", offline.messageKey
            == "session.recovery.waiting_network"
            && !offline.showsProgress && offline.bannerVisible)

        let recovered = R.presentation(R.Snapshot(
            phase: .recovered))
        check("recovered-transient", recovered.bannerVisible
            && recovered.messageKey == "session.recovered"
            && recovered.transient && recovered.dismissible
            && !recovered.retryMenuEnabled)

        let failedRetry = R.presentation(R.Snapshot(
            phase: .failed, attempts: 3, maxRetries: 3,
            canRetry: true))
        check("failed-retry-enabled", failedRetry.bannerVisible
            && failedRetry.messageKey
                == "session.recovery.failed"
            && failedRetry.retryMenuEnabled
            && failedRetry.retryBannerButtonVisible
            && failedRetry.dismissible && !failedRetry.transient)

        let failedNoRetry = R.presentation(R.Snapshot(
            phase: .failed, attempts: 3, maxRetries: 3))
        check("failed-no-retry", !failedNoRetry.retryMenuEnabled
            && !failedNoRetry.retryBannerButtonVisible)

        check("retry-menu", R.retryMenuTitleKey
            == "session.retry_reconnect"
            && R.retryMenuShortcut == "cmd-shift-r")

        check("eq-healthy", R.eventQueueStep(
            httpStatus: 200, consecutiveFailures: 4)
            == .healthyReset)
        check("eq-held-poll-healthy", R.eventQueueStep(
            httpStatus: 504, consecutiveFailures: 4)
            == .healthyReset)
        check("eq-expired", R.eventQueueStep(
            httpStatus: 404, consecutiveFailures: 0)
            == .expired)
        check("eq-backoff", R.eventQueueStep(
            httpStatus: nil, consecutiveFailures: 0)
            == .transientFailure(failures: 1, backoffMs: 1_000)
            && R.eventQueueStep(httpStatus: 500,
                                consecutiveFailures: 2)
                == .transientFailure(failures: 3,
                                     backoffMs: 3_000))
        check("eq-exit-at-budget", R.eventQueueStep(
            httpStatus: nil, consecutiveFailures: 4)
            == .exitTransientFailure)

        return failures
    }
}

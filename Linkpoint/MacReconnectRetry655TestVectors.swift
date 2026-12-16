import Foundation

// Mirror cycle 655 test vectors: reconnect-retry
// token latch (M655-1..4) plus the c646 core
// regressions it fixes — a deferred retry must not
// survive into a later FAILED episode, a canRetry
// withdrawal must not leave it stuck, and the
// menu/banner enablement must drop while pending.
// No window, no session, no network.

enum MacReconnectRetry655TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias Snap = MacSessionRecovery645.Snapshot
        typealias Policy = MacReconnectRetry655
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let failed = Snap(phase: .failed, attempts: 3,
                          maxRetries: 3, canRetry: true)

        // M655-1: mint once per episode, monotonic.
        let first = Policy.issue(Policy.Latch(),
                                 presentedEpisode: 2,
                                 currentEpisode: 2,
                                 snapshot: failed)
        check("issue-mints-1",
              first.verdict == .issued
                  && first.token == 1
                  && first.latch.pending)
        check("duplicate-pending",
              Policy.issue(first.latch,
                           presentedEpisode: 2,
                           currentEpisode: 2,
                           snapshot: failed).verdict
                  == .duplicatePending)
        // M655-2: stale episode / not retryable.
        check("stale-episode",
              Policy.issue(Policy.Latch(),
                           presentedEpisode: 1,
                           currentEpisode: 2,
                           snapshot: failed).verdict
                  == .refusedStaleEpisode)
        check("connect-failure-never-retries",
              Policy.issue(Policy.Latch(),
                           presentedEpisode: 2,
                           currentEpisode: 2,
                           snapshot: Snap(
                               phase: .failed,
                               attempts: 0,
                               maxRetries: 3,
                               canRetry: false)).verdict
                  == .refusedNotRetryable)
        check("reconnecting-not-retryable",
              Policy.issue(Policy.Latch(),
                           presentedEpisode: 2,
                           currentEpisode: 2,
                           snapshot: Snap(
                               phase: .reconnecting,
                               attempts: 1,
                               maxRetries: 3,
                               canRetry: true)).verdict
                  == .refusedNotRetryable)
        // M655-3: observe keeps same episode
        // (offline toggle), clears on leaving FAILED,
        // canRetry withdrawal, identity change.
        var offline = failed
        offline.isOnline = false
        check("observe-keeps-offline-toggle",
              Policy.observe(first.latch,
                             currentEpisode: 2,
                             snapshot: offline).pending)
        check("observe-clears-recovered",
              !Policy.observe(first.latch,
                              currentEpisode: 3,
                              snapshot: Snap(
                                  phase: .recovered))
                  .pending)
        var withdrawn = failed
        withdrawn.canRetry = false
        check("observe-clears-canretry-withdrawn",
              !Policy.observe(first.latch,
                              currentEpisode: 2,
                              snapshot: withdrawn)
                  .pending)
        check("observe-clears-identity-change",
              !Policy.observe(first.latch,
                              currentEpisode: 2,
                              snapshot: Snap(
                                  phase: .failed,
                                  attempts: 2,
                                  maxRetries: 3,
                                  canRetry: true))
                  .pending)
        // M655-3: release exact token only; cancel
        // keeps the sequence (no token reuse).
        check("release-stale-ignored",
              !Policy.release(first.latch, token: 99)
                  .released
                  && Policy.release(first.latch,
                                    token: 99).latch
                      .pending)
        let released = Policy.release(first.latch,
                                      token: 1)
        let second = Policy.issue(released.latch,
                                  presentedEpisode: 2,
                                  currentEpisode: 2,
                                  snapshot: failed)
        check("release-then-remint-monotonic",
              released.released
                  && second.verdict == .issued
                  && second.token == 2)
        let cancelled = Policy.cancel(second.latch)
        check("cancel-keeps-sequence",
              !cancelled.pending
                  && cancelled.nextSequence == 3)
        // M655-4: action enablement.
        check("action-enabled-fresh",
              Policy.actionEnabled(Policy.Latch(),
                                   currentEpisode: 2,
                                   snapshot: failed,
                                   handlerAttached: true,
                                   alreadyRetried: false))
        check("action-disabled-pending",
              !Policy.actionEnabled(first.latch,
                                    currentEpisode: 2,
                                    snapshot: failed,
                                    handlerAttached: true,
                                    alreadyRetried: false))
        check("action-disabled-no-handler",
              !Policy.actionEnabled(Policy.Latch(),
                                    currentEpisode: 2,
                                    snapshot: failed,
                                    handlerAttached: false,
                                    alreadyRetried: false))
        check("action-disabled-already-retried",
              !Policy.actionEnabled(Policy.Latch(),
                                    currentEpisode: 2,
                                    snapshot: failed,
                                    handlerAttached: true,
                                    alreadyRetried: true))

        // Core regression: deferred retry must not
        // auto-fire on a later FAILED episode.
        let core = MacSessionRecovery646Core()
        core.ingest(offline, now: t0)
        check("core-offline-defers-token",
              core.requestRetry(appActive: true)
                  == .deferredOffline
                  && core.pendingRetryToken == 1)
        check("core-duplicate-pending",
              core.requestRetry(appActive: true)
                  == .duplicatePending
                  && core.pendingRetryToken == 1)
        core.ingest(Snap(phase: .recovered), now: t0)
        check("core-recovered-clears-token",
              !core.pendingRetry)
        core.ingest(failed, now: t0)
        check("core-no-auto-fire-new-episode",
              !core.flushDeferredRetry(appActive: true)
                  && !core.pendingRetry)
        // Fresh request on the new episode mints the
        // next token, sends, and stays latched until
        // recovery leaves FAILED.
        check("core-fresh-issue-sends",
              core.requestRetry(appActive: true) == .sent
                  && core.pendingRetryToken == 2)
        check("core-sent-exactly-once",
              core.requestRetry(appActive: true)
                  == .denied)
        core.ingest(Snap(phase: .reconnecting,
                         attempts: 1, maxRetries: 3),
                    now: t0)
        check("core-reconnecting-resolves",
              !core.pendingRetry)
        // Consumer refusal of the sent token re-arms.
        core.ingest(failed, now: t0)
        check("core-third-issue",
              core.requestRetry(appActive: true) == .sent
                  && core.pendingRetryToken == 3)
        check("core-release-stale-ignored",
              !core.releaseRetry(token: 2)
                  && core.pendingRetry)
        check("core-release-rearms",
              core.releaseRetry(token: 3)
                  && core.requestRetry(appActive: true)
                      == .sent
                  && core.pendingRetryToken == 4)
        // canRetry withdrawal unsticks a deferral.
        let core2 = MacSessionRecovery646Core()
        core2.ingest(offline, now: t0)
        _ = core2.requestRetry(appActive: true)
        core2.ingest(withdrawn, now: t0)
        check("core-canretry-withdrawn-unsticks",
              !core2.pendingRetry
                  && !core2.flushDeferredRetry(
                      appActive: true))
        // Reset cancels but never reuses identities.
        let episodeBefore = core.episode
        core.reset()
        check("core-reset-monotonic",
              !core.pendingRetry
                  && core.episode == episodeBefore
                  && core.retryLatch.nextSequence == 5)
        return failures
    }
}

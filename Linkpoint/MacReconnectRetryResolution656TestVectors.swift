import Foundation

// Mirror cycle 656 test vectors: typed reconnect-
// retry resolution (M656-1..4) plus the c655
// consumer regressions it fixes — a terminal
// refusal must not re-arm into a refusal loop, an
// accepted token must not be releasable, and issue
// must not overwrite another episode's pending
// token. No window, no session, no network.

enum MacReconnectRetryResolution656TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias Snap = MacSessionRecovery645.Snapshot
        typealias Policy =
            MacReconnectRetryResolution656
        let failed = Snap(phase: .failed, attempts: 3,
                          maxRetries: 3, canRetry: true)

        func issued(_ state: Policy.State,
                    episode: Int = 2)
            -> Policy.IssueResult {
            Policy.issue(state,
                         presentedEpisode: episode,
                         currentEpisode: episode,
                         snapshot: failed)
        }

        // M656-1: accepted retains, keeps pending,
        // and is terminal for resolution.
        let first = issued(Policy.State())
        check("issue-mints-1",
              first.verdict == .issued
                  && first.token == 1)
        let accepted = Policy.resolve(
            first.state, token: 1, outcome: .accepted)
        check("accepted-resolved-retained-pending",
              accepted.verdict == .resolved
                  && accepted.state.latch.pending
                  && accepted.state.retainedOutcome
                      == .accepted
                  && accepted.state.retainedToken == 1)
        check("accepted-not-releasable",
              Policy.resolve(accepted.state, token: 1,
                             outcome: .refusedRetryable)
                  .verdict == .alreadyResolved
                  && Policy.resolve(
                      accepted.state, token: 1,
                      outcome: .refusedRetryable)
                      .state.latch.pending)
        check("accepted-duplicate-while-pending",
              issued(accepted.state).verdict
                  == .duplicatePending)
        // Observe leaving FAILED clears the latch;
        // retained outcome survives for late windows.
        let recovered = Policy.observe(
            accepted.state, currentEpisode: 3,
            snapshot: Snap(phase: .recovered))
        check("observe-clears-accepted-keeps-retained",
              !recovered.latch.pending
                  && recovered.retainedOutcome
                      == .accepted)

        // M656-2: retryable refusal re-arms the same
        // episode with a fresh, never-reused token.
        let retryable = Policy.resolve(
            first.state, token: 1,
            outcome: .refusedRetryable)
        check("retryable-clears-retains",
              retryable.verdict == .resolved
                  && !retryable.state.latch.pending
                  && !retryable.state.blocked
                  && retryable.state.retainedOutcome
                      == .refusedRetryable)
        let second = issued(retryable.state)
        check("retryable-reissue-fresh-token",
              second.verdict == .issued
                  && second.token == 2)

        // M656-2: terminal refusal blocks re-issue
        // for that exact episode — no refusal loop —
        // until the episode changes / canRetry is
        // withdrawn / cancel.
        let terminal = Policy.resolve(
            second.state, token: 2,
            outcome: .refusedTerminal)
        check("terminal-clears-and-blocks",
              terminal.verdict == .resolved
                  && !terminal.state.latch.pending
                  && terminal.state.blocked
                  && terminal.state.retainedOutcome
                      == .refusedTerminal)
        check("terminal-reissue-blocked",
              issued(terminal.state).verdict
                  == .refusedBlockedTerminal)
        check("terminal-block-kept-same-episode",
              Policy.observe(terminal.state,
                             currentEpisode: 2,
                             snapshot: failed).blocked)
        var withdrawn = failed
        withdrawn.canRetry = false
        check("terminal-block-clears-withdrawn",
              !Policy.observe(terminal.state,
                              currentEpisode: 2,
                              snapshot: withdrawn)
                  .blocked)
        check("terminal-block-clears-new-episode",
              !Policy.observe(terminal.state,
                              currentEpisode: 4,
                              snapshot: failed).blocked)
        let cancelled = Policy.cancel(terminal.state)
        check("cancel-clears-block-and-retained",
              !cancelled.blocked
                  && cancelled.retainedOutcome == nil
                  && cancelled.latch.nextSequence == 3)

        // M656-3: stale / no-pending never mutate;
        // issue never overwrites another episode's
        // pending token.
        let stale = Policy.resolve(
            first.state, token: 99,
            outcome: .refusedTerminal)
        check("stale-token-no-mutate",
              stale.verdict == .staleToken
                  && stale.state == first.state)
        check("no-pending-no-mutate",
              Policy.resolve(Policy.State(), token: 1,
                             outcome: .accepted)
                  .verdict == .noPending)
        check("issue-other-episode-no-overwrite",
              Policy.issue(first.state,
                           presentedEpisode: 5,
                           currentEpisode: 5,
                           snapshot: failed).verdict
                  == .duplicatePending
                  && Policy.issue(
                      first.state,
                      presentedEpisode: 5,
                      currentEpisode: 5,
                      snapshot: failed)
                      .state.latch.pendingToken == 1)
        check("stale-episode-refused",
              Policy.issue(Policy.State(),
                           presentedEpisode: 1,
                           currentEpisode: 2,
                           snapshot: failed).verdict
                  == .refusedStaleEpisode)
        check("connect-failure-never-retries",
              Policy.issue(Policy.State(),
                           presentedEpisode: 2,
                           currentEpisode: 2,
                           snapshot: withdrawn).verdict
                  == .refusedNotRetryable)

        // M656-4: enablement — pending or blocked
        // disables; handler/already-retried gate.
        check("enabled-fresh",
              Policy.actionEnabled(
                  Policy.State(), currentEpisode: 2,
                  snapshot: failed,
                  handlerAttached: true,
                  alreadyRetried: false))
        check("disabled-pending",
              !Policy.actionEnabled(
                  first.state, currentEpisode: 2,
                  snapshot: failed,
                  handlerAttached: true,
                  alreadyRetried: false))
        check("disabled-blocked",
              !Policy.actionEnabled(
                  terminal.state, currentEpisode: 2,
                  snapshot: failed,
                  handlerAttached: true,
                  alreadyRetried: false))
        check("disabled-no-handler",
              !Policy.actionEnabled(
                  Policy.State(), currentEpisode: 2,
                  snapshot: failed,
                  handlerAttached: false,
                  alreadyRetried: false))

        // Core integration: terminal refusal keeps
        // the episode retried/blocked (menu stays
        // disabled), retryable re-arms, accepted
        // cannot be released via the c655 spelling.
        let core = MacSessionRecovery646Core()
        _ = core.ingest(failed)
        check("core-retry-sent",
              core.requestRetry(appActive: true)
                  == .sent && core.pendingRetryToken == 1)
        check("core-terminal-resolves",
              core.resolveRetry(token: 1,
                                outcome: .refusedTerminal)
                  && core.retryBlocked
                  && !core.pendingRetry
                  && core.lastRetryOutcome
                      == .refusedTerminal)
        check("core-terminal-no-reissue",
              core.requestRetry(appActive: true)
                  == .denied && !core.pendingRetry)
        _ = core.ingest(Snap(phase: .recovered))
        _ = core.ingest(failed)
        check("core-new-episode-unblocked",
              !core.retryBlocked
                  && core.requestRetry(appActive: true)
                      == .sent
                  && core.pendingRetryToken == 2)
        check("core-accepted-not-releasable",
              core.resolveRetry(token: 2,
                                outcome: .accepted)
                  && !core.releaseRetry(token: 2)
                  && core.pendingRetry)
        core.reset()
        check("core-reset-clears-resolution",
              !core.retryBlocked
                  && core.lastRetryOutcome == nil
                  && core.retryLatch.nextSequence == 3)
        return failures
    }
}

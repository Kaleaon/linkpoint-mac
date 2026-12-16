import Foundation

// Mirror cycle 656 (macOS) — typed reconnect-retry
// resolution, Linux c655 (ReconnectRetryResolutionPolicy,
// D-C655-1..4) translated to macOS parameters, never
// copied: the state is per session window (each
// MacSessionRecovery646Core owns its own), Retry
// Reconnect is the Session-menu item (Cmd-Shift-R)
// mirrored by the banner button, a window opened after
// a refusal reads the retained outcome instead of
// missing a one-shot signal, and nothing steals
// keyboard focus or presents a modal. The Apple c656
// origin delta (06db7c8b) was a SwiftFormat indent fix
// with no semantics — nothing to mirror from it.
//
// Audit defects in the c655 consumer this wraps:
// `releaseRetry(token:)` was the only answer, so a
// terminal refusal re-armed the episode exactly like a
// retryable one — the user could re-issue into the
// same refusing verb in a loop; no outcome was
// retained for a late window; `issue` silently
// overwrote a pending token minted for a different
// episode; and the token sequence had no ceiling
// guard (Int overflow traps).
//
// Contract (macOS numbering of Linux D-C655-1..4):
//  M656-1 Typed resolution, retained: `resolve`
//         takes accepted / refusedRetryable /
//         refusedTerminal for the exact pending
//         token and retains (outcome, token).
//         Accepted keeps the latch pending until
//         observe() sees recovery leave FAILED (no
//         duplicate while the reconnect starts) and
//         is terminal for resolution — a later
//         resolve for that token is alreadyResolved,
//         never a release.
//  M656-2 Refusal classes differ: refusedRetryable
//         clears the latch and the same episode may
//         issue afresh (new token, never reused);
//         refusedTerminal clears the latch but
//         blocks re-issue for that exact episode
//         (refusedBlockedTerminal) until observe()
//         sees the episode change or recovery leave
//         FAILED+canRetry, or cancel() on logout —
//         no refusal loop.
//  M656-3 Stale/invalid never mutate: a token that
//         is not the pending token is staleToken,
//         resolve with nothing pending is noPending;
//         neither touches latch, block, or retained
//         outcome. Issue while ANY token is pending
//         is duplicatePending (a different episode
//         no longer overwrites the outstanding
//         token), and a sequence at its ceiling is
//         refusedSequenceExhausted, never overflow.
//  M656-4 Menu/banner consumer: the core owns the
//         state, the adapter exposes retryBlocked +
//         lastRetryOutcome/Token beside the c655
//         pending token, Retry disables while
//         pending OR terminally blocked, and the
//         c655 releaseRetry(token:) stays as the
//         refusedRetryable spelling. The handler
//         seam stays () -> Void (c649 attach site
//         unchanged); nothing fakes a reconnect.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacReconnectRetryResolution656 {
    typealias Latch = MacReconnectRetry655.Latch
    typealias EpisodeKey =
        MacReconnectRetry655.EpisodeKey
    typealias Snapshot = MacSessionRecovery645.Snapshot

    enum Outcome: Equatable {
        case accepted
        case refusedRetryable
        case refusedTerminal
    }

    enum IssueVerdict: Equatable {
        case issued
        case duplicatePending
        case refusedNotRetryable
        case refusedStaleEpisode
        case refusedBlockedTerminal
        case refusedSequenceExhausted
    }

    enum ResolveVerdict: Equatable {
        case resolved
        case alreadyResolved
        case staleToken
        case noPending
    }

    struct State: Equatable {
        var latch = Latch()
        private(set) var blockedKey: EpisodeKey?
        private(set) var retainedOutcome: Outcome?
        private(set) var retainedToken = 0
        private(set) var acceptedToken = 0
        var blocked: Bool { blockedKey != nil }

        mutating func retain(_ outcome: Outcome,
                             token: Int) {
            retainedOutcome = outcome
            retainedToken = token
        }

        mutating func setBlocked(_ key: EpisodeKey?) {
            blockedKey = key
        }

        mutating func setAccepted(_ token: Int) {
            acceptedToken = token
        }

        mutating func clearRetained() {
            retainedOutcome = nil
            retainedToken = 0
        }
    }

    struct IssueResult: Equatable {
        let state: State
        let verdict: IssueVerdict
        let token: Int // minted token, issued only
    }

    struct ResolveResult: Equatable {
        let state: State
        let verdict: ResolveVerdict
    }

    /// M656-2/3: mint at most one token, never over
    /// an outstanding one, never into a terminal
    /// block, never past the sequence ceiling.
    static func issue(
        _ state: State,
        presentedEpisode: Int,
        currentEpisode: Int,
        snapshot: Snapshot
    ) -> IssueResult {
        func refuse(_ verdict: IssueVerdict)
            -> IssueResult {
            IssueResult(state: state, verdict: verdict,
                        token: 0)
        }
        guard presentedEpisode == currentEpisode else {
            return refuse(.refusedStaleEpisode)
        }
        guard MacReconnectRetry655.retryable(snapshot)
        else {
            return refuse(.refusedNotRetryable)
        }
        let key = MacReconnectRetry655.episodeKey(
            episode: currentEpisode, snapshot: snapshot)
        if state.blockedKey == key {
            return refuse(.refusedBlockedTerminal)
        }
        if state.latch.pending {
            return refuse(.duplicatePending)
        }
        guard state.latch.nextSequence < Int.max else {
            return refuse(.refusedSequenceExhausted)
        }
        let minted = MacReconnectRetry655.issue(
            state.latch,
            presentedEpisode: presentedEpisode,
            currentEpisode: currentEpisode,
            snapshot: snapshot)
        guard minted.verdict == .issued else {
            // Unreachable given the guards above; map
            // honestly rather than minting twice.
            return refuse(.duplicatePending)
        }
        var next = state
        next.latch = minted.latch
        return IssueResult(state: next,
                           verdict: .issued,
                           token: minted.token)
    }

    /// M656-1/2/3: typed answer for the exact
    /// pending token; stale/no-pending never mutate.
    static func resolve(
        _ state: State, token: Int, outcome: Outcome
    ) -> ResolveResult {
        if token != 0, token == state.acceptedToken,
           state.retainedOutcome == .accepted {
            return ResolveResult(
                state: state, verdict: .alreadyResolved)
        }
        guard state.latch.pending else {
            return ResolveResult(state: state,
                                 verdict: .noPending)
        }
        guard token == state.latch.pendingToken else {
            return ResolveResult(state: state,
                                 verdict: .staleToken)
        }
        var next = state
        next.retain(outcome, token: token)
        switch outcome {
        case .accepted:
            // Latch stays pending until observe()
            // sees recovery leave FAILED.
            next.setAccepted(token)
        case .refusedRetryable:
            next.latch = MacReconnectRetry655.release(
                state.latch, token: token).latch
        case .refusedTerminal:
            next.setBlocked(state.latch.episodeKey)
            next.latch = MacReconnectRetry655.release(
                state.latch, token: token).latch
        }
        return ResolveResult(state: next,
                             verdict: .resolved)
    }

    /// M656-1/2: state-driven clearing — the latch
    /// resolves per c655 observe(); the terminal
    /// block survives only while its exact episode
    /// is still FAILED+canRetry. The retained
    /// outcome survives for late windows.
    static func observe(
        _ state: State,
        currentEpisode: Int,
        snapshot: Snapshot
    ) -> State {
        var next = state
        next.latch = MacReconnectRetry655.observe(
            state.latch, currentEpisode: currentEpisode,
            snapshot: snapshot)
        if !next.latch.pending {
            next.setAccepted(0)
        }
        if let blocked = state.blockedKey {
            let key = MacReconnectRetry655.episodeKey(
                episode: currentEpisode,
                snapshot: snapshot)
            if !MacReconnectRetry655.retryable(snapshot)
                || key != blocked {
                next.setBlocked(nil)
            }
        }
        return next
    }

    /// Logout/login-begin: pending, block, and the
    /// retained outcome never leak across accounts;
    /// the token sequence survives (c655 M655-3).
    static func cancel(_ state: State) -> State {
        var next = state
        next.latch = MacReconnectRetry655.cancel(
            state.latch)
        next.setBlocked(nil)
        next.setAccepted(0)
        next.clearRetained()
        return next
    }

    /// M656-4: Retry (Session menu + banner button)
    /// is enabled only when a fresh issue would
    /// mint — not pending, not terminally blocked —
    /// a live handler is attached, and this episode
    /// has not already retried.
    static func actionEnabled(
        _ state: State,
        currentEpisode: Int,
        snapshot: Snapshot,
        handlerAttached: Bool,
        alreadyRetried: Bool
    ) -> Bool {
        guard handlerAttached, !alreadyRetried else {
            return false
        }
        return issue(state,
                     presentedEpisode: currentEpisode,
                     currentEpisode: currentEpisode,
                     snapshot: snapshot)
            .verdict == .issued
    }
}

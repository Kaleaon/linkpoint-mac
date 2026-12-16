import Foundation

// Mirror cycle 655 (macOS) — reconnect-retry token
// latch, Linux c654 (ReconnectRetryTokenPolicy,
// D-C654-1..4) translated to macOS parameters, never
// copied: the latch is per session window (each
// window's MacSessionRecovery646Core owns its own),
// Retry Reconnect is the Session-menu item
// (Cmd-Shift-R) mirrored by the banner button, and
// neither steals keyboard focus.
//
// Audit defects in the c646 bool this replaces:
// `pendingRetry` was not bound to the episode that
// requested it, so a background/offline-deferred
// retry survived failed -> recovered -> failed and
// auto-fired on the next FAILED episode the user
// never asked to retry; a canRetry withdrawal in
// the same phase left it stuck pending forever;
// `retryEnabled` ignored pending/retried, so the
// menu item and banner button stayed enabled after
// a request (clicks silently denied in the core);
// and with no token a consumer refusal could not
// be correlated with the request it refused, nor
// could logout cancel a retained request by
// identity. `reset()` also zeroed the episode
// counter, reusing episode identities across
// logins.
//
// Contract (macOS numbering of Linux D-C654-1..4):
//  M655-1 Exactly once per episode: `issue` mints
//         a monotonic token (from 1, never reused,
//         even after release/cancel/reset) only
//         for the current FAILED+canRetry episode;
//         a second issue for the same episode
//         while one is pending is duplicatePending
//         and mints nothing.
//  M655-2 Stale/refused never mint: a presented
//         episode other than the current one is
//         refusedStaleEpisode; a snapshot that is
//         not FAILED+canRetry is
//         refusedNotRetryable (an initial connect
//         failure still never retries reconnect).
//         No verdict but issued mutates the latch.
//  M655-3 Resolution is state-driven: `observe`
//         clears the pending token when recovery
//         leaves FAILED, canRetry is withdrawn,
//         or the episode identity changes (a new
//         FAILED episode may then issue afresh —
//         it never inherits a deferred request);
//         an unchanged FAILED episode keeps the
//         latch, including offline/online toggles.
//         `release` clears only on an exact token
//         match (consumer refusal); a stale token
//         is ignored. `cancel` clears pending
//         (logout/login-begin) but keeps the
//         sequence, so a cancelled token can
//         never be re-minted.
//  M655-4 Menu/banner consumer: the core owns the
//         latch, the adapter exposes the pending
//         token and disables Retry while a request
//         is pending or the episode already
//         retried, and the base retryRecovery()
//         handler fires only for an issued token
//         (immediately, or on the deferred flush).
//         The handler seam stays () -> Void (c649
//         attach site unchanged); correlation is
//         via the exposed token + releaseRetry.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacReconnectRetry655 {
    /// One terminal recovery episode (M655-1): the
    /// core's per-window episode counter plus the
    /// snapshot's attempt budget identity.
    struct EpisodeKey: Equatable {
        let episode: Int
        let attempts: Int
        let maxRetries: Int
    }

    struct Latch: Equatable {
        private(set) var pendingToken = 0 // 0 = none
        private(set) var episodeKey: EpisodeKey?
        private(set) var nextSequence = 1
        var pending: Bool { pendingToken != 0 }

        mutating func mint(_ key: EpisodeKey) -> Int {
            pendingToken = nextSequence
            nextSequence += 1
            episodeKey = key
            return pendingToken
        }

        mutating func clearPending() {
            pendingToken = 0
            episodeKey = nil
        }
    }

    enum Verdict: Equatable {
        case issued
        case duplicatePending
        case refusedNotRetryable
        case refusedStaleEpisode
    }

    struct Result: Equatable {
        let latch: Latch
        let verdict: Verdict
        let token: Int // minted token, issued only
    }

    static func episodeKey(
        episode: Int,
        snapshot: MacSessionRecovery645.Snapshot
    ) -> EpisodeKey {
        EpisodeKey(episode: episode,
                   attempts: snapshot.attempts,
                   maxRetries: snapshot.maxRetries)
    }

    static func retryable(
        _ snapshot: MacSessionRecovery645.Snapshot
    ) -> Bool {
        snapshot.phase == .failed && snapshot.canRetry
    }

    /// M655-1/2: mint at most one token per episode.
    static func issue(
        _ latch: Latch,
        presentedEpisode: Int,
        currentEpisode: Int,
        snapshot: MacSessionRecovery645.Snapshot
    ) -> Result {
        guard presentedEpisode == currentEpisode else {
            return Result(latch: latch,
                          verdict: .refusedStaleEpisode,
                          token: 0)
        }
        guard retryable(snapshot) else {
            return Result(latch: latch,
                          verdict: .refusedNotRetryable,
                          token: 0)
        }
        let key = episodeKey(episode: currentEpisode,
                             snapshot: snapshot)
        if latch.pending, latch.episodeKey == key {
            return Result(latch: latch,
                          verdict: .duplicatePending,
                          token: 0)
        }
        var next = latch
        let token = next.mint(key)
        return Result(latch: next, verdict: .issued,
                      token: token)
    }

    /// M655-3: a recovery emission resolves the
    /// latch when the episode it was minted for is
    /// over. Offline/online toggles within the same
    /// FAILED episode keep it.
    static func observe(
        _ latch: Latch,
        currentEpisode: Int,
        snapshot: MacSessionRecovery645.Snapshot
    ) -> Latch {
        guard latch.pending else { return latch }
        let key = episodeKey(episode: currentEpisode,
                             snapshot: snapshot)
        guard retryable(snapshot),
              latch.episodeKey == key else {
            var next = latch
            next.clearPending()
            return next
        }
        return latch
    }

    /// M655-3: consumer refusal releases only its
    /// own token; a stale token never clears a
    /// newer latch. Returns whether it released.
    static func release(
        _ latch: Latch, token: Int
    ) -> (latch: Latch, released: Bool) {
        guard latch.pending,
              token != 0,
              token == latch.pendingToken else {
            return (latch, false)
        }
        var next = latch
        next.clearPending()
        return (next, true)
    }

    /// M655-3: logout/login-begin cancel; the
    /// sequence survives so tokens are never reused.
    static func cancel(_ latch: Latch) -> Latch {
        guard latch.pending else { return latch }
        var next = latch
        next.clearPending()
        return next
    }

    /// M655-4: Retry (Session menu + banner button)
    /// is enabled only when a fresh issue would
    /// mint, a live handler is attached, and this
    /// episode has not already retried.
    static func actionEnabled(
        _ latch: Latch,
        currentEpisode: Int,
        snapshot: MacSessionRecovery645.Snapshot,
        handlerAttached: Bool,
        alreadyRetried: Bool
    ) -> Bool {
        guard handlerAttached, !alreadyRetried else {
            return false
        }
        return issue(latch,
                     presentedEpisode: currentEpisode,
                     currentEpisode: currentEpisode,
                     snapshot: snapshot)
            .verdict == .issued
    }
}

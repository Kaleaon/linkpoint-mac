import Foundation

// MARK: - EventQueue duration-gated backoff (mirror cycle 517, Android PR #378) — macOS
//
// Android PR #378 "Add duration-gated EventQueue backoff and
// watchdog liveness supervision" (merge 4d6b9f65, head
// 607d9966, 5 files), read via PAT gh.py. This cycle mirrors
// ONE bounded slice: the Caps.kt EventQueue classification +
// backoff half. The ViewerSession.kt halves (in-loop seed
// retries/offline pause/permanent-4xx escalation, watchdog
// EventQueue liveness restart) are remainder, recorded in
// docs/MIRROR-CYCLE-517.md, not half-copied.
//
// Prior mac credit, untouched: MacViewerSession (cycle 424)
// eventQueueStep treats 499/502/503/504 alike as held-poll
// resets with linear backoff base*failures capped base*15 —
// exactly the pre-#378 behaviour this slice supersedes at the
// policy level; wiring it into that step is catch-up, so the
// old step is not silently rewritten here. MacLoginSeedCaps503
// (byte caps) and MacDisconnectOrdering507 are different seams.
//
// macOS translation, not an iOS copy: one EventQueue belongs
// to the session, shared by every world window (multi-window
// desktop) — backoff state is never per-window. Elapsed time
// comes from a monotonic clock (DispatchTime uptime), so
// system sleep/wake or wall-clock changes cannot fake a held
// poll. No menu, entitlement, or file-access change.
// Policy-only: no live poll wiring is faked.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacEventQueueBackoff517 {
    /// Android DEFAULT_MIN_HELD_POLL_MS.
    static let defaultMinHeldPollMs: Int64 = 5_000
    /// Android MAX_BACKOFF_MS.
    static let maxBackoffMs: Int64 = 30_000
    /// Existing mac/Android defaults (MacViewerSession424).
    static let defaultBaseBackoffMs: Int64 = 1_000
    static let defaultMaxTransientFailures = 15

    enum Step: Equatable {
        case pauseUntilOnline            // failures untouched
        case gone                        // 404/410: queue is gone
        case heldPollTimeout             // reset failures, keep ack
        case success                     // 2xx: reset failures
        case transientFailure(failures: Int, backoffMs: Int64)
        case maxFailures                 // budget exhausted: exit
    }

    /// Android transientBackoffMs: exponential base * 2^(f-1),
    /// exponent clamped to 10, capped at min(base*30, 30_000).
    /// Defect not copied: Android multiplies before capping, so
    /// a huge configured base overflows Long; here the cap is
    /// applied by comparison first and never overflows.
    static func transientBackoffMs(failures: Int,
                                   baseBackoffMs: Int64 = defaultBaseBackoffMs) -> Int64 {
        if baseBackoffMs <= 0 { return 0 }
        let cap = min(baseBackoffMs > maxBackoffMs / 30 ? maxBackoffMs
                      : baseBackoffMs * 30, maxBackoffMs)
        let shift = min(max(failures - 1, 0), 10)
        // base * 2^shift, saturating at cap without overflow.
        if baseBackoffMs > cap >> shift { return cap }
        return min(baseBackoffMs << shift, cap)
    }

    private static func transient(failuresBefore: Int, baseBackoffMs: Int64,
                                  maxTransientFailures: Int) -> Step {
        let failures = failuresBefore + 1
        if failures >= maxTransientFailures { return .maxFailures }
        return .transientFailure(
            failures: failures,
            backoffMs: transientBackoffMs(failures: failures,
                                          baseBackoffMs: baseBackoffMs))
    }

    /// Classify one completed poll. 499/502 are idle held-poll
    /// timeouts only when the request was actually held at
    /// least minHeldPollMs; immediate 499/502 and every
    /// 503/504 are transient failures (the tight-retry-loop
    /// fix). Negative elapsed clamps to 0 (Android
    /// coerceAtLeast); a negative threshold clamps to 0 rather
    /// than making every immediate reply a held poll.
    static func classify(status: Int, elapsedMs: Int64,
                         failuresBefore: Int,
                         isOnline: Bool? = nil,
                         minHeldPollMs: Int64 = defaultMinHeldPollMs,
                         baseBackoffMs: Int64 = defaultBaseBackoffMs,
                         maxTransientFailures: Int = defaultMaxTransientFailures) -> Step {
        if let isOnline, !isOnline { return .pauseUntilOnline }
        switch status {
        case 404, 410:
            return .gone
        case 499, 502:
            let held = max(elapsedMs, 0) >= max(minHeldPollMs, 0)
            return held ? .heldPollTimeout
                : transient(failuresBefore: failuresBefore,
                            baseBackoffMs: baseBackoffMs,
                            maxTransientFailures: maxTransientFailures)
        case 200...299:
            return .success
        default:
            return transient(failuresBefore: failuresBefore,
                             baseBackoffMs: baseBackoffMs,
                             maxTransientFailures: maxTransientFailures)
        }
    }

    /// Transport exception (no HTTP status): same exponential
    /// backoff and failure budget (both Android catch blocks).
    static func transportFailure(failuresBefore: Int,
                                 isOnline: Bool? = nil,
                                 baseBackoffMs: Int64 = defaultBaseBackoffMs,
                                 maxTransientFailures: Int = defaultMaxTransientFailures) -> Step {
        if let isOnline, !isOnline { return .pauseUntilOnline }
        return transient(failuresBefore: failuresBefore,
                         baseBackoffMs: baseBackoffMs,
                         maxTransientFailures: maxTransientFailures)
    }

    /// Monotonic elapsed for a poll started at `startUptimeMs`
    /// (DispatchTime uptime milliseconds); sleep does not
    /// advance uptime, so a slept-through poll is not "held".
    static func elapsedMs(startUptimeMs: Int64, nowUptimeMs: Int64) -> Int64 {
        max(nowUptimeMs - startUptimeMs, 0)
    }
}

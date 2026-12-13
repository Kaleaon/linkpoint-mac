import Foundation

// Mirror cycle 517 (macOS): Android PR #378 EventQueue
// duration-gated classification + exponential backoff slice.
// UNVERIFIED-ON-APPLE: no Xcode on this VM; vectors pinned,
// balance-checked, replica-checked in Python.

enum MacEventQueueBackoff517TestVectors {
    static func pinnedVectors517() -> [String: Bool] {
        typealias P = MacEventQueueBackoff517
        var out: [String: Bool] = [:]

        out["constants"] = P.defaultMinHeldPollMs == 5_000
            && P.maxBackoffMs == 30_000
            && P.defaultBaseBackoffMs == 1_000
            && P.defaultMaxTransientFailures == 15

        // Held 499/502 at/over the gate: idle timeout, reset.
        out["held499"] = P.classify(status: 499, elapsedMs: 5_000, failuresBefore: 7) == .heldPollTimeout
        out["held502Long"] = P.classify(status: 502, elapsedMs: 44_000, failuresBefore: 0) == .heldPollTimeout
        // Immediate 499/502: transient, exponential backoff.
        out["immediate499"] = P.classify(status: 499, elapsedMs: 4_999, failuresBefore: 0)
            == .transientFailure(failures: 1, backoffMs: 1_000)
        out["immediate502"] = P.classify(status: 502, elapsedMs: 0, failuresBefore: 2)
            == .transientFailure(failures: 3, backoffMs: 4_000)
        // 503/504 transient even when held the full poll.
        out["held503Transient"] = P.classify(status: 503, elapsedMs: 45_000, failuresBefore: 0)
            == .transientFailure(failures: 1, backoffMs: 1_000)
        out["held504Transient"] = P.classify(status: 504, elapsedMs: 45_000, failuresBefore: 1)
            == .transientFailure(failures: 2, backoffMs: 2_000)
        // Gone and success.
        out["gone404"] = P.classify(status: 404, elapsedMs: 10, failuresBefore: 0) == .gone
        out["gone410"] = P.classify(status: 410, elapsedMs: 10, failuresBefore: 0) == .gone
        out["success200"] = P.classify(status: 200, elapsedMs: 10, failuresBefore: 9) == .success
        out["other5xxTransient"] = P.classify(status: 500, elapsedMs: 10, failuresBefore: 0)
            == .transientFailure(failures: 1, backoffMs: 1_000)
        // Offline pauses before any classification.
        out["offlinePause"] = P.classify(status: 503, elapsedMs: 0, failuresBefore: 3, isOnline: false)
            == .pauseUntilOnline
        out["offlineTransportPause"] = P.transportFailure(failuresBefore: 3, isOnline: false)
            == .pauseUntilOnline
        // Failure budget: 14 -> transient, 15th exits.
        out["budgetLastTransient"] = P.classify(status: 503, elapsedMs: 0, failuresBefore: 13)
            == .transientFailure(failures: 14, backoffMs: 30_000)
        out["budgetExhausted"] = P.classify(status: 503, elapsedMs: 0, failuresBefore: 14) == .maxFailures
        out["transportBudget"] = P.transportFailure(failuresBefore: 14) == .maxFailures
        // Exponential ladder + caps (base 1000: cap min(30000,30000)).
        out["ladder"] = (1...7).map { P.transientBackoffMs(failures: $0) }
            == [1_000, 2_000, 4_000, 8_000, 16_000, 30_000, 30_000]
        out["smallBaseCap"] = P.transientBackoffMs(failures: 10, baseBackoffMs: 100) == 3_000
        out["zeroBase"] = P.transientBackoffMs(failures: 5, baseBackoffMs: 0) == 0
        out["negativeBase"] = P.transientBackoffMs(failures: 5, baseBackoffMs: -5) == 0
        // Overflow guard: huge base saturates at 30_000, no trap.
        out["hugeBaseNoOverflow"] = P.transientBackoffMs(failures: 11, baseBackoffMs: Int64.max / 2) == 30_000
        out["failuresZeroClamp"] = P.transientBackoffMs(failures: 0) == 1_000
        // Clamps: negative elapsed / negative threshold.
        out["negativeElapsed"] = P.classify(status: 499, elapsedMs: -100, failuresBefore: 0)
            == .transientFailure(failures: 1, backoffMs: 1_000)
        out["negativeThreshold"] = P.classify(status: 499, elapsedMs: 0, failuresBefore: 0, minHeldPollMs: -1)
            == .heldPollTimeout
        out["customGate"] = P.classify(status: 502, elapsedMs: 999, failuresBefore: 0, minHeldPollMs: 1_000)
            == .transientFailure(failures: 1, backoffMs: 1_000)
        // Monotonic elapsed.
        out["elapsed"] = P.elapsedMs(startUptimeMs: 1_000, nowUptimeMs: 6_500) == 5_500
        out["elapsedClamp"] = P.elapsedMs(startUptimeMs: 6_500, nowUptimeMs: 1_000) == 0
        return out
    }
}

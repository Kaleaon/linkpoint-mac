// Golden checks for mirror cycle 658 (macOS
// ViewerSession init parameters). Pure data +
// self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacSessionInit658TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacSessionInit658

        // M658-1: base defaults re-expressed exactly.
        check(P.handshakeTimeoutMs == 30_000,
              "handshake-default")
        check(P.silenceTimeoutMs == 60_000,
              "silence-default")
        check(P.watchdogIntervalMs == 5_000,
              "watchdog-default")
        check(P.complexityDebounceMs == 250,
              "debounce-default")
        check(P.complexityMaxWaitMs == 1_000,
              "max-wait-default")
        check(P.defaultsValid, "defaults-valid")

        // M658-2: each ordering invariant bites.
        check(P.violations(
            handshakeTimeoutMs: 30_000,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 5_000,
            complexityDebounceMs: 1_000,
            complexityMaxWaitMs: 1_000
        ) == ["debounce-not-under-max-wait"],
              "debounce-equal-max-wait")
        check(P.violations(
            handshakeTimeoutMs: 30_000,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 60_000,
            complexityDebounceMs: 250,
            complexityMaxWaitMs: 1_000
        ) == ["watchdog-not-under-silence"],
              "watchdog-equal-silence")
        check(P.violations(
            handshakeTimeoutMs: 60_000,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 5_000,
            complexityDebounceMs: 250,
            complexityMaxWaitMs: 1_000
        ) == ["handshake-not-under-silence"],
              "handshake-equal-silence")

        // M658-3: non-positive refused; a valid
        // non-default set passes untouched.
        check(P.violations(
            handshakeTimeoutMs: 0,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 5_000,
            complexityDebounceMs: 250,
            complexityMaxWaitMs: 1_000
        ) == ["non-positive"], "zero-handshake")
        check(P.violations(
            handshakeTimeoutMs: -1,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 5_000,
            complexityDebounceMs: 250,
            complexityMaxWaitMs: 1_000
        ).contains("non-positive"), "negative-handshake")
        check(P.violations(
            handshakeTimeoutMs: 10_000,
            silenceTimeoutMs: 45_000,
            watchdogIntervalMs: 2_500,
            complexityDebounceMs: 100,
            complexityMaxWaitMs: 500
        ).isEmpty, "valid-non-default")

        return failed
    }
}

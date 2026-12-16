import Foundation

// Golden checks for mirror cycle 659 (macOS
// G-646M-1 live flush resolution). Pure data +
// self-check; mirrored by the python replica run
// at landing time. UNVERIFIED-ON-APPLE.

enum MacRetryFlush659TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacRetryFlush659

        // M659-2: positive base count accepted.
        check(P.classify(retriedCount: 1, hasError: false)
            == .accepted, "one-accepted")
        check(P.classify(retriedCount: 7, hasError: false)
            == .accepted, "many-accepted")

        // M659-3: no work / no count / impossible
        // negative re-arms, never terminal.
        check(P.classify(retriedCount: 0, hasError: false)
            == .refusedRetryable, "zero-retryable")
        check(P.classify(retriedCount: nil, hasError: false)
            == .refusedRetryable, "nil-retryable")
        check(P.classify(retriedCount: -3, hasError: false)
            == .refusedRetryable, "negative-retryable")

        // M659-4: error wins over any count.
        check(P.classify(retriedCount: 3, hasError: true)
            == .refusedRetryable, "error-over-count")
        check(P.classify(retriedCount: nil, hasError: true)
            == .refusedRetryable, "error-nil")

        return failed
    }
}

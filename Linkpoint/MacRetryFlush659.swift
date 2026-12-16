import Foundation

// Mirror cycle 659 (macOS) — G-646M-1 live flush
// resolution: the base answer now reaches the c656
// typed resolution. The newest Apple landing
// (780fb054..9634949a) was Apple-internal reopen-pane
// + language/lod store gating; macOS already carries
// its own language/LOD stores, so nothing mirrors
// from it. This closes the queued macOS gap instead.
//
// Audit defect: the c646 handler seam was () -> Void
// and the c649 attach site called the base verb and
// discarded its answer. Base
// `ViewerSession.retryRecovery()` is
// `suspend fun retryRecovery(): Int` — it returns 0
// without touching recovery state when no exhausted
// tasks remain, and the retried-task count otherwise
// (linkpoint-base 4fa5741c, ViewerSession.kt:1413).
// On a 0 (or an error) the phase stays FAILED, so
// observe() never clears the c655 latch: the Session
// menu item and banner button stayed disabled and
// the episode's one retry stayed burned, with
// c656 resolveRetry(token:outcome:) never called by
// any consumer.
//
// Contract (macOS parameters: per-window banner +
// Session-menu Cmd-Shift-R, no focus theft):
//  M659-1 The handler seam carries the exact minted
//         token; the consumer answers that token,
//         never "the current retry" — a completion
//         landing after logout/account switch is
//         stale by construction (c656 M656-3) and
//         mutates nothing.
//  M659-2 Base count > 0 is accepted (latch stays
//         pending until recovery leaves FAILED, no
//         duplicate while the reconnect starts).
//  M659-3 Base count 0, a missing count, or a
//         negative count (impossible from base,
//         clamped honestly) is refusedRetryable:
//         nothing was exhausted at call time, so
//         the same FAILED episode re-arms instead
//         of staying burned. Never terminal — base
//         did not refuse the verb, it had no work.
//  M659-4 A completion error is refusedRetryable
//         too, even beside a positive count: an
//         errored suspend call did not prove the
//         retry started, and re-arming is bounded
//         by the user pressing Retry again (no
//         automatic loop — resolution never
//         re-issues by itself).
// UNVERIFIED-ON-APPLE (no Xcode on this VM). First
// Xcode build confirms the suspend completion
// spelling in the generated header.

enum MacRetryFlush659 {
    typealias Outcome =
        MacReconnectRetryResolution656.Outcome

    /// M659-2/3/4: classify one base completion.
    static func classify(
        retriedCount: Int?,
        hasError: Bool
    ) -> Outcome {
        if hasError { return .refusedRetryable }
        guard let retriedCount, retriedCount > 0 else {
            return .refusedRetryable
        }
        return .accepted
    }
}

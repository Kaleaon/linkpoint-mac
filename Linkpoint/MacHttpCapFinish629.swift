import Foundation

// MARK: - Cap error finishes before cancel (mirror 629)
//
// macOS translation of iOS s1322 (Linkpoint-Apple
// a1a0b9748387b4215bf330e69357175bcbfc4678, parent
// 628ebab4): the HttpResponseCap collector now finishes
// its continuation with the cap error BEFORE cancelling
// the task at all three rejection sites (watchdog
// declared-length, didReceive response, didReceive data),
// because cancel-first lets didCompleteWithError
// (.cancelled) race the cap error and the caller can
// surface the transport cancel instead of the cap
// verdict. The iOS mock also delivers headers
// asynchronously (synchronous delivery inside
// startLoading plus a headers-only stall left CFNetwork
// deferring the response entirely — neither the
// data-delegate callback nor task.response populated).
//
// macOS PARAMETERS (translation, never an iOS copy):
// - This shell has no HttpResponseCap collector, no
//   declared-length watchdog polling task.response, and
//   no URLProtocol mock: the base seam owns core HTTP,
//   and shell-owned reads go through macBoundedData
//   (URLSession.bytes(for:)), which throws the cap error
//   directly — no continuation, so no finish/cancel race
//   exists on that path and none is invented here.
// - The one delegate collector this shell does own is
//   MacDownloadDelegate (self-update asset download,
//   menu-bar surface): its written-bytes cap breach
//   cancelled the download BEFORE resuming the
//   continuation with sizeMismatch. The finished guard
//   suppressed the cancelled didComplete, but the order
//   still made the verdict depend on that guard. It now
//   finishes (onError) before cancelling, exactly the
//   s1322 contract in macOS form.
// - Mock rule pinned for any future mac URLProtocol
//   test double: deliver didReceive asynchronously,
//   never synchronously inside startLoading, and check
//   the stopped flag before delivering.
//
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacHttpCapFinishPolicy629 {
    /// Surfaces audited for the finish/cancel race.
    static let auditedSurfaces = [
        "MacDownloadDelegate.didWriteData",
        "macBoundedData",
    ]

    /// The cap verdict must reach the caller before the
    /// transport is cancelled, so a cancelled completion
    /// can never win the continuation.
    static func finishBeforeCancel(
        finishOrder: Int, cancelOrder: Int
    ) -> Bool {
        finishOrder < cancelOrder
    }

    /// Exactly-once finish: the first terminal verdict
    /// wins; later completions (including the cancel
    /// this finish triggers) are suppressed.
    static func mayFinish(alreadyFinished: Bool) -> Bool {
        !alreadyFinished
    }

    /// A headers-only stall may defer both the delegate
    /// callback and task.response, so neither alone is
    /// a sufficient declared-length guard.
    static func taskResponseIsSoleGuard() -> Bool {
        false
    }

    /// URLProtocol doubles must deliver headers async.
    static func mockDeliversHeadersSynchronously() -> Bool {
        false
    }
}

import Foundation

// Mirror cycle 651 (macOS) - LoginResult retention for
// connect(result:), the c650 catch-up (O-MSC-2).
//
// Apple bce6d88b (this cycle's newest landing) is a
// SwiftFormat indent fix only, so this leg takes the
// queued fallback. Reading the shell at 107b4f15:
// LinkpointBaseLoginService.login already retains the
// successful login's Http (loginHttp) so attachSession
// builds the owner on the same transport, but the base
// LoginResult itself was dropped after SessionInfo was
// mapped out of it - so ViewerSession.connect(result:)
// could never be called. This cycle retains the result
// beside the Http, under the same lifecycle, and adds
// the one-shot hand-off seam the session cycle will
// call. It deliberately does NOT call connect yet:
// starting the UDP circuit is the session cycle's
// verified step, and an unverified connect here would
// claim a live session nothing has proven.
//
// Retention rules (this policy, vector-pinned):
//   * only a successful login retains; a failed attempt
//     (bad password, MFA challenge, ToS refusal) never
//     overwrites or clears a retained result;
//   * retention is keyed to the account that logged in -
//     a result retained for one account is never handed
//     to another account's session (multi-window macOS:
//     a second window's login must not consume the
//     first window's result);
//   * the hand-off is one-shot: a successful take
//     consumes the retention, so connect(result:) can
//     never be driven twice off one login;
//   * a torn-down owner (scope cancelled) never receives
//     the result, and the refusal does not consume it -
//     MacViewerSession's own rule;
//   * disconnect/logout clears retention outright; the
//     retained result (session ids, seed capability)
//     lives in memory only, never persisted or logged.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

struct MacConnectRetention651: Equatable {
    /// The account whose successful login is retained,
    /// or nil when nothing is retained.
    private(set) var retainedAccount: String?

    var hasRetainedResult: Bool { retainedAccount != nil }

    /// Record a successful login. Replaces any previous
    /// retention: the newest successful login is the
    /// session connect(result:) must drive. A blank
    /// account retains nothing.
    mutating func retain(account: String) {
        let trimmed = account.trimmingCharacters(
            in: .whitespacesAndNewlines)
        retainedAccount = trimmed.isEmpty ? nil : trimmed
    }

    /// A failed login attempt changes nothing: it must
    /// neither overwrite a retained result with a
    /// failure nor clear one a live session still needs.
    mutating func noteFailedLogin() {}

    /// One-shot hand-off for connect(result:). True only
    /// when a result is retained for exactly this account
    /// and the receiving owner is not torn down; a true
    /// answer consumes the retention. Every refusal
    /// leaves retention untouched.
    mutating func takeForConnect(
        account: String, ownerTornDown: Bool
    ) -> Bool {
        guard !ownerTornDown else { return false }
        let trimmed = account.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard let retained = retainedAccount,
              retained == trimmed else { return false }
        retainedAccount = nil
        return true
    }

    /// Logout/disconnect: drop retention outright so no
    /// session material survives into the next login.
    mutating func clear() {
        retainedAccount = nil
    }
}

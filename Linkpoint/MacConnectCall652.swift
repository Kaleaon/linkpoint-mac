import Foundation

// Mirror cycle 652 (macOS) - the connect(result:) call
// itself, the c651 catch-up. Cycle 651 retained the base
// LoginResult beside the login Http with a one-shot,
// account-keyed hand-off; nothing consumed it, so the
// session owner still sat DISCONNECTED after login.
// This cycle wires the call at the one site that owns
// both halves: LinkpointBaseLoginService.attachSession()
// (called from LoginViewModel.loginSucceeded, per
// window - macOS multi-window parameters, never an
// app-wide connect). attachSession builds/returns the
// owner, then this policy decides whether the retained
// result may drive ViewerSession.connect(result:) on
// that owner exactly once.
//
// Base contract (ViewerSession.kt connect, read not
// assumed): connect check()s DISCONNECTED and throws
// "Already connected" otherwise; on failure it runs
// teardown() and rethrows. So the shell rules are:
//   * start only with a retained result in hand, a
//     live (not torn-down) owner, and no connect
//     already started on that owner - a second start
//     would throw inside base, never help;
//   * the start is latched before the call, so a
//     re-entrant attachSession() during CONNECTING
//     holds instead of double-driving one login;
//   * a connect failure is recorded honestly and
//     never retried off the same result: the result
//     was consumed one-shot (c651) and base already
//     tore the session down - recovery is a fresh
//     login, not a replay. The shell claims no live
//     session it did not get;
//   * a failure that lands after logout/disconnect
//     tore the owner down is teardown noise, not a
//     connect error to surface.
// UNVERIFIED-ON-APPLE (no Xcode on this VM; the UDP
// circuit itself is unproven on macOS until a real
// Xcode run against a grid).

enum MacConnectCall652 {
    enum Decision: Equatable {
        /// Take the retained result and call
        /// connect(result:) on the owner, once.
        case startConnect
        /// Nothing retained (no successful login, or
        /// the one-shot hand-off already consumed it).
        case holdNoRetainedResult
        /// Owner torn down (scope cancelled): never
        /// connect a cancelled owner; retention is
        /// left for disconnect() to clear.
        case holdOwnerTornDown
        /// Connect already started on this owner
        /// (CONNECTING/CONNECTED/failed): base would
        /// throw on a second call.
        case holdAlreadyStarted
    }

    static func decide(
        hasRetainedResult: Bool,
        ownerTornDown: Bool,
        connectAlreadyStarted: Bool
    ) -> Decision {
        guard hasRetainedResult else {
            return .holdNoRetainedResult
        }
        guard !ownerTornDown else {
            return .holdOwnerTornDown
        }
        guard !connectAlreadyStarted else {
            return .holdAlreadyStarted
        }
        return .startConnect
    }

    enum FailureDisposition: Equatable {
        /// Record the failure on the owner; session
        /// stays honestly not-connected, no retry
        /// off the consumed result.
        case recordFailure
        /// Owner was torn down while connect ran:
        /// logout/disconnect already owns the story.
        case teardownNoise
    }

    static func failureDisposition(
        ownerTornDown: Bool
    ) -> FailureDisposition {
        ownerTornDown ? .teardownNoise : .recordFailure
    }
}

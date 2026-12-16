import Foundation

// Mirror cycle 650 (macOS) - session attach for the c648
// friends feed and the c649 recoveryState feed. Both
// adapters landed with attach/detach seams but no call
// site: "no live ViewerSession in shell yet". Reading
// the shell at bd93c849, that is no longer quite true:
// LoginViewModel.loginSucceeded already calls
// service.attachSession() (one MacViewerSession owner,
// fresh linkpointMainScope, DISCONNECTED until the
// session cycle wires connect(result:)), and logOut
// calls service.disconnect(). What was missing is only
// the hand-off of that owner to the two feeds.
//
// Attach site: LinkpointApp's account-change handler
// (loginViewModel.session?.fullName), the same place
// that already detaches both feeds and resets their
// adapters on every account switch. Order there is
// load-bearing: detach first (polls stop, no previous
// account leaks), friends647.reset() and
// sessionRecovery646.setAccount(_:) next (setAccount
// clears the retry handler), attach last so the c649
// feed re-wires retryRecovery() into the fresh
// account's handler. macOS parameters throughout:
// app-level feeds, per-window banner, Session-menu
// Cmd-Shift-R, Friends window Cmd-Shift-F - nothing
// here is an iOS copy.
//
// Honesty rules (this policy, vector-pinned):
//   * no account (logout / never logged in) -> detach
//     only, feeds hold nothing;
//   * account but no live owner, or owner torn down
//     (scope cancelled - never hand a cancelled owner
//     to an adapter, MacViewerSession's own rule) ->
//     detach only; banner hidden, menu disabled,
//     Friends window keeps its no-session state;
//   * account + live owner -> attach both feeds to
//     that owner's ViewerSession. The session is
//     DISCONNECTED until connect(result:) lands, so
//     friends/recoveryState read their honest initial
//     values - nothing is fabricated by attaching.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacSessionAttach650 {
    enum Decision: Equatable {
        /// Attach both feeds to the live owner's session.
        case attach
        /// Detach both feeds; attach nothing.
        case detachOnly
    }

    static func decide(
        accountName: String?,
        hasLiveOwner: Bool,
        ownerTornDown: Bool
    ) -> Decision {
        guard selfName(accountName) != nil else {
            return .detachOnly
        }
        guard hasLiveOwner, !ownerTornDown else {
            return .detachOnly
        }
        return .attach
    }

    /// The Friends header's own-name: trimmed account
    /// name, or nil when there is no account to name.
    static func selfName(_ accountName: String?) -> String? {
        let trimmed = accountName?.trimmingCharacters(
            in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

import Foundation

// Mirror cycle 653 (macOS) - connect-failure surfacing,
// the c652 catch-up. Cycle 652 wired connect(result:)
// exactly once and recorded a live-owner failure on
// MacViewerSession.connectFailure, but nothing read it:
// the session window kept showing the login facts as if
// the world connection were on its way. This cycle
// surfaces that one failure honestly, in macOS
// parameters: a per-window banner in the session window
// (multi-window: each window's LoginViewModel/service/
// owner triple carries its own notice, never app-wide),
// a details sheet from the banner, and a Session-menu
// item (Cmd-Shift-E) enabled exactly while a notice is
// present. No fabricated CONNECTED anywhere: the copy
// says the connection failed and the session is not
// connected; recovery is log out + fresh login, because
// the retained result was consumed one-shot (c651) and
// base already tore the session down (c652) - there is
// no retry button to offer honestly.
//
// Rules (pure policy; wiring in MacViewerSession,
// LinkpointBaseLoginService, LoginViewModel,
// SessionView, LinkpointApp):
//   * exactly-once: the first failure for the session
//     account wins; a repeat (same or different text)
//     is a duplicate - one connect attempt, one notice.
//   * account-keyed: a failure whose account is not
//     the window's current session account is stale
//     (account switch / late completion) and never
//     surfaces over another account's window.
//   * teardown noise: a failure after logout/
//     disconnect is suppressed (c652 disposition,
//     re-checked here at the surface).
//   * disconnect clears: logout, disconnect, account
//     switch, and a fresh login attempt all clear the
//     notice and close its sheet.
//   * blank failure text still surfaces, with generic
//     copy - a silent failure is the bug this fixes.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacConnectFailure653 {
    struct Notice: Equatable {
        let account: String
        let message: String
    }

    enum Decision: Equatable {
        case present
        case duplicate
        case staleAccount
        case teardownNoise
    }

    static let genericMessage =
        "The simulator connection failed before the session connected."
    static let bannerTitle = "Connection failed"
    static let recoveryHint =
        "This session is not connected. Log out and log in again to retry."
    static let menuTitle = "Connection Failure…"
    static let maxMessageLength = 300

    static func sanitizedMessage(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return genericMessage }
        return String(trimmed.prefix(maxMessageLength))
    }

    static func decide(
        existing: Notice?,
        account: String,
        sessionAccount: String?,
        ownerTornDown: Bool
    ) -> Decision {
        guard !ownerTornDown else { return .teardownNoise }
        guard let sessionAccount, sessionAccount == account
        else { return .staleAccount }
        guard existing == nil else { return .duplicate }
        return .present
    }

    static func notice(account: String, rawMessage: String) -> Notice {
        Notice(account: account,
               message: sanitizedMessage(rawMessage))
    }

    /// Menu/banner affordances exist exactly while a
    /// notice is present in this window.
    static func menuEnabled(notice: Notice?) -> Bool {
        notice != nil
    }
}

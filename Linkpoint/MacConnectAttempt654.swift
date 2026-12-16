import Foundation

// Mirror cycle 654 (macOS) - connect-failure attempt
// token, the audit follow-on to c653 surfacing. Cycle
// 653 keyed the notice by account only, so one race
// survived: the failure handler hops to the main actor
// in a Task, and if the user logs out and back in as
// the SAME account before that Task runs, the queued
// failure from attempt N passes the account check
// against attempt N+1's live session and banners a
// healthy window as "not connected". Account equality
// cannot tell two logins of one account apart; an
// attempt token can. This is the iOS c653 retention
// token semantics translated to macOS parameters:
// the token lives on this window's per-window service
// (multi-window: each window's service/VM pair counts
// its own attempts, never app-wide), is minted when a
// login result is retained, supersedes at the next
// login, and is invalidated by disconnect, so a late
// or queued completion from any earlier attempt -
// same account or not - is stale by construction.
// Token 0 means "no attempt" and never accepts.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacConnectAttempt654 {
    /// Monotonic per-service attempt counter. `begin`
    /// mints the token for a freshly retained login;
    /// `invalidate` (disconnect/logout) moves the
    /// watermark past every outstanding token without
    /// minting an attempt anyone can present.
    struct Tracker: Equatable {
        private(set) var current = 0

        mutating func begin() -> Int {
            current += 1
            return current
        }

        mutating func invalidate() {
            current += 1
        }

        func accepts(_ token: Int) -> Bool {
            token != 0 && token == current
        }
    }

    enum Decision: Equatable {
        case present
        case duplicate
        case staleAccount
        case staleAttempt
        case teardownNoise
    }

    /// c653 decide, with the attempt check ahead of
    /// the account check: a superseded attempt is
    /// stale even when its account matches the live
    /// session (the same-account re-login race).
    /// Teardown noise still wins over everything.
    static func decide(
        existing: MacConnectFailure653.Notice?,
        account: String,
        sessionAccount: String?,
        ownerTornDown: Bool,
        token: Int,
        currentToken: Int
    ) -> Decision {
        guard !ownerTornDown else { return .teardownNoise }
        guard token != 0, token == currentToken
        else { return .staleAttempt }
        switch MacConnectFailure653.decide(
            existing: existing,
            account: account,
            sessionAccount: sessionAccount,
            ownerTornDown: false
        ) {
        case .present: return .present
        case .duplicate: return .duplicate
        case .staleAccount: return .staleAccount
        case .teardownNoise: return .teardownNoise
        }
    }
}

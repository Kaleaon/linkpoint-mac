import Foundation

// Mirror cycle 654 test vectors: connect-failure
// attempt token (supersede, same-account re-login
// race, disconnect watermark, token 0 never accepts).
// No session, no window, no grid.

enum MacConnectAttempt654TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacConnectAttempt654
        let notice = MacConnectFailure653.notice(
            account: "Ada Resident",
            rawMessage: "handshake timed out")

        var tracker = P.Tracker()
        check("no-attempt-accepts-nothing",
              !tracker.accepts(0) && !tracker.accepts(1))
        let first = tracker.begin()
        check("first-attempt-accepts",
              first == 1 && tracker.accepts(first))
        let second = tracker.begin()
        check("supersede-stales-first",
              second == 2 && !tracker.accepts(first)
                  && tracker.accepts(second))
        tracker.invalidate()
        check("disconnect-watermark",
              !tracker.accepts(second) && !tracker.accepts(0))
        let third = tracker.begin()
        check("attempt-after-disconnect",
              third == 4 && tracker.accepts(third))

        check("current-attempt-presents",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: false,
                       token: third,
                       currentToken: tracker.current) == .present)
        check("same-account-old-attempt-stale",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: false,
                       token: first,
                       currentToken: tracker.current)
                  == .staleAttempt)
        check("zero-token-stale",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: false,
                       token: 0,
                       currentToken: tracker.current)
                  == .staleAttempt)
        check("teardown-wins-over-stale-attempt",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: true,
                       token: first,
                       currentToken: tracker.current)
                  == .teardownNoise)
        check("current-attempt-other-account-stale",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Bob Resident",
                       ownerTornDown: false,
                       token: third,
                       currentToken: tracker.current)
                  == .staleAccount)
        check("current-attempt-repeat-duplicate",
              P.decide(existing: notice, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: false,
                       token: third,
                       currentToken: tracker.current)
                  == .duplicate)
        return failures
    }
}

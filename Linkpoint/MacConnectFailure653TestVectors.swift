import Foundation

// Mirror cycle 653 test vectors: connect-failure
// surfacing policy (exactly-once, account-keyed,
// teardown suppressed, blank text generic, menu gate).
// No session, no window, no grid.

enum MacConnectFailure653TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacConnectFailure653
        let first = P.notice(account: "Ada Resident",
                             rawMessage: "handshake timed out")

        check("first-failure-presents",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: false) == .present)
        check("repeat-is-duplicate",
              P.decide(existing: first, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: false) == .duplicate)
        check("other-account-is-stale",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Bob Resident",
                       ownerTornDown: false) == .staleAccount)
        check("no-session-is-stale",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: nil,
                       ownerTornDown: false) == .staleAccount)
        check("teardown-is-noise",
              P.decide(existing: nil, account: "Ada Resident",
                       sessionAccount: "Ada Resident",
                       ownerTornDown: true) == .teardownNoise)
        check("teardown-wins-over-stale",
              P.decide(existing: first, account: "Ada Resident",
                       sessionAccount: nil,
                       ownerTornDown: true) == .teardownNoise)
        check("blank-message-generic",
              P.sanitizedMessage("  \n ") == P.genericMessage)
        check("message-trimmed",
              P.sanitizedMessage("  boom  ") == "boom")
        check("message-capped",
              P.sanitizedMessage(
                  String(repeating: "x", count: 400)).count
                  == P.maxMessageLength)
        check("menu-gate",
              P.menuEnabled(notice: first)
                  && !P.menuEnabled(notice: nil))
        check("copy-never-claims-connected",
              P.recoveryHint.contains("not connected"))
        return failures
    }
}

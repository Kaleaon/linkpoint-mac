import Foundation

// Mirror cycle 650 test vectors: session-attach policy
// (logout/no-owner/torn-down owner detach only; account
// plus live owner attaches; blank names name nobody).
// No session, no window, no framework.

enum MacSessionAttach650TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func decide(
            _ account: String?, owner: Bool,
            tornDown: Bool = false
        ) -> MacSessionAttach650.Decision {
            MacSessionAttach650.decide(
                accountName: account,
                hasLiveOwner: owner,
                ownerTornDown: tornDown)
        }

        check("logout-detaches",
              decide(nil, owner: false) == .detachOnly)
        check("logout-with-stale-owner-detaches",
              decide(nil, owner: true) == .detachOnly)
        check("blank-account-detaches",
              decide("   ", owner: true) == .detachOnly)
        check("account-no-owner-detaches",
              decide("Kal Resident", owner: false)
              == .detachOnly)
        check("account-torn-down-owner-detaches",
              decide("Kal Resident", owner: true,
                     tornDown: true) == .detachOnly)
        check("account-live-owner-attaches",
              decide("Kal Resident", owner: true)
              == .attach)
        check("padded-account-attaches",
              decide("  Kal Resident  ", owner: true)
              == .attach)
        check("self-name-trimmed",
              MacSessionAttach650.selfName(
                  "  Kal Resident  ") == "Kal Resident")
        check("self-name-nil-account",
              MacSessionAttach650.selfName(nil) == nil)
        check("self-name-blank-account",
              MacSessionAttach650.selfName("  ") == nil)
        return failures
    }
}

import Foundation

// Mirror cycle 651 test vectors: LoginResult retention
// policy (success retains, failure never overwrites,
// one-shot account-keyed hand-off, torn-down refusal
// does not consume, clear drops). No session, no
// window, no framework.

enum MacConnectRetention651TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        var r = MacConnectRetention651()
        check("starts-empty", !r.hasRetainedResult)
        check("take-when-empty-refused",
              !r.takeForConnect(
                  account: "Kal Resident",
                  ownerTornDown: false))

        r.retain(account: "  Kal Resident  ")
        check("success-retains-trimmed",
              r.retainedAccount == "Kal Resident")
        r.noteFailedLogin()
        check("failure-never-overwrites",
              r.retainedAccount == "Kal Resident")
        check("other-account-refused",
              !r.takeForConnect(
                  account: "Other Resident",
                  ownerTornDown: false))
        check("refusal-does-not-consume",
              r.hasRetainedResult)
        check("torn-down-owner-refused",
              !r.takeForConnect(
                  account: "Kal Resident",
                  ownerTornDown: true))
        check("torn-down-refusal-keeps-retention",
              r.hasRetainedResult)
        check("matching-take-succeeds",
              r.takeForConnect(
                  account: " Kal Resident ",
                  ownerTornDown: false))
        check("take-consumes", !r.hasRetainedResult)
        check("second-take-refused",
              !r.takeForConnect(
                  account: "Kal Resident",
                  ownerTornDown: false))

        r.retain(account: "Kal Resident")
        r.retain(account: "Other Resident")
        check("newest-success-replaces",
              r.retainedAccount == "Other Resident")
        r.clear()
        check("clear-drops", !r.hasRetainedResult)

        r.retain(account: "   ")
        check("blank-account-retains-nothing",
              !r.hasRetainedResult)
        return failures
    }
}

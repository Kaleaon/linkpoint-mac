import Foundation

// Mirror cycle 652 test vectors: connect(result:) call
// policy (start only with retained result + live owner
// + not already started; failure recorded, teardown
// noise suppressed). No session, no window, no grid.

enum MacConnectCall652TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacConnectCall652

        check("retained-live-fresh-starts",
              P.decide(hasRetainedResult: true,
                       ownerTornDown: false,
                       connectAlreadyStarted: false)
                  == .startConnect)
        check("no-retention-holds",
              P.decide(hasRetainedResult: false,
                       ownerTornDown: false,
                       connectAlreadyStarted: false)
                  == .holdNoRetainedResult)
        check("torn-down-holds",
              P.decide(hasRetainedResult: true,
                       ownerTornDown: true,
                       connectAlreadyStarted: false)
                  == .holdOwnerTornDown)
        check("already-started-holds",
              P.decide(hasRetainedResult: true,
                       ownerTornDown: false,
                       connectAlreadyStarted: true)
                  == .holdAlreadyStarted)
        check("no-retention-wins-over-torn-down",
              P.decide(hasRetainedResult: false,
                       ownerTornDown: true,
                       connectAlreadyStarted: true)
                  == .holdNoRetainedResult)
        check("torn-down-wins-over-started",
              P.decide(hasRetainedResult: true,
                       ownerTornDown: true,
                       connectAlreadyStarted: true)
                  == .holdOwnerTornDown)
        check("failure-recorded-when-live",
              P.failureDisposition(ownerTornDown: false)
                  == .recordFailure)
        check("failure-after-teardown-is-noise",
              P.failureDisposition(ownerTornDown: true)
                  == .teardownNoise)
        return failures
    }
}

// Golden checks for mirror cycle 657 (macOS atomic
// session lifecycle latch). Pure data + self-check;
// mirrored by the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacSessionLifecycle657TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias L = MacSessionLifecycle657.Latch

        // M657-1: connect claimed exactly once.
        var a = L()
        check(!a.connectStarted && !a.tornDown
              && a.failure == nil, "initial")
        check(a.claimConnect(), "connect-first")
        check(a.connectStarted, "connect-latched")
        check(!a.claimConnect(), "connect-second-refused")

        // M657-3: failure recorded once, duplicates
        // dropped without mutating.
        check(a.recordFailure("boom"), "failure-first")
        check(a.failure == "boom", "failure-kept")
        check(!a.recordFailure("later"),
              "failure-second-refused")
        check(a.failure == "boom", "failure-not-overwritten")

        // M657-2: teardown wins once, clears failure.
        check(a.claimTeardown(), "teardown-first")
        check(a.tornDown && a.failure == nil,
              "teardown-clears-failure")
        check(!a.claimTeardown(), "teardown-second-refused")

        // M657-4: nothing resurrects after teardown.
        check(!a.claimConnect(), "connect-after-teardown")
        check(!a.recordFailure("ghost"),
              "failure-after-teardown")
        check(a.failure == nil, "ghost-not-recorded")

        // Failure before any connect is refused.
        var b = L()
        check(!b.recordFailure("early"),
              "failure-before-connect")
        check(b.failure == nil, "early-not-recorded")
        check(b.claimConnect(), "connect-after-early")
        check(b.recordFailure("real"), "failure-after-connect")

        // Teardown before connect blocks connect.
        var c = L()
        check(c.claimTeardown(), "teardown-before-connect")
        check(!c.claimConnect(), "connect-blocked")
        check(!c.recordFailure("never"), "failure-blocked")

        return failed
    }
}

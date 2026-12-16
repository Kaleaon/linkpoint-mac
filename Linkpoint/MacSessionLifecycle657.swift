import Foundation

// Mirror cycle 657 (macOS) — atomic per-window session
// lifecycle latch. Android origin: 138f00e1..b985a099
// tip is the PR #1001 merge; its core commit eab39a70
// ("Fix intermittent :core:test concurrency and timing
// flakes") makes ViewerSession's job registries
// synchronized — add/drain/replace under one lock,
// drain clears, replace returns the previous jobs to
// cancel — and starts circuit collectors UNDISPATCHED
// so no message is lost before subscription.
//
// macOS translation, never a copy: the mac shell owns
// no job list (base owns the coroutines; each session
// window owns one MacViewerSession + scope, File > New
// Window never shares it). The same race class lives
// in the owner's lifecycle flags instead: they were
// plain vars, the base connect completion mutates
// connectFailure from an unknown queue, and logout() /
// disconnect() each did a non-atomic isTornDown check
// — a window close racing a menu logout could pass
// both guards (double scope cancel, logout after
// disconnect), and a failure could land after
// teardown cleared it. This latch is the synchronized
// registry's macOS form: every transition is claimed
// exactly once under the owner's lock, the failure
// handler is drained under the lock and fired outside
// it, and stale transitions never mutate.
//
// Contract:
//  M657-1 claimConnect succeeds exactly once, and
//         never after teardown (base connect throws
//         on a non-DISCONNECTED session; a torn-down
//         owner must never reach it).
//  M657-2 claimTeardown succeeds exactly once across
//         logout + disconnect combined; the winner
//         alone cancels the scope. Teardown clears
//         any recorded failure (the c652/c653
//         semantics, now atomic).
//  M657-3 recordFailure succeeds only for the claimed
//         connect, only before teardown, and only
//         once — a duplicate or post-teardown
//         completion is dropped, never bannered over
//         a healthy re-login in another window.
//  M657-4 No transition resurrects: after teardown,
//         connect and failure claims stay refused
//         forever (a cancelled scope cannot be
//         un-cancelled; re-login builds a new owner).
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacSessionLifecycle657 {

    struct Latch: Equatable {
        private(set) var connectStarted = false
        private(set) var tornDown = false
        private(set) var failure: String?

        /// M657-1: exactly-once connect claim.
        mutating func claimConnect() -> Bool {
            guard !tornDown, !connectStarted else {
                return false
            }
            connectStarted = true
            return true
        }

        /// M657-2: exactly-once teardown claim across
        /// logout/disconnect; clears the failure.
        mutating func claimTeardown() -> Bool {
            guard !tornDown else { return false }
            tornDown = true
            failure = nil
            return true
        }

        /// M657-3: record the one connect failure.
        /// Refused before connect, after teardown, or
        /// when a failure is already recorded; a
        /// refusal never mutates.
        mutating func recordFailure(
            _ message: String
        ) -> Bool {
            guard connectStarted, !tornDown,
                  failure == nil else {
                return false
            }
            failure = message
            return true
        }
    }
}

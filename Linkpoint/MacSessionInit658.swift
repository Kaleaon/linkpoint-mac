import Foundation

// Mirror cycle 658 (macOS) — ViewerSession init
// parameters at the current base surface. Origin:
// the newest Apple landing 45d149ac (iOS cycle 657)
// fixed the iphoneos build against base pin 4fa5741c,
// where ViewerSession gained complexityDebounceMs /
// complexityMaxWaitMs / complexityDispatcher /
// networkMonitor / errorRecoveryManager. The macOS
// shell still constructed the stale 7-parameter form
// (base f251ca87), which cannot compile against a
// framework built from current base — the catch-up
// named in the macOS cycle-657 record.
//
// macOS translation, never an iOS copy: this shell
// builds one MacViewerSession per login window
// (multi-window, File > New Window), so every value
// here is per-window — the network monitor and error
// recovery manager are constructed fresh in init and
// never shared across windows, exactly as each
// window already gets its own scope. The numeric
// values are the base Kotlin defaults re-expressed,
// not new macOS choices: Kotlin default arguments
// do not cross into Swift, so all twelve parameters
// are passed explicitly. Dispatchers /
// BasicNetworkMonitor are not re-exported through
// the generated header (the same reason
// linkpointMainScope() exists), so the core hands
// them over via ShellScope helpers — see
// docs/linkpoint-base-shellscope-session-params.patch,
// applied to the base checkout before building
// Frameworks/LinkpointBase.xcframework until the
// helpers land upstream.
//
// Contract:
//  M658-1 The five timeout/debounce values equal the
//         base defaults (handshake 30 s, silence
//         60 s, watchdog 5 s, complexity debounce
//         250 ms, complexity max wait 1 s).
//  M658-2 Ordering invariants the base relies on:
//         debounce < maxWait (a debounce at or past
//         the max wait would starve complexity
//         updates), watchdog < silence (the watchdog
//         must tick inside the silence window it
//         polices), handshake < silence.
//  M658-3 Validation refuses non-positive values
//         and any ordering violation without
//         mutating — a future edit that breaks an
//         invariant fails the vectors, not a live
//         session window.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacSessionInit658 {

    /// Base defaults, re-expressed (M658-1).
    static let handshakeTimeoutMs: Int64 = 30_000
    static let silenceTimeoutMs: Int64 = 60_000
    static let watchdogIntervalMs: Int64 = 5_000
    static let complexityDebounceMs: Int64 = 250
    static let complexityMaxWaitMs: Int64 = 1_000

    /// M658-2/M658-3: pure validation of a candidate
    /// parameter set. Returns the violated rule
    /// names; empty means the set may be handed to
    /// ViewerSession.
    static func violations(
        handshakeTimeoutMs: Int64,
        silenceTimeoutMs: Int64,
        watchdogIntervalMs: Int64,
        complexityDebounceMs: Int64,
        complexityMaxWaitMs: Int64
    ) -> [String] {
        var bad: [String] = []
        let all = [
            handshakeTimeoutMs, silenceTimeoutMs,
            watchdogIntervalMs, complexityDebounceMs,
            complexityMaxWaitMs,
        ]
        if all.contains(where: { $0 <= 0 }) {
            bad.append("non-positive")
        }
        if complexityDebounceMs >= complexityMaxWaitMs {
            bad.append("debounce-not-under-max-wait")
        }
        if watchdogIntervalMs >= silenceTimeoutMs {
            bad.append("watchdog-not-under-silence")
        }
        if handshakeTimeoutMs >= silenceTimeoutMs {
            bad.append("handshake-not-under-silence")
        }
        return bad
    }

    /// The shipped defaults must always validate.
    static var defaultsValid: Bool {
        violations(
            handshakeTimeoutMs: handshakeTimeoutMs,
            silenceTimeoutMs: silenceTimeoutMs,
            watchdogIntervalMs: watchdogIntervalMs,
            complexityDebounceMs: complexityDebounceMs,
            complexityMaxWaitMs: complexityMaxWaitMs
        ).isEmpty
    }
}

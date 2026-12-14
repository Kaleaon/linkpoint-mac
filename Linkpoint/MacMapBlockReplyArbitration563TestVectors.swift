// Test vectors for MacMapBlockReplyArbitration563 (cycle 563).
// Pure value checks, run by the macOS test target under Xcode;
// UNVERIFIED-ON-APPLE until then. Each vector names the Android
// PR #579 behaviour it pins.

import Foundation

enum MacMapBlockReplyArbitration563TestVectors {

    private static func state(
        search: Bool, waiter: Bool = true, target: String? = "TargetSim",
        until: Int64 = 1_000
    ) -> MacMapBlockArbitrationState563 {
        MacMapBlockArbitrationState563(
            searchActive: search, teleportWaiterActive: waiter,
            teleportTargetName: target, mapBlockRequestActiveUntilMs: until)
    }

    private static let sentinel = MacMapBlock563(x: 0, y: 0, name: "")
    private static let ahern = MacMapBlock563(x: 1000, y: 1000, name: "Ahern")
    private static let target = MacMapBlock563(x: 1050, y: 1060, name: "TargetSim")

    /// (name, actual, expected)
    static var decisionVectors:
        [(String, MacMapBlockReplyDecision563, MacMapBlockReplyDecision563)] {
        [
            // The PR #579 race: empty reply while a search for
            // "Ahern" and a teleport lookup for "TargetSim" are
            // both in flight must not fail the teleport.
            ("emptyDuringSearchKeepsTeleportPending",
             MacMapBlockReplyArbitration563.decide(
                blocks: [], state: state(search: true), monotonicNowMs: 2_000),
             .deliverToSearchOnly),
            // Sentinel completing the search on this packet still
            // must not complete the teleport waiter.
            ("sentinelCompletingSearchKeepsTeleportPending",
             MacMapBlockReplyArbitration563.decide(
                blocks: [ahern, sentinel], state: state(search: true),
                monotonicNowMs: 2_000),
             .deliverToSearchOnly),
            // No search: canonical sentinel is a true teleport
            // sentinel (target not found).
            ("sentinelWithoutSearchCompletesTeleport",
             MacMapBlockReplyArbitration563.decide(
                blocks: [sentinel], state: state(search: false),
                monotonicNowMs: 500),
             .completeTeleport(alsoDeliverToSearch: false)),
            // No search: empty reply past the request deadline
            // completes the teleport waiter.
            ("emptyPastDeadlineCompletesTeleport",
             MacMapBlockReplyArbitration563.decide(
                blocks: [], state: state(search: false), monotonicNowMs: 1_000),
             .completeTeleport(alsoDeliverToSearch: false)),
            // Empty reply before the deadline, no search: not yet
            // a sentinel, waiter stays pending.
            ("emptyBeforeDeadlineIgnored",
             MacMapBlockReplyArbitration563.decide(
                blocks: [], state: state(search: false), monotonicNowMs: 999),
             .ignore),
            // Target match completes even while a search is
            // active, and the search still receives the packet.
            ("targetMatchDuringSearchCompletesAndFeedsSearch",
             MacMapBlockReplyArbitration563.decide(
                blocks: [target], state: state(search: true),
                monotonicNowMs: 500),
             .completeTeleport(alsoDeliverToSearch: true)),
            // Target match is case-insensitive (Android
            // equals(ignoreCase = true)).
            ("targetMatchCaseInsensitive",
             MacMapBlockReplyArbitration563.decide(
                blocks: [MacMapBlock563(x: 1050, y: 1060, name: "targetsim")],
                state: state(search: false), monotonicNowMs: 500),
             .completeTeleport(alsoDeliverToSearch: false)),
            // Untargeted lookup completes on any reply.
            ("untargetedLookupCompletes",
             MacMapBlockReplyArbitration563.decide(
                blocks: [ahern], state: state(search: false, target: nil),
                monotonicNowMs: 500),
             .completeTeleport(alsoDeliverToSearch: false)),
            // Non-matching blocks, no search: waiter stays pending.
            ("nonMatchWithoutSearchIgnored",
             MacMapBlockReplyArbitration563.decide(
                blocks: [ahern], state: state(search: false),
                monotonicNowMs: 500),
             .ignore),
            // No waiter, search active: search-only delivery.
            ("noWaiterSearchOnly",
             MacMapBlockReplyArbitration563.decide(
                blocks: [ahern], state: state(search: true, waiter: false),
                monotonicNowMs: 500),
             .deliverToSearchOnly),
            // Neither waiter nor search: ignore.
            ("noWaiterNoSearchIgnored",
             MacMapBlockReplyArbitration563.decide(
                blocks: [ahern], state: state(search: false, waiter: false),
                monotonicNowMs: 500),
             .ignore),
            // A named origin block is not the canonical sentinel.
            ("namedOriginIsNotSentinel",
             MacMapBlockReplyArbitration563.decide(
                blocks: [MacMapBlock563(x: 0, y: 0, name: "Origin")],
                state: state(search: false), monotonicNowMs: 2_000),
             .ignore),
        ]
    }

    static var formatVectors: [(String, String, String)] {
        [
            ("scale3", MacDiagnosticNumber563.fixed(1.5, fractionDigits: 3),
             "1.500"),
            ("uv2", MacDiagnosticNumber563.fixed(0.25, fractionDigits: 2),
             "0.25"),
            ("percent1", MacDiagnosticNumber563.percent1(0.1234), "12.3%"),
            ("nan", MacDiagnosticNumber563.fixed(.nan, fractionDigits: 3),
             "NaN"),
            ("infinity",
             MacDiagnosticNumber563.fixed(.infinity, fractionDigits: 3),
             "Infinity"),
            ("negativeInfinity",
             MacDiagnosticNumber563.fixed(-.infinity, fractionDigits: 3),
             "-Infinity"),
        ]
    }

    static func failures() -> [String] {
        var out: [String] = []
        for (name, actual, expected) in decisionVectors where actual != expected {
            out.append("\(name): \(actual) != \(expected)")
        }
        for (name, actual, expected) in formatVectors where actual != expected {
            out.append("\(name): \(actual) != \(expected)")
        }
        return out
    }
}

// Golden checks for mirror cycle 602 (Android
// PR #776 source-scraping ratchet, macOS form).
// Pure data + self-check; mirrored by the python
// replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacSourceScrapingRatchet602TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacSourceScrapingRatchet602

        // Baseline: no scraper, no entry -> clean.
        check(P.verdict(actual: nil, ceiling: nil,
                        previousCeiling: nil,
                        hasPrevious: true) == .clean,
              "baseline-clean")
        // New scraper without an entry -> unlisted.
        check(P.verdict(actual: 3, ceiling: nil,
                        previousCeiling: nil,
                        hasPrevious: true) == .unlisted,
              "unlisted-scraper")
        // Exact ceiling passes.
        check(P.verdict(actual: 5, ceiling: 5,
                        previousCeiling: 5,
                        hasPrevious: true) == .exact,
              "exact-ceiling")
        // Growth past ceiling fails.
        check(P.verdict(actual: 6, ceiling: 5,
                        previousCeiling: 5,
                        hasPrevious: true) == .overCeiling,
              "over-ceiling")
        // Slack must auto-lower, never carried.
        check(P.verdict(actual: 2, ceiling: 5,
                        previousCeiling: 5,
                        hasPrevious: true)
              == .slackMustLower(to: 2),
              "slack-must-lower")
        // Zero / gone means stale entry removal.
        check(P.verdict(actual: 0, ceiling: 5,
                        previousCeiling: 5,
                        hasPrevious: true)
              == .staleRemoveEntry, "zero-stale")
        check(P.verdict(actual: nil, ceiling: 5,
                        previousCeiling: 5,
                        hasPrevious: true)
              == .staleRemoveEntry, "gone-stale")
        // Upward re-baseline: new entry fails even
        // when actual matches its ceiling.
        check(P.verdict(actual: 4, ceiling: 4,
                        previousCeiling: nil,
                        hasPrevious: true)
              == .newEntryForbidden, "new-entry")
        // Raised ceiling fails even at exact actual.
        check(P.verdict(actual: 9, ceiling: 9,
                        previousCeiling: 5,
                        hasPrevious: true)
              == .increaseForbidden, "raised-ceiling")
        // Lowered ceiling at exact actual passes:
        // the ratchet tightening is the point.
        check(P.verdict(actual: 2, ceiling: 2,
                        previousCeiling: 5,
                        hasPrevious: true) == .exact,
              "lowered-exact")
        // Without a previous allowlist, exact still
        // passes (first adoption), slack still fails.
        check(P.verdict(actual: 5, ceiling: 5,
                        previousCeiling: nil,
                        hasPrevious: false) == .exact,
              "no-previous-exact")
        check(P.verdict(actual: 1, ceiling: 5,
                        previousCeiling: nil,
                        hasPrevious: false)
              == .slackMustLower(to: 1),
              "no-previous-slack")
        // Contract constants: no regenerate mode,
        // no upward moves, no slack, repo-wide scan.
        check(P.forbiddenFlags.contains(
                "--write-allowlist"), "no-regenerate")
        check(!P.upwardRebaselineAllowed, "no-upward")
        check(!P.ceilingSlackAllowed, "no-slack")
        check(P.scanScope == "**/*.swift", "repo-wide")
        // Only exact/clean pass.
        check(P.passes(.exact) && P.passes(.clean),
              "passes")
        check(!P.passes(.overCeiling)
              && !P.passes(.slackMustLower(to: 1))
              && !P.passes(.staleRemoveEntry)
              && !P.passes(.unlisted)
              && !P.passes(.newEntryForbidden)
              && !P.passes(.increaseForbidden),
              "failures-block")
        return failed
    }
}

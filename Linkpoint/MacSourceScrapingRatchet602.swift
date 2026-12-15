import Foundation

// Mirror cycle 602 (macOS): Android range
// bb0fb41b..361d97d5 is PR #683 (raise minSdk to
// 29, remove pre-Android-10 shims) plus a spotless
// blank-line fix -- an Android deployment floor,
// no user behaviour on supported devices, and
// raising the macOS deployment target (14.0) to
// match would invent a product decision. So this
// leg mirrors the owed Android PR #776 instead
// (merge e8f0f2a6): the CI ratchet that stops new
// source-scraping tests, translated to this repo.
//
// macOS parameters differ from both Android and
// iOS: there is no separate test target here --
// TestVectors live in the app target under
// Linkpoint/ -- so the scan scope is every .swift
// file in the repo, and the read APIs are the
// Foundation ones (String/Data contentsOf,
// FileHandle, FileManager contents(atPath:)).
// In-memory seam policies that receive source
// strings as parameters are not scrapers.
//
// Defects in the Android original NOT copied:
//  * --write-allowlist regenerate-to-green: no
//    regenerate mode exists in the checker.
//  * Upward re-baseline: against the previous
//    allowlist, new entries and raised ceilings
//    fail even when actual matches the ceiling.
//  * App-test / readText-only holes: scan is
//    repo-wide and covers all Foundation reads.
//  * Ceilings never auto-lower: slack fails and
//    must be lowered to actual in the same change;
//    zero means the entry is stale and removed.
// Enforced by tools/ci/check_source_scraping_tests.py
// + tools/ci/source_scraping_test_allowlist.txt
// (baseline: zero scrapers, zero entries).
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacSourceScrapingRatchet602 {
    /// Repo-relative scan scope: every Swift file,
    /// app and TestVectors alike.
    static let scanScope = "**/*.swift"
    static let allowlistPath =
        "tools/ci/source_scraping_test_allowlist.txt"
    static let checkerPath =
        "tools/ci/check_source_scraping_tests.py"

    /// Flags the checker must never grow: a
    /// regenerate mode turns new scrapers green.
    static let forbiddenFlags = ["--write-allowlist"]
    static let upwardRebaselineAllowed = false
    static let ceilingSlackAllowed = false

    enum Verdict: Equatable {
        /// Actual equals ceiling exactly.
        case exact
        /// Actual exceeds ceiling: new scraping.
        case overCeiling
        /// Actual below ceiling: lower the ceiling
        /// to actual in the same change.
        case slackMustLower(to: Int)
        /// No longer scrapes (or file gone):
        /// remove the allowlist entry.
        case staleRemoveEntry
        /// Scrapes with no allowlist entry.
        case unlisted
        /// Entry absent from previous allowlist:
        /// upward re-baseline, never allowlistable.
        case newEntryForbidden
        /// Ceiling raised vs previous allowlist.
        case increaseForbidden
        /// Does not scrape and is not listed.
        case clean
    }

    /// Judge one file. `actual` is its scraping
    /// check count (nil = does not scrape / gone),
    /// `ceiling` its allowlist entry (nil = none),
    /// `previousCeiling` its entry in the previous
    /// allowlist (nil = none / no previous given
    /// is distinguished by `hasPrevious`).
    static func verdict(
        actual: Int?,
        ceiling: Int?,
        previousCeiling: Int?,
        hasPrevious: Bool
    ) -> Verdict {
        // Re-baseline checks first: they fail even
        // when actual matches the raised ceiling.
        if hasPrevious, let ceiling {
            guard let previousCeiling else {
                return .newEntryForbidden
            }
            if ceiling > previousCeiling {
                return .increaseForbidden
            }
        }
        guard let ceiling else {
            return actual == nil ? .clean : .unlisted
        }
        guard let actual, actual > 0 else {
            return .staleRemoveEntry
        }
        if actual > ceiling { return .overCeiling }
        if actual < ceiling {
            return .slackMustLower(to: actual)
        }
        return .exact
    }

    /// Only exact and clean pass CI; every other
    /// verdict is a required edit, not a warning.
    static func passes(_ verdict: Verdict) -> Bool {
        verdict == .exact || verdict == .clean
    }
}

// Test vectors for MacSimStatsFreshness578 (mirror cycle 578,
// D645 / Appendix C.17). Pure Foundation; runAll() returns
// failure labels, empty = pass. UNVERIFIED-ON-APPLE: no Xcode
// in this sandbox; balance-checked and replica-verified instead.

import Foundation

public enum MacSimStatsFreshness578TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ label: String, _ condition: Bool) {
            if !condition { failures.append(label) }
        }

        // Four distinct kinds, stale distinct from the rest.
        check("four-kinds",
              MacStateBlockKind578.allCases.count == 4
              && Set(MacStateBlockKind578.allCases.map(\.rawValue))
                  == ["loading", "empty", "error", "stale"])
        check("stale-muted",
              MacStateBlockKind578.stale.accentRole == .muted
              && !MacStateBlockKind578.stale.showsLoader
              && !MacStateBlockKind578.stale.announcementIsAssertive)
        check("loader-only-loading",
              MacStateBlockKind578.loading.showsLoader
              && !MacStateBlockKind578.empty.showsLoader
              && !MacStateBlockKind578.error.showsLoader)
        check("error-assertive",
              MacStateBlockKind578.error.announcementIsAssertive
              && MacStateBlockKind578.error.accentRole == .error)
        check("distinct-symbols-ids-keys",
              Set(MacStateBlockKind578.allCases.map(\.symbolName)).count == 4
              && Set(MacStateBlockKind578.allCases
                     .map(\.accessibilityIdentifier)).count == 4
              && MacStateBlockKind578.stale.fallbackMessageKey
                  == "state_block_stale_default")

        let base: Int64 = 1_767_225_600_000  // 2026-01-01T00:00:00Z
        func sample(updatedAtMs: Int64) -> MacSimTelemetry567 {
            MacSimTelemetry567(simFps: 44.8, timeDilation: 0.998,
                               pingRttMs: 48, regionX: 1000,
                               regionY: 1001, updatedAtMs: updatedAtMs)
        }

        // Live: age + source shown, ok colour, no state block.
        let live = MacSimStatsFreshness578(
            telemetry: sample(updatedAtMs: base), regionName: "AGNI",
            nowMs: base + 2_000)
        check("live-state", live.state == .live
              && live.headerText == "SIMSTATS · LIVE"
              && live.accentRole == .okLive
              && live.stateBlockKind == nil
              && !live.figuresAreHistory)
        check("live-age-source",
              live.ageText == "2s ago"
              && live.freshnessLine.contains("Updated 2s ago")
              && live.freshnessLine.contains("SimStats · AGNI (1000, 1001)")
              && live.lastUpdateDateText == nil)

        // Boundary: exactly staleAfterMs is live, +1 ms stale.
        check("live-boundary",
              MacSimStatsFreshness578(
                  telemetry: sample(updatedAtMs: base),
                  regionName: "AGNI",
                  nowMs: base + MacSimStatsFreshness578.staleAfterMs)
                  .state == .live)
        let stale = MacSimStatsFreshness578(
            telemetry: sample(updatedAtMs: base), regionName: "ADITI",
            nowMs: base + 3_600_000)
        check("stale-state", stale.state == .stale
              && stale.headerText == "SIMSTATS · STALE"
              && stale.stateBlockKind == .stale
              && stale.figuresAreHistory)
        check("stale-no-ok-colour", stale.accentRole == .muted
              && stale.accentRole != .okLive)
        check("stale-date-age-source",
              stale.lastUpdateDateText == "2026-01-01 00:00:00 UTC"
              && stale.freshnessLine.contains(
                  "Last updated 2026-01-01 00:00:00 UTC (1h ago)")
              && stale.freshnessLine.contains("SimStats · ADITI")
              && stale.freshnessLine.contains("history"))
        check("stale-menu-copy", stale.menuItemEnabled
              && stale.copyIncludesFreshnessLine)

        // Stale wins over refresh/error; figures stay history.
        let staleRefreshing = MacSimStatsFreshness578(
            telemetry: sample(updatedAtMs: base), regionName: "ADITI",
            isLoading: true, hasError: true, nowMs: base + 60_000)
        check("stale-wins", staleRefreshing.state == .stale
              && staleRefreshing.stateBlockKind == .stale
              && staleRefreshing.accentRole == .muted)

        // Clock skew reads stale, never live, age withheld.
        let skewed = MacSimStatsFreshness578(
            telemetry: sample(updatedAtMs: base), regionName: "AGNI",
            nowMs: base - 1_000)
        check("skew-stale", skewed.state == .stale
              && skewed.ageMs == nil && skewed.ageText == nil
              && skewed.lastUpdateDateText != nil
              && skewed.accentRole == .muted)

        // No sample: loading / empty / error stay distinct,
        // menu disabled, no ok colour, source never invented.
        let loading = MacSimStatsFreshness578(
            telemetry: MacSimTelemetry567(), regionName: nil,
            isLoading: true, nowMs: base)
        let empty = MacSimStatsFreshness578(
            telemetry: MacSimTelemetry567(), regionName: "  ",
            nowMs: base)
        let error = MacSimStatsFreshness578(
            telemetry: MacSimTelemetry567(), regionName: nil,
            isLoading: true, hasError: true, nowMs: base)
        check("no-sample-kinds",
              loading.stateBlockKind == .loading
              && empty.stateBlockKind == .empty
              && error.stateBlockKind == .error
              && loading.state == .noSample)
        check("no-sample-honest",
              !loading.menuItemEnabled
              && loading.accentRole != .okLive
              && error.accentRole == .error
              && empty.sourceText == "SimStats · source not reported"
              && empty.freshnessLine.contains("No SimStats sample yet"))

        // Explicit source label wins and is trimmed/capped.
        let labelled = MacSimStatsFreshness578(
            telemetry: sample(updatedAtMs: base), regionName: "AGNI",
            sourceLabel: "  live circuit  ", nowMs: base + 1_000)
        check("source-label", labelled.sourceText == "live circuit")

        // Age ladder.
        check("age-ladder",
              MacSimStatsFreshness578.ageText(ageMs: 0) == "just now"
              && MacSimStatsFreshness578.ageText(ageMs: 59_000) == "59s ago"
              && MacSimStatsFreshness578.ageText(ageMs: 120_000) == "2m ago"
              && MacSimStatsFreshness578.ageText(ageMs: 7_200_000) == "2h ago"
              && MacSimStatsFreshness578.ageText(ageMs: 172_800_000) == "2d ago"
              && MacSimStatsFreshness578.ageText(ageMs: -5) == "just now")

        // Announce live->stale once, key window only.
        check("announce-transition",
              MacSimStatsFreshness578.shouldAnnounceTransition(
                  from: .live, to: .stale, windowIsKey: true)
              && !MacSimStatsFreshness578.shouldAnnounceTransition(
                  from: .live, to: .stale, windowIsKey: false)
              && !MacSimStatsFreshness578.shouldAnnounceTransition(
                  from: .stale, to: .stale, windowIsKey: true)
              && !MacSimStatsFreshness578.shouldAnnounceTransition(
                  from: nil, to: .stale, windowIsKey: true))

        // macOS parameters, not touch parameters.
        check("mac-params",
              MacSimStatsFreshness578.minControlHeight == 28
              && MacSimStatsFreshness578.toggleKeyEquivalent
                  == "command-option-s"
              && MacSimStatsFreshness578.copyKeyEquivalent == "command-c")
        return failures
    }
}

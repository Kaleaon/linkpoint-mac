// Golden checks for mirror cycle 600 (Android
// eddd26e6 Publish #582 verify fixes). Pure data +
// self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacPublishGate600TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias G = MacPublishGate600

        // Beacon checked semantics follow active state.
        let on = G.beaconToggle(isActive: true)
        check(on.isChecked && on.menuStateOn
              && on.accessibilityValue == "On",
              "beacon-on")
        let off = G.beaconToggle(isActive: false)
        check(!off.isChecked && !off.menuStateOn
              && off.accessibilityValue == "Off",
              "beacon-off")

        // Chip flow: wrap, never scroll, order kept.
        check(G.chipHorizontalSpacing == 6
              && G.chipVerticalSpacing == 4
              && G.headerStackSpacing == 4, "spacing")
        check(G.headerStacksAboveChips
              && !G.chipsScrollHorizontally, "no-scroll")
        check(G.chipRows(chipWidths: [50, 50, 50],
                         contentWidth: 200)
              == [[0, 1, 2]], "flow-one-row")
        check(G.chipRows(chipWidths: [80, 80, 80],
                         contentWidth: 170)
              == [[0, 1], [2]], "flow-wrap")
        check(G.chipRows(chipWidths: [300, 40],
                         contentWidth: 170)
              == [[0], [1]], "flow-oversize-own-row")
        check(G.chipRows(chipWidths: [],
                         contentWidth: 170) == [],
              "flow-empty")
        check(G.chipRows(chipWidths: [.nan, -5, 40],
                         contentWidth: 100)
              == [[0, 1, 2]], "flow-clamps")
        check(G.chipRows(chipWidths: [10, 10],
                         contentWidth: 0)
              == [[0], [1]], "flow-zero-width")

        // Over-limit message: single surface, exact
        // Android wording, nil when it fits.
        check(G.overLimitMessage(byteCount: 254,
                                 maxBytes: 254) == nil,
              "limit-at-cap")
        check(G.overLimitMessage(byteCount: 255,
                                 maxBytes: 254)
              == "Reply exceeds the 254-byte UTF-8 "
              + "limit.", "limit-over")
        check(G.isError(byteCount: 300, maxBytes: 254)
              && !G.isError(byteCount: 0, maxBytes: 254),
              "limit-is-error")
        check(G.overLimitMessage(byteCount: -1,
                                 maxBytes: 254) == nil,
              "limit-negative-clamps")
        check(G.errorAnnouncementSurfaces == 1,
              "limit-one-surface")
        check(!G.overLimitMessageKey.isEmpty,
              "limit-localization-key")

        // Unused keys: badge key reported when present
        // and unreferenced, silent once removed.
        check(G.unusedKeys(
                catalogKeys: ["a", G.removedBadgeKey],
                referencedKeys: ["a"])
              == [G.removedBadgeKey], "unused-badge")
        check(G.unusedKeys(catalogKeys: ["a", "a"],
                           referencedKeys: ["a", "b"])
              == [], "unused-clean")
        check(G.unusedKeys(catalogKeys: ["z", "m"],
                           referencedKeys: [])
              == ["m", "z"], "unused-sorted")

        // Deterministic waits only.
        check(G.waitIsDeterministic(.expectation)
              && G.waitIsDeterministic(.injectedClock)
              && !G.waitIsDeterministic(.wallClockPolling),
              "deterministic-waits")
        check(!G.menuLabel.isEmpty, "menu-label")
        return failed
    }
}

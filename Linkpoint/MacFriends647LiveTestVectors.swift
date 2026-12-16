import Foundation

// Mirror cycle 647 test vectors: Friends core ingest
// (exactly-once, sort, blank-drop), tab filtering, reset
// on account switch, and the c638 header/segmented policy
// as this surface consumes it. No window, no session.

enum MacFriends647LiveTestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func row(_ id: String, _ name: String,
                 _ online: Bool) -> MacFriends647Row {
            MacFriends647Row(id: id, displayName: name,
                             isOnline: online)
        }

        let core = MacFriends647Core()
        check("unattached", !core.isAttached && core.rows.isEmpty)
        check("blank-header-fallback",
              core.header.displayName == "Friends")

        let feed = [row("2", "beta", false),
                    row("1", "Alpha", true),
                    row("3", "  ", true),
                    row("4", "alpha", false)]
        check("ingest-once",
              core.ingest(selfName: "Me Myself", rows: feed)
              && !core.ingest(selfName: "Me Myself", rows: feed))
        check("attached", core.isAttached)
        check("blank-row-dropped", core.rows.count == 3)
        check("online-first-then-name",
              core.rows.map(\.id) == ["1", "4", "2"])
        check("online-count", core.onlineCount == 1)
        check("online-tab",
              core.visibleRows(tab: .online).map(\.id) == ["1"])
        check("all-tab", core.visibleRows(tab: .all).count == 3)
        check("header-name", core.header.displayName == "Me Myself"
              && core.header.stacked
              && core.header.actionsFlowUnderneath)

        // A changed feed re-ingests; identical does not.
        check("changed-feed",
              core.ingest(selfName: "Me Myself",
                          rows: [row("1", "Alpha", false)])
              && core.onlineCount == 0)

        core.reset()
        check("reset-clears", !core.isAttached
              && core.rows.isEmpty && core.selfName == nil)

        // Policy as consumed: narrow panel scrolls with
        // whole labels, 360 exactly does not force scroll,
        // degenerate width scrolls (safe side).
        let narrow = MacFriendsHeaderPolicy638.segmentedLayout(
            requestedScrollable: false, isPivot: false,
            adaptiveScroll: false, panelWidth: 300)
        check("narrow-scrolls", narrow.scrollable
              && narrow.labelsStayWhole
              && narrow.keepSelectedVisible)
        let exact = MacFriendsHeaderPolicy638.segmentedLayout(
            requestedScrollable: false, isPivot: false,
            adaptiveScroll: false, panelWidth: 360)
        check("exact-360-equal-share", !exact.scrollable
              && exact.equalShareWidths)
        let degenerate = MacFriendsHeaderPolicy638
            .segmentedLayout(
                requestedScrollable: false, isPivot: false,
                adaptiveScroll: false, panelWidth: 0)
        check("degenerate-scrolls", degenerate.scrollable)

        return failures
    }
}

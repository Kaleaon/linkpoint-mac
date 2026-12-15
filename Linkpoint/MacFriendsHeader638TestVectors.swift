import Foundation

// Mirror cycle 638 test vectors: Android #853 Friends
// header stack + segmented panel-width scroll, macOS
// policy form. No network, no session.

enum MacFriendsHeader638TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        let h = MacFriendsHeaderPolicy638.headerLayout(
            selfName: "Kaleaon Resident")
        check("header-stacked", h.stacked
            && h.actionsFlowUnderneath)
        check("header-name", h.displayName
            == "Kaleaon Resident" && h.fullName == h.displayName)
        check("header-one-line-ellipsis",
            h.nameMaxLines == 1
                && h.nameTruncatesWithEllipsis)
        for blank in [nil, "", "   "] as [String?] {
            check("header-fallback",
                MacFriendsHeaderPolicy638.headerLayout(
                    selfName: blank).displayName == "Friends")
        }
        func seg(_ w: Double, req: Bool = false,
                 pivot: Bool = false,
                 adaptive: Bool = false)
            -> MacFriendsHeaderPolicy638.SegmentedLayout {
            MacFriendsHeaderPolicy638.segmentedLayout(
                requestedScrollable: req, isPivot: pivot,
                adaptiveScroll: adaptive, panelWidth: w)
        }
        check("narrow-scrolls", seg(300).scrollable
            && seg(300).labelsStayWhole
            && !seg(300).equalShareWidths
            && seg(300).keepSelectedVisible)
        check("just-under-threshold", seg(359.9).scrollable)
        check("threshold-exact-no-force",
            !seg(360).scrollable && seg(360).equalShareWidths)
        check("wide-equal-share", !seg(720).scrollable)
        check("requested-scrolls-wide", seg(720, req: true).scrollable)
        check("pivot-scrolls-wide", seg(720, pivot: true).scrollable)
        check("adaptive-scrolls-wide",
            seg(720, adaptive: true).scrollable)
        check("degenerate-width-scrolls",
            seg(0).scrollable && seg(-10).scrollable
                && seg(.nan).scrollable
                && seg(.infinity).scrollable)
        check("constants",
            MacFriendsHeaderPolicy638.narrowPanelThreshold == 360
                && MacFriendsHeaderPolicy638.minScrollableItemWidth == 64
                && MacFriendsHeaderPolicy638.minItemHeight == 28
                && MacFriendsHeaderPolicy638.headerStackSpacing == 8)
        return failures
    }
}

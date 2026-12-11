import Foundation

// Mirror cycle 444 vectors: PR68 SafeListItemLayoutTest cases
// not covered by cycle 428 (crash shape, extreme-width sweep,
// unbounded intrinsic size, normal placements) plus the
// per-surface narrow-row specs. Budgets come from the credited
// MacSafeListRowPolicy428 — not re-pinned here beyond use.

enum MacSafeListNarrowRows444TestVectors {
    static func run() -> [String] {
        typealias P = MacSafeListRowPolicy428
        typealias N = MacSafeListNarrowRow444
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // PR68 crash shape: 360 wide, leading 12, trailing 449
        // (368 at font scale) — content clamps to 0, no crash.
        let crash = P.budgets(containerWidth: 360, leadingWidth: 12, trailingWidth: 449)
        check("crash360", crash.availableWidth == 328
              && crash.trailingMaxWidth == 304
              && crash.contentMaxWidth == 0)
        check("crashHeight", P.layoutHeight(tallestChild: 48) >= 56)

        // PR68 extreme narrow sweep: every budget >= 0 and
        // trailing/content never exceed available.
        for w in [0, 8, 16, 32, 48, 120, 200, 240, 320, 411] as [CGFloat] {
            let b = P.budgets(containerWidth: w, leadingWidth: 24, trailingWidth: 200)
            check("sweep\(Int(w))", b.availableWidth >= 0
                  && b.trailingMaxWidth >= 0
                  && b.contentMaxWidth >= 0
                  && b.contentMaxWidth <= b.availableWidth)
        }

        // PR68 unbounded: intrinsic 300 wide, 68 high.
        check("unboundedWidth", N.intrinsicWidth(
            leading: 24, content: 140, trailing: 80) == 300)
        check("unboundedHeight", P.layoutHeight(tallestChild: 48) == 68)
        // PR68 tight height 40 clamps layout height to 40.
        check("tightHeight", P.layoutHeight(
            tallestChild: 48, minConstraint: 40, maxConstraint: 40) == 40)

        // PR68 normal phone width: content budget 240,
        // leading x 16, content x 52, trailing x 304.
        let normal = P.budgets(containerWidth: 400, leadingWidth: 24, trailingWidth: 80)
        check("normalBudget", normal.contentMaxWidth == 240)
        check("contentX", N.contentX(leadingWidth: 24) == 52)
        check("trailingX", P.trailingX(layoutWidth: 400, trailingWidth: 80) == 304)

        // Per-surface PR68 specs.
        check("friendBottom", N.spec(.friend).placement == .bottomScrollRow
              && N.spec(.friend).bottomInsets?.leading == 32)
        check("radarSpec", N.spec(.radar).supportingLineLimit == 2
              && N.spec(.radar).placement == .bottomScrollRow)
        check("objectBottom", N.spec(.object).bottomInsets?.bottom == 8)
        check("contactInline", N.spec(.contact).supportingLineLimit == 2
              && N.spec(.contact).placement == .inline)
        check("blockedInline", N.spec(.blocked).placement == .inline
              && N.spec(.blocked).headlineLineLimit == 1)
        check("chatInline", N.spec(.chatMessage).placement == .inline)

        // Conditional group trailing + general action rule.
        check("groupAbsent", N.groupTrailingPlacement(
            noticeCount: 0, isActive: false) == .absent)
        check("groupNotice", N.groupTrailingPlacement(
            noticeCount: 2, isActive: false) == .inline)
        check("groupLive", N.groupTrailingPlacement(
            noticeCount: 0, isActive: true) == .inline)
        check("placementRule", N.placement(actionCount: 0) == .absent
              && N.placement(actionCount: 1) == .inline
              && N.placement(actionCount: 3) == .bottomScrollRow)
        return failures
    }
}

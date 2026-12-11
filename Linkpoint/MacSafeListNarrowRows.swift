import Foundation

// MARK: - Mirror cycle 444: PR68 narrow-row first migrations (residual)
//
// Android PR68 dfa9fe26 (#46) introduced SafeListItem and first
// migrated Chat (Messages, GroupsChat), People (Friends, Radar),
// More (Contacts, Blocked) and Info (Objects) rows; its layout
// test pinned the crash shape. Cycle 428 already landed the
// SafeListItem slot budgets, MacSafeListRow and the raw-row ban
// on macOS (MacInventoryView.swift, MacSafeListRowPolicy428) —
// credited here, NOT re-mirrored. This file mirrors only the
// residual: the per-surface narrow-row decisions PR68 made and
// the original layout-test cases 428 did not cover.
//
// macOS translation: a resizable window dragged narrow (or large
// accessibility text) is the analogue of the narrow phone.
// Headline/supporting text truncates tail at the PR68 line
// limits; a single trailing control or conditional badges stay
// inline at intrinsic width; multi-action rows (Friends, Radar,
// Objects) move actions to a full-width bottom row that scrolls
// horizontally instead of widening the trailing slot — mouse
// users get a scrollable action strip, keyboard focus order
// follows it below the row text.

public enum MacSafeListNarrowRow444 {
    public enum Kind: String, CaseIterable {
        case chatMessage, groupChat, friend, radar, contact, blocked, object
    }

    public enum TrailingPlacement: Equatable {
        /// One control (or conditional badges) inline, intrinsic width.
        case inline
        /// No trailing slot at all (absent, not even spacing) —
        /// PR68 GroupsChat: trailing exists only when a notice
        /// or Live badge does.
        case absent
        /// Multi-action strip below the text, full width,
        /// horizontally scrollable (PR68 bottomContent).
        case bottomScrollRow
    }

    public struct Spec: Equatable {
        public let headlineLineLimit: Int
        public let supportingLineLimit: Int
        public let placement: TrailingPlacement
        /// Bottom-row insets from PR68 (leading, trailing, bottom).
        public let bottomInsets: (leading: CGFloat, trailing: CGFloat, bottom: CGFloat)?

        public static func == (a: Spec, b: Spec) -> Bool {
            a.headlineLineLimit == b.headlineLineLimit
                && a.supportingLineLimit == b.supportingLineLimit
                && a.placement == b.placement
                && a.bottomInsets?.leading == b.bottomInsets?.leading
                && a.bottomInsets?.trailing == b.bottomInsets?.trailing
                && a.bottomInsets?.bottom == b.bottomInsets?.bottom
        }
    }

    /// Exact PR68 per-surface decisions.
    public static func spec(_ kind: Kind) -> Spec {
        switch kind {
        case .chatMessage: // Messages: 1/1 ellipsis, single trailing button
            return Spec(headlineLineLimit: 1, supportingLineLimit: 1,
                        placement: .inline, bottomInsets: nil)
        case .groupChat: // GroupsChat: 1/1, badges only when present
            return Spec(headlineLineLimit: 1, supportingLineLimit: 1,
                        placement: .inline, bottomInsets: nil)
        case .friend: // Friends: 1/1, actions to bottom (32/12/0)
            return Spec(headlineLineLimit: 1, supportingLineLimit: 1,
                        placement: .bottomScrollRow,
                        bottomInsets: (32, 12, 0))
        case .radar: // Radar: 1/2, actions to bottom (8/8/2)
            return Spec(headlineLineLimit: 1, supportingLineLimit: 2,
                        placement: .bottomScrollRow,
                        bottomInsets: (8, 8, 2))
        case .contact: // Contacts: 1/2, trailing row kept inline
            return Spec(headlineLineLimit: 1, supportingLineLimit: 2,
                        placement: .inline, bottomInsets: nil)
        case .blocked: // Blocked: 1/1, single Unblock trailing
            return Spec(headlineLineLimit: 1, supportingLineLimit: 1,
                        placement: .inline, bottomInsets: nil)
        case .object: // Objects: actions to bottom (16/16/8), spacing 8
            return Spec(headlineLineLimit: 1, supportingLineLimit: 1,
                        placement: .bottomScrollRow,
                        bottomInsets: (16, 16, 8))
        }
    }

    /// PR68 GroupsChat conditional trailing: the slot exists
    /// only when noticeCount > 0 or the session is Live.
    public static func groupTrailingPlacement(
        noticeCount: Int, isActive: Bool
    ) -> TrailingPlacement {
        (noticeCount > 0 || isActive) ? .inline : .absent
    }

    /// General rule PR68 applied: more than one action never
    /// widens the trailing slot; it goes to the bottom row.
    public static func placement(actionCount: Int) -> TrailingPlacement {
        switch actionCount {
        case ..<1: return .absent
        case 1: return .inline
        default: return .bottomScrollRow
        }
    }

    // Original PR68 layout-test geometry not covered by 428,
    // expressed over the credited 428 budgets (not re-derived).

    /// Unbounded container: intrinsic width = padding + slots +
    /// spacing (PR68: 24/140/80 -> 300), height via 428 rule.
    public static func intrinsicWidth(
        leading: CGFloat, content: CGFloat, trailing: CGFloat
    ) -> CGFloat {
        let p = MacSafeListRowPolicy428.self
        return p.horizontalPadding * 2
            + max(0, leading) + p.itemSpacing
            + max(0, content)
            + max(0, trailing) + p.itemSpacing
    }

    /// Content x: padding + leading + spacing (PR68: 52).
    public static func contentX(leadingWidth: CGFloat) -> CGFloat {
        MacSafeListRowPolicy428.horizontalPadding
            + max(0, leadingWidth)
            + MacSafeListRowPolicy428.itemSpacing
    }
}

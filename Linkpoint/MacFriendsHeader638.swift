import Foundation

// Mirror cycle 638 (macOS) — Android #853 Friends panel
// layout fix (c2e53bad, test-trim 22137145 on 8003e9d5,
// read exactly via PAT compare API).
//
// Android semantics: (1) the Friends own-name header was
// a side-by-side row whose weighted name Text starved to
// ~1 character beside the Conference / My Profile actions
// on narrow panels, wrapping one letter per line. It is
// now unconditionally stacked: name full panel width on
// its own line, single line, end ellipsis, blank falls
// back to "Friends", actions flow underneath (8pt gaps,
// 12/8 padding). (2) ThemedSegmentedSubViewBar scrolls
// by PANEL width, not window width: useScroll =
// requested || pivot || adaptive || panelWidth < 360.
// Scrolling keeps whole tab labels (min item width 64,
// selected/focused tab brought into view); non-scrolling
// segments share width equally. 360 exactly does not
// force scroll (strict <).
//
// Credited prior macOS work, not duplicated:
// MacLookPrimitives544.segmentedChrome (per-look pads,
// spacing, pivot forced-scroll, 28pt min height, 64pt
// min scrollable width) — it takes no width input, which
// is exactly the gap #853 closes. Code search on
// linkpoint-mac main 2da58dc5: no FriendsScreen /
// people_friends live view exists yet, so this lands as
// the binding layout policy for that surface, in the
// established policy+vectors form. Base untouched
// (shell layout only).
//
// macOS translation, never an Android/iOS copy: panel
// width is the resizable sidebar/inspector width inside
// a multi-window desktop UI, not the window width — a
// wide window with a narrow Friends sidebar is the exact
// starvation case. Mouse + keyboard: horizontal tab
// scroll via trackpad / shift-wheel / arrow keys with
// the selected tab kept visible on resize; 28pt desktop
// min height (544), not Android's 48dp touch target.
// Truncated name keeps the full string as tooltip /
// accessibility label. Sandbox unchanged.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacFriendsHeaderPolicy638 {
    static let narrowPanelThreshold: Double = 360
    static let headerHorizontalPad: Double = 12
    static let headerVerticalPad: Double = 8
    static let headerStackSpacing: Double = 8
    static let actionFlowSpacing: Double = 8
    static let minScrollableItemWidth: Double = 64
    static let minItemHeight: Double = 28
    static let nameAccessibilityIdentifier =
        "friends_self_name_header"

    struct HeaderLayout: Equatable {
        /// Always true: stacked at every panel width,
        /// never side-by-side with the actions.
        let stacked: Bool
        let displayName: String
        /// Full name for tooltip/accessibility even when
        /// the visible line ellipsizes.
        let fullName: String
        let nameMaxLines: Int
        let nameTruncatesWithEllipsis: Bool
        let actionsFlowUnderneath: Bool
    }

    static func headerLayout(
        selfName: String?
    ) -> HeaderLayout {
        let trimmed = selfName?.trimmingCharacters(
            in: .whitespacesAndNewlines) ?? ""
        let name = trimmed.isEmpty ? "Friends" : trimmed
        return HeaderLayout(
            stacked: true,
            displayName: name,
            fullName: name,
            nameMaxLines: 1,
            nameTruncatesWithEllipsis: true,
            actionsFlowUnderneath: true)
    }

    struct SegmentedLayout: Equatable {
        let scrollable: Bool
        /// Scrolling: whole labels, never ellipsized.
        /// Equal-share: labels may ellipsize.
        let labelsStayWhole: Bool
        let equalShareWidths: Bool
        let keepSelectedVisible: Bool
    }

    static func segmentedLayout(
        requestedScrollable: Bool,
        isPivot: Bool,
        adaptiveScroll: Bool,
        panelWidth: Double
    ) -> SegmentedLayout {
        // Non-finite / non-positive width is a layout
        // transient; scrolling is the safe side (labels
        // stay whole) rather than equal-share starvation.
        let narrow = !panelWidth.isFinite
            || panelWidth <= 0
            || panelWidth < narrowPanelThreshold
        let scroll = requestedScrollable || isPivot
            || adaptiveScroll || narrow
        return SegmentedLayout(
            scrollable: scroll,
            labelsStayWhole: scroll,
            equalShareWidths: !scroll,
            keepSelectedVisible: scroll)
    }
}

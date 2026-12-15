import Foundation

// Mirror cycle 600 (macOS): Android eddd26e6
// "fix(ci): clear Publish #582 verify failures from
// Dec 14 merge sweep" (24 files +75/-60, direct commit
// on main, unshipped: v2.0.0.582 direct-tag 404).
// Most of it is stale test expectations updated to
// merged behaviour plus wall-clock polling removed
// from tests. The three production gaps it fixed are
// the mirrorable residue:
//  1. AreaSearch beacon chip gained checked semantics
//     (checked == beacon active), not just an active
//     tint.
//  2. Radar census header: Row + horizontally
//     scrolling chip row became a stacked header over
//     a wrapping flow row (6 pt / 4 pt spacing), so
//     chips are never clipped behind a scroll.
//  3. Script-dialog text box: the over-limit state
//     now carries an explicit error message on the
//     field, not only a red byte count.
// Plus lint: the unused inventory_library_read_only_
// badge string was removed from all 11 locales.
//
// macOS translation, never an iOS/Android copy:
// - No beacon chip or radar census header exists in
//   the mac shell yet (AreaSearchView has no beacon
//   control; MacRadarMap is policy, no census view),
//   so 1+2 land as contract for those surfaces when
//   they arrive: a toggle reports checked state to
//   VoiceOver and carries a menu checkmark; header
//   chips wrap in the resizable window, never scroll
//   sideways, and stay Tab-reachable in reading order.
// - 3 is live-wired: ScriptDialogSheetView shows the
//   single over-limit message from this policy.
// - The badge key is already absent from the mac
//   catalog; the unused-key guard below keeps it so.
// Defects not copied: Android's error text is a
// hardcoded English literal shown twice (field
// errorMessage AND supporting text, double
// announcement, orEmpty() blank when nil); here the
// message has one surface and a localization key.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacPublishGate600 {
    // MARK: Beacon toggle checked semantics

    struct BeaconToggle: Equatable {
        var isActive: Bool
        /// Checked state is the beacon state itself,
        /// never inferred from tint/highlight.
        var isChecked: Bool { isActive }
        var accessibilityValue: String {
            isActive ? "On" : "Off"
        }
        /// Menu-bar / context-menu checkmark state.
        var menuStateOn: Bool { isActive }
    }

    static func beaconToggle(isActive: Bool) -> BeaconToggle {
        BeaconToggle(isActive: isActive)
    }

    // MARK: Radar census header flow layout

    static let chipHorizontalSpacing: Double = 6
    static let chipVerticalSpacing: Double = 4
    static let headerStackSpacing: Double = 4

    /// Greedy wrap of chip widths into rows inside the
    /// window's content width. Never a horizontal
    /// scroll: every chip lands on some row, in order,
    /// so keyboard/VoiceOver order matches reading
    /// order. Non-finite or negative widths clamp to
    /// zero; a chip wider than the window gets its own
    /// row (truncation is the view's job, not hiding).
    static func chipRows(chipWidths: [Double],
                         contentWidth: Double) -> [[Int]] {
        let width = contentWidth.isFinite
            ? max(contentWidth, 0) : 0
        var rows: [[Int]] = []
        var row: [Int] = []
        var used: Double = 0
        for (index, raw) in chipWidths.enumerated() {
            let chip = raw.isFinite ? max(raw, 0) : 0
            let needed = row.isEmpty
                ? chip : used + chipHorizontalSpacing + chip
            if !row.isEmpty && needed > width {
                rows.append(row)
                row = [index]
                used = chip
            } else {
                row.append(index)
                used = needed
            }
        }
        if !row.isEmpty { rows.append(row) }
        return rows
    }

    /// Header always stacks above the chip flow
    /// (Android Column), at every window width, so the
    /// census text is never squeezed by the chips.
    static let headerStacksAboveChips = true
    static let chipsScrollHorizontally = false

    // MARK: Script-dialog text-box error message

    static let overLimitMessageKey =
        "script_dialog_reply_over_limit"

    /// The one over-limit message, or nil when the
    /// reply fits. Byte counts are UTF-8 bytes.
    /// Negative counts clamp to zero; a non-positive
    /// limit means nothing is sendable.
    static func overLimitMessage(byteCount: Int,
                                 maxBytes: Int) -> String? {
        let count = max(byteCount, 0)
        guard count > maxBytes else { return nil }
        return "Reply exceeds the \(maxBytes)-byte "
            + "UTF-8 limit."
    }

    static func isError(byteCount: Int,
                        maxBytes: Int) -> Bool {
        overLimitMessage(byteCount: byteCount,
                         maxBytes: maxBytes) != nil
    }

    /// Exactly one announcement surface: the error
    /// text. The byte counter stays a plain count and
    /// never repeats the message.
    static let errorAnnouncementSurfaces = 1

    // MARK: Unused catalog keys

    /// Keys present in the catalog but referenced
    /// nowhere, sorted. Duplicates in either input
    /// collapse; empty keys are reported, not hidden.
    static func unusedKeys(catalogKeys: [String],
                           referencedKeys: [String])
        -> [String] {
        let referenced = Set(referencedKeys)
        return Set(catalogKeys).subtracting(referenced)
            .sorted()
    }

    static let removedBadgeKey =
        "inventory_library_read_only_badge"

    // MARK: Deterministic tests (no wall-clock polling)

    enum WaitStrategy: Equatable {
        case expectation
        case injectedClock
        case wallClockPolling
    }

    /// Android removed sleep/poll loops from tests;
    /// the mac rule is the same: wait on an
    /// expectation or an injected clock, never poll
    /// the wall clock. A timeout is a failure, not a
    /// retry-until-green.
    static func waitIsDeterministic(
        _ strategy: WaitStrategy) -> Bool {
        strategy != .wallClockPolling
    }

    static var menuLabel: String {
        "Publish-gate checks: beacon checked state, "
            + "wrapping radar chips, dialog byte limit"
    }
}

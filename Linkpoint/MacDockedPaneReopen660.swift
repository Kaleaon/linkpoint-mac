import Foundation

// Mirror cycle 660 (macOS) — collapsed docked-pane
// reopen chip, the mac consumer absent after Apple
// s1371 (780fb054..9634949a) and Linux c659
// DockedPaneReopenPolicy D-C659-1..4. macOS already
// carries the split-cockpit EXPAND chip (c548
// MacSplitCockpitReopen548, split_cockpit_expand:
// cockpit OFF, wide, not zen) — a different control.
// The collapsed-pane reopen (cockpit docked, one pane
// collapsed) had no typed contract here, so a pane
// collapsed while docked had no way back except
// hunting the menus, and nothing stopped a shell
// defaulting the missing pane to Chat (the s1371
// defect: `reopenPane ?? .chat`).
//
// macOS parameters, translation not copy: per-window
// state (each resizable window collapses its own
// pane), pointer chip in the window toolbar mirrored
// by a Window-menu item with the same label, keyboard
// focusable in tab order, VoiceOver label from the
// catalogue format, activation reopens the exact
// pane and moves keyboard focus into it. No touch
// target sizing copied: 48pt min width / 28pt height
// pointer chip, matching c548. Sandbox/entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode here).

enum MacDockedPaneReopen660 {
    static let identifier = "world_cockpit_reopen_button"
    static let accessibilityFormatKey =
        "cockpit.reopen.accessibility_format"
    static let minWidthPt: Double = 48
    static let minHeightPt: Double = 28

    /// Catalogue source text; unknown keys render
    /// empty, never a fallback string (D-C659-1).
    static func sourceText(_ key: String) -> String {
        key == accessibilityFormatKey
            ? "Reopen %@ pane" : ""
    }

    /// "Reopen <label> pane" via the catalogue format;
    /// empty if the format is missing/malformed.
    static func accessibilityLabel(
        _ pane: MacSplitCockpitPane548
    ) -> String {
        let format = sourceText(accessibilityFormatKey)
        guard format.contains("%@") else { return "" }
        return format.replacingOccurrences(
            of: "%@", with: pane.label)
    }

    /// M660-1 gating verdict, Apple && order: zen
    /// first, then not-docked, then no collapsed
    /// pane, then no handler. Each hidden reason is
    /// typed; a missing collapsed pane is NEVER
    /// defaulted to Chat.
    enum Verdict660: Equatable {
        case shown
        case hiddenZen
        case hiddenNotDocked
        case hiddenNoCollapsedPane
        case hiddenNoHandler
    }

    struct Facts660: Equatable {
        var isZen = false
        var cockpitDocked = false
        var collapsedPane: MacSplitCockpitPane548?
        var hasHandler = false
    }

    static func verdict(_ facts: Facts660) -> Verdict660 {
        if facts.isZen { return .hiddenZen }
        if !facts.cockpitDocked { return .hiddenNotDocked }
        if facts.collapsedPane == nil {
            return .hiddenNoCollapsedPane
        }
        if !facts.hasHandler { return .hiddenNoHandler }
        return .shown
    }

    static func isShown(_ facts: Facts660) -> Bool {
        verdict(facts) == .shown
    }

    /// The c548 expand chip and this reopen are
    /// distinct controls: expand needs the cockpit
    /// OFF, reopen needs it docked with a collapsed
    /// pane. Both shown at once is a shell defect.
    static func mutuallyExclusiveWithExpand(
        isWorldDestination: Bool,
        availableWidthPt: Double,
        splitCockpitEnabled: Bool,
        facts: Facts660
    ) -> Bool {
        let expand = MacSplitCockpitReopen548.isVisible(
            isWorldDestination: isWorldDestination,
            isZen: facts.isZen,
            availableWidthPt: availableWidthPt,
            splitCockpitEnabled: splitCockpitEnabled)
        return !(expand && isShown(facts))
    }

    /// M660-2 retained per-window state + activation.
    /// Collapsing retains the pane across zen / dock /
    /// handler loss (chip hides, pane not forgotten);
    /// only a Shown activation consumes it, exactly
    /// once, returning the pane itself. Re-collapsing
    /// replaces. A second window's state is its own.
    struct State660: Equatable {
        var facts = Facts660()

        var current: Verdict660 { verdict(facts) }

        mutating func collapse(
            _ pane: MacSplitCockpitPane548
        ) {
            facts.collapsedPane = pane
        }
        mutating func setZen(_ zen: Bool) {
            facts.isZen = zen
        }
        mutating func setDocked(_ docked: Bool) {
            facts.cockpitDocked = docked
        }
        mutating func setHandler(_ present: Bool) {
            facts.hasHandler = present
        }

        /// Exactly-once: hidden activation returns nil
        /// and consumes nothing.
        mutating func activate()
            -> MacSplitCockpitPane548?
        {
            guard isShown(facts),
                  let pane = facts.collapsedPane
            else { return nil }
            facts.collapsedPane = nil
            return pane
        }
    }

    /// M660-3 presentation. Label is the pane's own
    /// label (never a generic "Reopen"); label and
    /// VoiceOver text are empty unless Shown, so a
    /// hidden chip/menu item carries no stale pane
    /// name. Window-menu item mirrors the chip label
    /// and enabled state exactly.
    struct Presentation660: Equatable {
        var visible = false
        var label = ""
        var accessibilityLabel = ""
        var identifier = ""
        var minWidthPt: Double = 0
        var minHeightPt: Double = 0
        var menuItemEnabled = false
        var movesFocusIntoPane = false
    }

    static func present(
        _ facts: Facts660
    ) -> Presentation660 {
        guard isShown(facts),
              let pane = facts.collapsedPane
        else { return Presentation660() }
        return Presentation660(
            visible: true,
            label: pane.label,
            accessibilityLabel: accessibilityLabel(pane),
            identifier: identifier,
            minWidthPt: minWidthPt,
            minHeightPt: minHeightPt,
            menuItemEnabled: true,
            movesFocusIntoPane: true)
    }

    /// M660-4 notify plan: per changed field only, so
    /// SwiftUI/VoiceOver are not churned on facts
    /// changes that alter nothing presented.
    struct NotifyPlan660: Equatable {
        var visibility = false
        var label = false
        var accessibility = false
    }

    static func notifyPlan(
        from old: Presentation660,
        to new: Presentation660
    ) -> NotifyPlan660 {
        NotifyPlan660(
            visibility: old.visible != new.visible,
            label: old.label != new.label,
            accessibility:
                old.accessibilityLabel
                    != new.accessibilityLabel)
    }
}

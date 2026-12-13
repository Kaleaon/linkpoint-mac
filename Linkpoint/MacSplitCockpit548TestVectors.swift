import Foundation

// Mirror cycle 548 (macOS) test vectors for
// MacSplitCockpit548 — pure values, no session.
// UNVERIFIED-ON-APPLE until Xcode/Appetize runs.

enum MacSplitCockpit548TestVectors {
    static func runAll() -> [String] {
        routing() + badges() + reopen()
            + voice() + chrome()
    }

    static func routing() -> [String] {
        var f: [String] = []
        if MacSplitCockpitRouting548.route(.search)
            != .gridSearch {
            f.append("SEARCH must route to grid search")
        }
        if MacSplitCockpitRouting548.route(.objects)
            != .areaSearch {
            f.append("OBJECTS must keep area search")
        }
        if MacSplitCockpitPane548.allCases.count != 10 {
            f.append("pane count must stay 10")
        }
        let docked = MacSplitCockpitRouting548
            .areaSearchChipAction(
                isSplitCockpitDocked: true,
                hasDockedOpener: true)
        if docked != .openDocked(.objects) {
            f.append("docked area chip must open OBJECTS")
        }
        let undocked = MacSplitCockpitRouting548
            .areaSearchChipAction(
                isSplitCockpitDocked: false,
                hasDockedOpener: true)
        if undocked != .openMoreDestination("AREA_SEARCH") {
            f.append("undocked chip must use More")
        }
        let noOpener = MacSplitCockpitRouting548
            .areaSearchChipAction(
                isSplitCockpitDocked: true,
                hasDockedOpener: false)
        if noOpener != .openMoreDestination("AREA_SEARCH") {
            f.append("no opener must fall back to More")
        }
        return f
    }

    static func badges() -> [String] {
        var f: [String] = []
        typealias B = MacSplitCockpitBadge548
        if B.badgeCount(pane: .chat, chatUnread: 3,
                        peopleUnread: 1) != 3 {
            f.append("chat badge must map CHAT")
        }
        if B.badgeCount(pane: .people, chatUnread: 3,
                        peopleUnread: 1) != 1 {
            f.append("people badge must map PEOPLE")
        }
        if B.badgeCount(pane: .search, chatUnread: 3,
                        peopleUnread: 1) != 0
            || B.badgeCount(pane: .objects, chatUnread: 3,
                            peopleUnread: 1) != 0 {
            f.append("other panes must badge 0")
        }
        if B.badgeCount(pane: .chat, chatUnread: -2,
                        peopleUnread: 0) != 0 {
            f.append("negative unread must clamp")
        }
        if B.badgeText(count: 0) != nil
            || B.badgeText(count: 99) != "99"
            || B.badgeText(count: 100) != "99+" {
            f.append("badge text 0/99/100 mismatch")
        }
        if B.stateDescription(count: 0) != nil
            || B.stateDescription(count: 1)
                != "1 unread message"
            || B.stateDescription(count: 4)
                != "4 unread messages" {
            f.append("state description plural mismatch")
        }
        let plan = B.chipPlan(
            pane: .chat, chatUnread: 120,
            peopleUnread: 0, isSelected: true)
        if !plan.showsBadgePill
            || plan.badgeText != "99+"
            || plan.pillMinSizePt != 16
            || !plan.badgeAccessibilityHidden {
            f.append("selected chip badge plan mismatch")
        }
        let quiet = B.chipPlan(
            pane: .map, chatUnread: 5,
            peopleUnread: 5, isSelected: false)
        if quiet.showsBadgePill
            || quiet.stateDescription != nil {
            f.append("map chip must show no badge")
        }
        if MacSplitCockpitPane548.chat.badgeIdentifier
            != "split_pane_tab_badge_chat" {
            f.append("badge identifier mismatch")
        }
        return f
    }

    static func reopen() -> [String] {
        var f: [String] = []
        typealias R = MacSplitCockpitReopen548
        if R.label != "Cockpit" || !R.isThemedChip
            || R.identifier != "split_cockpit_expand"
            || R.accessibilityLabel
                != "Open split-screen cockpit" {
            f.append("reopen copy/identifier mismatch")
        }
        if !R.isVisible(isWorldDestination: true,
                        isZen: false,
                        availableWidthPt: 840,
                        splitCockpitEnabled: false) {
            f.append("reopen must show wide world")
        }
        if R.isVisible(isWorldDestination: true,
                       isZen: true,
                       availableWidthPt: 1200,
                       splitCockpitEnabled: false)
            || R.isVisible(isWorldDestination: true,
                           isZen: false,
                           availableWidthPt: 839,
                           splitCockpitEnabled: false)
            || R.isVisible(isWorldDestination: true,
                           isZen: false,
                           availableWidthPt: 1200,
                           splitCockpitEnabled: true)
            || R.isVisible(isWorldDestination: false,
                           isZen: false,
                           availableWidthPt: 1200,
                           splitCockpitEnabled: false) {
            f.append("reopen visibility gates mismatch")
        }
        return f
    }

    static func voice() -> [String] {
        var f: [String] = []
        typealias V = MacHeaderVoiceStatus548
        var facts = V.Facts548()
        if V.statusLabel(facts) != "Voice idle"
            || V.icon(facts) != .recordVoiceOver
            || V.tone(facts) != .neutral {
            f.append("idle voice mismatch")
        }
        facts.state = .connecting
        if V.statusLabel(facts) != "Joining voice"
            || V.icon(facts) != .graphicEq {
            f.append("connecting voice mismatch")
        }
        facts.state = .failed
        if V.statusLabel(facts) != "Voice error"
            || V.tone(facts) != .failed {
            f.append("failed voice mismatch")
        }
        facts = V.Facts548(state: .connected)
        if V.statusLabel(facts) != "Voice live"
            || V.icon(facts) != .mic
            || V.tone(facts) != .live {
            f.append("live voice mismatch")
        }
        facts.microphoneMuted = true
        facts.activeSpeakers = 2
        if V.statusLabel(facts) != "2 speaking"
            || V.icon(facts) != .micOff {
            f.append("speakers must outrank muted label")
        }
        facts.pttEnabled = true
        if V.statusLabel(facts) != "Push to talk" {
            f.append("ptt waiting must outrank speakers")
        }
        facts.listenOnly = true
        if V.statusLabel(facts) != "Listen only" {
            f.append("listen-only must outrank ptt")
        }
        facts.moderatorMuted = true
        if V.statusLabel(facts) != "Mod muted" {
            f.append("mod muted must outrank listen-only")
        }
        facts.activeCallLabel = "  Call with Erin  "
        if V.statusLabel(facts) != "Call with Erin"
            || V.icon(facts) != .micOff {
            f.append("call label wins text, mute wins icon")
        }
        facts = V.Facts548(
            state: .connected, activeCallLabel: "   ",
            activeSpeakers: -3)
        if V.statusLabel(facts) != "Voice live"
            || V.icon(facts) != .mic {
            f.append("blank label/negative speakers clamp")
        }
        if V.presentation(hasHost: false,
                          collapseSecondary: false)
            != .none
            || V.presentation(hasHost: false,
                              collapseSecondary: true)
                != .none
            || V.presentation(hasHost: true,
                              collapseSecondary: false)
                != .toolbarButton
            || V.presentation(hasHost: true,
                              collapseSecondary: true)
                != .overflowMenuItem {
            f.append("voice presentation gates mismatch")
        }
        if V.menuItemLabel(V.Facts548(state: .connected))
            != "Voice (Voice live)"
            || !V.canOpenControls(hasHost: true)
            || V.canOpenControls(hasHost: false)
            || V.controlsPresentation != "popover" {
            f.append("voice menu/controls mismatch")
        }
        return f
    }

    static func chrome() -> [String] {
        var f: [String] = []
        if !MacShellChrome548.pipBoyTelemetryVisible(
                isWide: true)
            || !MacShellChrome548.pipBoyTelemetryVisible(
                isWide: false) {
            f.append("PipBoy telemetry must survive wide")
        }
        let plan = MacShellChrome548.win95MenuBarPlan
        if !plan.menuTextFlexes
            || plan.menuTextMaxLines != 1
            || plan.menuTextTruncation != "tail"
            || !plan.headerActionsFixedSize {
            f.append("Win95 menu plan mismatch")
        }
        return f
    }
}

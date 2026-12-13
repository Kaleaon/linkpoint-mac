import Foundation

// Mirror cycle 548 (macOS) — Android PR #353
// "Fix split cockpit routing, badges, voice status,
// and shell chrome" (merge 685a4ab4, head bc7d1fff,
// base bfc2a50d, 9 files +280/-15), translated to
// macOS parameters: mouse + keyboard, resizable
// multi-window desktop UI, menu bar / toolbar,
// macOS sandbox/file conventions. Never a copy of
// Android (Compose chips, ModalBottomSheet, 48dp
// touch targets, IME) or iOS (touch, single window).
//
// Android delta: SEARCH pane routes to grid search
// while OBJECTS keeps area search; the world
// area-search chip opens OBJECTS when docked; CHAT
// and PEOPLE docked tabs carry unread badge pills
// (trailing chip slot, plural state description);
// the cockpit reopen control is a themed chip
// ("Cockpit", split_cockpit_expand); header actions
// gain a global voice status button + overflow menu
// item opening voice controls; PipBoy telemetry
// footer survives wide screens; Win95 menu-bar text
// flexes/ellipsizes beside header actions.
//
// Prior macOS credit, not duplicated: MacWorldCockpit
// (cycle 347 chrome/mounts), MacChatUnreadState485
// badgeText (1...99 / 99+, nil hides), MacPipBoy
// shell + telemetry cells (narrow-only today — wide
// retention below is the genuine gap), voice engine
// family. Genuine gap: no split-pane routing/badge/
// header-voice/reopen policy. Live wiring is
// G-548-mac-1. UNVERIFIED-ON-APPLE (no Xcode);
// verdict G-548-mac-2.

/// Docked split-cockpit panes (Android
/// SplitCockpitPane order preserved).
enum MacSplitCockpitPane548: String, CaseIterable {
    case chat, people, inventory, map, search
    case outfits, voice, objects, parcel, sound

    var label: String {
        switch self {
        case .chat: return "Chat"
        case .people: return "People"
        case .inventory: return "Inventory"
        case .map: return "Map"
        case .search: return "Search"
        case .outfits: return "Outfits"
        case .voice: return "Voice"
        case .objects: return "Objects"
        case .parcel: return "Parcel"
        case .sound: return "Sound"
        }
    }

    var tabIdentifier: String {
        "split_pane_tab_\(rawValue)"
    }
    var badgeIdentifier: String {
        "split_pane_tab_badge_\(rawValue)"
    }
}

/// What a pane mounts. SEARCH is grid search and
/// OBJECTS is area search — PR #353's core routing
/// fix; they must never collapse into one surface.
enum MacSplitCockpitRoute548: Equatable {
    case peopleHub, inventory, map, gridSearch
    case outfitsAppearance, voiceControls
    case areaSearch, parcelAdmin, sound, chat
}

enum MacSplitCockpitRouting548 {
    static func route(
        _ pane: MacSplitCockpitPane548
    ) -> MacSplitCockpitRoute548 {
        switch pane {
        case .chat: return .chat
        case .people: return .peopleHub
        case .inventory: return .inventory
        case .map: return .map
        case .search: return .gridSearch
        case .outfits: return .outfitsAppearance
        case .voice: return .voiceControls
        case .objects: return .areaSearch
        case .parcel: return .parcelAdmin
        case .sound: return .sound
        }
    }

    /// World area-search chip: docked opens OBJECTS
    /// (not SEARCH — the PR #353 fix); undocked goes
    /// to the More destination, as before.
    enum AreaSearchChipAction548: Equatable {
        case openDocked(MacSplitCockpitPane548)
        case openMoreDestination(String)
    }

    static func areaSearchChipAction(
        isSplitCockpitDocked: Bool,
        hasDockedOpener: Bool
    ) -> AreaSearchChipAction548 {
        if isSplitCockpitDocked && hasDockedOpener {
            return .openDocked(.objects)
        }
        return .openMoreDestination("AREA_SEARCH")
    }
}

/// Unread badges on docked tabs. Only CHAT and
/// PEOPLE map to tab badges; every other pane is 0
/// (Android badgeCount). Negative inputs clamp to
/// 0 — Android would pass them to the plural
/// formatter; that defect is not copied.
enum MacSplitCockpitBadge548 {
    static func badgeCount(
        pane: MacSplitCockpitPane548,
        chatUnread: Int,
        peopleUnread: Int
    ) -> Int {
        switch pane {
        case .chat: return max(0, chatUnread)
        case .people: return max(0, peopleUnread)
        default: return 0
        }
    }

    /// Pill text via the credited cycle-485 formatter
    /// (nil hides, 99+ caps). Pill is decorative for
    /// VoiceOver; the count rides the tab's state
    /// description instead (Android clearAndSet).
    static func badgeText(count: Int) -> String? {
        MacChatUnreadState485.badgeText(max(0, count))
    }

    static func stateDescription(count: Int) -> String? {
        let n = max(0, count)
        if n == 0 { return nil }
        return n == 1 ? "1 unread message"
            : "\(n) unread messages"
    }

    /// Trailing-slot chip plan (Android ThemedHudChip
    /// trailingContent): pill only when text exists,
    /// 16pt minimum, selected/unselected tones.
    struct ChipPlan548: Equatable {
        var showsBadgePill: Bool
        var badgeText: String?
        var pillMinSizePt: Double
        var pillTone: String
        var badgeAccessibilityHidden: Bool
        var stateDescription: String?
    }

    static func chipPlan(
        pane: MacSplitCockpitPane548,
        chatUnread: Int,
        peopleUnread: Int,
        isSelected: Bool
    ) -> ChipPlan548 {
        let count = badgeCount(
            pane: pane, chatUnread: chatUnread,
            peopleUnread: peopleUnread)
        let text = badgeText(count: count)
        return ChipPlan548(
            showsBadgePill: text != nil,
            badgeText: text,
            pillMinSizePt: 16,
            pillTone: isSelected
                ? "primary/onPrimary"
                : "primaryContainer/onPrimaryContainer",
            badgeAccessibilityHidden: true,
            stateDescription: stateDescription(count: count))
    }
}

/// Themed cockpit reopen control. Android keeps a
/// 48dp touch target; macOS translates to a pointer
/// chip with menu-bar + keyboard equivalents — the
/// identifier and copy are preserved, touch sizing
/// is not copied.
enum MacSplitCockpitReopen548 {
    static let label = "Cockpit"
    static let accessibilityLabel =
        "Open split-screen cockpit"
    static let identifier = "split_cockpit_expand"
    static let isThemedChip = true
    static let minWidthPt: Double = 48
    static let minHeightPt: Double = 28

    /// Shown only on the world destination, not in
    /// zen mode, wide enough (>= 840pt), cockpit off.
    static func isVisible(
        isWorldDestination: Bool, isZen: Bool,
        availableWidthPt: Double,
        splitCockpitEnabled: Bool
    ) -> Bool {
        isWorldDestination && !isZen
            && availableWidthPt >= 840
            && !splitCockpitEnabled
    }
}

/// Global header voice status (Android
/// HeaderActionIcons). No host/session means no
/// button, no menu item, no sheet. Collapsed
/// secondary actions move it to the overflow menu;
/// otherwise it is a toolbar button. macOS opens
/// voice controls in a popover/panel, never a
/// bottom sheet.
enum MacHeaderVoiceStatus548 {
    enum SessionState548: Equatable {
        case idle, connecting, connected
        case closing, failed, closed
    }

    enum Icon548: Equatable {
        case call, mic, micOff, graphicEq
        case recordVoiceOver
    }

    enum Tone548: Equatable {
        case live, failed, neutral
    }

    enum Presentation548: Equatable {
        case none, toolbarButton, overflowMenuItem
    }

    struct Facts548: Equatable {
        var state: SessionState548 = .idle
        var activeCallLabel: String?
        var moderatorMuted = false
        var listenOnly = false
        var pttEnabled = false
        var pttActive = false
        var activeSpeakers = 0
        var microphoneMuted = false
    }

    static let buttonIdentifier =
        "topbar_voice_status_button"
    static let menuItemIdentifier =
        "topbar_voice_status_menu_item"
    static let controlsIdentifier =
        "topbar_voice_controls_sheet"
    static let accessibilityLabel = "Voice controls"

    /// Label precedence (Android, connected):
    /// call label > mod-muted > listen-only >
    /// push-to-talk waiting > live speakers >
    /// muted > live. Blank call labels fall through
    /// (Android isNullOrBlank); negative speaker
    /// counts clamp instead of printing.
    static func statusLabel(_ f: Facts548) -> String {
        switch f.state {
        case .idle, .closed: return "Voice idle"
        case .connecting: return "Joining voice"
        case .closing: return "Leaving voice"
        case .failed: return "Voice error"
        case .connected:
            if let label = f.activeCallLabel?
                .trimmingCharacters(
                    in: .whitespacesAndNewlines),
                !label.isEmpty {
                return label
            }
            if f.moderatorMuted { return "Mod muted" }
            if f.listenOnly { return "Listen only" }
            if f.pttEnabled && !f.pttActive {
                return "Push to talk"
            }
            let speakers = max(0, f.activeSpeakers)
            if speakers > 0 {
                return speakers == 1
                    ? "1 speaking" : "\(speakers) speaking"
            }
            if f.microphoneMuted { return "Muted" }
            return "Voice live"
        }
    }

    static func isEffectivelyMuted(_ f: Facts548) -> Bool {
        f.microphoneMuted || f.listenOnly
            || f.moderatorMuted
            || (f.pttEnabled && !f.pttActive)
    }

    /// Icon: muted states win over the call icon —
    /// Android shows Call whenever a call label
    /// exists, hiding mute; that defect is not copied.
    static func icon(_ f: Facts548) -> Icon548 {
        switch f.state {
        case .connected:
            if isEffectivelyMuted(f) { return .micOff }
            if let label = f.activeCallLabel?
                .trimmingCharacters(
                    in: .whitespacesAndNewlines),
                !label.isEmpty {
                return .call
            }
            return .mic
        case .connecting: return .graphicEq
        default: return .recordVoiceOver
        }
    }

    static func tone(_ f: Facts548) -> Tone548 {
        if f.state == .failed { return .failed }
        if f.state == .connected
            && !isEffectivelyMuted(f) {
            return .live
        }
        return .neutral
    }

    static func presentation(
        hasHost: Bool, collapseSecondary: Bool
    ) -> Presentation548 {
        if !hasHost { return .none }
        return collapseSecondary
            ? .overflowMenuItem : .toolbarButton
    }

    /// Overflow entry copy: "Voice (<status>)".
    static func menuItemLabel(_ f: Facts548) -> String {
        "Voice (\(statusLabel(f)))"
    }

    /// Controls open only with a host; presentation
    /// is a macOS popover anchored to the toolbar
    /// button / menu item.
    static func canOpenControls(hasHost: Bool) -> Bool {
        hasHost
    }
    static let controlsPresentation = "popover"
}

/// Shell-chrome fixes: PipBoy telemetry footer is
/// retained on wide windows (macOS has no IME bar
/// to hide it for, so it is simply always shown);
/// Win95 menu-bar text flexes and ellipsizes beside
/// fixed header actions instead of pushing them out.
enum MacShellChrome548 {
    static func pipBoyTelemetryVisible(
        isWide: Bool
    ) -> Bool {
        _ = isWide
        return true
    }
    static let pipBoyTelemetryIdentifier =
        "shell_pipboy_telemetry_bar"

    struct Win95MenuBarPlan548: Equatable {
        var menuTextFlexes: Bool
        var menuTextMaxLines: Int
        var menuTextTruncation: String
        var headerActionsFixedSize: Bool
    }

    static let win95MenuBarPlan = Win95MenuBarPlan548(
        menuTextFlexes: true,
        menuTextMaxLines: 1,
        menuTextTruncation: "tail",
        headerActionsFixedSize: true)
}

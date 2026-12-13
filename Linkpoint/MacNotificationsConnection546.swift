import Foundation

// Mirror cycle 546 (macOS) — Android PR #383 "Split
// Notifications and Connection panels with drawer
// shortcut" (merge e6185205, 10 files +538/-249),
// translated to macOS parameters: mouse + keyboard,
// resizable multi-window desktop UI, menu bar,
// macOS entitlements/sandbox. Never a copy of the
// iOS shell (touch, single window, scenePhase) or
// of Android (TalkBack, WifiLock, battery exemption).
//
// Android delta: messaging + connectivity preferences
// leave GraphicsSettingsPanel for top-level
// Notifications and Connection & Background panels in
// SettingsScreen (live active-channel and
// reconnect/battery subtitles, four category rows
// with Android channel shortcuts, auto-reconnect /
// keep-Wi-Fi / battery-optimization rows refreshed
// ON_RESUME, Keep 3D World Ready stays in Graphics);
// SettingsSectionRole gains NOTIFICATIONS/CONNECTIVITY
// accents per palette family; the notification drawer
// gains a 48dp header gear that closes the drawer,
// opens Settings on the More destination and scrolls
// to the Notifications panel via a one-shot target key.
//
// Prior macOS credit, not duplicated:
// MacSettingsThemeStyle (cycle 349: shape/spacing,
// no section roles), MacDisconnectOrdering507
// (auto-reconnect ordering), MacIceRestart545
// (cycle 545: NWPathMonitor / sleep-wake reconnect).
// Genuine gaps pinned here: no section-role accents,
// no split Notifications/Connection panes, no
// four-category split, no drawer gear shortcut, no
// one-shot pane target. Live wiring is G-546-mac-1.
// UNVERIFIED-ON-APPLE (no Xcode); verdict G-546-mac-2.

/// Android `SettingsSectionRole`, same seven cases in
/// the same order (NOTIFICATIONS/CONNECTIVITY inserted
/// by PR #383 between APPEARANCE and GRAPHICS). On
/// macOS each role is a Settings-window sidebar entry.
enum MacSettingsSectionRole546: String, Equatable,
    CaseIterable {
    case overview, appearance, notifications, connectivity
    case graphics, controls, advanced
}

/// Android `PaletteFamily` preset groups.
enum MacSettingsPaletteFamily546: String, Equatable,
    CaseIterable {
    case all, terminalNeon, consoleAmber, metalJewel, daylight
}

/// Semantic accent token a section role resolves to;
/// the shell maps tokens to themed colours.
enum MacSettingsAccentToken546: String, Equatable,
    CaseIterable {
    case primary, secondary, tertiary, info, ok, warn
}

/// The four background-alert categories, Android order.
/// macOS has no per-category system channel: every
/// category shares the one app notification
/// authorization, so the Android channel-shortcut
/// button translates to a single row opening System
/// Settings > Notifications (see policy below).
enum MacNotificationCategory546: String, Equatable,
    CaseIterable {
    case privateIM, groupChat, localChat, worldAlerts

    var toggleIdentifier: String {
        switch self {
        case .privateIM:
            return "settings_notify_private_im_toggle"
        case .groupChat:
            return "settings_notify_group_chat_toggle"
        case .localChat:
            return "settings_notify_local_chat_toggle"
        case .worldAlerts:
            return "settings_notify_world_alerts_toggle"
        }
    }

    /// Android per-channel shortcut identifier, kept for
    /// parity auditing; macOS renders no such button.
    var androidChannelButtonTag: String {
        switch self {
        case .privateIM:
            return "settings_notify_private_im_channel_button"
        case .groupChat:
            return "settings_notify_group_chat_channel_button"
        case .localChat:
            return "settings_notify_local_chat_channel_button"
        case .worldAlerts:
            return "settings_notify_world_alerts_channel_button"
        }
    }
}

/// Top-level Settings panes addressable by the one-shot
/// target. Raw values are the Android LazyColumn item
/// keys, preserved verbatim; on macOS they select a
/// sidebar pane in the (single) Settings window.
enum MacSettingsPanelKey546: String, Equatable,
    CaseIterable {
    case notifications = "settings_notifications_panel"
    case connection = "settings_connection_panel"
    case graphics = "settings_graphics_panel"

    var role: MacSettingsSectionRole546 {
        switch self {
        case .notifications: return .notifications
        case .connection: return .connectivity
        case .graphics: return .graphics
        }
    }
}

/// Which top-level pane owns a settings control.
/// PR #383 moved seven controls out of Graphics;
/// `keepWorldBackground` deliberately stays there.
enum MacSettingsControl546: String, Equatable,
    CaseIterable {
    case notifyPrivateIM, notifyGroupChat, notifyLocalChat
    case notifyWorldAlerts, autoReconnect, keepWifiOn
    case batteryOptimization, keepWorldBackground

    var panel: MacSettingsPanelKey546 {
        switch self {
        case .notifyPrivateIM, .notifyGroupChat,
             .notifyLocalChat, .notifyWorldAlerts:
            return .notifications
        case .autoReconnect, .keepWifiOn, .batteryOptimization:
            return .connection
        case .keepWorldBackground:
            return .graphics
        }
    }

    var identifier: String {
        switch self {
        case .notifyPrivateIM:
            return MacNotificationCategory546.privateIM
                .toggleIdentifier
        case .notifyGroupChat:
            return MacNotificationCategory546.groupChat
                .toggleIdentifier
        case .notifyLocalChat:
            return MacNotificationCategory546.localChat
                .toggleIdentifier
        case .notifyWorldAlerts:
            return MacNotificationCategory546.worldAlerts
                .toggleIdentifier
        case .autoReconnect:
            return "settings_auto_reconnect_toggle"
        case .keepWifiOn:
            return "settings_keep_wifi_on_toggle"
        case .batteryOptimization:
            return "settings_battery_optimization_row"
        case .keepWorldBackground:
            return "settings_keep_world_background_toggle"
        }
    }
}

/// macOS translation of the Android battery-optimization
/// status: macOS grants no exemption and has no
/// WifiLock, so the honest signals are Low Power Mode
/// (ProcessInfo) and App Nap eligibility, refreshed
/// when the app becomes active or wakes from sleep
/// (the ON_RESUME analogue). `keepWifiOn` translates
/// to holding a network-activity assertion while
/// connected, never to a Wi-Fi lock claim.
enum MacBackgroundPowerStatus546: String, Equatable,
    CaseIterable {
    case unrestricted, lowPowerMode, appNapEligible

    var subtitle: String {
        switch self {
        case .unrestricted: return "Background Unrestricted"
        case .lowPowerMode: return "Low Power Mode"
        case .appNapEligible: return "App Nap Eligible"
        }
    }

    static func resolve(lowPowerMode: Bool,
                        activityAssertionHeld: Bool)
        -> MacBackgroundPowerStatus546 {
        if lowPowerMode { return .lowPowerMode }
        if !activityAssertionHeld { return .appNapEligible }
        return .unrestricted
    }
}

/// What can trigger a power-status refresh. Only
/// becoming active / waking refresh; resigning active
/// or entering sleep never does.
enum MacPowerRefreshTrigger546: String, Equatable,
    CaseIterable {
    case didBecomeActive, didWakeFromSleep
    case willResignActive, willSleep

    var refreshes: Bool {
        self == .didBecomeActive || self == .didWakeFromSleep
    }
}

/// Ordered effects of the drawer gear shortcut, in
/// Android Root.kt order, translated: close the
/// notifications popover, arm the one-shot target,
/// open the Settings window (menu-bar Settings… /
/// Command-comma route), select the Notifications
/// pane and bring that window key.
enum MacDrawerSettingsEffect546: String, Equatable,
    CaseIterable {
    case closeDrawer, armScrollTarget, requestSettings
    case selectNotificationsPane
}

enum MacNotificationsConnection546 {
    static let totalNotificationCategories = 4
    /// Android gear is 48dp; the 48pt hit area is kept
    /// in the drawer header for parity (pointer targets
    /// may exceed the macOS toolbar minimum).
    static let drawerGearTargetPt: Double = 48
    static let drawerGearIdentifier =
        "notification_drawer_settings"
    static let drawerCloseIdentifier =
        "notification_drawer_close"
    static let drawerGearLabel = "Notification settings"
    /// Tooltip + menu-bar title for the same route.
    static let settingsMenuTitle = "Settings…"
    /// Command-comma, the standard macOS Settings key.
    static let settingsKeyEquivalent = ","
    /// Single macOS system-settings row replacing the
    /// four Android channel shortcuts.
    static let systemNotificationSettingsIdentifier =
        "settings_system_notifications_row"

    /// Top-level pane order in the Settings sidebar.
    /// Android hardcodes scroll indices 3/4 in
    /// MoreScreens; that defect is not copied — the
    /// index is derived from this order by key identity,
    /// so inserting a pane above cannot misdirect the
    /// shortcut.
    static let orderedPanels: [MacSettingsPanelKey546] = [
        .notifications, .connection, .graphics,
    ]

    static func panelIndex(for key: MacSettingsPanelKey546)
        -> Int? {
        orderedPanels.firstIndex(of: key)
    }

    /// SettingsThemeStyle.sectionAccent table at
    /// e6185205, verbatim per family (DAYLIGHT and ALL
    /// share a branch on Android).
    static func sectionAccent(
        role: MacSettingsSectionRole546,
        family: MacSettingsPaletteFamily546)
        -> MacSettingsAccentToken546 {
        switch family {
        case .terminalNeon:
            switch role {
            case .overview: return .primary
            case .appearance: return .tertiary
            case .notifications: return .info
            case .connectivity: return .secondary
            case .graphics: return .ok
            case .controls: return .info
            case .advanced: return .warn
            }
        case .consoleAmber:
            switch role {
            case .overview: return .primary
            case .appearance: return .secondary
            case .notifications: return .info
            case .connectivity: return .ok
            case .graphics: return .tertiary
            case .controls: return .warn
            case .advanced: return .secondary
            }
        case .metalJewel:
            switch role {
            case .overview: return .primary
            case .appearance: return .tertiary
            case .notifications: return .info
            case .connectivity: return .secondary
            case .graphics: return .primary
            case .controls: return .info
            case .advanced: return .warn
            }
        case .daylight, .all:
            switch role {
            case .overview: return .primary
            case .appearance: return .secondary
            case .notifications: return .tertiary
            case .connectivity: return .info
            case .graphics: return .primary
            case .controls: return .info
            case .advanced: return .warn
            }
        }
    }

    static func activeCategoryCount(
        _ enabled: [MacNotificationCategory546: Bool]) -> Int {
        MacNotificationCategory546.allCases
            .filter { enabled[$0] == true }.count
    }

    /// "%1$d of %2$d channel(s) active". Android passes
    /// TOTAL as the plural quantity, so the singular
    /// form never renders; that defect is not copied —
    /// quantity keys on the active count.
    static func notificationsSubtitle(active: Int) -> String {
        let clamped = min(max(active, 0),
                          totalNotificationCategories)
        let noun = clamped == 1 ? "channel" : "channels"
        return "\(clamped) of \(totalNotificationCategories) "
            + "\(noun) active"
    }

    /// "%1$s · %2$s" reconnect/power subtitle.
    static func connectionSubtitle(
        autoReconnect: Bool,
        power: MacBackgroundPowerStatus546) -> String {
        let reconnect = autoReconnect
            ? "Auto-reconnect on" : "Auto-reconnect off"
        return "\(reconnect) · \(power.subtitle)"
    }

    /// Graphics must hold no notification/connection
    /// control after the split (PR #383 contract test).
    static func graphicsPanelIsIsolated(
        _ controls: [MacSettingsControl546]) -> Bool {
        controls.allSatisfy { $0.panel == .graphics }
    }

    /// Gear renders only when a handler is wired
    /// (Android optional callback) and only in the key
    /// window's drawer — other windows keep their own
    /// drawer state untouched. Close always shows.
    /// The menu-bar Settings… item is always enabled:
    /// it is the standard route, not handler-gated.
    static func drawerGearVisible(hasHandler: Bool,
                                  isKeyWindow: Bool) -> Bool {
        hasHandler && isKeyWindow
    }

    static func drawerGearEffects()
        -> [MacDrawerSettingsEffect546] {
        [.closeDrawer, .armScrollTarget, .requestSettings,
         .selectNotificationsPane]
    }

    /// Escape closes the drawer first; it never opens
    /// Settings and never consumes the armed target.
    static func escapeClosesDrawer(drawerOpen: Bool) -> Bool {
        drawerOpen
    }

    /// One-shot pane target: consumed exactly once,
    /// session-wide (the Settings window is a singleton
    /// scene, so a second window cannot re-scroll it).
    /// A known key yields its pane; an unknown key is
    /// ignored but still cleared (Android clears
    /// unconditionally), and a second consume is nil.
    struct ScrollTargetRequest: Equatable {
        private(set) var pendingKey: String?

        init(key: String?) { pendingKey = key }

        mutating func consume() -> MacSettingsPanelKey546? {
            let key = pendingKey
            pendingKey = nil
            guard let key else { return nil }
            return MacSettingsPanelKey546(rawValue: key)
        }
    }

    /// Power status refreshes only on become-active /
    /// wake (returning from System Settings or sleep).
    static func shouldRefreshPowerStatus(
        trigger: MacPowerRefreshTrigger546) -> Bool {
        trigger.refreshes
    }
}

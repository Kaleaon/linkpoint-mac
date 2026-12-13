// Mirror cycle 546 pinned vectors —
// MacNotificationsConnection546. Android PR #383
// split Notifications/Connection panels + drawer
// gear, pinned on macOS parameters (Settings window
// sidebar panes, menu-bar Command-comma, key-window
// drawer, Low Power Mode / App Nap, become-active
// and wake refresh). UNVERIFIED-ON-APPLE until the
// first Xcode run.

import Foundation

enum MacNotificationsConnection546Vectors {
    static func pinnedVectors546() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacNotificationsConnection546
        typealias Role = MacSettingsSectionRole546
        typealias Fam = MacSettingsPaletteFamily546

        // Seven roles, PR #383 order.
        check("roleOrder", Role.allCases == [
            .overview, .appearance, .notifications,
            .connectivity, .graphics, .controls, .advanced,
        ])
        // Accent table spot pins, every family.
        check("neonNotif", P.sectionAccent(
            role: .notifications, family: .terminalNeon) == .info)
        check("neonConn", P.sectionAccent(
            role: .connectivity, family: .terminalNeon)
            == .secondary)
        check("amberConn", P.sectionAccent(
            role: .connectivity, family: .consoleAmber) == .ok)
        check("amberGraphics", P.sectionAccent(
            role: .graphics, family: .consoleAmber) == .tertiary)
        check("jewelGraphics", P.sectionAccent(
            role: .graphics, family: .metalJewel) == .primary)
        check("daylightNotif", P.sectionAccent(
            role: .notifications, family: .daylight) == .tertiary)
        check("daylightConn", P.sectionAccent(
            role: .connectivity, family: .daylight) == .info)
        // DAYLIGHT and ALL share a branch, all roles.
        for role in Role.allCases {
            check("daylightAll-\(role)", P.sectionAccent(
                role: role, family: .daylight)
                == P.sectionAccent(role: role, family: .all))
        }
        _ = Fam.allCases

        // Four categories, identifiers verbatim.
        check("categoryCount",
              MacNotificationCategory546.allCases.count == 4)
        check("imToggle", MacNotificationCategory546.privateIM
            .toggleIdentifier
            == "settings_notify_private_im_toggle")
        check("worldToggle", MacNotificationCategory546
            .worldAlerts.toggleIdentifier
            == "settings_notify_world_alerts_toggle")
        check("groupChannelTag", MacNotificationCategory546
            .groupChat.androidChannelButtonTag
            == "settings_notify_group_chat_channel_button")

        // Panel keys verbatim; index derived by identity.
        check("panelKeys", P.orderedPanels.map(\.rawValue) == [
            "settings_notifications_panel",
            "settings_connection_panel",
            "settings_graphics_panel",
        ])
        check("notifIndex", P.panelIndex(for: .notifications) == 0)
        check("connIndex", P.panelIndex(for: .connection) == 1)
        check("graphicsIndex", P.panelIndex(for: .graphics) == 2)
        check("panelRoles",
              MacSettingsPanelKey546.connection.role
                == .connectivity)

        // Control membership + Graphics isolation.
        check("sevenMoved", MacSettingsControl546.allCases
            .filter { $0.panel != .graphics }.count == 7)
        check("keepWorldStays", MacSettingsControl546
            .keepWorldBackground.panel == .graphics)
        check("graphicsIsolated", P.graphicsPanelIsIsolated(
            [.keepWorldBackground]))
        check("graphicsNotIsolated", !P.graphicsPanelIsIsolated(
            [.keepWorldBackground, .autoReconnect]))
        check("batteryRowId", MacSettingsControl546
            .batteryOptimization.identifier
            == "settings_battery_optimization_row")

        // Subtitles: singular keys on the active count
        // (Android total-quantity defect not copied).
        check("subtitle0", P.notificationsSubtitle(active: 0)
            == "0 of 4 channels active")
        check("subtitle1", P.notificationsSubtitle(active: 1)
            == "1 of 4 channel active")
        check("subtitle4", P.notificationsSubtitle(active: 4)
            == "4 of 4 channels active")
        check("subtitleClampHigh",
              P.notificationsSubtitle(active: 9)
                == "4 of 4 channels active")
        check("subtitleClampLow",
              P.notificationsSubtitle(active: -1)
                == "0 of 4 channels active")
        check("activeCount", P.activeCategoryCount([
            .privateIM: true, .groupChat: false,
            .localChat: true,
        ]) == 2)
        check("connSubtitleOn", P.connectionSubtitle(
            autoReconnect: true, power: .unrestricted)
            == "Auto-reconnect on · Background Unrestricted")
        check("connSubtitleOff", P.connectionSubtitle(
            autoReconnect: false, power: .lowPowerMode)
            == "Auto-reconnect off · Low Power Mode")

        // Power resolution precedence: Low Power Mode
        // wins over a held assertion; no assertion is
        // App Nap eligible, never an exemption claim.
        check("powerLowWins", MacBackgroundPowerStatus546
            .resolve(lowPowerMode: true,
                     activityAssertionHeld: true)
            == .lowPowerMode)
        check("powerNap", MacBackgroundPowerStatus546
            .resolve(lowPowerMode: false,
                     activityAssertionHeld: false)
            == .appNapEligible)
        check("powerUnrestricted", MacBackgroundPowerStatus546
            .resolve(lowPowerMode: false,
                     activityAssertionHeld: true)
            == .unrestricted)
        check("refreshActive", P.shouldRefreshPowerStatus(
            trigger: .didBecomeActive))
        check("refreshWake", P.shouldRefreshPowerStatus(
            trigger: .didWakeFromSleep))
        check("noRefreshResign", !P.shouldRefreshPowerStatus(
            trigger: .willResignActive))
        check("noRefreshSleep", !P.shouldRefreshPowerStatus(
            trigger: .willSleep))

        // Drawer gear: 48pt, label/ids, handler + key
        // window gate, effect order, Escape behaviour.
        check("gearTarget", P.drawerGearTargetPt == 48)
        check("gearId", P.drawerGearIdentifier
            == "notification_drawer_settings")
        check("closeId", P.drawerCloseIdentifier
            == "notification_drawer_close")
        check("gearLabel", P.drawerGearLabel
            == "Notification settings")
        check("gearVisible", P.drawerGearVisible(
            hasHandler: true, isKeyWindow: true))
        check("gearNoHandler", !P.drawerGearVisible(
            hasHandler: false, isKeyWindow: true))
        check("gearNonKey", !P.drawerGearVisible(
            hasHandler: true, isKeyWindow: false))
        check("gearEffects", P.drawerGearEffects() == [
            .closeDrawer, .armScrollTarget, .requestSettings,
            .selectNotificationsPane,
        ])
        check("escapeCloses", P.escapeClosesDrawer(
            drawerOpen: true))
        check("escapeIdle", !P.escapeClosesDrawer(
            drawerOpen: false))
        check("settingsKey", P.settingsKeyEquivalent == ",")
        check("systemRowId",
              P.systemNotificationSettingsIdentifier
                == "settings_system_notifications_row")

        // One-shot target: known yields pane once,
        // unknown cleared, second consume nil.
        var req = P.ScrollTargetRequest(
            key: "settings_notifications_panel")
        check("consumeKnown", req.consume() == .notifications)
        check("consumeOnce", req.consume() == nil)
        var unknown = P.ScrollTargetRequest(key: "bogus")
        check("consumeUnknown", unknown.consume() == nil)
        check("unknownCleared", unknown.pendingKey == nil)
        var empty = P.ScrollTargetRequest(key: nil)
        check("consumeEmpty", empty.consume() == nil)

        return failures
    }
}

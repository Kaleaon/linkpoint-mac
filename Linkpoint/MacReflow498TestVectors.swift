import Foundation

// Mirror cycle 498 pinned vectors: PR #257 FlowRow reflow,
// overflow menus, single-axis scrollable panels (defects
// not copied). Pure Foundation; UNVERIFIED-ON-APPLE.

enum MacReflow498TestVectors {
    static func pinnedVectors498() -> [String: Bool] {
        var out: [String: Bool] = [:]
        func act(_ id: String, _ label: String,
                 enabled: Bool = true, destructive: Bool = false,
                 ident: String? = nil) -> MacOverflowAction498 {
            MacOverflowAction498(id: id, label: label,
                                 enabled: enabled,
                                 destructive: destructive,
                                 identifier: ident)
        }

        // Collapse predicate: origin test vectors exact.
        out["collapse320"] = MacReflow498.shouldCollapse(
            containerWidth: 320, textScale: 1.0)
        out["collapse419"] = MacReflow498.shouldCollapse(
            containerWidth: 419, textScale: 1.0)
        out["collapse480large"] = MacReflow498.shouldCollapse(
            containerWidth: 480, textScale: 1.35)
        out["collapse840x2"] = MacReflow498.shouldCollapse(
            containerWidth: 840, textScale: 2.0)
        out["expand420"] = !MacReflow498.shouldCollapse(
            containerWidth: 420, textScale: 1.0)
        out["expand420at13"] = !MacReflow498.shouldCollapse(
            containerWidth: 420, textScale: 1.3)
        out["expand720"] = !MacReflow498.shouldCollapse(
            containerWidth: 720, textScale: 1.15)
        // Invalid metrics collapse (defect 2).
        out["collapseNaN"] = MacReflow498.shouldCollapse(
            containerWidth: .nan, textScale: 1.0)
            && MacReflow498.shouldCollapse(
                containerWidth: 800, textScale: .nan)
            && MacReflow498.shouldCollapse(
                containerWidth: -5, textScale: 1.0)

        // Overflow defaults + roles.
        let plain = act("p", "Profile")
        out["actionDefaults"] = plain.enabled && !plain.destructive
            && plain.foregroundRole == "primary"
            && plain.iconRole == "secondary"
            && plain.minHeight == 48 && plain.marker == nil
        let danger = act("d", "Delete", destructive: true)
        out["actionDestructive"] = danger.foregroundRole == "error"
            && danger.iconRole == "error"
            && danger.marker == "destructive"
        let off = act("o", "Off", enabled: false, destructive: true)
        out["actionDisabled"] = off.foregroundRole == "inactive"
            && off.inactiveAlpha == 0.38
        out["actionBlankLabel"] = act("b", "  ").displayLabel
            == "Untitled action"

        // Overflow plan: empty, dedupe, badge, select order.
        out["overflowEmpty"] = !MacOverflow498.plan([]).showsTrigger
        let plan = MacOverflow498.plan(
            [act("a", "A", ident: "x"), act("b", "B", ident: "x"),
             act("c", "C", enabled: false)], unread: 3)
        out["overflowDedupe"] = plan.actions.map(\.id) == ["a", "c"]
        out["overflowBadge"] = plan.badgeCount == 3
            && plan.triggerLabel == "More actions, 3 unread"
            && plan.triggerMinSize == 48
        out["overflowBadgeClamp"] =
            MacOverflow498.plan([plain], unread: -2).badgeCount == 0
        out["overflowMenuBar"] = plan.menuBarCommandIds == ["a", "c"]
        let sel = MacOverflow498.select(plan, id: "a")
        out["overflowSelect"] = sel.dismissed && sel.runId == "a"
        out["overflowSelectDisabled"] =
            MacOverflow498.select(plan, id: "c").runId == nil
            && MacOverflow498.select(plan, id: "zz").runId == nil

        // Header: anchors always; same secondary set both
        // modes (defect 4); labels/identifiers exact.
        let wide = MacHeader498.plan(
            containerWidth: 900, textScale: 1.0, hasHost: true,
            unread: 2, presenceLabel: "Online",
            canGoBack: true, canGoForward: false)
        out["headerWide"] = !wide.collapsed && wide.overflow == nil
            && wide.anchors == ["topbar_master_mute_button",
                                "topbar_balance_pill"]
            && wide.direct.map(\.id) == ["notifications",
                "appearance", "accountHub", "teleportBack"]
        out["headerLabels"] = wide.direct[0].label
                == "Notifications (2)"
            && wide.direct[1].label == "Theme & Layout"
            && wide.direct[2].label == "Account Hub (Online)"
            && wide.direct[0].identifier
                == "topbar_notifications_menu_item"
            && wide.direct[3].identifier == "topbar_overflow_tp_back"
        let narrow = MacHeader498.plan(
            containerWidth: 320, textScale: 2.0, hasHost: true,
            unread: 2, presenceLabel: "Online",
            canGoBack: true, canGoForward: false)
        out["headerNarrowSameSet"] = narrow.collapsed
            && narrow.direct.isEmpty
            && narrow.overflow?.actions.map(\.id)
                == wide.direct.map(\.id)
            && narrow.overflow?.badgeCount == 2
            && MacHeader498.overflowTriggerIdentifier
                == "topbar_more_actions_button"
        let noHost = MacHeader498.plan(
            containerWidth: 900, textScale: 1.0, hasHost: false,
            unread: 5, presenceLabel: " ",
            canGoBack: true, canGoForward: true)
        out["headerNoHost"] = noHost.anchors == ["topbar_balance_pill"]
            && noHost.direct.map(\.id) == ["appearance", "accountHub"]
            && noHost.direct[1].label == "Account Hub (Unknown)"
        out["headerUnreadZero"] = MacHeader498.plan(
            containerWidth: 900, textScale: 1.0, hasHost: true,
            unread: 0, presenceLabel: "Away",
            canGoBack: false, canGoForward: true)
            .direct[0].label == "Notifications"

        // Flow layout measured (defect 11): 100+8+100 fits
        // 320, third wraps; heights/spacing exact.
        let items = [MacFlowItem498(id: "a", width: 100, height: 48),
                     MacFlowItem498(id: "b", width: 100, height: 48),
                     MacFlowItem498(id: "c", width: 100, height: 40),
                     MacFlowItem498(id: "d", width: 50, height: 48)]
        let flow = MacFlow498.layout(items: items, containerWidth: 320)
        out["flowRows"] = flow.rowCount == 2
            && flow.placements.map(\.row) == [0, 0, 0, 1]
        out["flowPositions"] = flow.placements[1].x == 108
            && flow.placements[2].x == 216
            && flow.placements[3].x == 0
            && flow.placements[3].y == 54
        out["flowHeight"] = flow.totalHeight == 102
        out["flowExactFit"] = MacFlow498.layout(
            items: [MacFlowItem498(id: "a", width: 156, height: 10),
                    MacFlowItem498(id: "b", width: 156, height: 10)],
            containerWidth: 320).rowCount == 1
        let over = MacFlow498.layout(
            items: [MacFlowItem498(id: "big", width: 500, height: 48),
                    MacFlowItem498(id: "s", width: 50, height: 48)],
            containerWidth: 320)
        out["flowOversizeClamp"] = over.placements[0].width == 320
            && over.placements[0].clamped
            && over.placements[1].row == 1
        let capped = MacFlow498.layout(items: items,
                                       containerWidth: 320, maxRows: 1)
        out["flowRowCap"] = capped.rowCount == 1
            && capped.deferredIds == ["d"]
        out["flowEmpty"] = MacFlow498.layout(
            items: [], containerWidth: 320).totalHeight == 0
        out["flowInvalid"] = MacFlow498.layout(
            items: [MacFlowItem498(id: "n", width: .nan, height: -3)],
            containerWidth: .nan).placements[0].width == 0

        // Panel scroll policy.
        let def = MacPanel498.plan(boundedHeight: true)
        out["panelDefaultNoScroll"] = !def.scrollableBody
            && def.owner == .none && def.headerFixed
            && def.titleMaxLines == 2 && def.titleFullTextKept
            && def.subtitleMaxLines == nil
            && !def.horizontalScroll && !def.nestedScrollAllowed
        out["panelScrollable"] = MacPanel498.plan(
            scrollableBody: true, boundedHeight: true).owner
            == .panelBody
        out["panelUnboundedFallback"] = MacPanel498.plan(
            scrollableBody: true, boundedHeight: false).owner == .none
        out["panelSubtitleSingle"] = MacPanel498.plan(
            boundedHeight: true, subtitleSingleLine: true)
            .subtitleMaxLines == 1
        out["lcarsTopBar"] = MacPanel498.topBarHeight(
                contentHeight: 40) == 58
            && MacPanel498.topBarHeight(contentHeight: 90) == 90

        // Surface catalog.
        out["surfaceCount"] = MacReflowSurface498.allCases.count == 13
        let friends = MacSurfaces498.plan(.friends)
        out["surfaceFriends"] = friends.primaryAction == "chat"
            && friends.overflowIdentifierPrefix == "friend_more_"
            && friends.flowRows == ["permissionChips"]
            && friends.headlineMaxLines == 2
        let radar = MacSurfaces498.plan(.radar)
        out["surfaceRadar"] = radar.primaryAction == "teleport"
            && radar.overflowIdentifierPrefix == "radar_more_"
            && radar.flowRows == ["toggleChips", "selectedActions"]
        out["surfaceVoice"] = MacSurfaces498.plan(.voice).owner
                == .panelBody
            && MacSurfaces498.plan(.voice).flowRows
                == ["muteLeave", "noiseSuppression"]
        out["surfaceTeleport"] = MacSurfaces498.plan(.teleport)
                .detailMaxLines == 4
            && MacSurfaces498.plan(.teleport).flowRows
                == ["milestones", "failureActions"]
        out["surfaceBug"] = MacSurfaces498.plan(.bugReport)
                .previewLines == 6
            && MacSurfaces498.plan(.bugReport).detailIdentifier
                == "shell_bug_report_inspect_full_stack_trace"
        out["surfaceDiagnostics"] = MacSurfaces498.plan(.diagnostics)
            .owner == .unifiedList
        out["surfaceGridSplash"] = MacSurfaces498.plan(.gridSplash)
                .owner == .modalDetail
            && MacSurfaces498.plan(.gridSplash).detailIdentifier
                == "grid_splash_open_button"
        out["surfaceRadio"] = MacSurfaces498.plan(.radioRow)
                .headlineMaxLines == 2
            && MacSurfaces498.plan(.radioRow).detailMaxLines == 3
        out["paletteStrip"] = MacSurfaces498.paletteStripWidth(
                count: 8) == 134
            && MacSurfaces498.paletteStripWidth(count: 0) == 0
            && MacSurfaces498.paletteStripWidth(count: 1) == 15
        return out
    }
}

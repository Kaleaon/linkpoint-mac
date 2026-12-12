import Foundation

// Mirror cycle 498 (macOS) — Android PR #257 "Implement
// FlowRow reflow, overflow menus, and single-axis scrollable
// panels" (merge 4b59010c, head 8994a33d, base d92d55df,
// 23 files +1149/-649; Android head at cycle start
// 9173f6b6), read exactly via PAT gh.py + heads.py fetch of
// AccessibleControls/ThemedToolChrome/Root/Reflow test.
// WCAG 2.2 SC 1.4.4 Resize Text + SC 1.4.10 Reflow at
// 320x640, fontScale 1.0 and 2.0. Pure value policy; SwiftUI
// Layout/Menu/ScrollView wiring stays view-layer (base U-67).
//
// Credited prior macOS work, not duplicated: cycle-90
// MacAccessibleControls (48 pt row floor kept from Android
// 48 dp), MacShellChromePolicy (680 pt wide rule, panel
// chrome), MacUiFontScale/MacAccessibilityTextScale
// (1.0/1.25/1.5), cycle-497 live-region/focus policy.
//
// Android defects NOT copied: (1) collapse reads whole-
// window width, so a narrow split/panel header in a wide
// window never collapses — predicate takes the header
// CONTAINER width (per window/panel, multi-window);
// (2) NaN/negative width or fontScale compares false and
// stays expanded/clipped — invalid metrics collapse and
// sanitise; (3) collapsed unread count hides inside the
// menu, trigger is generic "More actions" — trigger label
// + badge carry the count; (4) teleport back/forward exist
// only in the collapsed menu — same action set both modes,
// only placement changes; (5) FlowRow item wider than the
// container overflows/clips — clamped to container with
// label wrap/truncation; unbounded chip sets grow the
// panel without limit — row cap + single scroll owner;
// (6) scrollableBody weight(1f, fill=false) assumes a
// bounded-height parent — unbounded height falls back to
// intrinsic sizing, never an infinite-measure scroll;
// (7) 2-line title ellipsis loses the full title — full
// text kept for tooltip/VoiceOver; (8) destructive is
// colour-only (SC 1.4.1) — destructive role + non-colour
// marker; disabled 0.38 alpha kept only as inactive cue
// with enabled state exposed semantically; (9) duplicate
// testTags / blank labels render ambiguous/inaccessible
// items — first identifier wins, blank label falls back;
// (10) horizontalScroll survives in the metro pivot rail
// (Root.kt) — no horizontal action strip in this contract;
// (11) source-string tests pin spellings, not layout —
// vectors below pin measured rows/positions/heights.
//
// macOS translation: mouse+keyboard (Menu with type-select,
// arrow keys, Escape dismisses, Return activates; every
// overflow action also a menu-bar command), resizable
// multi-window (collapse/flow computed per window/panel
// container, never global), toolbar anchors stay visible,
// panels are non-modal windows/drawers with one vertical
// scroll owner and trackpad/mouse-wheel scrolling. No
// touch targets beyond the credited 48 pt floor, no safe
// areas, no iOS/Android shell code copied.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacReflow498 {
    static let collapseWidth: Double = 420
    static let collapseTextScale: Double = 1.3
    static let minControl: Double = 48
    static let flowHSpacing: Double = 8
    static let flowVSpacing: Double = 6
    static let lcarsTopBarMinHeight: Double = 58
    static let paletteSwatch: Double = 15
    static let paletteSwatchSpacing: Double = 2
    static let bugPreviewLines = 6

    /// Origin predicate, exact boundaries: width < 420 OR
    /// scale > 1.3 (420 @ 1.3 stays expanded; 840 @ 2.0
    /// collapses). Container width, not window (defect 1);
    /// invalid metrics collapse (defect 2).
    static func shouldCollapse(containerWidth: Double,
                               textScale: Double) -> Bool {
        guard containerWidth.isFinite, containerWidth > 0,
              textScale.isFinite, textScale > 0 else { return true }
        return containerWidth < collapseWidth
            || textScale > collapseTextScale
    }
}

// MARK: - Overflow actions

struct MacOverflowAction498: Equatable {
    var id: String
    var label: String
    var iconName: String? = nil
    var enabled: Bool = true
    var destructive: Bool = false
    var identifier: String? = nil
    var keyEquivalent: String? = nil

    var displayLabel: String {
        let t = label.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Untitled action" : t
    }
    /// Non-colour destructive cue (defect 8).
    var marker: String? { destructive ? "destructive" : nil }
    var foregroundRole: String {
        if !enabled { return "inactive" }
        return destructive ? "error" : "primary"
    }
    var iconRole: String {
        if !enabled { return "inactive" }
        return destructive ? "error" : "secondary"
    }
    var inactiveAlpha: Double { enabled ? 1 : 0.38 }
    var minHeight: Double { MacReflow498.minControl }
}

struct MacOverflowPlan498: Equatable {
    var actions: [MacOverflowAction498]
    var triggerLabel: String
    var badgeCount: Int
    var triggerMinSize: Double { MacReflow498.minControl }
    var showsTrigger: Bool { !actions.isEmpty }
    /// Every action is also a menu-bar command (macOS).
    var menuBarCommandIds: [String] { actions.map(\.id) }
}

enum MacOverflow498 {
    /// Empty list renders no trigger (origin). Duplicate
    /// identifiers: first wins (defect 9). Unread badge on
    /// the trigger (defect 3), clamped at zero.
    static func plan(_ raw: [MacOverflowAction498],
                     unread: Int = 0) -> MacOverflowPlan498 {
        var seen = Set<String>()
        var kept: [MacOverflowAction498] = []
        for a in raw {
            if let ident = a.identifier {
                if seen.contains(ident) { continue }
                seen.insert(ident)
            }
            kept.append(a)
        }
        let badge = max(0, unread)
        let label = badge > 0
            ? "More actions, \(badge) unread" : "More actions"
        return MacOverflowPlan498(actions: kept,
                                  triggerLabel: label,
                                  badgeCount: badge)
    }

    /// Origin order: dismiss first, then run the action.
    /// Disabled/unknown ids run nothing.
    static func select(_ plan: MacOverflowPlan498, id: String)
        -> (dismissed: Bool, runId: String?) {
        guard let a = plan.actions.first(where: { $0.id == id }),
              a.enabled else { return (false, nil) }
        return (true, a.id)
    }
}

// MARK: - Header collapse

struct MacHeaderPlan498: Equatable {
    var collapsed: Bool
    /// Always visible anchors: master mute, balance pill.
    var anchors: [String]
    /// Direct toolbar buttons when expanded.
    var direct: [MacOverflowAction498]
    /// Overflow menu when collapsed (same set, defect 4).
    var overflow: MacOverflowPlan498?
}

enum MacHeader498 {
    static func plan(containerWidth: Double, textScale: Double,
                     hasHost: Bool, unread: Int,
                     presenceLabel: String,
                     canGoBack: Bool, canGoForward: Bool)
        -> MacHeaderPlan498 {
        var secondary: [MacOverflowAction498] = []
        if hasHost {
            let n = max(0, unread)
            secondary.append(MacOverflowAction498(
                id: "notifications",
                label: n > 0 ? "Notifications (\(n))"
                             : "Notifications",
                iconName: "bell",
                identifier: "topbar_notifications_menu_item"))
        }
        secondary.append(MacOverflowAction498(
            id: "appearance", label: "Theme & Layout",
            iconName: "paintpalette",
            identifier: "topbar_appearance_button"))
        let presence = presenceLabel
            .trimmingCharacters(in: .whitespaces)
        secondary.append(MacOverflowAction498(
            id: "accountHub",
            label: "Account Hub (\(presence.isEmpty ? "Unknown" : presence))",
            iconName: "person.crop.circle",
            identifier: "topbar_account_hub_button"))
        if hasHost && canGoBack {
            secondary.append(MacOverflowAction498(
                id: "teleportBack", label: "Teleport Back",
                iconName: "arrow.left",
                identifier: "topbar_overflow_tp_back",
                keyEquivalent: "["))
        }
        if hasHost && canGoForward {
            secondary.append(MacOverflowAction498(
                id: "teleportForward", label: "Teleport Forward",
                iconName: "arrow.right",
                identifier: "topbar_overflow_tp_forward",
                keyEquivalent: "]"))
        }
        let collapsed = MacReflow498.shouldCollapse(
            containerWidth: containerWidth, textScale: textScale)
        return MacHeaderPlan498(
            collapsed: collapsed,
            anchors: hasHost
                ? ["topbar_master_mute_button", "topbar_balance_pill"]
                : ["topbar_balance_pill"],
            direct: collapsed ? [] : secondary,
            overflow: collapsed
                ? MacOverflow498.plan(secondary, unread: unread)
                : nil)
    }
    static let overflowTriggerIdentifier = "topbar_more_actions_button"
}

// MARK: - Flow layout (FlowRow translation)

struct MacFlowItem498: Equatable {
    var id: String
    var width: Double
    var height: Double
}

struct MacFlowPlacement498: Equatable {
    var id: String
    var row: Int
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var clamped: Bool
}

struct MacFlowResult498: Equatable {
    var placements: [MacFlowPlacement498]
    var rowCount: Int
    var totalHeight: Double
    /// Items past the row cap go to the scroll owner /
    /// overflow, never unbounded growth (defect 5).
    var deferredIds: [String]
}

enum MacFlow498 {
    static func layout(items: [MacFlowItem498],
                       containerWidth: Double,
                       hSpacing: Double = MacReflow498.flowHSpacing,
                       vSpacing: Double = MacReflow498.flowVSpacing,
                       maxRows: Int? = nil) -> MacFlowResult498 {
        let width = (containerWidth.isFinite && containerWidth > 0)
            ? containerWidth : 0
        let hs = max(0, hSpacing.isFinite ? hSpacing : 0)
        let vs = max(0, vSpacing.isFinite ? vSpacing : 0)
        var placed: [MacFlowPlacement498] = []
        var deferred: [String] = []
        var row = 0
        var x: Double = 0
        var y: Double = 0
        var rowHeight: Double = 0
        for item in items {
            let iw = item.width.isFinite ? max(0, item.width) : 0
            let ih = item.height.isFinite ? max(0, item.height) : 0
            let w = min(iw, width)
            let clamped = iw > width
            if x > 0 && x + w > width {
                row += 1
                y += rowHeight + vs
                x = 0
                rowHeight = 0
            }
            if let cap = maxRows, row >= cap {
                deferred.append(item.id)
                continue
            }
            placed.append(MacFlowPlacement498(
                id: item.id, row: row, x: x, y: y,
                width: w, height: ih, clamped: clamped))
            x += w + hs
            rowHeight = max(rowHeight, ih)
        }
        let rows = placed.isEmpty ? 0 : (placed.map(\.row).max()! + 1)
        return MacFlowResult498(
            placements: placed, rowCount: rows,
            totalHeight: placed.isEmpty ? 0 : y + rowHeight,
            deferredIds: deferred)
    }
}

// MARK: - Single-axis scrollable panel

enum MacScrollOwner498: Equatable {
    case none            // intrinsic height, no scroll
    case panelBody       // the one vertical scroll owner
    case unifiedList     // diagnostics: list owns scrolling
    case modalDetail     // web/stack detail in its own window
}

struct MacPanelPlan498: Equatable {
    var scrollableBody: Bool
    var owner: MacScrollOwner498
    var headerFixed: Bool
    var titleMaxLines: Int
    var titleFullTextKept: Bool
    var subtitleMaxLines: Int?  // nil = unlimited
    var horizontalScroll: Bool
    var nestedScrollAllowed: Bool
}

enum MacPanel498 {
    /// scrollableBody opt-in, default false (origin).
    /// Bounded height required for a scroll owner; an
    /// unbounded parent falls back to intrinsic (defect 6).
    /// Header stays fixed outside the scroll region; title
    /// wraps to 2 lines with full text kept (defect 7).
    static func plan(scrollableBody: Bool = false,
                     boundedHeight: Bool,
                     subtitleSingleLine: Bool = false)
        -> MacPanelPlan498 {
        let scrolls = scrollableBody && boundedHeight
        return MacPanelPlan498(
            scrollableBody: scrollableBody,
            owner: scrolls ? .panelBody : .none,
            headerFixed: true,
            titleMaxLines: 2,
            titleFullTextKept: true,
            subtitleMaxLines: subtitleSingleLine ? 1 : nil,
            horizontalScroll: false,
            nestedScrollAllowed: false)
    }

    /// LCARS top bar: min 58, intrinsic above it — never a
    /// fixed 58 clip at large text.
    static func topBarHeight(contentHeight: Double) -> Double {
        let c = contentHeight.isFinite ? max(0, contentHeight) : 0
        return max(MacReflow498.lcarsTopBarMinHeight, c)
    }
}

// MARK: - Surface catalog

enum MacReflowSurface498: String, CaseIterable {
    case accountHub, presenceSettings, friends, radar, map,
         voice, teleport, errorRecovery, bugReport,
         diagnostics, gridSplash, appearance, radioRow
}

struct MacSurfacePlan498: Equatable {
    var owner: MacScrollOwner498
    var flowRows: [String]
    var overflowIdentifierPrefix: String?
    var primaryAction: String?
    var headlineMaxLines: Int
    var detailMaxLines: Int
    var previewLines: Int?
    var detailIdentifier: String?
}

enum MacSurfaces498 {
    static func plan(_ s: MacReflowSurface498) -> MacSurfacePlan498 {
        switch s {
        case .accountHub:
            return .init(owner: .panelBody,
                         flowRows: ["presence", "teleportHistory"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 2,
                         previewLines: nil, detailIdentifier: nil)
        case .presenceSettings:
            return .init(owner: .panelBody, flowRows: [],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: nil, detailIdentifier: nil)
        case .friends:
            // 48 pt primary Chat + overflow; chips flow;
            // no horizontal strip (defect 10).
            return .init(owner: .unifiedList,
                         flowRows: ["permissionChips"],
                         overflowIdentifierPrefix: "friend_more_",
                         primaryAction: "chat",
                         headlineMaxLines: 2, detailMaxLines: 2,
                         previewLines: nil, detailIdentifier: nil)
        case .radar:
            return .init(owner: .unifiedList,
                         flowRows: ["toggleChips", "selectedActions"],
                         overflowIdentifierPrefix: "radar_more_",
                         primaryAction: "teleport",
                         headlineMaxLines: 2, detailMaxLines: 2,
                         previewLines: nil, detailIdentifier: nil)
        case .map:
            return .init(owner: .unifiedList,
                         flowRows: ["teleportHistory", "worldAnchors"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 2,
                         previewLines: nil, detailIdentifier: nil)
        case .voice:
            // Scrollable body; speaker list is a plain
            // column inside it, never a nested list.
            return .init(owner: .panelBody,
                         flowRows: ["muteLeave", "noiseSuppression"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: "mute",
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: nil, detailIdentifier: nil)
        case .teleport:
            // Milestones flow with scalable type (no fixed
            // 10 pt); failure actions flow.
            return .init(owner: .panelBody,
                         flowRows: ["milestones", "failureActions"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 4,
                         previewLines: nil, detailIdentifier: nil)
        case .errorRecovery:
            return .init(owner: .panelBody,
                         flowRows: ["retrySafeHome"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: "retry",
                         headlineMaxLines: 2, detailMaxLines: 4,
                         previewLines: nil, detailIdentifier: nil)
        case .bugReport:
            // 6-line previews + modal detail, no nested
            // scroll on stack trace / scene report.
            return .init(owner: .panelBody,
                         flowRows: ["actions"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: MacReflow498.bugPreviewLines,
                         detailIdentifier:
                            "shell_bug_report_inspect_full_stack_trace")
        case .diagnostics:
            // One unified list owns scrolling; chip/button
            // rows flow inside it.
            return .init(owner: .unifiedList,
                         flowRows: ["chips", "actions"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: nil, detailIdentifier: nil)
        case .gridSplash:
            // Tab strip flows; web content opens a modal
            // window instead of an inline scroll trap.
            return .init(owner: .modalDetail,
                         flowRows: ["tabs"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: nil,
                         detailIdentifier: "grid_splash_open_button")
        case .appearance:
            return .init(owner: .panelBody,
                         flowRows: ["paletteSwatches"],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: nil, detailIdentifier: nil)
        case .radioRow:
            // Title 2 lines (weight fill=false), summary 3.
            return .init(owner: .none, flowRows: [],
                         overflowIdentifierPrefix: nil,
                         primaryAction: nil,
                         headlineMaxLines: 2, detailMaxLines: 3,
                         previewLines: nil, detailIdentifier: nil)
        }
    }

    /// Compact palette strip width: n swatches at 15 pt
    /// with 2 pt spacing (origin AppearancePicker).
    static func paletteStripWidth(count: Int) -> Double {
        let n = max(0, count)
        guard n > 0 else { return 0 }
        return Double(n) * MacReflow498.paletteSwatch
            + Double(n - 1) * MacReflow498.paletteSwatchSpacing
    }
}

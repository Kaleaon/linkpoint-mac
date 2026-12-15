import Foundation
import Observation

// Mirror cycle 472 (macOS) — Android PR #238 HUD slot
// coordinator / themed chrome, translated to desktop
// SwiftUI parameters.
//
// Android source (read exactly via PAT gh.py compare
// 1878bf86...8741f096, GH_LIMIT=1000000, STATUS 200,
// 8 files +700/-186): new WorldHudCoordinator.kt (+117),
// ThemedToolChrome.kt ThemedHudSurface/hudSurfaceColors
// (+119), WorldScreen measured top clearance + overlay
// state wiring, McpHudOverlays / WorldMinimapOverlay /
// WorldPerformanceOverlay unified on ThemedHudSurface,
// minimap width 176 -> 196, WorldHudCoordinatorTest (+291).
//
// Translation rule: Compose never copies. No onSizeChanged
// dp math, no system Back, no 48dp touch rule as touch.
// Desktop parameters instead: per-window measured toolbar/
// HUD-stack height in points (multi-window resizable —
// each window owns its coordinator), Escape-key / menu-bar
// dismissal in Android's deterministic Back order (mouse +
// keyboard), the 48pt hit-target floor kept per cycle 468,
// macOS sandbox/file conventions untouched. iOS is a
// different target — nothing shared by copy. Existing
// macOS definitions credited, not redone: MacNavChrome
// (17), MacResolvedTheme, MacColorContrast.bestOnColor,
// MacShellChromePolicy (cycle 468), HudPlacement (worn
// HUD geometry — a different HUD). No Xcode here —
// UNVERIFIED-ON-APPLE.

// MARK: - Measured HUD slot geometry

/// Android HUD_SLOT_VERTICAL_GUTTER / HUD_MIN_TOP_BAR_HEIGHT
/// and computeHudTopClearance, in points. The floor keeps
/// top-end persistent controls (Zen toggle, MCP kill
/// switch) cleared before the first measurement lands or
/// when only the compact essentials row is visible.
enum MacHudSlotPolicy472 {
    static let verticalGutter: Double = 8
    static let minTopBarHeight: Double = 58
    /// Drawers / minimap / autopilot / MCP approval cards
    /// sit this far below the window's top HUD stack.
    static func topClearance(measuredTopHudHeight: Double) -> Double {
        max(measuredTopHudHeight, minTopBarHeight) + verticalGutter
    }
    /// Minimap card width (PR #238: 176 -> 196) and the
    /// autopilot strip's max width when paired with it.
    static let minimapWidth: Double = 196
    static let autopilotPairedMaxWidth: Double = 196
    /// Top-end column: end padding + row spacing.
    static let columnEndPadding: Double = 10
    static let columnSpacing: Double = 8
    /// Hit-target floor for HUD chips (cycle 468 rule).
    static let chipMinWidth: Double = 48
    static let chipMinHeight: Double = 48
    /// MCP approval card max width; accent turns error at
    /// <= 10 s remaining (McpHudOverlays).
    static let approvalCardMaxWidth: Double = 460
    static let approvalUrgentSeconds: Int = 10
}

// MARK: - Overlay coordination state

/// Android ActiveWorldTool, verbatim case set.
enum MacActiveWorldTool472: String, Equatable, CaseIterable {
    case none = "NONE"
    case toolsMenu = "TOOLS_MENU"
    case quickPrefs = "QUICK_PREFS"
    case ao = "AO"
    case areaSearch = "AREA_SEARCH"
    case phototools = "PHOTOTOOLS"
    case eepEditor = "EEP_EDITOR"
    case poser = "POSER"
    case bodyShape = "BODY_SHAPE"
    case mcpCenter = "MCP_CENTER"
    case voiceMixer = "VOICE_MIXER"
    case rlvaAudit = "RLVA_AUDIT"
    case lovenseControl = "LOVENSE_CONTROL"
    case buildStudio = "BUILD_STUDIO"
    case diagnostics = "DIAGNOSTICS"
    case gestures = "GESTURES"

    /// MCP navigation requests match case-insensitively
    /// (WorldScreen LaunchedEffect on mcpWorldToolReq).
    static func mcpTarget(named name: String) -> MacActiveWorldTool472? {
        allCases.first { $0.rawValue.caseInsensitiveCompare(name) == .orderedSame }
    }
}

/// Android WorldHudOverlayState: mutually exclusive
/// transient overlays. Expanding camera controls closes
/// any tool drawer / pick sheet; opening a tool or pick
/// collapses camera controls and the hover popover.
/// Escape (macOS form of Android Back) dismisses in the
/// pinned order: diagnostic pick, HUD edit layout, hover
/// popover, HUD menu, camera controls, pick, tool.
struct MacHudOverlayState472: Equatable {
    var activeTool: MacActiveWorldTool472 = .none
    var hasSelectedPick = false
    var camControlsExpanded = false
    var showHoverPopover = false
    var hudMenuOpen = false
    var hudEditLayoutMode = false
    var diagnosticPickMode = false

    var anyTransientOverlayOpen: Bool {
        hasSelectedPick || activeTool != .none || camControlsExpanded
            || hudMenuOpen || hudEditLayoutMode || showHoverPopover
            || diagnosticPickMode
    }
    var hasEscapeDismissibleOverlay: Bool { anyTransientOverlayOpen }

    func openTool(_ tool: MacActiveWorldTool472) -> MacHudOverlayState472 {
        guard tool != .none else {
            var next = self; next.activeTool = .none; return next
        }
        var next = self
        next.activeTool = tool
        next.hasSelectedPick = false
        next.camControlsExpanded = false
        next.showHoverPopover = false
        return next
    }
    func toggleTool(_ tool: MacActiveWorldTool472) -> MacHudOverlayState472 {
        activeTool == tool ? openTool(.none) : openTool(tool)
    }
    func openPick() -> MacHudOverlayState472 {
        var next = self
        next.hasSelectedPick = true
        next.activeTool = .none
        next.camControlsExpanded = false
        next.showHoverPopover = false
        return next
    }
    func dismissPick() -> MacHudOverlayState472 {
        var next = self; next.hasSelectedPick = false; return next
    }
    func setCameraControlsExpanded(_ expanded: Bool) -> MacHudOverlayState472 {
        var next = self
        if expanded {
            next.camControlsExpanded = true
            next.activeTool = .none
            next.hasSelectedPick = false
        } else {
            next.camControlsExpanded = false
            next.showHoverPopover = false
        }
        return next
    }
    func setHoverPopoverVisible(_ visible: Bool) -> MacHudOverlayState472 {
        var next = self; next.showHoverPopover = visible; return next
    }
    /// One Escape press dismisses exactly the topmost
    /// overlay, in Android's Back order.
    func dismissTopOverlayOnEscape() -> MacHudOverlayState472 {
        var next = self
        if diagnosticPickMode { next.diagnosticPickMode = false }
        else if hudEditLayoutMode { next.hudEditLayoutMode = false }
        else if showHoverPopover { next.showHoverPopover = false }
        else if hudMenuOpen { next.hudMenuOpen = false }
        else if camControlsExpanded { next.camControlsExpanded = false }
        else if hasSelectedPick { next.hasSelectedPick = false }
        else if activeTool != .none { next.activeTool = .none }
        return next
    }
    func resetForZenMode() -> MacHudOverlayState472 { MacHudOverlayState472() }
}

// MARK: - Themed HUD surface policy

/// Pack decorator a ThemedHudSurface applies (Android
/// surfaceModifier branch). Rendering is the future
/// viewport host's; the policy is pinned here.
enum MacHudSurfaceDecorator472: Equatable {
    case none
    case liquidGlass(cornerRadius: Double, alpha: Double, refractionStrength: Double)
    case pipBoyCornerBrackets
    case bevel3DFrame(thickness: Double)
    case frutigerAeroGloss(cornerRadius: Double)
}

/// Android hudSurfaceColors + ThemedHudSurface token
/// resolution against the macOS theme: opaque reference
/// background per nav chrome, WCAG 2.2 AA (>= 4.5:1)
/// content foreground via the existing MacColorContrast.
enum MacThemedHudSurfacePolicy472 {
    static func referenceBackground(
        navChrome: MacNavChrome,
        theme: MacResolvedTheme,
        containerOverride: MacRGB?,
        panelContainer: MacRGB
    ) -> MacRGB {
        if let containerOverride { return containerOverride }
        switch navChrome {
        case .lcarsSplitFrame: return .black
        case .bottomTerminal, .pipBoy: return theme.background
        case .liquidGlass: return theme.surface2
        default: return panelContainer
        }
    }

    static func contentColor(
        navChrome: MacNavChrome,
        theme: MacResolvedTheme,
        containerOverride: MacRGB?,
        contentOverride: MacRGB?,
        panelContainer: MacRGB
    ) -> MacRGB {
        let refBg = referenceBackground(
            navChrome: navChrome, theme: theme,
            containerOverride: containerOverride,
            panelContainer: panelContainer)
        return MacColorContrast.bestOnColor(
            refBg,
            preferred: contentOverride ?? theme.ink,
            alternate: theme.ink,
            minRatio: MacColorContrast.wcagAAText)
    }

    static func decorator(
        navChrome: MacNavChrome,
        containerOverride: MacRGB?,
        cornerLarge: Double
    ) -> MacHudSurfaceDecorator472 {
        switch navChrome {
        case .liquidGlass:
            return containerOverride == nil
                ? .liquidGlass(cornerRadius: cornerLarge, alpha: 0.82, refractionStrength: 0.95)
                : .none
        case .pipBoy: return .pipBoyCornerBrackets
        case .winampClassic, .win95Classic: return .bevel3DFrame(thickness: 2)
        case .frutigerAero: return .frutigerAeroGloss(cornerRadius: 14)
        default: return .none
        }
    }

    /// Top accent strip shows only when requested and the
    /// pack's strip height is non-zero.
    static func showsTopStrip(requested: Bool, topStripHeight: Double) -> Bool {
        requested && topStripHeight > 0
    }
    /// Elevated chrome elevations (Android 6dp tonal /
    /// 8dp shadow), points on macOS.
    static func elevations(elevatedChrome: Bool) -> (tonal: Double, shadow: Double) {
        elevatedChrome ? (6, 8) : (0, 0)
    }
}

// MARK: - MCP HUD chrome labels

/// McpHudOverlays kill-switch chip + approval accent,
/// unified on the themed chip/surface in PR #238.
enum MacMcpHudChrome472 {
    static func killSwitchLabel(engaged: Bool, pendingCount: Int) -> String {
        if engaged { return "MCP Halted" }
        return pendingCount > 0 ? "Kill MCP (\(pendingCount))" : "Kill MCP"
    }
    static func killSwitchStateDescription(engaged: Bool) -> String {
        engaged ? "Halted" : "Active"
    }
    static func killSwitchAccessibilityLabel(engaged: Bool) -> String {
        engaged ? "MCP Halted" : "MCP Emergency Kill Switch"
    }
    /// Engaged chip opens the MCP centre; otherwise it
    /// engages the kill switch.
    static func killSwitchOpensCenter(engaged: Bool) -> Bool { engaged }
    static func approvalIsUrgent(remainingSeconds: Int) -> Bool {
        remainingSeconds <= MacHudSlotPolicy472.approvalUrgentSeconds
    }
}

// MARK: - Live store (per window)

/// One coordinator per world window (multi-window
/// parameter): measured top-stack height + overlay state.
/// The future viewport host feeds measurements and routes
/// Escape / menu commands here; Zen reset clears all
/// transient overlays.
@Observable
final class MacHudSlotCoordinatorStore472 {
    private(set) var overlay = MacHudOverlayState472()
    private(set) var measuredTopHudHeight: Double = 0

    var topClearance: Double {
        MacHudSlotPolicy472.topClearance(measuredTopHudHeight: measuredTopHudHeight)
    }
    func reportMeasuredTopHudHeight(_ height: Double) {
        if measuredTopHudHeight != height {
            measuredTopHudHeight = height
        }
    }
    /// Equality-suppressed overlay transition: a no-op
    /// transition must not invalidate HUD readers.
    private func transition(
        _ next: MacHudOverlayState472
    ) {
        if overlay != next { overlay = next }
    }
    func openTool(_ tool: MacActiveWorldTool472) {
        transition(overlay.openTool(tool))
    }
    func toggleTool(_ tool: MacActiveWorldTool472) {
        transition(overlay.toggleTool(tool))
    }
    func openPick() { transition(overlay.openPick()) }
    func setCameraControlsExpanded(_ expanded: Bool) {
        transition(overlay.setCameraControlsExpanded(expanded))
    }
    /// Returns true when Escape consumed an overlay.
    @discardableResult
    func handleEscape() -> Bool {
        guard overlay.hasEscapeDismissibleOverlay else { return false }
        transition(overlay.dismissTopOverlayOnEscape())
        return true
    }
    func resetForZenMode() {
        transition(overlay.resetForZenMode())
    }
}

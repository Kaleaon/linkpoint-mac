import Foundation

// Mirror cycle 472 (macOS) — pinned vectors for the HUD
// slot coordinator / themed chrome policy. Pure values;
// the future XCTest target asserts these on a Mac.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacHudSlotCoordinatorTestVectors472 {
    static func pinnedVectors472() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // Measured clearance: floor 58 + gutter 8 = 66
        // before measurement; measured wins above floor.
        check("clearance-unmeasured",
              MacHudSlotPolicy472.topClearance(measuredTopHudHeight: 0) == 66)
        check("clearance-compact",
              MacHudSlotPolicy472.topClearance(measuredTopHudHeight: 40) == 66)
        check("clearance-measured",
              MacHudSlotPolicy472.topClearance(measuredTopHudHeight: 92) == 100)
        check("minimap-196", MacHudSlotPolicy472.minimapWidth == 196)
        check("autopilot-paired-196",
              MacHudSlotPolicy472.autopilotPairedMaxWidth == 196)

        // Mutual exclusion.
        var s = MacHudOverlayState472()
        s = s.openTool(.ao)
        check("open-tool", s.activeTool == .ao && s.anyTransientOverlayOpen)
        s = s.setCameraControlsExpanded(true)
        check("cam-closes-tool", s.camControlsExpanded && s.activeTool == .none)
        s = s.openPick()
        check("pick-closes-cam", s.hasSelectedPick && !s.camControlsExpanded)
        s = s.openTool(.poser)
        check("tool-closes-pick", s.activeTool == .poser && !s.hasSelectedPick)
        s = s.toggleTool(.poser)
        check("toggle-closes", s.activeTool == .none && !s.anyTransientOverlayOpen)
        check("open-none-keeps-others",
              MacHudOverlayState472(hasSelectedPick: true)
                  .openTool(.none).hasSelectedPick)

        // Escape order: diagnostic > edit > hover > menu >
        // camera > pick > tool, one per press.
        var all = MacHudOverlayState472(
            activeTool: .diagnostics, hasSelectedPick: true,
            camControlsExpanded: true, showHoverPopover: true,
            hudMenuOpen: true, hudEditLayoutMode: true,
            diagnosticPickMode: true)
        all = all.dismissTopOverlayOnEscape()
        check("esc-diagnostic", !all.diagnosticPickMode && all.hudEditLayoutMode)
        all = all.dismissTopOverlayOnEscape()
        check("esc-edit", !all.hudEditLayoutMode && all.showHoverPopover)
        all = all.dismissTopOverlayOnEscape()
        check("esc-hover", !all.showHoverPopover && all.hudMenuOpen)
        all = all.dismissTopOverlayOnEscape()
        check("esc-menu", !all.hudMenuOpen && all.camControlsExpanded)
        all = all.dismissTopOverlayOnEscape()
        check("esc-cam", !all.camControlsExpanded && all.hasSelectedPick)
        all = all.dismissTopOverlayOnEscape()
        check("esc-pick", !all.hasSelectedPick && all.activeTool == .diagnostics)
        all = all.dismissTopOverlayOnEscape()
        check("esc-tool", !all.anyTransientOverlayOpen)
        check("esc-noop", all.dismissTopOverlayOnEscape() == all)
        check("zen-reset",
              MacHudOverlayState472(activeTool: .ao, hudMenuOpen: true)
                  .resetForZenMode() == MacHudOverlayState472())
        check("mcp-target-ci",
              MacActiveWorldTool472.mcpTarget(named: "voice_mixer") == .voiceMixer)
        check("tool-count", MacActiveWorldTool472.allCases.count == 16)

        // Themed surface decorators / strip / elevation.
        check("decor-liquid",
              MacThemedHudSurfacePolicy472.decorator(
                  navChrome: .liquidGlass, containerOverride: nil, cornerLarge: 20)
                  == .liquidGlass(cornerRadius: 20, alpha: 0.82, refractionStrength: 0.95))
        check("decor-liquid-override",
              MacThemedHudSurfacePolicy472.decorator(
                  navChrome: .liquidGlass, containerOverride: .black, cornerLarge: 20)
                  == .none)
        check("decor-pipboy",
              MacThemedHudSurfacePolicy472.decorator(
                  navChrome: .pipBoy, containerOverride: nil, cornerLarge: 0)
                  == .pipBoyCornerBrackets)
        check("decor-winamp",
              MacThemedHudSurfacePolicy472.decorator(
                  navChrome: .winampClassic, containerOverride: nil, cornerLarge: 0)
                  == .bevel3DFrame(thickness: 2))
        check("decor-aero",
              MacThemedHudSurfacePolicy472.decorator(
                  navChrome: .frutigerAero, containerOverride: nil, cornerLarge: 0)
                  == .frutigerAeroGloss(cornerRadius: 14))
        check("strip-gated",
              MacThemedHudSurfacePolicy472.showsTopStrip(requested: true, topStripHeight: 3)
                  && !MacThemedHudSurfacePolicy472.showsTopStrip(requested: true, topStripHeight: 0))
        check("elevations",
              MacThemedHudSurfacePolicy472.elevations(elevatedChrome: true).shadow == 8
                  && MacThemedHudSurfacePolicy472.elevations(elevatedChrome: false).tonal == 0)

        // MCP chrome.
        check("mcp-labels",
              MacMcpHudChrome472.killSwitchLabel(engaged: false, pendingCount: 0) == "Kill MCP"
                  && MacMcpHudChrome472.killSwitchLabel(engaged: false, pendingCount: 3) == "Kill MCP (3)"
                  && MacMcpHudChrome472.killSwitchLabel(engaged: true, pendingCount: 3) == "MCP Halted")
        check("mcp-urgent",
              MacMcpHudChrome472.approvalIsUrgent(remainingSeconds: 10)
                  && !MacMcpHudChrome472.approvalIsUrgent(remainingSeconds: 11))

        return failures
    }
}

import Foundation

// Mirror cycle 484 pinned vectors: slot-managed World HUD
// + categorized tool hub (Android PR #278). Pure
// Foundation; verified on this VM by the python mirror in
// docs/MIRROR-CYCLE-484.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacWorldHudSlotHubPolicy484TestVectors {
    static func pinnedVectors484() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Placement = MacMovementClusterPlacement484

        // Placement keys round-trip; unknown/nil -> LEFT.
        out["placementFromKey"] =
            Placement.fromKey("left") == .left
            && Placement.fromKey(" RIGHT ") == .right
            && Placement.fromKey("auto_hide") == .autoHide
            && Placement.fromKey(nil) == .left
            && Placement.fromKey("unknown") == .left
            && Placement.autoHide.label == "Auto-Hide"
            && Placement.autoHide.shortLabel == "Auto"
            && Placement.persistenceKey == "thumbstick_placement"

        // Bottom corners mirror; AUTO_HIDE = LEFT geometry
        // + idle hide; keyboard movement always available.
        let left = MacHudSlotLayout484.resolve(.left)
        let right = MacHudSlotLayout484.resolve(.right)
        let auto = MacHudSlotLayout484.resolve(.autoHide)
        out["bottomSlotsMirror"] =
            left.movementCorner == .bottomLeading
            && left.camFlyCorner == .bottomTrailing
            && !left.autoHideWhenIdle
            && right.movementCorner == .bottomTrailing
            && right.camFlyCorner == .bottomLeading
            && !right.autoHideWhenIdle
            && auto.movementCorner == .bottomLeading
            && auto.camFlyCorner == .bottomTrailing
            && auto.autoHideWhenIdle
            && auto.keyboardMovementAlwaysAvailable

        // Android chrome guardrail: 390x844 <= 15%;
        // invalid viewport -> 1 (Android) / nil (macOS).
        let coverage = MacHudSlotLayout484
            .androidDefaultChromeCoverageFraction(
                viewportWidth: 390, viewportHeight: 844)
        out["chromeCoverage"] =
            coverage <= MacHudSlotLayout484.maxDefaultChromeFraction
            && coverage > 0.10
            && MacHudSlotLayout484
                .androidDefaultChromeCoverageFraction(
                    viewportWidth: 0, viewportHeight: 844) == 1
            && MacHudSlotLayout484.measuredChromeCoverageFraction(
                windowWidth: 0, windowHeight: 844,
                chromeAreas: [100]) == nil
            && MacHudSlotLayout484.measuredChromeCoverageFraction(
                windowWidth: 1000, windowHeight: 800,
                chromeAreas: [40000, -5, 40000]) == 0.1

        // Auto-hide reveal/hide/idle/reset-on-placement.
        var reveal = MacMovementClusterReveal484()
        reveal.setPlacement(.autoHide)
        let hiddenFirst = !reveal.clusterVisible
            && reveal.revealControlVisible
        reveal.reveal()
        let shown = reveal.clusterVisible && reveal.hideControlVisible
        reveal.idleTimeoutFired()
        let idleHides = !reveal.clusterVisible
        reveal.reveal()
        reveal.setPlacement(.right)
        out["autoHideReveal"] = hiddenFirst && shown && idleHides
            && reveal.clusterVisible && !reveal.revealControlVisible

        // Banner priority, raw queue (Android test shape).
        out["bannerPriority"] =
            MacWorldHudBannerQueue484.selectHighestPriority() == nil
            && MacWorldHudBannerQueue484.selectHighestPriority(
                mcpApprovalPending: true,
                lovenseConsentPending: true,
                renderFallbackVisible: true,
                autopilotActive: true,
                captureStatusVisible: true) == .mcpApproval
            && MacWorldHudBannerQueue484.selectHighestPriority(
                hudAdjustActive: true,
                diagnosticPickActive: true,
                mcpApprovalPending: true) == .hudAdjust
            && MacWorldHudBannerQueue484.selectHighestPriority(
                captureStatusVisible: true) == .captureStatus

        // Gated resolve: Zen suppresses all but MCP;
        // suppressed set retained in priority order.
        var zen = MacBannerInputs484()
        zen.zenMode = true
        zen.diagnosticPickMode = true
        zen.mcpApprovalsPending = true
        zen.captureStatus = "Saved"
        let zenSel = MacWorldHudBannerQueue484.resolve(zen)
        var busy = MacBannerInputs484()
        busy.mcpApprovalsPending = true
        busy.lovenseEnabled = true
        busy.lovensePromptsPending = true
        busy.autopilotRunning = true
        busy.captureStatus = "  "
        let busySel = MacWorldHudBannerQueue484.resolve(busy)
        out["bannerGating"] =
            zenSel.selected == .mcpApproval
            && zenSel.suppressed.isEmpty
            && busySel.selected == .mcpApproval
            && busySel.suppressed == [.lovenseConsent, .autopilot]

        // Minimap hides under any panel/pick/shared-media,
        // and under its own/RLVa gates.
        out["minimapAutoHide"] =
            MacMinimapVisibility484.showMinimap(
                camPanelExpanded: false, activeToolOpen: false,
                pickPresent: false, sharedMediaPresent: false,
                minimapVisible: true, rlvaCanShowMinimap: true)
            && !MacMinimapVisibility484.showMinimap(
                camPanelExpanded: true, activeToolOpen: false,
                pickPresent: false, sharedMediaPresent: false,
                minimapVisible: true, rlvaCanShowMinimap: true)
            && !MacMinimapVisibility484.showMinimap(
                camPanelExpanded: false, activeToolOpen: false,
                pickPresent: true, sharedMediaPresent: false,
                minimapVisible: true, rlvaCanShowMinimap: true)
            && !MacMinimapVisibility484.showMinimap(
                camPanelExpanded: false, activeToolOpen: false,
                pickPresent: false, sharedMediaPresent: false,
                minimapVisible: true, rlvaCanShowMinimap: false)

        // Daily grid: Inspect dev-only; ON labels.
        let daily = MacWorldToolHub484.dailyTools(
            MacDailyToolState484())
        let dailyDev = MacWorldToolHub484.dailyTools(
            MacDailyToolState484(developerMode: true))
        out["dailyTools"] =
            !daily.contains(.inspect)
            && dailyDev.contains(.inspect)
            && daily.first == .photo
            && daily.last == .teleportHistory
            && MacDailyTool484.poser.label(isOn: true) == "Poser · ON"
            && MacDailyTool484.photo.label(isOn: true) == "Photo"
            && MacWorldToolHub484.dailyColumns(windowWidth: 500) == 3
            && MacWorldToolHub484.dailyColumns(windowWidth: 900) == 4
            && MacWorldToolHub484.dailyColumns(windowWidth: 1400) == 6

        // Safety section omitted when nothing active;
        // conditional pills + labels + confirm rule.
        let none = MacSafetyToolState484()
        var some = MacSafetyToolState484()
        some.rlvaEnabled = true
        some.rlvaRestrictionCount = 3
        some.lovenseEnabled = true
        some.lovensePanicStopped = true
        some.mcpKillSwitchEngaged = true
        out["safetyTools"] =
            MacWorldToolHub484.safetyTools(none).isEmpty
            && MacWorldToolHub484.visibleCategories(safety: none)
                == [.inWorldDaily, .openInMore]
            && MacWorldToolHub484.safetyTools(some)
                == [.rlva, .lovense, .panicStop, .killSwitch]
            && some.rlvaLabel() == "RLVa (3)"
            && some.lovenseLabel() == "Lovense · Paused"
            && MacSafetyTool484.killSwitch.requiresConfirmation
            && !MacSafetyTool484.panicStop.requiresConfirmation
            && MacSafetyTool484.panicStop.maxActionsFromHud == 2

        // More deep links + MCP_CENTER alias.
        out["moreDestinations"] =
            MacMoreDestination484.routed(from: "GESTURES") == .gestures
            && MacMoreDestination484.routed(from: "MCP_CENTER")
                == .mcpAgent
            && MacMoreDestination484.routed(from: "NOPE") == nil
            && MacMoreDestination484.allCases.count == 4

        // Cam panel sections/hover/visibility.
        out["camPanel"] =
            MacCamPanel484.sections(hasBookmarks: false)
                == [.cameraMode, .anglePresets, .zoomAndPitch,
                    .hoverHeight]
            && MacCamPanel484.sections(hasBookmarks: true)
                .contains(.bookmarks)
            && MacCamPanel484.clampedHover(0.9) == 0.5
            && MacCamPanel484.clampedHover(-0.9) == -0.5
            && MacCamPanel484.hoverResetEnabled(0.01)
            && !MacCamPanel484.hoverResetEnabled(0.001)
            && MacCamPanel484.visible(
                zenMode: false, pickPresent: false, expanded: true)
            && !MacCamPanel484.visible(
                zenMode: true, pickPresent: false, expanded: true)
            && !MacCamPanel484.visible(
                zenMode: false, pickPresent: true, expanded: true)

        // Dedup: Quick Prefs keeps 4 sections, drops 6
        // duplicates; stand/camera-mode chips removed.
        out["dedup"] =
            MacQuickPrefsSection484.allCases.count == 4
            && MacHudDedup484.removedFromQuickPrefs.count == 6
            && MacHudDedup484.removedHudChips
                == ["standUpChip", "cameraModeChip"]
            && MacHudDedup484.keptStandControl == "standUpButton"
            && MacWorldHudSlot484.allCases.count == 4
            && MacHudEssential484.allCases == [.voice, .quick, .tools]

        return out
    }
}

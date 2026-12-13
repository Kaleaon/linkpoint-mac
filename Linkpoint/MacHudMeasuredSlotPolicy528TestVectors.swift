// Mirror cycle 528 pinned vectors — MacHudMeasuredSlotPolicy528.
// Origin PR #347 collision tests (360x780 / 390x844 / 412x915)
// re-expressed as narrow macOS window sizes. UNVERIFIED-ON-APPLE.

import Foundation

enum MacHudMeasuredSlotPolicy528Vectors {
    static func pinnedVectors528() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func eq(_ name: String, _ a: Double, _ b: Double) {
            check(name, abs(a - b) < 0.001)
        }
        let p = MacHudMeasuredSlotPolicy528.self

        // Thresholds: strict < at every boundary.
        check("narrow599", p.isNarrowWindow(width: 599))
        check("narrow600", !p.isNarrowWindow(width: 600))
        check("rows429", p.compactActionRows(width: 429))
        check("rows430", !p.compactActionRows(width: 430))
        check("chat419", p.compactChatBar(width: 419))
        check("chat420", !p.compactChatBar(width: 420))
        eq("minimapCompactW", p.minimapWidth(windowWidth: 419), 168)
        eq("minimapStdW", p.minimapWidth(windowWidth: 420), 196)
        eq("minimapCompactC", p.minimapCanvas(windowWidth: 360), 140)
        eq("minimapStdC", p.minimapCanvas(windowWidth: 800), 160)

        // Measured top-end padding replaces hardcoded 64.
        eq("endPadMin", p.topStartEndPadding(measuredTopEndWidth: 0), 64)
        eq("endPad56", p.topStartEndPadding(measuredTopEndWidth: 56), 64)
        eq("endPad176", p.topStartEndPadding(measuredTopEndWidth: 176), 184)

        // Banner-aware minimap clearance.
        eq("minimapNoBanner", p.minimapTopClearance(
            hudTopClearance: 66, measuredBannerHeight: 56,
            isNarrowWindow: true, bannerActive: false), 66)
        eq("minimapBanner", p.minimapTopClearance(
            hudTopClearance: 66, measuredBannerHeight: 56,
            isNarrowWindow: true, bannerActive: true), 130)
        eq("minimapBannerMin", p.minimapTopClearance(
            hudTopClearance: 66, measuredBannerHeight: 10,
            isNarrowWindow: true, bannerActive: true), 122)
        eq("minimapWideNoShift", p.minimapTopClearance(
            hudTopClearance: 66, measuredBannerHeight: 56,
            isNarrowWindow: false, bannerActive: true), 66)

        // Bottom-center Stand band.
        eq("standBandPad", p.bottomCenterBandBottomPadding(
            hudBottomClearance: 70, measuredMovementPadHeight: 168,
            measuredActionClusterHeight: 48, isNarrowWindow: true,
            bottomClustersVisible: true), 246)
        eq("standBandCluster", p.bottomCenterBandBottomPadding(
            hudBottomClearance: 70, measuredMovementPadHeight: 168,
            measuredActionClusterHeight: 264, isNarrowWindow: true,
            bottomClustersVisible: true), 342)
        eq("standBandWide", p.bottomCenterBandBottomPadding(
            hudBottomClearance: 70, measuredMovementPadHeight: 168,
            measuredActionClusterHeight: 264, isNarrowWindow: false,
            bottomClustersVisible: true), 70)
        eq("standBandHidden", p.bottomCenterBandBottomPadding(
            hudBottomClearance: 16, measuredMovementPadHeight: 168,
            measuredActionClusterHeight: 264, isNarrowWindow: true,
            bottomClustersVisible: false), 16)

        // Compact chat pill: >=180 at 360; origin discontinuity at
        // 420 (234 -> 172 when the wide chrome returns) pinned.
        eq("chat360", p.chatBarInputWidth(windowWidth: 360), 182)
        eq("chat390", p.chatBarInputWidth(windowWidth: 390), 212)
        eq("chat412", p.chatBarInputWidth(windowWidth: 412), 234)
        eq("chat420", p.chatBarInputWidth(windowWidth: 420), 172)
        eq("chat800", p.chatBarInputWidth(windowWidth: 800), 448)
        eq("chatCap", p.chatBarInputWidth(windowWidth: 1200), 448)
        eq("chatZero", p.chatBarInputWidth(windowWidth: 0), 0)

        // Top solver, 360 narrow + MCP + banner + minimap: no overlap.
        let top = MacHudSlotSolver528.solveTop(
            windowWidth: 360, mcpKillSwitchVisible: true,
            bannerActive: true, minimapVisible: true)
        eq("topEndLeft", top.topEnd.left, 184)
        eq("topEndRight", top.topEnd.right, 352)
        eq("topStartRight", top.topStart?.right ?? -1, 176)
        eq("topGap", top.topStart?.horizontalGap(
            toRightward: top.topEnd) ?? -1, 8)
        check("topNoOverlap",
              !(top.topStart?.overlaps(top.topEnd) ?? true))
        eq("bannerTop", top.banner?.top ?? -1, 66)
        eq("bannerBottom", top.banner?.bottom ?? -1, 122)
        eq("minimapTop", top.minimap?.top ?? -1, 130)
        eq("minimapLeft", top.minimap?.left ?? -1, 182)
        eq("minimapW", top.minimap?.width ?? -1, 168)
        check("bannerMinimapNoOverlap",
              !(top.banner?.overlaps(top.minimap
                ?? MacHudRect528(left: 0, top: 0, right: 0, bottom: 0))
                ?? true))
        // Zen: no topStart/minimap, mute+bell+zen in topEnd.
        let zen = MacHudSlotSolver528.solveTop(
            windowWidth: 800, zenMode: true, minimapVisible: true)
        check("zenNoStart", zen.topStart == nil && zen.minimap == nil)
        eq("zenTopEndW", zen.topEnd.width, 160)
        // Wide minimap standard size, no banner shift at >=600.
        let wide = MacHudSlotSolver528.solveTop(
            windowWidth: 800, bannerActive: true, minimapVisible: true)
        eq("wideMinimapW", wide.minimap?.width ?? -1, 196)
        eq("wideMinimapTop", wide.minimap?.top ?? -1, 66)

        // Bottom solver across origin viewports, both placements.
        for (w, h) in [(360.0, 780.0), (390.0, 844.0), (412.0, 915.0)] {
            for placement in [MacHudPlacement528.left, .right, .autoHide] {
                let b = MacHudSlotSolver528.solveBottom(
                    windowWidth: w, windowHeight: h,
                    placement: placement, isSeated: true,
                    hasWornHud: true, hudAdjustActive: true)
                check("bottomNoOverlap\(Int(w))\(placement)",
                      !b.movementPad.overlaps(b.actionCluster))
                check("standClear\(Int(w))\(placement)",
                      !(b.standButton?.overlaps(b.movementPad) ?? true)
                      && !(b.standButton?.overlaps(b.actionCluster) ?? true))
                check("chatClear\(Int(w))\(placement)",
                      !(b.chatBar?.overlaps(b.movementPad) ?? true))
            }
        }
        let seated = MacHudSlotSolver528.solveBottom(
            windowWidth: 360, windowHeight: 780, isSeated: true,
            hasWornHud: true, hudAdjustActive: true)
        check("compactRows", seated.compactActionRows)
        eq("clusterH", seated.actionCluster.height, 264)
        eq("clusterW", seated.actionCluster.width, 166)
        eq("standPadding", seated.standBottomPadding, 342)
        eq("standBottom", seated.standButton?.bottom ?? -1, 438)
        eq("standLeft", seated.standButton?.left ?? -1, 116)
        // Auto-hide unrevealed pad collapses to 48x48; dpad 152x208.
        let hidden = MacHudSlotSolver528.solveBottom(
            windowWidth: 360, windowHeight: 780, placement: .autoHide,
            movementPadRevealed: false)
        eq("autoHidePadW", hidden.movementPad.width, 48)
        eq("autoHidePadH", hidden.movementPad.height, 48)
        let dpad = MacHudSlotSolver528.solveBottom(
            windowWidth: 800, windowHeight: 600, useDpad: true)
        eq("dpadW", dpad.movementPad.width, 152)
        eq("dpadH", dpad.movementPad.height, 208)
        check("wideRows", !dpad.compactActionRows)
        eq("wideClusterW", dpad.actionCluster.width, 228)
        eq("wideClusterH", dpad.actionCluster.height, 102)
        // No chat bar: bottom clearance drops 70 -> 16.
        let noChat = MacHudSlotSolver528.solveBottom(
            windowWidth: 360, windowHeight: 780, chatBarVisible: false)
        check("noChatNil", noChat.chatBar == nil)
        eq("noChatPadBottom", noChat.movementPad.bottom, 764)

        // Coverage guardrail helper.
        eq("coverage360",
           MacHudSlotSolver528.defaultChromeCoverageFraction(
               windowWidth: 360, windowHeight: 780), 0.16876)
        check("coverageUnder15At412",
              MacHudSlotSolver528.defaultChromeCoverageFraction(
                  windowWidth: 412, windowHeight: 915) < 0.15)
        eq("coverageZero",
           MacHudSlotSolver528.defaultChromeCoverageFraction(
               windowWidth: 0, windowHeight: 780), 1)
        return failures
    }
}

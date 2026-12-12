import Foundation

// Mirror cycle 468 (macOS) pinned vectors: Android PR #122
// feature 6e710471 — ShellChromeState/shell-slot contract
// and single-skeleton ThemedToolPanel token table, as
// translated in MacShellChromePolicy.swift. The close-size,
// spine, divider, badge, top-strip and subtitle-placement
// checks mirror ThemedToolPanelStyleTest.kt exactly across
// all 17 packs (Android also ran the 56x17 palette matrix;
// palettes do not change these tokens, so 17-pack coverage
// is the macOS equivalent). First Xcode run must execute
// pinnedVectors468(); UNVERIFIED-ON-APPLE.

public enum MacShellChromePolicyTestVectors468 {
    public static func pinnedVectors468() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // State + wide breakpoint (Root.kt:76, 680dp).
        check("wideBreakpoint",
              MacShellChromeState468.wideBreakpoint == 680
              && MacShellChromeState468.isWide(windowWidth: 680)
              && !MacShellChromeState468.isWide(windowWidth: 679))
        var state = MacShellChromeState468(
            title: "Linkpoint", subtitle: "Resident",
            balance: "L$1", selectedTab: .world, isWide: true)
        check("headerSubtitle", state.headerSubtitle == "Resident")
        state.subtitle = "   "
        check("headerSubtitleBlank", state.headerSubtitle == nil)
        check("actions",
              MacShellChromeAction468.selectTab(.chat)
                  != MacShellChromeAction468.openBalance
              && MacShellHeaderAction468.allCases
                  == [.balancePill, .notificationBell,
                      .appearance, .accountHub])

        // Dispatch: 17 shells, bijective with MacNavChrome.
        check("shellCount", MacShellKind468.allCases.count == 17
              && MacNavChrome.allCases.count == 17
              && MacLayoutPacks.all.count == 17)
        check("shellBijection",
              Set(MacShellKind468.allCases.map { $0.navChrome.rawValue })
                  .count == 17
              && MacShellKind468.allCases.allSatisfy {
                  MacShellKind468.shell(for: $0.navChrome) == $0 })

        // Scaffold bottom-bar rule (IME term dropped on macOS).
        let scaffold = MacShellScaffoldRules468()
        check("bottomBarWide",
              !scaffold.bottomBarVisible(hasBottomBar: true, isWide: true)
              && scaffold.bottomBarVisible(hasBottomBar: true, isWide: false)
              && !scaffold.bottomBarVisible(hasBottomBar: false, isWide: false))
        check("bottomBarKeepOnWide",
              MacShellScaffoldRules468(hideBottomBarOnWide: false)
                  .bottomBarVisible(hasBottomBar: true, isWide: true))

        // Nav-tab item: 48 floor, nav_tab_<tab> identifiers.
        let tabRules = MacNavTabItemRules468()
        check("navTab",
              tabRules.minWidth == 48 && tabRules.minHeight == 48
              && tabRules.identifier(for: .chat) == "nav_tab_chat"
              && tabRules.identifier(for: .world) == "nav_tab_world"
              && tabRules.isSelected(tab: .world, state: state)
              && !tabRules.isSelected(tab: .chat, state: state)
              && MacDesignPackTab.allCases.count == 6)

        // Panel tokens across all 17 packs — Android test parity.
        let beveled: Set<MacNavChrome> = [.winampClassic, .win95Classic]
        let icon18: Set<MacNavChrome> = [
            .lcarsSplitFrame, .bottomTerminal, .pipBoy, .leftRail,
            .compactDock, .stargateCommand, .macAqua,
        ]
        for pack in MacLayoutPacks.all {
            let style = macPanelChromeStyle468(pack: pack)
            let key = pack.key
            if beveled.contains(pack.navChrome) {
                check("closeBeveled-\(key)",
                      style.closeStyle == .beveledSquare
                      && style.closeIconSize == 13)
            } else if icon18.contains(pack.navChrome) {
                check("close18-\(key)",
                      style.closeStyle == .iconButton
                      && style.closeIconSize == 18)
            } else {
                check("closeDefault-\(key)",
                      style.closeStyle == .iconButton
                      && style.closeIconSize == nil
                      && style.effectiveCloseIconSize == 24)
            }

            let spine: MacPanelSpine468 =
                pack.navChrome == .lcarsSplitFrame ? .lcarsElbow
                : (pack.navChrome == .leftRail ? .artDecoRule : .none)
            check("spine-\(key)", style.spine == spine)

            let divider: MacPanelDivider468 =
                pack.navChrome == .bottomEditorial ? .doubleEditorial
                : ([.lcarsSplitFrame, .topPivot, .win95Classic]
                    .contains(pack.navChrome) ? .none : .single)
            check("divider-\(key)", style.divider == divider)

            let badge: MacPanelLeadingBadge468
            switch pack.navChrome {
            case .orbitalHud: badge = .orbitalDot
            case .stargateCommand: badge = .stargateChevron
            case .winampClassic: badge = .winampBar
            case .macAqua: badge = .macAquaTrafficLights
            case .m3Expressive: badge = .m3Pill
            case .pspXmb: badge = .pspDot
            default: badge = .none
            }
            check("badge-\(key)", style.leadingBadge == badge)

            let strip: CGFloat = pack.navChrome == .topPivot ? 4
                : (pack.navChrome == .pipBoy ? 2 : 0)
            check("topStrip-\(key)", style.topStripHeight == strip)

            let placement: MacPanelSubtitlePlacement468 =
                [.lcarsSplitFrame, .bottomTerminal, .pipBoy,
                 .winampClassic].contains(pack.navChrome)
                ? .belowHeader : .inHeader
            check("subtitlePlacement-\(key)",
                  style.subtitlePlacement == placement)
        }

        // Spot tokens: shapes, containers, borders, elevation.
        func style(_ chrome: MacNavChrome) -> MacPanelChromeStyle468 {
            let pack = MacLayoutPacks.all.first {
                $0.navChrome == chrome
            } ?? MacLayoutPacks.all[0]
            return macPanelChromeStyle468(pack: pack)
        }
        let lcars = style(.lcarsSplitFrame)
        check("lcarsShape", lcars.cornerTopLeading == 24
              && lcars.cornerTopTrailing == 10
              && lcars.containerSlot == .black
              && lcars.containerAlpha == 0.94
              && lcars.borderWidth == nil
              && lcars.formatTitle("chat") == "CHAT"
              && lcars.formatSubtitle("log") == "LOG")
        let terminal = style(.bottomTerminal)
        check("terminal", terminal.cornerTopLeading == 2
              && terminal.borderWidth == 1
              && terminal.borderAlpha == 0.7
              && terminal.formatTitle("chat") == "[ CHAT ]"
              && terminal.formatSubtitle("log") == "// log")
        check("stargateChamfer", style(.stargateCommand).chamfer == 8
              && style(.stargateCommand).dividerThickness == 1.25)
        check("liquidGlass", style(.liquidGlass).containerSlot == .transparent
              && style(.liquidGlass).borderWidth == nil)
        check("elevated",
              [.bottomDock, .orbitalHud, .frutigerAero, .macAqua,
               .m3Expressive].allSatisfy { style($0).elevatedChrome }
              && !style(.leftRail).elevatedChrome
              && !style(.win95Classic).elevatedChrome)
        check("win95", style(.win95Classic).outerPadding == 3
              && style(.win95Classic).subtitleSingleLine
              && style(.win95Classic).headerColorRule == .accentFill)
        check("macAqua", style(.macAqua).useMacAquaPinstripeHeader
              && style(.macAqua).cornerTopLeading == 14
              && style(.macAqua).subtitleSingleLine)
        check("metro", style(.topPivot).formatTitle("Chat") == "chat"
              && style(.topPivot).titleKind == .headlineSmallLight
              && style(.topPivot).cornerTopLeading == 0)
        check("leftRailTitle",
              style(.leftRail).formatTitle("chat") == "◆ CHAT")

        // Single-skeleton contract + spine/badge geometry.
        check("skeleton", MacPanelChromeStyle468.surfaceCount == 1
              && MacPanelChromeStyle468.closeButtonCount == 1
              && MacPanelChromeStyle468.closeIdentifier
                  == "tool_panel_close"
              && MacPanelChromeStyle468.closeMinTarget == 48
              && MacPanelChromeStyle468.beveledFaceSize == 22
              && MacPanelChromeStyle468.beveledThickness == 1.5)
        check("spineGeometry",
              MacPanelSpineGeometry468.geometry(for: .none) == nil
              && MacPanelSpineGeometry468.geometry(for: .lcarsElbow)?.width
                  == 14
              && MacPanelSpineGeometry468.geometry(for: .artDecoRule)?.width
                  == 3)
        check("badgeGeometry",
              MacPanelBadgeGeometry468.geometry(for: .none) == nil
              && MacPanelBadgeGeometry468.geometry(
                    for: .macAquaTrafficLights) == nil
              && MacPanelBadgeGeometry468.geometry(for: .m3Pill)?
                    .trailingSpacer == 10
              && MacPanelBadgeGeometry468.geometry(for: .winampBar)?.alpha
                  == 0.7)

        return failures
    }
}

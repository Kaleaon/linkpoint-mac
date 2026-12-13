// Mirror cycle 528 — measured HUD layout slots, macOS leg.
// Origin: Android PR #347 (merge 0b6df8fa), WorldHudCoordinator.kt
// additions (+378) + WorldChatBar compact pill + WorldMinimapOverlay
// compact sizing + WorldScreen measured slots. Existing macOS
// MacHudSlotCoordinator (cycle 472) has topClearance/overlay state
// only; this policy adds the PR #347 measured-slot geometry.
// macOS parameters: resizable multi-window desktop, mouse+keyboard,
// menu bar. "Compact phone" thresholds are translated to narrow
// window widths (a small/secondary window), never copied as phone
// form-factor logic; no iOS shell/settings. Points == origin dp.
// Policy only — live SwiftUI wiring is catch-up. UNVERIFIED-ON-APPLE.

import Foundation

enum MacHudMeasuredSlotPolicy528 {
    static let verticalGutter: Double = 8
    static let horizontalGutter: Double = 8
    static let minTopBarHeight: Double = 58
    static let minTopEndWidth: Double = 56
    static let minTopBannerHeight: Double = 48
    /// Narrow-window thresholds (origin compact-phone widths).
    static let narrowWindowMaxWidth: Double = 600
    static let narrowActionStackMaxWidth: Double = 430
    static let compactMinimapMaxWidth: Double = 420
    static let compactChatBarMaxWidth: Double = 420
    static let minimapCompactWidth: Double = 168
    static let minimapStandardWidth: Double = 196
    static let minimapCompactCanvas: Double = 140
    static let minimapStandardCanvas: Double = 160

    static func isNarrowWindow(width: Double) -> Bool {
        width < narrowWindowMaxWidth
    }
    static func compactActionRows(width: Double) -> Bool {
        width < narrowActionStackMaxWidth
    }
    static func compactChatBar(width: Double) -> Bool {
        width < compactChatBarMaxWidth
    }
    static func minimapWidth(windowWidth: Double) -> Double {
        windowWidth < compactMinimapMaxWidth
            ? minimapCompactWidth : minimapStandardWidth
    }
    static func minimapCanvas(windowWidth: Double) -> Double {
        windowWidth < compactMinimapMaxWidth
            ? minimapCompactCanvas : minimapStandardCanvas
    }

    /// Trailing padding reserving the measured top-end row
    /// (origin computeHudTopStartEndPadding: max(measured,56)+8,
    /// replacing the hardcoded 64).
    static func topStartEndPadding(measuredTopEndWidth: Double) -> Double {
        max(measuredTopEndWidth, minTopEndWidth) + horizontalGutter
    }

    /// Minimap top offset: in a narrow window with an active
    /// top-center banner, shift below banner height (min 48) + 8.
    static func minimapTopClearance(
        hudTopClearance: Double, measuredBannerHeight: Double,
        isNarrowWindow: Bool, bannerActive: Bool
    ) -> Double {
        if isNarrowWindow && bannerActive {
            return hudTopClearance
                + max(measuredBannerHeight, minTopBannerHeight)
                + verticalGutter
        }
        return hudTopClearance
    }

    /// Bottom-center band (seated Stand) padding: above the taller
    /// of movement pad / action cluster + 8 in a narrow window.
    static func bottomCenterBandBottomPadding(
        hudBottomClearance: Double, measuredMovementPadHeight: Double,
        measuredActionClusterHeight: Double, isNarrowWindow: Bool,
        bottomClustersVisible: Bool, minClusterHeight: Double = 0
    ) -> Double {
        if isNarrowWindow && bottomClustersVisible {
            let cluster = max(measuredMovementPadHeight,
                              measuredActionClusterHeight, minClusterHeight)
            return hudBottomClearance + cluster + verticalGutter
        }
        return hudBottomClearance
    }

    /// Chat input width. Below 420 the range toggle + channel label
    /// combine into one 48pt stacked pill, leaving 182pt at 360.
    static func chatBarInputWidth(windowWidth: Double) -> Double {
        let barWidth = min(max(windowWidth - 16, 0), 680)
        let fixedChrome: Double
        if compactChatBar(width: windowWidth) {
            fixedChrome = 8 + 2 * 3 + 48 + 48 + 48 + 4
        } else {
            fixedChrome = 8 + 2 * 3 + 48 + 62 + 46 + 6 + 48 + 8
        }
        return max(barWidth - fixedChrome, 0)
    }
}

struct MacHudRect528: Equatable {
    var left: Double
    var top: Double
    var right: Double
    var bottom: Double
    var width: Double { max(right - left, 0) }
    var height: Double { max(bottom - top, 0) }
    func overlaps(_ other: MacHudRect528) -> Bool {
        left < other.right && right > other.left
            && top < other.bottom && bottom > other.top
    }
    func verticalGap(toBelow below: MacHudRect528) -> Double {
        below.top - bottom
    }
    func horizontalGap(toRightward r: MacHudRect528) -> Double {
        r.left - right
    }
}

enum MacHudPlacement528 { case left, right, autoHide }

struct MacHudTopGeometry528 {
    var topStart: MacHudRect528?
    var topEnd: MacHudRect528
    var banner: MacHudRect528?
    var minimap: MacHudRect528?
}

struct MacHudBottomGeometry528 {
    var movementPad: MacHudRect528
    var actionCluster: MacHudRect528
    var standButton: MacHudRect528?
    var chatBar: MacHudRect528?
    var standBottomPadding: Double
    var compactActionRows: Bool
}

enum MacHudSlotSolver528 {
    /// Top region: top-start essentials, top-end controls
    /// (MCP kill switch / mute / bell / zen), banner, minimap.
    /// Note: origin feeds footprint (content+edge 8) into
    /// topStartEndPadding, so the realised topStart/topEnd gap
    /// is 16, not the nominal 8 gutter — pinned, not "fixed".
    static func solveTop(
        windowWidth: Double, zenMode: Bool = false,
        mcpKillSwitchVisible: Bool = false,
        mcpKillSwitchWidth: Double = 112,
        topStartContentHeight: Double = 48,
        bannerActive: Bool = false, bannerHeight: Double = 56,
        minimapVisible: Bool = false
    ) -> MacHudTopGeometry528 {
        let p = MacHudMeasuredSlotPolicy528.self
        let edge: Double = 8
        var widths: [Double] = []
        if mcpKillSwitchVisible { widths.append(mcpKillSwitchWidth) }
        if zenMode { widths.append(contentsOf: [48, 48]) }
        widths.append(48)
        let topEndWidth = widths.reduce(0, +)
            + Double(max(widths.count - 1, 0)) * 8
        let topEnd = MacHudRect528(
            left: max(windowWidth - edge - topEndWidth, 0), top: edge,
            right: windowWidth - edge, bottom: edge + 48)
        let endPadding = p.topStartEndPadding(
            measuredTopEndWidth: topEndWidth + edge)
        let topStart: MacHudRect528? = zenMode ? nil : MacHudRect528(
            left: edge, top: edge,
            right: max(windowWidth - endPadding, edge),
            bottom: edge + topStartContentHeight)
        let measuredTop = zenMode ? 0 : edge + topStartContentHeight
        let clearance = max(measuredTop, p.minTopBarHeight)
            + p.verticalGutter
        var banner: MacHudRect528?
        if bannerActive {
            let w = min(max(windowWidth - 24, 0), 460)
            let left = max((windowWidth - w) * 0.5, 12)
            banner = MacHudRect528(
                left: left, top: clearance, right: left + w,
                bottom: clearance
                    + max(bannerHeight, p.minTopBannerHeight))
        }
        var minimap: MacHudRect528?
        if minimapVisible && !zenMode {
            let compact = windowWidth < p.compactMinimapMaxWidth
            let w = p.minimapWidth(windowWidth: windowWidth)
            let h: Double = compact ? 236 : 256
            let top = p.minimapTopClearance(
                hudTopClearance: clearance,
                measuredBannerHeight: bannerActive ? bannerHeight : 0,
                isNarrowWindow: p.isNarrowWindow(width: windowWidth),
                bannerActive: bannerActive)
            let right = windowWidth - 10
            minimap = MacHudRect528(
                left: max(right - w, 0), top: top,
                right: right, bottom: top + h)
        }
        return MacHudTopGeometry528(
            topStart: topStart, topEnd: topEnd,
            banner: banner, minimap: minimap)
    }

    /// Bottom region: movement pad, opposing action cluster,
    /// seated Stand band, chat bar. On macOS the pad/cluster are
    /// pointer/keyboard affordances in a narrow window; geometry
    /// and row-stacking thresholds carry over unchanged.
    static func solveBottom(
        windowWidth: Double, windowHeight: Double,
        placement: MacHudPlacement528 = .left, useDpad: Bool = false,
        movementPadRevealed: Bool = true, isSeated: Bool = false,
        isFlying: Bool = false, hasWornHud: Bool = false,
        hudAdjustActive: Bool = false, chatBarVisible: Bool = true
    ) -> MacHudBottomGeometry528 {
        let p = MacHudMeasuredSlotPolicy528.self
        let narrow = p.isNarrowWindow(width: windowWidth)
        let compactRows = p.compactActionRows(width: windowWidth)
        let padAtStart = placement != .right
        let autoHide = placement == .autoHide
        let edge: Double = 12
        let bottomClearance: Double = chatBarVisible ? 70 : 16
        let bottomY = windowHeight - bottomClearance
        var chatBar: MacHudRect528?
        if chatBarVisible {
            let w = min(max(windowWidth - 16, 0), 680)
            let left = (windowWidth - w) * 0.5
            chatBar = MacHudRect528(
                left: left, top: windowHeight - 58,
                right: left + w, bottom: windowHeight - 6)
        }
        let joystick: Double = narrow ? 112 : 136
        let padW: Double
        let padH: Double
        if autoHide && !movementPadRevealed {
            padW = 48; padH = 48
        } else if useDpad {
            padW = 152; padH = 208
        } else {
            padW = joystick; padH = 48 + 8 + joystick
        }
        let actionW: Double
        let actionH: Double
        if compactRows {
            var rows = 1
            if (!isSeated && !isFlying) || hasWornHud { rows += 1 }
            if !isSeated { rows += 1 }
            if hasWornHud {
                rows += 1
                if hudAdjustActive { rows += 2 }
            }
            if hasWornHud && hudAdjustActive {
                actionW = 166
            } else if !isSeated {
                actionW = 158
            } else if hasWornHud {
                actionW = 162
            } else {
                actionW = 156
            }
            actionH = Double(rows) * 48 + Double(max(rows - 1, 0)) * 6
        } else {
            var rows = 1
            if !isSeated { rows += 1 }
            if hasWornHud { rows += 1 }
            if hasWornHud {
                actionW = 312
            } else if !isSeated && !isFlying {
                actionW = 228
            } else {
                actionW = 160
            }
            actionH = Double(rows) * 48 + Double(max(rows - 1, 0)) * 6
        }
        let pad = padAtStart
            ? MacHudRect528(left: edge, top: bottomY - padH,
                            right: edge + padW, bottom: bottomY)
            : MacHudRect528(left: windowWidth - edge - padW,
                            top: bottomY - padH,
                            right: windowWidth - edge, bottom: bottomY)
        let cluster = padAtStart
            ? MacHudRect528(left: windowWidth - edge - actionW,
                            top: bottomY - actionH,
                            right: windowWidth - edge, bottom: bottomY)
            : MacHudRect528(left: edge, top: bottomY - actionH,
                            right: edge + actionW, bottom: bottomY)
        let standPadding = p.bottomCenterBandBottomPadding(
            hudBottomClearance: bottomClearance,
            measuredMovementPadHeight: padH,
            measuredActionClusterHeight: actionH,
            isNarrowWindow: narrow, bottomClustersVisible: true)
        var stand: MacHudRect528?
        if isSeated {
            let left = (windowWidth - 128) * 0.5
            let bottom = windowHeight - standPadding
            stand = MacHudRect528(left: left, top: bottom - 48,
                                  right: left + 128, bottom: bottom)
        }
        return MacHudBottomGeometry528(
            movementPad: pad, actionCluster: cluster,
            standButton: stand, chatBar: chatBar,
            standBottomPadding: standPadding,
            compactActionRows: compactRows)
    }

    /// Default chrome coverage fraction (origin guardrail helper;
    /// <=0 viewport returns 1). macOS: narrow-window estimate only.
    static func defaultChromeCoverageFraction(
        windowWidth: Double, windowHeight: Double
    ) -> Double {
        if windowWidth <= 0 || windowHeight <= 0 { return 1 }
        let joystick: Double = windowWidth < 600 ? 112 : 136
        let radius = joystick * 0.5
        let area = 210.0 * 48 + 48 * 48
            + Double.pi * radius * radius + 48 * 48 + 132 * 48
            + min(max(windowWidth - 16, 0), 680) * 48
        return min(max(area / (windowWidth * windowHeight), 0), 1)
    }
}

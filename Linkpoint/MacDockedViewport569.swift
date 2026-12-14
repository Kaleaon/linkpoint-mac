// Linkpoint for macOS — unified docked viewport host contract
// (mirror cycle 569).
//
// Origin: Android PR #531, merge
// 4f85235d83c64093a18c471a0380b25972631563 (head 8f945567,
// base e00c5c5b, 23f +1273/-777): QuickPrefs and Camera
// Controls promoted into one non-modal draggable docked
// viewport host, three detents (peek header / compact 36% /
// expanded 56%), velocity-aware snap, tap-to-cycle handle with
// detent dots and TalkBack descriptions, header chevrons kept
// in sync with the peek detent across live-preview panels,
// viewport-proportional action-sheet height cap, non-visual
// tools (tools menu, voice mixer, RLVA audit, Lovense)
// staying modal sheets. AO docks too (cycle 573 alignment:
// Android head classifies AO as DOCKED_VIEWPORT in
// WorldScreen — the #531 PR body's modal claim was stale,
// reconciled cycle 570; iOS/Linux moved cycle 572). Not already on macOS: DockedSessionWindow
// is the panel-home/layout store and DockedLocalChatView the
// chat dock; neither carries a detent/snap host contract, and
// the remote tree has no MacDockedViewport569. #540
// transactions/offline/routes remainder stays owed, not folded in.
//
// macOS translation (native-feeling desktop dock, never a copy
// of Android/iOS): the dock is a bottom inspector strip inside
// each resizable window, resized by dragging its divider with
// the mouse (pointer velocity in points/sec, not pixels),
// double-clicking the divider cycles detents, and the header
// chevron, View menu (Docked Panel > Peek/Compact/Expanded,
// Command-Option-1/2/3, Toggle Peek Command-Option-0) and
// VoiceOver adjustable actions all drive the one per-window
// state — multi-window means each window keeps its own tool,
// detent and last-non-peek detent, persisted per window in the
// sandbox container; no window's dock resizes another's. The
// 3D viewport above the dock stays live and un-dimmed (no
// scrim, no sheet), camera orbit continues while tweaking.
// Modal tools present as sheets on the key window. Reduce
// Motion disables the snap animation. No touch targets, dp,
// bottom sheets, navigation-bar or IME padding.
//
// Origin defects NOT copied:
//  1. Detent floors could exceed the viewport: expanded was
//     max(56%, 240dp) and the unknown-height fallback 420dp,
//     so a short window was covered entirely. Here every
//     height is clamped to leave a minimum live viewport
//     strip, and unknown height yields peek, never a guess
//     larger than the window.
//  2. NaN/infinite heights and velocities fell through the
//     comparisons to EXPANDED. Here non-finite input is
//     rejected to a typed safe result (peek / no snap).
//  3. Fling threshold was 600 px/sec — density-dependent, so
//     the same gesture snapped differently per display. Here
//     velocity is points/sec at one fixed threshold.
//  4. Tap cycle jumped peek -> expanded, skipping compact.
//     Here double-click steps peek -> compact -> expanded ->
//     peek, so no detent is unreachable by cycling.
//  5. One shared detent/last-non-peek across tools meant
//     switching panels inherited the previous panel's height
//     and peek-restore target. Here state is per window AND
//     remembers each tool's own last non-peek detent.
//  6. Action-sheet cap shared defect 1 (240dp floor / 420dp
//     fallback over short windows). Here the popover cap is
//     clamped to the window with the same viewport strip kept.

import Foundation

public enum MacDockTool569: String, CaseIterable, Equatable {
    case quickPrefs, cameraControls, phototools, eepEditor
    case poser, bodyShape, buildStudio
    case toolsMenu, ao, voiceMixer, rlvaAudit, lovenseControl
    case places, actionSheet

    /// Live-preview tools dock non-modally over the live
    /// viewport (PR #531 promotion of QuickPrefs + Camera;
    /// AO added cycle 573 — see MacAoDocked573).
    public var isDockedLivePreview: Bool {
        switch self {
        case .quickPrefs, .cameraControls, .phototools,
             .eepEditor, .poser, .bodyShape, .buildStudio, .ao:
            return true
        case .toolsMenu, .voiceMixer, .rlvaAudit,
             .lovenseControl, .places, .actionSheet:
            return false
        }
    }
    /// Non-visual tools stay modal (sheet on the key window).
    public var isModalSheet: Bool { !isDockedLivePreview }
}

public enum MacDockDetent569: String, CaseIterable, Equatable {
    case peek, compact, expanded
    public var accessibilityValue: String {
        switch self {
        case .peek: return "Peek header"
        case .compact: return "Compact height"
        case .expanded: return "Expanded height"
        }
    }
    /// Header chevron: collapse affordance unless already peek.
    public var chevronPointsDown: Bool { self != .peek }
}

public enum MacDockedViewport569 {
    public static let compactFraction = 0.36
    public static let expandedFraction = 0.56
    public static let peekHeight = 44.0        // header strip, pt
    public static let minCompactHeight = 180.0
    public static let minExpandedHeight = 240.0
    /// Live viewport strip always left above the dock (defect 1).
    public static let minViewportStrip = 160.0
    /// Points/sec, display-independent (defect 3).
    public static let flingThresholdPtPerSec = 500.0
    public static let dividerHitHeight = 12.0  // mouse grab strip
    public static let persistenceKeyPrefix = "mac_dock569_"
    public static let reduceMotionDisablesSnapAnimation = true
    public static let dockDimsViewport = false

    static func usable(_ h: Double) -> Bool { h.isFinite && h > 0 }

    /// Height for a detent in a window content height (pt).
    /// Unknown/non-finite height -> peek (defects 1+2); floors
    /// never cover the minimum viewport strip.
    public static func height(for detent: MacDockDetent569,
                              windowHeight: Double) -> Double {
        guard usable(windowHeight) else { return peekHeight }
        let cap = max(peekHeight, windowHeight - minViewportStrip)
        // Whole points: avoids float dust (800 * 0.36 != 288).
        let expanded = min(cap, max(minExpandedHeight,
                                    (windowHeight * expandedFraction).rounded()))
        let compact = min(expanded, max(minCompactHeight,
                                        (windowHeight * compactFraction).rounded()))
        switch detent {
        case .peek: return min(peekHeight, compact)
        case .compact: return compact
        case .expanded: return expanded
        }
    }

    /// Snap after a divider drag. Negative velocity = dragging
    /// up (expanding). Non-finite input -> nil, no snap (2).
    public static func resolveSnap(currentHeight: Double,
                                   velocityPtPerSec: Double,
                                   windowHeight: Double)
        -> MacDockDetent569? {
        guard usable(windowHeight), currentHeight.isFinite,
              velocityPtPerSec.isFinite else { return nil }
        let peekH = height(for: .peek, windowHeight: windowHeight)
        let compactH = height(for: .compact, windowHeight: windowHeight)
        let expandedH = height(for: .expanded, windowHeight: windowHeight)
        let h = currentHeight
        if velocityPtPerSec <= -flingThresholdPtPerSec {
            return h < (peekH + compactH) / 2 ? .compact : .expanded
        }
        if velocityPtPerSec >= flingThresholdPtPerSec {
            return h > (compactH + expandedH) / 2 ? .compact : .peek
        }
        if h < (peekH + compactH) / 2 { return .peek }
        if h < (compactH + expandedH) / 2 { return .compact }
        return .expanded
    }

    /// Double-click divider cycle; no detent skipped (defect 4).
    public static func nextCycle(_ d: MacDockDetent569)
        -> MacDockDetent569 {
        switch d {
        case .peek: return .compact
        case .compact: return .expanded
        case .expanded: return .peek
        }
    }

    /// VoiceOver adjustable / arrow-key step, clamped at ends.
    public static func stepped(_ d: MacDockDetent569, by delta: Int)
        -> MacDockDetent569 {
        let all = MacDockDetent569.allCases
        let i = all.firstIndex(of: d) ?? 0
        return all[min(all.count - 1, max(0, i + delta))]
    }

    /// Popover/action-list max height: 56% cap, clamped so a
    /// short window keeps its viewport strip (defect 6).
    public static func actionPopoverMaxHeight(windowHeight: Double)
        -> Double {
        guard usable(windowHeight) else { return peekHeight }
        return height(for: .expanded, windowHeight: windowHeight)
    }

    public static func dividerAccessibilityLabel(tool: MacDockTool569)
        -> String { "Resize docked \(tool.rawValue) panel" }

    /// View-menu shortcut per detent (menu-bar parameters).
    public static func menuShortcut(for d: MacDockDetent569) -> String {
        switch d {
        case .peek: return "Command-Option-1"
        case .compact: return "Command-Option-2"
        case .expanded: return "Command-Option-3"
        }
    }
}

/// Per-window dock state (defect 5): tool, detent, and each
/// tool's own last non-peek detent for peek-restore.
public struct MacDockWindowState569: Equatable {
    public var tool: MacDockTool569?
    public var detent: MacDockDetent569 = .compact
    public var lastNonPeekByTool: [MacDockTool569: MacDockDetent569] = [:]
    public init() {}

    public mutating func open(_ tool: MacDockTool569) {
        self.tool = tool
        if tool.isDockedLivePreview {
            detent = lastNonPeekByTool[tool] ?? .compact
        }
    }
    public mutating func close() { tool = nil }
    public mutating func setDetent(_ d: MacDockDetent569) {
        detent = d
        if d != .peek, let tool, tool.isDockedLivePreview {
            lastNonPeekByTool[tool] = d
        }
    }
    /// Header chevron / Command-Option-0: peek <-> this tool's
    /// own last non-peek (compact if none recorded).
    public mutating func togglePeek() {
        if detent == .peek {
            let restore = tool.flatMap { lastNonPeekByTool[$0] }
            setDetent(restore ?? .compact)
        } else {
            setDetent(.peek)
        }
    }
    /// Escape order: dock collapses to peek first, then closes;
    /// modal sheets are dismissed by the sheet itself.
    public mutating func escape() -> Bool {
        guard let tool, tool.isDockedLivePreview else { return false }
        if detent != .peek { setDetent(.peek) } else { close() }
        return true
    }
    /// Sandbox persistence value per window id; unknown raw
    /// values decode to nil, never a guessed detent.
    public func persistedValue(windowID: String) -> [String: String] {
        var out = ["detent": detent.rawValue]
        if let tool { out["tool"] = tool.rawValue }
        for (t, d) in lastNonPeekByTool { out["last_\(t.rawValue)"] = d.rawValue }
        _ = windowID
        return out
    }
    public static func restore(from raw: [String: String])
        -> MacDockWindowState569? {
        guard let d = raw["detent"].flatMap(MacDockDetent569.init(rawValue:))
        else { return nil }
        var s = MacDockWindowState569()
        s.detent = d
        if let t = raw["tool"] { s.tool = MacDockTool569(rawValue: t) }
        for tool in MacDockTool569.allCases {
            if let v = raw["last_\(tool.rawValue)"],
               let det = MacDockDetent569(rawValue: v), det != .peek {
                s.lastNonPeekByTool[tool] = det
            }
        }
        return s
    }
}

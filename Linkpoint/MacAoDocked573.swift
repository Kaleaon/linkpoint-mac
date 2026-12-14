// Linkpoint for macOS — Animation Override as a docked,
// non-modal viewport tool (mirror cycle 573, PRIMARY gap).
//
// Alignment: Android head classifies AO as DOCKED_VIEWPORT
// (WorldScreen; reconciled cycle 570 — the PR #531 body's
// modal claim was stale), and iOS (cycle 572) and Linux
// (cycle 572) moved AO modal -> docked. macOS was the holdout:
// MacDockedViewport569 (cycle 569) still listed .ao among the
// modal-sheet tools. This cycle closes that gap: .ao moves to
// the docked live-preview set in MacDockedViewport569, and this
// file carries the AO-specific dock contract on top of the 569
// detent/snap machinery (peek / compact / expanded, divider
// drag, double-click cycle, per-window state). #540
// transactions/offline/routes remainder, #573 and #487 stay
// owed and are not folded in.
//
// Why AO docks: choosing an AO set / cycling animations is a
// live-preview task — the user watches their avatar in the 3D
// viewport while picking. A modal sheet dims/blocks exactly
// the surface being previewed and forces an Apply/Cancel
// transaction the AO engine does not have (selection applies
// immediately, per AnimationOverrideSettings / MacClientAo).
//
// macOS translation (mouse + keyboard, multi-window resizable,
// menu bar — never an Android/iOS copy): the AO dock is the
// bottom inspector strip of the 569 host inside each resizable
// window; divider drag resizes with the mouse, double-click
// cycles detents, the header chevron collapses to peek. The
// menu bar carries View > Animation Override (toggle) plus the
// 569 Docked Panel detent items (Command-Option-1/2/3, Toggle
// Peek Command-Option-0) with checkmarks mirroring the key
// window's state. Each window keeps its own AO dock state
// (open/detent/last-non-peek/focus-return target); the AO
// selection itself stays account-global, so two windows never
// fight over which set is active, and closing a window (or its
// dock) never disables the AO. Keyboard: Escape is ordered —
// an editing text field consumes it first (blur/clear), then
// the dock collapses expanded/compact -> peek, then peek ->
// closed with focus returned to the invoking control (or the
// viewport if that control is gone); Escape never closes the
// window or logs out. Tab order runs header -> AO controls ->
// viewport, never trapping focus (non-modal). The viewport
// above the dock stays live and un-dimmed at every detent:
// camera orbit, movement keys and live animation preview all
// continue while docked, including at peek (header shows the
// active set + status). Zen/pick/snapshot suppression collapses
// the dock to peek and restores the prior detent afterwards
// instead of closing it. Reduce Motion disables snap animation
// (569). No scrim, no sheet, no touch targets, dp, bottom
// sheets or IME padding.
//
// Defects NOT copied:
//  1. Modal sheet for a live-preview tool (the gap itself):
//     viewport dimmed/blocked, preview impossible, focus
//     trapped. Here AO is docked, un-dimmed, focus-free.
//  2. Stale classification surviving reconciliation (PR #531
//     body vs Android head): the 569 modal list is edited in
//     this same landing, not left as a second source of truth.
//  3. Reopening collapsed: a dock closed from peek (or
//     suppressed) reopened at peek, hiding the controls the
//     user asked for. Here open() restores the tool's own
//     last non-peek detent (compact if none), per 569 defect 5.
//  4. Escape closing everything at once (sheet + window focus
//     lost to nowhere). Here Escape steps field -> collapse ->
//     close, and close returns focus to a named target.
//  5. Decorative drag affordance with no function (Android
//     #370 pill): the divider is a real mouse resize strip
//     with double-click cycle and a VoiceOver adjustable
//     action, per 569.
//  6. Shared dock state across windows/tools: one window's
//     collapse resizing another's, or AO inheriting another
//     tool's detent. Here state is per window AND per tool.

import Foundation

public enum MacAoDocked573 {

    /// The one classification fact of this cycle.
    public static let tool = MacDockTool569.ao
    public static var isDockedNonModal: Bool {
        tool.isDockedLivePreview && !tool.isModalSheet
    }
    /// Live preview invariants while docked (any detent).
    public static let dimsViewport = false
    public static let blocksViewportInput = false
    public static let trapsFocus = false
    public static let selectionAppliesImmediately = true
    public static let hasApplyCancelTransaction = false
    /// Closing the dock/window never disables the AO engine.
    public static let closeDisablesAo = false
    /// Menu-bar parameters.
    public static let menuTitle = "Animation Override"
    public static let menuPath = "View"
    public static let toggleShortcut = "Command-Option-A"
    public static func detentShortcut(_ d: MacDockDetent569) -> String {
        MacDockedViewport569.menuShortcut(for: d)
    }
    /// Dock height delegates to the 569 host contract.
    public static func height(for detent: MacDockDetent569,
                              windowHeight: Double) -> Double {
        MacDockedViewport569.height(for: detent,
                                    windowHeight: windowHeight)
    }
}

/// Side effects the shell performs for a transition, in order.
/// Pure values so vectors can pin them without AppKit.
public enum MacAoDockEffect573: Equatable {
    case showDock(MacDockDetent569)
    case collapseToPeek
    case closeDock
    case returnFocus(String)   // invoking control id / "viewport"
    case blurTextField
    case announce(String)      // VoiceOver, key window only
    case none
}

/// Per-window AO dock state. One instance per window; the AO
/// selection/engine state lives elsewhere (account-global).
public struct MacAoDockWindowState573: Equatable {
    public private(set) var isOpen = false
    public private(set) var detent: MacDockDetent569 = .compact
    public private(set) var lastNonPeek: MacDockDetent569 = .compact
    /// Control that invoked the dock; focus returns here.
    public private(set) var focusReturnTarget: String?
    /// Detent to restore after zen/pick/snapshot suppression.
    public private(set) var suppressedFrom: MacDockDetent569?
    public init() {}

    public var isSuppressed: Bool { suppressedFrom != nil }
    /// Preview is live whenever the dock is open, peek included.
    public var livePreviewActive: Bool { isOpen }

    /// Open (menu toggle / toolbar / shortcut). Restores the
    /// last non-peek detent — never reopens collapsed (3).
    /// Re-opening while open just refocuses the header.
    @discardableResult
    public mutating func open(invokedFrom target: String?)
        -> [MacAoDockEffect573] {
        focusReturnTarget = target
        if isOpen { return [.announce("Animation Override dock")] }
        isOpen = true
        detent = lastNonPeek
        return [.showDock(detent),
                .announce("Animation Override, \(detent.accessibilityValue)")]
    }

    /// Menu toggle: open <-> close (close returns focus).
    @discardableResult
    public mutating func toggle(invokedFrom target: String?)
        -> [MacAoDockEffect573] {
        isOpen ? close() : open(invokedFrom: target)
    }

    @discardableResult
    public mutating func setDetent(_ d: MacDockDetent569)
        -> [MacAoDockEffect573] {
        guard isOpen else { return [.none] }
        detent = d
        if d != .peek { lastNonPeek = d }
        return [.showDock(d)]
    }

    /// Header chevron / Command-Option-0: peek <-> last non-peek.
    @discardableResult
    public mutating func togglePeek() -> [MacAoDockEffect573] {
        guard isOpen else { return [.none] }
        return setDetent(detent == .peek ? lastNonPeek : .peek)
    }

    /// Divider double-click: peek -> compact -> expanded -> peek.
    @discardableResult
    public mutating func cycleDetent() -> [MacAoDockEffect573] {
        guard isOpen else { return [.none] }
        return setDetent(MacDockedViewport569.nextCycle(detent))
    }

    /// Ordered Escape (defect 4): editing field first, then
    /// collapse to peek, then close + focus return. Returns
    /// [.none] when the dock does not consume the key, so the
    /// window/session handlers still see it. Never closes the
    /// window, never logs out.
    @discardableResult
    public mutating func escape(textFieldEditing: Bool)
        -> [MacAoDockEffect573] {
        if textFieldEditing { return [.blurTextField] }
        guard isOpen else { return [.none] }
        if detent != .peek {
            detent = .peek
            return [.collapseToPeek]
        }
        return close()
    }

    /// Close the dock only; AO keeps running (closeDisablesAo).
    @discardableResult
    public mutating func close() -> [MacAoDockEffect573] {
        guard isOpen else { return [.none] }
        isOpen = false
        suppressedFrom = nil
        let target = focusReturnTarget ?? "viewport"
        focusReturnTarget = nil
        return [.closeDock, .returnFocus(target)]
    }

    /// Zen/pick/snapshot: collapse to peek, remember where we
    /// were; ending suppression restores that detent. A closed
    /// dock stays closed; double suppression is a no-op.
    @discardableResult
    public mutating func setSuppressed(_ suppressed: Bool)
        -> [MacAoDockEffect573] {
        if suppressed {
            guard isOpen, suppressedFrom == nil else { return [.none] }
            suppressedFrom = detent
            detent = .peek
            return [.collapseToPeek]
        }
        guard let restore = suppressedFrom else { return [.none] }
        suppressedFrom = nil
        guard isOpen else { return [.none] }
        return setDetent(restore)
    }

    /// Sandbox persistence per window id; unknown raw values
    /// decode to nil, never a guessed detent (569 pattern).
    public func persistedValue() -> [String: String] {
        ["open": isOpen ? "1" : "0",
         "detent": detent.rawValue,
         "lastNonPeek": lastNonPeek.rawValue]
    }
    public static func restore(from raw: [String: String])
        -> MacAoDockWindowState573? {
        guard let d = raw["detent"].flatMap(MacDockDetent569.init(rawValue:)),
              let last = raw["lastNonPeek"]
                  .flatMap(MacDockDetent569.init(rawValue:)),
              last != .peek,
              raw["open"] == "0" || raw["open"] == "1"
        else { return nil }
        var s = MacAoDockWindowState573()
        s.isOpen = raw["open"] == "1"
        // A persisted open-at-peek restores at last non-peek:
        // relaunch must not reopen collapsed either (defect 3).
        s.detent = (s.isOpen && d == .peek) ? last : d
        s.lastNonPeek = last
        return s
    }
}

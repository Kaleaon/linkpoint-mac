// Mirror cycle 582 — non-modal docked panels excluded
// from overlayOpen gating, macOS translation of Android
// PR #645 (merge 906752ac, head f96e0097, 4 files
// +133/-4), newest landing in e63c6fe3..906752ac.
// That range also contains PR #619 (merge 377ad177,
// login draft + language a11y) — a separate target,
// still owed, not folded into this chunk. Unshipped on
// Android at read time: merged to main, no workflow
// run for the merge head and no release verified.
//
// Android semantics, exactly: WorldScreen.anyOverlayOpen
// drops `activeTool != NONE` and `camControlsExpanded`
// and gates tools only on
// `presentationMode == MODAL_SHEET`. Docked-viewport
// tools (QUICK_PREFS, AO, PHOTOTOOLS, EEP_EDITOR,
// POSER, BODY_SHAPE, BUILD_STUDIO) and expanded camera
// controls no longer set worldInput.overlayOpen, so
// hardware locomotion keeps working while they are
// open and the viewport holds focus. Modal-sheet tools
// (TOOLS_MENU, VOICE_MIXER, RLVA_AUDIT,
// LOVENSE_CONTROL, AVATAR_HEALTH) still gate, as do
// the thirteen blocking terms: selected pick, shared
// media, HUD menu, HUD edit layout, expanded chat mini
// feed, snapshot preview, 360 capture, teleport prompt,
// chat-command prompt, group inspector, parcel
// inspector, active teleport, active error. Focus is
// still a separate gate: moving focus into the panel
// (viewportFocused = false) clears held axes and passes
// Tab/Shift-Tab/Return/Space/Escape/arrows to the
// panel; a focused text field suppresses keyboard AND
// gamepad world bindings; refocusing the viewport with
// the panel still open restores movement. Escape/Back
// dismissal is unchanged — camControlsExpanded and any
// active tool remain dismissible even though they no
// longer gate input.
//
// Credited, not redone: MacActiveWorldTool472 +
// MacHudOverlayState472 (cycle 472, tool set + Escape
// order), MacWorldInputFocus (cycle 78, viewport/text/
// overlay focus gates, Tab + Command rules, held-key
// clearing), MacWorldMovementDispatch (overlay gate).
// Before this cycle macOS had no presentation-mode
// classification: anyTransientOverlayOpen treated every
// tool and camera controls as overlay-open.
//
// macOS parameters (mouse + keyboard, multi-window
// resizable, menu bar; Swift + SwiftUI, Filament/Metal;
// never an iOS/Android copy): state is per window — a
// docked panel in one window never gates the key
// window's viewport, and an inactive window reports
// overlayOpen = false (Android's isActive rule). Menu
// bar Command chords always pass through. No touch
// targets, no system Back, no bottom sheet: a modal
// tool is a sheet on its own window.
//
// Defects / gaps not copied: Android's proof is a
// source-string test plus a controller test that sets
// overlayOpen by hand — it never proves each tool's
// wiring end to end, so this policy is pinned by
// vectors and live wiring stays catch-up. The macOS
// tool enum (cycle 472) has four cases Android no
// longer lists (AREA_SEARCH, MCP_CENTER, DIAGNOSTICS,
// GESTURES) and lacks AVATAR_HEALTH; unclassified
// legacy tools fail CLOSED (gate input) instead of
// silently inheriting docked behaviour nobody
// specified. No Xcode here — UNVERIFIED-ON-APPLE.

import Foundation

/// Android WorldToolPresentationMode, plus the honest
/// macOS-only state for legacy tools Android's current
/// table does not classify.
enum MacToolPresentationMode582: Equatable {
    case none
    case dockedViewport
    case modalSheet
    case unclassifiedLegacy
}

enum MacDockedPanelGate582 {
    /// Android ActiveWorldTool.presentationMode for every
    /// tool both shells share. AVATAR_HEALTH is modal on
    /// Android but has no MacActiveWorldTool472 case yet
    /// (enum drift, catch-up) — nothing invented here.
    static func presentationMode(
        for tool: MacActiveWorldTool472
    ) -> MacToolPresentationMode582 {
        switch tool {
        case .none:
            return .none
        case .quickPrefs, .ao, .phototools, .eepEditor,
             .poser, .bodyShape, .buildStudio:
            return .dockedViewport
        case .toolsMenu, .voiceMixer, .rlvaAudit,
             .lovenseControl:
            return .modalSheet
        case .areaSearch, .mcpCenter, .diagnostics,
             .gestures:
            return .unclassifiedLegacy
        }
    }

    /// Only modal (or unclassified legacy, fail-closed)
    /// tools gate world input. Docked tools never do.
    static func toolGatesInput(
        _ tool: MacActiveWorldTool472
    ) -> Bool {
        switch presentationMode(for: tool) {
        case .modalSheet, .unclassifiedLegacy:
            return true
        case .none, .dockedViewport:
            return false
        }
    }
}

/// One window's overlay-gate inputs. camControlsExpanded
/// is carried explicitly so the exclusion is testable:
/// it must never contribute to overlayOpen, while Escape
/// dismissal (MacHudOverlayState472) still sees it.
struct MacOverlayGateInputs582: Equatable {
    /// This window is the active world window; inactive
    /// windows report overlayOpen = false.
    var windowActive = true
    var activeTool: MacActiveWorldTool472 = .none
    var camControlsExpanded = false
    // The thirteen Android blocking terms.
    var hasSelectedPick = false
    var hasSharedMediaTarget = false
    var hudMenuOpen = false
    var hudEditLayoutMode = false
    var chatMiniFeedExpanded = false
    var showSnapshotPreview = false
    var capturing360 = false
    var hasPendingTeleportPrompt = false
    var hasPendingChatCommandPrompt = false
    var hasGroupInspector = false
    var hasParcelInspector = false
    var hasActiveTeleport = false
    var hasActiveError = false

    var anyBlockingSurfaceOpen: Bool {
        hasSelectedPick || hasSharedMediaTarget
            || hudMenuOpen || hudEditLayoutMode
            || chatMiniFeedExpanded || showSnapshotPreview
            || capturing360 || hasPendingTeleportPrompt
            || hasPendingChatCommandPrompt
            || hasGroupInspector || hasParcelInspector
            || hasActiveTeleport || hasActiveError
    }

    /// Android anyOverlayOpen after PR #645, per window.
    /// Docked tools and expanded camera controls are
    /// deliberately absent from this expression.
    var overlayOpen: Bool {
        guard windowActive else { return false }
        return MacDockedPanelGate582.toolGatesInput(activeTool)
            || anyBlockingSurfaceOpen
    }

    /// Escape still dismisses camera controls and any
    /// tool, docked or modal — gating and dismissal are
    /// separate questions (Android BackHandler keeps
    /// both terms; cycle 472 owns the order).
    var hasEscapeDismissibleSurface: Bool {
        camControlsExpanded || activeTool != .none
            || anyBlockingSurfaceOpen
    }
}

/// Hardware-input decision with a panel open. Keyboard
/// locomotion needs the viewport focused; gamepad is
/// not viewport-gated (cycle 78 D-WF-7) but text focus
/// and modal overlays gate both, exactly as Android's
/// PR #645 controller test pins.
struct MacPanelInputGate582: Equatable {
    var worldActive = true
    var overlayOpen = false
    var viewportFocused = false
    var textInputFocused = false

    var keyboardLocomotionAllowed: Bool {
        worldActive && !overlayOpen && viewportFocused
            && !textInputFocused
    }

    var gamepadLocomotionAllowed: Bool {
        worldActive && !overlayOpen && !textInputFocused
    }

    /// Keys that belong to a focused docked panel, never
    /// the world: Tab traversal (Shift-Tab included),
    /// Return/Space activation, Escape dismissal, and
    /// arrow-key navigation. Command chords are menu-bar
    /// property and always pass (cycle 78 D-WF-2).
    static func keyPassesToPanel(
        keyName: String, shift: Bool, command: Bool
    ) -> Bool {
        if command { return true }
        switch keyName {
        case "tab", "return", "space", "escape",
             "up", "down", "left", "right":
            return true
        default:
            return false
        }
    }

    /// Held movement must clear the moment any gate
    /// closes — modal opens, focus leaves the viewport,
    /// or a text field takes focus (cycle 78 D-WF-4).
    /// Opening a docked panel alone clears nothing.
    static func heldKeysMustClear(
        from before: MacPanelInputGate582,
        to after: MacPanelInputGate582
    ) -> Bool {
        (before.keyboardLocomotionAllowed
            && !after.keyboardLocomotionAllowed)
            || (before.gamepadLocomotionAllowed
                && !after.gamepadLocomotionAllowed)
    }
}

// Golden checks for mirror cycle 582 (Android PR #645
// docked-panel overlay gating). Pure data + self-check;
// mirrored by the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacDockedPanelGate582TestVectors {
    /// Returns failing check names; empty means all pass.
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias Gate = MacDockedPanelGate582

        // Presentation-mode table, every shared tool.
        for tool in [MacActiveWorldTool472.quickPrefs, .ao,
                     .phototools, .eepEditor, .poser,
                     .bodyShape, .buildStudio] {
            check(Gate.presentationMode(for: tool)
                    == .dockedViewport,
                  "docked-\(tool.rawValue)")
            check(!Gate.toolGatesInput(tool),
                  "docked-open-\(tool.rawValue)")
        }
        for tool in [MacActiveWorldTool472.toolsMenu,
                     .voiceMixer, .rlvaAudit,
                     .lovenseControl] {
            check(Gate.presentationMode(for: tool)
                    == .modalSheet,
                  "modal-\(tool.rawValue)")
            check(Gate.toolGatesInput(tool),
                  "modal-gates-\(tool.rawValue)")
        }
        check(Gate.presentationMode(for: .none) == .none,
              "none-mode")
        // Legacy macOS-only tools fail closed.
        for tool in [MacActiveWorldTool472.areaSearch,
                     .mcpCenter, .diagnostics, .gestures] {
            check(Gate.presentationMode(for: tool)
                    == .unclassifiedLegacy,
                  "legacy-\(tool.rawValue)")
            check(Gate.toolGatesInput(tool),
                  "legacy-closed-\(tool.rawValue)")
        }

        // Docked tool + camera controls: no overlay.
        var docked = MacOverlayGateInputs582()
        docked.activeTool = .ao
        docked.camControlsExpanded = true
        check(!docked.overlayOpen, "docked-no-overlay")
        check(docked.hasEscapeDismissibleSurface,
              "docked-esc-dismissible")
        var camOnly = MacOverlayGateInputs582()
        camOnly.camControlsExpanded = true
        check(!camOnly.overlayOpen, "cam-no-overlay")
        check(camOnly.hasEscapeDismissibleSurface,
              "cam-esc-dismissible")

        // Modal tool gates; inactive window never does.
        var modal = MacOverlayGateInputs582()
        modal.activeTool = .voiceMixer
        check(modal.overlayOpen, "modal-overlay")
        modal.windowActive = false
        check(!modal.overlayOpen, "inactive-window-clear")
        var dockedInactive = docked
        dockedInactive.windowActive = false
        check(!dockedInactive.overlayOpen,
              "inactive-docked-clear")

        // Each of the thirteen blocking terms gates alone,
        // even with a docked tool open.
        let blockers: [(String, (inout MacOverlayGateInputs582) -> Void)] = [
            ("pick", { $0.hasSelectedPick = true }),
            ("shared-media", { $0.hasSharedMediaTarget = true }),
            ("hud-menu", { $0.hudMenuOpen = true }),
            ("hud-edit", { $0.hudEditLayoutMode = true }),
            ("chat-feed", { $0.chatMiniFeedExpanded = true }),
            ("snapshot", { $0.showSnapshotPreview = true }),
            ("capture360", { $0.capturing360 = true }),
            ("teleport-prompt", { $0.hasPendingTeleportPrompt = true }),
            ("chat-prompt", { $0.hasPendingChatCommandPrompt = true }),
            ("group-inspector", { $0.hasGroupInspector = true }),
            ("parcel-inspector", { $0.hasParcelInspector = true }),
            ("active-teleport", { $0.hasActiveTeleport = true }),
            ("active-error", { $0.hasActiveError = true }),
        ]
        check(blockers.count == 13, "blocker-count")
        for (name, apply) in blockers {
            var inputs = MacOverlayGateInputs582()
            inputs.activeTool = .buildStudio
            apply(&inputs)
            check(inputs.overlayOpen, "blocker-\(name)")
        }

        // Input decisions, Android PR #645 sequence:
        // docked open + viewport focused -> locomotion;
        // focus into panel -> keyboard stops, gamepad
        // stays; text field -> both stop; refocus ->
        // restored; modal -> both stop.
        var gate = MacPanelInputGate582()
        gate.viewportFocused = true
        check(gate.keyboardLocomotionAllowed,
              "docked-keyboard-live")
        check(gate.gamepadLocomotionAllowed,
              "docked-gamepad-live")
        let focused = gate
        gate.viewportFocused = false
        check(!gate.keyboardLocomotionAllowed,
              "panel-focus-keyboard-stop")
        check(gate.gamepadLocomotionAllowed,
              "panel-focus-gamepad-live")
        check(MacPanelInputGate582.heldKeysMustClear(
                from: focused, to: gate),
              "focus-loss-clears-held")
        gate.textInputFocused = true
        check(!gate.keyboardLocomotionAllowed
                && !gate.gamepadLocomotionAllowed,
              "text-field-gates-both")
        gate.textInputFocused = false
        gate.viewportFocused = true
        check(gate.keyboardLocomotionAllowed,
              "refocus-restores")
        let live = gate
        gate.overlayOpen = true
        check(!gate.keyboardLocomotionAllowed
                && !gate.gamepadLocomotionAllowed,
              "modal-gates-both")
        check(MacPanelInputGate582.heldKeysMustClear(
                from: live, to: gate),
              "modal-clears-held")
        // Opening a docked panel alone clears nothing:
        // gate state is unchanged, so no clear.
        check(!MacPanelInputGate582.heldKeysMustClear(
                from: live, to: live),
              "docked-open-no-clear")

        // Panel keys pass through; world keys do not;
        // Command chords are menu-bar property.
        for key in ["tab", "return", "space", "escape",
                    "up", "down", "left", "right"] {
            check(MacPanelInputGate582.keyPassesToPanel(
                    keyName: key, shift: false,
                    command: false),
                  "panel-key-\(key)")
        }
        check(MacPanelInputGate582.keyPassesToPanel(
                keyName: "tab", shift: true, command: false),
              "shift-tab-passes")
        check(!MacPanelInputGate582.keyPassesToPanel(
                keyName: "w", shift: false, command: false),
              "world-key-stays")
        check(MacPanelInputGate582.keyPassesToPanel(
                keyName: "w", shift: false, command: true),
              "command-chord-menu")

        return failed
    }
}

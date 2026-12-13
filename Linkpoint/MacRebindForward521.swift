import Foundation

// MARK: - Rebind-dialog input forwarding (mirror cycle 521)
//
// Android PR #346 "Forward rebind dialog window input to
// WorldInputController" (merge df87b300, 4 files +124/-11,
// verified read-only via PAT gh.py): the Material 3 rebind
// AlertDialog opens a separate Android Window whose callback
// never forwarded hardware key / generic-motion events to
// host.worldInput, so keyboard + gamepad rebind capture was
// dead while the dialog was focused. Fix: wrap the dialog
// window callback (findDialogWindow walks parents for a
// DialogWindowProvider; DisposableEffect installs, dispose
// restores baseCallback only if the wrapper is still
// installed), dispatchKeyEvent + dispatchGenericMotionEvent
// short-circuit when the world input consumes them and
// delegate to the base callback otherwise. Escape/Back
// cancel, Tab/Shift+Tab traversal and focused-button
// Enter/Space survive because handleKeyEvent returns false
// for them. (The merge also carried an unrelated
// VoiceController mirror-job change; not mirrored here.)
//
// Prior mac credit, untouched: MacWorldInputFocus (cycle 78:
// capture decision tree, D-WF-3 Tab never bound, D-WF-5
// capture exemptions), AccessibilityRemap (live remap editor
// with an AppKit local key-down monitor), GamepadMappingView
// (rebind sheet, live pressed-button state). The gap: the
// editor's local monitor is APP-WIDE and unscoped — it
// captured the next key-down in ANY window (a second viewer
// window, a sheet, the world), captured Tab as a binding
// (violating D-WF-3), swallowed Command chords meant for the
// menu bar, and captured Return/Space even with a dialog
// button focused. Gamepad input had no forwarding decision
// into the rebind sheet at all. This file is that delta as
// pure policy; AccessibilityRemap wires the keyboard half.
//
// macOS translation (never an iOS/Android copy):
// - A sheet / Settings window is a separate NSWindow, like
//   the Android dialog window, but AppKit local monitors are
//   app-wide rather than per-window: forwarding must be
//   SCOPED to the capture window and its attached sheet (or
//   the sheet's parent), never stolen from another window.
//   Multi-window is a macOS parameter Android lacks.
// - Command chords belong to the menu bar (D-WF-2) and pass
//   through untouched; there is no Android equivalent.
// - Tab / Shift+Tab is focus traversal and is never captured
//   (D-WF-3); Escape cancels; Return/Space activate a
//   focused dialog button instead of capturing (D-WF-5).
// - Generic motion's macOS form is GameController input:
//   a discrete button press captures (consumed, short-
//   circuits the world), analog axis motion delegates
//   (unconsumed) — an axis wiggle never binds anything.
// - Sandbox: local event monitors need no entitlement and
//   no Accessibility permission (that is global monitors);
//   nothing here requests either.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacRebindForward521 {

    /// Where an event landed relative to the window that
    /// started rebind capture.
    enum WindowRelation: Equatable {
        /// The capture window itself (Settings window).
        case captureWindow
        /// A sheet attached to the capture window, or the
        /// parent window of a capture sheet — the macOS
        /// form of Android's separate dialog window.
        case attachedSheetOrParent
        /// Any other window of the app (multi-window:
        /// never steal its keys).
        case otherWindow
        /// No window (menu tracking, detached event).
        case noWindow
    }

    enum Input: Equatable {
        case key(name: String, command: Bool, isRepeat: Bool)
        case gamepadButton(name: String)
        case gamepadAxis
    }

    enum Decision: Equatable {
        /// Consumed: record as the new binding; the base
        /// (window/world) never sees it.
        case capture
        /// Consumed: Escape cancelled; binding unchanged.
        case cancelCapture
        /// Unconsumed: delegate to the base handler
        /// exactly as Android delegates to baseCallback.
        case passThrough
    }

    struct Context: Equatable {
        var captureActive: Bool = true
        var relation: WindowRelation = .captureWindow
        /// A dialog button (Cancel / Clear / row) holds
        /// keyboard focus, so Return/Space activate it.
        var dialogButtonFocused: Bool = false
        /// A text field holds focus; keys type text.
        var textFieldFocused: Bool = false
    }

    static func decide(_ ctx: Context, _ input: Input) -> Decision {
        guard ctx.captureActive else { return .passThrough }
        // Forwarding is scoped: only the capture window
        // and its sheet/parent feed capture. Another
        // window's keys are that window's (multi-window).
        guard ctx.relation == .captureWindow
            || ctx.relation == .attachedSheetOrParent
        else { return .passThrough }

        switch input {
        case .gamepadAxis:
            // Analog motion delegates unconsumed; only a
            // discrete press can bind (Android generic
            // motion consumed only when handled).
            return .passThrough
        case .gamepadButton:
            return .capture
        case .key(let name, let command, let isRepeat):
            // Menu-bar chords are never captured.
            if command { return .passThrough }
            // A held key repeating (e.g. the Return that
            // opened capture) never binds itself.
            if isRepeat { return .passThrough }
            switch name {
            case "escape":
                return .cancelCapture
            case "tab":
                // Focus traversal; Tab is never bound.
                return .passThrough
            case "shift", "control", "option", "command":
                // Modifier-only presses never capture.
                return .passThrough
            case "return", "space" where ctx.dialogButtonFocused:
                // Activate the focused dialog button.
                return .passThrough
            default:
                if ctx.textFieldFocused { return .passThrough }
                return .capture
            }
        }
    }

    // MARK: - Install / restore ownership
    //
    // Android restores baseCallback on dispose only when
    // the wrapped callback is still installed
    // (`dialogWindow.callback === wrappedCallback`). The
    // token form: uninstall is a no-op for a stale owner,
    // and re-installing for the same owner never wraps
    // the wrapper (double-forwarding).

    enum InstallDecision: Equatable {
        case install
        case alreadyInstalled
        case replaceExisting
    }

    static func installDecision(currentOwner: Int?,
                                newOwner: Int) -> InstallDecision {
        guard let currentOwner else { return .install }
        return currentOwner == newOwner
            ? .alreadyInstalled : .replaceExisting
    }

    static func shouldRestore(currentOwner: Int?,
                              uninstallingOwner: Int) -> Bool {
        currentOwner == uninstallingOwner
    }
}

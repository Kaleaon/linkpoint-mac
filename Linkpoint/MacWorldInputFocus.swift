import Foundation
import Observation
import AppKit

// MARK: - Viewport-scoped key handling + pointer split (mirror cycle 78) — macOS shell side
//
// The Android half (linkpoint-Android remote main `8c719052`
// "Merge pull request #17", 2026-12-02T22:05:34Z = 16:05:34 CST;
// branch commit `06b3d3e9032bb99af829a000a48a6d91159e1581`):
// `WorldInput.kt` (blob
// `1d19549a7ec5ef554c65e7877b96d4a39728cbba`, +156/−74),
// `WorldScreen.kt` (blob
// `e1eb176c1928fe1116aa53013aeb97b0eb7dd3f6`, +523/−130),
// `WorldRenderer.kt` (blob
// `a1ccf7cdae361120202948fb9d0204e2cb7bcc67`, +279/−10),
// `WorldInputTest.kt` (blob
// `60db5de9d324038c4b34941d3a4f50468ff1a05e`, +118).
// Full parity spec + Android surface table with file:line pins:
// `docs/WORLD-INPUT-A11Y-MACOS.md`.
//
// This file is the macOS translation of the focus half. It
// owns the DECISION — which keys the world view consumes,
// which pass through, and which surface owns the pointer —
// as pure functions the vectors test; the world view owns
// the dispatch (the local event monitor, the key→action
// resolution, the AgentUpdate send), which does not exist
// yet (O-A11Y-3: no keyboard movement handler in mac-seed
// — the remap editor in `AccessibilityRemap.swift` is live
// as an editor while its effect waits for that handler).
// Nothing here touches the framework or the session; the
// controller is a plain `@Observable @MainActor` store the
// world view will own, in the adapter pattern's shape but
// without a session to attach to yet.
//
// macOS decisions (D-WF-* — full list in
// `docs/WORLD-INPUT-A11Y-MACOS.md`):
// - D-WF-1: keyboard input is scoped to the world view
//   holding first-responder status in the key window
//   (WorldInput.kt:371-382 `viewportFocused`,
//   WorldScreen.kt:205-211 `viewportHoldsFocus`) — the
//   AppKit form of the trunk's Compose-focus rule. A HUD
//   control holding focus, a text field holding focus, or
//   any overlay open all pass keys through (WorldInput.kt:
//   548-549, WorldInputTest.kt:89-128).
// - D-WF-2: menu-bar shortcuts stay global. Any key with
//   the Command modifier passes through untouched —
//   macOS reserves Command for the app (⌘W, ⌘Q, ⌘, …),
//   and the world view never swallows a Command chord.
//   There is no Android equivalent: Android has no menu
//   bar, and the trunk's Ctrl+F quick-menu chord stays a
//   world key on Android (WorldInput.kt:237).
// - D-WF-3: Tab NEVER reaches the world on macOS (spec
//   S13 / trap T13). The trunk lets a user rebind bare Tab
//   to a world action (WorldInput.kt:237 changed only the
//   DEFAULT to Ctrl+F) and relies on Shift+Tab as the
//   escape hatch; macOS guarantees the traversal key
//   itself can never be bound — the router passes Tab
//   through in every mode, even when the viewport holds
//   focus. Shift+Tab always passes through too
//   (WorldInput.kt:555-556). The remap editor must refuse
//   Tab as a binding as well (O78.5); the router is the
//   runtime guarantee even if a binding existed.
// - D-WF-4: losing viewport focus, opening an overlay, or
//   entering a text field clears held movement keys
//   immediately (WorldInput.kt:353-395, the setters;
//   WorldInputTest.kt:130-153) — a key held across a focus
//   change must never keep the avatar moving.
// - D-WF-5: capture (rebind) mode exempts Escape, Tab,
//   and dialog-button activation keys exactly as the trunk
//   does (WorldInput.kt:503-532, WorldInputTest.kt:
//   155-193): Escape cancels the capture without
//   overwriting the binding — but only when a cancel
//   listener is installed (the trunk returns false
//   otherwise); Tab / Shift+Tab move focus between the
//   dialog's buttons; Return / Space activate the focused
//   dialog button instead of capturing. Escape also
//   releases an active world pointer capture (the brief's
//   "Escape behaviour") when no capture is running.
//   Android's Back key has no macOS equivalent — the
//   pane's Cancel button is the controller-only cancel
//   path (spec trap T9).
// - D-WF-6: the pointer split is decided once, at
//   mouse-down (WorldRenderer.kt:397-410, 1659-1673): a
//   point inside a HUD control rect is HUD-owned and never
//   reaches the world; any other point is world-owned and
//   begins pointer capture, which the mouse-up (or Escape,
//   or the window resigning key) releases. Click-through
//   never happens: a HUD click is consumed by the HUD,
//   a world click is consumed by the world.
// - D-WF-7: gamepad input is NOT viewport-gated
//   (WorldInput.kt:549 — the viewport check applies to
//   keyboard only; `onGenericMotionEvent` checks world
//   active + overlay + enabled at WorldInput.kt:449).
//   The router here is keyboard-only by design; the
//   gamepad path lives in `MacGameControlSessionAdapter`.

// MARK: - Key routing (WorldInput.kt:491-586, handleKeyEvent)

/// What the world view does with a key-down: consume it
/// (a world action), pass it through (focus traversal, a
/// menu shortcut, a text field, an overlay), capture it as
/// a new binding (rebind mode), or cancel the capture.
enum MacWorldKeyDecision: Equatable {
    /// The world view consumes the key (a world action).
    case consume
    /// The key is not the world's: return the event
    /// untouched so focus, the menu, or the text field
    /// sees it.
    case passThrough
    /// Rebind capture: record this key (with its
    /// modifiers) as the new binding for the action being
    /// rebound.
    case capture(keyName: String, shift: Bool, control: Bool, option: Bool)
    /// Rebind capture: Escape cancelled the capture
    /// without overwriting the binding.
    case cancelCapture
}

/// The modifier flags of a key event, in macOS terms.
/// `command` is the menu-bar modifier (D-WF-2); `option`
/// is the trunk's `alt`.
struct MacWorldKeyModifiers: Equatable {
    var shift: Bool = false
    var control: Bool = false
    var option: Bool = false
    var command: Bool = false
}

/// The focus state the key router reads — the trunk's
/// `WorldInputController` flags (WorldInput.kt:348-395)
/// as a value, so the decision is a pure function the
/// vectors can test without an event loop.
struct MacWorldKeyFocusState: Equatable {
    /// The 3D world screen is active and eligible for
    /// hardware input (WorldInput.kt:348-356).
    var worldActive: Bool = true
    /// A text field / IME editor holds focus; WASD must
    /// type, not move (WorldInput.kt:359-367).
    var textInputFocused: Bool = false
    /// The 3D viewport holds keyboard focus rather than
    /// HUD chips, drawers, or app navigation controls
    /// (WorldInput.kt:369-382). Defaults FALSE on macOS —
    /// the trunk defaults true (WorldInput.kt:371), but
    /// the spec's trap T7 says a shell that defaults to
    /// "focused" must ensure its first composition cannot
    /// eat a stray keypress: macOS prefers "unfocused
    /// until the viewport affirmatively gains focus"
    /// (`becomeFirstResponder` reports the gain).
    var viewportFocused: Bool = false
    /// An overlay, drawer, dropdown, or modal dialog is
    /// open on the world screen (WorldInput.kt:384-395).
    var overlayOpen: Bool = false
    /// Hardware keyboard input is enabled (the Controls
    /// pane toggle; the trunk's `config.keyboardEnabled`,
    /// WorldInput.kt:553 — spec V17: toggle off means no
    /// world key is consumed).
    var keyboardEnabled: Bool = true
    /// The rebind dialog is listening for a key.
    var captureActive: Bool = false
    /// A cancel listener is installed, so Escape can
    /// cancel the capture (WorldInput.kt:511-519 — without
    /// one, Escape passes through instead of cancelling).
    var captureCancelAvailable: Bool = false
    /// Keyboard focus sits on a button inside the rebind
    /// dialog ("Clear Binding" / "Cancel" —
    /// WorldInput.kt:400).
    var captureDialogButtonFocused: Bool = false

    /// The trunk's initial state, except the viewport
    /// starts unfocused (T7): world active, keyboard
    /// enabled, nothing else set.
    static let initial = MacWorldKeyFocusState()
}

/// The keys that activate a focused dialog button instead
/// of being captured (WorldInput.kt:667-672,
/// `isDialogActivationKey`: Enter, numpad Enter,
/// D-pad centre, Space — in macOS key names, D-A11Y-13).
func macIsDialogActivationKey(_ keyName: String) -> Bool {
    switch keyName {
    case "return", "space": return true
    default: return false
    }
}

/// The trunk's `handleKeyEvent` decision tree
/// (WorldInput.kt:491-586) in macOS parameters:
/// capture mode first, then the focus gates, then the
/// world. `keyName` is the macOS spelling
/// (`MacKeyName.name(for:)`, D-A11Y-13 — "escape",
/// "tab", "return", "space", "w", …); `isRepeat` is the
/// key event's repeat flag. Modifier-only presses never
/// reach this function (the caller filters them, as the
/// trunk does at WorldInput.kt:508).
func macWorldKeyDecision(
    state: MacWorldKeyFocusState,
    keyName: String,
    modifiers: MacWorldKeyModifiers,
    isRepeat: Bool
) -> MacWorldKeyDecision {
    // Live rebind capture mode takes priority, while
    // exempting Escape, Tab, and dialog-button activation
    // (WorldInput.kt:503-532, D-WF-5).
    if state.captureActive {
        // Modifier-only keys are never captured
        // (WorldInput.kt:508).
        if keyName == "shift" || keyName == "control" || keyName == "option" || keyName == "command" {
            return .passThrough
        }
        if keyName == "escape" {
            // Escape cancels only when a cancel listener
            // is installed; otherwise it passes through
            // (WorldInput.kt:510-519).
            return state.captureCancelAvailable ? .cancelCapture : .passThrough
        }
        if keyName == "tab" {
            // Tab / Shift+Tab move focus between "Clear
            // Binding", "Cancel", etc.
            return .passThrough
        }
        if state.captureDialogButtonFocused && macIsDialogActivationKey(keyName) {
            // Let Return / Space activate the focused
            // dialog button ("Clear Binding" / "Cancel").
            return .passThrough
        }
        if isRepeat {
            return .passThrough
        }
        return .capture(
            keyName: keyName,
            shift: modifiers.shift,
            control: modifiers.control,
            option: modifiers.option)
    }

    // Menu-bar shortcuts stay global (D-WF-2): any Command
    // chord passes through, before any world gate.
    if modifiers.command {
        return .passThrough
    }
    // Tab is focus traversal on macOS, never a world
    // action (D-WF-3 / T13): bare Tab AND Shift+Tab always
    // pass through, even when the viewport holds focus.
    // (The trunk exempts only Shift+Tab at
    // WorldInput.kt:555-556 and lets a user bind bare Tab
    // — the trap; macOS diverges deliberately.)
    if keyName == "tab" {
        return .passThrough
    }

    // The focus gates (WorldInput.kt:548-553, spec S12):
    // the world must be active, no text field focused, no
    // overlay open, the viewport must hold keyboard focus,
    // and keyboard input must be enabled (spec V17).
    if !state.worldActive || state.textInputFocused || state.overlayOpen {
        return .passThrough
    }
    if !state.viewportFocused {
        return .passThrough
    }
    if !state.keyboardEnabled {
        return .passThrough
    }

    return .consume
}

// MARK: - Single-pointer step constants (WorldScreen.kt, spec S11 / V11-V12)

/// The portable step numbers for the world view's
/// single-pointer controls (spec §4 S11): a tap is a
/// 350 ms step nudge (turn step 0.28 rad per tap), a hold
/// is continuous, and a zoom tap moves the camera 1.4 m.
/// The D-pad / zoom / fly buttons themselves live in the
/// world view (not this cycle — no world view exists yet);
/// these constants are pinned here so that chunk uses the
/// trunk's numbers instead of inventing its own. (The
/// trunk's strafe loss — spec trap T3 — is recorded in
/// `docs/WORLD-INPUT-A11Y-MACOS.md`: the D-pad offers turn
/// where the old pad offered strafe, and strafe stays
/// keyboard/gamepad-only until a strafe control lands.)
enum MacWorldStepInput {
    /// A tap's step duration, in milliseconds
    /// (`STEP_NUDGE_MS = 350`, WorldScreen.kt).
    static let nudgeMs: Int = 350
    /// One turn tap's orbit step, in radians
    /// (`STEP_TURN_RAD = 0.28`, WorldScreen.kt).
    static let turnStepRad: Float = 0.28
    /// One zoom tap's camera move, in metres
    /// (`CAMERA_ZOOM_STEP_METERS = 1.4`, WorldScreen.kt).
    static let zoomStepMeters: Float = 1.4
}

// MARK: - Pointer split (WorldRenderer.kt:397-410, 1659-1673)

/// Which surface owns a pointer event (D-WF-6).
enum MacPointerOwner: Equatable {
    /// A HUD control owns the event: the click is consumed
    /// by the HUD and never reaches the world.
    case hud
    /// The world owns the event: a world tap / drag / pick.
    case world
}

/// The single-pointer split, decided once at mouse-down:
/// a point inside any HUD control rect is HUD-owned,
/// everything else is world-owned. `hudControlRects` are
/// the HUD controls' frames in the world view's
/// coordinates (the trunk's `displayedHudId != null` check
/// at WorldRenderer.kt:401 is the HUD's own ray-pick; this
/// is the shell-chrome half — the buttons, chips, and
/// panels drawn over the world view).
enum MacPointerSplit {
    static func owner(
        of point: CGPoint,
        hudControlRects: [CGRect]
    ) -> MacPointerOwner {
        for rect in hudControlRects where rect.contains(point) {
            return .hud
        }
        return .world
    }
}

/// Pointer capture for a world-owned drag (D-WF-6): begun
/// at mouse-down on the world, released at mouse-up, by
/// Escape, or when the window resigns key. While capture
/// is active the drag belongs to the world even if the
/// pointer leaves the view — AppKit delivers the drag/up
/// sequence to the down view regardless, so the capture
/// is the decision record, not a grab. A HUD-owned down
/// never begins capture.
final class MacPointerCapture {
    private(set) var active: Bool = false
    private(set) var owner: MacPointerOwner?

    /// Begin capture for a world-owned mouse-down. A
    /// HUD-owned down is a no-op (it never captures).
    func begin(owner: MacPointerOwner) {
        guard owner == .world else { return }
        active = true
        self.owner = owner
    }

    /// Release the capture (mouse-up).
    func release() {
        active = false
        owner = nil
    }

    /// Escape releases an active capture (D-WF-5). Returns
    /// true when a capture was active and is now released.
    @discardableResult
    func releaseOnEscape() -> Bool {
        guard active else { return false }
        release()
        return true
    }
}

// MARK: - Focus controller (WorldInput.kt:345-395)

/// The viewport focus + overlay + capture state for the
/// world view, in the trunk's `WorldInputController` shape
/// (WorldInput.kt:345-395) with the action dispatch left
/// to the world view: this controller owns the gates and
/// the held-key set, never a session call. The world view
/// feeds it from `MacWorldSurfaceView`'s focus callbacks
/// and from its own overlay state (WorldScreen.kt:197-211
/// `anyOverlayOpen` / `viewportHoldsFocus`), and asks it
/// for every key-down before resolving the key to an
/// action.
@Observable
@MainActor
final class MacWorldInputFocusController {
    /// The held world keys (macOS key names, D-A11Y-13):
    /// keys currently down that resolved to world actions.
    /// Cleared whenever focus or overlay state takes the
    /// world out of scope (D-WF-4) — a key held across a
    /// focus change must never keep the avatar moving.
    private(set) var heldKeys: Set<String> = []

    /// True while the 3D world screen is active and
    /// eligible for hardware input.
    var worldActive: Bool = true {
        didSet { if oldValue && !worldActive { clearHeld() } }
    }

    /// True while any text field / IME editor is focused;
    /// prevents world keys from firing while typing.
    var textInputFocused: Bool = false {
        didSet { if !oldValue && textInputFocused { clearHeld() } }
    }

    /// True while the 3D viewport holds keyboard focus
    /// rather than HUD chips, drawers, or app navigation
    /// controls. Losing viewport focus clears held keys.
    /// Defaults FALSE (trap T7): the viewport starts
    /// unfocused until it affirmatively gains first
    /// responder — the world view sets this true from
    /// `MacWorldSurfaceView.onViewportFocusChanged`.
    var viewportFocused: Bool = false {
        didSet { if oldValue && !viewportFocused { clearHeld() } }
    }

    /// True while any overlay, drawer, dropdown, or modal
    /// dialog is open on the world screen. Opening an
    /// overlay suppresses world bindings and clears held
    /// keys.
    var overlayOpen: Bool = false {
        didSet { if !oldValue && overlayOpen { clearHeld() } }
    }

    /// Hardware keyboard input is enabled (the Controls
    /// pane toggle; spec V17). When false the router
    /// passes every key through — the keyboard is not a
    /// world input at all, though the gamepad still is.
    var keyboardEnabled: Bool = true

    /// Optional live listener set by the Controls pane while
    /// waiting for the user to press a key (the trunk's
    /// `captureListener`, WorldInput.kt:394).
    @ObservationIgnored var captureListener: ((MacWorldKeyDecision) -> Void)?

    /// Optional callback invoked when Escape cancels
    /// key-rebind capture without overwriting the binding
    /// (WorldInput.kt:397, `captureCancelListener`).
    @ObservationIgnored var captureCancelListener: (() -> Void)?

    /// True while keyboard focus sits on a button inside
    /// the rebind dialog (WorldInput.kt:400).
    var captureDialogButtonFocused: Bool = false

    /// The pointer capture for the current world drag
    /// (D-WF-6). The world view begins it on a world-owned
    /// mouse-down and releases it on mouse-up / Escape /
    /// window resigning key.
    @ObservationIgnored let pointerCapture = MacPointerCapture()

    /// The focus state the pure router reads — the four
    /// gates plus the capture state, as one value.
    var focusState: MacWorldKeyFocusState {
        MacWorldKeyFocusState(
            worldActive: worldActive,
            textInputFocused: textInputFocused,
            viewportFocused: viewportFocused,
            overlayOpen: overlayOpen,
            keyboardEnabled: keyboardEnabled,
            captureActive: captureListener != nil,
            captureCancelAvailable: captureCancelListener != nil,
            captureDialogButtonFocused: captureDialogButtonFocused)
    }

    /// Route a key-down through the pure decision tree.
    /// Returns true when the world view should consume the
    /// key (resolve it to a world action and record it
    /// held); false when the event passes through. Capture
    /// decisions are delivered to the listeners instead of
    /// returning true: `.capture` goes to `captureListener`,
    /// `.cancelCapture` clears the listener and calls
    /// `captureCancelListener`. `event` must be a key-down
    /// (key-up releases a held key — see `handleKeyUp`).
    /// Modifier-only presses return false without touching
    /// any state.
    func handleKeyDown(_ event: NSEvent) -> Bool {
        guard let keyName = MacKeyName.name(for: event) else { return false }
        if isModifierOnly(keyName) { return false }
        let modifiers = MacWorldKeyModifiers(
            shift: event.modifierFlags.contains(.shift),
            control: event.modifierFlags.contains(.control),
            option: event.modifierFlags.contains(.option),
            command: event.modifierFlags.contains(.command))
        switch macWorldKeyDecision(
            state: focusState,
            keyName: keyName,
            modifiers: modifiers,
            isRepeat: event.isARepeat) {
        case .consume:
            // c639: repeat key-down (auto-repeat) must not
            // invalidate held-key readers again.
            if !heldKeys.contains(keyName) {
                heldKeys.insert(keyName)
            }
            return true
        case .passThrough:
            return false
        case .capture(let name, let shift, let control, let option):
            captureListener?(.capture(
                keyName: name, shift: shift, control: control, option: option))
            return true
        case .cancelCapture:
            captureListener = nil
            captureCancelListener?()
            return true
        }
    }

    /// Release a held key on key-up. Returns true when the
    /// key was held (the world view consumed its down).
    @discardableResult
    func handleKeyUp(_ event: NSEvent) -> Bool {
        guard let keyName = MacKeyName.name(for: event) else { return false }
        return heldKeys.remove(keyName) != nil
    }

    /// Escape while the world view is focused: cancels a
    /// running rebind capture first (D-WF-5); otherwise
    /// releases an active world pointer capture (D-WF-5);
    /// otherwise passes through (the overlay / window
    /// decides — Escape still dismisses a terminal dialog
    /// or the Settings window by standard macOS behaviour).
    /// Returns true when this controller consumed the key.
    func handleEscape() -> Bool {
        if captureListener != nil {
            captureListener = nil
            captureCancelListener?()
            return true
        }
        return pointerCapture.releaseOnEscape()
    }

    /// Clear every held key (D-WF-4). Called by the
    /// `didSet` gates and by the world view on teardown.
    func clearHeld() {
        if !heldKeys.isEmpty { heldKeys.removeAll() }
    }

    /// Stop capture mode without invoking the cancel
    /// callback (the dialog closed another way).
    func stopCapture() {
        captureListener = nil
        captureCancelListener = nil
        captureDialogButtonFocused = false
    }

    private func isModifierOnly(_ keyName: String) -> Bool {
        switch keyName {
        case "shift", "control", "option", "command": return true
        default: return false
        }
    }
}

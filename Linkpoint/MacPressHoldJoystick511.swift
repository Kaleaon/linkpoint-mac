import Foundation

// MARK: - Press-hold + keyboard joystick (mirror cycle 511)
//
// Android PR #372 "Add shared press-and-hold component
// and keyboard joystick controls" (8 files): a shared
// ThemedHoldActionButton (touch hold, Enter/NumPadEnter/
// Space/D-pad-Center keyboard hold with focus-loss and
// dispose release, TalkBack onClick fallback, >=48dp,
// >=3:1 focus ring) adopted by the fire button (64dp,
// accessible activate = bounded KEY_TAP pulse, state
// Firing/Ready) and voice PTT (hold =
// setUserPttState(true/false), activate = toggle, state
// Transmitting/Idle); and VirtualJoystickAccessibility
// (Arrows/WASD + Shift run detent, walk knob 0.65 / run
// 1.0, 350ms discrete step pulse, focus-loss neutral,
// TalkBack custom actions: 4 directional steps + Switch
// to D-Pad, contrast-verified focus ring).
//
// Prior mac credit, untouched: MacVirtualJoystick
// (cycle 338, pointer-drag resolver + feed + view, no
// keyboard on the control), MacWorldInputFocus (world
// WASD routing when the world view owns focus),
// MacFocusRing510 (contrast-verified ring pair),
// MacColorContrast, MacWorldCockpit hold gate. The gap
// was exactly #372's: no shared press-hold state
// machine and no keyboard/VoiceOver operation of the
// joystick control itself. This file is that delta as
// pure policy; live SwiftUI wiring is catch-up, not
// faked. UNVERIFIED-ON-APPLE (no Xcode on this VM).
//
// macOS translation (never an iOS copy):
// - Mouse is a first-class hold source beside keyboard;
//   there is no D-pad Center key, so activation keys
//   are Space / Return / keypad Enter. Full Keyboard
//   Access + VoiceOver replace TalkBack/Switch Access.
// - The joystick keyboard path is scoped to the
//   FOCUSED joystick control in the key window. When
//   the world view owns focus, WASD/arrows belong to
//   MacWorldInputFocus — handling them here too would
//   double-drive movement. Text-field focus and
//   non-key windows never consume movement keys.
// - Window resign-key / focus loss / disappear all
//   release every hold source and neutralise the
//   stick, so nothing sticks across windows (macOS is
//   multi-window; Android has one activity).
// - Focus ring reuses MacFocusRing510's verified pair
//   instead of re-deriving a colour here.

enum MacPressHoldJoystick511 {
    // Android constants, verbatim where they are
    // platform-neutral.
    static let minTargetPt = 48.0
    static let fireDiameterPt = 64.0
    static let walkKnobMagnitude: Float = 0.65
    static let runKnobMagnitude: Float = 1.0
    static let stepPulseMs = 350
    static let focusRingMinRatio = MacColorContrast.wcagAAChrome

    // MARK: Press-and-hold

    /// Keys that hold a focused hold-action control.
    /// Android also lists DirectionCenter (D-pad); a Mac
    /// keyboard has no such key, so it is dropped, not
    /// emulated.
    enum HoldKey: Equatable {
        case space, `return`, keypadEnter, other
    }

    static func isActivationKey(_ key: HoldKey) -> Bool {
        key != .other
    }

    /// What a VoiceOver / Full-Keyboard-Access activate
    /// (a click with no hold) does, per Android call
    /// site: fire fires one bounded pulse, PTT toggles.
    enum AccessibleActivate: Equatable {
        case boundedPulse, toggle, none
    }

    enum HoldKind: Equatable {
        case fire, pushToTalk, generic

        var accessibleActivate: AccessibleActivate {
            switch self {
            case .fire: return .boundedPulse
            case .pushToTalk: return .toggle
            case .generic: return .none
            }
        }

        /// Android state descriptions, verbatim.
        func stateDescription(active: Bool) -> String {
            switch self {
            case .fire: return active ? "Firing" : "Ready"
            case .pushToTalk:
                return active ? "Transmitting" : "Idle"
            case .generic: return active ? "Active" : "Ready"
            }
        }
    }

    /// Independent hold sources. Android tracks
    /// keyboardHeld/pointerHeld but its key handler
    /// releases on ANY activation key-up while active —
    /// releasing the key ends a mouse hold still in
    /// progress (and vice versa via the pointer
    /// finally). A source set fixes that: the action
    /// ends only when the last source releases.
    struct HoldState: Equatable {
        var mouseHeld = false
        var keyboardHeld = false
        var toggledOn = false
        var active: Bool { mouseHeld || keyboardHeld || toggledOn }
    }

    enum HoldEvent: Equatable {
        case mouseDown, mouseUp
        case keyDown(HoldKey), keyUp(HoldKey)
        case accessibleActivate
        case focusLost, windowResignedKey, disappeared
    }

    /// Pure transition. Returns the next state, whether
    /// the event was consumed, and whether the caller
    /// must fire one bounded pulse (fire activate).
    /// Key repeats are consumed without re-starting
    /// (Android: key-down while active is a no-op);
    /// non-activation keys are never consumed, so Tab /
    /// arrows / Escape keep navigating.
    static func reduceHold(
        _ state: HoldState, kind: HoldKind, event: HoldEvent
    ) -> (state: HoldState, consumed: Bool, pulse: Bool) {
        var s = state
        switch event {
        case .mouseDown:
            s.mouseHeld = true
            return (s, true, false)
        case .mouseUp:
            let was = s.mouseHeld
            s.mouseHeld = false
            return (s, was, false)
        case .keyDown(let key):
            guard isActivationKey(key) else {
                return (s, false, false)
            }
            s.keyboardHeld = true
            return (s, true, false)
        case .keyUp(let key):
            guard isActivationKey(key) else {
                return (s, false, false)
            }
            s.keyboardHeld = false
            return (s, true, false)
        case .accessibleActivate:
            switch kind.accessibleActivate {
            case .boundedPulse: return (s, true, true)
            case .toggle:
                s.toggledOn.toggle()
                return (s, true, false)
            case .none: return (s, false, false)
            }
        case .focusLost, .windowResignedKey, .disappeared:
            // Release held sources; an explicit PTT
            // toggle survives focus change (it is a
            // latched state the user chose), held
            // sources never do.
            s.mouseHeld = false
            s.keyboardHeld = false
            return (s, false, false)
        }
    }

    /// Contrast-verified focus-ring colour for a hold
    /// control / joystick (Android
    /// resolveFocusIndicatorColor at WCAG AA chrome
    /// 3:1), via the cycle-510 pair resolver so ring
    /// and halo verify together.
    static func focusRing(
        preferred: MacRGB, surface: MacRGB
    ) -> MacFocusRing510.Pair {
        MacFocusRing510.resolvePair(
            preferred: preferred, cardSurface: surface,
            panelSurface: surface, headerBackground: surface)
    }

    // MARK: Keyboard joystick

    enum Direction: Equatable, Hashable {
        case forward, backward, left, right
    }

    /// Arrows + WASD, Android directionForKey verbatim.
    static func direction(forKeyName name: String) -> Direction? {
        switch name.lowercased() {
        case "up", "w": return .forward
        case "down", "s": return .backward
        case "left", "a": return .left
        case "right", "d": return .right
        default: return nil
        }
    }

    /// Gate: only the focused joystick in the key
    /// window consumes movement keys. Otherwise they
    /// belong to the world input router (or a text
    /// field) and must pass through untouched.
    static func shouldHandleJoystickKeys(
        joystickFocused: Bool, textFieldFocused: Bool,
        isKeyWindow: Bool
    ) -> Bool {
        joystickFocused && !textFieldFocused && isKeyWindow
    }

    /// Android resolveKeysState semantics: opposing
    /// keys cancel; positive horizontal = left; TURN
    /// shapes turnRate, STRAFE shapes strafeDir; Shift
    /// is the run detent only with forward/strafe
    /// (turn-only never runs); walk knob 0.65, run 1.0.
    ///
    /// One deliberate deviation: Android's diagonal
    /// knob is (0.65, 0.65) / (1, 1) — magnitude
    /// 0.92 / 1.41, outside the stick's own unit
    /// circle, so a diagonal walk already crosses the
    /// 0.82 run ring visually while runDetent is
    /// false. Here the knob vector is scaled back to
    /// the walk/run magnitude; the resolved state
    /// (dirs, turn, detent) is unchanged.
    static func resolveKeys(
        pressed: Set<Direction>,
        horizontalMode: MacJoystickHorizontalMode,
        shiftHeld: Bool
    ) -> (state: MacJoystickState, knobX: Float, knobY: Float) {
        let forwardDir = (pressed.contains(.forward) ? 1 : 0)
            + (pressed.contains(.backward) ? -1 : 0)
        let horizDir = (pressed.contains(.left) ? 1 : 0)
            + (pressed.contains(.right) ? -1 : 0)
        if forwardDir == 0 && horizDir == 0 {
            return (.neutral, 0, 0)
        }
        let strafeDir = horizontalMode == .strafe ? horizDir : 0
        let turnRate: Float = horizontalMode == .turn
            ? Float(horizDir) : 0
        let runDetent = shiftHeld
            && (forwardDir != 0 || strafeDir != 0)
        let mag = runDetent ? runKnobMagnitude : walkKnobMagnitude
        var knobX = Float(-horizDir) * mag
        var knobY = Float(forwardDir) * mag
        let knobMag = (knobX * knobX + knobY * knobY).squareRoot()
        if knobMag > mag {
            knobX *= mag / knobMag
            knobY *= mag / knobMag
        }
        return (
            MacJoystickState(
                forwardDir: forwardDir, strafeDir: strafeDir,
                turnRate: turnRate, runDetent: runDetent,
                active: true),
            knobX, knobY)
    }

    /// Android state descriptions, verbatim.
    static func joystickStateDescription(
        _ state: MacJoystickState
    ) -> String {
        if state.runDetent { return "Running" }
        if state.active { return "Moving" }
        return "Neutral"
    }

    static func joystickLabel(
        horizontalMode: MacJoystickHorizontalMode
    ) -> String {
        horizontalMode == .turn
            ? "Virtual movement joystick: drag or use arrow keys to walk, run, and turn"
            : "Virtual movement joystick: drag or use arrow keys to walk, run, and strafe"
    }

    /// VoiceOver custom actions (Android TalkBack
    /// customActions): four directional steps whose
    /// horizontal labels follow the mode, plus Switch
    /// to D-Pad only when a switch handler exists.
    /// Each step is one stepPulseMs pulse.
    static func customActionLabels(
        horizontalMode: MacJoystickHorizontalMode,
        canSwitchToDpad: Bool
    ) -> [String] {
        var labels = ["Move forward", "Move backward"]
        if horizontalMode == .turn {
            labels += ["Turn left", "Turn right"]
        } else {
            labels += ["Strafe left", "Strafe right"]
        }
        if canSwitchToDpad { labels.append("Switch to D-Pad") }
        return labels
    }

    /// A discrete VoiceOver step resolves exactly like
    /// holding that one direction key (walk magnitude,
    /// no run), for stepPulseMs, then neutral.
    static func stepState(
        _ direction: Direction,
        horizontalMode: MacJoystickHorizontalMode
    ) -> (state: MacJoystickState, knobX: Float, knobY: Float) {
        resolveKeys(
            pressed: [direction], horizontalMode: horizontalMode,
            shiftHeld: false)
    }
}

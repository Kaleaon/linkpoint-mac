import Foundation
import SwiftUI

// MARK: - Virtual touch joystick (mirror cycle 338) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// "Linkpoint 2.0.4" release commit; feature commit `a60b1d1c`
// "feat(viewer): add new UI layout packs and movement
// preferences", parent `cea65f1a`):
// `ui/VirtualTouchJoystick.kt` (blob
// `f45ae911eefe2d04585cabe246416c07bdd3d1e0`, 267 lines,
// 10,999 B — re-fetched via the gh.py blob API this cycle
// and verified byte-for-byte against the scope doc),
// `data/SavedAccountProfiles.kt` (blob
// `9863ad16512274e03961f18595b362a083b2f5ca`, enums lines
// 5-28), `data/Prefs.kt` (blob
// `10a46f9e9f8f4fd48556c54624927d67a1461fd9`, movement keys).
// Full scope: Apple goal
// `hidden_files/test-vectors/cycle338-joystick-scope.md`
// (Apple session 895 survey).
//
// This file is the macOS translation of the joystick half:
// the pure resolver (deadzone 0.18, run threshold 0.82,
// TURN/STRAFE semantics verbatim), the two preference
// enums (defaults DPAD / TURN, unknown key → default),
// the six-axis feed mapping into the core's game-control
// channel, the discrete-action fallback, and the
// pointer-drag SwiftUI control. The Settings-window pane
// lives in `MacMovementControlSettings.swift`.
//
// macOS decisions (D-JOY-* — full list in
// `docs/MIRROR-CYCLE-338.md`):
// - D-JOY-1: the resolver is framework-free Swift (no
//   SwiftUI import needed for the math) with the trunk's
//   numbers verbatim — deadzone 0.18, run threshold 0.82,
//   normX = cx/maxRadius, normY = -cy/maxRadius (up =
//   positive forward), mag < deadzone → NEUTRAL(active =
//   true), TURN shapes turnRate as
//   ((|normX|-deadzone)/(1-deadzone)) with positive turn =
//   left (CCW), STRAFE maps strafeDir +/-1 (left +1,
//   right -1), runDetent = mag >= 0.82 && (forwardDir != 0
//   || strafeDir != 0). The knob travel radius is
//   diameter * 0.34, exactly as the trunk computes it.
// - D-JOY-2: the on-screen control is pointer-drag driven
//   (DragGesture — a mouse drag on macOS, not a touch):
//   down begins, drag resolves, release / disappear emits
//   NEUTRAL. There is no haptic on macOS (the trunk's
//   MOVEMENT_PRESS / SELECTION_TICK have no AppKit
//   equivalent for a mouse drag) — the run-detent ring
//   change is the only feedback. Keyboard-driven movement
//   (WASD / arrows via `MacWorldInputFocusController`) is
//   the desktop-native counterpart and already exists.
// - D-JOY-3: the resolved state feeds the session through
//   the core's analog channel,
//   `ViewerSession.feedGameControlInput(axes:buttons:)`
//   (U-55) — the SAME channel the gamepad adapter feeds —
//   NOT a new wire protocol: six SDL-convention axes
//   [LEFT_X, LEFT_Y, RIGHT_X, RIGHT_Y, 0, 0]; the core
//   inverts STRAFE/ADVANCE/TURN (avatarInvert) and
//   bridges them to AT/LEFT/YAW AgentUpdate flags. The
//   0.82 detent ring is visual only on this path: the
//   core's RunState engages FAST_AT past 0.90 and
//   releases below 0.70, so between 0.82 and 0.90 the
//   ring shows run while the wire still walks —
//   recorded honestly, not papered over.
// - D-JOY-4: the discrete fallback maps the resolved
//   state onto the existing `MacGameControlAction` labels
//   (advanceForward/advanceBack, strafeLeft/strafeRight,
//   turnLeft/turnRight, runDetent as the run modifier) for
//   a caller with no session feed. Turn magnitude is lost
//   there — only the sign survives — which is why the
//   feed path is primary.
// - D-JOY-5: theming uses the resolved palette tokens
//   (`MacResolvedTheme`, passed in): surface / primary /
//   tertiary / primaryContainer / tertiaryContainer /
//   surface2 (= surfaceContainerHigh) / outline /
//   outlineVariant / ink2 (= onSurfaceVariant). The
//   trunk's `LocalLinkpointLayout.borderWidth` has no
//   macOS equivalent — the stroke is a fixed 1 pt base
//   with the trunk's 1.4x / 1.8x / 2.2x multipliers.
// - D-JOY-6: no world view exists yet
//   (`MacWorldSurfaceView` is referenced only in
//   comments), so the joystick view renders standalone
//   and the feed call site is the world-view chunk's
//   job — the mapping is specified here, the wiring is
//   not claimed as live.

// MARK: - Preference enums (SavedAccountProfiles.kt:5-28, Prefs.kt)

/// On-screen world movement control style (Android
/// `MovementControlStyle`, SavedAccountProfiles.kt:5-16).
/// Stored under the trunk's key `movement_control_style`
/// as the enum name (`DPAD` / `JOYSTICK`).
enum MacMovementControlStyle: String, CaseIterable, Equatable {
    /// The D-pad (the trunk's default).
    case dpad = "DPAD"
    /// The on-screen virtual joystick.
    case joystick = "JOYSTICK"

    /// The trunk's label.
    var label: String {
        switch self {
        case .dpad: return "D-Pad"
        case .joystick: return "Touch Joystick"
        }
    }

    /// The trunk's short label (used where space is tight).
    var shortLabel: String {
        switch self {
        case .dpad: return "D-Pad"
        case .joystick: return "Joystick"
        }
    }

    /// The trunk's `fromKey`: case-insensitive, trims
    /// whitespace; null / unknown → DPAD (the default).
    static func fromKey(_ raw: String?) -> MacMovementControlStyle {
        guard let raw else { return .dpad }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        return MacMovementControlStyle(rawValue: trimmed.uppercased()) ?? .dpad
    }

    /// The trunk's default.
    static let viewerDefault: MacMovementControlStyle = .dpad
}

/// Horizontal-axis behaviour for the virtual joystick
/// (Android `JoystickHorizontalMode`,
/// SavedAccountProfiles.kt:18-28). Stored under the
/// trunk's key `joystick_horizontal_mode` as the enum
/// name (`TURN` / `STRAFE`).
enum MacJoystickHorizontalMode: String, CaseIterable, Equatable {
    /// Horizontal drag turns the avatar (the default).
    case turn = "TURN"
    /// Horizontal drag strafes the avatar.
    case strafe = "STRAFE"

    /// The trunk's label.
    var label: String {
        switch self {
        case .turn: return "Turn Left / Right"
        case .strafe: return "Strafe Left / Right"
        }
    }

    /// The trunk's `fromKey`: case-insensitive, trims
    /// whitespace; null / unknown → TURN (the default).
    static func fromKey(_ raw: String?) -> MacJoystickHorizontalMode {
        guard let raw else { return .turn }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        return MacJoystickHorizontalMode(rawValue: trimmed.uppercased()) ?? .turn
    }

    /// The trunk's default.
    static let viewerDefault: MacJoystickHorizontalMode = .turn
}

// MARK: - Resolved state (VirtualTouchJoystick.kt: TouchJoystickState)

/// Resolved analog + digital movement state produced by
/// `MacVirtualJoystickMath.resolve` (Android
/// `TouchJoystickState`, VirtualTouchJoystick.kt).
struct MacJoystickState: Equatable {
    /// Forward/back direction: +1 forward, -1 back, 0 none.
    var forwardDir: Int = 0
    /// Strafe direction: +1 left, -1 right, 0 none
    /// (STRAFE mode only).
    var strafeDir: Int = 0
    /// Turn rate in [-1, 1] (TURN mode only): positive =
    /// left (CCW), negative = right (CW), shaped from
    /// |normX| past the deadzone.
    var turnRate: Float = 0
    /// True past the run threshold with a non-zero
    /// forward or strafe direction.
    var runDetent: Bool = false
    /// True while a drag is in progress (including the
    /// dead-zone NEUTRAL); false for the released state.
    var active: Bool = false

    /// The released state (Android `NEUTRAL`).
    static let neutral = MacJoystickState()
}

// MARK: - Pure resolver (VirtualTouchJoystick.kt: VirtualJoystickMath)

/// Pure radial math translating pointer displacement into
/// movement + steering axes (Android
/// `VirtualJoystickMath`, VirtualTouchJoystick.kt).
/// Framework-free: the vectors test this without SwiftUI.
enum MacVirtualJoystickMath {
    /// The trunk's default deadzone (0.18).
    static let defaultDeadzone: Float = 0.18
    /// The trunk's default run threshold (0.82).
    static let defaultRunThreshold: Float = 0.82

    /// Resolve a drag displacement into a joystick state
    /// + the normalised knob position.
    ///
    /// - `dx` / `dy`: the pointer offset from the stick
    ///   centre in points (screen Y increases downward).
    /// - `maxRadius`: the knob travel radius in points
    ///   (the trunk: diameter * 0.34).
    /// - Returns the resolved state and `(normX, normY)`
    ///   in [-1, 1], where normY is positive forward (up).
    ///   A non-positive radius returns NEUTRAL + (0, 0);
    ///   inside the deadzone returns NEUTRAL with
    ///   `active = true` and the (small) normalised
    ///   position, exactly as the trunk does.
    static func resolve(
        dx: Float,
        dy: Float,
        maxRadius: Float,
        horizontalMode: MacJoystickHorizontalMode,
        deadzone: Float = defaultDeadzone,
        runThreshold: Float = defaultRunThreshold
    ) -> (state: MacJoystickState, normX: Float, normY: Float) {
        guard maxRadius > 0.001 else {
            return (.neutral, 0, 0)
        }
        let dist = (dx * dx + dy * dy).squareRoot()
        let clampedDist = min(dist, maxRadius)
        let scale: Float = dist > 0.001 ? clampedDist / dist : 0
        let cx = dx * scale
        let cy = dy * scale
        let normX = min(max(cx / maxRadius, -1), 1)
        // Screen Y increases downward, so up = positive forward.
        let normY = min(max(-cy / maxRadius, -1), 1)
        let mag = min(max(clampedDist / maxRadius, 0), 1)

        if mag < deadzone {
            return (MacJoystickState(active: true), normX, normY)
        }

        let forwardDir: Int
        if normY >= deadzone {
            forwardDir = 1
        } else if normY <= -deadzone {
            forwardDir = -1
        } else {
            forwardDir = 0
        }

        let horizStrength: Float
        if abs(normX) >= deadzone {
            let shaped = min(max((abs(normX) - deadzone) / max(1 - deadzone, 0.01), 0), 1)
            // Positive turn = left (CCW), negative = right (CW).
            horizStrength = normX > 0 ? -shaped : shaped
        } else {
            horizStrength = 0
        }

        let strafeDir: Int
        if horizontalMode == .strafe {
            if normX <= -deadzone {
                strafeDir = 1 // strafe left
            } else if normX >= deadzone {
                strafeDir = -1 // strafe right
            } else {
                strafeDir = 0
            }
        } else {
            strafeDir = 0
        }
        let turnRate: Float = horizontalMode == .turn ? horizStrength : 0
        let runDetent = mag >= runThreshold && (forwardDir != 0 || strafeDir != 0)

        return (
            MacJoystickState(
                forwardDir: forwardDir,
                strafeDir: strafeDir,
                turnRate: turnRate,
                runDetent: runDetent,
                active: true
            ),
            normX,
            normY
        )
    }
}

// MARK: - Session feed mapping (U-55, ViewerSession.feedGameControlInput)

/// The joystick state as the core's six canonical
/// game-control axes (base
/// `ViewerSession.feedGameControlInput`, AVATAR mode,
/// SDL convention: stick up/left negative, order
/// LEFT_X / LEFT_Y / RIGHT_X / RIGHT_Y / L_TRIG /
/// R_TRIG). The core's AVATAR mapping
/// (`defaultGameControlMappings`, base
/// `core/input/GameControl.kt`): STRAFE → LEFT_X,
/// ADVANCE → LEFT_Y, TURN → RIGHT_X, LOOK → RIGHT_Y,
/// with STRAFE / ADVANCE / TURN inverted (avatarInvert),
/// bridged to LEFT / AT / YAW AgentUpdate flags.
///
/// Sign derivation (the core inverts, so the fed value
/// is the SDL deflection): forward is stick-up, so
/// LEFT_Y = -normY (Android normY up = +1, SDL up = -1);
/// strafe-left is stick-left, so LEFT_X = normX in
/// STRAFE mode (Android normX left = -1, SDL left = -1);
/// turn-left is stick-left on the right stick, so
/// RIGHT_X = -turnRate in TURN mode (Android turnRate
/// positive = left, SDL left = -1). The core's
/// `RunState` (engage > 0.90, release < 0.70) applies to
/// max(|STRAFE|, |ADVANCE|) — turn alone never engages
/// run, matching the trunk's runDetent rule. The 0.82
/// detent ring is visual only here: run engages on the
/// wire at 0.90 (D-JOY-3).
enum MacJoystickFeed {
    /// The six feed axes for a resolved state. Buttons
    /// are always empty — the joystick has no buttons.
    static func axes(
        for state: MacJoystickState,
        normX: Float,
        normY: Float,
        horizontalMode: MacJoystickHorizontalMode
    ) -> [Float] {
        let leftX: Float = horizontalMode == .strafe ? normX : 0
        let leftY: Float = -normY
        let rightX: Float = horizontalMode == .turn ? -state.turnRate : 0
        return [leftX, leftY, rightX, 0, 0, 0]
    }

    /// The discrete fallback: the resolved state as the
    /// existing `MacGameControlAction` labels a caller
    /// with no session feed holds down, plus the run
    /// modifier. Turn magnitude is lost here — only the
    /// sign survives — which is why the feed path above
    /// is primary (D-JOY-4).
    static func discreteActions(
        for state: MacJoystickState
    ) -> (actions: [String], run: Bool) {
        var actions: [String] = []
        switch state.forwardDir {
        case 1: actions.append(MacGameControlAction.advanceForward)
        case -1: actions.append(MacGameControlAction.advanceBack)
        default: break
        }
        switch state.strafeDir {
        case 1: actions.append(MacGameControlAction.strafeLeft)
        case -1: actions.append(MacGameControlAction.strafeRight)
        default: break
        }
        if state.turnRate > 0 {
            actions.append(MacGameControlAction.turnLeft)
        } else if state.turnRate < 0 {
            actions.append(MacGameControlAction.turnRight)
        }
        return (actions, state.runDetent)
    }
}

// MARK: - On-screen control (VirtualTouchJoystick.kt: VirtualTouchJoystick)

/// The on-screen virtual thumbstick in macOS parameters
/// (Android `VirtualTouchJoystick`, 136 dp): a
/// pointer-drag control — a mouse drag on macOS, not a
/// touch — that resolves every drag position through
/// `MacVirtualJoystickMath` and reports the state. The
/// drawing mirrors the trunk's Canvas: translucent base
/// ring, run-threshold guide ring at 0.82x, crosshair
/// ticks, knob 0.40x the outer radius. Themed via the
/// resolved palette tokens passed in (D-JOY-5).
///
/// Honest state: this view renders standalone. No world
/// view exists yet, so nothing hosts it on the world
/// screen and no session feed is attached — the
/// Settings pane's preview drives it, and the world-view
/// chunk wires `onStateChanged` to
/// `MacJoystickFeed.axes` + `feedGameControlInput`
/// (D-JOY-6).
struct MacVirtualJoystickView: View {
    /// The horizontal-axis mode (TURN or STRAFE).
    var horizontalMode: MacJoystickHorizontalMode
    /// The resolved palette tokens for the drawing.
    var theme: MacResolvedTheme
    /// Called on every resolved drag position, on
    /// release (NEUTRAL), and on disappear (NEUTRAL).
    var onStateChanged: (MacJoystickState) -> Void = { _ in }
    /// The control diameter (the trunk's 136 dp → 136 pt).
    var diameter: CGFloat = 136

    @State private var knobNormX: Float = 0
    @State private var knobNormY: Float = 0
    @State private var isPressed: Bool = false
    @State private var isRunDetent: Bool = false

    private var maxRadius: CGFloat { diameter * 0.34 }

    private var accessibilityDescription: String {
        if horizontalMode == .turn {
            return "Virtual movement joystick: drag to walk, run, and turn"
        }
        return "Virtual movement joystick: drag to walk, run, and strafe"
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outerRadius = min(size.width, size.height) * 0.46
            let runRingRadius = outerRadius * CGFloat(MacVirtualJoystickMath.defaultRunThreshold)
            let stroke: CGFloat = 1
            Canvas { context, _ in
                // Translucent themed base ring.
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: center.x - outerRadius, y: center.y - outerRadius,
                        width: outerRadius * 2, height: outerRadius * 2)),
                    with: .color(Color(macRGB: theme.surface).opacity(isPressed ? 0.72 : 0.56)))
                // Outer border, highlighting active run detent.
                let borderColor: Color = {
                    if isRunDetent { return Color(macRGB: theme.tertiary) }
                    if isPressed { return Color(macRGB: theme.primary) }
                    return Color(macRGB: theme.outlineVariant).opacity(0.85)
                }()
                context.stroke(
                    Path(ellipseIn: CGRect(
                        x: center.x - outerRadius, y: center.y - outerRadius,
                        width: outerRadius * 2, height: outerRadius * 2)),
                    with: .color(borderColor),
                    lineWidth: isRunDetent ? stroke * 2.2 : stroke * 1.4)
                // Subtle inner run-threshold guide ring.
                context.stroke(
                    Path(ellipseIn: CGRect(
                        x: center.x - runRingRadius, y: center.y - runRingRadius,
                        width: runRingRadius * 2, height: runRingRadius * 2)),
                    with: .color(Color(macRGB: isRunDetent ? theme.tertiary : theme.ink2)
                        .opacity(isRunDetent ? 0.45 : 0.18)),
                    lineWidth: stroke)
                // Crosshair direction ticks.
                let tickInner = outerRadius * 0.72
                let tickOuter = outerRadius * 0.88
                let tickColor = Color(macRGB: theme.ink2).opacity(0.42)
                for (dx, dy) in [(0.0, -1.0), (0.0, 1.0), (-1.0, 0.0), (1.0, 0.0)] {
                    var tick = Path()
                    tick.move(to: CGPoint(
                        x: center.x + CGFloat(dx) * tickInner,
                        y: center.y + CGFloat(dy) * tickInner))
                    tick.addLine(to: CGPoint(
                        x: center.x + CGFloat(dx) * tickOuter,
                        y: center.y + CGFloat(dy) * tickOuter))
                    context.stroke(tick, with: .color(tickColor), lineWidth: stroke * 1.5)
                }
                // Thumbstick knob.
                let knobCenter = CGPoint(
                    x: center.x + CGFloat(knobNormX) * maxRadius,
                    y: center.y - CGFloat(knobNormY) * maxRadius)
                let knobRadius = outerRadius * 0.40
                let knobFill: Color = {
                    if isRunDetent { return Color(macRGB: theme.tertiaryContainer) }
                    if isPressed { return Color(macRGB: theme.primaryContainer) }
                    return Color(macRGB: theme.surface2).opacity(0.94)
                }()
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: knobCenter.x - knobRadius, y: knobCenter.y - knobRadius,
                        width: knobRadius * 2, height: knobRadius * 2)),
                    with: .color(knobFill))
                let knobStroke: Color = {
                    if isRunDetent { return Color(macRGB: theme.tertiary) }
                    if isPressed { return Color(macRGB: theme.primary) }
                    return Color(macRGB: theme.outline)
                }()
                context.stroke(
                    Path(ellipseIn: CGRect(
                        x: knobCenter.x - knobRadius, y: knobCenter.y - knobRadius,
                        width: knobRadius * 2, height: knobRadius * 2)),
                    with: .color(knobStroke),
                    lineWidth: stroke * 1.8)
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: knobCenter.x - knobRadius * 0.24,
                        y: knobCenter.y - knobRadius * 0.24,
                        width: knobRadius * 0.48, height: knobRadius * 0.48)),
                    with: .color(Color(macRGB: isRunDetent ? theme.tertiary
                        : isPressed ? theme.primary : theme.ink2)
                        .opacity(isRunDetent || isPressed ? 1 : 0.65)))
            }
            .frame(width: diameter, height: diameter)
            .accessibilityLabel(accessibilityDescription)
            .accessibilityIdentifier("world_touch_joystick")
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        emitForPosition(value.location, center: center)
                    }
                    .onEnded { _ in
                        knobNormX = 0
                        knobNormY = 0
                        isPressed = false
                        isRunDetent = false
                        onStateChanged(.neutral)
                    }
            )
            .onDisappear {
                onStateChanged(.neutral)
            }
        }
        .frame(width: diameter, height: diameter)
    }

    private func emitForPosition(_ location: CGPoint, center: CGPoint) {
        isPressed = true
        let (state, normX, normY) = MacVirtualJoystickMath.resolve(
            dx: Float(location.x - center.x),
            dy: Float(location.y - center.y),
            maxRadius: Float(maxRadius),
            horizontalMode: horizontalMode)
        knobNormX = normX
        knobNormY = normY
        isRunDetent = state.runDetent
        onStateChanged(state)
    }
}

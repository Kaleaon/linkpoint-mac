import Foundation
import AppKit
import LinkpointBase

// MARK: - WorldScreen movement dispatch, W1–W4 (mirror cycle 346) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c` "feat(viewer): add new UI layout packs
// and movement preferences", v2.0.0.106): `WorldScreen.kt`
// (+748/−479 — the rework) and `WorldInput.kt`
// (`movementPulses`, `releaseAllHoldingKey`), read fresh this
// cycle from the remote compare blobs (the local
// linkpoint-android tree is stale at `3616dcf`, so the /tmp
// c346 blobs are the source, not the local tree). The trunk
// `ViewerSession.setMovement` this dispatch feeds is at
// `ViewerSession.kt:5914` in the same commit; the base
// `ViewerSession.setMovement` is at `ViewerSession.kt:5237`
// (base remote `f251ca87`). Full parity spec + decision list:
// `docs/WORLDSCREEN-DISPATCH-MACOS.md`.
//
// This file is the macOS translation of the DISPATCH half only
// (W1–W4). W5–W9 (cockpit/drawer mounts, joystick toggle,
// Cam/Hover collapse, chat-bar onMessageSent) are the NEXT
// cycle, not this one; the ThemedToolChrome / WorldChatBar
// geometry / AdaptiveSplitCockpit NavChrome branches are the
// queued 4-new-packs piece, not this rework.
//
// macOS parameters throughout (DIFFERENT PARAMETERS RULE —
// never a copy of the iOS shell, never a copy of the Android
// Compose code): keyboard + mouse input (no touch, no
// ACTION_DOWN/ACTION_UP — AppKit `NSEvent` key-down/up with
// `isARepeat`), multi-window resizable desktop UI, first
// responder / key-window focus instead of Compose focus, and
// the future world view's frame loop (CVDisplayLink / Timer)
// instead of a Compose `LaunchedEffect`. The dispatch model,
// the pulse collector, the pad gate, and the focus request
// are pure values the vectors test; the session adapter owns
// the tick and the base `setMovement` call, and the world
// view (which does not exist yet — same as iOS) will drive
// it from its frame loop and its focus callbacks.
//
// What this leg does NOT do (honest omissions, D-C346-7):
// - There is no world viewport on macOS yet, so nothing here
//   is wired to a live view or a live session. The adapter
//   takes the session as an init parameter on purpose (the
//   CameraSessionAdapter precedent): it cannot be used before
//   a session exists, and it never opens a UDP circuit or a
//   login on its own. `MacViewerSession` starts DISCONNECTED
//   and `connect` is the session cycle's work.
// - Base gaps B346-1–B346-4 (from the s905 scope survey) are
//   base follow-ups, NOT carried here: base `setMovement`
//   takes no `turn`, no `mouselook`, no `fromAutoPilot`, has
//   no AutoPilot state, publishes no locomotion snapshot, and
//   runs strafe-only as walk (`keyboardRunning = fast &&
//   forward != 0`). The adapter sends the 6-arg base form
//   and records exactly what it had to drop in
//   `lastSendLoss` — it never claims a turn reached the sim.
// - The turn pulse's camera-orbit half (`pulseTurnStep`
//   orbits the rig by `dir * 0.08` rad) belongs to the future
//   camera rig; the adapter exposes it as the `onTurnOrbit`
//   seam the world view wires to the rig, and the dispatch
//   still carries `turn` in the command for the base call
//   that will take it (B346-1).

// MARK: - Trunk constants (WorldScreen.kt tail, verbatim)

// The dispatch numbers, pinned from the trunk so no chunk
// invents its own. The pad numbers that already live in
// `MacWorldStepInput` (nudge 350 ms, turn step 0.28 rad, zoom
// 1.4 m) are NOT repeated here.
enum MacWorldMovementDispatch {
    /// Movement refresh cadence while input is held (ms) —
    /// `moveRefreshAccumMs >= 96L`, WorldScreen.kt.
    static let refreshMs: Int64 = 96
    /// Yaw-change dispatch threshold with input held (rad) —
    /// `0.02f`, WorldScreen.kt.
    static let yawThresholdWithInput: Float = 0.02
    /// Yaw-change dispatch threshold with no input (rad) —
    /// `0.04f`, WorldScreen.kt.
    static let yawThresholdWithoutInput: Float = 0.04
    /// Hardware-axis deadzone for the resolved -1/0/1 axes —
    /// `> 0.2f`, WorldScreen.kt.
    static let hardwareAxisThreshold: Float = 0.2
    /// Joystick turn-rate threshold for a discrete turn
    /// direction — `> 0.2f`, WorldScreen.kt.
    static let stickTurnThreshold: Float = 0.2
    /// Hardware nav-key tap pulse duration (ms) —
    /// `KEY_TAP_PULSE_MS = 160L`, WorldScreen.kt.
    static let keyTapPulseMs: Int64 = 160
    /// One key-tap turn pulse's orbit step (rad) —
    /// `KEY_TAP_TURN_RAD = 0.08f`, WorldScreen.kt.
    static let keyTapTurnRad: Float = 0.08
    /// DPad press duration at/above which the tap is
    /// suppressed (ms) — `DPAD_HOLD_THRESHOLD_MS = 220L`,
    /// WorldScreen.kt.
    static let dpadHoldThresholdMs: Int64 = 220
    /// Frame step (ms) — `16L` normally, `33L` when battery
    /// saver is on or the renderer targets <= 35 fps,
    /// WorldScreen.kt. The macOS world view applies the
    /// same rule to its frame loop and passes the step to
    /// `tick(elapsedMs:)`.
    static let frameStepMs: Int64 = 16
    static let frameStepMsLowPower: Int64 = 33
}

// MARK: - The movement command (W1)

// One resolved movement command — the trunk
// `setMovement(forward:strafe:up:yaw:fly:fast:turn:
// mouselook:fromAutoPilot:)` call shape
// (`ViewerSession.kt:5914`). `forward` / `strafe` / `up` /
// `turn` are -1 / 0 / 1; `yaw` is radians; `fast` is the run
// flag. `fromAutoPilot` is true only for commands the
// Auto-Pilot controller itself issues — manual input from
// anywhere else cancels Auto-Pilot (trunk :5925-5927), and
// the adapter sets it false for every command it builds.
struct MacMovementCommand: Equatable {
    var forward: Int = 0
    var strafe: Int = 0
    var up: Int = 0
    var turn: Int = 0
    var yaw: Float = 0
    var fly: Bool = false
    var fast: Bool = true
    var mouselook: Bool = false
    var fromAutoPilot: Bool = false

    /// The halt — `setMovement(0, 0)` on deactivate,
    /// WorldScreen.kt. The trunk's two-arg call keeps the
    /// defaults for the rest (up 0, yaw bodyYaw, fly false,
    /// fast true); the adapter passes the last yaw
    /// explicitly because Kotlin defaults do not cross
    /// into Swift.
    static func halt(yaw: Float) -> MacMovementCommand {
        MacMovementCommand(forward: 0, strafe: 0, up: 0, turn: 0,
                           yaw: yaw, fly: false, fast: true,
                           mouselook: false, fromAutoPilot: false)
    }

    /// True when any movement axis is non-zero — the
    /// trunk's `hasInput` (WorldScreen.kt).
    var hasInput: Bool {
        forward != 0 || strafe != 0 || up != 0 || turn != 0
    }
}

// MARK: - Tick inputs + resolution (W1)

// The resolved inputs for one frame-loop tick, as plain
// values so the resolution is a pure function the vectors
// test without a view. Sources, in macOS parameters:
// - Hardware axes: the gamepad axes (GameControl, SDL
//   convention) and the keyboard held keys, already
//   resolved to -1/0/1 directions by the world view from
//   `MacWorldInputFocusController.heldKeys` + the remap.
// - Stick: `MacJoystickState` from the cycle-338 virtual
//   joystick view (mouse drag on macOS, no touch).
// - Pad: the future on-screen DPad's pressed buttons
//   (W6) and the step jobs the pulses feed (W2).
// - `uiTurn`: the DPad turn buttons' held direction.
// - `fly` / `mouselook` / `yaw`: the session/view state.
struct MacMovementSources {
    /// Hardware forward axis (-1/0/1, `moveForward`).
    var hardwareForward: Int = 0
    /// Hardware strafe axis (-1/0/1, `moveStrafe`).
    var hardwareStrafe: Int = 0
    /// Hardware vertical axis (-1/0/1, `moveUp`).
    var hardwareUp: Int = 0
    /// Hardware turn axis (-1/0/1, `turnYaw`).
    var hardwareTurn: Int = 0
    /// The virtual joystick state (cycle 338).
    var stick: MacJoystickState = .neutral
    /// DPad / pad forward button held (and back not held).
    var forwardPressed: Bool = false
    /// DPad / pad back button held (and forward not held).
    var backPressed: Bool = false
    /// Fly up button held (only counts while flying).
    var upPressed: Bool = false
    /// Fly down button held (only counts while flying).
    var downPressed: Bool = false
    /// DPad turn buttons' held direction (-1/0/1).
    var uiTurn: Int = 0
    /// Forward step job value (W2 pulse, -1/0/1).
    var stepForward: Int = 0
    /// Strafe step job value (W2 pulse, -1/0/1).
    var stepStrafe: Int = 0
    /// Turn step job value (W2 pulse, -1/0/1).
    var stepTurn: Int = 0
    /// Vertical step job value (W2 pulse, -1/0/1).
    var stepUp: Int = 0
    /// Flying (the Fly chip).
    var fly: Bool = false
    /// Mouselook camera mode.
    var mouselook: Bool = false
    /// Current body yaw (radians).
    var yaw: Float = 0

    /// Resolve one tick's inputs into the movement command
    /// — the trunk's WorldScreen loop resolution, verbatim
    /// (WorldScreen.kt, the reworked block):
    /// - Stick first: an active stick's forward/strafe
    ///   direction wins over the pad buttons; the stick's
    ///   turn rate past 0.2 becomes a discrete turn
    ///   direction. Strafe is now dispatched from the
    ///   stick (was hardware-only before this commit).
    /// - Hardware axes win over touch/pad on every axis.
    /// - `fast` comes from the stick's run detent while
    ///   the stick is active, else true (the trunk's
    ///   `fastMove`).
    /// - Vertical falls back to the step job even when not
    ///   flying (the trunk's `else -> stepUp` — a tap
    ///   pulse still steps).
    static func resolve(_ sources: MacMovementSources) -> MacMovementCommand {
        let stick = sources.stick
        let touchForward: Int
        if stick.active && stick.forwardDir != 0 {
            touchForward = stick.forwardDir
        } else if sources.forwardPressed && !sources.backPressed {
            touchForward = 1
        } else if sources.backPressed && !sources.forwardPressed {
            touchForward = -1
        } else {
            touchForward = sources.stepForward
        }
        let touchStrafe: Int =
            (stick.active && stick.strafeDir != 0)
            ? stick.strafeDir : sources.stepStrafe
        let stickTurnDir: Int
        if stick.turnRate > MacWorldMovementDispatch.stickTurnThreshold {
            stickTurnDir = 1
        } else if stick.turnRate < -MacWorldMovementDispatch.stickTurnThreshold {
            stickTurnDir = -1
        } else {
            stickTurnDir = 0
        }
        let touchTurn: Int
        if stick.active && stickTurnDir != 0 {
            touchTurn = stickTurnDir
        } else if sources.uiTurn != 0 {
            touchTurn = sources.uiTurn
        } else {
            touchTurn = sources.stepTurn
        }
        let touchUp: Int
        if sources.fly && sources.upPressed && !sources.downPressed {
            touchUp = 1
        } else if sources.fly && sources.downPressed && !sources.upPressed {
            touchUp = -1
        } else {
            touchUp = sources.stepUp
        }
        let forward = sources.hardwareForward != 0 ? sources.hardwareForward : touchForward
        let strafe = sources.hardwareStrafe != 0 ? sources.hardwareStrafe : touchStrafe
        let vertical = sources.hardwareUp != 0 ? sources.hardwareUp : touchUp
        let turn = sources.hardwareTurn != 0 ? sources.hardwareTurn : touchTurn
        let fast = stick.active ? stick.runDetent : true
        return MacMovementCommand(
            forward: forward, strafe: strafe, up: vertical, turn: turn,
            yaw: sources.yaw, fly: sources.fly, fast: fast,
            mouselook: sources.mouselook, fromAutoPilot: false)
    }

    /// Resolve a raw hardware axis value (-1...1) to the
    /// discrete -1/0/1 the trunk uses — `> 0.2f` /
    /// `< -0.2f`, WorldScreen.kt.
    static func discreteAxis(_ value: Float) -> Int {
        if value > MacWorldMovementDispatch.hardwareAxisThreshold { return 1 }
        if value < -MacWorldMovementDispatch.hardwareAxisThreshold { return -1 }
        return 0
    }
}

// MARK: - The W1 dispatch decision

/// The state-change-driven dispatch (W1) — the trunk's
/// `shouldDispatchMovement` (WorldScreen.kt), as a stateful
/// decision the world view's frame loop drives:
///
/// ```
/// shouldDispatch = stateChanged
///   || (hasInput && (refreshAccum >= 96ms || yawChanged))
///   || (!hasInput && yawChanged && autoPilotIdle)
/// ```
///
/// where `stateChanged` is any of forward / strafe / up /
/// turn / fly / mouselook differing from the last dispatched
/// command, and `yawChanged` is |yaw − lastYaw| past 0.02
/// rad with input held, 0.04 without. The old behaviour was
/// a blind dispatch every 96 ms; the rework dispatches
/// immediately on an edge and at most every 96 ms while
/// input is held, so a tap is never eaten by the cadence
/// and a held key never spams the sim.
///
/// Verbatim trunk quirk, recorded not fixed (D-C346-5):
/// the yaw comparison is a raw absolute difference with no
/// ±π wraparound handling — a yaw crossing the wrap
/// dispatches once, spuriously. The trunk does the same.
final class MacMovementDispatcher {
    private var last: MacMovementCommand?
    private var lastYaw: Float = 0
    private var refreshAccumMs: Int64 = 0

    /// One frame-loop tick. Returns the command to send, or
    /// nil when nothing dispatches this tick. `elapsedMs` is
    /// the frame step (16 ms, or 33 ms low-power —
    /// `MacWorldMovementDispatch.frameStepMs*`).
    /// `autoPilotIdle` is true when the Auto-Pilot
    /// controller is idle — the trunk reads
    /// `host.session.autoPilot.value is AutoPilotState.Idle`
    /// (macOS: `MacRadarSessionAdapter.autoPilot == .idle`;
    /// the base has no AutoPilot state yet, B346-2).
    func tick(
        elapsedMs: Int64,
        command: MacMovementCommand,
        autoPilotIdle: Bool
    ) -> MacMovementCommand? {
        let lastCommand = last
        let stateChanged: Bool
        if let lastCommand {
            stateChanged =
                command.forward != lastCommand.forward ||
                command.strafe != lastCommand.strafe ||
                command.up != lastCommand.up ||
                command.turn != lastCommand.turn ||
                command.fly != lastCommand.fly ||
                command.mouselook != lastCommand.mouselook
        } else {
            // Nothing dispatched yet: the first command is a
            // state change (the trunk's lasts start at 0 /
            // false, so a zero first command would not
            // dispatch — but the adapter only ticks while
            // the world is active, and the first tick after
            // activation always carries the current input).
            stateChanged = command.hasInput || command.fly || command.mouselook
        }
        let threshold = command.hasInput
            ? MacWorldMovementDispatch.yawThresholdWithInput
            : MacWorldMovementDispatch.yawThresholdWithoutInput
        let yawChanged = abs(command.yaw - lastYaw) > threshold
        refreshAccumMs += elapsedMs
        let shouldDispatch = stateChanged ||
            (command.hasInput && (refreshAccumMs >= MacWorldMovementDispatch.refreshMs || yawChanged)) ||
            (!command.hasInput && yawChanged && autoPilotIdle)
        guard shouldDispatch else { return nil }
        refreshAccumMs = 0
        last = command
        lastYaw = command.yaw
        return command
    }

    /// The last dispatched command, if any (diagnostics).
    var lastDispatched: MacMovementCommand? { last }

    /// Reset on deactivate — the trunk's
    /// `LaunchedEffect(isActive)` teardown cancels the
    /// step jobs, clears held input, and sends the halt.
    /// The adapter owns the jobs and the halt send; this
    /// only drops the dispatch state.
    func reset() {
        last = nil
        lastYaw = 0
        refreshAccumMs = 0
    }
}

// MARK: - W2: hardware nav-key pulses

/// The eight holdable movement actions that can pulse —
/// the trunk's `WorldAction` cases the pulse collector
/// maps (WorldScreen.kt, `movementPulses.collect`).
/// Directions follow the trunk: strafe left +1 / right −1,
/// turn left +1 / right −1, forward +1 / back −1, up +1 /
/// down −1.
enum MacMovementPulseAction: Equatable, Hashable {
    case moveForward
    case moveBackward
    case strafeLeft
    case strafeRight
    case turnLeft
    case turnRight
    case jumpFlyUp
    case crouchFlyDown
}

/// One emitted pulse: the action, the step duration it
/// holds for (160 ms for a key tap, 350 ms for a pad tap
/// — `STEP_NUDGE_MS`), and, for a turn pulse, the camera
/// orbit step (0.08 rad for a key tap, 0.28 rad for a pad
/// tap — `STEP_TURN_RAD` in `MacWorldStepInput`).
struct MacMovementPulse: Equatable {
    var action: MacMovementPulseAction
    /// How long the step value holds (ms).
    var durationMs: Int64
    /// Camera orbit step for a turn pulse (rad); 0 for
    /// non-turn pulses. The rig applies it; the dispatch
    /// carries the turn.
    var orbitStepRad: Float
}

/// Map a pulse action to its pulse — the trunk's
/// `movementPulses.collect` mapping (WorldScreen.kt).
/// `durationMs` defaults to the key-tap 160 ms; pad taps
/// pass `MacWorldStepInput.nudgeMs` (350) and, for turns,
/// `MacWorldStepInput.turnStepRad` (0.28).
func macMovementPulse(
    for action: MacMovementPulseAction,
    durationMs: Int64 = MacWorldMovementDispatch.keyTapPulseMs,
    orbitStepRad: Float = MacWorldMovementDispatch.keyTapTurnRad
) -> MacMovementPulse {
    switch action {
    case .moveForward, .moveBackward,
         .strafeLeft, .strafeRight,
         .jumpFlyUp, .crouchFlyDown:
        return MacMovementPulse(action: action, durationMs: durationMs, orbitStepRad: 0)
    case .turnLeft, .turnRight:
        return MacMovementPulse(action: action, durationMs: durationMs, orbitStepRad: orbitStepRad)
    }
}

/// The step value a pulse sets, with its expiry — the
/// trunk's `stepFwd` / `stepStrafe` / `stepTurn` / `stepUp`
/// plus the `delay(durationMs)` job that clears it. The
/// adapter owns the clearing task; this value is what the
/// tick reads. Times are wall-clock milliseconds
/// (`Date().timeIntervalSince1970 * 1000`, the clock the
/// session owner already uses).
struct MacStepValue: Equatable {
    /// The step direction (-1/0/1).
    var value: Int = 0
    /// Wall-clock ms at which the step clears (0 = none).
    var expiresAtMs: Int64 = 0

    /// True when a step is held and not yet expired.
    func isActive(nowMs: Int64) -> Bool {
        value != 0 && nowMs < expiresAtMs
    }

    /// The value the tick reads: 0 once expired.
    func value(at nowMs: Int64) -> Int {
        isActive(nowMs: nowMs) ? value : 0
    }
}

/// The pulse collector (W2) — the trunk's
/// `WorldInputController.movementPulses` (`WorldInput.kt`):
/// a first ACTION_DOWN of a holdable key emits a pulse
/// even when ACTION_UP arrives between frame ticks, so a
/// rapid tap always produces a crisp step/turn.
///
/// macOS translation (D-C346-2): AppKit delivers a key-down
/// with `isARepeat == true` for a held key, so "first down"
/// is a down that is NOT a repeat and whose action is not
/// already held; a key-up releases it. There is no Android
/// `repeatCount` — `NSEvent.isARepeat` is the same fact.
/// The collector is keyed by resolved action, never by
/// key code: the remap layer resolves the physical key to
/// the action, and the collector only tracks actions.
///
/// The modifier-change release (WorldInput.kt,
/// `releaseAllHoldingKey` now returns Bool): an ACTION_UP
/// whose modifiers changed still releases a held action
/// bound to that physical key, so movement never sticks.
/// On macOS the world view calls `releaseAll(boundTo:)`
/// on key-up with the event's key code and the current
/// binding map — a key-up for a physical key releases
/// every held action bound to it, whatever the modifiers
/// now say.
final class MacMovementPulseCollector {
    /// Actions currently held (first down seen, no up yet).
    private(set) var heldActions: Set<MacMovementPulseAction> = []

    /// Note a key-down for a holdable action. Returns the
    /// pulse to apply when this is a FIRST down (not a
    /// repeat, action not already held) — nil otherwise.
    /// A repeat down, or a down for an already-held action,
    /// emits nothing (the trunk's `newlyPressed &&
    /// repeatCount == 0`).
    func noteKeyDown(_ action: MacMovementPulseAction, isRepeat: Bool) -> MacMovementPulse? {
        guard !isRepeat else { return nil }
        let newlyPressed = heldActions.insert(action).inserted
        guard newlyPressed else { return nil }
        return macMovementPulse(for: action)
    }

    /// Note a key-up for a holdable action. Returns true
    /// when the action was held (the trunk's `removed`).
    @discardableResult
    func noteKeyUp(_ action: MacMovementPulseAction) -> Bool {
        heldActions.remove(action) != nil
    }

    /// Release every held action bound to a physical key —
    /// the trunk's `releaseAllHoldingKey(cfg, keyCode)`.
    /// `bindings` maps a physical key code (macOS key-code
    /// spelling, D-A11Y-13) to the actions bound to it.
    /// Returns the released actions (empty when none was
    /// held — the trunk's Bool return, widened to the set
    /// so the caller can recompute axes exactly once).
    @discardableResult
    func releaseAll(
        boundTo physicalKey: String,
        bindings: [String: Set<MacMovementPulseAction>]
    ) -> Set<MacMovementPulseAction> {
        guard let bound = bindings[physicalKey] else { return [] }
        let released = heldActions.intersection(bound)
        heldActions.subtract(released)
        return released
    }

    /// Clear every held action (focus loss / overlay open /
    /// deactivate — D-WF-4, the focus controller's rule).
    func clearHeld() {
        heldActions.removeAll()
    }
}

// MARK: - W3: viewport focus request

/// The gates for requesting viewport focus — the trunk's
/// `LaunchedEffect(isActive, anyOverlayOpen,
/// surfaceViewRef)` guard plus the `requestViewportFocus`
/// re-request guard (WorldScreen.kt): request only while
/// the world is active, no overlay is open, and no text
/// input holds focus. `hudFocused` is the trunk's
/// `composeHudFocused` — a HUD chip holding Compose focus.
struct MacViewportFocusGates: Equatable {
    var worldActive: Bool = true
    var overlayOpen: Bool = false
    var textInputFocused: Bool = false
    var hudFocused: Bool = false

    /// True when a focus request may proceed.
    var mayRequest: Bool {
        worldActive && !overlayOpen && !textInputFocused && !hudFocused
    }
}

/// The pure W3 decision — mirrors the trunk's guards:
/// the overlay-close / surface-attach effect requests
/// focus exactly when the gates allow it; a surface
/// touch-down requests it unconditionally (clearing
/// Compose focus first), and a message sent requests it
/// without clearing (W9, next cycle — the chat bar calls
/// this same helper with `clearTextFocus: false`).
func macShouldRequestViewportFocus(
    gates: MacViewportFocusGates,
    onTouchDown: Bool = false
) -> Bool {
    onTouchDown || gates.mayRequest
}

/// The AppKit form of the trunk's `requestViewportFocus`
/// (WorldScreen.kt):
///
/// ```
/// fun requestViewportFocus(clearComposeFocus: Boolean = false) {
///     if (clearComposeFocus) focusManager.clearFocus()
///     composeHudFocused = false
///     surfaceHasViewFocus = true
///     val sv = surfaceViewRef ?: return
///     if (sv.isAttachedToWindow && sv.isVisible) sv.requestFocus()
///     sv.post { if (attached && visible && !composeHudFocused
///         && !textInputFocused) sv.requestFocus() }
/// }
/// ```
///
/// macOS translation (D-C346-3): "clear Compose focus" is
/// resigning the current first responder
/// (`window.makeFirstResponder(nil)`); "the surface
/// requests focus" is `window.makeFirstResponder(worldView)`
/// — the AppKit spelling of `sv.requestFocus()`. The
/// deferred re-request is a `DispatchQueue.main.async`
/// re-check of the same gates (the trunk's `sv.post`).
/// `worldView` is the future world surface view
/// (`MacWorldSurfaceView` when it lands); this helper takes
/// it as a parameter because no view exists yet — it owns
/// no view of its own. Returns false when the view is not
/// attached to a window or not visible (the trunk's
/// `isAttachedToWindow && isVisible` guard); the deferred
/// re-request still runs, so a view that attaches a frame
/// later still gains focus.
///
/// Call sites the world view wires (WorldScreen.kt):
/// surface touch-down (`clearTextFocus: true`), overlay
/// close, message sent (`clearTextFocus: false`, W9), and
/// surface attach / update.
enum MacWorldViewportFocusRequester {
    @discardableResult
    static func requestViewportFocus(
        worldView: NSView,
        clearTextFocus: Bool = false,
        gates: MacViewportFocusGates
    ) -> Bool {
        if clearTextFocus {
            worldView.window?.makeFirstResponder(nil)
        }
        guard let window = worldView.window, worldView.isHiddenOrHasHiddenAncestor == false else {
            return false
        }
        // The trunk's `sv.requestFocus()` — AppKit: make
        // the world view the window's first responder.
        // `window.firstResponder` may already be the view;
        // the call is still the request.
        window.makeFirstResponder(worldView)
        // The trunk's `sv.post { ... }` deferred
        // re-request: re-check the gates on the next main
        // runloop turn, so a focus steal that lands in the
        // same frame does not win.
        DispatchQueue.main.async {
            guard let window = worldView.window,
                  worldView.isHiddenOrHasHiddenAncestor == false,
                  gates.mayRequest else { return }
            window.makeFirstResponder(worldView)
        }
        return true
    }
}

// MARK: - W4: DPad hold suppression

/// The press-duration gate (W4) — the trunk's
/// `DirectionalPadButton` (`WorldScreen.kt`):
/// `pressStartedAtMs` is recorded on press, and `onClick`
/// is suppressed when the press lasted >= 220 ms, because
/// a sustained hold already moves via the loop and only a
/// tap steps.
///
/// macOS translation (D-C346-4): the future on-screen DPad
/// is an AppKit/SwiftUI button, not a Compose
/// `FilledTonalIconButton` — the view records the
/// mouse-down time (`Date`, ms) and consults this gate on
/// click. The keyboard analogue needs no gate: AppKit
/// repeats (`isARepeat`) are the hold, and the pulse
/// collector already refuses repeats (W2), so a held key
/// never re-pulses. Times are wall-clock ms, the same
/// clock the session owner uses.
struct MacPadPressGate: Equatable {
    /// Wall-clock ms the press began (0 = no press).
    private(set) var pressStartedAtMs: Int64 = 0

    /// Record a press start (mouse-down / touch-down).
    mutating func pressBegan(nowMs: Int64) {
        pressStartedAtMs = nowMs
    }

    /// True when the tap must be suppressed — the press
    /// lasted at/above the 220 ms threshold. Clears the
    /// recorded start, whatever the answer (the trunk
    /// zeroes `pressStartedAtMs` on every click).
    mutating func shouldSuppressTap(nowMs: Int64) -> Bool {
        let started = pressStartedAtMs
        pressStartedAtMs = 0
        guard started > 0 else { return false }
        return (nowMs - started) >= MacWorldMovementDispatch.dpadHoldThresholdMs
    }

    /// Clear without consulting (press cancelled).
    mutating func reset() {
        pressStartedAtMs = 0
    }
}

// MARK: - Session adapter (W1–W4 wired to the base session)

/// What the adapter had to drop when sending — the B346-1
/// loss record. Base `setMovement` (base `f251ca87`,
/// :5237) takes `(forward:strafe:up:yaw:fly:fast:)` only:
/// no `turn`, no `mouselook`, no `fromAutoPilot`. A command
/// that carries any of those loses them in the send, and
/// the adapter says so here instead of silently dropping
/// them. `turnDropped` also means the sim never hears the
/// turn — the camera-orbit half still applies locally
/// through `onTurnOrbit`. Clears on the next send that
/// drops nothing.
struct MacMovementSendLoss: Equatable {
    /// The turn value that did not reach the sim.
    var turn: Int = 0
    /// Whether mouselook did not reach the sim.
    var mouselook: Bool = false
    /// Whether the command was an Auto-Pilot command whose
    /// `fromAutoPilot` did not reach the sim (so the base
    /// did NOT get the "do not cancel Auto-Pilot" marker —
    /// the shell must idle Auto-Pilot itself, which
    /// `MacAutoPilot.manualMovementCancels` already
    /// describes).
    var fromAutoPilot: Bool = false

    /// True when nothing was dropped.
    var isEmpty: Bool {
        turn == 0 && !mouselook && !fromAutoPilot
    }
}

/// The movement dispatch session adapter — owns the W1
/// dispatcher, the W2 pulse collector + step jobs, and the
/// base `setMovement` call, in the adapters' established
/// shape (session as an init parameter; never opens a
/// circuit or a login on its own).
///
/// Driving contract for the future world view (the view
/// does not exist yet — same as iOS):
/// - Call `tick(sources:elapsedMs:autoPilotIdle:)` from
///   the frame loop at 16 ms (33 ms low-power — the
///   trunk's `stepMs` rule).
/// - Feed key-downs through `noteKeyDown(_:isRepeat:)` /
///   `noteKeyUp(_:)` (first down pulses; repeats do not).
/// - Feed key-ups with changed modifiers through
///   `releaseAll(boundTo:bindings:)` so movement never
///   sticks.
/// - Wire `onTurnOrbit` to the camera rig (the turn
///   pulse's orbit half).
/// - Call `deactivate()` when the world goes inactive:
///   step jobs cancel, held input clears, the halt sends.
@MainActor
final class MacWorldMovementSessionAdapter {
    /// The live base session. `connect(result:)` is the
    /// session cycle's work — until then this session sits
    /// in DISCONNECTED and `setMovement` sends nothing
    /// grid-side (base :5248: `sendAgentUpdate` only when
    /// CONNECTED), which is its honest state.
    private let session: LinkpointBase.ViewerSession

    /// The W1 dispatcher.
    private let dispatcher = MacMovementDispatcher()
    /// The W2 pulse collector.
    private let pulseCollector = MacMovementPulseCollector()
    /// The step values the tick reads (W2).
    private var stepForward = MacStepValue()
    private var stepStrafe = MacStepValue()
    private var stepTurn = MacStepValue()
    private var stepUp = MacStepValue()
    /// The clearing tasks for the step values (the trunk's
    /// `fwdStepJob` / `strafeStepJob` / `turnStepJob` /
    /// `upStepJob`).
    private var stepTasks: [Task<Void, Never>] = []
    /// The last yaw dispatched (the halt's yaw).
    private var lastYaw: Float = 0
    /// The W4 pad gate for the on-screen DPad.
    private(set) var padPressGate = MacPadPressGate()
    /// What the last send dropped (B346-1). Nil when the
    /// last send dropped nothing.
    private(set) var lastSendLoss: MacMovementSendLoss?

    /// Called with the orbit step (rad) when a turn pulse
    /// fires — the camera rig's half of `pulseTurnStep`.
    /// The world view sets this; nil until the rig lands.
    var onTurnOrbit: ((Float) -> Void)?

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    /// Wall-clock milliseconds (the session owner's clock).
    private var nowMs: Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    /// One frame-loop tick: resolve the sources, run the W1
    /// dispatch decision, and send when it says so.
    /// Returns the dispatched command, or nil.
    @discardableResult
    func tick(
        sources: MacMovementSources,
        elapsedMs: Int64,
        autoPilotIdle: Bool
    ) -> MacMovementCommand? {
        var fed = sources
        let now = nowMs
        fed.stepForward = stepForward.value(at: now)
        fed.stepStrafe = stepStrafe.value(at: now)
        fed.stepTurn = stepTurn.value(at: now)
        fed.stepUp = stepUp.value(at: now)
        let command = MacMovementSources.resolve(fed)
        guard let dispatched = dispatcher.tick(
            elapsedMs: elapsedMs, command: command, autoPilotIdle: autoPilotIdle) else {
            return nil
        }
        lastYaw = dispatched.yaw
        send(dispatched)
        return dispatched
    }

    /// Send a command to the base session — the trunk's
    /// `host.session.setMovement(...)` (WorldScreen.kt).
    /// Base :5237 takes six args; `turn` / `mouselook` /
    /// `fromAutoPilot` cannot cross and are recorded in
    /// `lastSendLoss` (B346-1) instead of silently dropped.
    func send(_ command: MacMovementCommand) {
        let loss = MacMovementSendLoss(
            turn: command.turn,
            mouselook: command.mouselook,
            fromAutoPilot: command.fromAutoPilot)
        lastSendLoss = loss.isEmpty ? nil : loss
        session.setMovement(
            forward: Int32(command.forward),
            strafe: Int32(command.strafe),
            up: Int32(command.up),
            yaw: command.yaw,
            fly: command.fly,
            fast: command.fast)
    }

    /// Note a key-down for a holdable action; applies the
    /// pulse when it is a first down (W2). Returns the
    /// pulse applied, or nil.
    @discardableResult
    func noteKeyDown(_ action: MacMovementPulseAction, isRepeat: Bool) -> MacMovementPulse? {
        guard let pulse = pulseCollector.noteKeyDown(action, isRepeat: isRepeat) else {
            return nil
        }
        applyPulse(pulse)
        return pulse
    }

    /// Note a key-up for a holdable action.
    @discardableResult
    func noteKeyUp(_ action: MacMovementPulseAction) -> Bool {
        pulseCollector.noteKeyUp(action)
    }

    /// Release every held action bound to a physical key
    /// (modifier-change key-up, W2). Returns the released
    /// actions.
    @discardableResult
    func releaseAll(
        boundTo physicalKey: String,
        bindings: [String: Set<MacMovementPulseAction>]
    ) -> Set<MacMovementPulseAction> {
        pulseCollector.releaseAll(boundTo: physicalKey, bindings: bindings)
    }

    /// Apply a pulse: set the step value for its duration
    /// and schedule its clear (the trunk's `pulse*Step`
    /// jobs). A turn pulse also fires the camera-orbit seam.
    func applyPulse(_ pulse: MacMovementPulse) {
        let now = nowMs
        let expires = now + pulse.durationMs
        switch pulse.action {
        case .moveForward:
            stepForward = MacStepValue(value: 1, expiresAtMs: expires)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepForward = MacStepValue() }
        case .moveBackward:
            stepForward = MacStepValue(value: -1, expiresAtMs: expires)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepForward = MacStepValue() }
        case .strafeLeft:
            stepStrafe = MacStepValue(value: 1, expiresAtMs: expires)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepStrafe = MacStepValue() }
        case .strafeRight:
            stepStrafe = MacStepValue(value: -1, expiresAtMs: expires)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepStrafe = MacStepValue() }
        case .turnLeft:
            stepTurn = MacStepValue(value: 1, expiresAtMs: expires)
            onTurnOrbit?(pulse.orbitStepRad)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepTurn = MacStepValue() }
        case .turnRight:
            stepTurn = MacStepValue(value: -1, expiresAtMs: expires)
            onTurnOrbit?(-pulse.orbitStepRad)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepTurn = MacStepValue() }
        case .jumpFlyUp:
            stepUp = MacStepValue(value: 1, expiresAtMs: expires)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepUp = MacStepValue() }
        case .crouchFlyDown:
            stepUp = MacStepValue(value: -1, expiresAtMs: expires)
            scheduleStepClear(afterMs: pulse.durationMs) { [weak self] in self?.stepUp = MacStepValue() }
        }
    }

    /// The DPad tap decision (W4): record the press start
    /// on mouse-down, consult on click. Returns true when
    /// the click must be suppressed (a sustained hold).
    func padPressBegan() {
        padPressGate.pressBegan(nowMs: nowMs)
    }

    /// True when the DPad click must be suppressed.
    func padTapShouldSuppress() -> Bool {
        padPressGate.shouldSuppressTap(nowMs: nowMs)
    }

    /// Deactivate: cancel the step jobs, clear held input
    /// and dispatch state, and send the halt — the trunk's
    /// `LaunchedEffect(isActive)` teardown (WorldScreen.kt).
    func deactivate() {
        for task in stepTasks { task.cancel() }
        stepTasks.removeAll()
        stepForward = MacStepValue()
        stepStrafe = MacStepValue()
        stepTurn = MacStepValue()
        stepUp = MacStepValue()
        pulseCollector.clearHeld()
        dispatcher.reset()
        send(.halt(yaw: lastYaw))
    }

    /// Schedule a step clear after its duration — the
    /// trunk's `delay(durationMs); stepX = 0` job. The
    /// task is retained so `deactivate()` can cancel it;
    /// a superseded clear is harmless (it only zeroes a
    /// step the tick already reads as expired).
    private func scheduleStepClear(afterMs durationMs: Int64, _ clear: @escaping () -> Void) {
        let task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(durationMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            clear()
            self?.stepTasks.removeAll { $0.isCancelled }
        }
        stepTasks.append(task)
    }
}

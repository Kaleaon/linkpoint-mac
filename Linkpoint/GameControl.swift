import Foundation

// MARK: - Game controller / joystick support (U-55, design §14) — macOS shell side
//
// The shared core owns the model, the defaults, the calibration,
// the translation, and the wire (linkpoint-base `input/GameControl.kt`,
// read at base HEAD f251ca87 "Add linkpointMainScope() shell helper"
// — the head this cycle read it from; the U-55 landing is base
// main a87bd38f, suite 1028):
//
//     canonical axes/buttons, semantic slots, calibration, trigger
//     fan-out/merge, default mode mappings verbatim, keyboard
//     translation, computeServerState/computeActions, run hysteresis,
//     GameControlEngine, region gate
//   + full 32-bit AgentControl table (ALWAYS_RUN deleted — it is
//     NUDGE_AT_POS, bit 19)
//   + GameControlData High 33 send-only + AgentRequestSit High 6
//   + session verbs (feedGameControlInput, setGameControlMode,
//     cursor position/buttons, sit/stand one-pulse,
//     requestSitOnObject)
//
// This file mirrors that shape in Swift and owns only the macOS
// half: the constants and the default mappings the pane displays,
// the calibration rule the vectors check, and the AgentControl
// table the adapter's one-pulse verbs name. The engine, the
// translation, and the send schedule live in the core — this file
// never feeds a session on its own, and where it and the core
// disagree, the core wins and this file is the bug. Nothing here
// touches the framework, so this file compiles without it; the
// adapter is the only file that needs the built framework.
// GameController (GCController / GCExtendedGamepad) is the macOS
// input source; the adapter normalises it to the core's canonical
// axes in SDL convention (stick up/left NEGATIVE, triggers
// one-sided [0, 1]) and feeds it through
// `ViewerSession.feedGameControlInput`.
//
// macOS parameters (translation, never an iOS copy): keyboard-first
// + mouse + gamepad as co-equal inputs; multi-window resizable
// desktop UI; menu bar; App Sandbox (gamepad needs no extra
// entitlement — GCController is a framework call, not a sandbox
// capability; see docs/GAME-CONTROL-MACOS.md). Controller rumble
// is the gamepad's own haptics (GCDeviceHaptics / CoreHaptics),
// not the Mac's Taptic Engine.

// MARK: - Constants (GameControl, GameControl.kt:64-88)

/// The game-control constants, pinned to the core's `GameControl`
/// object (llgamecontrol.h/.cpp @ cf586871).
enum MacGameControl {
    /// The six canonical axes.
    static let axisCount = 6
    /// The 32 canonical buttons.
    static let buttonCount = 32
    /// Full deflection of a canonical axis (S16).
    static let maxAxisValue = 32767
    static let minAxisValue = -32768
    /// Analog→digital threshold in computeAgentActions: 32768/8.
    static let axisThreshold = 4096
    /// Default per-axis dead zone (DEFAULT_AXIS_DEAD_ZONE).
    static let defaultDeadZone = 2048
    static let maxDeadZone = 16384
    static let maxAxisOffset = 16384
    /// Run hysteresis (llgamecontrol.cpp:2383): engage past 90%,
    /// release below 70%.
    static let runEngageFraction: Float = 0.9
    static let runReleaseFraction: Float = 0.7
    /// Server frame rate the GameControlData send is throttled to
    /// (default 45 Hz, clamp [1, 45]).
    static let defaultServerFrameRateHz: Float = 45
    static let minServerFrameRateHz: Float = 1
    /// Resend backoff (llgamecontrol.cpp:550): first resend after
    /// 100 ms, ×4 per resend.
    static let firstResendPeriodMs = 100
    static let resendExpansionRate = 4
}

// MARK: - Modes (GameControlMode, GameControl.kt:96-104)

/// The viewer's game-control mode (llgamecontrol.h
/// AgentControlMode). `wire` is the GameControlData ActionMode;
/// NONE has no wire value and is never sent.
enum MacGameControlMode: Int, CaseIterable, Codable {
    case avatar = 0
    case mouselook = 1
    case flycam = 2
    case captive = 3
    case cursor = 4
    case none = -1

    /// The display name the Settings pane shows.
    var displayName: String {
        switch self {
        case .avatar: return "Avatar"
        case .mouselook: return "Mouselook"
        case .flycam: return "Flycam"
        case .captive: return "Captive"
        case .cursor: return "Cursor"
        case .none: return "None"
        }
    }
}

/// Number of ModeAxes slots packed for `mode`
/// (numSemanticAxesForMode, GameControl.kt:107-112).
func macNumSemanticAxes(for mode: MacGameControlMode) -> Int {
    switch mode {
    case .avatar, .mouselook, .captive: return 5
    case .flycam: return 7
    case .cursor: return 6
    case .none: return 0
    }
}

// MARK: - Canonical axes and buttons

/// The six canonical axes (llgamecontrol.h Axis;
/// message_template GameControlData doc).
enum MacGameControlAxis: Int, CaseIterable {
    case leftX = 0
    case leftY = 1
    case rightX = 2
    case rightY = 3
    case leftTrigger = 4
    case rightTrigger = 5
}

/// The 32 canonical buttons, SDL naming (message_template
/// GameControlData doc). `bit` is the GameControlData button
/// index — SOUTH is bit 0, BUTTON_31 is bit 31.
enum MacGameControlButton: Int, CaseIterable {
    case south = 0
    case east = 1
    case west = 2
    case north = 3
    case select = 4
    case home = 5
    case start = 6
    case leftStick = 7
    case rightStick = 8
    case leftShoulder = 9
    case rightShoulder = 10
    case dpadUp = 11
    case dpadDown = 12
    case dpadLeft = 13
    case dpadRight = 14
    case misc1 = 15
    case paddle1 = 16
    case paddle2 = 17
    case paddle3 = 18
    case paddle4 = 19
    case touchpad = 20
    case button21 = 21
    case button22 = 22
    case button23 = 23
    case button24 = 24
    case button25 = 25
    case button26 = 26
    case button27 = 27
    case button28 = 28
    case button29 = 29
    case button30 = 30
    case button31 = 31

    /// The display name the pane's live readout shows.
    var displayName: String {
        switch self {
        case .south: return "A / South"
        case .east: return "B / East"
        case .west: return "X / West"
        case .north: return "Y / North"
        case .select: return "Select"
        case .home: return "Home"
        case .start: return "Start"
        case .leftStick: return "Left stick (L3)"
        case .rightStick: return "Right stick (R3)"
        case .leftShoulder: return "Left shoulder"
        case .rightShoulder: return "Right shoulder"
        case .dpadUp: return "D-pad up"
        case .dpadDown: return "D-pad down"
        case .dpadLeft: return "D-pad left"
        case .dpadRight: return "D-pad right"
        case .misc1: return "Misc 1"
        case .paddle1: return "Paddle 1"
        case .paddle2: return "Paddle 2"
        case .paddle3: return "Paddle 3"
        case .paddle4: return "Paddle 4"
        case .touchpad: return "Touchpad"
        default: return "Button \(rawValue)"
        }
    }
}

/// Semantic axis slot indices, per mode (message_template
/// GameControlData doc).
enum MacGameControlSemantic {
    // Avatar / Mouselook / Captive.
    static let strafe = 0
    static let advance = 1
    static let turn = 2
    static let look = 3
    static let rise = 4
    // Flycam.
    static let truck = 0
    static let dolly = 1
    static let pan = 2
    static let tilt = 3
    static let boom = 4
    static let roll = 5
    static let zoom = 6
    // Cursor.
    static let cursorDx = 0
    static let cursorDy = 1
    static let cursorPx = 2
    static let cursorPy = 3
    static let cursorNx = 4
    static let cursorNy = 5
}

// MARK: - Calibration (GameControlAxisOptions, GameControl.kt:165-192)

/// Per-axis device options (llgamecontrol.h Options::AxisOptions):
/// multiplier (default 1; −1 inverts), dead zone (default 2048 of
/// 32767, max 16384), offset (default 0, max 16384). The core
/// applies these in `GameControlEngine.feedCanonical`; the shell
/// pushes its settings there through `applySettings` (the adapter)
/// — it never calibrates the fed axes itself, so the fed values
/// and the core's calibrated values can never diverge.
struct MacGameControlAxisOptions: Equatable {
    var multiplier: Int = 1
    var deadZone: Int = MacGameControl.defaultDeadZone
    var offset: Int = 0

    /// computeModifiedValue: clamp((raw + offset) * multiplier),
    /// then zero inside the dead zone. The vectors check this
    /// rule against the core's goldens; the live calibration is
    /// the core's, not this copy's.
    func calibrate(_ raw: Int) -> Int {
        let v = min(max((raw + offset) * multiplier, MacGameControl.minAxisValue), MacGameControl.maxAxisValue)
        return abs(v) < deadZone ? 0 : v
    }
}

/// Fans one bidirectional axis value across the canonical trigger
/// pair (routeAxisValue/storeTriggerPairFanout): the negative part
/// drives the left trigger, the positive part the right trigger.
/// Returns (leftTrigger, rightTrigger), each in [0, 32767].
func macFanOutTriggerPair(_ value: Int) -> (left: Int, right: Int) {
    if value < 0 {
        return (min(-value, MacGameControl.maxAxisValue), 0)
    }
    return (0, min(value, MacGameControl.maxAxisValue))
}

/// The trigger pair merged back into one bidirectional value:
/// right minus left. The DEVICE-ROUTING inverse of
/// `macFanOutTriggerPair` — it is NOT how the semantic slots
/// combine the pair: in `computeServerState` the two halves are
/// separate bindings and the slot takes the strongest (max-wins),
/// so LT 10000 + RT 25000 gives RISE +25000, not +15000 (F55.6).
func macMergeTriggers(leftTrigger: Int, rightTrigger: Int) -> Int {
    min(max(rightTrigger - leftTrigger, MacGameControl.minAxisValue), MacGameControl.maxAxisValue)
}

/// Analog run hysteresis (computeAgentActions): engage past 90%,
/// release below 70%. `movementMagnitude` is the largest
/// |Strafe/Advance| deflection this frame (0..32767). The live
/// hysteresis is the core's `RunState`; this is the rule, for the
/// vectors and for the pane's run indicator when no session is
/// attached — the adapter never maintains its own run state
/// while a session is attached.
func macRunStateAfter(movementMagnitude: Int, currentlyRunning: Bool) -> Bool {
    let fraction = Float(movementMagnitude) / Float(MacGameControl.maxAxisValue)
    if fraction > MacGameControl.runEngageFraction { return true }
    if fraction < MacGameControl.runReleaseFraction { return false }
    return currentlyRunning
}

// MARK: - Action labels and default mappings

/// The viewer's action labels, exactly as in
/// buildDefaultModeMappings. They are the keys of the ModeMappings
/// tables — do not rename them.
enum MacGameControlAction {
    static let strafe = "Strafe left/right"
    static let advance = "Advance forward/back"
    static let turn = "Turn left/right"
    static let look = "Look up/down"
    static let fly = "Fly up/down"
    static let zoomAxis = "Zoom +/-"
    static let scrollAxis = "Scroll +/-"
    static let jump = "Jump"
    static let crouch = "Crouch"
    static let toggleSit = "Toggle sit"
    static let toggleMouseCursor = "Toggle mouse cursor"
    static let toggleSpeak = "Toggle speak"
    static let toggleMouselook = "Toggle mouselook"
    static let toggleFlycam = "Toggle flycam"
    static let toggleFly = "Toggle fly"
    static let advanceForward = "Advance forward"
    static let advanceBack = "Advance back"
    static let strafeLeft = "Strafe left"
    static let strafeRight = "Strafe right"
    static let turnLeft = "Turn left"
    static let turnRight = "Turn right"
    static let lookUp = "Look up"
    static let lookDown = "Look down"
    static let flyUp = "Fly up"
    static let flyDown = "Fly down"
    static let mouseClickLeft = "Mouse click left"
    static let mouseClickRight = "Mouse click right"
    static let esc = "ESC"
    static let scrollPlus = "Scroll +"
    static let scrollMinus = "Scroll -"
    static let zoomPlus = "Zoom +"
    static let zoomMinus = "Zoom -"
    static let mouseLeftRight = "Mouse left/right"
    static let mouseUpDown = "Mouse up/down"
    static let cursorUp = "Cursor up"
    static let cursorDown = "Cursor down"
    static let cursorLeft = "Cursor left"
    static let cursorRight = "Cursor right"
    static let truck = "Truck left/right"
    static let dolly = "Dolly forward/back"
    static let pan = "Pan left/right"
    static let tilt = "Tilt up/down"
    static let boom = "Boom up/down"
    static let rollAxis = "Roll CCW/CW"
    static let zoomInOut = "Zoom in/out"
    static let zoomOut = "Zoom out"
    static let zoomIn = "Zoom in"
    static let panLeft = "Pan left"
    static let panRight = "Pan right"
    static let toggleAltZoom = "Toggle AltZoom"
    static let toggleFollow = "Toggle follow"
    static let reset = "Reset"
    static let unroll = "Unroll"
    static let rollCcw = "Roll CCW"
    static let rollCw = "Roll CW"
    static let orbit = "Orbit"
    static let truckLeft = "Truck left"
    static let truckRight = "Truck right"
    static let dollyForward = "Dolly forward"
    static let dollyBack = "Dolly back"
    static let tiltUp = "Tilt up"
    static let tiltDown = "Tilt down"
    static let boomUp = "Boom up"
    static let boomDown = "Boom down"
    static let sitDown = "Sit down"
    static let standUp = "Stand up"
}

/// What a mode action is bound to: one canonical axis, the
/// trigger pair, or nothing.
enum MacGameControlInput: Equatable {
    case axis(MacGameControlAxis)
    case triggers
    case none
}

/// One mode's action mapping (a ModeMappings entry: axes +
/// buttons + invert + speed factor + enable flag). `speedFactor`
/// ([0.5, 2.0], default 1.0) is a camera-side multiplier — the
/// core carries it and does NOT apply it to the amplitudes; the
/// shell's sensitivity slider is the shell-side equivalent, applied
/// to the fed axes before they reach the core (see the adapter).
struct MacGameControlModeMapping: Equatable {
    var axes: [String: MacGameControlInput]
    var buttons: [String: MacGameControlButton?]
    var invert: Set<String> = []
    var speedFactor: Float = 1
    var enabled: Bool = true
    var flycamRollAllowed: Bool = false
    var flycamCrosshair: Bool = false
    var flycamHideCursor: Bool = true
}

/// The built-in default mappings, verbatim from
/// LLGameControllerManager::buildDefaultModeMappings
/// (llgamecontrol.cpp:713–885). Captive reuses Avatar's mapping
/// (the viewer's own makeMode call). The pane reads these to show
/// what each button does; the live mapping is the core's.
func macDefaultGameControlMappings() -> [MacGameControlMode: MacGameControlModeMapping] {
    let avatarAxes: [String: MacGameControlInput] = [
        MacGameControlAction.strafe: .axis(.leftX),
        MacGameControlAction.advance: .axis(.leftY),
        MacGameControlAction.turn: .axis(.rightX),
        MacGameControlAction.look: .axis(.rightY),
        MacGameControlAction.fly: .triggers,
        MacGameControlAction.zoomAxis: .none,
        MacGameControlAction.scrollAxis: .none,
    ]
    let avatarButtons: [String: MacGameControlButton?] = [
        MacGameControlAction.jump: .south,
        MacGameControlAction.crouch: .east,
        MacGameControlAction.toggleSit: .west,
        MacGameControlAction.toggleMouseCursor: .select,
        MacGameControlAction.toggleSpeak: .home,
        MacGameControlAction.toggleMouselook: .start,
        MacGameControlAction.toggleFlycam: .rightStick,
        MacGameControlAction.advanceForward: .dpadUp,
        MacGameControlAction.advanceBack: .dpadDown,
        MacGameControlAction.strafeLeft: .dpadLeft,
        MacGameControlAction.strafeRight: .dpadRight,
        MacGameControlAction.scrollPlus: nil,
        MacGameControlAction.scrollMinus: nil,
    ]
    let avatarInvert: Set<String> = [
        MacGameControlAction.strafe,
        MacGameControlAction.advance,
        MacGameControlAction.turn,
    ]
    let avatar = MacGameControlModeMapping(axes: avatarAxes, buttons: avatarButtons, invert: avatarInvert)
    var mouselookButtons = avatarButtons
    mouselookButtons[MacGameControlAction.mouseClickLeft] = .leftShoulder
    mouselookButtons[MacGameControlAction.mouseClickRight] = .rightShoulder
    mouselookButtons[MacGameControlAction.esc] = nil
    let mouselook = MacGameControlModeMapping(axes: avatarAxes, buttons: mouselookButtons, invert: avatarInvert)
    let cursorAxes: [String: MacGameControlInput] = [
        MacGameControlAction.mouseLeftRight: .axis(.leftX),
        MacGameControlAction.mouseUpDown: .axis(.leftY),
        MacGameControlAction.turn: .axis(.rightX),
        MacGameControlAction.look: .axis(.rightY),
        MacGameControlAction.fly: .triggers,
    ]
    let cursor = MacGameControlModeMapping(axes: cursorAxes, buttons: mouselookButtons, invert: avatarInvert)
    let flycamAxes: [String: MacGameControlInput] = [
        MacGameControlAction.truck: .axis(.leftX),
        MacGameControlAction.dolly: .axis(.leftY),
        MacGameControlAction.pan: .axis(.rightX),
        MacGameControlAction.tilt: .axis(.rightY),
        MacGameControlAction.boom: .triggers,
        MacGameControlAction.rollAxis: .none,
    ]
    let flycamButtons: [String: MacGameControlButton?] = [
        MacGameControlAction.zoomOut: .south,
        MacGameControlAction.zoomIn: .north,
        MacGameControlAction.toggleMouseCursor: .select,
        MacGameControlAction.toggleFlycam: .rightStick,
        MacGameControlAction.unroll: nil,
        MacGameControlAction.rollCcw: nil,
        MacGameControlAction.rollCw: nil,
        MacGameControlAction.orbit: .rightShoulder,
        MacGameControlAction.esc: nil,
    ]
    let flycamInvert: Set<String> = [
        MacGameControlAction.truck,
        MacGameControlAction.dolly,
        MacGameControlAction.pan,
    ]
    let flycam = MacGameControlModeMapping(axes: flycamAxes, buttons: flycamButtons, invert: flycamInvert)
    return [
        .avatar: avatar,
        .mouselook: mouselook,
        .flycam: flycam,
        .captive: avatar,
        .cursor: cursor,
    ]
}

/// The per-mode ModeButtons slot table (getDefaultButtonSemanticSlots):
/// action label → the canonical button index the DEFAULT mapping
/// assigns it. Derived mechanically from
/// `macDefaultGameControlMappings`, so it stays fixed no matter how
/// the user remaps buttons. NOTE (F55.2): the template doc's Flycam
/// table names bit 4 "Toggle AltZoom" and bit 10 "Roll CW", but the
/// code binds SELECT→"Toggle mouse cursor" and
/// R_SHOULDER→"Orbit" (Roll CCW/CW are unbound by default). The slot
/// INDEX is what scripts see; this table follows the code.
func macDefaultButtonSlots(for mode: MacGameControlMode) -> [String: Int] {
    guard let mapping = macDefaultGameControlMappings()[mode] else { return [:] }
    var out: [String: Int] = [:]
    for (label, button) in mapping.buttons {
        if let button { out[label] = button.rawValue }
    }
    return out
}

// MARK: - One-shot misc actions (avatarMiscButtonBridge, GameControl.kt)

/// One-shot button action → AVATAR_ACTION_* bit
/// (avatarMiscButtonBridge, edge-triggered). The core's
/// `computeActions` fires these on the not-pressed → pressed edge
/// and publishes them on `GameControlActions.miscBits`; the
/// session does NOT consume them — the shell applies them (the
/// adapter dispatches them after each feed).
enum MacGameControlMiscAction {
    static let toggleFly = 1
    static let toggleSit = 2
    static let toggleSpeak = 4
    static let toggleFlycam = 8
    static let toggleMouselook = 16
    static let toggleMouseCursor = 32
    static let escape = 64
}

/// Mouse-button action → AVATAR_MOUSE_BUTTON_* bit
/// (avatarMouseButtonBridge, level-triggered).
enum MacGameControlMouseButton {
    static let left = 1
    static let right = 2
}

/// Flycam one-shot action → FLYCAM_ACTION_* bit
/// (flycamMiscButtonBridge, edge-triggered).
enum MacGameControlFlycamMiscAction {
    static let unroll = 1
    static let escape = 2
}

/// Flycam level-triggered modifier → FLYCAM_MODIFIER_* bit
/// (flycamModifierButtonBridge).
enum MacGameControlFlycamModifier {
    static let orbit = 1
}

// MARK: - AgentControl table (net/Wire.kt, indra_constants.h:290–357)

/// The 32 AGENT_CONTROL_* bits, verbatim from the official
/// viewer's indra_constants.h:290–357 (@ cf586871,
/// post-26.5-release). Bit 19 is AGENT_CONTROL_NUDGE_AT_POS —
/// there is no ALWAYS_RUN anywhere in the viewer (F295.1):
/// "always run" is a client-side setting, and run on the wire is
/// just FAST_AT, driven by the game-control 0.9/0.7 stick-magnitude
/// hysteresis (U-55). The adapter names SIT_ON_GROUND / STAND_UP
/// for the sit/stand one-pulse verbs; the rest of the table is the
/// vectors' pin and the pane's documentation, not a second control
/// path — the flags themselves are set by the core.
enum MacAgentControl {
    static let atPos: Int64 = 0x1
    static let atNeg: Int64 = 0x2
    static let leftPos: Int64 = 0x4
    static let leftNeg: Int64 = 0x8
    static let upPos: Int64 = 0x10
    static let upNeg: Int64 = 0x20
    static let pitchPos: Int64 = 0x40
    static let pitchNeg: Int64 = 0x80
    static let yawPos: Int64 = 0x100
    static let yawNeg: Int64 = 0x200
    static let fastAt: Int64 = 0x400
    static let fastLeft: Int64 = 0x800
    static let fastUp: Int64 = 0x1000
    static let fly: Int64 = 0x2000
    static let stop: Int64 = 0x4000
    static let finishAnim: Int64 = 0x8000
    static let standUp: Int64 = 0x10000
    static let sitOnGround: Int64 = 0x20000
    static let mouselook: Int64 = 0x40000
    static let nudgeAtPos: Int64 = 0x80000
    static let nudgeAtNeg: Int64 = 0x100000
    static let nudgeLeftPos: Int64 = 0x200000
    static let nudgeLeftNeg: Int64 = 0x400000
    static let nudgeUpPos: Int64 = 0x800000
    static let nudgeUpNeg: Int64 = 0x1000000
    static let turnLeft: Int64 = 0x2000000
    static let turnRight: Int64 = 0x4000000
    static let away: Int64 = 0x8000000
    static let lbuttonDown: Int64 = 0x10000000
    static let lbuttonUp: Int64 = 0x20000000
    static let mlLbuttonDown: Int64 = 0x40000000
    static let mlLbuttonUp: Int64 = 0x80000000
}

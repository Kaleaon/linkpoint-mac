import Foundation
import Observation
import SwiftUI

// MARK: - Gamepad controller mapping visualizer (mirror cycle 123) — macOS shell side
//
// The Android half (Kaleaon/Linkpoint-Android remote main
// `738b1860` "feat: add gamepad controller mapping visualizer",
// committed 2026-12-03T22:28:16Z = 16:28:16 CST, parent
// `c3c5a6e0`, tree `8755f001`; CI #55 + Publish #76 success,
// v2.0.0.76 LIVE): `WorldInput.kt` (blob
// `48fe258806ea5ddaa685f9d2968556f2ed9fd1b4`, gamepad surface
// lines 124-480 — `GamepadZone`, `GamepadButtonSpec`,
// `GamepadPreset`, `GamepadButtonCatalog`, `GamepadLiveState`,
// `InputConfig` gamepad fields + `withGamepad*` +
// `matchingGamepadPreset` + `serialize`/`parse`),
// `ControllerMappingDiagram.kt` (blob
// `b022846485adc1751f47b82478683ee0de3b9bba`, NEW +1063 —
// `VisualGameControllerPanel`, the diagram clusters, the
// rebind dialog, the picker grid, `ControllerMappingLabels`),
// `ControlsSettingsScreen.kt` (blob
// `12ebb97027d45bf82f1a49ae735c015e3e553030`, the panel wiring),
// `MoreScreens.kt` (blob
// `87cbdc50546aabd71ea5d99987a36135f0a0d3c3`, the HUD summary
// line), `GamepadVisualMappingTest.kt` (blob
// `a6b0b5eb74e79f4a7a6ede626fbc4497cce33afb`, the five tests
// this file mirrors as vectors V123-1..V123-5 in
// `docs/GAMEPAD-VISUALIZER-MACOS.md`).
// Full parity spec + Android surface table with file:line
// pins: `docs/GAMEPAD-VISUALIZER-MACOS.md` (decisions
// D123-*, vectors V123-*, findings F123-*, open items
// O123-*).
//
// This file is the macOS translation of the mapping MODEL
// only: the physical-button identity, the 24 world actions,
// the two presets, the bindings table with rebind/unbind
// semantics, the serialization round-trip, the live-state
// shape, and the per-account store. The diagram UI lives in
// `GamepadMappingView.swift`; the live GCController binding
// is a follow-up (O123-2), not this chunk.
//
// macOS decisions (D123-* — full list in
// `docs/GAMEPAD-VISUALIZER-MACOS.md`):
// - D123-1: a physical button is identified by its
//   GameController-framework element key (`buttonA`,
//   `leftShoulder`, `dpadUp`, …), NEVER by an Android
//   KeyEvent code. The Android codes are recorded in the
//   parity doc's crosswalk table (verified against
//   android-36 `android.jar`) for vector-checking only —
//   no Swift code here holds one.
// - D123-2: the tuning (deadzone / sensitivity / turn
//   speed / invert / enable) already lives in
//   `MacWorldInputSettings` (cycle 78) and is NOT
//   duplicated here; this model owns the bindings table
//   + the left-stick mode only. The file format keeps the
//   Android v2 shape (`v=2`, `leftStickMode=…`,
//   `g.<ACTION>=<element>`) with the element key in place
//   of the KeyEvent code, so a mapping file reads the same
//   on both platforms up to the button token.
// - D123-3: unbound is the ABSENCE of a key in
//   `bindings` (Swift-native); Android uses 0. The
//   serialize/parse pair writes an empty value for an
//   unbound action, so the file still lists all 24.
// - D123-4: the two triggers are buttons in the
//   visualizer (LT/RT) but AXES in the core U-55 model
//   (`MacGameControlAxis.leftTrigger/rightTrigger`) —
//   `coreButton` is nil for them, and the follow-up
//   binding feeds them as axes, never as canonical
//   buttons. Nothing here re-implements the engine.
// - D123-5: the diagram is native SwiftUI Buttons, not a
//   Canvas drawing — keyboard-focusable and VoiceOver-
//   readable by construction (the Android Canvas needed
//   a separate picker grid for the same access).
// - D123-6: per-account persistence follows the
//   GameControl / WorldInput precedent —
//   `~/Library/Application Support/Linkpoint/
//   GamepadMapping/<account>/gamepad-mapping.txt`, the
//   account segment sanitized by the shared sanitizer,
//   so two accounts on one Mac keep separate mappings.

// MARK: - Physical buttons (WorldInput.kt:154-247, catalog + zones)

/// Visual layout zone on the interactive physical
/// controller diagram (WorldInput.kt:154-158).
enum MacGamepadZone: String, CaseIterable, Codable {
    case shoulders
    case dpad
    case face
    case center
    case sticks
}

/// One physical gamepad button, identified by its
/// GameController-framework element key (D123-1). The raw
/// value is the stable key the serialization format stores
/// and the follow-up GCController binding reads
/// (`GCExtendedGamepad.buttonA`, `.leftShoulder`,
/// `.leftTrigger`, `.dpad.up`, `.buttonOptions`,
/// `.buttonMenu`, `.leftThumbstickButton`, …); it is NOT
/// an Android KeyEvent code and NOT a core canonical
/// index.
enum MacGamepadButton: String, CaseIterable, Codable, Identifiable {
    case leftTrigger = "leftTrigger"
    case leftShoulder = "leftShoulder"
    case rightShoulder = "rightShoulder"
    case rightTrigger = "rightTrigger"
    case dpadUp = "dpadUp"
    case dpadDown = "dpadDown"
    case dpadLeft = "dpadLeft"
    case dpadRight = "dpadRight"
    case buttonY = "buttonY"
    case buttonX = "buttonX"
    case buttonB = "buttonB"
    case buttonA = "buttonA"
    case buttonOptions = "buttonOptions"
    case buttonMenu = "buttonMenu"
    case leftThumbstickButton = "leftThumbstickButton"
    case rightThumbstickButton = "rightThumbstickButton"

    var id: String { rawValue }

    /// The glyph the diagram button shows (WorldInput.kt
    /// `GamepadButtonSpec.shortGlyph`, verbatim).
    var shortGlyph: String {
        switch self {
        case .leftTrigger: return "LT"
        case .leftShoulder: return "LB"
        case .rightShoulder: return "RB"
        case .rightTrigger: return "RT"
        case .dpadUp: return "▲"
        case .dpadDown: return "▼"
        case .dpadLeft: return "◀"
        case .dpadRight: return "▶"
        case .buttonY: return "Y"
        case .buttonX: return "X"
        case .buttonB: return "B"
        case .buttonA: return "A"
        case .buttonOptions: return "View"
        case .buttonMenu: return "Menu"
        case .leftThumbstickButton: return "L3"
        case .rightThumbstickButton: return "R3"
        }
    }

    /// The full name the diagram + VoiceOver show
    /// (WorldInput.kt `GamepadButtonSpec.fullName`, verbatim).
    var fullName: String {
        switch self {
        case .leftTrigger: return "Left Trigger (L2 / LT)"
        case .leftShoulder: return "Left Bumper (L1 / LB)"
        case .rightShoulder: return "Right Bumper (R1 / RB)"
        case .rightTrigger: return "Right Trigger (R2 / RT)"
        case .dpadUp: return "D-Pad Up"
        case .dpadDown: return "D-Pad Down"
        case .dpadLeft: return "D-Pad Left"
        case .dpadRight: return "D-Pad Right"
        case .buttonY: return "Y / Triangle"
        case .buttonX: return "X / Square"
        case .buttonB: return "B / Circle"
        case .buttonA: return "A / Cross"
        case .buttonOptions: return "Select / View"
        case .buttonMenu: return "Start / Menu"
        case .leftThumbstickButton: return "Left Stick Click (L3)"
        case .rightThumbstickButton: return "Right Stick Click (R3)"
        }
    }

    var zone: MacGamepadZone {
        switch self {
        case .leftTrigger, .leftShoulder, .rightShoulder, .rightTrigger:
            return .shoulders
        case .dpadUp, .dpadDown, .dpadLeft, .dpadRight:
            return .dpad
        case .buttonY, .buttonX, .buttonB, .buttonA:
            return .face
        case .buttonOptions, .buttonMenu:
            return .center
        case .leftThumbstickButton, .rightThumbstickButton:
            return .sticks
        }
    }

    /// The Second Life hint the diagram shows under the
    /// button (WorldInput.kt `secondLifeHint`, verbatim).
    var secondLifeHint: String {
        switch self {
        case .leftTrigger: return "SL Zoom Out"
        case .leftShoulder: return "SL Voice Mic"
        case .rightShoulder: return "SL Mouselook"
        case .rightTrigger: return "SL Zoom In"
        case .dpadUp: return "SL Move Forward"
        case .dpadDown: return "SL Move Back"
        case .dpadLeft: return "SL Turn Left"
        case .dpadRight: return "SL Turn Right"
        case .buttonY: return "SL Toggle Fly"
        case .buttonX: return "SL Interact"
        case .buttonB: return "SL Crouch / Fly Down"
        case .buttonA: return "SL Jump / Fly Up"
        case .buttonOptions: return "SL Hide HUD"
        case .buttonMenu: return "SL Quick Menu"
        case .leftThumbstickButton: return "SL Always Run"
        case .rightThumbstickButton: return "SL Reset Camera"
        }
    }

    /// The Android KeyEvent code for this physical button,
    /// verified against android-36 `android.jar`
    /// (`javap -constants android.view.KeyEvent`) — the
    /// crosswalk token for vector-checking against the
    /// Android test only (D123-1). Never used for input:
    /// macOS input reads the GCController element, never
    /// this number.
    var androidKeyCode: Int {
        switch self {
        case .leftTrigger: return 104
        case .leftShoulder: return 102
        case .rightShoulder: return 103
        case .rightTrigger: return 105
        case .dpadUp: return 19
        case .dpadDown: return 20
        case .dpadLeft: return 21
        case .dpadRight: return 22
        case .buttonY: return 100
        case .buttonX: return 99
        case .buttonB: return 97
        case .buttonA: return 96
        case .buttonOptions: return 109
        case .buttonMenu: return 108
        case .leftThumbstickButton: return 106
        case .rightThumbstickButton: return 107
        }
    }

    /// The Android KeyEvent symbolic name for this button
    /// (crosswalk token, same rule as `androidKeyCode`).
    var androidKeyCodeName: String {
        switch self {
        case .leftTrigger: return "KEYCODE_BUTTON_L2"
        case .leftShoulder: return "KEYCODE_BUTTON_L1"
        case .rightShoulder: return "KEYCODE_BUTTON_R1"
        case .rightTrigger: return "KEYCODE_BUTTON_R2"
        case .dpadUp: return "KEYCODE_DPAD_UP"
        case .dpadDown: return "KEYCODE_DPAD_DOWN"
        case .dpadLeft: return "KEYCODE_DPAD_LEFT"
        case .dpadRight: return "KEYCODE_DPAD_RIGHT"
        case .buttonY: return "KEYCODE_BUTTON_Y"
        case .buttonX: return "KEYCODE_BUTTON_X"
        case .buttonB: return "KEYCODE_BUTTON_B"
        case .buttonA: return "KEYCODE_BUTTON_A"
        case .buttonOptions: return "KEYCODE_BUTTON_SELECT"
        case .buttonMenu: return "KEYCODE_BUTTON_START"
        case .leftThumbstickButton: return "KEYCODE_BUTTON_THUMBL"
        case .rightThumbstickButton: return "KEYCODE_BUTTON_THUMBR"
        }
    }

    /// The U-55 core canonical button this physical button
    /// feeds as (D123-4). Nil for the two triggers: the
    /// core models triggers as axes
    /// (`MacGameControlAxis.leftTrigger/rightTrigger`),
    /// not buttons, and the follow-up binding feeds them
    /// as axes.
    var coreButton: MacGameControlButton? {
        switch self {
        case .buttonA: return .south
        case .buttonB: return .east
        case .buttonX: return .west
        case .buttonY: return .north
        case .buttonOptions: return .select
        case .buttonMenu: return .start
        case .leftThumbstickButton: return .leftStick
        case .rightThumbstickButton: return .rightStick
        case .leftShoulder: return .leftShoulder
        case .rightShoulder: return .rightShoulder
        case .dpadUp: return .dpadUp
        case .dpadDown: return .dpadDown
        case .dpadLeft: return .dpadLeft
        case .dpadRight: return .dpadRight
        case .leftTrigger, .rightTrigger: return nil
        }
    }

    /// The spoken label the diagram button carries
    /// (WorldInput.kt `gamepadButtonLabel`, macOS form):
    /// "Pad A", "D-Pad Up", "L1 / LB", "Start / Menu",
    /// "L3 (Left Stick)", "Unbound" for none.
    var spokenLabel: String {
        switch self {
        case .dpadUp: return "D-Pad Up"
        case .dpadDown: return "D-Pad Down"
        case .dpadLeft: return "D-Pad Left"
        case .dpadRight: return "D-Pad Right"
        case .buttonA: return "Pad A"
        case .buttonB: return "Pad B"
        case .buttonX: return "Pad X"
        case .buttonY: return "Pad Y"
        case .leftShoulder: return "L1 / LB"
        case .rightShoulder: return "R1 / RB"
        case .leftTrigger: return "L2 / LT"
        case .rightTrigger: return "R2 / RT"
        case .leftThumbstickButton: return "L3 (Left Stick)"
        case .rightThumbstickButton: return "R3 (Right Stick)"
        case .buttonMenu: return "Start / Menu"
        case .buttonOptions: return "Select / View"
        }
    }
}

/// Metadata for a physical game controller button
/// displayed in the Visual Mapping Interface
/// (WorldInput.kt:163-169 `GamepadButtonSpec`).
struct MacGamepadButtonSpec: Equatable {
    let button: MacGamepadButton
    var shortGlyph: String { button.shortGlyph }
    var fullName: String { button.fullName }
    var zone: MacGamepadZone { button.zone }
    var secondLifeHint: String { button.secondLifeHint }
}

/// Ordered physical gamepad buttons rendered in
/// Linkpoint's Visual Controller Mapper
/// (WorldInput.kt:226-249 `GamepadButtonCatalog`).
enum MacGamepadButtonCatalog {
    /// All 16 physical controls, in the Android catalog
    /// order (shoulders, D-pad, face, center, sticks).
    static let allButtons: [MacGamepadButtonSpec] = [
        .init(button: .leftTrigger),
        .init(button: .leftShoulder),
        .init(button: .rightShoulder),
        .init(button: .rightTrigger),
        .init(button: .dpadUp),
        .init(button: .dpadDown),
        .init(button: .dpadLeft),
        .init(button: .dpadRight),
        .init(button: .buttonY),
        .init(button: .buttonX),
        .init(button: .buttonB),
        .init(button: .buttonA),
        .init(button: .buttonOptions),
        .init(button: .buttonMenu),
        .init(button: .leftThumbstickButton),
        .init(button: .rightThumbstickButton),
    ]

    static func byElement(_ element: String) -> MacGamepadButtonSpec? {
        allButtons.first { $0.button.rawValue == element }
    }

    static func byButton(_ button: MacGamepadButton) -> MacGamepadButtonSpec? {
        allButtons.first { $0.button == button }
    }
}

// MARK: - World actions (WorldInput.kt:28-59)

/// Logical action categories for the Controls & Keybindings
/// settings screen (WorldInput.kt:17-24).
enum MacWorldActionCategory: String, CaseIterable, Codable {
    case movement = "Movement"
    case camera = "Camera"
    case interaction = "Interaction"
    case interface = "Interface"
}

/// Every bindable 3D world action in Linkpoint
/// (WorldInput.kt:28-59 `WorldAction`). The raw value is
/// the Android action name, so the serialization format
/// (`g.<ACTION>=<element>`) lines up with the trunk's
/// `g.<ACTION>=<code>` up to the button token (D123-2).
enum MacWorldAction: String, CaseIterable, Codable {
    case moveForward = "MOVE_FORWARD"
    case moveBackward = "MOVE_BACKWARD"
    case turnLeft = "TURN_LEFT"
    case turnRight = "TURN_RIGHT"
    case strafeLeft = "STRAFE_LEFT"
    case strafeRight = "STRAFE_RIGHT"
    case jumpFlyUp = "JUMP_FLY_UP"
    case crouchFlyDown = "CROUCH_FLY_DOWN"
    case toggleFly = "TOGGLE_FLY"
    case toggleRun = "TOGGLE_RUN"
    case toggleMouselook = "TOGGLE_MOUSELOOK"
    case resetCamera = "RESET_CAMERA"
    case zoomIn = "ZOOM_IN"
    case zoomOut = "ZOOM_OUT"
    case orbitUp = "ORBIT_UP"
    case orbitDown = "ORBIT_DOWN"
    case orbitLeft = "ORBIT_LEFT"
    case orbitRight = "ORBIT_RIGHT"
    case interactReticle = "INTERACT_RETICLE"
    case sitOrStand = "SIT_OR_STAND"
    case toggleVoiceMute = "TOGGLE_VOICE_MUTE"
    case focusChat = "FOCUS_CHAT"
    /// O7-a slice 1 (mirror cycle 138, D-O7-3): renamed from
    /// `TOGGLE_ZEN_HUD` — the old name still parses as an alias
    /// (see `resolve`), serialisation writes the new name.
    case toggleHud = "TOGGLE_HUD"
    case openQuickMenu = "OPEN_QUICK_MENU"

    /// Resolve an action name from a config line, honouring the
    /// O7 D-O7-3 rename alias: old `TOGGLE_ZEN_HUD` lines (written
    /// before the rename) bind `toggleHud`, so old files keep
    /// working; serialisation writes the new name. Unknown names
    /// still resolve to nil (fail-safe skip) — the trunk's
    /// `PcInputConfig.resolveWorldAction` (WorldInput.kt, pc
    /// `c257520`), verbatim.
    static func resolve(_ raw: String) -> MacWorldAction? {
        if raw == "TOGGLE_ZEN_HUD" { return .toggleHud }
        return MacWorldAction(rawValue: raw)
    }

    var label: String {
        switch self {
        case .moveForward: return "Move Forward"
        case .moveBackward: return "Move Backward"
        case .turnLeft: return "Turn Left"
        case .turnRight: return "Turn Right"
        case .strafeLeft: return "Strafe Left"
        case .strafeRight: return "Strafe Right"
        case .jumpFlyUp: return "Jump / Fly Up"
        case .crouchFlyDown: return "Crouch / Fly Down"
        case .toggleFly: return "Toggle Fly"
        case .toggleRun: return "Toggle Always Run"
        case .toggleMouselook: return "Toggle Mouselook"
        case .resetCamera: return "Reset Camera"
        case .zoomIn: return "Zoom In"
        case .zoomOut: return "Zoom Out"
        case .orbitUp: return "Orbit Camera Up"
        case .orbitDown: return "Orbit Camera Down"
        case .orbitLeft: return "Orbit Camera Left"
        case .orbitRight: return "Orbit Camera Right"
        case .interactReticle: return "Touch / Interact Target"
        case .sitOrStand: return "Sit / Stand"
        case .toggleVoiceMute: return "Toggle Voice Mic"
        case .focusChat: return "Focus Local Chat"
        case .toggleHud: return "Hide / Show HUD"
        case .openQuickMenu: return "Open Quick Menu"
        }
    }

    var category: MacWorldActionCategory {
        switch self {
        case .moveForward, .moveBackward, .turnLeft, .turnRight,
             .strafeLeft, .strafeRight, .jumpFlyUp, .crouchFlyDown,
             .toggleFly, .toggleRun:
            return .movement
        case .toggleMouselook, .resetCamera, .zoomIn, .zoomOut,
             .orbitUp, .orbitDown, .orbitLeft, .orbitRight:
            return .camera
        case .interactReticle, .sitOrStand, .toggleVoiceMute:
            return .interaction
        case .focusChat, .toggleHud, .openQuickMenu:
            return .interface
        }
    }

    /// Whether the action is held while active
    /// (WorldInput.kt `isHold`).
    var isHold: Bool {
        switch self {
        case .moveForward, .moveBackward, .turnLeft, .turnRight,
             .strafeLeft, .strafeRight, .jumpFlyUp, .crouchFlyDown,
             .zoomIn, .zoomOut, .orbitUp, .orbitDown, .orbitLeft,
             .orbitRight:
            return true
        default:
            return false
        }
    }

    /// The short label the diagram shows under a button
    /// (ControllerMappingDiagram.kt `shortActionLabel`,
    /// verbatim).
    var shortLabel: String {
        switch self {
        case .moveForward: return "Move Fwd"
        case .moveBackward: return "Move Back"
        case .turnLeft: return "Turn Left"
        case .turnRight: return "Turn Right"
        case .strafeLeft: return "Strafe L"
        case .strafeRight: return "Strafe R"
        case .jumpFlyUp: return "Jump / Up"
        case .crouchFlyDown: return "Crouch / Dn"
        case .toggleFly: return "Toggle Fly"
        case .toggleRun: return "Always Run"
        case .toggleMouselook: return "Mouselook"
        case .resetCamera: return "Reset Cam"
        case .zoomIn: return "Zoom In"
        case .zoomOut: return "Zoom Out"
        case .orbitUp: return "Orbit Up"
        case .orbitDown: return "Orbit Down"
        case .orbitLeft: return "Orbit Left"
        case .orbitRight: return "Orbit Right"
        case .interactReticle: return "Interact"
        case .sitOrStand: return "Sit / Stand"
        case .toggleVoiceMute: return "Voice Mic"
        case .focusChat: return "Local Chat"
        case .toggleHud: return "Hide HUD"
        case .openQuickMenu: return "Quick Menu"
        }
    }
}

/// Short action labels, including the unbound case
/// (ControllerMappingDiagram.kt `ControllerMappingLabels`).
enum MacGamepadMappingLabels {
    static func shortActionLabel(_ action: MacWorldAction?) -> String {
        action?.shortLabel ?? "Unbound"
    }

    static func leftStickSummary(_ mode: MacGamepadLeftStickMode) -> String {
        switch mode {
        case .slStrafe: return "Move & Strafe"
        case .slTurn: return "Move & Turn"
        }
    }

    /// The right-stick role line. The invert flags live in
    /// `MacWorldInputSettings` (cycle 78), not in this
    /// model — the view passes them in (D123-2).
    static func rightStickSummary(invertLookX: Bool, invertLookY: Bool) -> String {
        var out = "Camera Rotate"
        if invertLookY || invertLookX {
            out += " (Inv"
            if invertLookX { out += " X" }
            if invertLookY { out += " Y" }
            out += ")"
        }
        return out
    }
}

// MARK: - Left-stick mode + presets (WorldInput.kt:145-224)

/// How the physical game controller's Left Analog Stick
/// horizontal axis behaves (WorldInput.kt:145-150).
enum MacGamepadLeftStickMode: String, CaseIterable, Codable {
    /// Twin-stick: left stick moves & strafes; right stick
    /// rotates the camera.
    case slStrafe = "SL_STRAFE"
    /// SL Classic: left stick moves & turns like W/A/S/D;
    /// right stick orbits the camera.
    case slTurn = "SL_TURN"

    var label: String {
        switch self {
        case .slStrafe: return "Twin-Stick (Move & Strafe)"
        case .slTurn: return "SL Classic (Move & Turn)"
        }
    }

    var summary: String {
        switch self {
        case .slStrafe: return "Left stick moves & strafes; Right stick rotates camera"
        case .slTurn: return "Left stick moves & turns like W/A/S/D; Right stick orbits camera"
        }
    }
}

/// Standard physical game controller layout presets
/// aligned with Second Life defaults
/// (WorldInput.kt:172-224 `GamepadPreset`).
enum MacGamepadPreset: String, CaseIterable, Codable {
    case slStandard = "SL_STANDARD"
    case slCameraOrbit = "SL_CAMERA_ORBIT"

    var label: String {
        switch self {
        case .slStandard: return "SL Standard"
        case .slCameraOrbit: return "SL Camera & Flycam"
        }
    }

    var summary: String {
        switch self {
        case .slStandard:
            return "Twin-stick movement & camera rotation, A Jump, B Crouch, X Interact, Y Fly, LT/RT Zoom, D-Pad Move"
        case .slCameraOrbit:
            return "Left stick Move & Turn, D-Pad Camera Orbit, LT/RT Zoom, LB Sit/Stand, RB Mouselook, R3 Reset Camera"
        }
    }

    /// The preset's bindings, verbatim from the trunk
    /// (WorldInput.kt:178-195 / 202-219) with the
    /// GameController element in place of the KeyEvent
    /// code. Actions not listed here are unbound in the
    /// preset.
    var bindings: [MacWorldAction: MacGamepadButton] {
        switch self {
        case .slStandard:
            return [
                .jumpFlyUp: .buttonA,
                .crouchFlyDown: .buttonB,
                .interactReticle: .buttonX,
                .toggleFly: .buttonY,
                .toggleVoiceMute: .leftShoulder,
                .toggleMouselook: .rightShoulder,
                .zoomOut: .leftTrigger,
                .zoomIn: .rightTrigger,
                .toggleRun: .leftThumbstickButton,
                .resetCamera: .rightThumbstickButton,
                .moveForward: .dpadUp,
                .moveBackward: .dpadDown,
                .turnLeft: .dpadLeft,
                .turnRight: .dpadRight,
                .openQuickMenu: .buttonMenu,
                .toggleHud: .buttonOptions,
            ]
        case .slCameraOrbit:
            return [
                .jumpFlyUp: .buttonA,
                .crouchFlyDown: .buttonB,
                .interactReticle: .buttonX,
                .toggleFly: .buttonY,
                .sitOrStand: .leftShoulder,
                .toggleMouselook: .rightShoulder,
                .zoomOut: .leftTrigger,
                .zoomIn: .rightTrigger,
                .toggleRun: .leftThumbstickButton,
                .resetCamera: .rightThumbstickButton,
                .orbitUp: .dpadUp,
                .orbitDown: .dpadDown,
                .orbitLeft: .dpadLeft,
                .orbitRight: .dpadRight,
                .openQuickMenu: .buttonMenu,
                .toggleHud: .buttonOptions,
            ]
        }
    }

    var leftStickMode: MacGamepadLeftStickMode {
        switch self {
        case .slStandard: return .slStrafe
        case .slCameraOrbit: return .slTurn
        }
    }
}

// MARK: - Bindings table (WorldInput.kt:262-480, InputConfig gamepad half)

/// The gamepad mapping as the macOS shell holds it: the
/// bindings table + the left-stick mode. The tuning lives
/// in `MacWorldInputSettings` (D123-2); this struct owns
/// no deadzone, sensitivity, or enable flag.
struct MacGamepadMapping: Codable, Equatable {
    /// Physical button per action. Absence means unbound
    /// (D123-3 — the trunk's 0).
    var bindings: [MacWorldAction: MacGamepadButton]
    var leftStickMode: MacGamepadLeftStickMode

    static let viewerDefaults = MacGamepadMapping(
        bindings: MacGamepadPreset.slStandard.bindings,
        leftStickMode: .slStrafe)

    /// Find any OTHER action already bound to
    /// [button] (WorldInput.kt:285-288).
    func findGamepadConflict(action: MacWorldAction, button: MacGamepadButton) -> MacWorldAction? {
        bindings.first { (act, code) in act != action && code == button }?.key
    }

    /// Reverse lookup: which action is currently bound to
    /// physical [button], or nil (WorldInput.kt:291-294).
    func actionForGamepadButton(_ button: MacGamepadButton) -> MacWorldAction? {
        bindings.first { $0.value == button }?.key
    }

    /// Return which preset exactly matches the current
    /// bindings + stick mode, if any (WorldInput.kt:297-301).
    func matchingGamepadPreset() -> MacGamepadPreset? {
        MacGamepadPreset.allCases.first { preset in
            leftStickMode == preset.leftStickMode &&
                MacWorldAction.allCases.allSatisfy { act in
                    bindings[act] == preset.bindings[act]
                }
        }
    }

    /// Bind [action] to [button], clearing any other action
    /// that held [button] first (WorldInput.kt:327-336).
    func withGamepadBinding(action: MacWorldAction, button: MacGamepadButton, replaceConflict: Bool = true) -> MacGamepadMapping {
        var updated = bindings
        if replaceConflict {
            for (act, code) in updated where act != action && code == button {
                updated.removeValue(forKey: act)
            }
        }
        updated[action] = button
        return MacGamepadMapping(bindings: updated, leftStickMode: leftStickMode)
    }

    /// Bind physical [button] to [newAction], clearing any
    /// previous binding on [button]; a nil action unbinds
    /// it (WorldInput.kt:339-349 `withGamepadButtonMapped`).
    func withGamepadButtonMapped(_ button: MacGamepadButton, to newAction: MacWorldAction?) -> MacGamepadMapping {
        var updated = bindings
        for (act, code) in updated where code == button {
            updated.removeValue(forKey: act)
        }
        if let newAction {
            updated[newAction] = button
        }
        return MacGamepadMapping(bindings: updated, leftStickMode: leftStickMode)
    }

    /// Apply a built-in preset (WorldInput.kt:352-355
    /// `withGamepadPreset`).
    func withGamepadPreset(_ preset: MacGamepadPreset) -> MacGamepadMapping {
        MacGamepadMapping(bindings: preset.bindings, leftStickMode: preset.leftStickMode)
    }

    /// The shell's file format, line for line: the version
    /// header, the left-stick mode, then one
    /// `g.<ACTION>=<element>` line per action in
    /// declaration order (empty value = unbound). The
    /// Android v2 shape (WorldInput.kt:357-378) with the
    /// element key in place of the KeyEvent code (D123-2).
    func serialize() -> String {
        var lines = ["# linkpoint-gamepad-mapping v1", "leftStickMode=\(leftStickMode.rawValue)"]
        for action in MacWorldAction.allCases {
            lines.append("g.\(action.rawValue)=\(bindings[action]?.rawValue ?? "")")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Parses the shell's file format with the tolerant
    /// rules (the GameControlSettings precedent): blank
    /// lines, `#` comments and unknown keys are ignored;
    /// a missing or unparseable value fails safe to its
    /// default — an unknown element unbinds that action,
    /// an unknown mode keeps SL_STRAFE, and actions with
    /// no line keep the viewer default.
    static func parse(_ text: String) -> MacGamepadMapping {
        var out = viewerDefaults
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[line.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if key == "leftStickMode" {
                if let mode = MacGamepadLeftStickMode(rawValue: value) {
                    out.leftStickMode = mode
                }
                continue
            }
            guard key.hasPrefix("g.") else { continue }
            guard let action = MacWorldAction.resolve(String(key.dropFirst(2))) else { continue }
            if value.isEmpty {
                out.bindings.removeValue(forKey: action)
            } else if let button = MacGamepadButton(rawValue: value) {
                // A button may only belong to one action: clear
                // any previous owner first (the rebind rule).
                for (act, code) in out.bindings where code == button {
                    out.bindings.removeValue(forKey: act)
                }
                out.bindings[action] = button
            } else {
                out.bindings.removeValue(forKey: action)
            }
        }
        return out
    }
}

// MARK: - Live state (WorldInput.kt:251-260)

/// Live controller button & stick telemetry used by the
/// Visual Controller Mapper in Settings
/// (WorldInput.kt:251-260 `GamepadLiveState`). All-empty
/// until the GCController binding lands (O123-2) — the
/// diagram reads it, nothing fabricates it.
struct MacGamepadLiveState: Equatable {
    var pressedButtons: Set<MacGamepadButton> = []
    var leftStickX: Float = 0
    var leftStickY: Float = 0
    var rightStickX: Float = 0
    var rightStickY: Float = 0
    var leftTrigger: Float = 0
    var rightTrigger: Float = 0
    var lastButton: MacGamepadButton?
}

// MARK: - Settings store (the GameControlSettingsStore precedent)

/// The per-account store for the gamepad mapping. The
/// account follows the login (see `setAccount`); signed
/// out it holds the viewer defaults and writes nothing.
/// Home:
/// `~/Library/Application Support/Linkpoint/GamepadMapping/<account>/gamepad-mapping.txt`
/// (the sandboxed container's Application Support —
/// allowed without an entitlement, the diagnostics
/// precedent; gamepad input itself needs no entitlement
/// either — GCController is a framework call, not a
/// sandbox capability).
@MainActor
@Observable
final class MacGamepadMappingStore {
    private(set) var mapping: MacGamepadMapping

    /// The account these settings belong to (full name,
    /// e.g. "Linkpoint Tester") — the directory name, so
    /// two accounts on one Mac keep separate mappings.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var mappingURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.mappingURL = directory?.appendingPathComponent("gamepad-mapping.txt")
        if let url = mappingURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.mapping = MacGamepadMapping.parse(text)
        } else {
            self.mapping = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the
    /// login changes): reloads that account's file, or the
    /// viewer defaults when it has none. A nil account
    /// clears back to the defaults — another account's
    /// mapping must never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.mappingURL = directory?.appendingPathComponent("gamepad-mapping.txt")
        if let url = mappingURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            mapping = MacGamepadMapping.parse(text)
        } else {
            mapping = .viewerDefaults
        }
    }

    /// Replace the mapping and persist it immediately.
    /// Called from the Settings window; the follow-up
    /// GCController binding picks the new value up on the
    /// next apply. With no account (signed out) the value
    /// still updates in memory but is not written anywhere
    /// — there is no account to file it under.
    func update(_ newValue: MacGamepadMapping) {
        guard newValue != mapping else { return }
        mapping = newValue
        save()
    }

    /// Back to the viewer defaults (SL Standard), persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("GamepadMapping")
            .appendingPathComponent(MacAccessibilitySettingsStore.sanitizedAccount(account))
    }

    private func save() {
        guard let directory, let mappingURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try mapping.serialize().write(
                to: mappingURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("gamepadmapping", "could not save gamepad mapping \(mappingURL.path)", error: error)
        }
    }
}

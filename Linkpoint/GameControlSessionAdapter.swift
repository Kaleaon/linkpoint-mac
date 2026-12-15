import CoreHaptics
import Foundation
import Observation
import GameController
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift
// and the other session adapters) that touches the generated
// framework for game control. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/GAME-CONTROL-MACOS.md — it has NOT been compiled against a
// built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and no live `ViewerSession` exists in the shell yet
// (the session cycle's work), so no live session exists to
// construct this adapter with. The adapter takes the session as an
// init parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `session.gameControlEnabled` — Kotlin `val gameControlEnabled:
//     StateFlow<Boolean>` (ViewerSession.kt:461-462); the `.value`
//     read follows the Voice precedent
//     (`session.voice.availability.value`);
//   * `session.gameControlActions` — Kotlin `val gameControlActions:
//     StateFlow<GameControlActions>` (ViewerSession.kt:465-466); the
//     `.value` read follows the same precedent. `GameControlActions`
//     is a Kotlin data class: `controlFlags` (Kotlin Long → Int64),
//     `isRunning` (Bool), `yawAmplitude` / `pitchAmplitude` /
//     `mouseDx` / `mouseDy` / `zoomAmplitude` / `scrollAmplitude`
//     (Kotlin Float → Float), `miscBits` / `mouseButtonBits`
//     (Kotlin Int → Int32), `flycamChannels` (Kotlin List<Float> →
//     [NSNumber]), `flycamMiscBits` (Int32), `flycamOrbit` (Bool);
//   * `session.feedGameControlInput(axes:buttons:)` — Kotlin
//     `fun feedGameControlInput(axes: List<Float>, buttons:
//     Set<GameControlButton>)` (ViewerSession.kt:5182). Kotlin
//     `List<Float>` crosses as [NSNumber]; Kotlin
//     `Set<GameControlButton>` crosses as
//     Set<LinkpointBase.GameControlButton>;
//   * `LinkpointBase.GameControlButton` — Kotlin enum
//     (GameControl.kt:120-154); Swift cases are the lowercased
//     entry names (`.south` / `.east` / `.west` / `.north` /
//     `.select` / `.home` / `.start` / `.leftStick` /
//     `.rightStick` / `.leftShoulder` / `.rightShoulder` /
//     `.dpadUp` / `.dpadDown` / `.dpadLeft` / `.dpadRight` /
//     `.misc1` / `.paddle1` / `.paddle2` / `.paddle3` / `.paddle4`
//     / `.touchpad` / `.button21` … `.button31`);
//   * `session.setGameControlMode(mode:)` — Kotlin
//     `fun setGameControlMode(mode: GameControlMode)`
//     (ViewerSession.kt:5194); `LinkpointBase.GameControlMode`
//     cases `.avatar` / `.mouselook` / `.flycam` / `.captive` /
//     `.cursor` / `.none`;
//   * `session.setGameControlCursorPosition(pixelX:pixelY:
//     rectWidth:rectHeight:)` — Kotlin `fun
//     setGameControlCursorPosition(pixelX: Int, pixelY: Int,
//     rectWidth: Int, rectHeight: Int)` (ViewerSession.kt:5955);
//     Kotlin Int → Int32;
//   * `session.setGameControlCursorButtons(leftDown:rightDown:)` —
//     Kotlin `fun setGameControlCursorButtons(leftDown: Boolean,
//     rightDown: Boolean)` (ViewerSession.kt:5961);
//   * `session.sitOnGround()` / `session.standUp()` — Kotlin
//     `fun sitOnGround()` / `fun standUp()` (ViewerSession.kt:
//     5971-5985); the one-pulse verbs: one AgentUpdate carrying
//     SIT_ON_GROUND / STAND_UP;
//   * `session.requestSitOnObject(targetId:offset:)` — Kotlin
//     `fun requestSitOnObject(targetId: Uuid, offset: FloatArray?
//     = null)` (ViewerSession.kt:5988). Kotlin `FloatArray?`
//     crosses as an optional array type the header names —
//     confirm whether `offset: nil` compiles as written, and
//     whether the label is `offset:`; `LinkpointBase.Uuid.parse
//     (text:)` — Kotlin companion `Uuid.parse` — follows the
//     TextMode adapter's pinned spelling, confirm it the same way;
//   * `session.gameControl` — Kotlin `val gameControl:
//     GameControlEngine` (ViewerSession.kt:458); `engine.
//     axisOptions` — Kotlin `var axisOptions:
//     List<GameControlAxisOptions>`; `LinkpointBase.
//     GameControlAxisOptions(multiplier:deadZone:offset:)` —
//     Kotlin data class, all three Kotlin Int → Int32 (Kotlin
//     default arguments do NOT cross into Swift, so all three are
//     passed explicitly); `engine.sendToServer` — Kotlin `var
//     sendToServer: Boolean`;
//   * `session.gameControl.mode` — Kotlin `var mode:
//     GameControlMode` with a private setter: read-only from
//     Swift; the mode is set through `setGameControlMode`, never
//     by assigning this.
// Do NOT work around a mismatch by re-implementing the engine,
// the calibration, the translation, or the send schedule in Swift:
// shared behaviour travels via linkpoint-base, always. The shell
// hands the core normalised axes + pressed buttons and reads back
// the RESULT.

// MARK: - Game-control session adapter (U-55)
//
// The macOS GameController-framework adapter over the core input
// surface: it polls the connected controller at 60 Hz, normalises
// the Extended Gamepad profile to the core's canonical axes in SDL
// convention (stick up/left NEGATIVE, triggers one-sided [0, 1]),
// and feeds it through `ViewerSession.feedGameControlInput`. The
// core calibrates (multiplier / dead zone / offset), translates
// the input into AgentUpdate flags (merged with the keyboard
// flags) and GameControlData for scripts, and publishes the
// amplitudes on `gameControlActions` — this adapter reads those
// back and applies the one-shot misc actions the session does NOT
// consume (TOGGLE_SIT / TOGGLE_MOUSELOOK / TOGGLE_FLYCAM /
// TOGGLE_MOUSE_CURSOR / ESCAPE / TOGGLE_FLY / TOGGLE_SPEAK).
//
// macOS parameters: keyboard-first + mouse + gamepad as co-equal
// inputs — the adapter never grabs the keyboard or the mouse, and
// it never claims the controller is the only input. The poll loop
// is a main-run-loop Timer (the ChatHistory 1 s precedent, at
// input rate); connect/disconnect arrive as GameController
// notifications, so nothing polls for controllers. A controller
// with no Extended Gamepad profile (a Micro Gamepad, a Siri
// Remote) is ignored with a status line — it has no sticks to
// feed. Rumble is the gamepad's own haptics (GCDeviceHaptics /
// CoreHaptics), never the Mac's Taptic Engine.

/// The rumble triggers the Games extension names (Nov 30, 2026):
/// rumble on teleport, on IM arrival, on collision, each with its
/// own toggle in the settings. The adapter owns the engine and the
/// entry points; the session cycle wires the entry points to the
/// session flows once the flow observation lands (O-U55-5) —
///
/// the adapter never invents a teleport / IM / collision it did
/// not observe.
enum MacGameControlRumbleTrigger {
    case teleport
    case instantMessage
    case collision
}

/// One rumble pulse: a short CoreHaptics pattern (a transient
/// knock + a brief continuous swell), played on the controller's
/// default haptics locality. Intensity and sharpness are 0...1.
struct MacGameControlRumblePulse {
    var intensity: Float = 0.6
    var sharpness: Float = 0.5
    var duration: TimeInterval = 0.25

    static let teleport = MacGameControlRumblePulse(intensity: 0.8, sharpness: 0.4, duration: 0.35)
    static let instantMessage = MacGameControlRumblePulse(intensity: 0.5, sharpness: 0.7, duration: 0.15)
    static let collision = MacGameControlRumblePulse(intensity: 1.0, sharpness: 0.3, duration: 0.4)
}

@MainActor
@Observable
final class MacGameControlSessionAdapter {
    /// The live mode (starts at the settings' default mode on
    /// attach). The misc dispatch flips it for mouselook /
    /// flycam / cursor; the stored default never moves with it.
    private(set) var mode: MacGameControlMode = .avatar
    /// Whether the current region advertises SimulatorFeatures
    /// `GameControlEnabled` (the U-55 gate — fails closed). Read
    /// from `session.gameControlEnabled.value` on every tick;
    /// false until a region answers, and false on the local
    /// OpenSim (no cap). The gate lives in the core: while it is
    /// closed the core sends no GameControlData at all.
    private(set) var gameControlEnabled: Bool = false
    /// The connected controller's name, or nil when none is
    /// connected (or none has an Extended Gamepad profile).
    private(set) var controllerName: String?
    /// True while a controller with an Extended Gamepad profile
    /// is connected. Input is fed only while this is true.
    private(set) var isControllerConnected: Bool = false
    /// True while a live session is attached. The pane reads "Not
    /// connected" until the session cycle attaches one.
    private(set) var isConnected: Bool = false
    /// The shell-held sitting flag (the TOGGLE_SIT dispatch flips
    /// it). OPTIMISTIC: the core exposes no sitting read-out, so
    /// a lost unreliable AgentUpdate leaves this flag wrong until
    /// the user corrects it with the pane's Sit / Stand buttons
    /// (O-U55-3). Never presented as the simulator's state.
    private(set) var isSitting: Bool = false
    /// The shell-held flying flag (the TOGGLE_FLY dispatch flips
    /// it). The core has no `setFlying` verb — the keyboard path
    /// owns the FLY flag — so this flag is shown, not applied,
    /// until that verb lands (O-U55-4).
    private(set) var isFlying: Bool = false
    /// The last TOGGLE_SPEAK edge, for the voice half to wire:
    /// the adapter publishes the edge; push-to-talk itself is the
    /// voice engine's (U-32), not this chunk's (O-U55-5).
    private(set) var speakToggled: Bool = false
    /// The live normalised axes the pane's test readout shows
    /// ([-1, 1], SDL convention, after sensitivity scaling).
    private(set) var liveAxes: [Float] = Array(repeating: 0, count: MacGameControl.axisCount)
    /// The pressed canonical buttons the pane's test readout
    /// shows, by display name.
    private(set) var livePressedButtons: [String] = []
    /// The running state the core reports (`gameControlActions`
    /// `.isRunning` — the 0.9/0.7 hysteresis). The adapter never
    /// maintains its own run state while attached.
    private(set) var isRunning: Bool = false
    /// The turn / look amplitudes the core reports, for the
    /// pane's read-out (the camera owns their application — there
    /// is no camera model in core, U-61 follow-up).
    private(set) var yawAmplitude: Float = 0
    private(set) var pitchAmplitude: Float = 0
    /// The last feed / dispatch failure, in plain words, or nil
    /// when the last action succeeded. The pane shows this; it
    /// never shows a stack trace.
    private(set) var lastError: String?

    /// One-line status for the menu bar / pane subtitle.
    var statusLine: String {
        if !isConnected { return "No session — controller input is unavailable until login." }
        if !isControllerConnected { return "No controller connected — connect a gamepad to drive the avatar." }
        let gate = gameControlEnabled ? "region offers game control" : "region does not offer game control (local movement only)"
        return "\(controllerName ?? "Controller") — \(mode.displayName) mode, \(gate)."
    }

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var account: String?
    @ObservationIgnored private var settings: MacGameControlSettings = .viewerDefaults
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var activeController: GCController?
    @ObservationIgnored private var hapticEngine: CHHapticEngine?
    @ObservationIgnored private var lastDispatchedMiscBits: Int32 = 0
    @ObservationIgnored private var connectObserver: NSObjectProtocol?
    @ObservationIgnored private var disconnectObserver: NSObjectProtocol?

    init() {
        connectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshController() }
        }
        disconnectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshController() }
        }
        refreshController()
    }

    deinit {
        if let connectObserver { NotificationCenter.default.removeObserver(connectObserver) }
        if let disconnectObserver { NotificationCenter.default.removeObserver(disconnectObserver) }
        pollTimer?.invalidate()
    }

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls this once
    /// a `ViewerSession` exists; until then the adapter holds no
    /// read-out and the pane never feeds. The stored settings are
    /// pushed into the core here (`applySettings`), and the live
    /// mode starts at the settings' default mode.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        isConnected = true
        mode = settings.defaultMode
        applySettings(settings)
        startPolling()
        refreshGate()
    }

    /// Detach on logout / teardown. The read-out clears with the
    /// session; the settings file is untouched, and the core's
    /// engine is left as-is: the next login pushes its own
    /// settings over it on attach.
    func detach() {
        stopPolling()
        session = nil
        if isConnected != false { isConnected = false }
        if gameControlEnabled != false { gameControlEnabled = false }
        if isSitting != false { isSitting = false }
        if isFlying != false { isFlying = false }
        if speakToggled != false { speakToggled = false }
        if isRunning != false { isRunning = false }
        if yawAmplitude != 0 { yawAmplitude = 0 }
        if pitchAmplitude != 0 { pitchAmplitude = 0 }
        liveAxes = Array(repeating: 0, count: MacGameControl.axisCount)
        if livePressedButtons != [] { livePressedButtons = [] }
        lastDispatchedMiscBits = 0
        if lastError != nil { lastError = nil }
    }

    /// Alias the session window's Log Out path uses, matching the
    /// other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Account

    /// Point the adapter at an account (called when the login
    /// changes). It never touches the session: the session cycle
    /// owns attach. The settings themselves live in the store —
    /// the app calls `applySettings(_:)` with the new account's
    /// stored settings immediately after `setAccount` (same
    /// onChange closure), so the core never serves the old
    /// account's dead zones to the new login.
    func setAccount(_ account: String?) {
        self.account = account
    }

    /// Push stored settings into the core — the session cycle's
    /// apply path (the LOD `lodFactor` pattern): the app calls
    /// this after `attach(session:)` and after `setAccount(_:)`,
    /// and the Settings pane's onChange calls it on every
    /// settings change. Guarded to the attached session: with no
    /// session the settings persist only, until the next attach.
    /// The dead zones / inversion go into the core engine's
    /// `axisOptions` (the core calibrates — the shell never
    /// calibrates the fed axes itself); `sendToServer` goes to
    /// the engine's flag; the default mode becomes the live mode
    /// only when it differs (a misc flip mid-session is not
    /// overwritten by a settings save).
    func applySettings(_ settings: MacGameControlSettings) {
        self.settings = settings
        guard let session else { return }
        let options = settings.axisOptions().map { option in
            LinkpointBase.GameControlAxisOptions(
                multiplier: Int32(option.multiplier),
                deadZone: Int32(option.deadZone),
                offset: Int32(option.offset))
        }
        session.gameControl.axisOptions = options
        session.gameControl.sendToServer = settings.sendToServer
        if settings.defaultMode != mode {
            setMode(settings.defaultMode)
        }
    }

    /// Set the live mode (the shell-set rule: the core never
    /// auto-derives CAPTIVE from sitting). A repeated call with
    /// the same mode is a no-op — the core's `setMode` already
    /// guards it, and the mirror must not re-apply a value the
    /// core already holds.
    func setMode(_ newMode: MacGameControlMode) {
        guard newMode != mode else { return }
        mode = newMode
        session?.setGameControlMode(mode: coreMode(newMode))
    }

    // MARK: - Sit / stand (the one-pulse verbs)

    /// Sit on the ground (U-55): one AgentUpdate carrying
    /// SIT_ON_GROUND. The simulator latches the state transition
    /// on receipt; the bit rides exactly one AgentUpdate (a lost
    /// unreliable packet means the sit did not happen — the shell
    /// retries, and the optimistic `isSitting` flag is corrected
    /// by the pane's buttons, O-U55-3).
    func sitOnGround() {
        guard let session else { return }
        session.sitOnGround()
        isSitting = true
        if lastError != nil { lastError = nil }
    }

    /// Stand up (U-55): one AgentUpdate carrying STAND_UP — same
    /// one-pulse rule as `sitOnGround`.
    func standUp() {
        guard let session else { return }
        session.standUp()
        if isSitting != false { isSitting = false }
        if lastError != nil { lastError = nil }
    }

    /// Ask to sit on a specific object (U-55, AgentRequestSit High
    /// 6) — the object UUID in the settings' sit-target field.
    /// A blank field or an unparsable UUID is an error in the
    /// pane, never a call to the session. A controller-button
    /// binding for this verb waits on a profile that exposes the
    /// paddle buttons (O-U55-7): PADDLE1 is unbound in the
    /// viewer's default mapping and would be the natural button,
    /// but the Extended Gamepad profile has no paddle elements,
    /// so the pane's button is the only path today.
    func requestSitOnTarget() {
        let text = settings.sitTargetUuid.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            lastError = "No sit target: enter an object UUID in the Game Controller pane first."
            return
        }
        guard let target = LinkpointBase.Uuid.parse(text: text) else {
            lastError = "“\(text)” is not a UUID — check the sit target and try again."
            return
        }
        session?.requestSitOnObject(targetId: target, offset: nil)
        if lastError != nil { lastError = nil }
    }

    // MARK: - Rumble (the Games extension)

    /// Rumble for a trigger (teleport / IM arrival / collision).
    /// Each trigger has its own toggle in the settings; a trigger
    /// whose toggle is off never rumbles. A controller with no
    /// haptics (or no controller at all) is a silent no-op, never
    /// an error. The session cycle wires these entry points to
    /// the session flows once the flow observation lands
    /// (O-U55-5); the adapter never invents a teleport, an IM, or
    /// a collision it did not observe.
    func rumble(_ trigger: MacGameControlRumbleTrigger) {
        switch trigger {
        case .teleport:
            guard settings.rumbleOnTeleport else { return }
            playRumble(.teleport)
        case .instantMessage:
            guard settings.rumbleOnIm else { return }
            playRumble(.instantMessage)
        case .collision:
            guard settings.rumbleOnCollision else { return }
            playRumble(.collision)
        }
    }

    /// Rumble on teleport — the session cycle's entry point (see
    /// `rumble(_:)`).
    func rumbleTeleport() { rumble(.teleport) }
    /// Rumble on IM arrival — the session cycle's entry point.
    func rumbleIm() { rumble(.instantMessage) }
    /// Rumble on collision — the session cycle's entry point.
    /// No core collision signal exists yet (O-U55-6), so nothing
    /// calls this today.
    func rumbleCollision() { rumble(.collision) }

    // MARK: - Polling

    /// Poll the controller at 60 Hz while attached (the viewer
    /// polls per frame; 60 Hz is the shell's frame rate). The
    /// timer fires on the main run loop; each tick feeds the
    /// session once and dispatches any new misc bits. With no
    /// session, no controller, or settings disabled, the tick is
    /// a no-op that leaves the read-outs as they are.
    private func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollOnce() }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func pollOnce() {
        guard settings.enabled, let session, let gamepad = activeController?.extendedGamepad else {
            liveAxes = Array(repeating: 0, count: MacGameControl.axisCount)
            if livePressedButtons != [] { livePressedButtons = [] }
            return
        }
        // Read the Extended Gamepad profile into normalised axes
        // in SDL convention: Apple reports stick-up as +1 on the
        // Y axes, SDL wants it −1, so the Y axes are negated.
        // Triggers are one-sided [0, 1] in both conventions.
        var axes: [Float] = [
            gamepad.leftThumbstick.xAxis.value,
            -gamepad.leftThumbstick.yAxis.value,
            gamepad.rightThumbstick.xAxis.value,
            -gamepad.rightThumbstick.yAxis.value,
            gamepad.leftTrigger.value,
            gamepad.rightTrigger.value,
        ]
        // The shell-side sensitivity (the core's speedFactor is
        // camera-side and is NOT applied to the amplitudes): scale
        // the fed axes, clamped to [-1, 1].
        let sensitivity = settings.sensitivity
        if sensitivity != 1 {
            axes = axes.map { min(max($0 * sensitivity, -1), 1) }
        }
        let buttons = pressedCanonicalButtons(gamepad)
        if liveAxes != axes { liveAxes = axes }
        if livePressedButtons != buttons.map { $0.displayName }.sorted() { livePressedButtons = buttons.map { $0.displayName }.sorted() }
        // Feed the core: it calibrates (the axisOptions pushed by
        // applySettings), translates to AgentUpdate flags +
        // GameControlData, and publishes the amplitudes.
        session.feedGameControlInput(
            axes: axes.map { NSNumber(value: $0) },
            buttons: Set(buttons.map { coreButton($0) }))
        // Cursor mode: the shell feeds the on-screen cursor
        // position + the hardware mouse buttons (the core has no
        // notion of window geometry). The rect is the key
        // window's content rect until the world view lands (M3),
        // when it becomes the world view's rect — the core's
        // PX/PY slots are pixels from the rect's upper-left.
        if mode == .cursor {
            feedCursorPosition()
        }
        // The core publishes the amplitudes + the one-shot misc
        // bits on gameControlActions; the session does NOT consume
        // the misc bits — the shell applies them here.
        refreshGate()
        let actions = session.gameControlActions.value
        if isRunning != actions.isRunning { isRunning = actions.isRunning }
        if yawAmplitude != actions.yawAmplitude { yawAmplitude = actions.yawAmplitude }
        if pitchAmplitude != actions.pitchAmplitude { pitchAmplitude = actions.pitchAmplitude }
        dispatchMiscBits(actions.miscBits)
    }

    /// Read the region gate from the session. Fails closed in the
    /// core — a region that never answers leaves the gate shut
    /// and no GameControlData is ever sent.
    private func refreshGate() {
        if gameControlEnabled != session?.gameControlEnabled.value ?? false { gameControlEnabled = session?.gameControlEnabled.value ?? false }
    }

    /// Feed the mouse position + buttons for Cursor mode. The
    /// position is the mouse in the key window's content view,
    /// flipped to upper-left origin; with no key window the feed
    /// is skipped, never zero-fed (a zero feed would teleport
    /// the scripted cursor to the corner).
    private func feedCursorPosition() {
        guard let session,
              let window = NSApp.keyWindow,
              let view = window.contentView else { return }
        let screenPoint = NSEvent.mouseLocation
        let windowPoint = window.convertPoint(fromScreen: screenPoint)
        let viewPoint = view.convert(windowPoint, from: nil)
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let pixelX = Int32(viewPoint.x)
        let pixelY = Int32(size.height - viewPoint.y)
        session.setGameControlCursorPosition(
            pixelX: pixelX,
            pixelY: pixelY,
            rectWidth: Int32(size.width),
            rectHeight: Int32(size.height))
        let pressed = NSEvent.pressedMouseButtons
        session.setGameControlCursorButtons(
            leftDown: pressed & 1 != 0,
            rightDown: pressed & 2 != 0)
    }

    /// Dispatch the one-shot misc bits the core published (the
    /// session consumes none of them). Only newly-set bits fire:
    /// the core already edge-triggers per physical button, and
    /// this second edge detect guards against a tick reading the
    /// same published value twice.
    private func dispatchMiscBits(_ miscBits: Int32) {
        let newlySet = miscBits & ~lastDispatchedMiscBits
        lastDispatchedMiscBits = miscBits
        guard newlySet != 0 else { return }
        if newlySet & Int32(MacGameControlMiscAction.toggleSit) != 0 {
            if isSitting { standUp() } else { sitOnGround() }
        }
        if newlySet & Int32(MacGameControlMiscAction.toggleMouselook) != 0 {
            setMode(mode == .mouselook ? .avatar : .mouselook)
        }
        if newlySet & Int32(MacGameControlMiscAction.toggleFlycam) != 0 {
            setMode(mode == .flycam ? .avatar : .flycam)
        }
        if newlySet & Int32(MacGameControlMiscAction.toggleMouseCursor) != 0 {
            setMode(mode == .cursor ? .avatar : .cursor)
        }
        if newlySet & Int32(MacGameControlMiscAction.escape) != 0 {
            setMode(.avatar)
        }
        if newlySet & Int32(MacGameControlMiscAction.toggleFly) != 0 {
            // The core has no setFlying verb (the keyboard path
            // owns the FLY flag), so the flag is shown, not
            // applied, until that verb lands (O-U55-4).
            isFlying.toggle()
        }
        if newlySet & Int32(MacGameControlMiscAction.toggleSpeak) != 0 {
            // Push-to-talk itself is the voice engine's (U-32);
            // the adapter publishes the edge for it to wire
            // (O-U55-5).
            speakToggled.toggle()
        }
    }

    // MARK: - Controller discovery

    /// Pick the active controller: the most recently used one
    /// (`GCController.current`) when it has an Extended Gamepad
    /// profile, else the first connected controller that does.
    /// A Micro Gamepad (Siri Remote) has no sticks to feed and is
    /// skipped with a status line, never fed as a half controller.
    private func refreshController() {
        let candidates: [GCController]
        if let current = GCController.current, current.extendedGamepad != nil {
            candidates = [current] + GCController.controllers().filter { $0 !== current }
        } else {
            candidates = GCController.controllers()
        }
        if let controller = candidates.first(where: { $0.extendedGamepad != nil }) {
            activeController = controller
            if controllerName != controller.vendorName { controllerName = controller.vendorName }
            if isControllerConnected != true { isControllerConnected = true }
            rebuildHapticEngine()
        } else {
            activeController = nil
            if controllerName != GCController.controllers().isEmpty ? nil : "Connected controller has no gamepad profile" { controllerName = GCController.controllers().isEmpty ? nil : "Connected controller has no gamepad profile" }
            if isControllerConnected != false { isControllerConnected = false }
            hapticEngine = nil
        }
    }

    // MARK: - Haptics (GCDeviceHaptics / CoreHaptics)

    /// Build the haptic engine for the active controller, on the
    /// default locality (the handles — what the user expects).
    /// A controller with no haptics leaves the engine nil and
    /// rumble a silent no-op; the engine is rebuilt on every
    /// controller change.
    private func rebuildHapticEngine() {
        guard let controller = activeController,
              let haptics = controller.haptics,
              !haptics.supportedLocalities.isEmpty else {
            hapticEngine = nil
            return
        }
        let engine = haptics.createEngine(withLocality: .default)
        do {
            try engine?.start()
            hapticEngine = engine
        } catch {
            hapticEngine = nil
            MacLog.e("gamecontrol", "could not start controller haptics", error: error)
        }
    }

    /// Play one rumble pulse on the controller's haptics engine.
    /// A missing engine is a silent no-op; a pattern failure is
    /// logged, never surfaced — rumble is feel, not function.
    private func playRumble(_ pulse: MacGameControlRumblePulse) {
        guard let engine = hapticEngine else { return }
        do {
            let transient = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: pulse.intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.sharpness),
                ],
                relativeTime: 0)
            let continuous = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: pulse.intensity * 0.6),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.sharpness),
                ],
                relativeTime: 0,
                duration: pulse.duration)
            let pattern = try CHHapticPattern(events: [transient, continuous], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            MacLog.e("gamecontrol", "controller rumble failed", error: error)
        }
    }

    // MARK: - Canonical mapping (Apple → SDL)

    /// Map the Extended Gamepad profile to the core's 32 canonical
    /// buttons (SDL naming). A/B/X/Y are SOUTH/EAST/WEST/NORTH
    /// (the Xbox layout the viewer assumes); the three centre
    /// buttons map to the three centre canonical buttons — Menu
    /// (☰) is START, View is SELECT, the guide button is HOME
    /// (their default actions are Toggle mouselook, Toggle mouse
    /// cursor, Toggle speak); the sticks' click buttons are
    /// LEFT_STICK / RIGHT_STICK; the D-pad axes fold to the four
    /// DPAD buttons (a pressed direction is a pressed button —
    /// the core's D-pad fold-in is button-shaped).
    private func pressedCanonicalButtons(_ gamepad: GCExtendedGamepad) -> Set<MacGameControlButton> {
        var pressed: Set<MacGameControlButton> = []
        if gamepad.buttonA.isPressed { pressed.insert(.south) }
        if gamepad.buttonB.isPressed { pressed.insert(.east) }
        if gamepad.buttonX.isPressed { pressed.insert(.west) }
        if gamepad.buttonY.isPressed { pressed.insert(.north) }
        if gamepad.buttonMenu.isPressed { pressed.insert(.start) }
        if gamepad.buttonHome.isPressed { pressed.insert(.home) }
        if gamepad.buttonOptions.isPressed { pressed.insert(.select) }
        if gamepad.leftThumbstickButton?.isPressed == true { pressed.insert(.leftStick) }
        if gamepad.rightThumbstickButton?.isPressed == true { pressed.insert(.rightStick) }
        if gamepad.leftShoulder.isPressed { pressed.insert(.leftShoulder) }
        if gamepad.rightShoulder.isPressed { pressed.insert(.rightShoulder) }
        if gamepad.dpad.xAxis.value < -0.5 { pressed.insert(.dpadLeft) }
        if gamepad.dpad.xAxis.value > 0.5 { pressed.insert(.dpadRight) }
        if gamepad.dpad.yAxis.value > 0.5 { pressed.insert(.dpadUp) }
        if gamepad.dpad.yAxis.value < -0.5 { pressed.insert(.dpadDown) }
        // Paddles: the DualSense / Elite back buttons surface as
        // the profile's paddle inputs where the hardware has them.
        // The Extended Gamepad profile has no paddle elements, so
        // these four canonical buttons are never set from this
        // profile — PADDLE1's sit job (dispatchPaddle1) waits on
        // a profile that exposes them (O-U55-7). They are listed
        // here so the gap is visible, not silent.
        return pressed
    }

    // MARK: - Kotlin enum bridging

    /// The Swift → Kotlin enum mapping for the feed: Swift
    /// `MacGameControlButton` (the shell's mirror) to the core's
    /// `LinkpointBase.GameControlButton` (the generated enum).
    /// The FIRST XCODE BUILD banner pins the generated case
    /// spellings; this switch is the one place that names them.
    private func coreButton(_ button: MacGameControlButton) -> LinkpointBase.GameControlButton {
        switch button {
        case .south: return .south
        case .east: return .east
        case .west: return .west
        case .north: return .north
        case .select: return .select
        case .home: return .home
        case .start: return .start
        case .leftStick: return .leftStick
        case .rightStick: return .rightStick
        case .leftShoulder: return .leftShoulder
        case .rightShoulder: return .rightShoulder
        case .dpadUp: return .dpadUp
        case .dpadDown: return .dpadDown
        case .dpadLeft: return .dpadLeft
        case .dpadRight: return .dpadRight
        case .misc1: return .misc1
        case .paddle1: return .paddle1
        case .paddle2: return .paddle2
        case .paddle3: return .paddle3
        case .paddle4: return .paddle4
        case .touchpad: return .touchpad
        case .button21: return .button21
        case .button22: return .button22
        case .button23: return .button23
        case .button24: return .button24
        case .button25: return .button25
        case .button26: return .button26
        case .button27: return .button27
        case .button28: return .button28
        case .button29: return .button29
        case .button30: return .button30
        case .button31: return .button31
        }
    }

    /// The Swift → Kotlin enum mapping for the mode.
    private func coreMode(_ mode: MacGameControlMode) -> LinkpointBase.GameControlMode {
        switch mode {
        case .avatar: return .avatar
        case .mouselook: return .mouselook
        case .flycam: return .flycam
        case .captive: return .captive
        case .cursor: return .cursor
        case .none: return .none
        }
    }
}

import SwiftUI

// MARK: - Game-controller settings pane (U-55, design §14)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its game-control UI is a Preferences screen
// instead). Mouse + keyboard first: Tab moves through the controls
// in order, Return commits a typed value, Escape closes the
// Settings window (standard macOS behaviour). No touch targets, no
// safe areas, no sheets — a resizable desktop window pane, like
// the rest of the app's settings. This is the fifteenth pane of
// the Settings window (after Photo Tools, mirror cycle 53).
//
// The pane reads the app-level game-control store + adapter; its
// onChange is the session cycle's push seam (the LOD `lodFactor`
// pattern): until a session exists the settings persist only, and
// `applySettings` pushes them on attach.

struct GameControlSettingsView: View {
    @ObservedObject var store: MacGameControlSettingsStore
    @ObservedObject var adapter: MacGameControlSessionAdapter

    /// Called after every change so the session cycle can push the
    /// new settings into the connected session
    /// (`applySettings`). Nil until a session exists — the
    /// settings still persist locally without one.
    var onChange: ((MacGameControlSettings) -> Void)? = nil

    // Mirror cycle 490 (Android PR #177(a) Undo): reset
    // snapshots first, then offers 5s Undo in this
    // window's bottom-trailing banner (Command-Z while
    // live here; never another window's offer).
    @State private var undoState490 = MacUndoOfferState490()
    @State private var undoSnapshot490: MacGameControlSettings?

    var body: some View {
        Form {
            Section("Game controller") {
                Toggle("Enable controller input", isOn: binding(\.enabled))
                    .help("When off, the adapter polls nothing and feeds nothing — the keyboard and mouse stay the only inputs. The controller still appears in the status line below.")
                Picker("Default mode", selection: binding(\.defaultMode)) {
                    ForEach([MacGameControlMode.avatar, .mouselook, .flycam, .captive, .cursor], id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .help("The mode the controller starts in on attach. The live mode can change while connected (the controller's Start / right-stick-click / Select buttons flip it for mouselook, flycam, and cursor); the default never moves with it. The mode is shell-set — the core never auto-derives Captive from sitting.")
                Toggle("Send GameControl data to the simulator", isOn: binding(\.sendToServer))
                    .help("When off, the controller still drives the local avatar (AgentUpdate flags) but no GameControlData ever goes to the simulator — scripts never see the input. The core engine's sendToServer, default on.")
                if let account = store.account {
                    Text("Settings for \(account).")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to keep these settings per account — changes now apply to this launch only.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Sensitivity and dead zones") {
                HStack {
                    Text("Sensitivity")
                    Slider(value: sensitivityBinding, in: MacGameControlSettings.sensitivityRange, step: 0.05)
                    Text(String(format: "%.2f×", store.settings.sensitivity))
                        .monospacedDigit()
                        .frame(minWidth: 44, alignment: .trailing)
                }
                .help("The shell-side sensitivity (the core's speedFactor is camera-side and is not applied to the amplitudes): the fed axes are multiplied by this before they reach the core, clamped to [-1, 1]. Range 0.5–2.0, the core's speed-factor range.")
                ForEach(MacGameControlAxis.allCases, id: \.self) { axis in
                    HStack {
                        Text(deadZoneLabel(axis))
                        Slider(value: deadZoneBinding(axis), in: 0...Float(MacGameControl.maxDeadZone), step: 128)
                        Text(deadZonePercent(axis))
                            .monospacedDigit()
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                    .help("The dead zone for the \(axisName(axis)) axis, in raw S16 units (0–16384, default 2048 — the viewer's DEFAULT_AXIS_DEAD_ZONE). Inside the dead zone the core calibrates the axis to zero. Pushed into the core engine's axisOptions; the shell never calibrates the fed axes itself.")
                    Toggle("Invert \(axisName(axis))", isOn: invertBinding(axis))
                        .help("Inverts the \(axisName(axis)) axis (multiplier −1 in the core engine's axisOptions). This is the device-level invert — it is separate from the mapping's per-action invert (Strafe / Advance / Turn in the Avatar mapping), which the core applies on top.")
                }
            }

            Section("Controller rumble") {
                Toggle("Rumble on teleport", isOn: binding(\.rumbleOnTeleport))
                    .help("Rumble the controller when a teleport completes. Wired by the session cycle once the teleportSession flow observation lands (O-U55-5) — until then the toggle is armed and does nothing.")
                Toggle("Rumble on instant message", isOn: binding(\.rumbleOnIm))
                    .help("Rumble the controller when an instant message arrives. Wired by the session cycle once the chat flow observation lands (O-U55-5) — until then the toggle is armed and does nothing.")
                Toggle("Rumble on collision", isOn: binding(\.rumbleOnCollision))
                    .help("Rumble the controller on a collision. There is no collision signal in the core yet — no session flow carries one — so this toggle does nothing until the core exposes one (O-U55-6). It is kept so the preference survives until the signal exists.")
                Text("Rumble is the gamepad's own haptics, not the Mac's Taptic Engine. A controller with no haptics stays silent — never an error.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Sit on object") {
                HStack {
                    TextField("Object UUID", text: binding(\.sitTargetUuid))
                        .textFieldStyle(.roundedBorder)
                        .help("The object UUID the Paddle 1 button sits on (and the Sit button below). Empty means no target. A controller-button binding waits on a profile that exposes the paddle buttons (O-U55-7) — the Extended Gamepad profile has none, so the button below is the only path today.")
                    Button("Sit on object") {
                        adapter.requestSitOnTarget()
                    }
                    .disabled(store.settings.sitTargetUuid.trimmingCharacters(in: .whitespaces).isEmpty || !adapter.isConnected)
                    .help("Ask to sit on the object above (U-55, AgentRequestSit High 6). Disabled with no target or no session.")
                }
                HStack {
                    Button(adapter.isSitting ? "Stand up" : "Sit on ground") {
                        if adapter.isSitting {
                            adapter.standUp()
                        } else {
                            adapter.sitOnGround()
                        }
                    }
                    .disabled(!adapter.isConnected)
                    .help("Sit on the ground / stand up (U-55): one AgentUpdate carrying SIT_ON_GROUND / STAND_UP. The simulator latches the transition on receipt; a lost unreliable packet means the sit did not happen — press again. The sitting flag is optimistic (the core exposes no sitting read-out, O-U55-3), never the simulator's state.")
                    if adapter.isSitting {
                        Text("Sitting (optimistic — the core exposes no sitting read-out).")
                            .foregroundStyle(.secondary)
                    }
                }
                if let error = adapter.lastError {
                    Text(error)
                        .foregroundStyle(.red)
                }
            }

            Section("Status") {
                Text(adapter.statusLine)
                if adapter.isControllerConnected {
                    Text("Live mode: \(adapter.mode.displayName) — \(adapter.gameControlEnabled ? "this region offers game control; scripts see the input." : "this region does not offer game control; the controller drives the local avatar only.")")
                        .foregroundStyle(.secondary)
                    if !adapter.livePressedButtons.isEmpty {
                        Text("Pressed: \(adapter.livePressedButtons.joined(separator: ", "))")
                            .foregroundStyle(.secondary)
                    }
                    Text(liveAxesLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else if adapter.isConnected {
                    Text("Connect a gamepad — any Extended Gamepad profile controller (Xbox, PlayStation, MFi). A Micro Gamepad (Siri Remote) has no sticks to feed.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to feed controller input — the adapter attaches to the live session.")
                        .foregroundStyle(.secondary)
                }
                Text("Gamepad input needs no extra App Sandbox entitlement — GCController is a framework call, not a sandbox capability. Keyboard and mouse stay co-equal inputs: the controller never grabs them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Default button map") {
                Text("What each button does in the current mode (the viewer's default mapping, verbatim — the core owns it, this pane only displays it).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(defaultButtonRows, id: \.label) { row in
                    HStack {
                        Text(row.label)
                        Spacer()
                        Text(row.button)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button("Reset to viewer defaults") {
                    undoSnapshot490 = store.settings
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                    _ = undoState490.begin(
                        message: MacConfirmUndoPolicy490
                            .resetControlDefaultsUndoMessage,
                        now: ProcessInfo.processInfo.systemUptime)
                }
                .help("Restore the viewer defaults: controller on, Avatar mode, sensitivity 1.0, dead zones 2048, no inversion, send-to-server on, all rumble on, no sit target.")
            } footer: {
                Text("The controller feeds the same core engine the keyboard feeds: one canonical input state drives both the local avatar control (AgentUpdate flags) and the scripted-object wire state (GameControlData) — the two never diverge. The region gate is the viewer's two-step: the seed resolves the SimulatorFeatures cap URL, the GET of that URL reads GameControlEnabled. On the local OpenSim the gate stays closed and the controller drives the local avatar only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 560)
        .overlay(alignment: .bottomTrailing) {
            if let offer = undoState490.offer {
                HStack(spacing: 12) {
                    Text(offer.message)
                    Button(MacConfirmUndoPolicy490.undoLabel) {
                        if undoState490.undo(
                            now: ProcessInfo.processInfo.systemUptime),
                           let snapshot = undoSnapshot490 {
                            store.update(snapshot)
                            onChange?(snapshot)
                        }
                        undoSnapshot490 = nil
                    }
                    .keyboardShortcut("z", modifiers: .command)
                    .frame(minHeight: CGFloat(
                        MacConfirmUndoPolicy490
                            .undoBannerMinButtonHeightPt))
                    .accessibilityIdentifier("mac_undo_banner_action")
                }
                .padding(12)
                .background(.regularMaterial,
                            in: RoundedRectangle(cornerRadius: 10))
                .padding(16)
                .task(id: offer.generation) {
                    try? await Task.sleep(nanoseconds: UInt64(
                        MacConfirmUndoPolicy490.undoWindowSeconds
                            * 1_000_000_000))
                    if undoState490.expire(
                        generation: offer.generation,
                        now: ProcessInfo.processInfo.systemUptime) {
                        undoSnapshot490 = nil
                    }
                }
            }
        }
    }

    /// One line of the live axis readout: the six normalised axes
    /// ([-1, 1], SDL convention — stick up/left negative) after
    /// sensitivity scaling.
    private var liveAxesLine: String {
        let names = ["LX", "LY", "RX", "RY", "LT", "RT"]
        return zip(names, adapter.liveAxes).map { name, value in
            "\(name) \(String(format: "%+.2f", value))"
        }.joined(separator: "  ")
    }

    /// The default button map for the adapter's live mode: action
    /// label → the canonical button the default mapping assigns
    /// it, in the mapping's own order (axes first, then buttons).
    private var defaultButtonRows: [(label: String, button: String)] {
        guard let mapping = macDefaultGameControlMappings()[adapter.mode] else { return [] }
        var rows: [(label: String, button: String)] = []
        for (label, button) in mapping.buttons.sorted(by: { $0.key < $1.key }) {
            rows.append((label: label, button: button?.displayName ?? "—"))
        }
        return rows
    }

    /// The axis name the dead-zone rows show.
    private func axisName(_ axis: MacGameControlAxis) -> String {
        switch axis {
        case .leftX: return "Left stick X"
        case .leftY: return "Left stick Y"
        case .rightX: return "Right stick X"
        case .rightY: return "Right stick Y"
        case .leftTrigger: return "Left trigger"
        case .rightTrigger: return "Right trigger"
        }
    }

    /// The dead-zone row label: the axis name + the raw S16 value.
    private func deadZoneLabel(_ axis: MacGameControlAxis) -> String {
        "Dead zone — \(axisName(axis))"
    }

    /// The dead zone as a percentage of full deflection.
    private func deadZonePercent(_ axis: MacGameControlAxis) -> String {
        let raw = store.settings.deadZones[axis.rawValue]
        let percent = Float(raw) / Float(MacGameControl.maxAxisValue) * 100
        return String(format: "%.0f%%", percent)
    }

    /// A binding onto the sensitivity field: writes through to
    /// the settings file and notifies `onChange` so a live
    /// session can apply the new value at once.
    private var sensitivityBinding: Binding<Float> {
        Binding(
            get: { store.settings.sensitivity },
            set: { newValue in
                var next = store.settings
                next.sensitivity = min(max(newValue, MacGameControlSettings.sensitivityRange.lowerBound), MacGameControlSettings.sensitivityRange.upperBound)
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// A binding onto one axis's dead zone (an element of the
    /// `deadZones` array — key paths cannot address an element,
    /// so the array is copied, edited, and written back).
    private func deadZoneBinding(_ axis: MacGameControlAxis) -> Binding<Float> {
        Binding(
            get: { Float(store.settings.deadZones[axis.rawValue]) },
            set: { newValue in
                var next = store.settings
                var zones = next.deadZones
                zones[axis.rawValue] = min(max(Int(newValue), MacGameControlSettings.deadZoneRange.lowerBound), MacGameControlSettings.deadZoneRange.upperBound)
                next.deadZones = zones
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// A binding onto one axis's inversion flag.
    private func invertBinding(_ axis: MacGameControlAxis) -> Binding<Bool> {
        Binding(
            get: { store.settings.inverted[axis.rawValue] },
            set: { newValue in
                var next = store.settings
                var inverted = next.inverted
                inverted[axis.rawValue] = newValue
                next.inverted = inverted
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the settings file and notifies `onChange` so a
    /// live session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacGameControlSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }
}

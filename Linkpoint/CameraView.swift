import Observation
import SwiftUI

// MARK: - Camera window (U-61, design §14) — macOS shell side
//
// The camera window is the macOS camera UI: a preset picker, a
// custom-preset editor (save / apply / delete / reset), the live
// camera read-out, and the read-only LEAP `getCamera` reply —
// in macOS parameters: its own resizable desktop window
// (WindowGroup "camera", opened from the Window menu or the
// session screen, Ctrl+⌘+C), keyboard-first Tab order, Return
// commits a typed value, Escape closes the window (standard
// macOS behaviour). No touch targets, no safe areas, no sheets
// for the main window. The iOS app has no separate camera window
// and no menu bar; its camera UI is a sheet instead — this window
// is a translation to macOS parameters, never a copy.
//
// The model owns the per-account settings store and, once a
// session exists, the session adapter (`LinkpointBaseCameraAdapter`).
// Until a session is attached the window opens in its honest
// not-connected state: presets still resolve (pure Swift, at the
// origin, labelled as a preview — the avatar position is only
// known once a session is connected), and every verb button that
// needs a session stays disabled. The window never pretends to
// apply, save, or drive against a session that does not exist.
// The session cycle attaches the live adapter once a session
// exists (the same seam as the macro console and text mode).
//
// What is NOT here (U-61's honest limits): the orbit
// controller is U-66's job; `setCameraParams` /
// `removeCameraParams` (follow-cam, permission-gated) are not
// in scope; the LEAP transport (child process, stdin/stdout
// LLSD pumps) does not exist in core or in this shell — the
// read-out below is the reply SHAPE, for scripts and tools to
// read, not a transport. The floater + FoV slider landed in
// cycle 11 (`CameraFloater.swift`): zoom + FoV sliders as preset
// editors, Esc = edit-cancel snapping back to the saved values,
// and the mode row.

/// The camera window's model: the per-account preset store plus
/// the live session adapter once one exists. Lives at the app
/// level so the camera window, the session screen, and the
/// Settings pane share it — and so the session cycle can attach
/// the live adapter once a session exists (U-61). Until then the
/// window opens in its honest not-connected state.
@MainActor
@Observable
final class CameraViewModel {
    /// The per-account preset store (the file is the source of
    /// truth; the core's text is pushed into the session on
    /// attach and after every change while attached).
    let store: CameraPresetStore

    /// The live camera state of record, read from the core after
    /// every verb and on appear. Nil until a session is attached
    /// — the window shows the preview resolve instead.
    private(set) var currentState: MacCameraState?

    /// The LEAP `getCamera` reply for the current state, read
    /// from the core. Nil until a session is attached.
    private(set) var leapReply: MacLeapCameraReply?

    /// The last verb's outcome, as the window shows it ("Applied
    /// Rear View", "No camera preset named …", …). Cleared on
    /// attach / disconnect.
    private(set) var statusMessage: String?

    private var adapter: LinkpointBaseCameraAdapter?

    /// True only when a live session is attached. Verb buttons
    /// that need a session stay disabled until then.
    var isConnected: Bool { adapter != nil }

    init() {
        self.store = CameraPresetStore()
    }

    /// Point the store at another account (called when the login
    /// changes): the store reloads that account's file, or the
    /// viewer defaults when it has none.
    func setAccount(_ account: String?) {
        store.setAccount(account)
    }

    /// Attach the live session's adapter (called by the session
    /// cycle once a `ViewerSession` exists). Loads the store's
    /// file text into the core first — the session starts from
    /// the file the user already has, not from a fresh default
    /// that would silently drop their customs — then reads the
    /// core's state of record back.
    func attach(adapter: LinkpointBaseCameraAdapter) {
        self.adapter = adapter
        adapter.loadSettingsText(store.settings.serialize())
        refreshFromSession()
        statusMessage = "Camera attached — presets apply against the live session."
    }

    /// Drop the adapter on disconnect. The store's settings
    /// survive — they are per-account, not per-login — but the
    /// live state and the LEAP reply go away with the session.
    func resetOnDisconnected() {
        adapter = nil
        if currentState != nil { currentState = nil }
        if leapReply != nil { leapReply = nil }
        if statusMessage != nil { statusMessage = nil }
    }

    /// Read the core's state of record (settings + camera state
    /// + LEAP reply) back into the model. Called on attach, on
    /// appear, and after every verb.
    func refreshFromSession() {
        guard let adapter else { return }
        let state = adapter.currentState()
        if state != currentState { currentState = state }
        let reply = adapter.leapCameraReply()
        if reply != leapReply { leapReply = reply }
    }

    /// Apply the preset named [name] against the live session
    /// (the core resolves it at the session's tracked avatar
    /// position and body yaw). The store's active name follows
    /// the core: the file is rewritten from the core's text after
    /// the apply, so the file stays the core's state of record.
    func applyPreset(named name: String) {
        guard let adapter else { return }
        if adapter.applyPreset(named: name) {
            persistCoreSettings()
            refreshFromSession()
            statusMessage = "Applied \(name)."
        } else {
            statusMessage = "No camera preset named “\(name)”."
        }
    }

    /// Save a custom preset (replaces a custom of the same name,
    /// or a built-in by name — the official Save floater permits
    /// replacing a default; reset restores it). Returns false
    /// when the name is blank.
    func savePreset(_ preset: MacCameraPreset) -> Bool {
        guard let adapter else { return false }
        if adapter.savePreset(preset) {
            persistCoreSettings()
            refreshFromSession()
            statusMessage = "Saved \(preset.name)."
            return true
        }
        statusMessage = "Camera preset needs a name."
        return false
    }

    /// Delete a custom preset by name. Built-ins cannot be
    /// deleted — the core refuses with a notice; use reset.
    func deletePreset(named name: String) {
        guard let adapter else { return }
        if adapter.deletePreset(named: name) {
            persistCoreSettings()
            refreshFromSession()
            statusMessage = "Deleted \(name)."
        } else {
            statusMessage = "Built-in camera presets can’t be deleted — reset restores the defaults."
        }
    }

    /// Restore the defaults: Rear View active, no customs;
    /// re-resolves the camera at the avatar.
    func resetPresets() {
        guard let adapter else { return }
        adapter.resetPresets()
        persistCoreSettings()
        refreshFromSession()
        statusMessage = "Camera presets reset to the viewer defaults."
    }

    /// Drive the live camera to [state] directly
    /// (`updateCameraState`): the shell drives this for
    /// mouselook / flycam / orbit / focus changes — the shell
    /// owns the live camera, the core holds the state of record
    /// for LEAP + consumers. The camera window uses it for the
    /// "Drive live camera to the preview" button (the editor
    /// preset resolved at the session's avatar — via apply — is
    /// the normal path; this one is for a hand-built state).
    func driveLiveCamera(_ state: MacCameraState) {
        guard let adapter else { return }
        adapter.driveLiveCamera(state)
        refreshFromSession()
        statusMessage = "Live camera driven."
    }

    /// The LEAP dispatch over the live state: the `getCamera`
    /// reply when [api] is "LLAgent" and [op] is "getCamera",
    /// nil for any other API or op. The window's read-out uses
    /// `leapCameraReply()`; this is the dispatch shape for any
    /// future caller that routes LEAP-style requests.
    func dispatchLeapCamera(api: String, op: String) -> MacLeapCameraReply? {
        adapter?.dispatchLeapCamera(api: api, op: op)
    }

    /// Push the store's settings into the session without a
    /// file round-trip (called by the Settings pane's onChange
    /// while connected, and after a store edit that bypassed the
    /// verbs above). The file already holds the same settings —
    /// the store wrote them — so only the core needs updating.
    func pushStoreSettings() {
        guard let adapter else { return }
        adapter.applySettings(store.settings)
        refreshFromSession()
    }

    /// Rewrite the store's file from the core's text, so the file
    /// stays the core's state of record after a verb that mutated
    /// the settings (apply / save / delete / reset). The store
    /// publishes the new value, so the Settings pane follows.
    private func persistCoreSettings() {
        guard let adapter else { return }
        store.update(MacCameraPresetSettings.parse(adapter.settingsText()))
    }
}

// MARK: - The window

struct CameraView: View {
    var model: CameraViewModel
    var account: String?

    /// The custom-preset editor's draft (cycle 11 floater): the
    /// preset under edit plus the snapshot Esc restores. Starts
    /// from the active preset; "New custom" starts from the Rear
    /// View values with an empty name, so saving without naming
    /// it fails the way the core fails it (blank name → false +
    /// notice). Moving a slider edits the draft only — the store
    /// and the file never see it until Save.
    @State private var editDraft = CameraPresetEditDraft(preset: .rear, name: "")
    @State private var showEditor = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if account == nil {
                Text("Sign in to use camera presets — the presets file is per-account.")
                    .foregroundStyle(.secondary)
            } else if !model.isConnected {
                Text("Camera presets are ready, but no session is connected yet — presets below resolve as a preview at the origin. Apply, save, delete and reset need a live session.")
                    .foregroundStyle(.secondary)
            }

            List {
                Section("Presets") {
                    ForEach(model.store.settings.displayPresets, id: \.name) { preset in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(preset.name)
                                    .font(.headline)
                                Text(presetSummary(preset))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if preset.name == model.store.settings.activeName {
                                Text("Active")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Button("Apply") {
                                model.applyPreset(named: preset.name)
                            }
                            .disabled(!model.isConnected)
                            .help("Apply \(preset.name) — the core resolves it at the session's avatar position and body yaw.")
                            Button("Edit") {
                                editDraft = CameraPresetEditDraft(preset: preset, name: preset.name)
                                showEditor = true
                            }
                            .help("Load \(preset.name) into the editor below.")
                        }
                    }
                }
            }
            .frame(minHeight: 180)

            if showEditor {
                editor
            } else {
                Button("New custom preset") {
                    editDraft = CameraPresetEditDraft(preset: .rear, name: "")
                    showEditor = true
                }
                .disabled(!model.isConnected)
                .help("Start a custom preset from the Rear View values. Saving replaces a custom of the same name, or a built-in by name — reset restores the defaults.")
            }

            Divider()

            // Mode row (cycle 11 floater): the live mode from the
            // session's state of record, "—" until a session is
            // attached. Only Third Person switches from here
            // (applies the active preset); Mouselook/Flycam need
            // the 3D view, Orbit is U-66.
            CameraModeRow(
                mode: model.currentState?.mode,
                isConnected: model.isConnected,
                onApplyActivePreset: {
                    model.applyPreset(named: model.store.settings.activeName)
                })

            Divider()

            // Live camera read-out: the core's state of record
            // once attached; the preview resolve (active preset
            // at the origin) until then, labelled as such.
            Group {
                if let state = model.currentState {
                    cameraReadout(state: state, label: "Live camera")
                } else {
                    cameraReadout(
                        state: model.store.settings.resolve(
                            avatarPosition: .zero, avatarRotation: .identity),
                        label: "Preview — \(model.store.settings.activeName) at the origin")
                }
            }

            // LEAP getCamera reply, read-only: the exact reply
            // map a script or tool would read (`position`,
            // `rotation` [x,y,z,w], `fov` radians,
            // `focus_position`), from the live state when
            // attached, from the preview state until then.
            leapReadout

            if let message = model.statusMessage {
                Text(message)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Reset to viewer defaults") {
                    model.resetPresets()
                }
                .disabled(!model.isConnected)
                .help("Restore Rear View active, no custom presets; re-resolves the camera at the avatar.")
                Spacer()
                Button("Refresh") {
                    model.refreshFromSession()
                }
                .disabled(!model.isConnected)
                .help("Re-read the core's camera state and LEAP reply.")
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 560)
        .onAppear {
            model.refreshFromSession()
        }
    }

    // MARK: - Custom-preset editor

    /// Discard the editor's unsaved edits and close it: both
    /// sliders snap back to the preset the editor opened with
    /// (the Catznip snap, kept as edit-cancel) and nothing is
    /// written to the file. Bound to the Cancel button (Escape)
    /// and to the editor's exit command (Escape while the editor
    /// has focus).
    private func cancelEdit() {
        editDraft.cancel()
        showEditor = false
    }

    private var editor: some View {
        Group {
            Form {
                Section("Custom preset") {
                    TextField("Name", text: $editDraft.name)
                        .help("The preset name as the viewer shows it. A name matching a built-in replaces that built-in until reset.")
                    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
                        GridRow {
                            Text("Camera offset (x forward, y side, z up)")
                            offsetFields(binding: $editDraft.preset.cameraOffset)
                        }
                        GridRow {
                            Text("Focus offset")
                            offsetFields(binding: $editDraft.preset.focusOffset)
                        }
                    }
                    // The floater's sliders (cycle 11): zoom +
                    // FoV as preset editors. Both edit the draft
                    // only — Save persists them, Esc discards
                    // them. The ranges are the single OPEN
                    // constant `CameraFloaterRanges` (O-U61-UI-3).
                    CameraFloaterSliderRow(
                        label: "Zoom",
                        value: Binding(
                            get: { Double(editDraft.preset.zoomFraction) },
                            set: { editDraft.preset.zoomFraction = Float($0) }),
                        range: CameraFloaterRanges.zoomFraction,
                        step: CameraFloaterRanges.zoomStep,
                        fractionDigits: 3,
                        unit: "",
                        help: "Zoom fraction — multiplies the camera offset with the offset scale. The official default is 0.90322577953338623.")
                    CameraFloaterSliderRow(
                        label: "Field of view",
                        value: $editDraft.fovDegrees,
                        range: CameraFloaterRanges.fovDegrees,
                        step: CameraFloaterRanges.fovStep,
                        fractionDigits: 1,
                        unit: "°",
                        help: "Vertical field of view, in degrees. The official default is 60° (1.047197551 rad). Stored per preset as fov= in radians.")
                    HStack {
                        Text("Offset scale")
                        TextField("Offset scale", value: $editDraft.preset.offsetScale, format: .number)
                            .frame(width: 80)
                    }
                    HStack {
                        Button("Save preset") {
                            if model.savePreset(editDraft.buildPreset()) {
                                showEditor = false
                            }
                        }
                        .keyboardShortcut(.defaultAction)
                        .help("Save this preset — replaces a custom of the same name, or a built-in by name.")
                        Button("Delete preset") {
                            model.deletePreset(named: editDraft.name.trimmingCharacters(in: .whitespaces))
                            showEditor = false
                        }
                        .disabled(!model.store.settings.customs.contains { $0.name == editDraft.name.trimmingCharacters(in: .whitespaces) })
                        .help("Delete this custom preset. Built-ins can't be deleted — reset restores them.")
                        Button("Cancel") {
                            cancelEdit()
                        }
                        .keyboardShortcut(.cancelAction)
                        .help("Discard the unsaved edits and snap the sliders back to the preset's saved values.")
                    }
                }
            }
            .formStyle(.grouped)
        }
        // Escape while the editor has focus cancels the edit
        // (snap back to the saved values) instead of closing the
        // window — the floater's edit-cancel. With the editor
        // closed, Escape closes the window, standard macOS.
        .onExitCommand {
            cancelEdit()
        }
    }

    private func offsetFields(binding: Binding<MacCameraOffset>) -> some View {
        HStack {
            TextField("x", value: binding.x, format: .number)
                .frame(width: 70)
            TextField("y", value: binding.y, format: .number)
                .frame(width: 70)
            TextField("z", value: binding.z, format: .number)
                .frame(width: 70)
        }
    }

    // MARK: - Read-outs

    private func presetSummary(_ preset: MacCameraPreset) -> String {
        let c = preset.cameraOffset
        let f = preset.focusOffset
        return String(format: "camera (%.2f, %.2f, %.2f) · focus (%.2f, %.2f, %.2f) · %.0f° · scale %.2f · zoom %.3f",
                      c.x, c.y, c.z, f.x, f.y, f.z,
                      Double(preset.fovRadians) * 180 / .pi,
                      preset.offsetScale, preset.zoomFraction)
    }

    private func cameraReadout(state: MacCameraState, label: String) -> some View {
        Group {
            Text(label)
                .font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                GridRow { Text("Position"); Text(vec(state.position)) }
                GridRow { Text("Focus"); Text(vec(state.focus)) }
                GridRow { Text("Rotation"); Text(quat(state.rotation)) }
                GridRow { Text("FoV"); Text(String(format: "%.1f° (%.6f rad)", Double(state.fovRadians) * 180 / .pi, state.fovRadians)) }
                GridRow { Text("Mode"); Text(macCameraModeName(state.mode)) }
            }
            .font(.body.monospaced())
            .textSelection(.enabled)
        }
    }

    private var leapReadout: some View {
        Group {
            Text("LEAP getCamera — read-only")
                .font(.headline)
            let reply = model.leapReply ?? MacLeapCameraReply.getCameraReply(
                state: model.store.settings.resolve(
                    avatarPosition: .zero, avatarRotation: .identity))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                GridRow { Text("position"); Text(vec(reply.position)) }
                GridRow { Text("rotation"); Text(quat(reply.rotation)) }
                GridRow { Text("fov"); Text(String(format: "%.6f rad", reply.fovRadians)) }
                GridRow { Text("focus_position"); Text(vec(reply.focusPosition)) }
            }
            .font(.body.monospaced())
            .textSelection(.enabled)
            Text("The reply a script or tool would read from LLAgent/getCamera. The LEAP transport itself (child process, stdin/stdout LLSD pumps) does not exist in core or in this shell — this is the reply shape, not a transport.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func vec(_ v: MacVec3) -> String {
        String(format: "(%.4f, %.4f, %.4f)", v.x, v.y, v.z)
    }

    private func quat(_ q: MacQuat) -> String {
        String(format: "(%.4f, %.4f, %.4f, %.4f)", q.x, q.y, q.z, q.w)
    }
}

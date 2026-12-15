import Observation
import SwiftUI

// MARK: - Poser settings (U-53, design §14) — macOS shell side
//
// The shared core owns the poser engine and the pose record
// (linkpoint-base `scene/Poser.kt`, read at base remote main
// `f251ca87`). This file mirrors the pane-level half in Swift
// and owns only the macOS half: the per-account local selection
// (which pose file is picked, which bone the picker is on, the
// legacy pose animation id) and the settings UI. The poses
// themselves are the core's LLSD-XML strings under
// `~/Library/Application Support/Linkpoint/Poses/<account>/`
// (see `MacPoseFile`); the selection is three plain values with
// no core file format of their own, so — like the animation
// override settings (U-52), the deliberate counter-example to
// the file-based stores — it lives in UserDefaults, keyed per
// account. The engine calls live in
// `PoserSessionAdapter.swift`.
//
// Two honest limits, stated in the pane's footer and not hidden:
// (1) the core exposes NO read-out of the live override map —
// `ViewerSession` offers `posedPose()` for renderers, not a
// per-joint getter — so the steppers show the delta THIS pane
// set for the bone in this pane session, and the posed avatar
// is the truth; a pose loaded from a file resets the pane's
// remembered deltas to zero, because the file's deltas are the
// core's, not the pane's. (2) A scale delta is saved by the
// core but NOT rendered — the core `JointPose` has no scale
// channel (Poser.kt KDoc) — so the scale steppers carry a
// "saved, not rendered" caption.
//
// The full editor/floater with a 3D gimbal manipulator is
// FOLLOW-UP, not this chunk: this pane is the minimal bone
// picker + steppers — enable, pick a joint, dial a rotation,
// mirror/copy/swap, undo/redo/T-pose, save/load a pose.

// MARK: - Persistence (per account, UserDefaults)

/// The poser selection as the macOS shell holds it — the picked
/// pose file, the picked bone, and the legacy pose animation id.
/// The core owns the pose contents; this struct owns only which
/// pose is picked for this account and which bone the picker is
/// on. Nothing here is applied to the avatar on login: a pose
/// file is loaded only when the user asks for it in the pane,
/// because applying a pose moves their avatar.
struct MacPoserSettings: Codable, Equatable {
    /// The selected pose file's name, or nil when none is selected.
    var selectedPoseName: String? = nil

    /// The bone the picker is on, or nil when none is picked.
    /// Defaults to the pelvis — the root of the skeleton — so
    /// the steppers always have a joint to describe.
    var selectedBoneName: String? = "mPelvis"

    /// The legacy pose animation id, as a UUID string, or nil
    /// when no legacy pose is set. Applied with the Set button,
    /// not on every keystroke.
    var legacyPoseAnimationId: String? = nil

    static let viewerDefaults = MacPoserSettings()
}

/// Owns the poser selection for one account: loads the stored
/// selection (or the viewer defaults when nothing is stored),
/// persists every change, and hands the current value to the
/// pane when a session connects. The selection is per-account,
/// like the saved-account profiles — it is NOT cleared on
/// disconnect.
@MainActor
@Observable
final class PoserSettingsStore {
    private(set) var settings: MacPoserSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — part of the UserDefaults key, so
    /// two accounts on one Mac keep separate selections.
    private(set) var account: String?

    init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        if let account,
           let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacPoserSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's selection, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's selection must never
    /// leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        if let account,
           let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacPoserSettings.self, from: data) {
            settings = stored
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the selection and persist it immediately. Called
    /// from the Settings window. With no account (signed out)
    /// the value still updates in memory but is not written
    /// anywhere — there is no account to file it under.
    func update(_ newValue: MacPoserSettings) {
        guard newValue != settings else { return }
        settings = newValue
        if let account,
           let data = try? JSONEncoder().encode(newValue) {
            defaults.set(data, forKey: Self.key(for: account))
        }
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func key(for account: String) -> String {
        "app.linkpoint.mac.poserSettings.\(account)"
    }

    @ObservationIgnored private let defaults: UserDefaults
}

// MARK: - Settings UI (menu-bar Settings window, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar
// and no Settings window; its poser UI is a sheet instead).
// Mouse + keyboard first: Tab moves through the controls in
// order, the pickers take arrow keys, Return commits a picked
// bone or pose, Escape closes the Settings window (standard
// macOS behaviour). Undo is ⌘Z, redo is ⇧⌘Z, T-pose is a
// button (no shortcut — ⌘T is taken by the window's tab bar).
// No touch targets, no safe areas, no sheets — a resizable
// desktop window pane, like the rest of the app's settings.
// The Animation Override pane is the pattern; this pane does
// not copy iOS — iOS has no equivalent pane to copy from.

struct PoserSettingsView: View {
    var store: PoserSettingsStore
    @ObservedObject var adapter: MacPoserSessionAdapter

    /// The bone the picker is on (the store's value, or the
    /// pelvis when the store holds none).
    private var selectedBone: String {
        store.settings.selectedBoneName ?? "mPelvis"
    }

    /// The rotation delta this pane last set for a bone, in
    /// degrees (maya XYZ order), kept per bone for this pane
    /// session. The core exposes no override read-out, so these
    /// are the pane's memory, not the core's state — the pane
    /// says so in its footer.
    @State private var eulerByBone: [String: MacVec3] = [:]
    /// The rotation the steppers currently show, in degrees.
    @State private var rotX: Double = 0
    @State private var rotY: Double = 0
    @State private var rotZ: Double = 0
    /// Whether the position / scale offsets are on for the
    /// picked bone (off = no delta — the core's nil).
    @State private var positionEnabled: Bool = false
    @State private var scaleEnabled: Bool = false
    @State private var posX: Double = 0
    @State private var posY: Double = 0
    @State private var posZ: Double = 0
    @State private var scaleX: Double = 1
    @State private var scaleY: Double = 1
    @State private var scaleZ: Double = 1
    /// Whether the picked joint's delta is absolute (zero-base)
    /// rather than on top of the live joint (BVH mode).
    @State private var zeroBase: Bool = false
    /// The target bone for mirror / copy / swap.
    @State private var targetBone: String = "mPelvis"
    /// The pose-file name being saved, and the preset name.
    @State private var saveName: String = ""
    // Mirror cycle 490: deleting a pose file confirms.
    @State private var pendingPoseDelete: String?
    @State private var presetName: String = ""
    /// The legacy pose animation id being typed.
    @State private var legacyIdField: String = ""

    var body: some View {
        Form {
            Section("Posing") {
                Toggle("Pose my avatar", isOn: posingBinding)
                    .help("Begin posing the self avatar: creates its live posing session in the core (U-53). No wire traffic — posing is local until the legacy pose animation or a captured motion state is started.")
                    .disabled(!adapter.isConnected)
                if adapter.isConnected {
                    Text(adapter.isPosing ? "Posing — the avatar follows the overrides below." : "Not posing yet — pick a joint and dial a rotation, or load a pose.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Not connected — the poser applies once a session exists.")
                        .foregroundStyle(.secondary)
                }
                if let error = adapter.lastError {
                    Text(error)
                        .foregroundStyle(.red)
                }
            }

            Section("Joint") {
                Picker("Joint", selection: boneBinding) {
                    ForEach(MacSkeleton.pickerGroups, id: \.self) { group in
                        Section(group) {
                            ForEach(MacSkeleton.bones(in: group), id: \.name) { bone in
                                Text(bone.name).tag(Optional(bone.name))
                            }
                        }
                    }
                    Section("Collision volumes") {
                        ForEach(MacSkeleton.collisionVolumes, id: \.name) { volume in
                            Text(volume.name).tag(Optional(volume.name))
                        }
                    }
                }
                .help("The joint to pose — the 133 Bento bones (incl. all 30 finger bones) plus the 26 collision volumes, from the core's AvatarSkeleton table.")
                .disabled(!adapter.isConnected)
                Stepper("Rotation X: \(rotX, specifier: "%.1f")°", value: $rotX, in: -180...180, step: 0.5)
                    .onChange(of: rotX) { _, _ in applyRotation() }
                    .disabled(!adapter.isConnected)
                Stepper("Rotation Y: \(rotY, specifier: "%.1f")°", value: $rotY, in: -180...180, step: 0.5)
                    .onChange(of: rotY) { _, _ in applyRotation() }
                    .disabled(!adapter.isConnected)
                Stepper("Rotation Z: \(rotZ, specifier: "%.1f")°", value: $rotZ, in: -180...180, step: 0.5)
                    .onChange(of: rotZ) { _, _ in applyRotation() }
                    .disabled(!adapter.isConnected)
                Toggle("Absolute rotation (zero-base)", isOn: $zeroBase)
                    .help("Firestorm's zero-base: the delta is an absolute rotation, not one on top of the live joint (BVH mode — rotation-only).")
                    .onChange(of: zeroBase) { _, _ in applyRotation() }
                    .disabled(!adapter.isConnected)
                Toggle("Position offset", isOn: $positionEnabled)
                    .onChange(of: positionEnabled) { _, _ in applyPosition() }
                    .disabled(!adapter.isConnected)
                if positionEnabled {
                    Stepper("Position X: \(posX, specifier: "%.2f") m", value: $posX, in: -1...1, step: 0.01)
                        .onChange(of: posX) { _, _ in applyPosition() }
                    Stepper("Position Y: \(posY, specifier: "%.2f") m", value: $posY, in: -1...1, step: 0.01)
                        .onChange(of: posY) { _, _ in applyPosition() }
                    Stepper("Position Z: \(posZ, specifier: "%.2f") m", value: $posZ, in: -1...1, step: 0.01)
                        .onChange(of: posZ) { _, _ in applyPosition() }
                }
                Toggle("Scale offset (saved, not rendered)", isOn: $scaleEnabled)
                    .help("A scale delta is saved with the pose but does NOT change the rendered pose — the core JointPose has no scale channel yet (Poser.kt KDoc).")
                    .onChange(of: scaleEnabled) { _, _ in applyScale() }
                    .disabled(!adapter.isConnected)
                if scaleEnabled {
                    Stepper("Scale X: \(scaleX, specifier: "%.2f")", value: $scaleX, in: 0.01...4, step: 0.01)
                        .onChange(of: scaleX) { _, _ in applyScale() }
                    Stepper("Scale Y: \(scaleY, specifier: "%.2f")", value: $scaleY, in: 0.01...4, step: 0.01)
                        .onChange(of: scaleY) { _, _ in applyScale() }
                    Stepper("Scale Z: \(scaleZ, specifier: "%.2f")", value: $scaleZ, in: 0.01...4, step: 0.01)
                        .onChange(of: scaleZ) { _, _ in applyScale() }
                }
                Button("Clear this joint's override") {
                    adapter.clearJoint(jointName: selectedBone)
                    eulerByBone[selectedBone] = .zero
                    rotX = 0; rotY = 0; rotZ = 0
                    positionEnabled = false; scaleEnabled = false
                }
                .help("Drop the picked joint's override entirely.")
                .disabled(!adapter.isConnected)
            }

            Section("Mirror / copy / swap") {
                Picker("Target joint", selection: $targetBone) {
                    ForEach(MacSkeleton.pickerGroups, id: \.self) { group in
                        Section(group) {
                            ForEach(MacSkeleton.bones(in: group), id: \.name) { bone in
                                Text(bone.name).tag(bone.name)
                            }
                        }
                    }
                }
                .disabled(!adapter.isConnected)
                HStack {
                    Button("Mirror onto target") {
                        adapter.mirrorJoint(from: selectedBone, to: targetBone)
                    }
                    .help("Mirror the picked joint's posed rotation onto the target (Firestorm mirrorRotationFrom: x and z quaternion components negated).")
                    .disabled(!adapter.isConnected)
                    Button("Copy onto target") {
                        adapter.cloneJoint(from: selectedBone, to: targetBone)
                    }
                    .help("Copy the picked joint's posed rotation onto the target (Firestorm cloneRotationFrom).")
                    .disabled(!adapter.isConnected)
                    Button("Swap with target") {
                        adapter.swapJoints(selectedBone, targetBone)
                    }
                    .help("Exchange the picked joint's and the target's posed rotations (Firestorm swapRotationWith).")
                    .disabled(!adapter.isConnected)
                }
            }

            Section("Undo") {
                HStack {
                    Button("Undo") {
                        adapter.undo()
                    }
                    .keyboardShortcut("z", modifiers: .command)
                    .help("Undo the last poser change (whole-map snapshot, bounded to 64 in the core).")
                    .disabled(!adapter.isConnected)
                    Button("Redo") {
                        adapter.redo()
                    }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .help("Redo the last undone poser change.")
                    .disabled(!adapter.isConnected)
                    Button("T-pose") {
                        adapter.toRest()
                        eulerByBone = [:]
                        rotX = 0; rotY = 0; rotZ = 0
                    }
                    .help("Pose every bone at its rest rotation (Firestorm's T-pose, rotations only). The undo queue is cleared — a T-pose is a fresh start, not an edit.")
                    .disabled(!adapter.isConnected)
                    Button("Clear all overrides") {
                        adapter.clearAllJoints()
                        eulerByBone = [:]
                        rotX = 0; rotY = 0; rotZ = 0
                    }
                    .help("Drop every override on the self avatar (keeps the posing session).")
                    .disabled(!adapter.isConnected)
                }
            }

            Section("Pose files") {
                TextField("Pose name", text: $saveName)
                    .disabled(!adapter.isConnected)
                HStack {
                    Button("Save pose") {
                        adapter.savePoseFile(named: saveName)
                    }
                    .help("Save the current pose to this account's file (the core's linkpoint-pose v1 LLSD record, stored verbatim).")
                    .disabled(!adapter.isConnected || saveName.isEmpty)
                    Picker("Saved poses", selection: poseBinding) {
                        Text("None").tag(String?.none)
                        ForEach(adapter.availablePoseNames(), id: \.self) { name in
                            Text(name).tag(String?.some(name))
                        }
                    }
                    .help("The poses saved for this account under ~/Library/Application Support/Linkpoint/Poses/<account>/.")
                    .disabled(!adapter.isConnected)
                }
                HStack {
                    Button("Load pose") {
                        if let name = store.settings.selectedPoseName {
                            adapter.loadPoseFile(named: name)
                            eulerByBone = [:]
                            rotX = 0; rotY = 0; rotZ = 0
                        }
                    }
                    .help("Load the picked pose file onto the self avatar (a record without a version loads as a legacy absolute pose). A loaded pose's captured motion states are restored — start them with the button below.")
                    .disabled(!adapter.isConnected || store.settings.selectedPoseName == nil)
                    Button("Delete pose\u2026") {
                        pendingPoseDelete = store.settings.selectedPoseName
                    }
                    .help("Delete the picked pose file. A missing file is not an error.")
                    .disabled(!adapter.isConnected || store.settings.selectedPoseName == nil)
                    .alert(
                        pendingPoseDelete.map {
                            MacConfirmUndoPolicy490.deletePoseFileTitle(name: $0)
                        } ?? "Delete pose?",
                        isPresented: Binding(
                            get: { pendingPoseDelete != nil },
                            set: { if !$0 { pendingPoseDelete = nil } })
                    ) {
                        Button("Delete", role: .destructive) {
                            if let name = pendingPoseDelete {
                                adapter.deletePoseFile(named: name)
                                var next = store.settings
                                next.selectedPoseName = nil
                                store.update(next)
                            }
                            pendingPoseDelete = nil
                        }
                        Button(MacConfirmUndoPolicy490.cancelLabel, role: .cancel) {
                            pendingPoseDelete = nil
                        }
                    } message: {
                        Text(MacConfirmUndoPolicy490.deletePoseFileMessage)
                    }
                }
                HStack {
                    Button("Capture motion states") {
                        adapter.captureMotionStates()
                    }
                    .help("Capture the animations currently posing the avatar for the next pose save (Firestorm captureMotionStates).")
                    .disabled(!adapter.isConnected)
                    Button("Start captured animations") {
                        adapter.startPoseAnimations()
                    }
                    .help("Start the loaded pose's captured animations on self, as one batched AgentAnimation message. No-op when nothing was captured.")
                    .disabled(!adapter.isConnected)
                }
                Text("Captured motion states: \(adapter.motionStateCount)")
                    .foregroundStyle(.secondary)
            }

            Section("Presets") {
                Text("Presets live in this session only — they are not files, and they die with the session.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Preset name", text: $presetName)
                    .disabled(!adapter.isConnected)
                HStack {
                    Button("Save preset") {
                        adapter.savePreset(named: presetName)
                    }
                    .help("Save the current pose under a name in this session's preset store.")
                    .disabled(!adapter.isConnected || presetName.isEmpty)
                    Picker("Presets", selection: presetBinding) {
                        Text("None").tag(String?.none)
                        ForEach(adapter.presetNames, id: \.self) { name in
                            Text(name).tag(String?.some(name))
                        }
                    }
                    .disabled(!adapter.isConnected)
                }
                HStack {
                    Button("Load preset") {
                        if let name = presetSelection {
                            adapter.loadPreset(named: name)
                            eulerByBone = [:]
                            rotX = 0; rotY = 0; rotZ = 0
                        }
                    }
                    .help("Load the picked preset onto the self avatar.")
                    .disabled(!adapter.isConnected || presetSelection == nil)
                    Button("Delete preset") {
                        if let name = presetSelection {
                            adapter.deletePreset(named: name)
                            presetSelection = nil
                        }
                    }
                    .help("Delete the picked preset from this session's store.")
                    .disabled(!adapter.isConnected || presetSelection == nil)
                }
            }

            Section("Legacy pose animation") {
                Text("A pose that IS an animation asset (Firestorm's FSPose): setting one stops the previous pose animation and starts the new one, as one batched AgentAnimation message.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Animation UUID", text: $legacyIdField)
                    .onAppear { legacyIdField = adapter.legacyPoseAnimationId ?? "" }
                    .disabled(!adapter.isConnected)
                HStack {
                    Button("Set legacy pose") {
                        adapter.setLegacyPoseAnimation(id: legacyIdField.isEmpty ? nil : legacyIdField)
                        var next = store.settings
                        next.legacyPoseAnimationId = legacyIdField.isEmpty ? nil : legacyIdField
                        store.update(next)
                    }
                    .help("Start the typed animation asset as the pose (stops the previous pose animation first).")
                    .disabled(!adapter.isConnected)
                    Button("Clear legacy pose") {
                        adapter.setLegacyPoseAnimation(id: nil)
                        legacyIdField = ""
                        var next = store.settings
                        next.legacyPoseAnimationId = nil
                        store.update(next)
                    }
                    .help("Stop the legacy pose animation (FSPose stopPose).")
                    .disabled(!adapter.isConnected)
                }
                Text("Current: \(adapter.legacyPoseAnimationId ?? "—")")
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    eulerByBone = [:]
                    rotX = 0; rotY = 0; rotZ = 0
                }
                .help("Clear the picked pose, the picked bone, and the legacy pose id.")
            } footer: {
                Text("The poser sends no wire traffic of its own — only the legacy pose animation and a loaded pose's captured motion states go out, as ordinary AgentAnimation START/STOP. The steppers show the delta this pane set for the bone (the core exposes no override read-out); the posed avatar is the truth. Scale deltas are saved, not rendered. The orbit camera, BVH export, and the 3D gimbal editor are follow-up.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 420)
        .onAppear {
            loadEuler(for: selectedBone)
            if targetBone.isEmpty { targetBone = "mPelvis" }
        }
    }

    // MARK: - Local state

    /// The picked preset name, held in the view (presets are
    /// session-only, so they are not in the persisted store).
    @State private var presetSelection: String?

    private var posingBinding: Binding<Bool> {
        Binding(
            get: { adapter.isPosing },
            set: { newValue in
                if newValue { adapter.startPosing() } else { adapter.stopPosing() }
            }
        )
    }

    private var boneBinding: Binding<String?> {
        Binding(
            get: { store.settings.selectedBoneName },
            set: { newValue in
                var next = store.settings
                next.selectedBoneName = newValue
                store.update(next)
                loadEuler(for: newValue ?? "mPelvis")
            }
        )
    }

    private var poseBinding: Binding<String?> {
        Binding(
            get: { store.settings.selectedPoseName },
            set: { newValue in
                var next = store.settings
                next.selectedPoseName = newValue
                store.update(next)
            }
        )
    }

    private var presetBinding: Binding<String?> {
        Binding(
            get: { presetSelection },
            set: { presetSelection = $0 }
        )
    }

    /// Load the pane's remembered rotation for a bone into the
    /// steppers (zero when the pane never set one for it).
    private func loadEuler(for bone: String) {
        let euler = eulerByBone[bone] ?? .zero
        rotX = Double(euler.x)
        rotY = Double(euler.y)
        rotZ = Double(euler.z)
        positionEnabled = false
        scaleEnabled = false
        posX = 0; posY = 0; posZ = 0
        scaleX = 1; scaleY = 1; scaleZ = 1
        zeroBase = false
    }

    /// Push the steppers' rotation into the core and remember it
    /// for this bone.
    private func applyRotation() {
        let euler = MacVec3(x: Float(rotX), y: Float(rotY), z: Float(rotZ))
        eulerByBone[selectedBone] = euler
        adapter.setJointRotation(jointName: selectedBone, eulerDegrees: euler, zeroBase: zeroBase)
    }

    /// Push the position offset into the core (nil clears it).
    private func applyPosition() {
        if positionEnabled {
            adapter.setJointPosition(
                jointName: selectedBone,
                delta: MacVec3(x: Float(posX), y: Float(posY), z: Float(posZ)))
        } else {
            adapter.setJointPosition(jointName: selectedBone, delta: nil)
        }
    }

    /// Push the scale offset into the core (nil clears it).
    private func applyScale() {
        if scaleEnabled {
            adapter.setJointScale(
                jointName: selectedBone,
                delta: MacVec3(x: Float(scaleX), y: Float(scaleY), z: Float(scaleZ)))
        } else {
            adapter.setJointScale(jointName: selectedBone, delta: nil)
        }
    }
}

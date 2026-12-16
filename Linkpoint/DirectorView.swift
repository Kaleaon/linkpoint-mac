import Observation
import SwiftUI

// MARK: - Director window (U-66, design §14) — macOS shell side
//
// The Director window is the macOS timeline UI: the track manager,
// the keyframe list + scrub strip, the playback controls, the
// keyframe editor, the format / lens / isolation editors, the
// recorder seam, and the format-bars + rule-of-thirds preview —
// in macOS parameters: its own resizable desktop window
// (WindowGroup "director", opened from the Director menu,
// Ctrl+⌘+D), keyboard-first Tab order, Return applies a typed
// edit, Escape cancels an edit (or stops playback when nothing is
// being edited). No touch targets, no safe areas, no sheets for
// the main window. The iOS app has no menu bar and no separate
// Director window; its Director UI is a sheet instead — this
// window is a translation to macOS parameters, never a copy.
//
// The model owns the per-account track store and, once a session
// exists, the session adapter (`LinkpointBaseDirectorAdapter`).
// Until a session is attached the window opens in its honest
// not-connected state: track editing + file persistence work (they
// need no session), the scrub strip samples the track offline
// (pure Swift, labelled as a preview), and every verb button that
// needs a session stays disabled. The window never pretends to
// play, capture, or drive against a session that does not exist.
// The session cycle attaches the live adapter once a session
// exists (the same seam as the camera window).
//
// What is NOT here (U-66's honest limits): the in-world path
// drawing and the free-camera / photo-window integration wait on
// the world view (M3); lock targets are picked by UUID text until
// the in-world picker lands (the session maps an attachment click
// to the wearer — the shell never looks a name up); recording arms
// the seam but captures nothing until the world view exists (the
// encoder is ffmpeg, user-supplied, never shipped).

/// The Director window's model: the per-account track store plus
/// the live session adapter once one exists. Lives at the app
/// level so the Director window and the session screen share it —
/// and so the session cycle can attach the live adapter once a
/// session exists (U-66). Until then the window opens in its
/// honest not-connected state.
@MainActor
@Observable
final class DirectorViewModel {
    // Mirror cycle 644 (@Observable batch 24, final): every
    // formerly published property is tracked; `adapter` and
    // `undoStack` are tracked too (the window reads them via
    // isConnected / canUndo / canRedo, so ignoring them would
    // stale those gates). `store` is a let holding its own
    // @Observable MacDirectorStore.
    /// The per-account track store (the file is the source of
    /// truth; the core's track is pushed into the session on
    /// attach and after every change while attached).
    let store: MacDirectorStore

    /// The current track (the document). Nil until a track is
    /// created or opened.
    private(set) var track: MacDirectorTrack?

    /// The playback state, read from the core after every verb and
    /// on appear. Idle until a session is attached.
    private(set) var playbackState: MacDirectorPlaybackState = .idle

    /// The playhead in track seconds (the scrub strip's position).
    private(set) var playheadSeconds: Double = 0

    /// The frame the scrub strip last sampled (offline sampler when
    /// unconnected, the session's camera after a scrub when
    /// connected). Nil when there is no track.
    private(set) var scrubbedFrame: MacDirectorFrame?

    /// The live camera state of record, read from the core after
    /// every verb. Nil until a session is attached — the window
    /// shows the preview resolve instead.
    private(set) var liveCameraState: MacCameraState?

    /// The last verb's outcome, as the window shows it ("Saved
    /// Test.", "No Director track", …). Cleared on attach /
    /// disconnect.
    private(set) var statusMessage: String?

    /// Loop playback (the machine restarts with the delay on each
    /// loop).
    var isLoop: Bool = false

    /// The recorder seam (fps + armed state).
    var recorder = MacDirectorRecorderSeam()

    /// The selected keyframe's id (the timeline list's selection).
    var selectedKeyframeId: String?

    private var adapter: LinkpointBaseDirectorAdapter?
    private var undoStack = MacDirectorUndoStack()

    /// True only when a live session is attached. Verb buttons
    /// that need a session stay disabled until then.
    var isConnected: Bool { adapter != nil }

    /// The preview camera: Rear View at the origin, facing +X —
    /// what offline keyframe adds capture from (labelled as a
    /// preview; the live camera is only known once a session is
    /// connected).
    var previewState: MacCameraState { MacCameraPresetSettings.defaultState }

    /// True when an undo step exists.
    var canUndo: Bool { undoStack.canUndo }
    /// True when a redo step exists.
    var canRedo: Bool { undoStack.canRedo }

    init() {
        self.store = MacDirectorStore()
    }

    /// Point the store at another account (called when the login
    /// changes): another account's tracks must never leak into this
    /// window. The current track is kept in memory (it is the
    /// document the user is editing) but is not saved under the new
    /// account until the user saves it.
    func setAccount(_ account: String?) {
        store.setAccount(account)
    }

    /// Attach the live session's adapter (called by the session
    /// cycle once a `ViewerSession` exists). Publishes the current
    /// track into the core first — the session starts from the
    /// document the user already has, not from an empty track —
    /// then reads the core's state of record back.
    func attach(adapter: LinkpointBaseDirectorAdapter) {
        self.adapter = adapter
        if let track = track {
            _ = adapter.setTrack(track)
        }
        refreshFromSession()
        statusMessage = "Director attached — playback drives the live session."
    }

    /// Drop the adapter on disconnect. The store's tracks survive —
    /// they are per-account, not per-login — but the live state and
    /// the playback state go away with the session.
    func resetOnDisconnected() {
        if adapter != nil { adapter = nil }
        if playbackState != .idle { playbackState = .idle }
        if liveCameraState != nil { liveCameraState = nil }
        if scrubbedFrame != nil { scrubbedFrame = nil }
        if statusMessage != nil { statusMessage = nil }
    }

    /// Read the core's state of record (track + playback state +
    /// live camera) back into the model. Called on attach, on
    /// appear, and after every verb.
    func refreshFromSession() {
        guard let adapter else { return }
        // Equal-value suppression (cycle 644): refresh runs on
        // appear and after every verb; assigning an equal
        // tracked value would still invalidate the window.
        if let coreTrack = adapter.currentTrack(), coreTrack != track {
            track = coreTrack
        }
        let state = adapter.currentState()
        if state != playbackState { playbackState = state }
        let camera = adapter.currentCameraState()
        if camera != liveCameraState { liveCameraState = camera }
        let frame = track.flatMap { MacDirectorSampler.sampleAt($0, playheadSeconds) }
        if frame != scrubbedFrame { scrubbedFrame = frame }
    }

    // MARK: Tracks

    /// The track names this account has saved (the Open picker).
    var savedTrackNames: [String] { store.trackNames() }

    /// Create a new empty track with [name]. Returns false when the
    /// name is blank or a track of that name already exists.
    func newTrack(name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            statusMessage = "A Director track needs a name."
            return false
        }
        guard store.loadTrack(named: trimmed) == nil else {
            statusMessage = "A Director track named “\(trimmed)” already exists."
            return false
        }
        let created = MacDirectorTrack(name: trimmed)
        track = created
        undoStack.clear()
        playheadSeconds = 0
        selectedKeyframeId = nil
        scrubbedFrame = nil
        if store.saveTrack(created) {
            statusMessage = "Created \(trimmed)."
        } else if store.account == nil {
            statusMessage = "Created \(trimmed) — sign in to save it under an account."
        } else {
            statusMessage = "Created \(trimmed) — but the file could not be saved."
        }
        publishCurrentTrack()
        return true
    }

    /// Open the saved track named [name]. Returns false when there
    /// is no such track or its file is malformed (a corrupt file
    /// loads nothing — the current track is kept).
    func openTrack(named name: String) -> Bool {
        guard let loaded = store.loadTrack(named: name) else {
            statusMessage = "No readable Director track named “\(name)”."
            return false
        }
        track = loaded
        undoStack.clear()
        playheadSeconds = 0
        selectedKeyframeId = loaded.keyframes.first?.id
        scrubbedFrame = MacDirectorSampler.sampleAt(loaded, 0)
        publishCurrentTrack()
        statusMessage = "Opened \(name)."
        return true
    }

    /// Save the current track to its per-account file. The file
    /// holds the `linkpoint-director` v1 record as JSON.
    func saveCurrentTrack() {
        guard let track = track else { return }
        if store.saveTrack(track) {
            statusMessage = "Saved \(track.name)."
        } else if store.account == nil {
            statusMessage = "Nothing to save under — sign in to save \(track.name)."
        } else {
            statusMessage = "Could not save \(track.name)."
        }
    }

    /// Delete the saved track named [name]. If it is the current
    /// track, the window keeps the document in memory (it is only
    /// gone from disk until the user saves it again).
    func deleteTrack(named name: String) {
        if store.deleteTrack(named: name) {
            statusMessage = "Deleted \(name)."
        } else {
            statusMessage = "No saved Director track named “\(name)”."
        }
    }

    // MARK: Edits (undoable)

    /// Apply a track edit: push the pre-edit track onto the undo
    /// stack, apply [transform], validate (an invalid result is
    /// reverted with the first error as the status), publish to the
    /// session when connected, and save the file. Returns false
    /// when there is no track or the edit is invalid.
    @discardableResult
    func editTrack(_ label: String, _ transform: (MacDirectorTrack) -> MacDirectorTrack) -> Bool {
        guard let current = track else { return false }
        let next = transform(current)
        guard next != current else { return true }
        let errors = next.validate()
        guard errors.isEmpty else {
            statusMessage = "\(label) refused: \(errors.first!)."
            return false
        }
        undoStack.push(current)
        track = next
        publishCurrentTrack()
        _ = store.saveTrack(next)
        statusMessage = "\(label)."
        return true
    }

    /// Undo the last track edit. The undone track is published and
    /// saved like any other edit.
    func undo() {
        guard let current = track, let previous = undoStack.undo(current: current) else { return }
        track = previous
        publishCurrentTrack()
        _ = store.saveTrack(previous)
        statusMessage = "Undid the last edit."
    }

    /// Redo the last undone track edit.
    func redo() {
        guard let current = track, let next = undoStack.redo(current: current) else { return }
        track = next
        publishCurrentTrack()
        _ = store.saveTrack(next)
        statusMessage = "Redid the edit."
    }

    /// Publish the current track into the session when connected
    /// (no-op offline — the file is the document until then).
    private func publishCurrentTrack() {
        guard let adapter, let track = track else { return }
        if adapter.setTrack(track) {
            refreshFromSession()
        } else {
            statusMessage = "The session refused the track."
        }
    }

    // MARK: Keyframes

    /// Capture a keyframe from the live camera at the playhead
    /// (the session verb, D66.16). Disabled offline — capture needs
    /// the live camera.
    func captureKeyframe() {
        guard let adapter else { return }
        if adapter.captureKeyframe(timeSeconds: playheadSeconds) {
            refreshFromSession()
            selectedKeyframeId = track?.keyframes.first(where: { abs($0.timeSeconds - playheadSeconds) < 1e-6 })?.id
            statusMessage = "Captured a keyframe at \(formatTime(playheadSeconds)) s."
        } else {
            statusMessage = "Capture refused — the track or the time is not valid."
        }
    }

    /// Add a keyframe from the preview camera at the playhead (the
    /// offline path — the preview is Rear View at the origin, not a
    /// live camera; the window labels it as a preview).
    func addPreviewKeyframe() {
        guard track != nil else { return }
        let at = playheadSeconds
        let state = previewState
        editTrack("Added a keyframe at \(formatTime(at)) s (preview camera)") { track in
            track.addKeyframe(MacDirectorKeyframe.fromCameraState(state, timeSeconds: at))
        }
    }

    /// Delete the selected keyframe.
    func deleteSelectedKeyframe() {
        guard let id = selectedKeyframeId else { return }
        editTrack("Deleted the keyframe") { $0.withoutKeyframe(id) }
        selectedKeyframeId = track?.keyframes.first?.id
    }

    // MARK: Playback

    /// Start playback of the published track (2 s delay holding the
    /// first view, D66.8's RLVa gate inside).
    func play() {
        guard let adapter else { return }
        if adapter.play(loop: isLoop) {
            refreshFromSession()
            recorder.playStartedAtMs = MacSystemDirectorClock().nowMs()
            statusMessage = isLoop ? "Playing (loop)." : "Playing."
        } else {
            statusMessage = "Playback refused — the track is not valid, or the camera is restricted."
        }
    }

    /// End playback (Escape) and return the camera to its pre-play view.
    func stop() {
        guard let adapter else { return }
        adapter.stop()
        refreshFromSession()
        recorder.playStartedAtMs = nil
        statusMessage = "Stopped — back at the pre-play view."
    }

    /// Resume from a stop-hold.
    func resume() {
        guard let adapter else { return }
        if adapter.resume() {
            refreshFromSession()
            statusMessage = "Resumed."
        } else {
            statusMessage = "Nothing to resume."
        }
    }

    /// Scrub to [timeSeconds] (RLVa-gated). When connected the scrub
    /// goes through the session and publishes the sampled view;
    /// offline it samples the track in pure Swift (preview).
    func scrubTo(_ timeSeconds: Double) {
        if timeSeconds != playheadSeconds { playheadSeconds = timeSeconds }
        if let adapter {
            if adapter.scrubTo(timeSeconds) {
                refreshFromSession()
            }
        } else {
            let frame = track.flatMap { MacDirectorSampler.sampleAt($0, timeSeconds) }
            if frame != scrubbedFrame { scrubbedFrame = frame }
        }
    }

    // MARK: Live lock

    /// Set the live lock (with no keyframe, the user's own camera
    /// follows the target with 0.15 s smoothing). The id must be a
    /// UUID; a malformed id is refused, never invented.
    func setLiveLock(kind: MacDirectorLockTarget.Kind, id: String, joint: MacDirectorJoint?) -> Bool {
        guard let adapter else { return false }
        guard UUID(uuidString: id) != nil else {
            statusMessage = "The lock target id is not a UUID."
            return false
        }
        let target = MacDirectorLockTarget(kind: kind, id: id, joint: joint)
        guard target.isWellFormed() else {
            statusMessage = "An avatar lock needs a joint; an object lock has none."
            return false
        }
        if adapter.setLiveLock(target) {
            statusMessage = "Live lock set."
            return true
        }
        statusMessage = "The live lock was refused."
        return false
    }

    /// Clear the live lock.
    func clearLiveLock() {
        guard let adapter else { return }
        _ = adapter.setLiveLock(nil)
        statusMessage = "Live lock cleared."
    }

    /// The frame index the encoder should stamp now, at the
    /// recorder's fps — or -1 when nothing is playing (the
    /// recorder seam, D66.6).
    func currentFrameIndex() -> Int64 {
        guard let adapter else { return -1 }
        return adapter.frameIndexAt(nowMs: MacSystemDirectorClock().nowMs(), fps: recorder.fps)
    }
}

/// One-line time formatting for the timeline ("4.50 s").
private func formatTime(_ t: Double) -> String {
    String(format: "%.2f", t)
}

/// A position / rotation readout ("(0.00, 10.00, 0.00)").
private func formatVec(_ v: MacVec3) -> String {
    String(format: "(%.2f, %.2f, %.2f)", v.x, v.y, v.z)
}

// MARK: - The window

/// The Director window: the timeline strip + window (U-66, design
/// §14). Keyboard-first: Tab moves through the controls in order,
/// Return applies a typed edit, Escape cancels an edit (or stops
/// playback when nothing is being edited).
struct DirectorView: View {
    @Bindable var model: DirectorViewModel
    var account: String?

    @State private var newTrackName: String = ""
    @State private var openTrackName: String = ""
    @State private var playhead: Double = 0
    @State private var editingKeyframe: MacDirectorKeyframe?
    @State private var editDraft = DirectorKeyframeEditDraft()
    @State private var editError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                trackSection
                timelineSection
                playbackSection
                if let editing = editingKeyframe {
                    keyframeEditor(keyframe: editing)
                }
                formatSection
                isolationSection
                recorderSection
                formatBarsPreview
                if let status = model.statusMessage {
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if !model.isConnected {
                    Text("Not connected — track editing, the scrub preview, and file persistence work now; capture, playback, and the live lock need a session.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 640, minHeight: 560)
        .navigationTitle("Director")
        .onAppear {
            model.refreshFromSession()
            playhead = model.playheadSeconds
        }
        .onChange(of: model.track?.name) { _, _ in
            playhead = model.playheadSeconds
        }
        // Escape: cancel an open keyframe edit first; otherwise
        // stop playback (the machine returns to the pre-play view).
        .onExitCommand {
            if editingKeyframe != nil {
                editDraft = DirectorKeyframeEditDraft()
                editError = nil
                editingKeyframe = nil
            } else if model.playbackState != .idle {
                model.stop()
            }
        }
    }

    // MARK: Track

    private var trackSection: some View {
        GroupBox("Track") {
            VStack(alignment: .leading, spacing: 8) {
                if let track = model.track {
                    Text(track.name)
                        .font(.headline)
                    Text("\(track.keyframes.count) keyframes · \(track.segmentCount()) segments · \(formatTime(track.totalDuration())) s total · \(track.format.label) · \(track.curve == .catmullRom ? "Catmull-Rom" : "Straight")")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    let errors = track.validate()
                    if !errors.isEmpty {
                        ForEach(errors, id: \.self) { error in
                            Text(error).foregroundStyle(.red)
                        }
                    }
                } else {
                    Text("No track open — create one or open a saved track.")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    TextField("New track name", text: $newTrackName)
                    Button("New") {
                        if model.newTrack(name: newTrackName) { newTrackName = "" }
                    }
                    .disabled(newTrackName.trimmingCharacters(in: .whitespaces).isEmpty)
                    .help("Create a new empty Director track with this name.")
                }
                HStack {
                    Picker("Open", selection: $openTrackName) {
                        Text("—").tag("")
                        ForEach(model.savedTrackNames, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    Button("Open") {
                        if model.openTrack(named: openTrackName) { openTrackName = "" }
                    }
                    .disabled(openTrackName.isEmpty)
                    .help("Open the saved track (its linkpoint-director v1 file).")
                    Button("Save") {
                        model.saveCurrentTrack()
                    }
                    .disabled(model.track == nil)
                    .help("Save the current track to its per-account file.")
                    Button("Delete") {
                        model.deleteTrack(named: openTrackName)
                        openTrackName = ""
                    }
                    .disabled(openTrackName.isEmpty)
                    .help("Delete the saved track's file. The document in memory is kept until you save it again.")
                }
                HStack {
                    Button("Undo") { model.undo() }
                        .keyboardShortcut("z", modifiers: .command)
                        .disabled(!model.canUndo)
                        .help("Undo the last track edit (100 steps).")
                    Button("Redo") { model.redo() }
                        .keyboardShortcut("z", modifiers: [.command, .shift])
                        .disabled(!model.canRedo)
                        .help("Redo the last undone track edit.")
                }
            }
        }
    }

    // MARK: Timeline

    private var timelineSection: some View {
        GroupBox("Timeline") {
            VStack(alignment: .leading, spacing: 8) {
                if let track = model.track {
                    List(selection: $model.selectedKeyframeId) {
                        ForEach(track.keyframes, id: \.id) { kf in
                            HStack {
                                Text("\(formatTime(kf.timeSeconds)) s")
                                    .monospacedDigit()
                                Text(formatVec(kf.position))
                                    .monospacedDigit()
                                Text("FoV \(String(format: "%.0f", kf.fovRadians * 180 / .pi))°")
                                if kf.stop { Text("STOP").font(.caption).foregroundStyle(.orange) }
                                if kf.lock != nil { Text("LOCK").font(.caption).foregroundStyle(.blue) }
                            }
                            .tag(kf.id)
                        }
                    }
                    .frame(minHeight: 120)
                    .onChange(of: model.selectedKeyframeId) { _, newValue in
                        if let id = newValue, let kf = track.keyframes.first(where: { $0.id == id }) {
                            editDraft = DirectorKeyframeEditDraft(keyframe: kf)
                            editingKeyframe = kf
                        }
                    }
                    HStack {
                        Text("Playhead \(formatTime(playhead)) s")
                            .monospacedDigit()
                        Slider(value: $playhead, in: 0...max(track.totalDuration(), 0.01), step: 0.01, onEditingChanged: { editing in
                            if !editing { model.scrubTo(playhead) }
                        }) {
                            Text("Playhead")
                        }
                        .help("Scrub the playhead — the sampled view below follows (preview offline, live camera when connected).")
                    }
                    if let frame = model.scrubbedFrame {
                        Text("Sampled \(formatVec(frame.position)) · FoV \(String(format: "%.0f", frame.fovRadians * 180 / .pi))° · focus \(formatVec(frame.focus))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    HStack {
                        Button("Capture keyframe") {
                            model.captureKeyframe()
                        }
                        .disabled(!model.isConnected)
                        .help("Capture a keyframe from the live camera at the playhead (D66.16). Needs a session.")
                        Button("Add preview keyframe") {
                            model.addPreviewKeyframe()
                        }
                        .disabled(model.track == nil)
                        .help("Add a keyframe from the preview camera (Rear View at the origin) at the playhead — labelled as a preview, not a live capture.")
                        Button("Delete selected") {
                            model.deleteSelectedKeyframe()
                        }
                        .disabled(model.selectedKeyframeId == nil)
                    }
                } else {
                    Text("Open a track to see its timeline.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Playback

    private var playbackSection: some View {
        GroupBox("Playback") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button("Play") { model.play() }
                        .keyboardShortcut("p", modifiers: .command)
                        .disabled(!model.isConnected || model.track == nil || model.playbackState != .idle)
                        .help("Play the track — 2 s delay holding the first view, then the camera follows the path.")
                    Button("Stop") { model.stop() }
                        .keyboardShortcut(.cancelAction)
                        .disabled(!model.isConnected || model.playbackState == .idle)
                        .help("Stop playback (Escape) — back at the pre-play view.")
                    Button("Resume") { model.resume() }
                        .disabled(!model.isConnected || model.playbackState != .stopHold)
                        .help("Resume from a stop-keyframe hold.")
                    Toggle("Loop", isOn: $model.isLoop)
                        .help("Loop restarts with the delay on each loop.")
                }
                Text("State: \(playbackStateText) · playhead \(formatTime(model.playheadSeconds)) s")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var playbackStateText: String {
        switch model.playbackState {
        case .idle: return "idle"
        case .delay: return "delay (holding the first view)"
        case .playing: return "playing"
        case .stopHold: return "stop hold — resume to continue"
        case .endHold: return "end hold (last view, 1 s)"
        }
    }

    // MARK: Keyframe editor

    private func keyframeEditor(keyframe: MacDirectorKeyframe) -> some View {
        GroupBox("Keyframe at \(formatTime(keyframe.timeSeconds)) s") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("Time (s)", text: $editDraft.timeText)
                    TextField("Duration (s)", text: $editDraft.durationText)
                    // Mirror cycle 90, PR #12: the field-of-view
                    // slider is a labeled accessible slider — the
                    // label is its VoiceOver name and the
                    // domain-formatted degrees ("60°") its spoken
                    // value, not a raw float.
                    MacLabeledSlider(
                        label: "Field of view",
                        value: $editDraft.fovDegrees,
                        range: 30...120,
                        step: 1,
                        unit: .degrees
                    )
                }
                HStack {
                    TextField("Position x", text: $editDraft.positionXText)
                    TextField("Position y", text: $editDraft.positionYText)
                    TextField("Position z", text: $editDraft.positionZText)
                }
                Toggle("Stop here (hold until resume)", isOn: $editDraft.stop)
                if let editError = editError {
                    Text(editError).foregroundStyle(.red)
                }
                HStack {
                    Picker("Lock", selection: $editDraft.lockKind) {
                        Text("None").tag(DirectorLockKindOption.none)
                        Text("Avatar").tag(DirectorLockKindOption.avatar)
                        Text("Object").tag(DirectorLockKindOption.object)
                    }
                    .pickerStyle(.menu)
                    if editDraft.lockKind == .avatar {
                        Picker("Joint", selection: $editDraft.lockJoint) {
                            ForEach(DirectorJointOption.allCases, id: \.self) { joint in
                                Text(joint.label).tag(joint)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    if editDraft.lockKind != .none {
                        TextField("Target UUID", text: $editDraft.lockIdText)
                            .help("The lock target's UUID — never a name. Avatar locks need a joint; object locks have none.")
                    }
                }
                HStack {
                    Button("Apply") {
                        applyEdit()
                    }
                    .keyboardShortcut(.defaultAction)
                    .help("Apply the typed keyframe edit (Return).")
                    Button("Cancel") {
                        editDraft = DirectorKeyframeEditDraft()
                        editError = nil
                        editingKeyframe = nil
                    }
                    .keyboardShortcut(.cancelAction)
                    .help("Discard the unsaved keyframe edits (Escape).")
                    Button("Capture from live camera") {
                        model.captureKeyframe()
                    }
                    .disabled(!model.isConnected)
                }
            }
        }
    }

    private func applyEdit() {
        guard let original = editingKeyframe else { return }
        guard let edited = editDraft.buildKeyframe(basedOn: original) else {
            // A bad lock id or an unparseable number leaves the draft
            // open with the error shown — the user fixes the field
            // instead of losing the edit.
            editError = "Check the typed values — times, durations, and positions must be numbers, and a lock id must be a UUID."
            return
        }
        if model.editTrack("Edited the keyframe at \(formatTime(edited.timeSeconds)) s", { $0.withKeyframe(edited) }) {
            editError = nil
            editingKeyframe = nil
        } else {
            editError = model.statusMessage ?? "The edit was refused."
        }
    }

    // MARK: Format + lens

    private var formatSection: some View {
        GroupBox("Format & lens") {
            VStack(alignment: .leading, spacing: 8) {
                if let track = model.track {
                    HStack {
                        Picker("Picture format", selection: Binding(
                            get: { track.format },
                            set: { newValue in
                                model.editTrack("Set the picture format to \(newValue.label)") { track in
                                    var next = track
                                    next.format = newValue
                                    return next
                                }
                            }
                        )) {
                            ForEach(MacDirectorFormat.allCases, id: \.self) { format in
                                Text(format.label).tag(format)
                            }
                        }
                        .pickerStyle(.menu)
                        Picker("Curve", selection: Binding(
                            get: { track.curve },
                            set: { newValue in
                                model.editTrack("Set the curve to \(newValue == .catmullRom ? "Catmull-Rom" : "Straight")") { track in
                                    var next = track
                                    next.curve = newValue
                                    return next
                                }
                            }
                        )) {
                            Text("Catmull-Rom").tag(MacDirectorCurve.catmullRom)
                            Text("Straight").tag(MacDirectorCurve.straight)
                        }
                        .pickerStyle(.menu)
                    }
                    HStack {
                        Toggle("Even speed", isOn: Binding(
                            get: { track.evenSpeed },
                            set: { newValue in
                                _ = model.editTrack(newValue ? "Turned even speed on" : "Turned even speed off") { $0.withEvenSpeed(newValue) }
                            }
                        ))
                        .help("The whole path at one speed — total length ÷ total duration.")
                        Toggle("Smooth start / end", isOn: Binding(
                            get: { track.smoothStartEnd },
                            set: { newValue in
                                model.editTrack(newValue ? "Turned smooth start/end on" : "Turned smooth start/end off") { track in
                                    var next = track
                                    next.smoothStartEnd = newValue
                                    return next
                                }
                            }
                        ))
                        .help("Ease the time parameter on the first/last segment only.")
                    }
                    HStack {
                        Text("Aperture")
                        TextField("Aperture (blank = shell default)", text: Binding(
                            get: { track.lens.aperture.map { String($0) } ?? "" },
                            set: { newValue in
                                let parsed = newValue.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Float(newValue)
                                model.editTrack("Set the aperture") { track in
                                    var next = track
                                    next.lens.aperture = parsed
                                    return next
                                }
                            }
                        ))
                        Picker("Focus", selection: Binding(
                            get: { track.lens.focusMode },
                            set: { newValue in
                                model.editTrack("Set the focus mode") { track in
                                    var next = track
                                    next.lens.focusMode = newValue
                                    return next
                                }
                            }
                        )) {
                            Text("Lock target").tag(MacDirectorFocusMode.lockTarget)
                            Text("Distance").tag(MacDirectorFocusMode.distance)
                        }
                        .pickerStyle(.menu)
                        TextField("Focus distance (m)", text: Binding(
                            get: { track.lens.focusDistance.map { String($0) } ?? "" },
                            set: { newValue in
                                let parsed = newValue.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Float(newValue)
                                model.editTrack("Set the focus distance") { track in
                                    var next = track
                                    next.lens.focusDistance = parsed
                                    return next
                                }
                            }
                        ))
                        .disabled(track.lens.focusMode != .distance)
                    }
                    Text("Aperture is DepthOfFieldSettings.maxApertureDiameter; focus distance is DepthOfFieldSettings.focusDistance. Blank = shell default (the PhotoTools convention).")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Open a track to edit its format and lens.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Isolation

    private var isolationSection: some View {
        GroupBox("Isolation (M3-gated — stored, not applied)") {
            VStack(alignment: .leading, spacing: 8) {
                if let track = model.track {
                    HStack {
                        Picker("Mode", selection: Binding(
                            get: { track.isolation.mode },
                            set: { newValue in
                                model.editTrack("Set the isolation mode") { track in
                                    var next = track
                                    next.isolation.mode = newValue
                                    return next
                                }
                            }
                        )) {
                            Text("Everything").tag(MacDirectorIsolationMode.everything)
                            Text("Self only").tag(MacDirectorIsolationMode.selfOnly)
                            Text("Chosen").tag(MacDirectorIsolationMode.chosen)
                        }
                        .pickerStyle(.menu)
                        Picker("Background", selection: Binding(
                            get: { track.isolation.background },
                            set: { newValue in
                                model.editTrack("Set the isolation background") { track in
                                    var next = track
                                    next.isolation.background = newValue
                                    return next
                                }
                            }
                        )) {
                            Text("Live").tag(MacDirectorBackground.live)
                            Text("Flat").tag(MacDirectorBackground.flat)
                        }
                        .pickerStyle(.menu)
                        TextField("Key color", text: Binding(
                            get: { track.isolation.keyColor },
                            set: { newValue in
                                model.editTrack("Set the key color") { track in
                                    var next = track
                                    next.isolation.keyColor = newValue
                                    return next
                                }
                            }
                        ))
                        .help("The green-screen key color (green first: #00FF00).")
                    }
                    if track.isolation.targets.isEmpty {
                        Text("No isolation targets — the M3 renderer picks them in-world.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(track.isolation.targets, id: \.self) { target in
                            HStack {
                                Text(target).monospacedDigit()
                                Button("Remove") {
                                    _ = model.editTrack("Removed an isolation target") { track in
                                        var next = track
                                        next.isolation.targets.removeAll { $0 == target }
                                        return next
                                    }
                                }
                            }
                        }
                    }
                    Text("Isolation is stored in the track for round-trip; the M3 renderer applies it. Targets are UUIDs, never names.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Open a track to edit its isolation.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Recorder

    private var recorderSection: some View {
        GroupBox("Recorder") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Picker("Frames per second", selection: $model.recorder.fps) {
                        Text("24").tag(24)
                        Text("25").tag(25)
                        Text("30").tag(30)
                        Text("60").tag(60)
                    }
                    .pickerStyle(.menu)
                    Toggle("Arm recording", isOn: $model.recorder.isArmed)
                        .help("Arm the recorder — capture starts with playback once the world view exists.")
                    if model.isConnected && model.playbackState != .idle {
                        Text("Frame \(model.currentFrameIndex()) @ \(model.recorder.fps) fps")
                            .monospacedDigit()
                    }
                }
                Text(MacDirectorRecorderSeam.captureNote)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Format bars preview

    private var formatBarsPreview: some View {
        GroupBox("Format bars + rule of thirds (preview)") {
            VStack(alignment: .leading, spacing: 8) {
                if let track = model.track {
                    let viewport = CGSize(width: 640, height: 360)
                    let picture = MacDirectorFormatBars.pictureRect(in: viewport, format: track.format)
                    let bars = MacDirectorFormatBars.barRects(in: viewport, format: track.format)
                    let thirds = MacDirectorFormatBars.thirdsLines(in: picture)
                    Text("Picture \(String(format: "%.0f", picture.width))×\(String(format: "%.0f", picture.height)) in a 640×360 view · top bar \(String(format: "%.0f", bars.top.height)) · bottom bar \(String(format: "%.0f", bars.bottom.height)) · left bar \(String(format: "%.0f", bars.left.width)) · right bar \(String(format: "%.0f", bars.right.width))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .fill(Color.black)
                            .frame(width: viewport.width, height: viewport.height)
                        Rectangle()
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .frame(width: picture.width, height: picture.height)
                            .offset(x: picture.minX, y: picture.minY)
                        ForEach(thirds.vertical, id: \.self) { x in
                            Rectangle()
                                .fill(Color.white.opacity(0.6))
                                .frame(width: 1, height: picture.height)
                                .offset(x: x, y: picture.minY)
                        }
                        ForEach(thirds.horizontal, id: \.self) { y in
                            Rectangle()
                                .fill(Color.white.opacity(0.6))
                                .frame(width: picture.width, height: 1)
                                .offset(x: picture.minX, y: y)
                        }
                    }
                    .frame(width: viewport.width, height: viewport.height)
                    Text("The world view draws these bars and the thirds grid over the live picture once it exists; this preview draws the same geometry now.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Open a track to preview its format bars.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Keyframe edit draft

/// The lock-kind picker: none / avatar / object. The editor's
/// joint picker only appears for avatar locks.
private enum DirectorLockKindOption: Equatable {
    case none
    case avatar
    case object
}

/// The joint picker options (the six core joints).
private enum DirectorJointOption: String, Equatable, CaseIterable {
    case head
    case neck
    case chest
    case pelvis
    case handLeft = "hand_left"
    case handRight = "hand_right"

    var label: String { rawValue }

    var joint: MacDirectorJoint {
        switch self {
        case .head: return .head
        case .neck: return .neck
        case .chest: return .chest
        case .pelvis: return .pelvis
        case .handLeft: return .handLeft
        case .handRight: return .handRight
        }
    }

    static func from(_ joint: MacDirectorJoint) -> DirectorJointOption {
        switch joint {
        case .head: return .head
        case .neck: return .neck
        case .chest: return .chest
        case .pelvis: return .pelvis
        case .handLeft: return .handLeft
        case .handRight: return .handRight
        }
    }
}

/// The keyframe editor's draft: typed values as strings (parsed on
/// Apply — a bad number leaves the draft open instead of losing the
/// edit), plus the stop flag and the lock fields.
private struct DirectorKeyframeEditDraft {
    var timeText: String = ""
    var durationText: String = ""
    var fovDegrees: Double = 60
    var positionXText: String = ""
    var positionYText: String = ""
    var positionZText: String = ""
    var stop: Bool = false
    var lockKind: DirectorLockKindOption = .none
    var lockJoint: DirectorJointOption = .head
    var lockIdText: String = ""

    init() {}

    init(keyframe: MacDirectorKeyframe) {
        timeText = String(keyframe.timeSeconds)
        durationText = String(keyframe.durationSeconds)
        fovDegrees = Double(keyframe.fovRadians) * 180 / .pi
        positionXText = String(keyframe.position.x)
        positionYText = String(keyframe.position.y)
        positionZText = String(keyframe.position.z)
        stop = keyframe.stop
        if let lock = keyframe.lock {
            lockKind = lock.kind == .avatar ? .avatar : .object
            lockJoint = lock.joint.map { DirectorJointOption.from($0) } ?? .head
            lockIdText = lock.id
        } else {
            lockKind = .none
        }
    }

    /// Build the edited keyframe from the draft. Nil when a number
    /// does not parse, the lock id is not a UUID, or the lock is
    /// malformed (avatar without a joint, object with one) — the
    /// view leaves the draft open so the user can fix the field.
    /// The keyframe's id and rotation are carried over (the editor
    /// moves position and FoV; roll is edited through the live
    /// camera / capture path, not typed here).
    func buildKeyframe(basedOn original: MacDirectorKeyframe) -> MacDirectorKeyframe? {
        guard let time = Double(timeText),
              let duration = Double(durationText),
              let x = Float(positionXText),
              let y = Float(positionYText),
              let z = Float(positionZText) else {
            return nil
        }
        let lock: MacDirectorLockTarget?
        switch lockKind {
        case .none:
            lock = nil
        case .avatar:
            guard UUID(uuidString: lockIdText) != nil else { return nil }
            lock = MacDirectorLockTarget(kind: .avatar, id: lockIdText, joint: lockJoint.joint)
        case .object:
            guard UUID(uuidString: lockIdText) != nil else { return nil }
            lock = MacDirectorLockTarget(kind: .object, id: lockIdText, joint: nil)
        }
        guard lock == nil || lock!.isWellFormed() else { return nil }
        return MacDirectorKeyframe(
            id: original.id,
            timeSeconds: time,
            position: MacVec3(x: x, y: y, z: z),
            rotation: original.rotation,
            fovRadians: Float(fovDegrees * .pi / 180),
            durationSeconds: duration,
            stop: stop,
            lock: lock)
    }
}

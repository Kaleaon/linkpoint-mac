import LinkpointBase
import Observation
import SwiftUI

// MARK: - Text mode window (U-60, design §14) — the verb UI
//
// A macOS window (Window menu → Text Mode, Ctrl+⌘+T, and a button
// on the session screen), NOT a sheet and NOT a phone layout.
// macOS parameters, translated from Radegast's tabbed text shell,
// never copied: a resizable desktop window with a menu bar above
// it; the verbs in labelled sections a keyboard can walk through
// (Tab order follows the sections top to bottom, Return submits
// each field, Escape closes the window); mouse + keyboard input
// throughout — no touch targets, no safe areas, no sheets. The
// full SwiftUI text shell (Chat / Friends / Groups / Inventory /
// Search / Map tabs) is follow-up, not this chunk: this window is
// the U-60 verb surface — touch / grab, landmarks, animations and
// gestures — over the live session, plus the nearby-object list
// the text shell reads its world from.
//
// Honest states, like the macro console: not logged in, logged in
// without a live session yet, attached. Every verb button stays
// disabled — with the reason on screen — until a live session is
// attached; the window never pretends to touch, grab, or teleport
// against a session that does not exist. The session cycle attaches
// the live ViewerSession's adapter once `ViewerSession.connect`
// lands; until then the window opens in its not-connected state
// and the nearby list is empty, which is the truth, not a bug.

// MARK: - View model (app level, like the macro console model)

/// The text-mode window's model. Lives at the app level so the
/// window and the session screen share it — and so the session
/// cycle can attach the live ViewerSession's adapter to it once a
/// session exists (U-60). Until then the window opens in its
/// honest not-connected state.
@Observable
final class TextModeViewModel {
    private(set) var account: String?
    private(set) var isAttached = false
    private(set) var nearby: [MacNearbyObject] = []
    private(set) var landmarks: [MacLandmark] = []
    private(set) var noAssetFetch = false
    private(set) var grabbedLocalId: Int64?
    private(set) var lastMessage = ""

    private var adapter: LinkpointBaseTextModeAdapter?

    /// True only when a live session is attached. Verb buttons
    /// bind to this; the window never runs a verb against a
    /// session that does not exist.
    var canRunVerbs: Bool { isAttached }

    /// The status line the window shows at the top. Three honest
    /// states, no fourth: not logged in, logged in without a live
    /// session yet, attached.
    var statusText: String {
        guard let account else {
            return "Not logged in — log in to use text mode."
        }
        if isAttached {
            return "Connected as \(account) — verbs run against the live session."
        }
        return "Logged in as \(account) — verbs will run once the session cycle wires the live ViewerSession (no live session in the shell yet)."
    }

    /// Point the window at an account (called when the window
    /// opens and when the login changes): clears the lists — the
    /// nearby objects and landmarks belong to the old account's
    /// session, and another account's world must never leak into
    /// this window.
    func configure(account: String?) {
        guard account != self.account else { return }
        self.account = account
        nearby = []
        landmarks = []
        grabbedLocalId = nil
        lastMessage = ""
    }

    /// Attach the live session's adapter (called by the session
    /// cycle once a ViewerSession exists). Reads the core's
    /// current text-mode value and the first nearby / landmark
    /// lists so the window shows what the session actually has.
    func attach(adapter: LinkpointBaseTextModeAdapter) {
        self.adapter = adapter
        isAttached = true
        refresh()
    }

    /// Drop the adapter on disconnect (called from Log Out):
    /// the lists clear, the buttons disable, the window says so.
    func resetOnDisconnected() {
        adapter = nil
        isAttached = false
        nearby = []
        landmarks = []
        grabbedLocalId = nil
        lastMessage = ""
    }

    /// Re-read the nearby list, the landmark list, and the core's
    /// text-mode value. Called on attach and from the window's
    /// Refresh button — the lists are session state, and the
    /// window must not show a stale world.
    func refresh() {
        guard let adapter else { return }
        let settings = adapter.currentSettings()
        if settings.noAssetFetch != noAssetFetch {
            noAssetFetch = settings.noAssetFetch
        }
        let currentNearby = adapter.nearbyObjects()
        if currentNearby != nearby { nearby = currentNearby }
        let currentLandmarks = adapter.landmarks()
        if currentLandmarks != landmarks { landmarks = currentLandmarks }
        if adapter.grabbedLocalId != grabbedLocalId {
            grabbedLocalId = adapter.grabbedLocalId
        }
    }

    // MARK: Verbs — each returns false (plus a message) when the
    // core refused, so the window reports the refusal in plain
    // words instead of claiming a verb ran that did not.

    func touch(localId: Int64) {
        guard let adapter else { return }
        adapter.touchObject(localId: localId)
        lastMessage = "Touched object \(localId)."
    }

    func grab(localId: Int64) {
        guard let adapter else { return }
        adapter.grabObject(localId: localId)
        grabbedLocalId = localId
        lastMessage = "Grabbed object \(localId) — drag to move it, release to let go."
    }

    func moveGrabbed(localId: Int64, position: [Float]) {
        guard let adapter else { return }
        if adapter.moveGrabbedObject(localId: localId, grabPosition: position) {
            lastMessage = "Moved grabbed object \(localId)."
        } else {
            lastMessage = "Object \(localId) has no full id yet — its ObjectUpdate has not arrived, so the move cannot go out."
        }
    }

    func release(localId: Int64) {
        guard let adapter else { return }
        adapter.releaseGrab(localId: localId)
        grabbedLocalId = nil
        lastMessage = "Released object \(localId)."
    }

    func createLandmark(name: String, description: String) {
        guard let adapter else { return }
        if adapter.createLandmark(name: name, description: description) {
            lastMessage = "Landmark “\(name)” requested — its id arrives from the grid; refresh the list to see it."
            landmarks = adapter.landmarks()
        } else if adapter.landmarksFolderId() == nil {
            lastMessage = "The Landmarks folder is not known yet — fetch inventory first."
        } else {
            lastMessage = "Give the landmark a name first."
        }
    }

    func teleport(to landmark: MacLandmark) {
        guard let adapter else { return }
        adapter.teleportToLandmark(landmark)
        lastMessage = "Teleporting to “\(landmark.name)”…"
    }

    func startAnimation(idText: String) {
        guard let adapter, let id = LinkpointBase.Uuid.parse(text: idText.trimmingCharacters(in: .whitespaces)) else {
            lastMessage = "“\(idText)” is not a UUID — an animation id looks like 00000000-0000-0000-0000-000000000000."
            return
        }
        adapter.startAnimation(animId: id)
        lastMessage = "Started animation \(idText)."
    }

    func stopAnimation(idText: String) {
        guard let adapter, let id = LinkpointBase.Uuid.parse(text: idText.trimmingCharacters(in: .whitespaces)) else {
            lastMessage = "“\(idText)” is not a UUID — an animation id looks like 00000000-0000-0000-0000-000000000000."
            return
        }
        adapter.stopAnimation(animId: id)
        lastMessage = "Stopped animation \(idText)."
    }

    func stopAllAnimations() {
        guard let adapter else { return }
        adapter.stopAllAnimations()
        lastMessage = "Stopped all animations (Radegast's “stop animations”)."
    }

    func playGesture(itemIdText: String) {
        guard let adapter, let id = LinkpointBase.Uuid.parse(text: itemIdText.trimmingCharacters(in: .whitespaces)) else {
            lastMessage = "“\(itemIdText)” is not a UUID — a gesture's inventory item id looks like 00000000-0000-0000-0000-000000000000."
            return
        }
        if adapter.playGesture(itemId: id) {
            lastMessage = "Playing gesture \(itemIdText)…"
        } else if noAssetFetch {
            lastMessage = "That gesture cannot play while text mode skips asset downloads — its asset cannot be fetched. Turn text mode off in Settings to play gestures."
        } else {
            lastMessage = "That gesture is not in the loaded inventory, or has no asset to play."
        }
    }
}

// MARK: - The window

struct TextModeView: View {
    var model: TextModeViewModel
    /// The signed-in account's full name, or nil when signed out —
    /// passed in from the app so the model can be (re)pointed at
    /// the right account when the window opens.
    let account: String?
    /// The shared minimap adapter (U-79, mirror cycle 44) — the
    /// MARKERS section reads it. Nil when the app does not pass
    /// one (the section shows "Not connected" instead of markers
    /// the shell does not have).
    var minimapAdapter: MacMinimapSessionAdapter? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var localIdText = ""
    @State private var grabX = ""
    @State private var grabY = ""
    @State private var grabZ = ""
    @State private var landmarkName = ""
    @State private var landmarkDescription = ""
    @State private var animationIdText = ""
    @State private var gestureIdText = ""
    @State private var selectedLocalId: Int64?

    private var localId: Int64? { Int64(localIdText.trimmingCharacters(in: .whitespaces)) }

    private var grabPosition: [Float]? {
        guard let x = Float(grabX), let y = Float(grabY), let z = Float(grabZ) else { return nil }
        return [x, y, z]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.statusText)
                .foregroundStyle(.secondary)
            if model.isAttached {
                Text(model.noAssetFetch
                     ? "Text mode is ON — scene assets are not being fetched; nearby objects, chat, and inventory keep flowing."
                     : "Text mode is OFF — scene assets fetch normally.")
                    .foregroundStyle(.secondary)
            }

            Form {
                Section("Nearby objects") {
                    if model.nearby.isEmpty {
                        Text(model.isAttached
                             ? "No objects nearby yet — the list fills as ObjectUpdate arrives."
                             : "Log in and connect to see the objects around you.")
                            .foregroundStyle(.secondary)
                    } else {
                        List(model.nearby, selection: $selectedLocalId) { object in
                            HStack {
                                Text("\(object.localId)")
                                    .font(.body.monospaced())
                                Text(positionText(object.position))
                                    .font(.body.monospaced())
                                    .foregroundStyle(.secondary)
                                if let full = object.fullId {
                                    Text(full.description)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                } else {
                                    Text("no full id yet")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .tag(object.localId)
                        }
                        .frame(minHeight: 90)
                    }
                    HStack {
                        Button("Refresh") { model.refresh() }
                            .disabled(!model.canRunVerbs)
                        Button("Use selected") {
                            if let selected = selectedLocalId {
                                localIdText = "\(selected)"
                            }
                        }
                        .disabled(selectedLocalId == nil)
                        .help("Put the selected object's local id into the touch / grab field below.")
                    }
                }

                // The MARKERS section (U-79, mirror cycle 44):
                // text mode has no rendered map, so the minimap's
                // text form is this section — the waypoint +
                // markers with distance + bearing as numbers.
                // It reads the same per-session adapter as the
                // minimap window; without one it shows the
                // honest "Not connected" line.
                if let minimapAdapter {
                    MinimapMarkersSectionView(adapter: minimapAdapter)
                } else {
                    Section("Markers") {
                        Text("Not connected")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Touch & grab") {
                    TextField("Object local id", text: $localIdText)
                        .help("The object's local id, as the sim addresses it in ObjectUpdate — pick one from the nearby list above.")
                        .onSubmit { if localId != nil { model.touch(localId: localId!) } }
                    HStack {
                        Button("Touch") { if let id = localId { model.touch(localId: id) } }
                            .disabled(!model.canRunVerbs || localId == nil)
                            .keyboardShortcut(.defaultAction)
                            .help("Click the object: a grab + de-grab 50 ms apart (ObjectGrab 117 + DeGrab 119).")
                        Button("Grab") { if let id = localId { model.grab(localId: id) } }
                            .disabled(!model.canRunVerbs || localId == nil)
                            .help("Grab and hold the object (ObjectGrab 117) until you release it.")
                        Button("Release") { if let id = localId { model.release(localId: id) } }
                            .disabled(!model.canRunVerbs || localId == nil)
                            .help("Let go of the grabbed object (DeGrab 119).")
                    }
                    if let grabbed = model.grabbedLocalId {
                        Text("Holding object \(grabbed) — move it below, or release it.")
                            .foregroundStyle(.secondary)
                        HStack {
                            TextField("X", text: $grabX)
                            TextField("Y", text: $grabY)
                            TextField("Z", text: $grabZ)
                        }
                        .help("The pointer's region-space position, in metres — the move goes out as ObjectGrabUpdate 118 with this position.")
                        Button("Move grabbed object") {
                            if let position = grabPosition {
                                model.moveGrabbed(localId: grabbed, position: position)
                            }
                        }
                        .disabled(!model.canRunVerbs || grabPosition == nil)
                    }
                }

                Section("Landmarks") {
                    TextField("Landmark name", text: $landmarkName)
                        .help("The landmark is created at the position you are standing at — the grid builds it, so no position is sent.")
                        .onSubmit { model.createLandmark(name: landmarkName, description: landmarkDescription) }
                    TextField("Description (optional)", text: $landmarkDescription)
                    Button("Create landmark here") {
                        model.createLandmark(name: landmarkName, description: landmarkDescription)
                    }
                    .disabled(!model.canRunVerbs)
                    if model.landmarks.isEmpty {
                        Text("No landmarks yet — create one above, or fetch inventory to see the Landmarks folder.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.landmarks) { landmark in
                            HStack {
                                Text(landmark.name)
                                Spacer()
                                Button("Teleport") { model.teleport(to: landmark) }
                                    .disabled(!model.canRunVerbs)
                                    .help("Teleport to this landmark (TeleportLandmarkRequest 65).")
                            }
                        }
                    }
                }

                Section("Animations & gestures") {
                    TextField("Animation id (UUID)", text: $animationIdText)
                        .help("An animation asset id, as a UUID — start or stop it on your own avatar (AgentAnimation, High 5).")
                    HStack {
                        Button("Start animation") { model.startAnimation(idText: animationIdText) }
                            .disabled(!model.canRunVerbs)
                        Button("Stop animation") { model.stopAnimation(idText: animationIdText) }
                            .disabled(!model.canRunVerbs)
                        Button("Stop all animations") { model.stopAllAnimations() }
                            .disabled(!model.canRunVerbs)
                            .help("Radegast's “stop animations”: one batched AgentAnimation turning off everything this session started, the AO playlist, and the sim-signaled set.")
                    }
                    TextField("Gesture inventory item id (UUID)", text: $gestureIdText)
                        .help("A gesture's inventory item id — the core resolves it to its asset id and plays it (v2 gesture playback).")
                        .onSubmit { model.playGesture(itemIdText: gestureIdText) }
                    Button("Play gesture") { model.playGesture(itemIdText: gestureIdText) }
                        .disabled(!model.canRunVerbs)
                        .help("Play the gesture. While text mode skips asset downloads the gesture asset cannot be fetched, so the core refuses — the message says so instead of failing silently.")
                }
            }
            .formStyle(.grouped)

            if !model.lastMessage.isEmpty {
                Text(model.lastMessage)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help("Close this window (Escape).")
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 560)
        .onAppear { model.configure(account: account) }
    }

    private func positionText(_ position: (x: Float, y: Float, z: Float)) -> String {
        String(format: "<%.1f, %.1f, %.1f>", position.x, position.y, position.z)
    }
}

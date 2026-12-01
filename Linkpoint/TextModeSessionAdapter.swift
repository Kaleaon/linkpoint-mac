import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift,
// AnimeshSessionAdapter.swift, MacroSessionAdapter.swift and
// VoiceSessionAdapter.swift) that touches the generated framework
// for U-60. It is written against the standard Kotlin/Native
// Obj-C export shapes for the base symbols named in
// docs/TEXT-MODE-MACOS.md — it has NOT been compiled against a
// built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and no live `ViewerSession` exists in the shell yet
// (cycle 1), so no live session exists to construct this adapter
// with. The adapter takes the session as an init parameter on
// purpose: it cannot be used before a session exists, and it never
// opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession.updateTextModeSettings(settings:)` —
//     (ViewerSession.kt:2079) and
//     `LinkpointBase.TextModeSettings(noAssetFetch:)` — Kotlin data
//     class, one Bool field;
//   * `session.textModeSettings.value` — `StateFlow<TextModeSettings>`
//     read (ViewerSession.kt:521-522); the `.value` read follows the
//     voice adapter's `session.voice.availability.value` pattern;
//   * `session.touchObject(localId:surface:)` / `grabObject(localId:
//     grabOffset:surface:)` / `moveGrabbedObject(objectId:
//     grabOffsetInitial:grabPosition:timeSinceLastMs:surface:)` /
//     `releaseGrab(localId:surface:)` (ViewerSession.kt:2123 / 2139 /
//     2150 / 2159) — Kotlin default arguments do NOT cross into
//     Swift, so the surface is always passed explicitly here, as the
//     core's `GrabSurfaceInfo.ZERO` (the no-pick click —
//     Messages.kt:814-833). The spelling used here,
//     `LinkpointBase.MessagesGrabSurfaceInfo.zero`, is the flattened
//     nested-class form (Kotlin `object Messages` + nested
//     `GrabSurfaceInfo` + companion `ZERO`); if the header names it
//     differently (`Messages.GrabSurfaceInfo.zero`, a `shared`
//     accessor, or another shape), correct ONLY the
//     `grabSurfaceZero()` helper below — every verb call goes
//     through it;
//   * the `FloatArray` bridging in `floatArray(_:)` — Kotlin
//     `FloatArray` (grab offsets / positions, LLVector3, 3 floats)
//     spelled here as `KotlinFloatArray` with `setIndex(_:value:)`;
//     confirm the constructor + accessor names against the header;
//   * `LinkpointBase.Uuid.parse(text:)` — Kotlin companion
//     `Uuid.parse` (base/Uuid.kt:80) returns `Uuid?`; confirm the
//     static-method spelling and that a bad string yields nil
//     (never a throw — the view model relies on nil for its
//     "not a UUID" message);
//   * `session.scene.snapshot()` — `SceneStore.snapshot()`
//     (SceneStore.kt:27) returns `List<SimObject>`; confirm the
//     NSArray bridging and that `SimObject.localId` (Kotlin Long
//     → Int64), `.fullId` (`Uuid?`), and `.position` (`Vec3`,
//     Math.kt:5 — `.x` / `.y` / `.z` Float) read as spelled here;
//   * `session.landmarksFolderId()` (ViewerSession.kt:2165),
//     `session.createLandmark(name:description:)` (:2179),
//     `session.landmarks()` (:2194) — `List<InventoryItem>`;
//     confirm `InventoryItem.id` (Uuid), `.name`, `.description`
//     (Models.kt:110-113);
//   * `session.teleportToLandmark(landmarkId:)` (:2200),
//     `session.startAnimation(animId:)` (:2211),
//     `session.stopAnimation(animId:)`, `session.stopAllAnimations()`
//     (:2232), `session.playGesture(itemId:)` (:2248) and
//     `session.playGestureAsset(assetId:)` (:2267) — both return
//     Kotlin Boolean → Bool;
//   * `requireConnected()` — every verb throws when the session is
//     not connected (a Kotlin throw from a non-suspend function
//     crosses as an NSException, which Swift cannot catch). The
//     view model therefore gates every verb button on `isAttached`
//     and the adapter is never called without a live session; if
//     the header shows a safer shape, prefer it.
// Do NOT work around a mismatch by re-implementing the wire
// messages, the landmark creation, the gesture playback, or the
// download gates in Swift: shared behaviour travels via
// linkpoint-base, always. The shell hands the core ids and text
// and reads back the RESULT.

import LinkpointBase

// MARK: - Plain-Swift values (the text-mode window consumes these, never Kotlin types)

/// One landmark, as the text-mode window lists it. Mirrors base
/// `InventoryItem` (Models.kt:110-113) — id, name, description.
/// The created item's id is sim-assigned and arrives via
/// UpdateCreateInventoryItem / the folder's next fetch — the shell
/// never invents one.
struct MacLandmark: Equatable, Identifiable {
    var id: String { itemId.description }
    let itemId: LinkpointBase.Uuid
    let name: String
    let description: String
}

/// One nearby object, as the text-mode window lists it — the
/// text shell's world model, read from the SceneStore snapshot.
/// Mirrors base `SimObject` (Objects.kt:54-56 + position): the
/// local id the touch/grab verbs take, the full id the move verb
/// takes, and the region-relative position.
struct MacNearbyObject: Equatable, Identifiable {
    var id: Int64 { localId }
    let localId: Int64
    /// Nil until the sim sends the full id (a fresh ObjectUpdate
    /// carries it; a compressed update may not yet).
    let fullId: LinkpointBase.Uuid?
    let position: (x: Float, y: Float, z: Float)

    static func == (lhs: MacNearbyObject, rhs: MacNearbyObject) -> Bool {
        lhs.localId == rhs.localId
            && lhs.fullId?.description == rhs.fullId?.description
            && lhs.position == rhs.position
    }
}

// MARK: - The adapter

/// The U-60 half of the base session, behind a class the
/// text-mode window drives once a session is connected.
/// Constructed with the live `ViewerSession` — never before one
/// exists.
///
/// Threading: the core sends the grab / landmark / animation
/// messages on the session's own circuit (touchObject even
/// launches its 50 ms grab + de-grab pair on the session scope);
/// this adapter adds no thread of its own. The drag state below
/// (which object is grabbed, the offset it was grabbed at, when
/// the last move went out) is the shell's mouse-drag bookkeeping
/// — the core owns the wire shape, the shell owns the pointer.
///
/// Drag model (macOS parameters — mouse, not touch): a grab
/// starts with a click (grabObject, offset zero for a plain
/// grab), drags send moveGrabbedObject with the pointer's
/// region-space position, and mouse-up sends releaseGrab. The sim
/// caps `timeSinceLastMs` at 100 — the adapter clamps to it, and
/// the first move after a grab reports 0.
final class LinkpointBaseTextModeAdapter {
    private let session: LinkpointBase.ViewerSession

    /// The local id currently grabbed, if any — set by
    /// `grabObject`, cleared by `releaseGrab`. The window shows
    /// it so a grab that never got its release is visible, not
    /// silent.
    private(set) var grabbedLocalId: Int64?

    /// The offset the current grab started at (zero for a plain
    /// grab) — the sim wants the SAME initial offset on every
    /// move of that grab (Messages.kt:879-899).
    private var grabOffsetInitial: [Float] = [0, 0, 0]

    /// When the last move of the current grab went out, for
    /// `timeSinceLastMs`. Nil until the first move.
    private var lastMoveAt: Date?

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Settings

    /// Push the shell's settings into the core
    /// (`ViewerSession.updateTextModeSettings`). The shell
    /// persists them (`TextModeSettingsStore`); the core owns the
    /// shape and the default. Call on connect and after every
    /// Settings-window change while connected. Settings are
    /// per-account and survive disconnect — the core never clears
    /// them, so the session cycle re-applies the stored value on
    /// every connect.
    func applySettings(_ settings: MacTextModeSettings) {
        session.updateTextModeSettings(settings: LinkpointBase.TextModeSettings(
            noAssetFetch: settings.noAssetFetch))
    }

    /// The core's current text-mode value, read on demand
    /// (`ViewerSession.textModeSettings`). The window reads this
    /// after attaching so its status line shows what the session
    /// actually has, not what the store last wrote — the two can
    /// disagree until the session cycle applies the stored value.
    func currentSettings() -> MacTextModeSettings {
        MacTextModeSettings(noAssetFetch: session.textModeSettings.value.noAssetFetch)
    }

    // MARK: Touch / grab (ObjectGrab 117 / GrabUpdate 118 / DeGrab 119)

    /// Touch an object (U-60): a grab + de-grab 50 ms apart
    /// (ViewerSession.touchObject) — the click. Takes the local
    /// id, as the sim addresses objects in ObjectUpdate. The
    /// surface is the core's no-pick default (`GrabSurfaceInfo.
    /// ZERO`, Messages.kt:814-833 — all-zero vectors, face 0,
    /// libomv's `ClickObject(localID)` shape).
    func touchObject(localId: Int64) {
        session.touchObject(localId: localId, surface: Self.grabSurfaceZero())
    }

    /// Grab an object and hold it (U-60, ObjectGrab, Low 117):
    /// the grab stays held until `releaseGrab`; drag updates go
    /// through `moveGrabbedObject`. The offset is the region-space
    /// offset from the object's position to the grab point — zero
    /// for a plain grab, which is what the window sends; a
    /// surface-pick offset is a later chunk, not this one.
    func grabObject(localId: Int64, grabOffset: [Float] = [0, 0, 0]) {
        session.grabObject(
            localId: localId,
            grabOffset: Self.floatArray(grabOffset),
            surface: Self.grabSurfaceZero())
        grabbedLocalId = localId
        grabOffsetInitial = grabOffset
        lastMoveAt = nil
    }

    /// Move a grabbed object (U-60, ObjectGrabUpdate, Low 118):
    /// takes the object's FULL id, per the template — the shell
    /// resolves the local id via the SceneStore snapshot, exactly
    /// as the core's own comment directs (ViewerSession.kt:2150).
    /// Returns false when the object has no full id yet (its
    /// ObjectUpdate has not arrived) — the window reports that,
    /// never a guessed id. `grabPosition` is the pointer's
    /// region-space position; `timeSinceLastMs` is measured here
    /// from the last move and clamped to the sim's 100 ms cap.
    @discardableResult
    func moveGrabbedObject(localId: Int64, grabPosition: [Float]) -> Bool {
        guard let objectId = fullId(forLocalId: localId) else {
            return false
        }
        let now = Date()
        let elapsedMs: Int64
        if let last = lastMoveAt {
            elapsedMs = min(max(Int64(now.timeIntervalSince(last) * 1000), 0), 100)
        } else {
            elapsedMs = 0
        }
        lastMoveAt = now
        session.moveGrabbedObject(
            objectId: objectId,
            grabOffsetInitial: Self.floatArray(grabOffsetInitial),
            grabPosition: Self.floatArray(grabPosition),
            timeSinceLastMs: elapsedMs,
            surface: Self.grabSurfaceZero())
        return true
    }

    /// Release a grabbed object (U-60, ObjectDeGrab, Low 119):
    /// the same surface that went out with the grab goes out here
    /// (LibreMetaverse sends the identical entry in both packets
    /// — Messages.kt:902-913). Clears the drag state even when
    /// the grab was started by another path.
    func releaseGrab(localId: Int64) {
        session.releaseGrab(localId: localId, surface: Self.grabSurfaceZero())
        if grabbedLocalId == localId {
            grabbedLocalId = nil
            lastMoveAt = nil
        }
    }

    // MARK: Landmarks (CreateInventoryItem 305 / TeleportLandmarkRequest 65)

    /// The Landmarks system folder's id, or nil until inventory
    /// knows it (ViewerSession.landmarksFolderId). The window
    /// shows "fetch inventory first" while this is nil — the
    /// core refuses a create with the same words
    /// (ViewerSession.kt:2179-2189).
    func landmarksFolderId() -> LinkpointBase.Uuid? {
        session.landmarksFolderId()
    }

    /// Create a landmark at the agent's current position (U-60):
    /// CreateInventoryItem (Low 305) with Type = AT_LANDMARK (3)
    /// and InvType = IT_LANDMARK (3) into the Landmarks folder,
    /// zero transaction id — the simulator builds the landmark
    /// asset from where the agent stands, so no asset data and no
    /// position are sent. Returns true on send, false when the
    /// folder is not known yet or the name is blank — the window
    /// reports the reason, never a success it did not get.
    func createLandmark(name: String, description: String = "") -> Bool {
        session.createLandmark(name: name, description: description)
    }

    /// The landmarks in the Landmarks folder, from inventory
    /// state (empty until the shell fetches it). The window
    /// refreshes this list when it opens and after a create — the
    /// created item's id arrives via UpdateCreateInventoryItem /
    /// the folder's next fetch, so a fresh create does not appear
    /// until then.
    func landmarks() -> [MacLandmark] {
        guard let raw = session.landmarks() as? NSArray else {
            return []
        }
        return raw.compactMap { item in
            guard let item = item as? LinkpointBase.InventoryItem else {
                return nil
            }
            return MacLandmark(itemId: item.id, name: item.name, description: item.description)
        }
    }

    /// Teleport to a landmark by its inventory item id (U-60,
    /// TeleportLandmarkRequest, Low 65).
    func teleportToLandmark(_ landmark: MacLandmark) {
        session.teleportToLandmark(landmarkId: landmark.itemId)
    }

    // MARK: Animations + gestures (AgentAnimation High 5)

    /// Start an animation on our own avatar (U-60): one
    /// AgentAnimation toggle out (the same batched codec the AO
    /// engine uses). The core remembers it in `ownAnimations`
    /// so `stopAllAnimations` can stop it later.
    func startAnimation(animId: LinkpointBase.Uuid) {
        session.startAnimation(animId: animId)
    }

    /// Stop one animation on our own avatar (U-60): one
    /// AgentAnimation toggle out.
    func stopAnimation(animId: LinkpointBase.Uuid) {
        session.stopAnimation(animId: animId)
    }

    /// Stop every animation on our own avatar (U-60, Radegast's
    /// "stop all animations"): one batched AgentAnimation with an
    /// off toggle for each animation we started, each AO animation
    /// currently playing, and each animation the sim last
    /// signaled. A pulse, not an AO disable — the AO engine
    /// re-asserts its animations on the next motion signal.
    func stopAllAnimations() {
        session.stopAllAnimations()
    }

    /// Play a gesture by its inventory item id (U-60): the core
    /// resolves the item to its asset id, fetches the v2 asset
    /// through the ViewerAsset cap, and plays it in the session
    /// scope. Returns true when playback started, false (plus a
    /// core notice) when the item is not in the loaded inventory
    /// or has no asset id — and false when no-asset-fetch is on,
    /// because the gesture asset cannot be fetched then
    /// (GestureFetcher.kt:40 — the gate returns null). The window
    /// says so in plain words; it never claims a gesture played
    /// that the core refused.
    func playGesture(itemId: LinkpointBase.Uuid) -> Bool {
        session.playGesture(itemId: itemId)
    }

    /// Play a gesture by its asset id (U-60): fetches the v2 asset
    /// and plays it in the session scope. Returns false when the
    /// fetch cannot start (no-asset-fetch is on, or no ViewerAsset
    /// cap yet).
    func playGestureAsset(assetId: LinkpointBase.Uuid) -> Bool {
        session.playGestureAsset(assetId: assetId)
    }

    // MARK: World model (the text shell's nearby list)

    /// The objects the session currently knows, from the
    /// SceneStore snapshot — the text shell's world model, with no
    /// renderer and no asset fetch (D60.4: ObjectUpdate → SceneStore
    /// → `nearby` keeps flowing while downloads are gated). Sorted
    /// by local id, so the list is stable while objects arrive.
    func nearbyObjects() -> [MacNearbyObject] {
        guard let raw = session.scene.snapshot() as? NSArray else {
            return []
        }
        return raw.compactMap { item in
            guard let object = item as? LinkpointBase.SimObject else {
                return nil
            }
            return MacNearbyObject(
                localId: object.localId,
                fullId: object.fullId,
                position: (object.position.x, object.position.y, object.position.z))
        }.sorted { $0.localId < $1.localId }
    }

    /// The full id for a local id, from the current snapshot —
    /// the move verb's resolution step, exposed so the window can
    /// say "no full id yet" before the user drags.
    func fullId(forLocalId localId: Int64) -> LinkpointBase.Uuid? {
        nearbyObjects().first { $0.localId == localId }?.fullId
    }

    // MARK: - Bridging helpers (FIRST XCODE BUILD pins — see the banner)

    /// The core's no-pick click surface (`GrabSurfaceInfo.ZERO`,
    /// Messages.kt:814-833). Every verb call passes it explicitly
    /// because Kotlin default arguments do not cross into Swift.
    /// Correct ONLY this helper if the generated header names the
    /// nested class or the companion property differently.
    private static func grabSurfaceZero() -> LinkpointBase.MessagesGrabSurfaceInfo {
        LinkpointBase.MessagesGrabSurfaceInfo.zero
    }

    /// A Kotlin `FloatArray` (LLVector3 — exactly 3 floats) from
    /// Swift floats. The caller guarantees the count; the core
    /// requires it (`Messages.kt:864` — "grabOffset is an
    /// LLVector3 (3 floats)").
    private static func floatArray(_ values: [Float]) -> KotlinFloatArray {
        precondition(values.count == 3, "grab vectors are LLVector3 (3 floats each)")
        let array = KotlinFloatArray(size: 3)
        for (index, value) in values.enumerated() {
            array.setIndex(Int32(index), value: value)
        }
        return array
    }
}

import Foundation
import simd

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place that touches the generated framework
// for HUDs. It is written against the standard Kotlin/Native Obj-C
// export shapes for the base symbols named in docs/HUD-MACOS.md —
// it has NOT been compiled against a built framework (no Xcode on
// this VM; base Apple targets UNVERIFIED), and `ViewerSession.connect`
// is not wired yet (cycle 1), so no live `ViewerSession` exists in
// the shell to construct this adapter with. The adapter takes the
// session as an init parameter on purpose: it cannot be used
// before a session exists, and it never opens a UDP circuit or a
// login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and correct,
// in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `session.attachments` — public `val attachments:
//     AttachmentStore` (ViewerSession.kt:234);
//     `AttachmentStore.hudAttachments(agentId:)` /
//     `worldAttachments(agentId:)` return Kotlin
//     `List<AvatarAttachment>` — confirm the NSArray bridging
//     spelled here, and `session.selfId` (ViewerSession.kt:719,
//     Kotlin `Uuid?` → optional);
//   * `AvatarAttachment` properties `agentId: Uuid`,
//     `point: AttachmentPoint`, `objectId: Uuid`,
//     `objectLocalId: Long` (Attachments.kt:110-113), and
//     `AttachmentPoint.id: Int` / `AttachmentPoint.isHud: Bool`
//     (Attachments.kt:83) — Kotlin enum entries surface as class
//     instances; confirm the property spellings;
//   * the live touch send: `ViewerSession.touchObject(localId:
//     surface:)` (ViewerSession.kt:2703 — ObjectGrab Low 117 then
//     ObjectDeGrab Low 119, 50 ms apart, on the live circuit) and
//     `Messages.GrabSurfaceInfo` (Messages.kt:818 — the nested
//     data class's export spelling, and its FloatArray parameters
//     bridging as KotlinFloatArray / NSArray) for the
//     `sendHudTouch` TODO stub below; `grabObject` / `releaseGrab`
//     (ViewerSession.kt:2719/2739) are the held-grab pair if a
//     drag chunk ever needs them;
//   * the worn object's NAME (for the §3 '#'-hiding rule): the
//     base `AvatarAttachment` carries no name — names arrive with
//     object properties in the scene layer. Until that source is
//     confirmed, `refreshDisplayState` takes the names from its
//     caller and treats an unknown name as visible (never hidden
//     on a guess).
// Do NOT work around a mismatch by re-implementing classification,
// the AttachmentStore split, or the grab builders in Swift:
// shared behaviour travels via linkpoint-base, always.
// Classification is the core's (the root State byte, below); the
// grab wire format is the core's (Messages.kt); this adapter only
// reads the results and models the shell-side routing.

import LinkpointBase

// MARK: - Classification (contract §1–§2)

/// Decode the attachment point from a linkset root's ObjectUpdate
/// State byte. The point arrives nibble-swapped on the wire:
///
///     point = ((state & 0xF0) >> 4) | ((state & 0x0F) << 4)
///
/// Verified pairs (contract §1): 31 ↔ 0xF1, 35 ↔ 0x32, 38 ↔ 0x62,
/// 55 ↔ 0x73; 0 stays 0. The point lives on the linkset ROOT only.
///
/// Note on layering: the core's own ingestion
/// (`AttachmentStore.applyObject`) already consumes the decoded
/// point, so records read back through the store carry a decoded
/// `AttachmentPoint` and this swap is NOT applied to them a second
/// time. This function is the contract pin for any raw State byte
/// the shell itself reads (and for the first-build check that the
/// core's decode and the contract agree).
func hudAttachPoint(fromStateByte state: UInt8) -> Int {
    let s = Int(state)
    return ((s & 0xF0) >> 4) | ((s & 0x0F) << 4)
}

/// One attachment of the local agent, as the HUD layer consumes
/// it — plain Swift, mapped from base `AvatarAttachment` by the
/// adapter. `isHud` is the base record's own
/// `AttachmentPoint.isHud` (31–38), never re-derived here.
struct MacHudAttachmentRef: Equatable, Identifiable {
    /// The attachment object's full id (base `objectId`).
    let objectId: String
    /// The linkset root's local id (base `objectLocalId`) — the
    /// id the display model selects and the grab addresses.
    let rootLocalId: Int64
    /// The decoded attachment point id (base `point.id`).
    let attachPoint: Int
    /// Base `point.isHud`: a HUD attachment (overlay pass only)
    /// vs a world attachment (world pass only).
    let isHud: Bool

    var id: String { objectId }
}

// MARK: - Display state (contract §3, Lumiya selection model)

/// One worn HUD the user could display: a linkset root local id,
/// its worn name (for the '#'-hiding rule), and its point.
struct MacHudCandidate: Equatable, Identifiable {
    let rootLocalId: Int64
    let name: String
    let attachPoint: Int

    var id: Int64 { rootLocalId }

    /// Names starting with '#' are hidden from the selection list
    /// (Lumiya name rule, contract §3). A hidden HUD is never
    /// auto-selected and cannot be picked in the chooser; it stays
    /// worn, it just has no display affordance.
    var isHiddenFromSelection: Bool { name.hasPrefix("#") }
}

/// The shell-side display state for HUDs (contract §3): ONE
/// displayed HUD (a linkset root local id) or none, its pan
/// offsets and its zoom. Pure Swift — the renderer reads it, the
/// adapter refreshes it from the base store, the (future) HUD
/// chooser drives it. No framework types cross this boundary.
///
/// Rules (all Lumiya, contract §3):
///   * the affordance exists only while at least one HUD is worn;
///   * '#'-named HUDs are hidden from the selection list;
///   * exactly one visible candidate → auto-selected;
///   * selecting a HUD resets pan offsets to 0 and scale to 1.0;
///   * zoom is clamped to [0.4, 1.9];
///   * detaching the displayed HUD clears the selection.
final class HudDisplayState {
    /// The zoom clamp (contract §3, borrowed from
    /// React-Linkpoint's `hud.ts` — the one constant Lumiya's read
    /// paths do not pin).
    static let zoomRange: ClosedRange<Float> = 0.4...1.9

    /// Every worn HUD of the local agent, hidden ones included —
    /// the detach bookkeeping needs the full set.
    private(set) var candidates: [MacHudCandidate] = []

    /// The displayed HUD's linkset root local id, or nil.
    private(set) var displayedRootLocalId: Int64?

    /// Pan offsets, in the fit's local units: offsetX feeds local
    /// Y, offsetY feeds local Z (contract §5). Reset to 0 on
    /// every selection change.
    private(set) var offsetX: Float = 0
    private(set) var offsetY: Float = 0

    /// The displayed HUD's zoom (the fit's userScale). Reset to
    /// 1.0 on every selection change; clamped to `zoomRange`.
    private(set) var userScale: Float = 1.0

    /// The candidates the selection list shows ('#'-names hidden).
    var visibleCandidates: [MacHudCandidate] {
        candidates.filter { !$0.isHiddenFromSelection }
    }

    /// The HUD affordance shows only when the user wears at least
    /// one selectable HUD (contract §3 `hasHUDs()`).
    var hasSelectableHuds: Bool { !visibleCandidates.isEmpty }

    var displayedCandidate: MacHudCandidate? {
        guard let id = displayedRootLocalId else { return nil }
        return candidates.first { $0.rootLocalId == id }
    }

    /// Replace the worn set (the adapter calls this whenever the
    /// base store's HUD list changes). Detach of the displayed
    /// HUD clears the selection; a lone visible candidate is
    /// auto-selected when nothing is displayed.
    func refresh(candidates newCandidates: [MacHudCandidate]) {
        candidates = newCandidates
        if let id = displayedRootLocalId,
           !newCandidates.contains(where: { $0.rootLocalId == id }) {
            clearSelection()
        }
        if displayedRootLocalId == nil {
            let visible = visibleCandidates
            if visible.count == 1 {
                select(rootLocalId: visible[0].rootLocalId)
            }
        }
    }

    /// Display one HUD. Selecting resets pan offsets to 0 and
    /// scale to 1.0 (contract §3) — including re-selecting the
    /// HUD already displayed. Unknown or '#'-hidden roots are
    /// refused: the chooser cannot name them, and neither can a
    /// caller working from the visible list.
    func select(rootLocalId: Int64) {
        guard visibleCandidates.contains(where: { $0.rootLocalId == rootLocalId }) else { return }
        displayedRootLocalId = rootLocalId
        offsetX = 0
        offsetY = 0
        userScale = 1.0
    }

    /// Display nothing. Worn HUDs render nowhere while unselected
    /// (contract §2, the Lumiya rule).
    func clearSelection() {
        displayedRootLocalId = nil
        offsetX = 0
        offsetY = 0
        userScale = 1.0
    }

    /// Detach bookkeeping for a single root: detaching the
    /// displayed HUD clears the selection (contract §3);
    /// detaching any HUD drops it from the candidate set (the
    /// next `refresh` recomputes bounds from what remains).
    func noteDetached(rootLocalId: Int64) {
        candidates.removeAll { $0.rootLocalId == rootLocalId }
        if displayedRootLocalId == rootLocalId {
            clearSelection()
        }
    }

    /// Pan the displayed HUD. The renderer clamps the result so
    /// some part of the HUD stays reachable (contract §4); the
    /// state itself stores what the user asked for.
    func setPan(offsetX newX: Float, offsetY newY: Float) {
        offsetX = newX
        offsetY = newY
    }

    /// Zoom the displayed HUD, clamped to [0.4, 1.9].
    func setZoom(_ scale: Float) {
        userScale = Swift.min(Swift.max(scale, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
    }
}

// MARK: - Click routing model (contract §6)

/// A per-face pick against the displayed HUD linkset, as the
/// renderer's ray picker will produce it (nearest hit wins): the
/// prim's linkset root, the face, and the face's UV and
/// TE-transformed ST coordinates. A touch without face + ST is a
/// contract violation, not a simplification (§6) — this type has
/// no face-less shape on purpose.
///
/// TODO(first-Xcode-build): the picker itself lands with the
/// renderer chunk (Filament ray picking against the HUD scene).
/// Until then this value is constructed only by tests and by the
/// world view's future picking code; the routing model below is
/// complete against it.
struct MacHudPick: Equatable {
    let rootLocalId: Int64
    let faceIndex: Int32
    /// (u, v) on the picked face.
    let uv: SIMD2<Float>
    /// (s, t) — UV after the face's texture-entry transform.
    let st: SIMD2<Float>
}

/// The one SurfaceInfo a HUD touch sends (contract §6), in plain
/// Swift — the shape the base `Messages.GrabSurfaceInfo` carries:
/// `{ FaceIndex, Position = (0, hx, hy), UVCoord = (u, v, 0),
/// STCoord = (s, t, 0), Normal = (0,0,0), Binormal = (0,0,0) }`.
struct MacHudSurfaceInfo: Equatable {
    let faceIndex: Int32
    /// (0, hx, hy) — hx/hy from the §6 touch conversion.
    let position: SIMD3<Float>
    let uvCoord: SIMD3<Float>
    let stCoord: SIMD3<Float>
    let normal: SIMD3<Float>
    let binormal: SIMD3<Float>

    static func make(pick: MacHudPick, hx: Float, hy: Float) -> MacHudSurfaceInfo {
        MacHudSurfaceInfo(
            faceIndex: pick.faceIndex,
            position: SIMD3<Float>(0, hx, hy),
            uvCoord: SIMD3<Float>(pick.uv.x, pick.uv.y, 0),
            stCoord: SIMD3<Float>(pick.st.x, pick.st.y, 0),
            normal: SIMD3<Float>(0, 0, 0),
            binormal: SIMD3<Float>(0, 0, 0))
    }
}

/// The wire payload of one HUD touch: ObjectGrab (Low 117) then
/// ObjectDeGrab (Low 119), reliable, GrabOffset (0,0,0), exactly
/// one SurfaceInfo — the same surface in both packets (contract
/// §6). Built by the routing model; sent by the TODO stub below
/// once the first Xcode build confirms the base spellings.
struct MacHudGrabPayload: Equatable {
    let rootLocalId: Int64
    let grabOffset: SIMD3<Float>
    let surface: MacHudSurfaceInfo

    /// The base builders this payload maps onto (Messages.kt):
    /// `objectGrab` (Low 117) / `objectDeGrab` (Low 119), or the
    /// session's combined `touchObject` (grab, 50 ms, de-grab).
    static let grabMessageName = "ObjectGrab (Low 117)"
    static let deGrabMessageName = "ObjectDeGrab (Low 119)"
}

/// What a click in the viewport does, decided HUD-first (contract
/// §6): a click that hits a HUD prim is consumed by the HUD and
/// must never also orbit the camera, drag, or fall through to the
/// world behind it; anything else passes to the world untouched.
enum MacHudClickOutcome: Equatable {
    case consumedByHud(payload: MacHudGrabPayload)
    case passedToWorld
}

// MARK: - The adapter

/// The HUD half of the base session, behind a class the world
/// view drives once a session is connected. Constructed with the
/// live `ViewerSession` — never before one exists.
///
/// Separation (contract §2): the split between HUD and world
/// attachments is the core's — this adapter reads the local
/// agent's two lists from `AttachmentStore` and never builds the
/// other kind into the wrong pass. Other avatars' HUD attachments
/// are never read at all: HUD joints exist only for the local
/// agent, so another avatar's HUDs are never built, never
/// rendered, never pickable (contract §1) — the only agent id
/// this adapter ever queries with is the session's own.
///
/// Threading: the core's stores are read on the caller's thread
/// here; the session cycle owns deciding which queue the world
/// view reads them on. This adapter adds no thread of its own.
final class LinkpointBaseHudAdapter {
    private let session: LinkpointBase.ViewerSession

    /// The §3 display state: one displayed HUD or none, pan, zoom.
    let displayState = HudDisplayState()

    /// The picked HUD from the most recent consumed click,
    /// recorded in session state (contract §6: after a successful
    /// HUD touch the shell surfaces the picked object in its
    /// object/inspector UI — this tree has no inspector yet, so
    /// the pick is recorded here and docs/HUD-MACOS.md says so).
    private(set) var pickedHudLocalId: Int64?

    /// The grab payload of the most recent consumed click, kept
    /// with the pick for the future inspector and for the
    /// first-build send check.
    private(set) var lastGrabPayload: MacHudGrabPayload?

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Separation (base AttachmentStore lists)

    /// The local agent's HUD attachments (overlay pass only),
    /// straight from `AttachmentStore.hudAttachments` for the
    /// session's own agent id. Empty until the session knows its
    /// own id.
    func ownHudAttachments() -> [MacHudAttachmentRef] {
        guard let selfId = session.selfId else { return [] }
        return mapAttachments(session.attachments.hudAttachments(agentId: selfId))
    }

    /// The local agent's world attachments (world pass only),
    /// straight from `AttachmentStore.worldAttachments`. HUD
    /// objects never appear here and world attachments never
    /// appear in `ownHudAttachments()` — the core's filter is the
    /// split (contract §2).
    func ownWorldAttachments() -> [MacHudAttachmentRef] {
        guard let selfId = session.selfId else { return [] }
        return mapAttachments(session.attachments.worldAttachments(agentId: selfId))
    }

    private func mapAttachments(_ raw: NSArray) -> [MacHudAttachmentRef] {
        // Kotlin List surfaces as NSArray; iterate it as such
        // rather than assuming a Swift-array cast (the Animesh
        // adapter's NSDictionary lesson).
        var out: [MacHudAttachmentRef] = []
        out.reserveCapacity(raw.count)
        for element in raw {
            guard let record = element as? LinkpointBase.AvatarAttachment else { continue }
            out.append(MacHudAttachmentRef(
                objectId: record.objectId.description,
                rootLocalId: record.objectLocalId,
                attachPoint: Int(record.point.id),
                isHud: record.point.isHud))
        }
        return out
    }

    // MARK: Display state feed

    /// Rebuild the display candidates from the base store's HUD
    /// list and refresh the §3 state (auto-select / detach-clear
    /// rules live in `HudDisplayState.refresh`).
    ///
    /// - Parameter names: worn-object names by root local id, from
    ///   the caller's scene/properties layer (see the banner: the
    ///   base attachment record carries no name). A root with no
    ///   known name is treated as visible — never '#'-hidden on a
    ///   guess.
    func refreshDisplayState(names: [Int64: String] = [:]) {
        let candidates = ownHudAttachments().map { ref in
            MacHudCandidate(
                rootLocalId: ref.rootLocalId,
                name: names[ref.rootLocalId] ?? "",
                attachPoint: ref.attachPoint)
        }
        displayState.refresh(candidates: candidates)
    }

    // MARK: Click routing (§6)

    /// Decide one viewport click, HUD first. Call BEFORE any
    /// world/camera handling: when this returns `.consumedByHud`
    /// the caller must not orbit, drag, or world-pick for the
    /// same click.
    ///
    /// - Parameters:
    ///   - pick: the renderer's per-face HUD pick, or nil when the
    ///     click missed every HUD prim. (Picker: TODO with the
    ///     renderer chunk — see `MacHudPick`.)
    ///   - attachPoint: the displayed HUD's worn point — feeds
    ///     the §6 touch conversion only, never placement (§4).
    ///   - showHudAttachments: the §7 master switch. OFF gates
    ///     routing entirely: no hit-testing, the click passes to
    ///     the world untouched.
    func routeClick(
        pick: MacHudPick?,
        attachPoint: Int,
        clickX: Float,
        clickY: Float,
        viewportWidth: Float,
        showHudAttachments: Bool
    ) -> MacHudClickOutcome {
        guard showHudAttachments else { return .passedToWorld }
        guard let pick = pick,
              displayState.displayedRootLocalId == pick.rootLocalId,
              let touch = HudPlacement.hudTouch(
                attachPoint: attachPoint,
                clickX: clickX,
                clickY: clickY,
                viewportWidth: viewportWidth)
        else { return .passedToWorld }

        let surface = MacHudSurfaceInfo.make(pick: pick, hx: touch.x, hy: touch.y)
        let payload = MacHudGrabPayload(
            rootLocalId: pick.rootLocalId,
            grabOffset: SIMD3<Float>(0, 0, 0),
            surface: surface)
        pickedHudLocalId = pick.rootLocalId
        lastGrabPayload = payload
        return .consumedByHud(payload: payload)
    }

    // MARK: - TODO(first-Xcode-build) stubs — plainly labelled
    //
    // The two pieces below are NOT wired. They are stubs with the
    // exact base surface they will call, recorded so the first
    // Xcode build finishes them in this file only. Nothing in the
    // shell calls them yet (there is no world view to call them).

    /// TODO(first-Xcode-build): send one HUD touch on the live
    /// circuit. The payload is complete (contract §6); the send
    /// maps it onto `ViewerSession.touchObject(localId:surface:)`
    /// with a `Messages.GrabSurfaceInfo` built from
    /// `payload.surface` (uvCoord / stCoord as 3-float arrays,
    /// faceIndex, position, normal, binormal) once the banner's
    /// export spellings are confirmed. Until then this records
    /// nothing and sends nothing — it returns false so no caller
    /// can mistake a stub for a delivered touch.
    func sendHudTouch(_ payload: MacHudGrabPayload) -> Bool {
        // TODO(first-Xcode-build): session.touchObject(
        //     localId: payload.rootLocalId,
        //     surface: LinkpointBase.GrabSurfaceInfo(...))
        return false
    }

    /// TODO(first-Xcode-build): the Filament overlay view. The
    /// renderer chunk builds it as a separate Filament View/Scene
    /// with an orthographic camera (x ∈ [−aspect, aspect],
    /// y ∈ [−1, +1]), blended over the world view, clearing depth
    /// only — the modern form of Lumiya's
    /// `glClear(GL_DEPTH_BUFFER_BIT)` (contract §4) — drawing the
    /// displayed HUD fitted by `HudPlacement`, and feeding clicks
    /// to `routeClick` before the world view sees them. This tree
    /// has no renderer or world view yet, so there is deliberately
    /// no view type here: `overlayAvailable` is the honest flag
    /// the (future) world view checks.
    static let overlayAvailable = false
}

import Foundation
import SwiftUI

// MARK: - Water-prim session adapter (cycle 85)
//
// The feed point between a live session and the pure water-prim
// decision (`MacWaterPrimRender`): one adapter per live session,
// owned by `MacViewerSession` (`waterPrimAdapter`), holding the
// render-plan cache and the marker fetch tracker. The cache is
// cleared on disconnect — `MacViewerSession.logout()` and
// `.disconnect()` both call `clear()` — so no plan survives into
// the next session.
//
// This adapter issues NO network traffic and reads NO base
// state yet: the mesh (`MacWaterPrimMesh`), the parsed settings
// (`MacWaterPrimSettings`), and the face-0 colour arrive as
// parameters, because the base supply does not exist in the
// shell yet (no base `WaterPrimSettings` / `PrimMesh` /
// `TextureEntry` feed for the shell to read; U-67 in flight).
// FIRST XCODE BUILD must confirm the feed wiring: the caller
// that supplies the mesh proves it is the prim's local-frame
// geometry (`PrimVolume.build` on the trunk), resolves the
// linkset chain for child prims before calling `plan(for:)`
// (world position/rotation are region-space), and reads face 0
// from the live texture entry. The `RequestObjectProperties-
// Family` send behind a `.fetch` tracker event is a base
// session send, also NOT issued here — the caller acts on the
// returned event, exactly like the trunk's tracker contract.
//
// macOS parameters: the cache is per-SESSION, not per-window
// (one plan set per session, shared by every world-view window
// of that session — the same single-set shape as the glint/fog
// bindings). The adapter is an `ObservableObject` with a
// `planVersion` clock (the cycle-84 reporter precedent) so a
// future world view can observe plan changes; no view reads it
// yet (O85-2, renderer chunk).

/// Per-session water-prim plan cache + marker tracker.
final class MacWaterPrimSessionAdapter: ObservableObject {
    /// Version clock: bumped on every cache/tracker mutation
    /// so observers can refresh (cycle-84 precedent).
    @Published private(set) var planVersion = 0

    /// Render plans by object id, for the live session only.
    private(set) var plans: [UUID: MacWaterPrimPlan] = [:]

    /// The marker tracker: which marked prims still need their
    /// description fetched (format §1).
    private let tracker = MacWaterPrimTracker()

    /// Note a marker appearance / disappearance for `objectId`
    /// (hover text is / is not the U+2800 marker, in-world or
    /// not). Returns the tracker event: `.fetch` when the
    /// description must be requested, `.clear` when the marker
    /// left, `.none` otherwise. The caller sends
    /// `RequestObjectPropertiesFamily` on `.fetch` and calls
    /// `markFetched(_:)` when it goes out.
    func note(objectId: UUID?, isMarker: Bool, isInWorld: Bool) -> MacWaterPrimTracker.Event {
        tracker.note(objectId: objectId, isMarker: isMarker, isInWorld: isInWorld)
    }

    /// The description fetch for `objectId` went out — later
    /// batches must not re-offer it.
    func markFetched(_ objectId: UUID) {
        tracker.markFetched(objectId)
        planVersion += 1
    }

    /// True when `objectId` is currently a marked prim.
    func isMarked(_ objectId: UUID) -> Bool { tracker.isMarked(objectId) }

    /// Number of marked prims currently tracked.
    var markedCount: Int { tracker.markedCount }

    /// Compute the render plan for a marked prim and cache it
    /// under its full id. Objects with no full id are planned
    /// but not cached (nothing stable to key on). Call
    /// `invalidate(objectId:)` first when re-planning an object
    /// whose description was re-fetched — a cached plan is
    /// returned as-is only by `cachedPlan(for:)`, never here.
    func plan(
        for object: MacWaterPrimObject,
        settings: MacWaterPrimSettings,
        mesh: MacWaterPrimMesh,
        eep: MacEepWater = .defaultWater
    ) -> MacWaterPrimPlan {
        let plan = MacWaterPrimRender.planFor(object: object, settings: settings, mesh: mesh, eep: eep)
        if let id = object.fullId {
            plans[id] = plan
            planVersion += 1
        }
        return plan
    }

    /// The cached plan for `objectId`, if one was computed this
    /// session.
    func cachedPlan(for objectId: UUID) -> MacWaterPrimPlan? {
        plans[objectId]
    }

    /// Drop the cached plan for `objectId` (description
    /// re-fetched, prim left, or face-0 colour changed).
    func invalidate(objectId: UUID) {
        if plans.removeValue(forKey: objectId) != nil {
            planVersion += 1
        }
    }

    /// Drop tracked ids and cached plans for objects that left
    /// the region.
    func prune(knownIds: Set<UUID>) {
        tracker.prune(knownIds: knownIds)
        let before = plans.count
        plans = plans.filter { knownIds.contains($0.key) }
        if plans.count != before {
            planVersion += 1
        }
    }

    /// Drop the whole plan cache and the tracker. Called from
    /// `MacViewerSession.logout()` and `.disconnect()` — no plan
    /// survives into the next session.
    func clear() {
        plans.removeAll()
        tracker.clear()
        planVersion += 1
    }
}

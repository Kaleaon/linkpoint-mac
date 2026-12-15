import Foundation
import Observation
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
// bindings). The adapter is `@Observable` with a
// `planVersion` clock (the cycle-84 reporter precedent) so a
// future world view can observe plan changes; the draw half
// (cycle 87: `drawnObjectIds` + `surfaceFootprint(for:)` below;
// cycle 88: `wallGeometry(for:)` for the finite-box side walls;
// cycle 89: `displacerCut(for:)` + `regionDisplacerSlots`
// for the displacer cuts)
// is the seam the world view's renderer reconcile reads — no
// view reads it yet (O87-1, Filament world view). Cycle 91
// adds the reflections-cubemap session state
// (`currentEnvironmentMap` / `setEnvironmentMap(_:)`): the
// world view's environment sync writes it on BOTH branches —
// nil on teardown, the reflections cubemap on rebuild — beside
// the region water's bind, and each window's
// `MacWaterPrimRenderer` is driven from it via
// `bindEnvironmentMap(_:)`. Cycle 92 adds the plan-time
// eye-inside seam (`isEyeInsideVolume(for:)`): the world
// view's reconcile computes the flag while the mesh is in hand
// and carries it on the `MacWaterPrimRendererEntry` it builds —
// the trunk's `WorldRenderer.syncWaterPrims`, translated.
// Cycle 93 closes D91-3 (`syncEnvironmentMaps(reflectionsTexture:
// dynamicSkyIbl:regionWater:primRenderer:)`): the pinned
// call-site contract is now a real method driving BOTH water
// binds — region first, then prim — on the teardown-null AND
// rebuild branches of the ~1/s environment sync, fed by the
// `MacReflectionsManager` cubemap source. Cycle 104 adds the
// mesh/sculpt supply seam (`meshSupply` /
// `planWithSupply(for:settings:parametricMesh:distance:)`):
// the trunk's `WorldRenderer.syncWaterPrims` branch,
// translated — a sculpt/mesh prim plans from the supply's
// triangulated mesh, a parametric prim from the caller's
// mesh, and a prim whose asset is still downloading plans
// on a later sync (nil — the caller re-invokes on the
// object-sync cadence). The supply is nil until the session
// cycle wires it; until then sculpt prims plan on a later
// sync too, never as parametric water. Cycle 118 adds the
// screen-space refraction bind driver
// (`syncRefractionMaps(refractionTexture:regionWater:
// primRenderer:)`): the trunk's `WorldRenderer.
// syncEnvironment` refraction hunk, translated — both water
// binds from the world view's `MacRefractionPass` texture
// on the environment cadence, beside the cubemap binds.
// Unlike the cubemap there is NO session state for the
// refraction texture (no `currentRefractionMap`): the pass
// is one per world-view window (D117-4), so the texture is
// per-window, not per-session — the caller passes its
// window's pass texture each sync and the identity gates
// make the re-drive a no-op when nothing moved.

/// Per-session water-prim plan cache + marker tracker.
@Observable
final class MacWaterPrimSessionAdapter {
    /// Version clock: bumped on every cache/tracker mutation
    /// so observers can refresh (cycle-84 precedent).
    private(set) var planVersion = 0

    /// Render plans by object id, for the live session only.
    @ObservationIgnored private(set) var plans: [UUID: MacWaterPrimPlan] = [:]

    /// The marker tracker: which marked prims still need their
    /// description fetched (format §1).
    private let tracker = MacWaterPrimTracker()

    /// The mesh/sculpt asset supply (cycle 104, trunk
    /// `3b0b7c70`): the cached, request-once mesh/sculpt faces
    /// `planWithSupply` triangulates from. Nil until the
    /// session cycle wires it (the base `LlMesh` decode /
    /// `Sculpt.build` plugs live on the supply); the adapter
    /// never builds one itself. Wiring is per-session, not
    /// per-window — one supply per session, shared by every
    /// world-view window, like the plan cache itself.
    @ObservationIgnored var meshSupply: MacWaterPrimMeshSupply? = nil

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

    /// Compute the render plan for a marked prim through the
    /// mesh/sculpt supply (cycle 104, trunk `3b0b7c70`):
    /// the trunk's `WorldRenderer.syncWaterPrims` branch,
    /// translated. A sculpt/mesh prim plans from the supply's
    /// triangulated mesh; a parametric prim plans from the
    /// caller's `parametricMesh` (the `PrimVolume.build`
    /// equivalent — the adapter still owns no parametric
    /// builder). Returns nil — the prim is planned on a later
    /// sync — when the object is a sculpt/mesh prim whose
    /// asset has not arrived yet (no supply wired, or the
    /// supply's fetchers still downloading); the caller
    /// re-invokes on the object-sync cadence, exactly like the
    /// trunk re-running `syncWaterPrims` every sync. A nil
    /// return caches nothing and bumps no version: the next
    /// sync re-offers the prim. Displacer prims go through
    /// the same supply (their cut is bounds-based, so the
    /// triangulated mesh works for them too) — the caller
    /// hands `displacerCut(for:mesh:...)` the triangulated
    /// mesh the same way.
    func planWithSupply(
        for object: MacWaterPrimObject,
        settings: MacWaterPrimSettings,
        parametricMesh: MacWaterPrimMesh,
        distance: Float,
        eep: MacEepWater = .defaultWater
    ) -> MacWaterPrimPlan? {
        if object.hasSculpt {
            guard let supply = meshSupply,
                  let mesh = supply.triangulatedMesh(for: object, distance: distance)
            else { return nil }
            return plan(for: object, settings: settings, mesh: mesh, eep: eep)
        }
        return plan(for: object, settings: settings, mesh: parametricMesh, eep: eep)
    }

    /// The cached plan for `objectId`, if one was computed this
    /// session.
    func cachedPlan(for objectId: UUID) -> MacWaterPrimPlan? {
        plans[objectId]
    }

    /// The object ids whose cached plan is `.water` — the set the
    /// draw half reconciles (cycle 87). Displacers are tracked by
    /// the plan but not drawn; `.notWater` plans draw nothing.
    var drawnObjectIds: Set<UUID> {
        Set(plans.compactMap { id, plan in
            if case .water = plan { return id }
            return nil
        })
    }

    /// The surface footprint for `objectId`'s cached plan
    /// (cycle 87, the draw half): the surface faces' triangles in
    /// world XY at z = 0, or nil when there is no cached `.water`
    /// plan for the id. The caller supplies the prim's mesh and
    /// its linkset-resolved world transform, exactly like
    /// `plan(for:)` — the adapter still owns no mesh feed.
    func surfaceFootprint(
        for objectId: UUID,
        mesh: MacWaterPrimMesh,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> MacWaterPrimRender.MacWaterPrimSurfaceGeometry? {
        guard let plan = plans[objectId] else { return nil }
        return MacWaterPrimRender.surfaceFootprint(
            plan: plan, mesh: mesh,
            worldPosition: worldPosition, worldRotation: worldRotation,
            scale: scale)
    }

    /// The finite-box side walls for `objectId`'s cached plan
    /// (cycle 88, trunk `b8e4fb27`): the four vertical faces of
    /// the box, bottom to water level, as a de-indexed triangle
    /// soup — or an empty geometry when the cached plan is not
    /// a finite-box water plan (non-finite, pitched, cylinder,
    /// sculpt, displacer). The caller supplies the prim's mesh
    /// and its linkset-resolved world transform, exactly like
    /// `plan(for:)` — the adapter still owns no mesh feed.
    func wallGeometry(
        for objectId: UUID,
        mesh: MacWaterPrimMesh,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> MacWaterPrimRender.MacWaterPrimWallGeometry? {
        guard let plan = plans[objectId] else { return nil }
        return MacWaterPrimRender.wallGeometry(
            plan: plan, mesh: mesh,
            worldPosition: worldPosition, worldRotation: worldRotation,
            scale: scale)
    }

    /// Whether the driving eye is inside `objectId`'s water
    /// volume (cycle 92, trunk `84017d51`): ray parity against
    /// the mesh plus below the plan's water level, decided here
    /// at plan time while the mesh is in hand — the trunk's
    /// `WorldRenderer.syncWaterPrims` flag, translated. Returns
    /// nil when there is no cached `.water` plan for the id
    /// (no water, no flag); the caller carries the Bool onto
    /// the `MacWaterPrimRendererEntry` it builds for the
    /// reconcile (`underwater:`), so the renderer swaps that
    /// prim's surface to the underwater variant while the eye
    /// is inside, unless the description sets `U0`. The caller
    /// supplies the prim's mesh and its linkset-resolved world
    /// transform, exactly like `plan(for:)` — the adapter
    /// still owns no mesh feed — and the LIVE eye position,
    /// re-evaluated on the object-sync cadence so a camera
    /// crossing the level flips the flag on the next sync.
    func isEyeInsideVolume(
        for objectId: UUID,
        mesh: MacWaterPrimMesh,
        eye: MacWaterVec3,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> Bool? {
        guard let plan = plans[objectId],
              case let .water(_, _, waterLevel, _, _, _, _) = plan else { return nil }
        return MacWaterPrimRender.isEyeInsideVolume(
            mesh: mesh, eye: eye, waterLevel: waterLevel,
            worldPosition: worldPosition, worldRotation: worldRotation,
            scale: scale)
    }

    /// The object ids whose cached plan is `.displacer` — the
    /// set the world view's reconcile collects into cut
    /// geometries (cycle 89, trunk `dedb0723`). A displacer
    /// prim's own faces stay drawn and it stays pickable, so
    /// this set is a cut source, never a hide set.
    var displacerObjectIds: Set<UUID> {
        Set(plans.compactMap { id, plan in
            if case .displacer = plan { return id }
            return nil
        })
    }

    /// The world-space cut geometry for `objectId`'s cached
    /// plan (cycle 89, trunk `dedb0723`): the displacer prim's
    /// world AABB footprint + Z range, or nil when there is no
    /// cached `.displacer` plan for the id (or the mesh has no
    /// usable bounds). The caller supplies the prim's mesh and
    /// its linkset-resolved world transform, exactly like
    /// `plan(for:)` — the adapter still owns no mesh feed.
    /// The settings are rebuilt from the cached plan, which
    /// already carries the cut kind and wake the description
    /// parsed — the object itself is only a defaults carrier
    /// here (position/rotation/scale all pass explicitly).
    func displacerCut(
        for objectId: UUID,
        mesh: MacWaterPrimMesh,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> MacWaterPrimRender.MacWaterDisplacerCutGeometry? {
        guard let plan = plans[objectId],
              case let .displacer(cut, wake) = plan else { return nil }
        let settings = MacWaterPrimSettings(
            isDisplacer: true, displacerCut: cut, wakeStrength: wake)
        return MacWaterPrimRender.displacerCut(
            object: MacWaterPrimObject(), settings: settings, mesh: mesh,
            worldPosition: worldPosition, worldRotation: worldRotation,
            scale: scale)
    }

    /// The latest world-space displacer cuts for the region
    /// water (cycle 89, trunk `dedb0723`): the trunk's
    /// `EnvironmentRenderer.setRegionWaterDisplacers` — the
    /// world view's reconcile pushes the full list here on the
    /// object-sync cadence, and `regionDisplacerSlots` filters
    /// it against the live region water level, so a stored list
    /// is never applied stale. Empty until the first sync that
    /// finds a displacer. The macOS shell has no region-water
    /// material instance yet (no sky-sample surface, BF-87-3),
    /// so the slots are data until the world view lands
    /// (O87-1). Cleared with the plan cache on disconnect.
    @ObservationIgnored private(set) var regionDisplacers: [MacWaterPrimRender.MacWaterDisplacerCutGeometry] = []

    /// Push the latest displacer cuts for the region water
    /// (called from the world view's reconcile on the
    /// object-sync cadence, exactly like the trunk's
    /// `WorldRenderer.syncWaterPrims` calling
    /// `setRegionWaterDisplacers`).
    func setRegionWaterDisplacers(
        _ cuts: [MacWaterPrimRender.MacWaterDisplacerCutGeometry]
    ) {
        regionDisplacers = cuts
        planVersion += 1
    }

    /// The packed displacer slots for the region water at
    /// `waterLevel`: the REGION/BOTH cuts whose Z range
    /// straddles the level, largest first, capped at the
    /// water.mat slots. Trunk `EnvironmentRenderer.update` +
    /// `WaterPrimRender.cutsForLevel` (cycle 89, `dedb0723`).
    func regionDisplacerSlots(waterLevel: Float) -> MacWaterDisplacerSlots {
        MacWaterDisplacerSlots.pack(cuts: MacWaterPrimRender.cutsForLevel(
            regionDisplacers, waterLevel: waterLevel, want: .region,
            max: MacWaterPrimRender.maxDisplacers))
    }

    /// The session's current reflections cubemap (cycle 91,
    /// trunk `0985e441`, design §6 W-3): the texture the world
    /// view's environment sync hands to BOTH water binds — the
    /// region water's and every prim-water instance's — so both
    /// water kinds always see the same cubemap. Nil while the
    /// cubemap is torn down (dynamic-sky IBL flag off) or never
    /// built (format unsupported); the reflections texture
    /// after a rebuild. The handle is opaque here (the Filament
    /// Metal world view owns the texture object); the renderer
    /// identity-gates on it, so re-driving the same handle is a
    /// no-op. Per-session, not per-window: one cubemap per
    /// session, shared by every world-view window of that
    /// session — the same single-set shape as the region
    /// displacer list above. Cleared with the plan cache on
    /// disconnect.
    @ObservationIgnored private(set) var currentEnvironmentMap: AnyObject? = nil

    /// Push the session's current reflections cubemap — called
    /// from the world view's environment sync on the ~1/s
    /// environment cadence, on BOTH branches, exactly like the
    /// trunk's `WorldRenderer.syncEnvironment` (cycle 91,
    /// `0985e441`): nil on the teardown branch (the cubemap is
    /// gone with the teardown, so both water kinds fall back to
    /// the analytic `atmosphereColor`), the rebuilt reflections
    /// texture on the rebuild branch, beside the region water's
    /// bind. The world view drives each window's
    /// `MacWaterPrimRenderer.bindEnvironmentMap` from this state
    /// on the same cadence; the identity gate makes the
    /// re-drive a no-op when nothing moved.
    func setEnvironmentMap(_ texture: AnyObject?) {
        currentEnvironmentMap = texture
        planVersion += 1
    }

    /// Drive BOTH water binds from the session's reflections
    /// cubemap on the ~1/s environment cadence (cycle 93, trunk
    /// `84017d51`, `WorldRenderer.syncEnvironment` :1870–1903,
    /// design §6 W-3) — this CLOSES D91-3: the pinned call-site
    /// contract is now a real method, not a doc note. The world
    /// view calls it on BOTH branches, exactly like the trunk:
    /// with `dynamicSkyIbl` false the cubemap is gone with the
    /// teardown, so the session state is cleared and BOTH water
    /// kinds fall back to the analytic `atmosphereColor` (the
    /// region water and every prim-water instance, in the same
    /// sync); with it true the rebuilt reflections texture
    /// feeds both binds in the same sync, region first, then
    /// prim (the trunk's order). The caller runs the
    /// `MacReflectionsManager.update` rebuild BEFORE this call
    /// and `destroyRetired` AFTER it, in the same sync — the
    /// retired texture stays alive until both binds have
    /// switched. The identity gates make the re-drive a no-op
    /// when nothing moved; `setEnvironmentMap` bumps
    /// `planVersion` once, and this method adds no second bump.
    func syncEnvironmentMaps(
        reflectionsTexture: AnyObject?,
        dynamicSkyIbl: Bool,
        regionWater: MacEnvironmentRenderer,
        primRenderer: MacWaterPrimRenderer
    ) {
        if dynamicSkyIbl {
            setEnvironmentMap(reflectionsTexture)
            regionWater.bindEnvironmentMap(reflectionsTexture)
            primRenderer.bindEnvironmentMap(reflectionsTexture)
        } else {
            setEnvironmentMap(nil)
            regionWater.bindEnvironmentMap(nil)
            primRenderer.bindEnvironmentMap(nil)
        }
    }

    /// Drive BOTH water refraction binds from the world
    /// view's `MacRefractionPass` texture on the
    /// environment cadence (cycle 118, trunk `11b5e5d2`,
    /// `WorldRenderer.syncEnvironment` — the two
    /// `bindRefractionMap(refractionPass.texture)` lines
    /// beside the cubemap bind, design §6 R/D/P) — this
    /// CLOSES O117.1's call-site half: the pinned
    /// call-site contract is now a real method, not a doc
    /// note. The world view calls it every environment
    /// sync beside `syncEnvironmentMaps`, with its
    /// window's pass texture (nil until the first resize,
    /// so both water kinds keep the analytic refracted
    /// colour until then); region first, then prim (the
    /// trunk's order). The texture is bound independent
    /// of the IBL flag (the pass renders regardless), so
    /// it rides outside the if/else — unlike the cubemap
    /// driver above, there is no teardown branch here: a
    /// nil texture is the pre-first-resize state, not a
    /// teardown, and the binds restore the white
    /// placeholder + flag 0 on it. There is NO session
    /// state for the texture (no `currentRefractionMap`):
    /// the pass is one per world-view window (D117-4),
    /// so the texture is per-window, not per-session —
    /// the caller passes its window's texture each sync
    /// and the identity gates make the re-drive a no-op
    /// when nothing moved. This is the MONO bind: the
    /// stereoscopic preview re-binds per eye in the
    /// frame loop (`bindStereoEyeRefractionMap`, cycle
    /// 119 — the left/right pass textures, before each
    /// eye's main render), and the mono branch restores
    /// this bind when leaving stereo
    /// (`restoreMonoRefractionMap`) — so this sync only
    /// ever (re)asserts the mono texture (O118.3 closed
    /// in cycle 119, trunk `e5839404`). The region
    /// water's per-sync plan rides beside this call
    /// (`MacEnvironmentRenderer.
    /// syncRefractionPlan`, every environment sync);
    /// the prim water's plan rides its own per-sync
    /// uniforms (`MacWaterPrimUniforms.refractionPlan`).
    func syncRefractionMaps(
        refractionTexture: AnyObject?,
        regionWater: MacEnvironmentRenderer,
        primRenderer: MacWaterPrimRenderer
    ) {
        regionWater.bindRefractionMap(refractionTexture)
        primRenderer.bindRefractionMap(refractionTexture)
    }

    /// Bind one eye's refraction texture to BOTH water
    /// kinds for that eye's main render (cycle 119,
    /// trunk `e5839404`, `WorldRenderer.doFrame` stereo
    /// branch — the `refractionPassLeft.texture?.let {
    /// bindWaterRefractionMap(it) }` / right lines, the
    /// trunk's `bindWaterRefractionMap` being this same
    /// pair of binds). The world view calls it per eye
    /// in the stereo branch — after that eye's pass
    /// renders and before that eye's main render — with
    /// its window's `MacStereoRefractionPasses.
    /// eyeTexture(_:)`; region first, then prim (the
    /// trunk's order). A nil eye texture (pass not yet
    /// resized) leaves the current bind alone: the
    /// method returns WITHOUT calling the binds, so no
    /// unbind happens and refraction does not switch
    /// off for that eye. The binds land after `update()`
    /// and before each main render, so they win over
    /// the ~1/s mono bind this sync applies for that
    /// frame; the binds' identity gates make
    /// re-binding the texture already applied a no-op.
    /// There is NO session state for the eye texture:
    /// the passes are one owner per world-view window
    /// (D117-4), so the caller passes its window's eye
    /// texture each frame.
    func bindStereoEyeRefractionMap(
        eyeTexture: AnyObject?,
        regionWater: MacEnvironmentRenderer,
        primRenderer: MacWaterPrimRenderer
    ) {
        if let eyeTexture {
            syncRefractionMaps(refractionTexture: eyeTexture, regionWater: regionWater, primRenderer: primRenderer)
        }
    }

    /// Restore the mono refraction texture when leaving
    /// the stereo preview (cycle 119, trunk `e5839404`,
    /// `WorldRenderer.doFrame` mono branch — the `if
    /// (lastStereoApplied) {
    /// bindWaterRefractionMap(refractionPass.texture);
    /// lastStereoApplied = false }` lines): the water
    /// materials still hold the right-eye texture —
    /// restore the mono texture now instead of waiting
    /// up to a second for the next environment sync.
    /// `monoTexture` is the world view's mono
    /// `MacRefractionPass` texture (nil before the first
    /// resize — the binds' own nil policy restores the
    /// white placeholder + flag 0 on it, the trunk's
    /// mono-restore bind which may pass null). Called
    /// once, on the frame the preview leaves stereo —
    /// not every mono frame (the ~1/s sync re-asserts
    /// it after that).
    func restoreMonoRefractionMap(
        monoTexture: AnyObject?,
        regionWater: MacEnvironmentRenderer,
        primRenderer: MacWaterPrimRenderer
    ) {
        syncRefractionMaps(refractionTexture: monoTexture, regionWater: regionWater, primRenderer: primRenderer)
    }

    /// Resize the refraction passes for a world-view
    /// window size change (cycle 136, trunk `a3349b9a`
    /// — `WorldRenderer.surfaceChanged`): the macOS
    /// shape of the trunk's resize hunk, and the ONLY
    /// resize path the world view should call. Order
    /// matters — the trunk unbinds before resizing and
    /// rebinds after, and this method keeps that order:
    /// 1. unbind the water refraction map (nil) on both
    ///    water kinds, so no material instance retains a
    ///    reference to a texture the resize destroys
    ///    inside `recreateRefractionTarget`;
    /// 2. resize the mono pass, then the left eye pass
    ///    (`width / 2`) and the right eye pass
    ///    (`width - width / 2`) — the trunk's split, the
    ///    odd pixel to the right;
    /// 3. rebind the NEW mono texture immediately, so
    ///    the water does not wait up to ~1 s for the
    ///    next environment sync to see the new target.
    /// The per-eye binds still happen per eye in the
    /// frame loop (`bindStereoEyeRefractionMap`) — this
    /// method only restores the mono bind the resize
    /// broke. `mono.texture` is nil before the first
    /// resize, and the binds' own nil policy makes that
    /// rebind a no-op, so calling this before the first
    /// frame is safe.
    func resizeRefractionPasses(
        viewportWidth: Int,
        viewportHeight: Int,
        mono: MacRefractionPass,
        stereo: MacStereoRefractionPasses,
        regionWater: MacEnvironmentRenderer,
        primRenderer: MacWaterPrimRenderer
    ) {
        syncRefractionMaps(refractionTexture: nil, regionWater: regionWater, primRenderer: primRenderer)
        mono.resize(viewportWidth: viewportWidth, viewportHeight: viewportHeight)
        stereo.resize(viewportWidth: viewportWidth, viewportHeight: viewportHeight)
        syncRefractionMaps(refractionTexture: mono.texture, regionWater: regionWater, primRenderer: primRenderer)
    }

    /// Drop the cached plan for `objectId` (description
    /// re-fetched, prim left, or face-0 colour changed).
    func invalidate(objectId: UUID) {
        if plans.removeValue(forKey: objectId) != nil {
            planVersion += 1
        }
    }

    /// Drop killed objects' tracker entries + plans O(k)
    /// (cycle 443, Android PR66 killed-set prune; no scene scan).
    func removeAll(killed: Set<UUID>) {
        if killed.isEmpty { return }
        tracker.removeAll(objectIds: killed)
        let before = plans.count
        for id in killed { plans.removeValue(forKey: id) }
        if plans.count != before { planVersion += 1 }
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
    /// survives into the next session. The supply's sculpt-face
    /// cache is dropped with it (`meshSupply?.clear()`); the
    /// supply wiring itself survives (the session cycle owns
    /// it), and the mesh fetcher's own cache is the session's
    /// job (`MacMeshFetcher.clear()`).
    func clear() {
        plans.removeAll()
        regionDisplacers.removeAll()
        currentEnvironmentMap = nil
        meshSupply?.clear()
        tracker.clear()
        planVersion += 1
    }
}

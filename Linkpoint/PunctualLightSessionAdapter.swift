import Foundation
import simd

// MARK: - FIRST XCODE BUILD / OPEN BASE ITEM: the live object feed
//
// This adapter is written against the session's OBJECT UPDATES as
// plain-Swift values on purpose: the live feed does not exist yet
// in the macOS shell (no `ViewerSession` is constructed here —
// `ViewerSession.connect` is the session cycle's work, and the
// base Apple targets are UNVERIFIED). On the first Xcode build /
// the session cycle, confirm in this file only:
//   * the base `ViewerSession` object-update feed spelling —
//     how the shell learns an object's decoded `light` /
//     `lightImage` and its position per update;
//   * the base export of the E-3 decode itself: base `SimObject`
//     (`src/commonMain/kotlin/app/linkpoint/core/scene/Objects.kt:73-74`)
//     currently carries only `hasLight` (a render-cost flag).
//     The decode to port into base commonMain is the Android trunk
//     surface — `SimObject.light: LightParams?` +
//     `lightImage: LightImageParams?` (+ `isLight` / `isSpotlight`)
//     (`Objects.kt:85-104`) and the 0x20/0x40 ExtraParams branches
//     in `ObjectDecoder` (`ObjectDecoder.kt:215-228`). Until that
//     base landing exists, the shell has no live light objects to
//     feed this adapter; do NOT work around it by decoding the
//     wire in Swift here — `MacLightParams.parse` /
//     `MacLightImageParams.parse` exist to mirror the Android
//     surface and for the test vectors, not as a second decoder.
//
// macOS parameters: selection is mouse-driven (click in a world
// view), not touch; the adapter is per-SESSION, not per-window —
// one scene's nearby set is shared by every world-view window of
// that session, and the build floater's selection feeds
// `selectedLocalIds` from whichever window owns it.

/// One scene object as the punctual-light adapter sees it: the
/// identity, last decoded position, decoded light params, and the
/// two flags the viewer distance rule reads. Populated from the
/// session's object updates once the base export above lands; until
/// then it is constructed by the test vectors and by the session
/// cycle's feed shim.
struct MacSceneLightObject: Equatable, Identifiable {
    var id: Int64 { localId }
    var localId: Int64
    var position: SIMD3<Float>
    /// Render rotation (world transform) — the spot direction is
    /// rotation × (0, 0, −1). Identity until the base export
    /// lands (the feed shim has no world transform yet; the base
    /// `worldTransform` half of the E-3 port supplies it).
    var rotation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    /// Null when the simulator sent no PARAMS_LIGHT block — the
    /// object is not a light (Android `SimObject.light`,
    /// `Objects.kt:85-91`).
    var light: MacLightParams?
    /// Null when absent; a light is a spot iff this is present
    /// with a non-null texture (Android `SimObject.lightImage`,
    /// `Objects.kt:92-97`).
    var lightImage: MacLightImageParams?
    /// Drawable ACTIVE in the viewer: the light is moving.
    var isMoving: Bool = false
    /// The object's local id is in the build floater's selection.
    var isSelected: Bool = false

    /// True when the object carries PARAMS_LIGHT (design §6, E-3).
    var isLight: Bool { light != nil }
    /// True when the light has a projection texture (design §6, E-3).
    var isSpotlight: Bool { light != nil && lightImage?.isSpotlight == true }
}

/// The punctual-light half of the base session, behind a class the
/// world view drives once a session is connected. It owns the
/// nearby-light selection for the current frame's camera — the
/// renderer remainder (Filament point/spot light entities,
/// deferred per-light programs) reads `nearbyFadedLights` from here.
///
/// The raw resolver (`update`) answers "which lights are in range
/// right now"; the fader (`updateFaded`, one call per rendered
/// frame) answers "which lights does the frame actually show, and
/// how bright" — lights fade in and out over `macLightFadeTime`
/// (0.2 s) instead of popping, exactly as the viewer does
/// (`LightFade.swift`). The world view's frame callback drives
/// `updateFaded` once it lands (CVDisplayLink dt); until then the
/// caller drives it explicitly with the frame interval — no frame
/// loop is faked here.
///
/// Threading: the caller owns the thread (the session cycle
/// decides whether the world view updates this on the main actor
/// or a background queue). This adapter adds no thread of its own;
/// the fader keeps the frame state, per session — one set shared
/// by every world-view window of the session, assuming one driving
/// camera per frame (see `LightFade.swift`).
final class PunctualLightSessionAdapter {
    /// The local ids currently selected in the build floater
    /// (mouse selection, macOS parameters). Selected lights get
    /// viewer distance 0 — the highest priority — whatever their
    /// range (`pipeline.cpp:10296-10303`).
    var selectedLocalIds: Set<Int64> = []

    /// The viewer's `RenderShadowDetail` for this session
    /// (design §6, E-3 spot shadows — `SpotShadow.swift` — and
    /// E-7 sun shadows — `SunShadow.swift`): 0 None, 1
    /// Sun/Moon, 2 Sun/Moon + Projectors. Default 2 (viewer
    /// default); spot shadows run iff ≥ 2, sun shadows run iff
    /// ≥ 1 (the E-7 CSM state — `sunShadowSync` — landed in
    /// mirror cycle 39; level 1 is no longer a no-op, though
    /// nothing casts on screen until the world view lands).
    /// The Settings window's Shadows pane owns the persisted
    /// value; the session cycle pushes it here when a session
    /// exists (the LOD `lodFactor` pattern). Written from the
    /// UI thread, read on the render thread in
    /// `filamentLightSpecsAndShadowWinners` and `sunShadowSync`
    /// — the same cross-thread shape as Android
    /// `WorldRenderer.shadowDetail`.
    var shadowDetail: Int = macShadowDetailDefault

    /// The applied sun-shadow state for this session (design
    /// §6, E-7 — `SunShadow.swift`): the last CSM options and
    /// caster gate applied to the engine, or nothing before the
    /// first sync. One per session, shared by every world-view
    /// window of that session (the same single-set shape as the
    /// faded set). The world view's apply step owns the
    /// Filament calls; this adapter owns only the decision.
    private(set) var sunShadow = MacSunShadowSync()

    /// The last resolved nearby set, closest first. Empty until
    /// the first `update` with a camera position.
    private(set) var nearbyLights: [MacNearbyLight] = []

    /// The fade hysteresis for the nearby set (design §6, E-3) —
    /// one fader per session, shared by every world-view window
    /// of the session (see `LightFade.swift` for the model and the
    /// single-driving-camera assumption).
    private let lightFader = MacNearbyLightFader()

    /// The last faded nearby set, closest first — what the
    /// renderer reads per frame. Empty until the first
    /// `updateFaded` with a camera position. A light that is new
    /// this frame is in the fader's state at visibility 0 and is
    /// NOT in this list (nothing is uploaded for it yet).
    private(set) var nearbyFadedLights: [MacFadedNearbyLight] = []

    /// Resolve the nearby set from the current object snapshot and
    /// the camera position. Objects without light params are
    /// skipped; the selection set overrides each object's own
    /// `isSelected` flag (the shell's selection is authoritative).
    ///
    /// - Parameter farClip: `RenderFarClip` — the deferred
    ///   max-distance, and the non-deferred cap's other side
    ///   (`min(farClip, 80)`).
    /// - Parameter deferred: true while the renderer runs the
    ///   deferred path (uncapped); false caps the set at the 6
    ///   closest (`MAX_LOCAL_LIGHTS`, non-deferred only).
    @discardableResult
    func update(
        objects: [MacSceneLightObject],
        cameraPosition: SIMD3<Float>,
        farClip: Float,
        deferred: Bool
    ) -> [MacNearbyLight] {
        let candidates = objects.compactMap { object -> MacLightCandidate? in
            guard let params = object.light else { return nil }
            return MacLightCandidate(
                localId: object.localId,
                position: object.position,
                params: params,
                rotation: object.rotation,
                isMoving: object.isMoving,
                isSelected: selectedLocalIds.contains(object.localId) || object.isSelected)
        }
        nearbyLights = macSelectNearbyLights(
            candidates: candidates,
            cameraPosition: cameraPosition,
            farClip: farClip,
            deferred: deferred)
        return nearbyLights
    }

    /// One frame of fade hysteresis over the same snapshot
    /// `update` reads: the viewer's UPDATE / FIND / INSERT phases
    /// plus the `setupHWLights` fade tick (`LightFade.swift`).
    /// Call once per rendered frame — the world view's frame
    /// callback (CVDisplayLink dt) once it lands; until then the
    /// caller drives it explicitly with the frame interval.
    /// Returns the lights the frame actually shows, closest
    /// first, each with its visibility; the raw in-range set is
    /// still available from `update` / `nearbyLights`.
    ///
    /// - Parameter frameInterval: seconds since the last frame
    ///   (`gFrameIntervalSeconds` analogue). No default — a
    ///   guessed clock would silently mistime every fade.
    /// - Parameter localLightCount: `RenderLocalLightCount`;
    ///   below 1 the fader CLEARS (the deliberate deviation from
    ///   the viewer's stale set, recorded in `LightFade.swift`).
    @discardableResult
    func updateFaded(
        objects: [MacSceneLightObject],
        cameraPosition: SIMD3<Float>,
        farClip: Float,
        deferred: Bool,
        frameInterval: Float,
        localLightCount: Int = macLocalLightCountDefault
    ) -> [MacFadedNearbyLight] {
        let candidates = objects.compactMap { object -> MacLightCandidate? in
            guard let params = object.light else { return nil }
            return MacLightCandidate(
                localId: object.localId,
                position: object.position,
                params: params,
                rotation: object.rotation,
                isMoving: object.isMoving,
                isSelected: selectedLocalIds.contains(object.localId) || object.isSelected)
        }
        let images: [Int64: MacLightImageParams] = Dictionary(
            uniqueKeysWithValues: objects.compactMap { object in
                object.lightImage.map { (object.localId, $0) }
            })
        nearbyFadedLights = lightFader.update(
            candidates: candidates,
            images: images,
            cameraPosition: cameraPosition,
            farClip: farClip,
            deferred: deferred,
            frameInterval: frameInterval,
            localLightCount: localLightCount)
        return nearbyFadedLights
    }

    /// The Filament light specs for this frame: runs one
    /// `updateFaded` frame over the same snapshot, then resolves
    /// the faded set to entity specs
    /// (`FilamentLights.swift`). The world view drives this once
    /// per rendered frame and hands the specs to its
    /// `MacFilamentLightSync` — the sync, not this adapter, owns
    /// the engine entities. Empty until a frame has run (a light
    /// on its first frame is invisible and is not in the specs).
    ///
    /// - Parameter frameInterval: seconds since the last frame
    ///   (CVDisplayLink dt once the world view lands). No
    ///   default — a guessed clock would silently mistime every
    ///   fade.
    @discardableResult
    func filamentLightSpecs(
        objects: [MacSceneLightObject],
        cameraPosition: SIMD3<Float>,
        farClip: Float,
        deferred: Bool,
        frameInterval: Float,
        localLightCount: Int = macLocalLightCountDefault
    ) -> [MacFilamentLightSpec] {
        _ = updateFaded(
            objects: objects,
            cameraPosition: cameraPosition,
            farClip: farClip,
            deferred: deferred,
            frameInterval: frameInterval,
            localLightCount: localLightCount)
        return macResolveFilamentLights(faded: nearbyFadedLights)
    }

    /// The Filament light specs for this frame AND the ≤ 2 spot
    /// shadow winners among them (design §6, E-3 spot shadows
    /// — `SpotShadow.swift`): runs ONE `updateFaded` frame over
    /// the snapshot, resolves the faded set to entity specs,
    /// then selects the winners by projected screen pixel area
    /// (the doubly-offset priority, gated on this session's
    /// `shadowDetail` ≥ 2). The world view drives this once per
    /// rendered frame and hands the pair to its
    /// `MacFilamentLightSync.sync(specs:shadowWinners:backend:)`
    /// — the sync, not this adapter, owns the engine entities
    /// and the shadow-slot rebuild.
    ///
    /// Call this method — not `filamentLightSpecs` +
    /// `spotShadowWinners` separately — once per frame: each
    /// call runs one fader tick, and two calls in one frame
    /// would advance every fade by 2× the frame interval.
    ///
    /// - Parameter cameraAt: the camera forward axis (unit
    ///   length) — the world view's lookAt direction, (lookAt
    ///   target − camera position) normalised. The Android
    ///   derivation is `(targetX, targetY, targetZ+1) − camPos`
    ///   (`WorldRenderer.kt:383`), where the target is the
    ///   orbit target (own avatar position or region point)
    ///   and +1 m in Z is the lookAt height (`:237,245,250-252`).
    /// - Parameter frameInterval: seconds since the last frame
    ///   (CVDisplayLink dt once the world view lands). No
    ///   default — a guessed clock would silently mistime every
    ///   fade.
    @discardableResult
    func filamentLightSpecsAndShadowWinners(
        objects: [MacSceneLightObject],
        cameraPosition: SIMD3<Float>,
        cameraAt: SIMD3<Float>,
        farClip: Float,
        deferred: Bool,
        frameInterval: Float,
        localLightCount: Int = macLocalLightCountDefault
    ) -> (specs: [MacFilamentLightSpec], shadowWinners: Set<Int64>) {
        let specs = filamentLightSpecs(
            objects: objects,
            cameraPosition: cameraPosition,
            farClip: farClip,
            deferred: deferred,
            frameInterval: frameInterval,
            localLightCount: localLightCount)
        let winners = macSelectSpotShadowLights(
            specs: specs,
            camera: cameraPosition,
            cameraAt: cameraAt,
            shadowDetail: shadowDetail)
        return (specs, winners)
    }

    /// The ≤ 2 spot shadow winners for this frame
    /// (`SpotShadow.swift`). Runs ONE `updateFaded` frame over
    /// the snapshot (see `filamentLightSpecsAndShadowWinners`
    /// for the once-per-frame rule — do not call this alongside
    /// `filamentLightSpecs` in the same frame). Kept as a
    /// separate entry for inspection and the doc's test vectors;
    /// the world view's per-frame call is the combined method.
    @discardableResult
    func spotShadowWinners(
        objects: [MacSceneLightObject],
        cameraPosition: SIMD3<Float>,
        cameraAt: SIMD3<Float>,
        farClip: Float,
        deferred: Bool,
        frameInterval: Float,
        localLightCount: Int = macLocalLightCountDefault
    ) -> Set<Int64> {
        filamentLightSpecsAndShadowWinners(
            objects: objects,
            cameraPosition: cameraPosition,
            cameraAt: cameraAt,
            farClip: farClip,
            deferred: deferred,
            frameInterval: frameInterval,
            localLightCount: localLightCount).shadowWinners
    }

    /// The sun-shadow sync decision for this environment sync
    /// (design §6, E-7 — `SunShadow.swift`): the viewer split
    /// fractions for the current camera basis and light
    /// direction, plus the map size for the current viewport,
    /// hysteresis-gated against the applied state. The world
    /// view drives this on the environment cadence (~1/s),
    /// like the trunk (`WorldRenderer.kt:864` calls
    /// `syncSunShadows` from the environment sync, not per
    /// frame), and applies the returned decision through the
    /// backend — `setShadowOptions` on the sun light instance
    /// (`getInstance` with a 0-guard, never the entity int;
    /// `cascadeSplitPositions` via its setter, never a field
    /// assignment) and `setShadowCaster` for the gate — then
    /// records it with `sunShadow.record(_:)` (the apply step
    /// owns that call: the applied state advances only when
    /// the apply actually ran). The moon needs nothing extra:
    /// the sun entity direction already follows the scene
    /// light direction (E-1), so the same CSM serves the moon
    /// at night.
    ///
    /// - Parameters:
    ///   - viewportWidth / viewportHeight: the focused world
    ///     view's viewport in pixels (one driving camera per
    ///     frame — the multi-window selection is a follow-up).
    ///   - lightDirection: the direction TOWARDS the light
    ///     (`MacEnvironmentLight.lightDirection` convention —
    ///     sun / moon / black per E-1); negated inside, exactly
    ///     as the trunk negates `Lighting.lightDir`.
    ///   - cameraUp / cameraLeft: the focused world view's
    ///     camera basis (unit length).
    ///   - cameraFar: the world view's camera far plane (trunk
    ///     1100). No default — a guessed camera would silently
    ///     misplace every cascade.
    @discardableResult
    func sunShadowSync(
        viewportWidth: Int,
        viewportHeight: Int,
        lightDirection: SIMD3<Float>,
        cameraUp: SIMD3<Float>,
        cameraLeft: SIMD3<Float>,
        cameraFar: Float
    ) -> MacSunShadowApply {
        sunShadow.sync(
            viewportWidth: viewportWidth, viewportHeight: viewportHeight,
            lightDirection: lightDirection, cameraUp: cameraUp, cameraLeft: cameraLeft,
            cameraFar: cameraFar, shadowDetail: shadowDetail)
    }

    /// Forget the applied sun-shadow state (region change /
    /// logout) — the next sync re-applies everything. The
    /// session cycle calls this alongside `resetLightFades()`;
    /// a sun shadow never survives into a region it does not
    /// belong to.
    func resetSunShadow() {
        sunShadow.reset()
    }

    /// The Filament light specs for this frame, the ≤ 2 spot
    /// shadow winners among them, AND the bound projector for
    /// the material-side `postLighting` term (design §6, E-3
    /// material pass — `ProjectorMaterial.swift`): runs ONE
    /// `updateFaded` frame over the snapshot, resolves the
    /// faded set to entity specs, builds the projector
    /// candidates, prefetches the projection textures
    /// (residency only), selects the bound projector, and THEN
    /// selects the shadow winners from the specs MINUS the
    /// bound projector — the bound projector is excluded from
    /// the spot shadow slots because no shadow map exists for
    /// a suppressed entity (the Android
    /// `WorldRenderer.syncLights` order: prefetch → select →
    /// winners-from-filtered-specs → entity loop skipping the
    /// bound id → `reproject`). The world view drives this
    /// once per rendered frame and hands the tuple to its
    /// `MacFilamentLightSync.sync(specs:shadowWinners:
    /// suppressedLocalId:backend:)` (with
    /// `suppressedLocalId: projector?.localId`) and its
    /// `MacLitProjectorMaterials.reproject(projector:texture:)`
    /// (with `texture: projector?.texture`) — the suppression
    /// and the bind are the two halves of the same frame, and
    /// calling this method is what keeps them in step.
    ///
    /// Call this method — not `filamentLightSpecsAndShadowWinners`
    /// + `spotProjectorCandidates` separately — once per frame:
    /// each call runs one fader tick, and two calls in one frame
    /// would advance every fade by 2× the frame interval.
    /// `projectorTexture` is the bound projector's texture id
    /// (nil when no textured spot is resident — the material
    /// unbinds that frame).
    ///
    /// - Parameter scales: the prim scale per local id, from
    ///   the feed shim (the base E-3 export has no
    ///   `worldTransform` half yet — see
    ///   `spotProjectorCandidates`).
    /// - Parameter textureSource: the world view's fetched
    ///   projection-texture widths (residency only).
    @discardableResult
    func filamentLightSpecsShadowWinnersAndProjector(
        objects: [MacSceneLightObject],
        cameraPosition: SIMD3<Float>,
        cameraAt: SIMD3<Float>,
        farClip: Float,
        deferred: Bool,
        frameInterval: Float,
        scales: [Int64: SIMD3<Float>],
        textureSource: MacProjectionTextureSource,
        localLightCount: Int = macLocalLightCountDefault
    ) -> (specs: [MacFilamentLightSpec], shadowWinners: Set<Int64>, projector: MacSpotProjector?, projectorTexture: UUID?) {
        let specs = filamentLightSpecs(
            objects: objects,
            cameraPosition: cameraPosition,
            farClip: farClip,
            deferred: deferred,
            frameInterval: frameInterval,
            localLightCount: localLightCount)
        let candidates = spotProjectorCandidates(specs: specs, scales: scales)
        let resident = macPrefetchProjectorTextures(specs: specs, source: textureSource)
        let projector = macSelectBoundProjector(candidates: candidates) { resident[$0] }
        let winners = macSelectSpotShadowLights(
            specs: specs.filter { $0.localId != projector?.localId },
            camera: cameraPosition,
            cameraAt: cameraAt,
            shadowDetail: shadowDetail)
        return (specs, winners, projector, projector?.texture)
    }

    /// Build the per-frame water-fog params (design §6,
    /// underwater bullet; E-4, mirror cycle 32) — the
    /// `EnvironmentRenderer.update` half
    /// (`WaterFog.kt` + `Materials.refog`): the per-sync fog
    /// uniforms for the alpha-path materials, with the density
    /// modified for the underwater state and the LIVE eye
    /// position. The world view calls this once per rendered
    /// frame — alongside
    /// `filamentLightSpecsShadowWinnersAndProjector`, from the
    /// same per-frame call, so the fog's eye terms (e0, the
    /// ray–plane entry) track the keyboard-driven camera rather
    /// than the ~1/s environment cadence — and pushes the
    /// result through `MacWaterFogMaterials.refog`. The inputs
    /// arrive from the environment sync once it lands (the
    /// region water settings + the scene light direction);
    /// until then the caller supplies them as plain values, as
    /// with the light objects above. `eye` is the focused
    /// world view's camera (one driving camera per frame —
    /// the multi-window selection is a follow-up).
    /// - Parameters:
    ///   - fogColor: the parsed sRGB water fog colour.
    ///   - fogDensity: the raw water fog density.
    ///   - fogMod: the underwater fog modifier.
    ///   - lightDirectionZ: the scene light direction's z.
    ///   - eye: the live camera position, world space (Z up).
    ///   - waterHeight: the region water height.
    func waterFogParams(
        fogColor: SIMD3<Float>,
        fogDensity: Float,
        fogMod: Float,
        lightDirectionZ: Float,
        eye: SIMD3<Float>,
        waterHeight: Float
    ) -> MacWaterFogParams {
        macWaterFogParams(
            fogColor: SIMD3<Double>(Double(fogColor.x), Double(fogColor.y), Double(fogColor.z)),
            fogDensity: Double(fogDensity),
            fogMod: Double(fogMod),
            lightDirZ: Double(lightDirectionZ),
            eyePos: SIMD3<Double>(Double(eye.x), Double(eye.y), Double(eye.z)),
            waterHeight: Double(waterHeight))
    }

    /// Forget one light's fade state — the feed shim calls this
    /// when an object is killed, or its update carried no
    /// PARAMS_LIGHT block (the shell analogue of the viewer's
    /// drawable losing LIGHT state). A light that merely leaves
    /// range is NOT forgotten here; it fades out through
    /// `updateFaded`, as in the viewer.
    func forgetLight(localId: Int64) {
        lightFader.forget(localId: localId)
    }

    /// Clear all fade state (logout / region change) — a light
    /// never survives into a region it does not belong to.
    func resetLightFades() {
        lightFader.reset()
    }

    /// The stored fade time for a light (seconds; >= 0 fading in,
    /// < 0 fading out, nil when the light is not in the faded
    /// set). Exposed for inspection and the doc's test vectors.
    func lightFade(for localId: Int64) -> Float? {
        lightFader.fade(for: localId)
    }

    /// The spotlights among the current nearby set — the lights
    /// the renderer binds with the spot program (`gDeferredSpotLightProgram`)
    /// instead of the point program. A light is a spot iff it
    /// carries a projection texture; `mCutoff` does NOT decide this
    /// (it has no renderer caller).
    ///
    /// - Parameter images: the session's current
    ///   `localId -> MacLightImageParams` map, from the same object
    ///   snapshot `update` read. Kept as a parameter (not stored)
    ///   so this adapter never holds a second copy of object state.
    func nearbySpotlights(images: [Int64: MacLightImageParams]) -> [MacNearbyLight] {
        nearbyLights.filter { images[$0.localId]?.isSpotlight == true }
    }

    /// The projector candidates for this frame's bound-projector
    /// selection (design §6, E-3 projector pass —
    /// `SpotProjector.swift`): one `MacProjectorCandidate` per
    /// textured spot in `specs`, in `specs` order (closest first —
    /// the selection order `macSelectBoundProjector` reads).
    /// The image + rotation come from this frame's faded set
    /// (`nearbyFadedLights` — call this AFTER
    /// `filamentLightSpecsAndShadowWinners` in the same frame, so
    /// no extra fader tick runs); the prim scale comes from
    /// `scales`, which the feed shim supplies per local id
    /// (the base E-3 export has no `worldTransform` half yet, so
    /// the adapter holds no scale of its own).
    ///
    /// A spec yields NO candidate when it has no faded entry, no
    /// projection image, or no scale entry — recorded, never
    /// defaulted: a guessed scale would silently distort the
    /// frustum. The world view then calls
    /// `macPrefetchProjectorTextures(specs:source:)` and
    /// `macSelectBoundProjector(candidates:textureWidth:)` with
    /// the returned map, once per sync.
    func spotProjectorCandidates(
        specs: [MacFilamentLightSpec],
        scales: [Int64: SIMD3<Float>]
    ) -> [MacProjectorCandidate] {
        let fadedById: [Int64: MacFadedNearbyLight] = Dictionary(
            uniqueKeysWithValues: nearbyFadedLights.map { ($0.localId, $0) })
        var out: [MacProjectorCandidate] = []
        out.reserveCapacity(specs.count)
        for spec in specs {
            guard let faded = fadedById[spec.localId] else { continue }
            guard let image = faded.image, image.isSpotlight else { continue }
            guard let scale = scales[spec.localId] else { continue }
            out.append(MacProjectorCandidate(
                spec: spec,
                image: image,
                rotation: faded.rotation,
                scale: scale))
        }
        return out
    }
}

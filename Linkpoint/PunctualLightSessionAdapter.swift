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
}

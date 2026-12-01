import Foundation
import simd

// MARK: - Filament point/spot light entities (design §6, E-3 renderer remainder)
//
// A framework-free Swift mirror of the Android trunk's
// `FilamentLights.kt` + `WorldRenderer.syncLights`
// (`core/src/main/kotlin/app/linkpoint/core/scene/FilamentLights.kt`,
// 159 lines; `app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt:325-434`,
// landed remote main `022cacfc`, sessions 238/239), translated into
// macOS parameters. The trunk is a FORWARD renderer (Filament
// forward+ clustered shading) and so is the macOS shell (Filament
// on Metal); the mapping below is the same on both, because it is
// the viewer's mapping, not an Android one.
//
// The shell side is the same shape as the cycle-5 piece:
// `PunctualLight.swift` decodes + selects, `LightFade.swift`
// fades, and this file maps the faded set to Filament entity
// specs and reconciles them against the engine. NO Filament
// engine exists in the shell yet (no world view, no `Engine`,
// no `LightManager`) — the reconcile drives a
// `MacFilamentLightBackend` protocol, and the world-view chunk
// supplies the real backend. Until then the specs are computed
// and verified, never executed.
//
// FADE-NOTE (pinned — the split the s238 spec-capture settled):
// `LIGHT_FADE_TIME = 0.2f` (`lllightconstants.h:32`). Fade scales
// colour ONLY in the FORWARD path (`setupHWLights`,
// `pipeline.cpp:5877-5895` — the rendered colour is multiplied
// by the frame visibility); in the DEFERRED path fade gates
// MEMBERSHIP only (the deferred passes use
// `getLightLinearColor()` with NO fade factor — a light is either
// in `mNearbyLights` or it is not). This chunk is the forward-path
// model, so the faded set's visibility rides in
// `MacFilamentLightSpec.visibility` — but per-frame
// entity-intensity scaling (re-issuing `intensityCandela ×
// visibility` every frame as the fade ticks) is the FUTURE fade
// chunk, NOT this one: this sync never re-issues on a
// visibility-only change (see `MacFilamentLightSpec.==`), and
// the backend's creation call applies the visibility it is
// handed exactly once. The fade chunk owns the per-frame tick.
//
// Traps NOT to copy (all corrected by the s238 spec-capture,
// browser-task:1d2f0ed8, pinned cf58687):
// - `mCutoff` is packed/stored but has NO renderer caller: the
//   forward path hard-codes SpotCutoff 90 + SpotExponent 2, and
//   the deferred spot path never reads it either. A spot is a
//   spot iff it carries a projection texture.
// - Intensity is baked into RGB in C++ (`getLightLinearColor` =
//   RGB × alpha); the ×3.25 lives in all three deferred PBR
//   shaders (`pointLightF` :109, `spotLightF` :176/:183,
//   `multiPointLightF` :118). `pbrCalcPointLightOrSpotLight`
//   (×3.0) is NOT called by any deferred shader — the cycle-5
//   doc's "×3.0 / ×3.25" line is corrected here.
// - `DEFERRED_LIGHT_FALLOFF = 0.5f` at `pipeline.cpp:240` (not
//   :228); size = radius × 1.5, falloff uniform = stored × 0.5.
// - 16-per-pass batching is a deferred-G-buffer artefact with no
//   forward analogue — batching IS selection + the 256 cap
//   (Filament clusters all scene lights; Engine max 2048).
// - Position = drawable agent position, NO offset; the spot
//   projector origin shift affects only the projection, not the
//   light centre.
//
// KNOWN PRECONDITION (record, don't fake): the base core decodes
// no 0x20/0x40 payloads (base `SimObject` carries only
// `hasLight`) and base `SimObject` has no `light` / `lightImage`,
// so the shell's light feed is EMPTY on the live grid until the
// base E-3 port lands (see `PunctualLightSessionAdapter.swift`).
// The adapter takes plain-Swift snapshots until then; this file
// must NOT grow a second wire decoder. There is no live light
// leg in this chunk — the specs are vector-verified only.
//
// macOS parameters (translation, never an iOS copy):
// - The sync is per-SESSION, not per-window: one
//   `MacFilamentLightSync` per session, shared by every
//   world-view window of that session (the same single-set shape
//   as `PunctualLightSessionAdapter`'s faded set). One driving
//   camera per frame (the active/focused world view); the
//   multi-window multi-camera fade is a follow-up, not silently
//   modelled.
// - The frame callback that drives the sync once the world view
//   lands is CVDisplayLink, not CADisplayLink; the caller drives
//   it explicitly until then (`PunctualLightSessionAdapter`
//   owns the per-frame `updateFaded` call — see
//   `filamentLightSpecs` there).
// - Threading: this type adds no thread and no actor — the caller
//   owns the thread, exactly as the adapter and the fader do.
// - Types are the macOS tree's: `SIMD3<Float>` positions,
//   `simd_quatf` render rotations, `Float` scalars.

/// Synced-entity cap = `RenderLocalLightCount` default (viewer) —
/// the trunk's batching (`FilamentLights.kt: MAX_SYNCED_LIGHTS`).
let macMaxSyncedLights = macLocalLightCountDefault

/// Filament's silent minimum spot-cone half-angle, 0.5°
/// (`LightManager.h`).
let macSpotConeMinRad: Float = 0.00873

/// Filament's maximum spot-cone half-angle, π/2
/// (`LightManager.h`).
let macSpotConeMaxRad: Float = Float.pi / 2

/// Candela calibration (see `macFilamentIntensityCandela`).
let macFilamentIntensityCalibration: Float = 0.64

// MARK: - Spec

/// One light as a Filament light entity (world space, linear
/// colour). Mirrors Android `FilamentLightSpec`
/// (`FilamentLights.kt:89-113`) field for field.
struct MacFilamentLightSpec: Equatable {
    var localId: Int64
    var isSpot: Bool
    var position: SIMD3<Float>
    /// Spot direction (unit, world space); nil for point lights.
    var direction: SIMD3<Float>?
    var colorR: Float
    var colorG: Float
    var colorB: Float
    /// Colour alpha = intensity (viewer: no separate intensity field);
    /// the projector's linear colour is colorRGB × colorA
    /// (`SpotProjector.swift`). Mirrors Android `FilamentLightSpec.colorA`.
    var colorA: Float
    /// Luminous intensity in candela (Filament `intensityCandela`).
    var intensityCandela: Float
    /// Falloff distance = the viewer's discard radius
    /// (radius × 1.5).
    var falloff: Float
    /// Viewer distance-attenuation falloff = stored
    /// `MacLightParams.falloff` × 0.5 (the deferred shader uniform);
    /// distinct from `falloff`, which is Filament's falloff distance.
    /// Mirrors Android `FilamentLightSpec.lightFalloff`.
    var lightFalloff: Float
    /// Light radius (the `LightParams` radius; the spot-shadow
    /// priority uses it — Android `FilamentLightSpec` gained
    /// the same field for the same reason, session 241).
    var radius: Float
    /// Spot cone half-angles in radians; equal (hard edge) for
    /// spots, 0 for points.
    var spotInner: Float
    var spotOuter: Float
    /// Projection texture id for the future projector pass; nil
    /// when none.
    var projectionTexture: UUID?
    /// The faded set's frame visibility (0...1; the faded set
    /// omits 0, so this is always > 0 here). Carried for the
    /// future fade chunk — see the file header. Deliberately
    /// EXCLUDED from `==`: this sync never re-issues on a
    /// visibility-only change.
    var visibility: Float

    static func == (lhs: MacFilamentLightSpec, rhs: MacFilamentLightSpec) -> Bool {
        lhs.localId == rhs.localId
            && lhs.isSpot == rhs.isSpot
            && lhs.position == rhs.position
            && lhs.direction == rhs.direction
            && lhs.colorR == rhs.colorR
            && lhs.colorG == rhs.colorG
            && lhs.colorB == rhs.colorB
            && lhs.colorA == rhs.colorA
            && lhs.intensityCandela == rhs.intensityCandela
            && lhs.falloff == rhs.falloff
            && lhs.lightFalloff == rhs.lightFalloff
            && lhs.radius == rhs.radius
            && lhs.spotInner == rhs.spotInner
            && lhs.spotOuter == rhs.spotOuter
            && lhs.projectionTexture == rhs.projectionTexture
        // visibility intentionally NOT compared (see above).
    }
}

// MARK: - Calibration

/// Luminous intensity in candela for a `MacLightParams`,
/// calibrated to the viewer at half the influence size
/// (`FilamentLights.kt:115-140`):
/// viewer = 3.25 × `legacyDistanceAttenuation(0.5, falloff×0.5)`
/// × colour × alpha; Filament = candela / d² × (1 − (d/falloff)⁴)²
/// with d = size/2, falloff = size, so the window is
/// (1 − 0.5⁴)² = 0.87890625 and d² = (0.75×radius)² =
/// 0.5625×radius²; 0.5625 / 0.87890625 = 0.64 exactly. The two
/// reference points (half-size and full radius) agree within
/// ~7%, so the constant is robust; the SHAPES differ (Filament
/// inverse-square + quartic window vs the viewer's legacy ramp),
/// so brightness diverges near the light (Filament hotter as
/// d→0) and at the edge — documented deviation, not a bug.
/// Colour is NOT included — Filament takes it separately.
func macFilamentIntensityCandela(params: MacLightParams) -> Float {
    let viewerAtHalf = 3.25
        * macLegacyDistanceAttenuation(distance: 0.5, falloff: params.falloff * macDeferredLightFalloff)
    return viewerAtHalf * macFilamentIntensityCalibration
        * params.radius * params.radius * params.intensity
}

/// Spot cone half-angles from a `MacLightImageParams`: outer =
/// `fov/2` (vertical half-angle; default `fov` π/2 → 45°), inner
/// = outer (hard edge — the viewer's cone test is binary). Both
/// clamped to Filament's documented range
/// `macSpotConeMinRad`...`macSpotConeMaxRad`. Nil image → the
/// ctor default `fov` π/2 (defensive; a real spot always carries
/// an image block).
func macSpotConeAngles(image: MacLightImageParams?) -> (inner: Float, outer: Float) {
    let fov = image?.fov ?? (Float.pi / 2)
    let outer = fov / 2
    let clamped = Swift.min(Swift.max(outer, macSpotConeMinRad), macSpotConeMaxRad)
    return (inner: clamped, outer: clamped)
}

/// Spot direction: the prim −Z after the render rotation
/// (`setupHWLights` `pipeline.cpp:5940-5944`, comment "this
/// matches deferred rendering's object light direction";
/// `setupSpotLight` :9136-9144).
func macSpotDirection(rotation: simd_quatf) -> SIMD3<Float> {
    simd_normalize(simd_act(rotation, SIMD3<Float>(0, 0, -1)))
}

// MARK: - Resolver

/// Map the (already closest-first) faded nearby lights to
/// Filament entity specs. Applies the `macMaxSyncedLights` cap
/// first — the viewer caps `mNearbyLights` at
/// `RenderLocalLightCount` before the per-light render skips —
/// then drops the lights the viewer skips at render time:
/// radius ≤ 0 (`renderDeferredLighting` :8731 skips `s ≤ 0.001`)
/// and effective linear colour × intensity < 0.001 (the
/// intensity gate, `calc_light_dist`, plus the colour~0 skip,
/// :8726).
///
/// The input is the FADED set (`MacFadedNearbyLight`), not the raw
/// resolver set — the renderer reads `nearbyFadedLights` from
/// the adapter, and a light on its first frame (visibility 0)
/// is already omitted there, exactly as the viewer uploads
/// nothing for it that frame.
func macResolveFilamentLights(faded: [MacFadedNearbyLight]) -> [MacFilamentLightSpec] {
    var out: [MacFilamentLightSpec] = []
    out.reserveCapacity(Swift.min(faded.count, macMaxSyncedLights))
    for light in faded.prefix(macMaxSyncedLights) {
        let p = light.params
        guard p.radius > 0 else { continue }
        let effective = Swift.max(p.colorR, p.colorG, p.colorB) * p.intensity
        guard effective >= macLightMinIntensity else { continue }
        let spot = light.isSpotlight
        let (inner, outer) = spot ? macSpotConeAngles(image: light.image) : (inner: Float(0), outer: Float(0))
        out.append(MacFilamentLightSpec(
            localId: light.localId,
            isSpot: spot,
            position: light.position,
            direction: spot ? macSpotDirection(rotation: light.rotation) : nil,
            colorR: p.colorR,
            colorG: p.colorG,
            colorB: p.colorB,
            colorA: p.intensity,
            intensityCandela: macFilamentIntensityCandela(params: p),
            falloff: macLightSize(radius: p.radius, deferred: true),
            lightFalloff: p.falloff * macDeferredLightFalloff,
            radius: p.radius,
            spotInner: inner,
            spotOuter: outer,
            projectionTexture: spot ? light.image?.texture : nil,
            visibility: light.visibility))
    }
    return out
}

// MARK: - Backend seam + sync

/// An opaque Filament light-entity handle. The real backend (the
/// world-view chunk, once an `Engine` exists) maps this to a
/// Filament `Entity`; until then it is just an `Int` the sync
/// tracks by local id. FIRST XCODE BUILD pin: confirm the
/// `Entity` spelling against the macosArm64/macosX64 framework
/// headers before substituting the real type.
typealias MacFilamentLightEntity = Int

/// The Filament side of the sync — the seam the world-view chunk
/// implements against a real `Engine` / `LightManager` once the
/// world view lands. Until then there is no implementation in
/// the shell; the sync is exercised against a test backend only.
///
/// A real backend MUST:
/// - build POINT for a point spec, SPOT for a spot spec
///   (`LightManager.Builder(Type)`), with
///   `.position` / `.color` / `.intensityCandela` /
///   `.falloff`, and `.direction` + `.spotLightCone` for spots;
/// - pass `castsShadow` through to `Builder.castShadows` —
///   true only for the ≤ 2 spot shadow winners
///   (`SpotShadow.swift`: the viewer's 2 spot maps, gated by
///   `RenderShadowDetail > 1`); every other entity casts no
///   shadow. A light that wins or loses a slot is destroyed
///   and recreated by the sync (there is no
///   `LightManager.setCastShadows`) — the backend never flips
///   it in place;
/// - apply `intensityCandela × visibility` at creation and on
///   update (the forward-path fade — the rendered colour is
///   multiplied by the frame visibility). The per-frame re-issue
///   when ONLY visibility moves is the future fade chunk: this
///   sync does not call `updateLight` for a visibility-only
///   change, so a fading light holds its creation intensity
///   until its spec moves or the fade chunk lands;
/// - add the entity to the scene on create and remove + destroy
///   it on `destroyLight` (scene remove, `LightManager.destroy`,
///   `Engine.destroyEntity`, `EntityManager.destroy` — the
///   Android `destroyLightEntity` order).
protocol MacFilamentLightBackend: AnyObject {
    /// Create a light entity for `spec` and add it to the scene.
    /// `castsShadow` is true only for the ≤ 2 spot shadow
    /// winners (`SpotShadow.swift`) — it is passed through to
    /// `Builder.castShadows` at creation. Returns the entity
    /// handle the sync tracks by local id.
    func createLight(spec: MacFilamentLightSpec, castsShadow: Bool) -> MacFilamentLightEntity
    /// Re-issue a changed spec onto an existing entity (position,
    /// colour, candela, falloff, direction, cone). Never called
    /// for a point↔spot flip — that destroys + recreates.
    /// Never called for a visibility-only change (see above).
    func updateLight(_ entity: MacFilamentLightEntity, spec: MacFilamentLightSpec)
    /// Remove the entity from the scene and destroy it.
    func destroyLight(_ entity: MacFilamentLightEntity)
}

/// Reconciles resolved Filament light specs against the engine —
/// the macOS mirror of Android `WorldRenderer.syncLights`
/// (`WorldRenderer.kt:349-407`), minus the Filament calls, which
/// live behind `MacFilamentLightBackend`.
///
/// Per sync (one call per rendered frame, once the world view
/// drives it): create entities for new specs; re-issue only what
/// moved (applied-spec tracking by local id — a spec that
/// compares equal is left alone); a point↔spot flip destroys +
/// recreates (there is no `LightManager.setType`); destroy
/// entities whose local id left the set (collect first, then
/// destroy — never mutate the map while iterating it); `lights`
/// is the live entity count (`WorldStats.lights` analogue).
///
/// SPOT SHADOWS (design §6, E-3 remainder — `SpotShadow.swift`):
/// the world view passes the frame's shadow winners
/// (`PunctualLightSessionAdapter.filamentLightSpecsAndShadowWinners`)
/// as `shadowWinners`. A shadow-slot flip — a light winning or
/// losing one of the 2 slots — destroys + recreates its entity,
/// exactly like a point↔spot flip: Filament 1.53.4 has no
/// `setCastShadows` (only `Builder.castShadows`,
/// `LightManager.h:465`), so the slot change snaps, with no
/// cross-fade. The applied shadow state is tracked in
/// `appliedShadow` beside the applied spec. The no-winners
/// overload keeps the cycle-19 behaviour (nothing casts
/// shadows) for callers that do not select yet.
///
/// Region change: call `reset(backend:)` (destroys every entity
/// and clears the applied specs) alongside
/// `PunctualLightSessionAdapter.resetLightFades()` — a light
/// never survives into a region it does not belong to. Logout /
/// teardown: `teardown(backend:)` destroys every entity.
final class MacFilamentLightSync {
    /// Live entities by local id.
    private var entities: [Int64: MacFilamentLightEntity] = [:]
    /// Last spec applied per local id (visibility excluded from
    /// equality — see `MacFilamentLightSpec.==`).
    private var appliedSpecs: [Int64: MacFilamentLightSpec] = [:]
    /// Last shadow-slot state applied per local id — true when
    /// the entity was created with `castShadows(true)`.
    /// Tracked beside the applied spec so a slot flip rebuilds
    /// the entity (see the class header).
    private var appliedShadow: [Int64: Bool] = [:]

    /// Live light-entity count (`WorldStats.lights` analogue).
    var lights: Int { entities.count }

    /// Reconcile `specs` against the engine through `backend`,
    /// with no shadow winners — nothing casts shadows (the
    /// cycle-19 behaviour, kept for callers that do not select
    /// yet).
    func sync(specs: [MacFilamentLightSpec], backend: MacFilamentLightBackend) {
        sync(specs: specs, shadowWinners: [], backend: backend)
    }

    /// Reconcile `specs` against the engine through `backend`.
    /// `shadowWinners` is the frame's ≤ 2 spot shadow winners
    /// (`SpotShadow.swift`); only those entities are created
    /// with `castShadows(true)`. `suppressedLocalId` is the
    /// bound projector's local id (design §6, E-3 material
    /// pass — `ProjectorMaterial.swift`): its light IS the
    /// material-side `postLighting` term, not a Filament
    /// entity — keeping the entity would double-count it, and
    /// dropping the term would leave the spot dark. A
    /// suppressed spec is skipped here AND left out of `keep`,
    /// so the stale sweep below destroys any entity it had
    /// (the Android `WorldRenderer.syncLights` `continue`).
    /// Nil suppresses nothing (the pre-material-pass shape).
    func sync(specs: [MacFilamentLightSpec], shadowWinners: Set<Int64>, suppressedLocalId: Int64? = nil, backend: MacFilamentLightBackend) {
        var keep = Set<Int64>()
        keep.reserveCapacity(specs.count)
        for spec in specs {
            if spec.localId == suppressedLocalId { continue }
            keep.insert(spec.localId)
            let castsShadow = shadowWinners.contains(spec.localId)
            if let existing = entities[spec.localId] {
                if appliedSpecs[spec.localId] != spec || appliedShadow[spec.localId] != castsShadow {
                    if appliedSpecs[spec.localId]?.isSpot != spec.isSpot || appliedShadow[spec.localId] != castsShadow {
                        // No LightManager.setType / setCastShadows: a
                        // point↔spot flip or a shadow-slot flip
                        // rebuilds the entity.
                        backend.destroyLight(existing)
                        entities[spec.localId] = backend.createLight(spec: spec, castsShadow: castsShadow)
                    } else {
                        backend.updateLight(existing, spec: spec)
                    }
                    appliedSpecs[spec.localId] = spec
                    appliedShadow[spec.localId] = castsShadow
                }
                // Visibility-only change: no re-issue (the future
                // fade chunk owns the per-frame intensity tick).
            } else {
                entities[spec.localId] = backend.createLight(spec: spec, castsShadow: castsShadow)
                appliedSpecs[spec.localId] = spec
                appliedShadow[spec.localId] = castsShadow
            }
        }
        // Collect first: destroyLight removes from `entities`,
        // which must not happen while iterating its entries.
        let stale = entities.keys.filter { !keep.contains($0) }
        for localId in stale {
            if let entity = entities.removeValue(forKey: localId) {
                appliedSpecs.removeValue(forKey: localId)
                appliedShadow.removeValue(forKey: localId)
                backend.destroyLight(entity)
            }
        }
    }

    /// The shadow-slot state last applied for a light (true
    /// when its entity casts shadows, nil when it has no
    /// entity). Exposed for inspection and the doc's test
    /// vectors.
    func castsShadow(for localId: Int64) -> Bool? {
        appliedShadow[localId]
    }

    /// Destroy every entity and clear the applied specs (logout /
    /// teardown).
    func teardown(backend: MacFilamentLightBackend) {
        for (localId, entity) in entities {
            appliedSpecs.removeValue(forKey: localId)
            appliedShadow.removeValue(forKey: localId)
            backend.destroyLight(entity)
        }
        entities.removeAll()
    }

    /// Destroy every entity and clear the applied specs (region
    /// change — same observable outcome as `teardown`, named for
    /// the call site).
    func reset(backend: MacFilamentLightBackend) {
        teardown(backend: backend)
    }
}

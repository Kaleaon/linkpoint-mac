import Foundation

// MARK: - Aurora sky-dome + god-ray pass (mirror cycle 181, Android c6c98df0)
//
// The macOS shell side of the trunk's aurora rendering —
// `EnvironmentRenderer.updateAurora` + `buildAuroraSky` +
// `buildGodRays` (`app/.../world/EnvironmentRenderer.kt`,
// landed in commit `c6c98df0`, +127 lines) and the two new
// Filament materials (`app/src/main/assets/materials/
// aurora_sky.mat`, 53 lines; `god_rays.mat`, 54 lines),
// registered in `Materials.kt` as `auroraSky` / `godRays`
// (compiled on device via filamat, nullable — the pass is a
// no-op when either material fails to compile).
//
// The split follows the `MacEnvironmentRenderer` precedent:
// the pure half lives here — the visibility state machine and
// the uniform values — behind a `MacAuroraPassBackend`
// protocol the Filament Metal world view implements when it
// lands. The backend owns the material instances, the dome /
// quad entities, and the GPU handles; the renderer computes
// values and tells the backend what changed. There is NO
// Filament world view in the shell yet (O85-1), so nothing
// here touches the framework, and mac-seed holds no `.mat` /
// `.filamat` — the material contract exists as the backend
// protocol + the parity spec (`docs/AURORA-GOD-RAYS-MACOS.md`,
// which quotes both `.mat` sources verbatim) until the world
// view brings the materials (O87-1), never faked as a live
// material.
//
// macOS parameters: the pass is backend-agnostic by design —
// the trunk's Filament path and the GLES path share the one
// solver (`AuroraAtmosphere.evaluate`), and the macOS Metal
// path is a third consumer of the same frame. The dome and the
// quad are Filament entities either way (Metal via Filament,
// not a native Metal shader); the layer mask that keeps the
// god-ray quad out of the refraction pass is the same
// `WATER_LAYER_SELECT` / `WATER_LAYER_VALUES` pair the region
// water uses (`MacWaterRenderLayers`).
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Backend

/// The Filament Metal side of the aurora sky-dome and the
/// god-ray quad, owned by the future world view. The pass calls
/// this only when something changed: the visibility methods fire
/// on a flip (add / remove entity), the uniform methods fire
/// every frame while the entity is in the scene — exactly the
/// trunk's `updateAurora` call pattern, so a backend that
/// implements this protocol satisfies the trunk's contract by
/// construction.
///
/// The trunk writes `mi.setParameter(...)` directly on its
/// `MaterialInstance`s; here the backend owns the instances, so
/// the pass forwards the resolved values through these methods.
/// Uniform names are the `.mat` parameter names, verbatim.
protocol MacAuroraPassBackend: AnyObject {
    /// Create the aurora sky-dome entity (the trunk's
    /// `buildAuroraSky`): an inward-wound unit icosphere at
    /// subdivision 2 (20 × 4² = 320 faces) as the dome geometry,
    /// `aurora_sky` material instance, bounding box ±1e6,
    /// culling off, render priority 1, no shadows. Called once
    /// at world-view creation, when the `auroraSky` material
    /// compiled; never called when it did not (the pass is
    /// then a no-op — the trunk's `auroraSkyMi != null` gate).
    func createAuroraSkyPass()
    /// Create the god-ray quad entity (the trunk's
    /// `buildGodRays`): a 4-vertex fullscreen quad (positions
    /// (-1,-1,0) … (1,1,0), UVs (0,0) … (1,1)), `god_rays`
    /// material instance, bounding box ±1e6, culling off,
    /// render priority 7, no shadows, layer mask
    /// `WATER_LAYER_SELECT` / `WATER_LAYER_VALUES` so the
    /// screen-space quad stays out of the refraction pass.
    /// Called once at world-view creation, when the `godRays`
    /// material compiled; never called when it did not.
    func createGodRaysPass()
    /// Add the aurora dome to the scene (`true`) or remove it
    /// (`false`). Called only on a visibility flip — never per
    /// frame while the state is unchanged.
    func setAuroraSkyVisible(_ visible: Bool)
    /// Add the god-ray quad to the scene (`true`) or remove it
    /// (`false`). Called only on a visibility flip.
    func setGodRaysVisible(_ visible: Bool)
    /// Push one frame's aurora uniforms onto the dome's
    /// material instance: `uAuroraStrength`,
    /// `uAuroraPhase`, `uTime`, `uAuroraPrimary`,
    /// `uAuroraSecondary` (the `.mat` parameter names).
    /// Called every frame while the dome is in the scene.
    func setAuroraSkyUniforms(
        strength: Float, phase: Float, time: Float,
        primary: [Float], secondary: [Float])
    /// Push one frame's god-ray uniforms onto the quad's
    /// material instance: `uSunScreenPos`, `uRayColor`,
    /// `uRayStrength`, `uTime`, `uAspect` (the `.mat`
    /// parameter names). Called every frame while the quad is
    /// in the scene.
    func setGodRaysUniforms(
        sunScreenPos: (Float, Float), color: [Float],
        strength: Float, time: Float, aspect: Float)
    /// Tear the aurora entities down (the trunk's `destroy()`
    /// aurora half): remove from the scene if present, destroy
    /// the entities and their vertex/index buffers, destroy
    /// the material instances. Called once at world-view teardown.
    func destroyAuroraPasses()
}

// MARK: - Pass (trunk `EnvironmentRenderer.updateAurora`)

/// The aurora sky-dome + god-ray pass state machine — a Swift
/// mirror of the trunk's `EnvironmentRenderer.updateAurora`
/// (`EnvironmentRenderer.kt`, landed in c6c98df0) with the
/// trunk's `buildAuroraSky` / `buildGodRays` creation gates.
///
/// The pass holds the two in-scene flags (`isAuroraSkyActive` /
/// `isGodRaysActive`, the trunk's `auroraSkyInScene` /
/// `godRaysInScene`) and flips them only on a real add/remove.
/// A frame is applied only when the sky layer is visible AND
/// the frame's strength clears the 0.005 threshold — the trunk's
/// exact gate, so a disabled aurora or a hidden sky costs no
/// draw and no uniform writes. The pass never creates GPU
/// objects itself: `noteMaterialsAvailable` tells it which of
/// the two materials compiled (the trunk's nullable
/// `auroraSkyMi` / `godRaysMi`), and creation is the backend's
/// job, called once.
final class MacAuroraPass {
    private let backend: MacAuroraPassBackend

    /// Whether the `aurora_sky` material compiled, so the dome
    /// exists (the trunk's `auroraSkyMi != null`). False until
    /// the world view reports it — the pass is a no-op for the
    /// dome until then.
    private var auroraSkyAvailable = false
    /// Whether the `god_rays` material compiled, so the quad
    /// exists (the trunk's `godRaysMi != null`).
    private var godRaysAvailable = false

    /// Whether the aurora dome is currently in the scene (the
    /// trunk's `auroraSkyInScene`). Flips only on a real
    /// add/remove, never per frame.
    private(set) var isAuroraSkyActive = false
    /// Whether the god-ray quad is currently in the scene (the
    /// trunk's `godRaysInScene`). Flips only on a real
    /// add/remove, never per frame.
    private(set) var isGodRaysActive = false

    /// Last god-ray strength actually applied to the
    /// material (the trunk's `lastAppliedGodRaysStrength`,
    /// cycle 369, Android `853f4c00`). Zero whenever the
    /// quad is out of the scene.
    private var lastAppliedGodRaysStrength: Float = 0

    /// Strength the god-ray pass is currently drawing with,
    /// 0 when the quad is out of the scene (the trunk's
    /// `EnvironmentRenderer.activeGodRaysStrength`).
    var activeGodRaysStrength: Float {
        isGodRaysActive ? lastAppliedGodRaysStrength : 0
    }

    /// Whether the sky layer is visible (the trunk's
    /// `skyLayerVisible`, set by `setLayerVisibility`). The
    /// pass applies nothing while the sky layer is hidden.
    var skyLayerVisible = true

    /// The visibility threshold: a frame strength at or below
    /// 0.005 removes the entity instead of drawing a
    /// black/zero pass (the trunk's `> 0.005f` gate, both
    /// halves of `updateAurora`).
    static let visibilityThreshold: Float = 0.005

    init(backend: MacAuroraPassBackend) {
        self.backend = backend
    }

    /// Report which materials compiled (the trunk's `Materials`
    /// nullable `auroraSky` / `godRays`): the world view calls
    /// this once after creating the materials, and the backend
    /// creates only the passes whose material exists. The
    /// creation calls happen here, once, so the world view
    /// never has to remember which half exists.
    func noteMaterialsAvailable(auroraSky: Bool, godRays: Bool) {
        if auroraSky && !auroraSkyAvailable {
            auroraSkyAvailable = true
            backend.createAuroraSkyPass()
        }
        if godRays && !godRaysAvailable {
            godRaysAvailable = true
            backend.createGodRaysPass()
        }
    }

    /// Update per-frame sky aurora curtains and sun/moon radial
    /// god-ray uniforms + visibility — the trunk's
    /// `updateAurora(aurora, timeSeconds, aspect, showSky)`.
    /// `showSky` is the debug-filter gate (the trunk's
    /// `renderDebugFilter.showSky && isolatedLocalId == nil`,
    /// computed by the world view per frame). The world view
    /// calls this once per frame, after `evaluate`, with the
    /// same `timeSeconds` and the aspect clamped to >= 0.2
    /// (the trunk's `safeAspect`).
    ///
    /// Cycle 369 (Android `853f4c00`): the effective
    /// strengths are the policy-resolved values
    /// (`MacFilamentRenderPolicy.resolveSkyAuroraStrength` /
    /// `.resolveGodRaysStrength` — the `showGodRays` /
    /// `showSkyAurora` / isolation gates live in the policy,
    /// not here, exactly as the trunk resolves them in
    /// `WorldRenderer` before calling `updateAurora`). They
    /// default to the frame's raw strengths, so existing
    /// callers are unchanged; the world view passes the
    /// resolved values when it lands (O369-1).
    func updateAurora(
        _ frame: MacAuroraAtmosphereFrame,
        timeSeconds: Float,
        aspect: Float,
        showSky: Bool,
        effectiveAuroraStrength: Float? = nil,
        effectiveGodRaysStrength: Float? = nil
    ) {
        let auroraStrength = effectiveAuroraStrength ?? frame.auroraStrength
        if showSky && skyLayerVisible && auroraSkyAvailable
            && auroraStrength > Self.visibilityThreshold {
            if !isAuroraSkyActive {
                backend.setAuroraSkyVisible(true)
                isAuroraSkyActive = true
            }
            backend.setAuroraSkyUniforms(
                strength: auroraStrength,
                phase: frame.auroraPhase,
                time: timeSeconds,
                primary: frame.auroraPrimaryColor,
                secondary: frame.auroraSecondaryColor)
        } else if isAuroraSkyActive {
            backend.setAuroraSkyVisible(false)
            isAuroraSkyActive = false
        }

        let raysStrength = effectiveGodRaysStrength ?? frame.godRaysStrength
        if showSky && skyLayerVisible && godRaysAvailable
            && raysStrength > Self.visibilityThreshold {
            if !isGodRaysActive {
                backend.setGodRaysVisible(true)
                isGodRaysActive = true
            }
            backend.setGodRaysUniforms(
                sunScreenPos: (frame.sunScreenU, frame.sunScreenV),
                color: frame.godRaysColor,
                strength: raysStrength,
                time: timeSeconds,
                aspect: max(aspect, 0.2))
            lastAppliedGodRaysStrength = raysStrength
        } else {
            if isGodRaysActive {
                backend.setGodRaysVisible(false)
                isGodRaysActive = false
            }
            lastAppliedGodRaysStrength = 0
        }
    }

    /// Hide both passes (the trunk's `setLayerVisibility(false,
    /// ...)` removal half): remove from the scene if present.
    /// The world view calls this when the sky layer is hidden
    /// or at teardown; `destroy()` also tears the GPU objects
    /// down.
    func hideAll() {
        if isAuroraSkyActive {
            backend.setAuroraSkyVisible(false)
            isAuroraSkyActive = false
        }
        if isGodRaysActive {
            backend.setGodRaysVisible(false)
            isGodRaysActive = false
        }
        lastAppliedGodRaysStrength = 0
    }

    /// Tear the pass down (the trunk's `destroy()` aurora half):
    /// hide both entities, destroy them through the backend,
    /// and forget the material-availability flags so a later
    /// world view re-creates from scratch.
    func destroy() {
        hideAll()
        backend.destroyAuroraPasses()
        auroraSkyAvailable = false
        godRaysAvailable = false
    }
}

// MARK: - Material contract (the two `.mat` files, pinned)

/// The two Filament material contracts, as data — the parameter
/// names, geometry, and render state the backend must satisfy
/// when it builds the materials. The full `.mat` sources are
/// quoted verbatim in `docs/AURORA-GOD-RAYS-MACOS.md` (§5);
/// this enum pins the values the Swift side depends on so a
/// backend typo fails loudly here instead of silently in-shader.
enum MacAuroraMaterialContract {
    /// `aurora_sky.mat` (Android `96331384`, mirror cycle
    /// 414): unlit, additive blending, no culling, no depth
    /// write, depth culling ON, `vertexDomain: world`, one
    /// `direction` variable; parameters `uAuroraStrength`
    /// (float), `uAuroraPhase` (float), `uTime` (float),
    /// `uAuroraPrimary` (float3), `uAuroraSecondary` (float3).
    /// Geometry: inward-wound unit icosphere, subdivision 2
    /// (the trunk's `icosphere(2)` — 20 × 4² = 320 faces),
    /// bounding box ±1e6, render priority 1. The vertex
    /// shader centres the dome on the camera at 1050 m
    /// (`getWorldCameraPosition() + p * 1050.0`), inside the
    /// 1060 m sky dome, so foreground geometry occludes the
    /// curtains through the depth test.
    static let auroraSkyMaterialName = "aurora_sky"
    static let auroraSkyParameters = [
        "uAuroraStrength", "uAuroraPhase", "uTime",
        "uAuroraPrimary", "uAuroraSecondary",
    ]
    static let auroraSkyPriority =
        MacFilamentRenderPolicy.priorityStarsAndAurora
    static let auroraSkyVertexDomain = "world"
    static let auroraSkyDepthCulling = true
    static let auroraSkyDomeRadiusMeters =
        MacFilamentRenderPolicy.starsAuroraDomeRadiusMeters
    static let auroraSkyIcosphereSubdivision = 2

    /// `god_rays.mat` (Android `96331384`, mirror cycle
    /// 414): unlit, additive blending, no culling, no depth
    /// write, depth culling ON, `flipUV: false`,
    /// `vertexDomain: world`, requires `uv0`; parameters
    /// `uSunScreenPos` (float2), `uRayColor` (float3),
    /// `uRayStrength` (float), `uTime` (float), `uAspect`
    /// (float). Geometry is NO LONGER the fullscreen quad:
    /// the trunk now builds the same unit icosphere(2) dome
    /// (UV0 filled 0.5) and the vertex shader centres it on
    /// the camera at 1030 m, so terrain/buildings/avatars
    /// occlude the shafts natively. Bounding box ±1e6,
    /// render priority 7, layer mask `WATER_LAYER_SELECT` /
    /// `WATER_LAYER_VALUES` (out of the refraction pass).
    static let godRaysMaterialName = "god_rays"
    static let godRaysParameters = [
        "uSunScreenPos", "uRayColor", "uRayStrength",
        "uTime", "uAspect",
    ]
    static let godRaysPriority =
        MacFilamentRenderPolicy.priorityGodRays
    static let godRaysVertexDomain = "world"
    static let godRaysDepthCulling = true
    static let godRaysDomeRadiusMeters =
        MacFilamentRenderPolicy.godRaysDomeRadiusMeters
    static let godRaysIcosphereSubdivision = 2
}

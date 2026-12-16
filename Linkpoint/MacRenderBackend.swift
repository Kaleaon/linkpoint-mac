import Foundation
import Metal
import Observation
import SwiftUI

// MARK: - 3D render backend selector (mirror cycle 177, Android 24c0ee3) — macOS shell side
//
// The trunk commit `24c0ee3d15400dcffae0caa6d9c50744781fa69e`
// ("feat: implement 3D rendering backend selector", Joe,
// Dec 5 10:54 CST, 32 files +7869/−783, in
// Kaleaon/Linkpoint-Android; remote head at leg time
// `98b61e9e`) adds a Filament ↔ OpenGL ES backend selector
// to Android: a `RenderEngineBackend` enum, a
// `RenderBackendProbe` (GLES version probe + pre-flight
// decision + Filament→GLES auto-fallback), a
// `WorldRenderEngine` shared contract, a keyed UI
// re-initialization (`key(renderEngineBackend)` in
// `Root.kt`), a Graphics settings radio group + status
// surface, and a dismissible in-viewport fallback banner —
// plus three backend-agnostic shared files the two renderers
// both consume (`SharedSceneCuller`,
// `SharedAvatarPoseCoordinator`, `SharedSceneDiagnostics`)
// and two GLES resource files (`MaterialCacheKeys`,
// `NativeBufferPool`).
//
// macOS translation (never a copy, never the iOS leg's
// work): Swift + SwiftUI, Filament on Metal, over
// linkpoint-base macosArm64/macosX64 frameworks. The
// selector abstraction, the probe shape, the fallback rule,
// the keyed re-init, the settings UI and the diagnostics
// below are the Android pieces translated to macOS
// parameters (mouse + keyboard input, multi-window
// resizable desktop UI, menu bar, macOS entitlements /
// sandbox). The decisions are D177-1…D177-10 in
// `docs/RENDER-BACKEND-MACOS.md`.
//
// What this file does NOT do (pinned, so a later session
// does not mistake the model for a renderer): there is no
// Filament world view in this shell yet, so no backend
// value reaches a renderer today — the selection persists,
// the probe reads the real Metal device, the pane edits
// and displays them, and the degraded profile is computed
// but not applied (the LOD draw-distance precedent). The
// renderer cycle wires the store into the world view's
// engine creation; until then the status lines are the
// honest surface.

// MARK: - Backend enum (WorldRenderEngine.kt:18-48)

/// Selectable 3D rendering backend for Linkpoint's world
/// viewport — the macOS form of Android's
/// `RenderEngineBackend` (`WorldRenderEngine.kt:18`).
///
/// D177-1 — ONE backend. Metal is the only Apple backend:
/// the enum has exactly one case, `.metal` (key `"metal"`,
/// label "Metal (Filament)"). There is no OpenGL ES
/// renderer on macOS — the GLES files in the trunk commit
/// (`GlesWorldRenderer`, `GlesShaderLibrary`, `Gles*`) are
/// Android/OpenGL-specific and are NOT ported, and the
/// fallback path is graceful degradation of Metal (D177-2),
/// never a GLES port. The selector abstraction is kept
/// whole anyway — key, label, summary, `DEFAULT`, `byKey`
/// fail-open, and the persisted key — so a future second
/// backend joins the same shape instead of a rewrite, and
/// so the vectors pin the same goldens the trunk's tests
/// pin for the one case that exists.
enum MacRenderEngineBackend: String, CaseIterable, Equatable, Codable {
    /// Filament PBR on Metal — the only backend on macOS.
    case metal

    var key: String { rawValue }

    var label: String {
        switch self {
        case .metal: return "Metal (Filament)"
        }
    }

    var shortLabel: String {
        switch self {
        case .metal: return "Metal"
        }
    }

    var summary: String {
        switch self {
        case .metal:
            return "Physically based PBR materials, sky IBL, cascaded sun shadows, and bloom — Filament on Metal"
        }
    }

    static let `default` = MacRenderEngineBackend.metal

    /// The trunk's `byKey`: an unknown stored key fails open
    /// to the default, never to a crash (`WorldRenderEngine.kt:44`).
    static func byKey(_ key: String?) -> MacRenderEngineBackend {
        allCases.first { $0.key.lowercased() == key?.lowercased() } ?? .default
    }
}

// MARK: - Metal capability probe (RenderBackendProbe.kt:45-174)

/// What the Metal probe reads from the system-default
/// `MTLDevice` — the macOS form of Android's packed
/// `reqGlEsVersion` decode (`RenderBackendProbe.kt:50`).
/// `hasDevice` false is the "unknown GLES" half: no Metal
/// device at all, which the pre-flight treats as degraded,
/// never as a crash.
struct MacMetalCapability: Equatable {
    var hasDevice: Bool = false
    var deviceName: String = "No Metal device"
    var isLowPower: Bool = false
    /// The Metal 3 feature set (`MTLGPUFamily.mac2` or
    /// `.common3`) — the macOS analogue of Android's
    /// "Filament requires OpenGL ES 3.0+" floor
    /// (`RenderBackendProbe.kt:46`, `FILAMENT_MIN_GLES_MAJOR = 3`).
    var supportsMetal3FeatureSet: Bool = false
    var supportsRaytracing: Bool = false
    var recommendedMaxWorkingSetSizeMB: Int = 0
    var maxThreadsPerThreadgroup: Int = 0
    var supports32BitFloatFiltering: Bool = false

    static let none = MacMetalCapability()

    /// Human-readable GPU capability badge — the macOS form
    /// of `RenderBackendStatus.detectedGlesLabel`
    /// (`RenderBackendProbe.kt:29`): "Apple M1 Pro · Metal 3",
    /// "Intel Iris · Metal 2", "No Metal device".
    var label: String {
        guard hasDevice else { return "No Metal device" }
        return "\(deviceName) · Metal \(supportsMetal3FeatureSet ? 3 : 2)"
    }
}

/// Live status snapshot of Linkpoint's 3D render engine
/// selection, detected Metal capability, and whether an
/// automatic degradation occurred — the macOS form of
/// Android's `RenderBackendStatus`
/// (`RenderBackendProbe.kt:19-36`).
///
/// D177-2 — the fallback is graceful degradation, never a
/// backend switch: `activeBackend` stays `.metal` in every
/// case. `fallbackOccurred` means the degraded profile
/// (D177-3) applies, not that another renderer took over.
struct MacRenderBackendStatus: Equatable {
    var requestedBackend: MacRenderEngineBackend = .default
    var activeBackend: MacRenderEngineBackend = .default
    var detectedMetalLabel: String = MacMetalCapability.none.label
    var fallbackOccurred: Bool = false
    var fallbackReason: String? = nil
    var noticeDismissed: Bool = false

    /// True when the in-viewport degraded-mode banner should
    /// be visible (`RenderBackendProbe.kt:33`).
    var showFallbackBanner: Bool {
        fallbackOccurred && !noticeDismissed
    }

    /// The perf-overlay / diagnostics engine tag — the macOS
    /// form of Android's `WorldStats.engineLabel`
    /// (`WorldRenderer.kt:87` = "Filament", GLES = "OpenGL ES").
    /// "Metal" while full, "Metal (degraded)" while degraded.
    var engineLabel: String {
        fallbackOccurred ? "Metal (degraded)" : "Metal"
    }

    /// The one-line status the diagnostics sheet and the
    /// session screen show (D177-8).
    var statusLine: String {
        if fallbackOccurred {
            return "3D render engine: \(engineLabel) — \(detectedMetalLabel) — degraded mode (\(fallbackReason ?? "Metal feature set below the full-profile floor")."
        }
        return "3D render engine: Metal (Filament) — \(detectedMetalLabel) — full profile."
    }
}

/// Pure Metal capability probe and guarded status factory —
/// the macOS form of Android's `RenderBackendProbe`
/// (`RenderBackendProbe.kt:45`). The probe itself reads the
/// real device (`MTLCreateSystemDefaultDevice`); every
/// decision below it is a pure function of the capability,
/// so the vectors pin the same goldens without a GPU.
enum MacRenderBackendProbe {
    /// Probe the Mac's Metal device without opening a
    /// render pipeline — the macOS form of
    /// `detectDeviceGlEsVersion`
    /// (`RenderBackendProbe.kt:58`).
    static func detectMetalCapability() -> MacMetalCapability {
        guard let device = MTLCreateSystemDefaultDevice() else {
            return .none
        }
        return MacMetalCapability(
            hasDevice: true,
            deviceName: device.name,
            isLowPower: device.isLowPower,
            supportsMetal3FeatureSet: device.supportsFamily(.mac2)
                || device.supportsFamily(.common3),
            supportsRaytracing: device.supportsRaytracing,
            recommendedMaxWorkingSetSizeMB: device.recommendedMaxWorkingSetSize / (1024 * 1024),
            maxThreadsPerThreadgroup: device.maxThreadsPerThreadgroup.width,
            supports32BitFloatFiltering: device.supports32BitFloatFiltering)
    }

    /// Pure pre-flight decision for whether `requested` can
    /// proceed at full profile or must run degraded before
    /// touching any Filament API — the macOS form of
    /// `evaluatePreFlight` (`RenderBackendProbe.kt:68`).
    /// The trunk's rule is "Filament needs GLES 3.0+, else
    /// fall back to GLES"; the macOS rule is "full Metal
    /// needs the Metal 3 feature set, else run Metal
    /// degraded" — same shape, macOS floor.
    static func evaluatePreFlight(
        requested: MacRenderEngineBackend,
        capability: MacMetalCapability
    ) -> MacRenderBackendStatus {
        if !capability.hasDevice {
            return MacRenderBackendStatus(
                requestedBackend: requested,
                activeBackend: .metal,
                detectedMetalLabel: capability.label,
                fallbackOccurred: true,
                fallbackReason: "No Metal device was found on this Mac, so Linkpoint runs the 3D view in degraded mode (no shadows, no glow, reduced draw distance) instead of failing to start.",
                noticeDismissed: false)
        }
        if !capability.supportsMetal3FeatureSet {
            return MacRenderBackendStatus(
                requestedBackend: requested,
                activeBackend: .metal,
                detectedMetalLabel: capability.label,
                fallbackOccurred: true,
                fallbackReason: "\(capability.deviceName) does not support the Metal 3 feature set, so Linkpoint runs the 3D view in degraded mode (no shadows, no glow, reduced draw distance) instead of failing to start.",
                noticeDismissed: false)
        }
        return MacRenderBackendStatus(
            requestedBackend: requested,
            activeBackend: requested,
            detectedMetalLabel: capability.label,
            fallbackOccurred: false,
            fallbackReason: nil,
            noticeDismissed: false)
    }

    /// Build a degraded status after a runtime Filament
    /// initialization failure — the macOS form of
    /// `buildInitFailureFallback`
    /// (`RenderBackendProbe.kt:96`). The trunk falls back to
    /// the GLES engine; macOS degrades Metal (D177-2).
    static func buildInitFailureFallback(
        requested: MacRenderEngineBackend,
        capability: MacMetalCapability,
        error: Error
    ) -> MacRenderBackendStatus {
        let detail = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = detail.isEmpty ? String(describing: type(of: error)) : String(detail.prefix(120))
        return MacRenderBackendStatus(
            requestedBackend: requested,
            activeBackend: .metal,
            detectedMetalLabel: capability.label,
            fallbackOccurred: true,
            fallbackReason: "Filament could not initialize on this GPU (\(clipped)). Linkpoint runs the 3D view in degraded mode instead of failing to start.",
            noticeDismissed: false)
    }

    /// Encode a crash-recovery marker for an in-flight
    /// Filament attempt (cycle 640, Android #856
    /// `encodeRenderAttemptMarker`): `"<backend>:<api>"`,
    /// here always `"metal:metal"` — one backend, one API.
    static func encodeRenderAttemptMarker(
        backend: MacRenderEngineBackend = .metal
    ) -> String {
        "\(backend.key):metal"
    }

    /// Decide whether a leftover render-attempt `marker`
    /// from a previous process means that attempt died
    /// before an engine was ready (native crash / process
    /// death) — cycle 640, Android #856
    /// `interruptedRenderAttemptDetail`. Android auto-
    /// reverts the persisted backend to Lumiya GLES; macOS
    /// has no second backend (D177-1), so the recovery is
    /// the degraded profile (D177-2) with the banner up,
    /// and a manual re-select / re-probe is the retry.
    /// Returns a short detail for the fallback notice, or
    /// nil when no recovery is needed (no marker, malformed
    /// marker). Unlike the trunk, an unknown backend token
    /// does NOT fail open into recovery: `byKey`'s fail-
    /// open default would turn any `"x:y"` leftover into a
    /// spurious degraded launch, so both tokens must match
    /// exactly.
    static func interruptedRenderAttemptDetail(
        marker: String?,
        persistedBackend: MacRenderEngineBackend
    ) -> String? {
        guard let marker else { return nil }
        let parts = marker.trimmingCharacters(
            in: .whitespacesAndNewlines)
            .split(separator: ":", omittingEmptySubsequences: false)
            .map(String.init)
        guard parts.count == 2,
              parts[0] == persistedBackend.key,
              persistedBackend == .metal,
              parts[1] == "metal"
        else { return nil }
        return "previous Filament (Metal) start did not finish"
    }

    /// Build the degraded status for an interrupted
    /// previous attempt (cycle 640): same shape as
    /// `buildInitFailureFallback`, with the retry named —
    /// re-selecting Metal in Settings or re-probing
    /// re-evaluates the pre-flight at full profile.
    static func buildInterruptedAttemptFallback(
        requested: MacRenderEngineBackend,
        capability: MacMetalCapability,
        detail: String
    ) -> MacRenderBackendStatus {
        MacRenderBackendStatus(
            requestedBackend: requested,
            activeBackend: .metal,
            detectedMetalLabel: capability.label,
            fallbackOccurred: true,
            fallbackReason: "\(detail), so Linkpoint runs the 3D view in degraded mode instead of retrying the same start on every launch. Re-select Metal in Settings > Graphics to retry the full profile.",
            noticeDismissed: false)
    }

    /// The graceful-degradation quality profile (D177-3):
    /// the snapshot the renderer applies while degraded —
    /// shadows off, glow off, dynamic sky IBL off, dynamic
    /// resolution forced on, draw distance capped at the Mid
    /// preset (128 m), max objects capped at 1000, LOD
    /// capped at 1.25x. Pure, so the vectors pin it exactly.
    /// The trunk's degraded half is a whole second engine;
    /// macOS's is this profile on the one engine.
    static func degradedSnapshot(from snapshot: MacGraphicsQualitySnapshot) -> MacGraphicsQualitySnapshot {
        MacGraphicsQualitySnapshot(
            drawDistanceMeters: min(snapshot.drawDistanceMeters,
                                    MacGraphicsPreset.mid.drawDistanceMeters),
            maxDrawnObjects: min(snapshot.maxDrawnObjects,
                                 MacGraphicsPreset.mid.maxDrawnObjects),
            lodFactor: min(snapshot.lodFactor,
                           MacGraphicsPreset.mid.lodFactor),
            dynamicResolutionEnabled: true,
            shadowDetail: 0,
            shadowResolutionScale: snapshot.shadowResolutionScale,
            glowOn: false,
            dynamicSkyIbl: false,
            gpuSkinningEnabled: snapshot.gpuSkinningEnabled,
            vramBudgetMb: min(snapshot.vramBudgetMb,
                              MacGraphicsPreset.mid.vramBudgetMb),
            maxAvatarComplexity: snapshot.maxAvatarComplexity)
    }
}

// MARK: - Shared engine contract (WorldRenderEngine.kt:50-109)

/// Shared contract a macOS 3D render engine implements —
/// the macOS form of Android's `WorldRenderEngine`
/// interface (`WorldRenderEngine.kt:50`). Slimmed to the
/// seam the selector needs today: the backend, the
/// diagnostics engine label, and the lifecycle. The full
/// surface (camera rig, shadow/glow/LOD knobs, HUD, picks,
/// scene diagnostics) lands with the renderer cycle, which
/// also supplies the first conforming type — there is no
/// conforming type in this shell yet, and this protocol
/// must not be mistaken for one.
protocol MacWorldRenderEngine: AnyObject {
    var backend: MacRenderEngineBackend { get }
    /// "Metal" / "Metal (degraded)" — the macOS form of
    /// `WorldStats.engineLabel`.
    var engineLabel: String { get }
    func start()
    func stop()
    func destroy()
}

// MARK: - Persistence + store (Prefs.kt + ViewerHost.kt:824-846)

/// The render-backend store — the macOS form of Android's
/// `Prefs.renderEngineBackendKey`
/// (`Prefs.kt:481`, key `"render_engine_backend"`) plus the
/// host's `renderEngineBackend` / `renderBackendStatus`
/// flows (`ViewerHost.kt:259-268`,
/// `setRenderEngineBackend` `:824`). The persisted key is
/// the trunk's string, so a value carried over from Android
/// resolves to the same backend here (today: always Metal).
/// Lives at the app level so the Settings GRAPHICS tab, the
/// session screen's banner, and the diagnostics sheet all
/// read the same object — the graphics-quality-store
/// precedent. Per machine, not per account: the GPU is a
/// machine fact, not an account preference.
@MainActor
@Observable
final class MacRenderBackendStore { // c628 batch 11
    static let defaultsKey = "render_engine_backend"
    /// Crash-recovery marker key (cycle 640) — the
    /// trunk's `render_attempt_in_progress` string
    /// (`Prefs.kt` #856), written before native engine
    /// creation and cleared once an engine is ready.
    static let renderAttemptMarkerKey =
        "render_attempt_in_progress"

    private(set) var backend: MacRenderEngineBackend
    private(set) var status: MacRenderBackendStatus
    /// The last probed capability, so the pane's status
    /// surface and a re-probe both read the same values.
    private(set) var capability: MacMetalCapability

    /// Staged optional-material attach state (cycle 471,
    /// PR #295): the renderer host attaches prepared
    /// optional payloads here on the main thread; a
    /// backend switch resets staging, cancelling any
    /// in-flight optional preparation.
    private(set) var stagedOptionalMaterials =
        MacOptionalMaterialRegistry471()

    @ObservationIgnored private let defaults: UserDefaults

    /// Non-nil when the previous process died mid-Filament-
    /// attempt (leftover marker, cycle 640): this launch
    /// runs degraded instead of crash-looping the same
    /// start. Cleared by a manual re-select / re-probe,
    /// which is the retry.
    private(set) var interruptedAttemptDetail: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = MacRenderEngineBackend.byKey(defaults.string(forKey: Self.defaultsKey))
        let probed = MacRenderBackendProbe.detectMetalCapability()
        // Interrupted-attempt recovery (#856): consume the
        // marker exactly once, whatever it held, so a
        // malformed leftover cannot re-trigger.
        let detail = MacRenderBackendProbe
            .interruptedRenderAttemptDetail(
                marker: defaults.string(
                    forKey: Self.renderAttemptMarkerKey),
                persistedBackend: stored)
        if defaults.object(
            forKey: Self.renderAttemptMarkerKey) != nil {
            defaults.removeObject(
                forKey: Self.renderAttemptMarkerKey)
            defaults.synchronize()
        }
        self.interruptedAttemptDetail = detail
        self.backend = stored
        self.capability = probed
        self.status = detail.map {
            MacRenderBackendProbe
                .buildInterruptedAttemptFallback(
                    requested: stored, capability: probed,
                    detail: $0)
        } ?? MacRenderBackendProbe.evaluatePreFlight(
            requested: stored, capability: probed)
    }

    /// Record that a Filament engine attempt is starting,
    /// flushed synchronously, so a native crash during
    /// engine creation is detected at next launch (cycle
    /// 640, `ViewerHost.beginRenderAttempt`). The renderer
    /// cycle calls this immediately before engine creation;
    /// there is no engine creation site in this shell yet,
    /// so nothing calls it today — pinned, not faked.
    func beginRenderAttempt() {
        defaults.set(
            MacRenderBackendProbe.encodeRenderAttemptMarker(
                backend: backend),
            forKey: Self.renderAttemptMarkerKey)
        defaults.synchronize()
    }

    /// Clear the render-attempt marker once any engine is
    /// ready, success or fallback (`completeRenderAttempt`).
    func completeRenderAttempt() {
        if defaults.object(
            forKey: Self.renderAttemptMarkerKey) != nil {
            defaults.removeObject(
                forKey: Self.renderAttemptMarkerKey)
            defaults.synchronize()
        }
    }

    /// Select a backend: persist, publish, re-evaluate the
    /// pre-flight against the already-probed capability —
    /// the macOS form of `ViewerHost.setRenderEngineBackend`
    /// (`ViewerHost.kt:824`). With one backend the value
    /// cannot change yet; the function exists so the pane
    /// and the future second backend share one path.
    func setBackend(_ newBackend: MacRenderEngineBackend) {
        // Manual re-select is the interrupted-attempt retry
        // (c640): clear any marker/detail, then the
        // pre-flight below re-evaluates at full profile.
        completeRenderAttempt()
        if interruptedAttemptDetail != nil {
            interruptedAttemptDetail = nil
        }
        // Copy-compare (c628): mutating the tracked struct
        // in place notifies even when reset changed nothing.
        var staged = stagedOptionalMaterials
        staged.resetForBackendSwitch()
        if staged != stagedOptionalMaterials {
            stagedOptionalMaterials = staged
        }
        defaults.set(newBackend.key, forKey: Self.defaultsKey)
        if backend != newBackend { backend = newBackend }
        let next = MacRenderBackendProbe.evaluatePreFlight(requested: newBackend, capability: capability)
        if status != next { status = next }
    }

    /// Re-probe the device and re-evaluate the pre-flight
    /// (the pane's Re-probe button): a GPU that appeared
    /// after launch — an eGPU plugged in, a driver update —
    /// clears a stale degraded status without relaunching.
    func refreshProbe() {
        // Explicit re-probe is also an interrupted-attempt
        // retry (c640).
        if interruptedAttemptDetail != nil {
            interruptedAttemptDetail = nil
        }
        let probed = MacRenderBackendProbe.detectMetalCapability()
        if capability != probed { capability = probed }
        let next = MacRenderBackendProbe.evaluatePreFlight(requested: backend, capability: probed)
        if status != next { status = next }
    }

    /// Replace the status wholesale — the engine creation
    /// site's path for reporting an init-failure fallback
    /// (`ViewerHost.updateRenderBackendStatus`,
    /// `ViewerHost.kt:836`).
    func updateStatus(_ newStatus: MacRenderBackendStatus) {
        if status != newStatus { status = newStatus }
    }

    /// Attach one background-prepared optional material
    /// payload (cycle 471): main-thread Filament build
    /// happens in the renderer host; this records the
    /// binding under the Android guard order.
    @discardableResult
    func attachStagedOptionalMaterial(
        _ payload: MacPreparedMaterialPayload471
    ) -> Bool {
        var staged = stagedOptionalMaterials
        let attached = staged.attach(payload)
        if staged != stagedOptionalMaterials {
            stagedOptionalMaterials = staged
        }
        return attached
    }

    /// Engine teardown: no further optional attaches.
    func destroyStagedOptionalMaterials() {
        var staged = stagedOptionalMaterials
        staged.destroy()
        if staged != stagedOptionalMaterials {
            stagedOptionalMaterials = staged
        }
    }

    /// Dismiss the degraded-mode banner
    /// (`ViewerHost.dismissRenderFallbackNotice`,
    /// `ViewerHost.kt:840`). The status stays degraded —
    /// only the notice goes away.
    func dismissFallbackNotice() {
        if !status.noticeDismissed {
            status.noticeDismissed = true
        }
    }
}

// MARK: - Shared scene culling (SharedSceneCuller.kt:41-215, D177-6)

/// Backend-agnostic visibility + streaming-priority core —
/// the macOS form of Android's `SharedSceneCuller`
/// (`SharedSceneCuller.kt:41`) and `LocalLightBudgeter`
/// (`:216`).
///
/// What is translated here: the two constants, the
/// distance-guard decisions, the candidate ordering, and
/// the light budgeter — all pure, all in scalars. What is
/// NOT translated (D177-6): the full `collectCandidates`
/// two-pass sweep. It needs the core's `SimObject` /
/// `SceneStore` / `FrustumCuller` types, which do not exist
/// in this shell, and the shell's vector types are
/// triply-defined (`MacVec3` in CameraPresets.swift:64,
/// Poser.swift:108 and MacPredictiveTexturePreloader.swift:55
/// — the pre-existing break the mac loop owns), so this file
/// invents no vector type and touches none of them. The
/// full sweep lands with the renderer cycle, on the
/// scene-object type it brings. The streaming-priority tiers
/// themselves already live here (`MacWorldRenderOptimization.
/// avatarStreamingPriorityTier`, cycle 116) and are NOT
/// duplicated — the ordering below calls them.
enum MacSceneCulling {
    /// 8 m near-camera frustum guard, squared
    /// (`SharedSceneCuller.kt:42`).
    static let nearGuardDistSq: Float = 64
    /// Avatar frustum sphere radius in metres
    /// (`SharedSceneCuller.kt:43`).
    static let avatarFrustumRadius: Float = 2.5

    /// The near-guard half of pass 1: an object closer than
    /// 8 m is never frustum-culled
    /// (`SharedSceneCuller.kt:82`'s `d2 > NEAR_GUARD_DIST_SQ`).
    static func isBeyondNearGuard(distSq: Float) -> Bool {
        distSq > nearGuardDistSq
    }

    /// The draw-distance half of pass 1: beyond the horizon
    /// the object is culled (`SharedSceneCuller.kt:77`).
    static func isWithinDrawDistance(distSq: Float, drawDistanceMeters: Float) -> Bool {
        distSq <= drawDistanceMeters * drawDistanceMeters
    }

    /// Pass 2's sort: streaming-priority tier first, then
    /// ascending distance squared (`SharedSceneCuller.kt`'s
    /// doc: "sorts by avatarStreamingPriorityTier followed
    /// by ascending distance squared"). The local id breaks
    /// ties deterministically — the trunk's stable sort keeps
    /// insertion order, which this shell cannot reproduce
    /// without the scene list, so the tie-break is recorded
    /// here rather than silently differing.
    static func candidateOrder(
        tierA: Int, distSqA: Float, localIdA: Int64,
        tierB: Int, distSqB: Float, localIdB: Int64
    ) -> Bool {
        if tierA != tierB { return tierA < tierB }
        if distSqA != distSqB { return distSqA < distSqB }
        return localIdA < localIdB
    }
}

/// One light the budgeter scores — scalars only, so the
/// budgeter stays pure without the shell's vector types
/// (D177-6). `id` is the object's local id (the trunk's
/// `idOf` tie-break); `x/y/z` is the world position.
struct MacLightCandidate: Equatable {
    var id: Int64
    var x: Float
    var y: Float
    var z: Float
    var radius: Float
    var intensity: Float
}

/// Shared local-light candidate scorer and capper — the
/// macOS form of Android's `LocalLightBudgeter`
/// (`SharedSceneCuller.kt:216-258`). Scores lights by
/// effective reach relative to camera distance (distance
/// squared minus half the radius squared, divided by
/// intensity) so nearby bright lights win deterministically
/// when a dense region exposes dozens of light-bearing
/// prims. The trunk's two caps are kept as the two macOS
/// caps: 24 at full Metal, 8 while degraded — the degraded
/// cap is the macOS form of the trunk's GLES cap of 8.
enum MacLocalLightBudgeter {
    static let defaultMetalMaxLocalLights = 24
    static let defaultDegradedMaxLocalLights = 8

    /// Select up to `maxLights` highest-priority lights
    /// within `maxRangeMeters` of the camera. Deterministic
    /// ordering: best-scored first, tie-broken by local id
    /// (`SharedSceneCuller.kt:224`).
    static func selectTopLights(
        candidates: [MacLightCandidate],
        cameraX: Float, cameraY: Float, cameraZ: Float,
        maxLights: Int,
        maxRangeMeters: Float
    ) -> [MacLightCandidate] {
        if candidates.isEmpty || maxLights <= 0 { return [] }
        var scored: [(score: Float, light: MacLightCandidate)] = []
        scored.reserveCapacity(candidates.count)
        for c in candidates {
            if c.radius <= 0.05 || c.intensity <= 0.001 { continue }
            let dx = c.x - cameraX
            let dy = c.y - cameraY
            let dz = c.z - cameraZ
            let distSq = dx * dx + dy * dy + dz * dz
            let reach = maxRangeMeters + c.radius
            if distSq > reach * reach { continue }
            let effectiveDistSq = max(distSq - c.radius * c.radius * 0.5, 0)
            let score = effectiveDistSq / max(c.intensity, 0.1)
            scored.append((score: score, light: c))
        }
        scored.sort {
            if $0.score != $1.score { return $0.score < $1.score }
            return $0.light.id < $1.light.id
        }
        return Array(scored.prefix(maxLights).map(\.light))
    }
}

// MARK: - Shared avatar pose coordinator (SharedAvatarPoseCoordinator.kt:16-60, D177-7)

/// One joint position override — the macOS form of the
/// trunk's `Map<String, Vec3>` joint overrides
/// (`SharedAvatarPoseCoordinator.kt:32`). A struct, not a
/// tuple: the shell's vector types are triply-defined
/// (D177-6), so this file carries its own three floats.
struct MacJointPosition: Equatable {
    var x: Float
    var y: Float
    var z: Float
}

/// Per-avatar pose state — the macOS form of the trunk's
/// `AvatarState` (`SharedAvatarPoseCoordinator.kt:19-36`),
/// minus the fields the renderer cycle owns: `pose`,
/// `animPlayer`, `shapeMorph` and `complexity` need the
/// `.anim` engine and the ARC gatherer, which do not exist
/// in this shell. What lives here is the state management
/// the selector's fallback and the diagnostics read: the
/// revision, the jelly flag, the BoM classic-slot
/// visibility, and the joint-override dirtiness.
struct MacAvatarPoseState: Equatable {
    var localId: Int64
    var fullId: UUID?
    var poseRevision: Int64 = 0
    var lastSkinNanos: Int64 = 0
    var hiddenClassicSlots: Set<Int> = []
    var jellyDolled: Bool = false
    var jointPosOverrides: [String: MacJointPosition] = [:]
    var overridesDirty: Bool = false
}

/// Per-Animesh pose state — the macOS form of the trunk's
/// `AnimeshState` (`SharedAvatarPoseCoordinator.kt:39-47`),
/// same split as `MacAvatarPoseState`.
struct MacAnimeshPoseState: Equatable {
    var localId: Int64
    var poseRevision: Int64 = 0
    var lastSkinNanos: Int64 = 0
    var jointPosOverrides: [String: MacJointPosition] = [:]
    var overridesDirty: Bool = false
}

/// Shared, backend-agnostic avatar and Animesh pose state —
/// the macOS form of the trunk's
/// `SharedAvatarPoseCoordinator`
/// (`SharedAvatarPoseCoordinator.kt:16`). The class owns the
/// state maps, the revision/lookup API, the joint-override
/// sync, and the BoM classic-slot visibility set. The pose
/// stepping itself (`updatePoses`, `.anim` blending,
/// `AnimationPlayer`, shape morphs, ARC evaluation) is NOT
/// here: it needs the `.anim` engine (cycle 175's joint
/// constraints live in `AnimConstraints.swift`, but the
/// player that steps them does not exist yet) and the
/// scene-object type. The renderer cycle fills those in;
/// until then this coordinator never claims a pose it has
/// not stepped — a state with revision 0 has no pose yet.
final class MacAvatarPoseCoordinator {
    private var states: [Int64: MacAvatarPoseState] = [:]
    private var animeshStates: [Int64: MacAnimeshPoseState] = [:]

    /// Live local-avatar bone rotation overrides from the
    /// Avatar Poser Studio (mirror cycle 454, Android PR #112
    /// ea17f1bc: `SharedAvatarPoseCoordinator.selfPoserOverrides`).
    /// PR #112 moved this out of the Filament-only
    /// `AvatarRenderer` into the shared coordinator so the GLES
    /// backend (whose `avatarPoseState` setter now forwards
    /// `AvatarPoser.toQuaternionMap(value)`) and Filament read
    /// ONE pose state. macOS has a single backend (Filament on
    /// Metal, no GLES), so the translation is: this coordinator
    /// is the only pose-state owner, and the poser pane /
    /// session adapter writes here — never a second copy in a
    /// renderer. Assigning a changed map marks every tracked
    /// avatar dirty so the next pose step applies it even
    /// inside the idle cadence; re-assigning the same map is
    /// a no-op (Android setter guard, pinned by its test).
    var selfPoserOverrides: [String: MacQuat] = [:] {
        didSet {
            if oldValue != selfPoserOverrides {
                for (id, state) in states where !state.overridesDirty {
                    var updated = state
                    updated.overridesDirty = true
                    states[id] = updated
                }
            }
        }
    }

    /// The poser overrides a pose step must apply: self only.
    /// A remote avatar never receives the local Avatar Poser
    /// override (PR #112 `poser = if (isSelf) ... else emptyMap()`
    /// on both the create and update paths, so frame-0 creation
    /// with overrides already active poses self immediately).
    func poserOverrides(isSelf: Bool) -> [String: MacQuat] {
        isSelf ? selfPoserOverrides : [:]
    }

    /// Register or replace an avatar's state (the renderer
    /// cycle calls this when the region gains an avatar).
    func registerAvatar(_ state: MacAvatarPoseState) {
        states[state.localId] = state
    }

    /// Register or replace an Animesh object's state.
    func registerAnimesh(_ state: MacAnimeshPoseState) {
        animeshStates[state.localId] = state
    }

    /// PR #112 indexed-update gate: only a mesh-sculpt Animesh
    /// (`sculpt?.kind == SculptKind.MESH`) is pose-tracked; a
    /// non-mesh Animesh is filtered out of the coordinator
    /// entirely (and, by the retain-seen sweep, evicted if it
    /// was tracked before its sculpt kind changed). Returns
    /// whether the state was registered.
    @discardableResult
    func registerAnimeshIfMesh(
        _ state: MacAnimeshPoseState, sculptKindIsMesh: Bool
    ) -> Bool {
        guard sculptKindIsMesh else {
            animeshStates.removeValue(forKey: state.localId)
            return false
        }
        animeshStates[state.localId] = state
        return true
    }

    /// Forget an avatar's state (region left / object gone).
    func removeAvatar(localId: Int64) {
        states.removeValue(forKey: localId)
    }

    /// Forget an Animesh object's state.
    func removeAnimesh(localId: Int64) {
        animeshStates.removeValue(forKey: localId)
    }

    func stateFor(avatarLocalId: Int64) -> MacAvatarPoseState? {
        states[avatarLocalId]
    }

    func poseRevisionFor(avatarLocalId: Int64) -> Int64 {
        states[avatarLocalId]?.poseRevision ?? -1
    }

    func animeshStateFor(objectLocalId: Int64) -> MacAnimeshPoseState? {
        animeshStates[objectLocalId]
    }

    func animeshPoseRevision(objectLocalId: Int64) -> Int64 {
        animeshStates[objectLocalId]?.poseRevision ?? -1
    }

    func isJellyDolled(avatarLocalId: Int64) -> Bool {
        states[avatarLocalId]?.jellyDolled == true
    }

    func jellyDollCount() -> Int {
        states.values.filter(\.jellyDolled).count
    }

    /// The BoM classic-slot visibility half
    /// (`SharedAvatarPoseCoordinator.kt:300-308`): true when
    /// the slot is hidden for this avatar. The slot set
    /// itself is refreshed by `refreshHiddenClassicSlots`;
    /// the decision of WHICH slots hide is the BoM rule
    /// (`MacRenderMode`'s BoM half) and lives with the
    /// session, not here.
    func isClassicSlotHidden(avatarLocalId: Int64, bakedSlot: Int) -> Bool {
        states[avatarLocalId]?.hiddenClassicSlots.contains(bakedSlot) == true
    }

    /// Recompute the BoM hidden classic-slot set for one
    /// avatar against its currently drawn attachments
    /// (`SharedAvatarPoseCoordinator.kt:310`): the set is
    /// replaced wholesale, so a slot that stops being hidden
    /// clears on the next refresh instead of lingering.
    func refreshHiddenClassicSlots(avatarLocalId: Int64, hiddenSlots: Set<Int>) {
        guard var state = states[avatarLocalId] else { return }
        state.hiddenClassicSlots = hiddenSlots
        states[avatarLocalId] = state
    }

    /// Synchronize `alt_inverse_bind_matrix` joint position
    /// overrides aggregated from currently loaded rigged
    /// attachments and Animesh objects
    /// (`SharedAvatarPoseCoordinator.kt:62-96`). The trunk
    /// extracts the overrides from `LlMesh.MeshSkin` via
    /// `AvatarRig`; this shell has no mesh-skin type, so the
    /// caller passes the already-extracted maps and this
    /// function owns only the sync: replace the maps, mark
    /// affected states dirty so the next pose step updates
    /// them immediately. An avatar whose overrides clear
    /// gets an empty map and the dirty flag, never a stale one.
    func updateJointOverrides(
        avatarOverrides: [Int64: [String: MacJointPosition]],
        animeshOverrides: [Int64: [String: MacJointPosition]]
    ) {
        for (avatarId, state) in states {
            let next = avatarOverrides[avatarId] ?? [:]
            if state.jointPosOverrides != next {
                var updated = state
                updated.jointPosOverrides = next
                updated.overridesDirty = true
                states[avatarId] = updated
            }
        }
        for (objectId, state) in animeshStates {
            let next = animeshOverrides[objectId] ?? [:]
            if state.jointPosOverrides != next {
                var updated = state
                updated.jointPosOverrides = next
                updated.overridesDirty = true
                animeshStates[objectId] = updated
            }
        }
    }

    /// Clear every dirty flag after the pose step consumed
    /// the overrides. The renderer cycle calls this after
    /// stepping; calling it with no step pending is a no-op.
    func clearOverrideDirtyFlags() {
        for (id, state) in states where state.overridesDirty {
            var updated = state
            updated.overridesDirty = false
            states[id] = updated
        }
        for (id, state) in animeshStates where state.overridesDirty {
            var updated = state
            updated.overridesDirty = false
            animeshStates[id] = updated
        }
    }

    func clear() {
        states.removeAll()
        animeshStates.removeAll()
    }

    // MARK: Unified rigged attachment / Animesh (cycle 454, PR #112)
    //
    // PR #112 deleted the duplicated attachment-vs-Animesh
    // paths in both Android backends: one
    // `buildRiggedOrStaticMeshDrawn` setup, one
    // `reskinRiggedIfNeeded(owner, isAnimesh, ...)` and one
    // distance-gated dispatch. Cycle 429 already landed the
    // GPU-skinning half here (variants, material keys,
    // `canUseOpaqueGpuSkinning`, CPU-skinning requirement in
    // GraphicsQualitySettings.swift); what was missing is this
    // unified decision layer. No live Metal world view exists
    // in this shell yet, so these are the exact Android
    // decisions as pure functions the Metal renderer wires
    // into — honestly labelled contract, Apple proof pending.

    /// What one rigged-or-static mesh build produces.
    enum RiggedBuildKind: Equatable {
        case riggedAttachment
        case riggedAnimesh
        case staticMesh
    }

    /// `buildRiggedOrStaticMeshDrawn` classification: the path
    /// is entered only for a body attachment (owner avatar
    /// present) or an Animesh object with a mesh sculpt;
    /// rigged iff a skin exists AND at least one face is
    /// rigged, otherwise the static-mesh fallback (mirror-mask
    /// cached faces). `isAnimesh` is exactly `owner == nil`
    /// on Android; both flags set is a caller error and the
    /// owner wins, matching `ownerAvatar == null` derivation.
    static func riggedBuildKind(
        ownerAvatarLocalId: Int64?,
        isAnimesh: Bool,
        sculptKindIsMesh: Bool,
        hasSkin: Bool,
        anyFaceRigged: Bool
    ) -> RiggedBuildKind? {
        let animesh = ownerAvatarLocalId == nil && isAnimesh
        guard sculptKindIsMesh, ownerAvatarLocalId != nil || animesh else {
            return nil
        }
        guard hasSkin && anyFaceRigged else { return .staticMesh }
        return animesh ? .riggedAnimesh : .riggedAttachment
    }

    /// Progressive-streaming priority from the unified build:
    /// `progressive && (owner == self || dist < skinDistance)`
    /// — strict `<`, self attachments always prioritised, an
    /// Animesh (no owner) only by distance. The distance
    /// constant stays the renderer's (Android
    /// `AVATAR_SKIN_DISTANCE`); it is a parameter, not copied.
    static func shouldPrioritizeRiggedMesh(
        progressiveStreaming: Bool,
        ownerAvatarLocalId: Int64?,
        selfLocalId: Int64?,
        distance: Float,
        skinDistance: Float
    ) -> Bool {
        progressiveStreaming
            && (ownerAvatarLocalId != nil && ownerAvatarLocalId == selfLocalId
                || distance < skinDistance)
    }

    /// GPU bone count recorded on the drawn object: the skin's
    /// joint count when GPU-skinned, else 0 (CPU path).
    static func riggedBoneCount(useGpuSkinning: Bool, jointCount: Int) -> Int {
        useGpuSkinning ? jointCount : 0
    }

    /// Per-frame reskin decision — the unified
    /// `reskinRiggedIfNeeded` guard shared by Filament and
    /// GLES after PR #112: missing pose state skips, a
    /// JellyDolled owner's rigged attachments skip (the GLES
    /// guard PR #112 added; Animesh has no JellyDoll), and a
    /// reskin happens only when the applied revision differs
    /// from the current pose revision.
    enum RiggedReskinDecision: Equatable {
        case skipMissingState
        case skipJellyDolled
        case upToDate
        case reskin(poseRevision: Int64)
    }

    func riggedReskinDecision(
        ownerLocalId: Int64,
        isAnimesh: Bool,
        appliedPoseRevision: Int64
    ) -> RiggedReskinDecision {
        let revision: Int64
        if isAnimesh {
            guard let state = animeshStates[ownerLocalId] else {
                return .skipMissingState
            }
            revision = state.poseRevision
        } else {
            guard let state = states[ownerLocalId] else {
                return .skipMissingState
            }
            if state.jellyDolled { return .skipJellyDolled }
            revision = state.poseRevision
        }
        return appliedPoseRevision == revision
            ? .upToDate
            : .reskin(poseRevision: revision)
    }

    /// Distance gate from `reskinRiggedIfWithinDistance`:
    /// squared distance to the camera against the GPU or CPU
    /// skinning limit, inclusive (`<=`) at the boundary.
    static func riggedReskinWithinDistance(
        dx: Float, dy: Float, dz: Float,
        isGpuSkinned: Bool,
        maxSkinDistanceSquared: Float,
        maxGpuSkinDistanceSquared: Float
    ) -> Bool {
        let limit = isGpuSkinned
            ? maxGpuSkinDistanceSquared : maxSkinDistanceSquared
        return dx * dx + dy * dy + dz * dz <= limit
    }
}

// MARK: - Settings UI (GraphicsSettingsSection.kt:392-466, D177-5)

/// The "3D Render Engine" section of the Settings
/// window's GRAPHICS tab — the macOS form of Android's
/// `GraphicsSettingsPanel` render-engine block
/// (`GraphicsSettingsSection.kt:392-466`: the "3D Render
/// Engine" title, the description, the radio rows, the
/// status surface).
///
/// macOS parameters, never a copy: the menu-bar Settings
/// window (menu bar, Cmd-,) is a `Form` in a tab, not a
/// phone screen — keyboard-first (Tab order, the Re-probe
/// button is a native focusable button, Escape closes the
/// window, standard macOS behaviour), no touch targets, no
/// safe areas, no sheets. The trunk's radio group becomes
/// one selected Metal row: with a single backend a Picker
/// would offer a choice that does not exist, so the row
/// states the fact and the caption says why. The status
/// surface keeps the trunk's shape (detected GPU + active
/// backend + fallback reason when degraded).
struct MacRenderBackendSettingsSections: View {
    var store: MacRenderBackendStore

    var body: some View {
        Section("3D Render Engine") {
            Text("Filament PBR on Metal — the only render backend on macOS. There is no OpenGL ES fallback: on a GPU below the Metal 3 feature set, Linkpoint runs Metal in degraded mode (no shadows, no glow, reduced draw distance) instead of failing to start.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MacRenderEngineBackend.metal.label)
                        .font(.body)
                    Text(MacRenderEngineBackend.metal.summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("Selected")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Metal (Filament) selected")
            }
            .help("The active 3D render backend. Metal is the only backend on macOS.")
            VStack(alignment: .leading, spacing: 2) {
                Text("Detected GPU: \(store.status.detectedMetalLabel) · Active: \(store.status.activeBackend.label)")
                    .font(.callout)
                    .fontWeight(.medium)
                if store.status.fallbackOccurred, let reason = store.status.fallbackReason, !reason.isEmpty {
                    Text(reason)
                        .font(.callout)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(store.status.fallbackOccurred ? Color.orange.opacity(0.12) : Color.secondary.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(store.status.fallbackOccurred ? Color.orange.opacity(0.45) : Color.secondary.opacity(0.55), lineWidth: 1))
            .accessibilityLabel(store.status.fallbackOccurred
                ? "Render backend status: degraded mode. \(store.status.fallbackReason ?? "")"
                : "Render backend status: \(store.status.detectedMetalLabel), active Metal, full profile.")
            Button("Re-probe Metal device") {
                store.refreshProbe()
            }
            .help("Re-read the Mac's Metal device and re-evaluate the degraded-mode decision — for example after plugging in an eGPU.")
        }
    }
}

// MARK: - Degraded-mode banner (WorldScreen.kt:887-961, D177-4)

/// The dismissible degraded-mode banner — the macOS form of
/// Android's in-viewport Filament → OpenGL ES fallback
/// notice (`WorldScreen.kt:887-961`). It rides in the
/// session window (the scaffold's world container, keyed by
/// backend — D177-4) until the world view exists to host it
/// in-viewport. The trunk's "Graphics Settings" button
/// becomes a `SettingsLink`: macOS opens the Settings
/// window but cannot deep-link to the Graphics tab, so the
/// user picks the tab — the difference is stated, not
/// hidden. Dismiss clears only the notice, never the
/// degraded status.
struct MacRenderFallbackBanner: View {
    var store: MacRenderBackendStore

    var body: some View {
        if store.status.showFallbackBanner {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Metal running in degraded mode")
                        .font(.callout)
                        .fontWeight(.semibold)
                    Text(store.status.fallbackReason
                         ?? "Running on Metal in degraded mode (\(store.status.detectedMetalLabel)).")
                        .font(.callout)
                }
                Spacer()
                SettingsLink {
                    Text("Graphics Settings")
                }
                .help("Open Settings — pick the Graphics tab to see the render engine status.")
                Button("Dismiss") {
                    store.dismissFallbackNotice()
                }
                .help("Dismiss this notice. The 3D view stays in degraded mode.")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.orange.opacity(0.12))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.orange.opacity(0.55), lineWidth: 1))
            .accessibilityLabel("Metal running in degraded mode. \(store.status.fallbackReason ?? "")")
        }
    }
}

// MARK: - Mirror cycle 427 (macOS): renderer crash-safety (Android e2584fd5 sub-chunk B)
//
// Translation, not copy: no Filament Engine/MaterialInstance or
// world view exists in this shell yet, so these are the exact
// Android policies as pure Swift contracts the Metal renderer
// wires into when it lands. Apple proof pending (no Xcode here).

enum MacRendererSafety427 {
    // Issue #71: a refused material-instance destroy (still bound
    // to a renderable the active-set scan missed) must not crash
    // the frame. The item stays retired and is retried on the
    // next reclaim pass; tracking purge (onRemoveRetired) runs
    // only for items actually leaving retirement. Handle 0 =
    // already destroyed natively: purge without double-destroy,
    // and (as Android) not counted in the reclaimed total.
    // Returns the count actually destroyed this pass.
    static func reclaimUnusedRetired<T>(
        retired: inout [T],
        activeNativeObjects: Set<Int64>,
        nativeObjectOf: (T) -> Int64,
        onRemoveRetired: (T) -> Void = { _ in },
        onDestroy: (T) -> Bool
    ) -> Int {
        if retired.isEmpty { return 0 }
        var reclaimed = 0
        var kept: [T] = []
        kept.reserveCapacity(retired.count)
        for item in retired {
            let handle = nativeObjectOf(item)
            if handle == 0 {
                onRemoveRetired(item)
            } else if !activeNativeObjects.contains(handle) {
                if onDestroy(item) {
                    onRemoveRetired(item)
                    reclaimed += 1
                } else {
                    kept.append(item) // refused: retry later pass
                }
            } else {
                kept.append(item) // still bound to a live primitive
            }
        }
        retired = kept
        return reclaimed
    }

    // Log-once latch for the refused-destroy warning (Android
    // loggedRetiredDestroyRefusal): first refusal logs, later
    // refusals stay silent so a stuck instance cannot spam.
    struct RefusedDestroyLogLatch {
        private(set) var logged = false
        mutating func shouldLogRefusal() -> Bool {
            if logged { return false }
            logged = true
            return true
        }
    }

    struct Vec3: Equatable {
        var x: Float; var y: Float; var z: Float
        static func - (a: Vec3, b: Vec3) -> Vec3 {
            Vec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
        }
    }

    struct Quat: Equatable {
        var x: Float; var y: Float; var z: Float; var w: Float
        static let identity = Quat(x: 0, y: 0, z: 0, w: 1)
        var conjugate: Quat { Quat(x: -x, y: -y, z: -z, w: w) }
        // Unit-quaternion rotation (Android Quat.rotate).
        func rotate(_ v: Vec3) -> Vec3 {
            let cx = y * v.z - z * v.y + w * v.x
            let cy = z * v.x - x * v.z + w * v.y
            let cz = x * v.y - y * v.x + w * v.z
            return Vec3(
                x: v.x + 2 * (y * cz - z * cy),
                y: v.y + 2 * (z * cx - x * cz),
                z: v.z + 2 * (x * cy - y * cx))
        }
    }

    // Issue #51: an all-alpha-blend object (glass sheet) whose
    // oriented bounds contain the camera renders as a uniform
    // tint over the whole viewport; hide it while the camera is
    // inside, restore on exit. Opaque rooms and
    // avatars/attachments are never hidden. Shader paths must
    // be non-empty, all "prim_blend"/"hidden", at least one
    // "prim_blend". Near margin defaults to Android's 0.05 m.
    // Per-window on macOS: each session window evaluates its
    // own camera eye; hide state is per drawn object per window.
    static func cameraInsideAlphaShouldHide(
        shaderPaths: [String],
        isAvatarOrAttachment: Bool,
        eye: Vec3,
        center: Vec3,
        halfExtents: Vec3,
        worldRot: Quat,
        nearMargin: Float = 0.05
    ) -> Bool {
        if isAvatarOrAttachment { return false }
        if shaderPaths.isEmpty { return false }
        if !shaderPaths.allSatisfy({ $0 == "prim_blend" || $0 == "hidden" }) {
            return false
        }
        if !shaderPaths.contains("prim_blend") { return false }
        let local = worldRot.conjugate.rotate(eye - center)
        return abs(local.x) <= halfExtents.x + nearMargin
            && abs(local.y) <= halfExtents.y + nearMargin
            && abs(local.z) <= halfExtents.z + nearMargin
    }

    // Hide/restore transition for one drawn object (Android
    // hiddenByCameraInsideAlpha): act only on a change, so the
    // scene graph is touched once per enter/exit, not per frame.
    enum AlphaVisibilityAction: Equatable {
        case none, hide, restore
    }
    static func alphaVisibilityAction(
        currentlyHidden: Bool, shouldHide: Bool
    ) -> AlphaVisibilityAction {
        if shouldHide == currentlyHidden { return .none }
        return shouldHide ? .hide : .restore
    }

    // Issues #37/#44/#50: effective VRAM budget = the user's
    // setting clamped to 64...1024 MB and to at most 40% of the
    // memory basis (floor 64 MB), exact Android integer math:
    // heapCapMb = basisBytes / 1048576 * 2 / 5.
    // macOS translation: there is no Java heap. On Apple-silicon
    // unified memory the basis is physical memory (the pools and
    // GPU share it); on discrete-GPU Intel Macs the caller
    // should pass the Metal device's
    // recommendedMaxWorkingSetSize instead, since physical RAM
    // overstates VRAM there. The 1024 MB ceiling still binds
    // first on any modern Mac, so this cap only bites when the
    // basis is under ~2.5 GB — exactly Android's small-heap case.
    static func effectiveVramBudgetMb(
        requestedMb: Int, memoryBasisBytes: Int64
    ) -> Int {
        let capMb = memoryBasisBytes / (1024 * 1024) * 2 / 5
        let clamped = min(max(requestedMb, 64), 1024)
        return min(clamped, Int(max(capMb, 64)))
    }
}

enum MacRendererSafety427TestVectors {
    static func run() -> [String] {
        typealias S = MacRendererSafety427
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        // #71 refused destroy: kept retired, tracking intact,
        // destroyed on the next pass once detached.
        var retired = ["inUse", "free"]
        var removed: [String] = []
        let handles: [String: Int64] = ["inUse": 0xABCD_0001, "free": 0xABCD_0002]
        let first = S.reclaimUnusedRetired(
            retired: &retired, activeNativeObjects: [],
            nativeObjectOf: { handles[$0] ?? 0 },
            onRemoveRetired: { removed.append($0) },
            onDestroy: { $0 != "inUse" })
        check("refusedKept", first == 1 && retired == ["inUse"]
              && removed == ["free"])
        let second = S.reclaimUnusedRetired(
            retired: &retired, activeNativeObjects: [],
            nativeObjectOf: { handles[$0] ?? 0 },
            onDestroy: { _ in true })
        check("refusedRetry", second == 1 && retired.isEmpty)
        // Still-active handle and handle 0 (already destroyed).
        var mixed = ["bound", "stale", "free"]
        var mixedRemoved: [String] = []
        let mh: [String: Int64] = ["bound": 0x1234, "stale": 0, "free": 0x99]
        let mixedCount = S.reclaimUnusedRetired(
            retired: &mixed, activeNativeObjects: [0x1234],
            nativeObjectOf: { mh[$0] ?? 0 },
            onRemoveRetired: { mixedRemoved.append($0) },
            onDestroy: { _ in true })
        check("activeAndStale", mixedCount == 1 && mixed == ["bound"]
              && mixedRemoved == ["stale", "free"])
        var empty: [String] = []
        check("emptyRetired", S.reclaimUnusedRetired(
            retired: &empty, activeNativeObjects: [],
            nativeObjectOf: { _ in 1 }, onDestroy: { _ in true }) == 0)
        var latch = S.RefusedDestroyLogLatch()
        check("logOnce", latch.shouldLogRefusal()
              && !latch.shouldLogRefusal() && latch.logged)
        // #51 camera-inside-alpha, Android test geometry.
        let eye = S.Vec3(x: 128, y: 128, z: 30)
        let half = S.Vec3(x: 0.05, y: 11, z: 17.5)
        check("glassHides", S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_blend", "prim_blend"],
            isAvatarOrAttachment: false, eye: eye, center: eye,
            halfExtents: half, worldRot: .identity))
        check("blendHiddenMixHides", S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_blend", "hidden"],
            isAvatarOrAttachment: false, eye: eye, center: eye,
            halfExtents: half, worldRot: .identity))
        check("opaqueStays", !S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_lit"], isAvatarOrAttachment: false,
            eye: eye, center: eye, halfExtents: half,
            worldRot: .identity))
        check("mixedStays", !S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_blend", "prim_lit"],
            isAvatarOrAttachment: false, eye: eye, center: eye,
            halfExtents: half, worldRot: .identity))
        check("avatarStays", !S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_blend"], isAvatarOrAttachment: true,
            eye: eye, center: eye, halfExtents: half,
            worldRot: .identity))
        check("outsideStays", !S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_blend"], isAvatarOrAttachment: false,
            eye: S.Vec3(x: 100, y: 128, z: 30), center: eye,
            halfExtents: half, worldRot: .identity))
        check("emptyPathsStay", !S.cameraInsideAlphaShouldHide(
            shaderPaths: [], isAvatarOrAttachment: false,
            eye: eye, center: eye, halfExtents: half,
            worldRot: .identity))
        check("allHiddenStays", !S.cameraInsideAlphaShouldHide(
            shaderPaths: ["hidden", "hidden"],
            isAvatarOrAttachment: false, eye: eye, center: eye,
            halfExtents: half, worldRot: .identity))
        // Rotated bounds: 90-degree Z rotation swaps x/y extent;
        // eye offset along world Y is inside only when rotated.
        let s = Float(0.70710678)
        let rotZ90 = S.Quat(x: 0, y: 0, z: s, w: s)
        check("rotatedInside", S.cameraInsideAlphaShouldHide(
            shaderPaths: ["prim_blend"], isAvatarOrAttachment: false,
            eye: S.Vec3(x: 128, y: 138, z: 30), center: eye,
            halfExtents: S.Vec3(x: 11, y: 0.05, z: 17.5),
            worldRot: rotZ90))
        check("alphaTransitions",
              S.alphaVisibilityAction(currentlyHidden: false, shouldHide: true) == .hide
              && S.alphaVisibilityAction(currentlyHidden: true, shouldHide: false) == .restore
              && S.alphaVisibilityAction(currentlyHidden: true, shouldHide: true) == .none
              && S.alphaVisibilityAction(currentlyHidden: false, shouldHide: false) == .none)
        // VRAM cap: Android SharedRenderResourcePoolTest pins.
        let mb: Int64 = 1024 * 1024
        check("vramSmallBasis", S.effectiveVramBudgetMb(
            requestedMb: 256, memoryBasisBytes: 256 * mb) == 102)
        check("vramRoomy", S.effectiveVramBudgetMb(
            requestedMb: 256, memoryBasisBytes: 1024 * mb) == 256)
        check("vramFloor", S.effectiveVramBudgetMb(
            requestedMb: 64, memoryBasisBytes: 128 * mb) == 64)
        check("vramCeiling", S.effectiveVramBudgetMb(
            requestedMb: 4096, memoryBasisBytes: 8192 * mb) == 1024)
        check("vramUnified16GB", S.effectiveVramBudgetMb(
            requestedMb: 256, memoryBasisBytes: 16384 * mb) == 256)
        return failures
    }
}


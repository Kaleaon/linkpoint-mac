import Foundation

// MARK: - Single viewport shell, live graphics settings,
// version-gated scene ingest, LOD histogram (mirror cycle 604)
//
// Origin: Linkpoint-Apple PR #208, merge 887d1fcf (parents
// d341522e + 8e1e6247; core commit bdfd96d5), the newest
// substantive landing in b027cb3a..887d1fcf (68 commits, PRs
// #167/#187/#195/#211/#208). #208 consolidates the iOS viewport
// shells: WorldViewportView, FilamentMetalView and
// FilamentMetalRenderEngine are deleted, WorldViewportHostView +
// FilamentWorldRenderEngine (Filament 1.81, Metal) become the one
// live pipeline, WorldRenderEngine gains
// applyGraphicsSettings(_:) (live SSAO/SSR/AA/shadows/glow/draw
// distance, clamped, no engine recreation), SessionBridge
// ingests scene objects into the SceneStore only when
// scene.version changes and reconciles kills as
// previous-minus-incoming local IDs (reset to -1/empty on
// disconnect and region change), and RenderingSettingsStore
// gains a pure LOD histogram (nil before any objects or
// diagnostics, HUD excluded, beyond draw distance excluded,
// MeshLod detail buckets 0/1/2/3) plus a selected-object
// readout (tan = factor * radius / distance).
//
// macOS state before this cycle: MacMeshLod (cycle 13) resolves
// detail, LodDebugOverlay/LodSettings exist, but no single-shell
// registry, no in-place graphics-settings contract, no
// version-gated ingest/kill reconciliation and no histogram
// contract existed. This file is that pure contract; live
// wiring is G-604-mac-1. UNVERIFIED-ON-APPLE.
//
// Defects in the origin NOT copied:
//   * refreshLodDebugSnapshot's body is `#if canImport(UIKit)`
//     gated — translated literally it would be a silent no-op
//     on macOS. Here the histogram/readout are platform-neutral
//     value computations; the macOS host calls them directly.
//   * The histogram passes lodFactor unfloored while the
//     selected readout floors it at MeshLod.minLodFactor, so
//     the two can disagree on the same object. Here one floored
//     factor (MacMeshLod.minimumLodFactor) feeds both.
//   * Ingest invents identity: `fullId ?? UUID()` mints a fresh
//     UUID for objects whose full ID is unknown, so identity
//     churns every ingest. Here a missing full ID stays nil;
//     reconciliation keys on local ID only.
//   * A non-finite distance slips the `distance > maxDistance`
//     test (NaN compares false) and lands in a bucket. Here
//     non-finite distance/radius objects are excluded and
//     counted separately, never bucketed.
//   * applyGraphicsSettings stores the clamped snapshot even on
//     a destroyed engine (super runs before the isDestroyed
//     guard). Here applying to a torn-down window is refused
//     whole and changes nothing.
//   * The default camera eye (128, 128, 25) is hard-coded
//     region-centre state. Here the eye is an explicit input
//     per window; there is no implicit centre.
//
// macOS parameters, distinct from iOS (translation, never a
// copy): multi-window resizable desktop — one engine slot per
// window, each with its own graphics snapshot, ingest tracker,
// camera eye and selection; attaching a second shell to a
// window returns the existing engine instead of stacking a
// duplicate viewport, and windows never share or clear each
// other's state. Mouse + keyboard: selection is by click or
// keyboard focus in that window; the LOD readout belongs in a
// View-menu-toggleable debug overlay in the same window, not a
// touch sheet. Menu bar: graphics changes apply live from the
// Settings pane / View menu without relog or engine recreation.
// Sandbox/entitlements: no new entitlement, no file access —
// settings persistence stays with the existing store. Filament
// on Metal over the base macosArm64/macosX64 frameworks.

enum MacViewportConsolidation604 {
    // MARK: Live graphics settings

    enum SsaoQuality: Equatable {
        case off, low, medium, high
    }

    enum AntiAliasingMode: Equatable {
        case none, fxaa, taa, msaa4x
    }

    /// Live quality snapshot applied in place (origin:
    /// GraphicsQualitySnapshot). Only the fields #208 drives on
    /// the Filament pipeline are carried.
    struct GraphicsSettings: Equatable {
        var ssaoQuality: SsaoQuality = .medium
        var ssrEnabled: Bool = false
        var antiAliasingMode: AntiAliasingMode = .fxaa
        var glowOn: Bool = false
        var shadowDetail: Int = 1
        var drawDistanceMeters: Double = 192
        var dynamicResolutionEnabled: Bool = true

        /// Clamp what the origin clamps, refuse the rest by
        /// keeping the previous draw distance: a non-finite or
        /// non-positive draw distance never reaches the engine.
        func clamped(previous: GraphicsSettings) -> GraphicsSettings {
            var out = self
            out.shadowDetail = max(0, shadowDetail)
            if !drawDistanceMeters.isFinite || drawDistanceMeters <= 0 {
                out.drawDistanceMeters = previous.drawDistanceMeters
            }
            return out
        }

        var shadowingEnabled: Bool { shadowDetail > 0 }
    }

    // MARK: One engine per window

    struct WindowEngine: Equatable {
        let engineId: Int
        var settings: GraphicsSettings
    }

    /// Registry enforcing the consolidated single shell: a
    /// window has at most one live engine; a second attach
    /// (the deleted duplicate shells' shape) returns the
    /// existing engine unchanged.
    struct EngineRegistry: Equatable {
        private(set) var engines: [Int: WindowEngine] = [:]
        private var nextEngineId = 1

        /// Returns the window's engine id, creating the engine
        /// only if the window has none.
        mutating func attach(windowId: Int) -> Int {
            if let existing = engines[windowId] {
                return existing.engineId
            }
            let id = nextEngineId
            nextEngineId += 1
            engines[windowId] = WindowEngine(
                engineId: id, settings: GraphicsSettings())
            return id
        }

        /// Apply live settings in place: same engine id, no
        /// recreation. False (and no change) for a window with
        /// no live engine — torn down or never attached.
        @discardableResult
        mutating func applyGraphicsSettings(
            windowId: Int, _ snapshot: GraphicsSettings
        ) -> Bool {
            guard var engine = engines[windowId] else { return false }
            engine.settings = snapshot.clamped(previous: engine.settings)
            engines[windowId] = engine
            return true
        }

        mutating func teardown(windowId: Int) {
            engines[windowId] = nil
        }

        func engine(windowId: Int) -> WindowEngine? {
            engines[windowId]
        }
    }

    // MARK: Version-gated scene ingest

    struct SceneObjectRef: Equatable {
        var localId: Int64
        /// Nil when unknown — never an invented UUID.
        var fullId: String?
        var isHud: Bool
        /// Mirror cycle 614 (Apple PR #216): avatars
        /// excluded from mesh LOD histogram too.
        var isAvatar: Bool = false
        var distanceMeters: Double
        var radiusMeters: Double
    }

    enum IngestOutcome: Equatable {
        case skippedSameVersion
        case applied(killedLocalIds: [Int64])
    }

    /// Per-window ingest reconciliation (origin: SessionBridge
    /// lastIngestedSceneVersion / lastIngestedSceneLocalIds).
    struct SceneIngestTracker: Equatable {
        private(set) var lastVersion: Int64 = -1
        private(set) var lastLocalIds: Set<Int64> = []

        mutating func ingest(
            version: Int64, objects: [SceneObjectRef]
        ) -> IngestOutcome {
            guard version != lastVersion else {
                return .skippedSameVersion
            }
            let incoming = Set(objects.map { $0.localId })
            let killed = lastLocalIds.subtracting(incoming).sorted()
            lastLocalIds = incoming
            lastVersion = version
            return .applied(killedLocalIds: killed)
        }

        /// Disconnect / region change (origin resets both).
        mutating func reset() {
            lastVersion = -1
            lastLocalIds = []
        }
    }

    // MARK: LOD histogram + selected readout

    struct LodHistogram: Equatable {
        var lowest = 0
        var low = 0
        var medium = 0
        var high = 0
        /// Non-finite distance/radius: excluded, never bucketed.
        var excludedNonFinite = 0
        var total: Int { lowest + low + medium + high }
    }

    /// Nil before any scene objects or diagnostics have arrived
    /// (the origin's honest gate). HUD objects and objects
    /// beyond draw distance are excluded; exactly at draw
    /// distance is included (origin: `distance > maxDistance`
    /// skips). Detail via MacMeshLod with one floored factor.
    static func lodHistogram(
        objects: [SceneObjectRef],
        hasDiagnostics: Bool,
        drawDistanceMeters: Double,
        lodFactor: Float
    ) -> LodHistogram? {
        guard !objects.isEmpty || hasDiagnostics else { return nil }
        let factor = max(lodFactor, MacMeshLod.minimumLodFactor)
        var counts = LodHistogram()
        for obj in objects {
            if obj.isHud || obj.isAvatar { continue }
            guard obj.distanceMeters.isFinite,
                  obj.radiusMeters.isFinite else {
                counts.excludedNonFinite += 1
                continue
            }
            if obj.distanceMeters > drawDistanceMeters { continue }
            switch MacMeshLod.selectDetail(
                distance: Float(obj.distanceMeters),
                radius: Float(obj.radiusMeters),
                lodFactor: factor) {
            case 0: counts.lowest += 1
            case 1: counts.low += 1
            case 2: counts.medium += 1
            default: counts.high += 1
            }
        }
        return counts
    }

    struct SelectedReadout: Equatable {
        var localId: Int64
        var detail: Int
        var distanceMeters: Double
        /// (flooredFactor * radius) / distance; nil at zero or
        /// non-finite distance (origin's guard).
        var tan: Double?
        var lodFactor: Float
    }

    static func selectedReadout(
        object: SceneObjectRef, lodFactor: Float
    ) -> SelectedReadout {
        let factor = max(lodFactor, MacMeshLod.minimumLodFactor)
        let tan: Double?
        if object.distanceMeters > 0, object.distanceMeters.isFinite,
           object.radiusMeters.isFinite {
            tan = Double(factor) * object.radiusMeters
                / object.distanceMeters
        } else {
            tan = nil
        }
        return SelectedReadout(
            localId: object.localId,
            detail: MacMeshLod.selectDetail(
                distance: Float(object.distanceMeters),
                radius: Float(object.radiusMeters),
                lodFactor: factor),
            distanceMeters: object.distanceMeters,
            tan: tan,
            lodFactor: factor)
    }
}

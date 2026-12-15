import Foundation

// Mirror cycle 597 (macOS): PlanetRenderer device-tier budgets,
// memory-trim hooks, 30 FPS pacing and fail-fast pre-flight,
// translated from Android PR #798 (merge 1aebebab, head 2779b6c8)
// into macOS parameters. Policy only — no live PlanetRenderer
// consumes this yet (tree search at mac 46cbb888: no planet
// renderer budget contract; wiring is G-597-mac-1).
// UNVERIFIED-ON-APPLE: no Xcode on this VM.
//
// Origin semantics mirrored:
//  * A render profile resolved from device tier, power-saver and
//    thermal state: cubesphere mesh 24/16 constrained vs 48/32
//    standard/high (5,484 vs 20,940 vertices), FXAA/TAA/temporal
//    dithering off and MSAA forced to 1 when constrained or
//    thermally throttled, post-processing stays on.
//  * Dynamic resolution: constrained min 0.60 / max 1.00,
//    pre-throttle max 0.90, throttled and power-saver 0.50-0.72,
//    otherwise min 0.70 / max 1.00 (credited:
//    GraphicsQualitySettings dynamic-resolution + pacing gates,
//    MacThermalHeadroom509 tiers — neither had a planet profile).
//  * 30 FPS pacing cap under constrained tier, Low Power Mode,
//    throttled thermal state or a hidden window, using the
//    credited 33,333,333 ns interval minus 2 ms tolerance.
//  * A lightweight trim contract shared by the Second Life
//    renderer and the Worlds planet renderer, coalesced per
//    renderer, drained on the next frame while running or
//    immediately (with flush-and-wait) while stopped, and never
//    after destroy. SL-only GPU invalidation never reaches the
//    planet renderer, keeping Worlds decoupled from SL.
//  * Fail-fast pre-flight BEFORE native graphics init, preserving
//    the fallback reason, with the Leave control always working.
//
// macOS translation (never an Android/iOS copy):
//  * No GLES/Vulkan probe: Filament runs on Metal. Pre-flight is
//    Metal-device availability plus any recorded Filament init
//    failure. Unsupported means do not initialise native
//    graphics, do not construct a renderer, show the notice in
//    that window, and keep Leave (menu item + Cmd-W) working.
//  * No Android PiP / onTrimMemory: the pacing input is window
//    occlusion/miniaturisation (NSWindow occlusionState), and
//    trim signals arrive from DispatchSource memory pressure
//    (credited MacMemoryPressure) plus Low Power Mode changes.
//  * Multi-window desktop: the trim registry is keyed by window,
//    so a planet window and an SL window coexist and neither
//    registration clobbers the other. Menu bar surface:
//    View > Planet Quality shows the resolved profile label;
//    no destructive shortcut, no entitlement, no file access.
//
// Defects in the origin deliberately NOT copied:
//  * The PR text claimed GLES 2.0 skips renderer construction and
//    shows a localized notice, but the diff still constructed a
//    fallback renderer and touched no string catalogs. Here the
//    unsupported decision is explicit and total.
//  * resolveRenderProfile's mesh resolution ignored quality and
//    battery saver while resolveMeshResolution honoured them, so
//    profile and built mesh could disagree. One unified resolver.
//  * The single weak registry slot meant registering the planet
//    renderer clobbered the SL engine (and vice versa). Keyed
//    per window here; unregister removes only its own entry.
//  * A live profile change silently implied a new mesh resolution
//    that was never rebuilt. remeshPlan makes rebuild explicit
//    and defers it while the window is occluded.
//  * Pacing reused a parameter named batterySaverEnabled for any
//    cap reason. The cap reason set is explicit here.

enum MacPlanetDeviceTier597: Equatable {
    case constrained
    case standard
    case highEnd
}

enum MacPlanetThermalTier597: Equatable {
    case normal
    case preThrottle
    case throttled
}

enum MacPlanetMeshQuality597: Equatable {
    case low
    case lowMid
    case standard
}

enum MacPlanetCapReason597: Equatable, Hashable {
    case constrainedTier
    case lowPowerMode
    case thermalThrottled
    case windowOccluded
}

struct MacPlanetRenderProfile597: Equatable {
    var deviceTier: MacPlanetDeviceTier597
    var terrainResolution: Int
    var seaResolution: Int
    var vertexCount: Int
    var dynamicResolutionEnabled: Bool
    var minScale: Double
    var maxScale: Double
    var highQualityUpscaling: Bool
    var postProcessingEnabled: Bool
    var fxaaEnabled: Bool
    var taaEnabled: Bool
    var temporalDitheringEnabled: Bool
    /// 1 forces MSAA off; nil passes the quality setting through.
    var msaaSampleCap: Int?
    var capReasons: Set<MacPlanetCapReason597>
    var capTo30Fps: Bool { !capReasons.isEmpty }
    var menuLabel: String {
        capTo30Fps ? "Planet Quality: Reduced (30 FPS cap)"
            : "Planet Quality: Full"
    }
}

enum MacPlanetRendererBudget597 {
    static let constrainedTerrainResolution = 24
    static let constrainedSeaResolution = 16
    static let lowMidTerrainResolution = 36
    static let lowMidSeaResolution = 24
    static let fullTerrainResolution = 48
    static let fullSeaResolution = 32
    static let constrainedMinScale = 0.60
    static let defaultMinScale = 0.70
    static let preThrottleMaxScale = 0.90
    static let protectMinScale = 0.50
    static let protectMaxScale = 0.72
    static let frameIntervalNs: Int64 = 1_000_000_000 / 30
    static let frameToleranceNs: Int64 = 2_000_000

    /// Cubesphere vertices: 6 faces of (resolution + 1)^2.
    static func vertexCount(terrain: Int, sea: Int) -> Int {
        6 * (terrain + 1) * (terrain + 1)
            + 6 * (sea + 1) * (sea + 1)
    }

    /// The one unified mesh resolver (origin defect fixed):
    /// constrained tier, Low quality or Low Power Mode all force
    /// 24/16; Low-Mid 36/24; otherwise 48/32. Collision math
    /// (heightAt) is untouched by mesh density.
    static func meshResolution(
        deviceTier: MacPlanetDeviceTier597,
        quality: MacPlanetMeshQuality597,
        lowPowerMode: Bool
    ) -> (terrain: Int, sea: Int) {
        if deviceTier == .constrained || quality == .low || lowPowerMode {
            return (constrainedTerrainResolution,
                    constrainedSeaResolution)
        }
        if quality == .lowMid {
            return (lowMidTerrainResolution, lowMidSeaResolution)
        }
        return (fullTerrainResolution, fullSeaResolution)
    }

    static func resolveProfile(
        deviceTier: MacPlanetDeviceTier597,
        quality: MacPlanetMeshQuality597 = .standard,
        lowPowerMode: Bool = false,
        thermalTier: MacPlanetThermalTier597 = .normal,
        windowOccluded: Bool = false,
        dynamicResolutionEnabled: Bool = true
    ) -> MacPlanetRenderProfile597 {
        let mesh = meshResolution(deviceTier: deviceTier,
                                  quality: quality,
                                  lowPowerMode: lowPowerMode)
        let reducedQuality = deviceTier == .constrained
            || thermalTier == .throttled
        var reasons: Set<MacPlanetCapReason597> = []
        if deviceTier == .constrained { reasons.insert(.constrainedTier) }
        if lowPowerMode { reasons.insert(.lowPowerMode) }
        if thermalTier == .throttled { reasons.insert(.thermalThrottled) }
        if windowOccluded { reasons.insert(.windowOccluded) }

        let minScale: Double
        let maxScale: Double
        let dynEnabled: Bool
        let highQuality: Bool
        if thermalTier == .throttled || lowPowerMode {
            minScale = protectMinScale
            maxScale = protectMaxScale
            dynEnabled = true
            highQuality = false
        } else if thermalTier == .preThrottle {
            minScale = defaultMinScale
            maxScale = preThrottleMaxScale
            dynEnabled = true
            highQuality = true
        } else if deviceTier == .constrained {
            minScale = constrainedMinScale
            maxScale = 1.0
            dynEnabled = dynamicResolutionEnabled
            highQuality = true
        } else {
            minScale = defaultMinScale
            maxScale = 1.0
            dynEnabled = dynamicResolutionEnabled
            highQuality = true
        }

        return MacPlanetRenderProfile597(
            deviceTier: deviceTier,
            terrainResolution: mesh.terrain,
            seaResolution: mesh.sea,
            vertexCount: vertexCount(terrain: mesh.terrain,
                                     sea: mesh.sea),
            dynamicResolutionEnabled: dynEnabled,
            minScale: minScale,
            maxScale: maxScale,
            highQualityUpscaling: highQuality,
            postProcessingEnabled: true,
            fxaaEnabled: !reducedQuality,
            taaEnabled: !reducedQuality,
            temporalDitheringEnabled: !reducedQuality,
            msaaSampleCap: reducedQuality ? 1 : nil,
            capReasons: reasons)
    }

    /// 30 FPS pacing gate: first frame and clock regression
    /// always render; capped frames render once the interval
    /// (minus tolerance) has elapsed.
    static func shouldRenderFrame(
        frameTimeNs: Int64,
        lastRenderedFrameNs: Int64?,
        capTo30Fps: Bool
    ) -> Bool {
        if !capTo30Fps { return true }
        guard let last = lastRenderedFrameNs else { return true }
        if frameTimeNs < last { return true }
        return frameTimeNs - last
            >= frameIntervalNs - frameToleranceNs
    }

    enum RemeshPlan: Equatable {
        case none
        case rebuildNow
        case rebuildWhenWindowVisible
    }

    /// A profile whose mesh differs from the built mesh needs an
    /// explicit rebuild; never pretend the live mesh changed.
    static func remeshPlan(
        builtTerrain: Int, builtSea: Int,
        profile: MacPlanetRenderProfile597,
        windowOccluded: Bool
    ) -> RemeshPlan {
        if builtTerrain == profile.terrainResolution
            && builtSea == profile.seaResolution {
            return .none
        }
        return windowOccluded ? .rebuildWhenWindowVisible
            : .rebuildNow
    }
}

// MARK: - Pre-flight (Metal, fail fast, Leave always works)

enum MacPlanetPreFlight597: Equatable {
    case supported
    case metalUnavailable
    case filamentInitFailed(reason: String)

    var mayInitialiseNativeGraphics: Bool { self == .supported }
    var mayConstructRenderer: Bool { self == .supported }
    var leaveControlEnabled: Bool { true }
    var notice: String? {
        switch self {
        case .supported: return nil
        case .metalUnavailable:
            return "Planet rendering requires a Metal-capable GPU."
        case .filamentInitFailed(let reason):
            return "Planet renderer failed to start: \(reason)"
        }
    }
}

func macPlanetPreFlight597(
    metalDeviceAvailable: Bool,
    filamentInitError: String?
) -> MacPlanetPreFlight597 {
    if let filamentInitError, !filamentInitError.isEmpty {
        return .filamentInitFailed(reason: filamentInitError)
    }
    return metalDeviceAvailable ? .supported : .metalUnavailable
}

// MARK: - Per-window trim registry

enum MacRenderTrimTier597: Int, Comparable, Equatable {
    case normal = 0
    case moderate = 1
    case aggressive = 2

    static func < (lhs: MacRenderTrimTier597,
                   rhs: MacRenderTrimTier597) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
    var isAggressive: Bool { self == .aggressive }
}

enum MacRenderKind597: Equatable {
    case planet
    case secondLife
}

enum MacTrimDrainPlan597: Equatable {
    case none
    case drainOnNextFrame(tier: MacRenderTrimTier597)
    case drainNowWithFlush(tier: MacRenderTrimTier597)
    case droppedAfterDestroy
}

/// Keyed by window so planet and SL windows coexist (origin
/// single-slot clobber fixed). Trim requests coalesce to the
/// highest pending tier per window.
struct MacRenderTrimRegistry597 {
    private struct Entry {
        var kind: MacRenderKind597
        var pending: MacRenderTrimTier597?
        var started: Bool
        var destroyed: Bool
    }
    private var entries: [String: Entry] = [:]

    mutating func register(windowID: String, kind: MacRenderKind597) {
        entries[windowID] = Entry(kind: kind, pending: nil,
                                  started: false, destroyed: false)
    }

    /// Removes only this window's entry; returns whether one was
    /// present. Other windows are never touched.
    @discardableResult
    mutating func unregister(windowID: String) -> Bool {
        entries.removeValue(forKey: windowID) != nil
    }

    mutating func setStarted(windowID: String, started: Bool) {
        entries[windowID]?.started = started
    }

    /// Destroy cancels any pending trim for that window.
    mutating func destroy(windowID: String) {
        entries[windowID]?.destroyed = true
        entries[windowID]?.pending = nil
    }

    /// Records a coalesced trim request; returns the number of
    /// live windows it reached (destroyed windows never count).
    @discardableResult
    mutating func dispatchTrim(tier: MacRenderTrimTier597) -> Int {
        var reached = 0
        for id in Array(entries.keys) {
            guard var entry = entries[id], !entry.destroyed else {
                continue
            }
            entry.pending = max(entry.pending ?? tier, tier)
            entries[id] = entry
            reached += 1
        }
        return reached
    }

    /// SL-only GPU invalidation: planet windows are skipped, so
    /// Worlds stays decoupled from SL caches and credentials.
    func invalidateGpuCachesWindowIDs() -> [String] {
        entries.filter { $0.value.kind == .secondLife
            && !$0.value.destroyed }.map { $0.key }.sorted()
    }

    /// Consumes the pending trim for a window and says how the
    /// host must drain it. Stopped windows flush-and-wait.
    mutating func drainPlan(windowID: String) -> MacTrimDrainPlan597 {
        guard var entry = entries[windowID] else { return .none }
        if entry.destroyed { return .droppedAfterDestroy }
        guard let tier = entry.pending else { return .none }
        entry.pending = nil
        entries[windowID] = entry
        return entry.started ? .drainOnNextFrame(tier: tier)
            : .drainNowWithFlush(tier: tier)
    }

    func pendingTier(windowID: String) -> MacRenderTrimTier597? {
        entries[windowID]?.pending
    }
}

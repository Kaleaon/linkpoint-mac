import Foundation

// Mirror cycle 471 (macOS): Android PR #295 merge
// fbc7976cd05bc816a5fb1b6bd09f411a126312a3 (head
// 3b31ef6e0d08d3e5273809a0c03c684da5be0313, base
// 1cf86c091fa79ee770cbce799b2a791463962d47, 11 files
// +1478/-286) — async material preloading and staged
// renderer initialization, translated to macOS desktop
// parameters (Swift/SwiftUI, Filament on Metal, multi-
// window resizable shell, menu bar, macOS sandbox file
// conventions). No iOS/Android shell code copied; the
// GLES shader-library half is expressed as a Metal
// pipeline warm-up budget, not GLSL programs.
//
// Credited, not duplicated: cycle-435 predictive texture
// preload (MacPredictiveTexturePreloader /
// MacBackgroundFramePrepWorker — texture candidates, a
// different preload than material payloads) and
// cycle-466 canonical material catalog
// (MacMaterialPrecompilePolicy466 — the 20 materials this
// cycle partitions 13 core / 7 optional).
//
// No live Filament/Metal world renderer exists in this
// shell yet, so this is the policy + state machine the
// renderer host drives, live-wired into
// MacRenderBackendStore (backend switch resets staging,
// the macOS form of Android's rapid-backend-switch
// cancellation). UNVERIFIED-ON-APPLE; Xcode proof pending.

/// Where a prepared payload's bytes came from. Android:
/// bundle asset, disk cache hit, or runtime `.mat`
/// compile (`MobileMaterialCompiler.PreparedMaterialPayload`).
public enum MacPreparedPayloadSource471: String, Equatable {
    case bundle
    case diskCache
    case compiled
}

/// Background-prepared material payload: bytes are read /
/// compiled off the main thread; only the Filament
/// `Material.Builder` step runs on the main (render)
/// thread. Byte count + elapsed time ride along for the
/// load record, as on Android.
public struct MacPreparedMaterialPayload471: Equatable {
    public let name: String
    public let byteCount: Int
    public let elapsedMs: Int64
    public let source: MacPreparedPayloadSource471

    public init(name: String, byteCount: Int,
                elapsedMs: Int64,
                source: MacPreparedPayloadSource471) {
        self.name = name
        self.byteCount = byteCount
        self.elapsedMs = elapsedMs
        self.source = source
    }

    /// Empty payloads never build a material (Android
    /// `Materials.load` checks `isNotEmpty` before using a
    /// preloaded payload; `buildPreparedMaterial` returns
    /// null on failure).
    public var isUsable: Bool { byteCount > 0 }
}

public enum MacStagedMaterialPreload471 {
    /// Core materials required for first-frame world
    /// rendering — exact Android `CORE_MATERIAL_NAMES`
    /// order (Materials.kt, PR #295).
    public static let coreMaterialNames: [String] = [
        "prim",
        "prim_blend",
        "prim_lit",
        "prim_lit_mask",
        "particle",
        "particle_add",
        "flat",
        "terrain",
        "sky",
        "water",
        "underwater",
        "clouds",
        "stars",
    ]

    /// Optional materials prepared asynchronously and
    /// attached incrementally — exact Android
    /// `OPTIONAL_MATERIAL_NAMES` order.
    public static let optionalMaterialNames: [String] = [
        "beacon",
        "prim_lit_skinned",
        "prim_lit_skinned_mask",
        "prim_unlit_skinned",
        "aurora_sky",
        "god_rays",
        "weather_precip",
    ]

    /// Per-frame lazy-compile budget and per-frame warm-up
    /// count — exact Android `GlesShaderLibrary`
    /// `DEFAULT_FRAME_COMPILE_BUDGET` / `DEFAULT_WARMUP_PER_FRAME`
    /// (`beginFrame(2)`, `warmUpNext(1)`), applied here to
    /// Metal pipeline-state warm-up for deferred materials.
    public static let defaultFrameCompileBudget = 2
    public static let defaultWarmUpPerFrame = 1

    /// Optional materials whose renderable instances are
    /// created lazily on first use after attach (Android:
    /// lazy `auroraSkyMi`/`godRaysMi` in
    /// EnvironmentRenderer).
    public static let lazyInstanceMaterialNames: Set<String> = [
        "aurora_sky", "god_rays",
    ]

    /// Skinned optional materials: attaching one forces a
    /// skinned-mesh re-sync (`forceSync = true`) so rigged
    /// faces upgrade from the fallback material.
    public static let skinnedMaterialNames: Set<String> = [
        "prim_lit_skinned", "prim_lit_skinned_mask",
        "prim_unlit_skinned",
    ]

    public static func isCore(_ name: String) -> Bool {
        coreMaterialNames.contains(name)
    }

    public static func isOptional(_ name: String) -> Bool {
        optionalMaterialNames.contains(name)
    }

    /// Attaching `beacon` upgrades the fallback beacon
    /// renderable in place (Android WorldRenderer).
    public static func attachUpgradesFallback(_ name: String) -> Bool {
        name == "beacon"
    }

    public static func attachForcesSkinnedResync(_ name: String) -> Bool {
        skinnedMaterialNames.contains(name)
    }

    // MARK: Deferred GPU subsystem allocation gates

    /// Weather GPU buffers/renderable are created only
    /// once precipitation is active AND the
    /// `weather_precip` material has attached (Android
    /// WeatherRenderer deferral).
    public static func shouldAllocateWeatherGpu(
        precipitationActive: Bool,
        weatherPrecipAttached: Bool
    ) -> Bool {
        precipitationActive && weatherPrecipAttached
    }

    /// Stereo refraction passes are created only when
    /// stereo preview is enabled and the window is at
    /// least 2 px wide (Android WorldRenderer deferral;
    /// on macOS the width is per-window, multi-window
    /// shell).
    public static func shouldAllocateStereoRefraction(
        stereoPreviewEnabled: Bool,
        viewportWidth: Int
    ) -> Bool {
        stereoPreviewEnabled && viewportWidth >= 2
    }

    // MARK: Atomic disk-cache policy

    /// Compiled-material cache directory, macOS sandbox
    /// convention: Application Support (Android used
    /// `noBackupFilesDir/filamat_cache`; the cache is
    /// rebuildable, so it stays out of Documents/iCloud).
    public static let cacheDirectoryName = "filamat_cache"

    /// Atomic write: write `<cacheFile>.tmp`, then rename
    /// over the cache file; on rename failure delete the
    /// temp file (Android `writeCacheAtomically`).
    public static func tempCacheFileName(
        forCacheFile cacheFile: String
    ) -> String {
        cacheFile + ".tmp"
    }

    public enum CacheWriteStep471: Equatable {
        case writeTemp
        case renameTempOverCache
        case deleteTempOnRenameFailure
    }

    public static func cacheWriteSteps(
        renameSucceeded: Bool
    ) -> [CacheWriteStep471] {
        renameSucceeded
            ? [.writeTemp, .renameTempOverCache]
            : [.writeTemp, .deleteTempOnRenameFailure]
    }

    // MARK: Staged initialization plan

    /// One step of the staged coordinator (Android
    /// `StagedMaterialPreloader.initializeAndStageOptional`).
    /// Cancellation is checked before core preload, before
    /// engine creation, and before each optional prepare
    /// and attach — a backend switch or window close
    /// abandons the plan at the next checkpoint without
    /// touching the engine off-thread or after disposal.
    public enum StageStep471: Equatable {
        case checkCancellation
        case preloadCorePayloads
        case createEngine
        case publishEngine
        case prepareOptional(String)
        case attachOptional(String)
    }

    /// The exact step sequence for one staged init.
    /// `needsCorePreload` false skips background core
    /// preparation (engine created with no preloaded
    /// payloads, materials load synchronously);
    /// `shouldStageOptional` false stops after publish.
    public static func stagePlan(
        needsCorePreload: Bool,
        shouldStageOptional: Bool,
        optionalNames: [String] = optionalMaterialNames
    ) -> [StageStep471] {
        var steps: [StageStep471] = []
        if needsCorePreload {
            steps.append(.checkCancellation)
            steps.append(.preloadCorePayloads)
        }
        steps.append(.checkCancellation)
        steps.append(.createEngine)
        steps.append(.publishEngine)
        if shouldStageOptional {
            for name in optionalNames {
                steps.append(.checkCancellation)
                steps.append(.prepareOptional(name))
                steps.append(.checkCancellation)
                steps.append(.attachOptional(name))
            }
        }
        return steps
    }
}

/// Attach registry for optional materials — the macOS
/// form of Android `Materials.attachOptionalMaterial` +
/// `destroyed` guard. Main-thread only, like the Filament
/// material build it gates.
public struct MacOptionalMaterialRegistry471: Equatable {
    public private(set) var attached: Set<String> = []
    public private(set) var destroyed = false

    public init() {}

    public func isAttached(_ name: String) -> Bool {
        attached.contains(name)
    }

    /// Returns true when a new material was bound.
    /// Refuses after destroy, for unknown/core names, when
    /// already attached, and for unusable payloads —
    /// exactly Android's guard order.
    @discardableResult
    public mutating func attach(
        _ payload: MacPreparedMaterialPayload471
    ) -> Bool {
        if destroyed { return false }
        guard MacStagedMaterialPreload471.isOptional(payload.name)
        else { return false }
        if attached.contains(payload.name) { return false }
        guard payload.isUsable else { return false }
        attached.insert(payload.name)
        return true
    }

    /// Teardown: marks destroyed and drops every optional
    /// binding (Android `Materials.destroy` nulls the
    /// seven optional vars).
    public mutating func destroy() {
        destroyed = true
        attached.removeAll()
    }

    /// Backend switch / window close: staging restarts
    /// from a clean, non-destroyed registry.
    public mutating func resetForBackendSwitch() {
        destroyed = false
        attached.removeAll()
    }
}

/// Per-frame compile/warm-up budget with failure
/// memoization — the macOS form of Android
/// `GlesShaderLibrary` staged compilation (`compileCore`,
/// `beginFrame(2)`, `warmUpNext(1)`, lazy demand compile,
/// attempted-set memoization so a failed compile is
/// never retried every frame).
public struct MacStagedCompileBudget471: Equatable {
    public private(set) var compiled: Set<String> = []
    public private(set) var attempted: Set<String> = []
    public private(set) var compilesThisFrame = 0
    public private(set) var frameBudget =
        MacStagedMaterialPreload471.defaultFrameCompileBudget

    public init() {}

    /// Deferred names not yet compiled (Android
    /// `hasPendingDeferredPrograms`).
    public func hasPendingDeferred(
        _ deferred: [String] =
            MacStagedMaterialPreload471.optionalMaterialNames
    ) -> Bool {
        deferred.contains { !compiled.contains($0) }
    }

    /// Reset the per-frame budget at frame start.
    public mutating func beginFrame(
        maxCompilesPerFrame: Int =
            MacStagedMaterialPreload471.defaultFrameCompileBudget
    ) {
        frameBudget = max(0, maxCompilesPerFrame)
        compilesThisFrame = 0
    }

    /// Whether a demand compile may run now: not already
    /// compiled, not previously attempted (failure
    /// memoization), and frame budget remains.
    public func mayCompileOnDemand(_ name: String) -> Bool {
        !compiled.contains(name)
            && !attempted.contains(name)
            && compilesThisFrame < frameBudget
    }

    /// Record one compile attempt; consumes frame budget
    /// whether it succeeded or failed.
    public mutating func recordAttempt(
        _ name: String, succeeded: Bool
    ) {
        attempted.insert(name)
        compilesThisFrame += 1
        if succeeded { compiled.insert(name) }
    }

    /// Next warm-up candidates: deferred order preserved,
    /// capped by both `maxPrograms` and remaining frame
    /// budget (Android `warmUpNext` limit computation).
    public func warmUpCandidates(
        maxPrograms: Int =
            MacStagedMaterialPreload471.defaultWarmUpPerFrame,
        deferred: [String] =
            MacStagedMaterialPreload471.optionalMaterialNames
    ) -> [String] {
        let remaining = max(0, frameBudget - compilesThisFrame)
        let limit = min(maxPrograms, remaining)
        guard limit > 0 else { return [] }
        return Array(
            deferred
                .filter { !compiled.contains($0)
                    && !attempted.contains($0) }
                .prefix(limit))
    }
}

// MARK: - Cycle 640: staged optional failure is non-fatal
// (Android #856, StagedMaterialPreloader
// .initializeAndStageOptional + RenderAttemptRecoveryTest
// .optionalMaterialFailureDoesNotAbortStaging)
//
// Android's staged init publishes the engine first, then
// prepares/attaches each optional material; a prepare
// failure is logged and staging continues with the rest —
// an optional material must never take the viewport down.
// The c471 policy above had the partition, registry and
// budget but no runner, so a throwing prepare had nowhere
// non-fatal to land. This is that runner, synchronous and
// generic over the engine type (no live Filament/Metal
// engine exists in this shell yet — the renderer cycle
// supplies prepare/attach; core-preload and engine-
// creation failures still throw to the caller's fallback,
// exactly as Android's WorldScreen catch does).

/// Outcome of one staged-optional pass: names attached, in
/// order, and names whose prepare failed, in order. An
/// attach returning false is neither (Android ignores the
/// attach result for failure accounting).
public struct MacOptionalStageOutcome640: Equatable {
    public var attached: [String] = []
    public var failures: [String] = []
    public init() {}
}

public enum MacStagedOptionalRunner640 {
    /// Stage each optional material onto an already-ready
    /// engine. A throwing `prepare` skips that material,
    /// reports via `onFailure`, and staging continues.
    public static func stageOptional<E>(
        engine: E,
        optionalNames: [String] =
            MacStagedMaterialPreload471.optionalMaterialNames,
        shouldStageOptional: (E) -> Bool,
        prepareOptional: (String) throws
            -> MacPreparedMaterialPayload471,
        attachOptional: (E, String,
                         MacPreparedMaterialPayload471) -> Bool,
        warmOptionalVariant: (E, String) -> Void = { _, _ in },
        onOptionalFailure: (String, Error) -> Void = { _, _ in }
    ) -> MacOptionalStageOutcome640 {
        var outcome = MacOptionalStageOutcome640()
        guard shouldStageOptional(engine) else { return outcome }
        for name in optionalNames {
            do {
                let payload = try prepareOptional(name)
                if attachOptional(engine, name, payload) {
                    outcome.attached.append(name)
                    warmOptionalVariant(engine, name)
                }
            } catch {
                outcome.failures.append(name)
                onOptionalFailure(name, error)
            }
        }
        return outcome
    }

    /// Full staged init (Android order): preload core
    /// payloads when needed, create the engine, publish it
    /// via `onEngineReady` BEFORE any optional staging
    /// (so the viewport renders even if every optional
    /// fails), then stage optionals non-fatally. Core and
    /// engine-creation failures throw to the caller.
    public static func initializeAndStageOptional<E>(
        needsCorePreload: Bool,
        optionalNames: [String] =
            MacStagedMaterialPreload471.optionalMaterialNames,
        preloadCore: () throws
            -> [String: MacPreparedMaterialPayload471],
        createEngine: ([String: MacPreparedMaterialPayload471]?)
            -> E,
        onEngineReady: (E) -> Void,
        shouldStageOptional: (E) -> Bool,
        prepareOptional: (String) throws
            -> MacPreparedMaterialPayload471,
        attachOptional: (E, String,
                         MacPreparedMaterialPayload471) -> Bool,
        warmOptionalVariant: (E, String) -> Void = { _, _ in },
        onOptionalFailure: (String, Error) -> Void = { _, _ in }
    ) rethrows -> (engine: E, outcome: MacOptionalStageOutcome640) {
        let corePayloads = needsCorePreload
            ? try preloadCore() : nil
        let engine = createEngine(corePayloads)
        onEngineReady(engine)
        let outcome = stageOptional(
            engine: engine,
            optionalNames: optionalNames,
            shouldStageOptional: shouldStageOptional,
            prepareOptional: prepareOptional,
            attachOptional: attachOptional,
            warmOptionalVariant: warmOptionalVariant,
            onOptionalFailure: onOptionalFailure)
        return (engine, outcome)
    }
}

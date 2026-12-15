import Foundation
import Observation

// MARK: - macOS memory-pressure release (mirror cycle 136)
//
// The macOS mirror of the Android trunk's memory-pressure
// half, landed on Kaleaon/Linkpoint-Android remote main
// `a3349b9a` (committed 2026-12-04T16:11:19Z = 10:11:19
// CST, parent `8b9d7f38`): "perf: optimize memory
// management and texture sampling" — `LinkpointApp.
// onTrimMemory` + `ViewerHost.trimMemory` (graded:
// non-aggressive releases textures + sculpts, aggressive
// adds meshes + materials + sounds; raw assets stay in
// the disk cache so visible assets reload without
// re-downloading) + the bounded decoded-cache LRU in
// `TextureData` / `CapabilityAssetCache` / `AssetFetcher`
// + `SoundFetcher.trimMemory`.
//
// macOS parameters: this is NOT the Android lifecycle
// call and NOT the iOS memory-warning path. A macOS
// desktop app has no `onTrimMemory` and no foreground /
// background trim levels — it has a system-wide memory
// pressure signal, and it is a resizable multi-window
// app, so one pressure source serves the whole app
// (every world-view window shares the same caches).
// The correct macOS mechanism is a DispatchSource
// memory-pressure source (`.warning` / `.critical`),
// which is what this file owns. The grading maps onto
// it directly: `.warning` is the trunk's non-aggressive
// tier, `.critical` the aggressive tier.
//
// THE BUG THAT MOTIVATED IT (Joe's bug report, shipped
// in the same trunk commit as
// `public/assets/aistudio/linkpoint-bug-6d6e08bb48b02b7682022019_f394fe64.md`
// — the file itself is NOT mirrored, it is Joe's report):
// `java.lang.OutOfMemoryError` on the Android heap
// (201,326,592 B limit, <1% free after GC) inside
// `ViewerSession.pruneMediaImpls` — a `HashSet`/`toSet`
// allocation over the scene snapshot in
// `checkObjectMedia`, on a connected session in region
// `Pailistia`. The trunk commit answers it twice: the
// pressure release (this file's half) AND the
// allocation removal (`SceneStore.forEachObject` — the
// macOS shell half is `MacPredictiveScene.
// forEachObject`, used by `prefetchAvatarAssets` —
// no snapshot list copy on the 1.5 s prefetch poll).
// Tracked for macOS as O-136-3: the macOS media-prune
// path (`MediaPlaybackSessionAdapter.pruneMediaImpls`)
// already prunes against the producer's version table
// instead of a scene snapshot, so it never builds the
// HashSet the trunk built — verified, not assumed; the
// remaining macOS exposure is the snapshot copy in the
// prefetch poll, removed this cycle.
//
// What is wired, what is not (never silently):
// - WIRED: `GpuTextureCache.handleMemoryPressure()`
//   (uploaded textures not used this frame — the
//   trunk's `textures.trimMemory()` tier), started
//   from `LinkpointApp`'s launch `.task` beside
//   `backgroundAssetCacheEngine.start()`.
// - SEAM LANDED, WIRING OWED (O-136-1):
//   `MacProgressiveTextureStore.trimMemory()` (preview
//   mips + raw-J2K ring — the trunk's mip half) exists
//   this cycle, but no `MacProgressiveTextureStore`
//   instance lives in the app yet, so the pressure
//   source cannot call it — the session / world-view
//   wiring that creates the store wires the trim.
// - OPEN (O-136-2): the aggressive tier's meshes /
//   materials / sounds. mac-seed holds no in-memory
//   decoded mesh/material/sound cache to trim —
//   `MacMeshFetcher` keeps download state + decoded
//   entries behind its own fetch API with no trim
//   seam, and the background cache engine holds
//   pending disk writes + telemetry, not decoded
//   buffers — so there is nothing to release. The
//   policy still names the tier (it must not be
//   forgotten when a decoded cache lands), and the
//   pressure source still delivers + counts critical
//   events so the grading stays observable.
// - NOT MIRRORED: `largeHeap` (AndroidManifest) has no
//   macOS equivalent — macOS apps have no fixed heap
//   cap; the answer on macOS is releasing buffers,
//   not raising a limit. `org.gradle.
//   configuration-cache` (gradle.properties) is
//   build-tooling, not shell behaviour.
//
// FIRST XCODE BUILD items (correct in this file only
// — no Xcode on this VM, Apple proof pending):
//   * `DispatchSource.makeMemoryPressureSource` —
//     confirm the symbol + `.warning` / `.critical`
//     event mask compile under the project's Swift
//     version (the API exists since macOS 10.9 /
//     Dispatch 2015; the event mask is the documented
//     shape).
//   * `@StateObject` lifetime of the pressure source
//     in `LinkpointApp` — confirm the source survives
//     login/session view swaps the way the other
//     `@StateObject` models do (start is idempotent,
//     so a re-run of the launch `.task` is a no-op).
//   * The `Task { @MainActor in ... }` hop from the
//     source queue mirrors `GpuTextureCache`'s own
//     notification handler — confirm the handler runs
//     on the main actor when the app calls it.

// MARK: - Levels + trim targets

/// One macOS memory-pressure level, as delivered by
/// the DispatchSource. `.warning` is the trunk's
/// non-aggressive tier (`onTrimMemory` at
/// `TRIM_MEMORY_UI_HIDDEN` / `RUNNING_LOW`);
/// `.critical` is the aggressive tier
/// (`TRIM_MEMORY_BACKGROUND` / `RUNNING_CRITICAL`).
enum MacMemoryPressureLevel: Equatable {
    case warning
    case critical
}

/// One releasable buffer class, in the trunk's
/// `ViewerHost.trimMemory` order.
enum MacMemoryPressureTrimTarget: Hashable {
    /// Decoded full-resolution textures awaiting GPU
    /// upload (`TextureFetcher.trimMemory`, full half).
    case decodedTextures
    /// Preview mipmap entries (`TextureFetcher.
    /// trimMemory`, mip half).
    case previewMips
    /// The in-memory raw-J2K promotion ring
    /// (`TextureFetcher.trimMemory` clears `rawMemLru`).
    case rawPromotionRing
    /// Decoded meshes (`MeshFetcher.trimMemory`).
    case meshes
    /// Decoded materials (`MaterialFetcher.trimMemory`
    /// via `CapabilityAssetCache.trimMemory`).
    case materials
    /// Decoded sounds (`SoundFetcher.trimMemory`).
    case sounds
}

/// The graded trim policy — pure, no I/O. Direct
/// mirror of Android `ViewerHost.trimMemory(aggressive:)`:
/// the non-aggressive tier releases textures (+ the
/// macOS prefetch tiers that hold the same class of
/// decoded pixels); the aggressive tier adds meshes,
/// materials and sounds.
enum MacMemoryPressureTrimPolicy {
    /// The trunk's non-aggressive tier: textures +
    /// sculpts. On macOS the sculpt tier is the
    /// prefetch tier — preview mips + the raw-J2K
    /// promotion ring — which holds the same class of
    /// decoded asset bytes the trunk's sculpt fetcher
    /// releases.
    static let nonAggressiveTargets: Set<MacMemoryPressureTrimTarget> = [
        .decodedTextures, .previewMips, .rawPromotionRing,
    ]

    /// The trunk's aggressive tier: everything above
    /// plus meshes, materials and sounds.
    static let aggressiveTargets: Set<MacMemoryPressureTrimTarget> = [
        .decodedTextures, .previewMips, .rawPromotionRing,
        .meshes, .materials, .sounds,
    ]

    /// The release set for one pressure level.
    static func targets(for level: MacMemoryPressureLevel) -> Set<MacMemoryPressureTrimTarget> {
        switch level {
        case .warning: return nonAggressiveTargets
        case .critical: return aggressiveTargets
        }
    }
}

// MARK: - Pressure source

/// The app-wide macOS memory-pressure source: one
/// DispatchSource memory-pressure source for the whole
/// app (every world-view window shares the caches, so
/// one source — not one per window — is the macOS
/// shape). The source delivers `.warning` and
/// `.critical`; `.normal` is ignored (nothing to
/// release when pressure clears).
///
/// Threading: the source fires on its own serial
/// queue; the handler hops to the main actor before
/// calling `onPressure` (the caches it releases live
/// on the main actor — the same hop
/// `GpuTextureCache`'s own notification handler
/// makes). `start()` is idempotent so a re-run of the
/// launch `.task` is a no-op; `stop()` cancels the
/// source (teardown only — the app never stops it
/// while running).
// Mirror cycle 615 (Apple PR #192): Observation macro;
// callback/source/queue are ignored non-UI internals.
@Observable
final class MacMemoryPressure {
    /// Called on the main actor for every delivered
    /// pressure event. Set before `start()`; nil until
    /// the app wires it (the source then counts events
    /// but releases nothing — never silently).
    @ObservationIgnored var onPressure: ((MacMemoryPressureLevel) -> Void)?

    /// Total pressure events delivered (warning +
    /// critical), for diagnostics.
    private(set) var pressureEventsTotal: Int = 0
    /// Warning events delivered.
    private(set) var warningCount: Int = 0
    /// Critical events delivered.
    private(set) var criticalCount: Int = 0
    /// The most recent level delivered, if any.
    private(set) var lastLevel: MacMemoryPressureLevel?

    @ObservationIgnored private var source: DispatchSourceMemoryPressure?
    @ObservationIgnored private let queue = DispatchQueue(label: "linkpoint.memory-pressure", qos: .utility)

    /// Map a raw DispatchSource event mask to a level:
    /// `.critical` wins over `.warning` when both bits
    /// are set; `.normal` (or an empty mask) maps to
    /// nil — no release. Pure, so the vectors pin it
    /// without a live source.
    static func level(for event: DispatchSource.MemoryPressureEvent) -> MacMemoryPressureLevel? {
        if event.contains(.critical) { return .critical }
        if event.contains(.warning) { return .warning }
        return nil
    }

    /// True while the source is running.
    var isRunning: Bool { source != nil }

    /// Start the pressure source (idempotent — a second
    /// call while running is a no-op). The handler is
    /// read at fire time, so `onPressure` may be set
    /// before or after `start()`.
    func start() {
        guard source == nil else { return }
        let created = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical], queue: queue)
        created.setEventHandler { [weak self] in
            guard let self else { return }
            let event = DispatchSource.MemoryPressureEvent(rawValue: created.data)
            guard let level = Self.level(for: event) else { return }
            Task { @MainActor in
                self.pressureEventsTotal += 1
                switch level {
                case .warning: self.warningCount += 1
                case .critical: self.criticalCount += 1
                }
                self.lastLevel = level
                self.onPressure?(level)
            }
        }
        created.resume()
        source = created
    }

    /// Cancel the source (teardown only). A stopped
    /// source can be started again — `start()` builds a
    /// fresh one.
    func stop() {
        source?.cancel()
        source = nil
    }

    deinit {
        source?.cancel()
    }
}


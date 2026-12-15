import Observation
import SwiftUI

// MARK: - Adaptive optimization settings + session adapter (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// The macOS-parameters surface for the adaptive
// optimization pipeline: a per-machine settings store
// (the LOD / Aurora UserDefaults precedent), the
// session adapter that owns the governor + shared pool
// + background prep worker, and the menu-bar Settings
// window pane — keyboard-first, multi-window, no touch
// targets, no sheets.
//
// - The adapter is session-scoped (created by the
//   session cycle when a session exists, like the
//   animation-override adapter): it owns one
//   `MacAdaptiveFrameGovernor`, one
//   `MacSharedRenderResourcePool`, and one
//   `MacBackgroundFramePrepWorker`, and the Metal world
//   view feeds it one frame duration per frame via
//   `noteFrameDurationNanos` when it lands. Until then
//   the feed is never called, the snapshot stays FULL,
//   and the pool/streamer sit idle — never a fabricated
//   frame time (O185-1, the cycle-142 O142-1 precedent).
// - Battery Saver is macOS Low Power Mode
//   (`ProcessInfo.processInfo.isLowPowerModeEnabled`),
//   read live on every frame note: the governor forces
//   CONSERVE the moment it turns on, exactly like the
//   trunk's `batterySaverEnabled` flag.
// - The pane's `onChange` is the session cycle's push
//   seam (the LOD `lodFactor` pattern): until a session
//   exists the settings persist only. The pane says so,
//   plainly.
// - Apple proof pending — no Xcode compile on this VM.

// MARK: - Settings value

/// The adaptive-optimization settings (trunk: the
/// governor's `targetFps` + the pool/streamer budgets
/// the snapshot drives; the budgets themselves are the
/// trunk's constants in `MacAdaptiveFrameGovernor`, not
/// user settings — the user picks only the target and
/// the on/off switch).
struct MacAdaptiveOptimizationSettings: Codable, Equatable {
    var enabled: Bool
    /// Target frame rate the governor holds (24–144;
    /// the trunk clamps the same range in
    /// `recordFrameTimeNanos`). 60 is the trunk default.
    var targetFps: Float
    /// Show the current budget tier in the status line
    /// (the trunk's `BudgetSnapshot.tier.label`).
    var showTierInStatusLine: Bool

    static let `default` = MacAdaptiveOptimizationSettings(
        enabled: true,
        targetFps: 60,
        showTierInStatusLine: true
    )

    func normalized() -> MacAdaptiveOptimizationSettings {
        var next = self
        next.targetFps = min(max(next.targetFps, 24), 144)
        return next
    }
}

// MARK: - Persistence (UserDefaults, per machine — the LOD precedent)

/// Owns the adaptive-optimization settings: loads the
/// stored JSON (or the trunk defaults when nothing is
/// stored or the stored JSON fails to decode), persists
/// every change. Deliberately UserDefaults, not a
/// per-account file: these are rendering prefs, and
/// their per-machine vs per-account scope is UNDECIDED
/// (the LOD O-LOD-UI-4 open item) — UserDefaults is the
/// interim per-machine home.
@MainActor
@Observable
final class MacAdaptiveOptimizationSettingsStore {
    private(set) var settings: MacAdaptiveOptimizationSettings

    @ObservationIgnored private let defaults: UserDefaults
    private static let settingsKey = "linkpoint.adaptiveOptimizationSettings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.settingsKey),
           let stored = try? JSONDecoder().decode(MacAdaptiveOptimizationSettings.self, from: data) {
            self.settings = stored.normalized()
        } else {
            self.settings = .default
        }
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings window; the session cycle
    /// picks the new value up on the next apply.
    func update(_ newValue: MacAdaptiveOptimizationSettings) {
        let stored = newValue.normalized()
        guard stored != settings else { return }
        settings = stored
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: Self.settingsKey)
        }
    }

    /// Back to the trunk defaults, persisted.
    func resetToViewerDefaults() {
        update(.default)
    }
}

// MARK: - Session adapter

/// Owns one governor + shared pool + background prep
/// worker for the connected session, and the frame-time
/// feed seam the future Metal world view will call once
/// per frame.
///
/// Until the Metal world view exists,
/// `noteFrameDurationNanos` is never called: the tier
/// stays FULL and `lastReason` reads "no frame yet" —
/// never a fabricated sample, never a guessed frame rate
/// (O185-1). The pool and streamer likewise sit idle
/// until the world view drives them (O185-2).
@Observable
final class MacAdaptiveOptimizationSessionAdapter {
    /// The governor: frame-time EMA + hysteresis + the
    /// budget table (trunk `AdaptiveFrameGovernor`).
    @ObservationIgnored let governor: MacAdaptiveFrameGovernor
    /// The shared pool: LRU textures + geometry + packed
    /// Filament slabs + the texture streamer (trunk
    /// `SharedRenderResourcePool`).
    @ObservationIgnored let sharedPool: MacSharedRenderResourcePool
    /// The background prep worker (trunk
    /// `BackgroundFramePrepWorker`).
    @ObservationIgnored let prepWorker: MacBackgroundFramePrepWorker
    /// Cycle 435: predictive preloader, scheduled off the
    /// main thread via prepWorker at most every 100 ms.
    @ObservationIgnored let predictivePreloader = MacPredictiveTexturePreloader()
    @ObservationIgnored private var lastPredictiveScheduleNs: Int64 = 0

    /// The most recent budget snapshot the frame loop
    /// produced, or the FULL default before the first
    /// frame.
    private(set) var lastSnapshot: MacAdaptiveFrameGovernor.BudgetSnapshot
    /// The most recent real frame duration, or nil before
    /// the first frame.
    private(set) var lastFrameDurationNanos: Int64?
    /// Why the last frame decided what it did ("no frame
    /// yet", "holding", "stepped down to Balanced", ...).
    private(set) var lastReason: String = "no frame yet"

    @ObservationIgnored private let store: MacAdaptiveOptimizationSettingsStore

    init(store: MacAdaptiveOptimizationSettingsStore) {
        self.store = store
        self.governor = MacAdaptiveFrameGovernor()
        self.sharedPool = MacSharedRenderResourcePool()
        self.prepWorker = MacBackgroundFramePrepWorker()
        self.lastSnapshot = governor.currentSnapshot
    }

    /// Whether adaptive optimization is on (live read of
    /// the persisted settings flag — the store is the
    /// source of truth, this adapter keeps no copy).
    var isEnabled: Bool { store.settings.enabled }

    /// Feed one real measured frame duration (nanoseconds
    /// from the Metal frame loop). Returns the budget
    /// snapshot for the upcoming frame. Battery Saver is
    /// read live here (macOS Low Power Mode).
    @discardableResult
    func noteFrameDurationNanos(_ frameDurationNanos: Int64) -> MacAdaptiveFrameGovernor.BudgetSnapshot {
        guard isEnabled else { return governor.currentSnapshot }
        lastFrameDurationNanos = frameDurationNanos
        let previousTier = governor.currentSnapshot.tier
        let snap = governor.recordFrameTimeNanos(
            frameDurationNanos,
            targetFps: store.settings.targetFps,
            batterySaverEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled
        )
        if snap != lastSnapshot { lastSnapshot = snap }
        let reason: String
        if snap.tier != previousTier {
            reason = "stepped \(snap.tier == .full ? "up to" : "down to") \(snap.tier.label) (EMA \(String(format: "%.1f", snap.emaFrameTimeMs)) ms vs target \(String(format: "%.1f", snap.targetFrameTimeMs)) ms)"
        } else {
            reason = "holding \(snap.tier.label) (EMA \(String(format: "%.1f", snap.emaFrameTimeMs)) ms)"
        }
        if reason != lastReason { lastReason = reason }
        return snap
    }

    /// The user toggled the pipeline off by hand: the
    /// governor resets to FULL and the prep worker drops
    /// its pending snapshot, so re-enabling starts clean.
    /// Schedule an off-thread predictive preload pass if
    /// budget allows and 100 ms elapsed (PR77 shell rule).
    /// Returns newly queued ids drained from prior passes.
    @discardableResult
    func schedulePredictivePreloadIfDue(
        nowNanos: Int64, pose: MacCameraPose, aspect: Float,
        viewportFovDegrees: Float, drawDistanceMeters: Float,
        scene: any MacPredictiveScene, selfId: UUID?,
        textureFetcher: (any MacTextureFetcher)? = nil,
        isTextureAlreadyReadyOrQueued: @escaping (UUID) -> Bool = { _ in false }
    ) -> [UUID] {
        let drained = prepWorker.drainQueuedPreloadIds()
        guard isEnabled, lastSnapshot.predictivePreloadsAllowed,
              predictivePreloader.enabled,
              nowNanos - lastPredictiveScheduleNs >= MacBackgroundFramePrepWorker.predictivePreloadScheduleIntervalNs
        else { return drained }
        lastPredictiveScheduleNs = nowNanos
        prepWorker.schedulePredictivePreload(
            preloader: predictivePreloader, pose: pose,
            aspect: max(aspect, 0.2), viewportFovDegrees: viewportFovDegrees,
            drawDistanceMeters: drawDistanceMeters, scene: scene,
            selfId: selfId, nowMs: nowNanos / 1_000_000,
            sharedPool: sharedPool, textureFetcher: textureFetcher,
            isTextureAlreadyReadyOrQueued: isTextureAlreadyReadyOrQueued,
            batterySaver: ProcessInfo.processInfo.isLowPowerModeEnabled)
        return drained
    }

    func setPredictivePreloadingEnabled(_ value: Bool) {
        predictivePreloader.enabled = value
        if !value { prepWorker.clearQueuedPreloadIds() }
    }

    func onDisabled() {
        governor.reset()
        prepWorker.invalidate()
        if governor.currentSnapshot != lastSnapshot {
            lastSnapshot = governor.currentSnapshot
        }
        let reason = "disabled — governor reset to Full"
        if reason != lastReason { lastReason = reason }
    }

    /// One-line status for the Settings pane: tier, EMA,
    /// upload budget, pool residency.
    var statusText: String {
        let snap = lastSnapshot
        let pool = sharedPool.stats()
        if lastFrameDurationNanos == nil {
            return "Tier \(snap.tier.label) · no frame yet — the Metal world view does not exist yet, so the governor never moves and the pool sits idle."
        }
        return "Tier \(snap.tier.label) · EMA \(String(format: "%.1f", snap.emaFrameTimeMs)) ms · uploads \(snap.maxUploadsPerFrame)/frame, \(snap.maxUploadBytesPerFrame / 1024) KB · pool \(pool.textureEntries) textures, \(pool.geometryEntries) geometry."
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: a pane of the app's Settings window
// (opened from the menu bar, ⌘,) — the iOS app has no
// menu bar and no Settings window. Mouse + keyboard
// first: Tab moves through the controls in order, the
// steppers take arrow keys, Return commits a typed
// number, Escape closes the Settings window (standard
// macOS behaviour). No touch targets, no safe areas, no
// sheets — a resizable desktop window pane, like the
// rest of the app's settings. The Aurora pane
// (`AuroraSettings.swift`) is the pattern this pane
// follows.

struct AdaptiveOptimizationSettingsView: View {
    var store: MacAdaptiveOptimizationSettingsStore
    /// The session adapter's status line, when a session
    /// exists (nil until then — the pane still shows the
    /// stored settings and the honest no-frame note).
    var adapter: MacAdaptiveOptimizationSessionAdapter? = nil

    /// Called after every change so the session cycle can
    /// push the new settings into the connected session's
    /// adapter. Nil until a session exists — the settings
    /// still persist locally without one.
    var onChange: ((MacAdaptiveOptimizationSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Adaptive Optimization") {
                Toggle("Adaptive frame governor", isOn: binding(\.enabled))
                    .help("Steps the per-frame upload, LOD, particle, and J2K discard budgets down when frames run long and back up when headroom returns — the trunk's AdaptiveFrameGovernor (default on). Off holds the Full budget always.")
                Stepper(
                    "Target frame rate: \(Int(store.settings.targetFps)) FPS",
                    value: binding(\.targetFps),
                    in: 24...144,
                    step: 6
                )
                .help("The frame rate the governor holds (default 60 FPS; the trunk clamps 24–144). Battery Saver (macOS Low Power Mode) forces the Conserve budget regardless of this target.")
                .disabled(!store.settings.enabled)
                Toggle("Show budget tier in status line", isOn: binding(\.showTierInStatusLine))
                    .help("Shows the current Full / Balanced / Conserve tier in the status line while a session is connected.")
                    .disabled(!store.settings.enabled)
            } footer: {
                Text(adapter?.statusText ?? "Tier Full · no frame yet — the Metal world view does not exist yet, so the governor never moves and the pool sits idle. These settings persist and apply on the first build that has one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.default)
                }
                .help("Restore adaptive optimization on, target 60 FPS, tier shown in the status line.")
            } footer: {
                Text("The budget table itself (upload milliseconds, uploads per frame, LOD factor, particle cap, J2K discard boost per tier) is the trunk's constants in MacAdaptiveFrameGovernor.swift — not settings, by decision, until a platform asks for tunables.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 300)
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<MacAdaptiveOptimizationSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }
}

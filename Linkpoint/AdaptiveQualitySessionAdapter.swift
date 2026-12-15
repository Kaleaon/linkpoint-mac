import Observation
import SwiftUI

// MARK: - Adaptive quality session adapter (mirror cycle 142, pc be19cf5b slice 5: DeltaFPS)
//
// Owns one `MacAdaptiveQualityController` for the connected
// session and the FPS sampling seam the future Filament world
// view will feed. The controller's ceiling is the preset the
// user picked in the GRAPHICS tab; every adaptive step applies
// that rung through the graphics-quality store (persisted,
// D116-3 scope), so the pane's slider and tier chips always
// show the level actually applied. A manual preset pick —
// slider, tier chip, saved preset, or Reset to Recommended —
// re-pins the ceiling through `onUserPreset(level:)` at the
// call site (the pane owns those sites); the adapter itself
// never re-pins on a store change, so an adaptive step-down
// cannot silently become the new ceiling (F142.5).
//
// Until the 3D view exists, `fpsSource` stays unwired and
// `feed(fps:)` is never called: the level stays at the user's
// preset and `lastReason` reads "holding" — never a fabricated
// sample, never a guessed frame rate (O142-1). Battery Saver's
// 30 FPS cap sits inside the holding band (24–55 FPS), so the
// two features cannot fight: Battery Saver on still reads as
// "holding", never as "sustained low fps" (F142.6).

@Observable
final class MacAdaptiveQualitySessionAdapter {
    /// The FPS sampling seam the future world view feeds.
    /// Wired to `feed(fps:)` at init; unwired at the source
    /// until the view exists (O142-1).
    @ObservationIgnored let fpsSource = MacFpsSampleSource()

    /// Whether adaptive quality is on (live read of the
    /// persisted settings flag — the store is the source of
    /// truth, this adapter keeps no copy).
    var isEnabled: Bool { store.settings.adaptiveQualityEnabled }

    /// The level currently applied (starts at the ceiling).
    private(set) var currentLevel: Int
    /// The user's chosen preset level: adaptive quality never exceeds it.
    private(set) var ceilingLevel: Int
    /// Why the last sample decided what it did ("holding",
    /// "cooldown", "sustained low fps (…)", "sustained
    /// headroom (…)", "manual preset", "no sample").
    private(set) var lastReason: String = "holding"
    /// The most recent real FPS sample, or nil before the first one.
    private(set) var lastFps: Int?

    @ObservationIgnored private let controller: MacAdaptiveQualityController
    @ObservationIgnored private let store: MacGraphicsQualitySettingsStore

    init(store: MacGraphicsQualitySettingsStore) {
        self.store = store
        let ceiling = MacWorldRenderOptimization.nearestPresetLevel(store.settings.snapshot())
        self.controller = MacAdaptiveQualityController(ceilingLevel: ceiling)
        self.ceilingLevel = ceiling
        self.currentLevel = ceiling
        fpsSource.onFpsSample = { [weak self] fps in self?.feed(fps: fps) }
    }

    /// Feed one real measured FPS value (~2/sec from the frame
    /// loop). A decision with a target level applies that rung
    /// through the store; anything else only updates the status.
    func feed(fps: Int) {
        guard isEnabled else { return }
        if lastFps != fps { lastFps = fps }
        let decision = controller.evaluate(fps: fps)
        if lastReason != decision.reason {
            lastReason = decision.reason
        }
        guard let target = decision.targetLevel else { return }
        if currentLevel != target { currentLevel = target }
        store.applyPreset(MacGraphicsPreset.byLevel(target))
    }

    /// The user picked a preset by hand: it becomes the ceiling
    /// and the applied level (the pc's `onUserPreset`).
    func onUserPreset(level: Int) {
        controller.onUserPreset(level: level)
        if ceilingLevel != level { ceilingLevel = level }
        if currentLevel != level { currentLevel = level }
        let reason = "manual preset (\(MacGraphicsPreset.byLevel(level).label))"
        if lastReason != reason { lastReason = reason }
    }

    /// One-line status for the GRAPHICS tab: ceiling, applied
    /// level, last sample and last decision.
    var statusText: String {
        let ceiling = MacGraphicsPreset.byLevel(ceilingLevel).label
        let applied = MacGraphicsPreset.byLevel(currentLevel).label
        if let lastFps {
            return "Ceiling \(ceiling) · applied \(applied) · last sample \(lastFps) FPS · \(lastReason)."
        }
        return "Ceiling \(ceiling) · applied \(applied) · no FPS sample yet — the 3D view does not exist yet, so the level stays at your preset."
    }
}

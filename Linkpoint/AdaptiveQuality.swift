// MARK: - Adaptive quality (mirror cycle 142, pc be19cf5b slice 5: DeltaFPS) — macOS shell side
//
// The pc's `PcRenderOptimization.kt` adaptive-quality slice
// (local twin `c257520`, remote `be19cf5b` — a 7-feature bundle;
// slices 1–4 mirrored in cycles 138–141) translated to macOS
// parameters: a pure-Swift decision controller plus the FPS
// sampling seam. No renderer consumes it yet and no 3D view
// exists on macOS yet, so no FPS sample ever arrives and the
// quality level stays at its default — stated honestly, never
// faked (O142-1).
//
// The trunk idea, shared by the official viewer's DeltaFPS work
// and Cool VL's low-VRAM engineering: when the frame rate stays
// low, quality steps DOWN on its own; when headroom returns, it
// steps back UP — but never above the level the user chose.
// This controller is that decision, pure: it consumes FPS
// samples (the pc's `View3DPanel` already computes them, ~2/sec)
// and the user's ceiling preset level, and emits a target level
// only when the evidence is sustained (hysteresis + cooldown,
// so a single busy frame or a teleport spike never flaps the
// settings).
//
// Texture/VRAM discipline is the preset ladder itself: every
// step down lowers draw distance, object budget and LOD together
// (the cycle-116 snapshots), which is what bounds texture
// working set in the bridge's GL renderer. There is no separate
// VRAM counter in the bridge — none is invented here. (The pc
// says the same, verbatim, in `PcRenderOptimization.kt`.)
//
// macOS parameters: the ladder is the 7-step Second Life
// Quality & Speed ladder (`MacGraphicsPreset`, levels 0–6,
// `Mid` recommended); the ceiling is the preset the user picked
// in the Settings window's GRAPHICS tab (menu bar, ⌘, —
// keyboard-first, no touch targets, no sheets); the sampler
// seam waits on the Filament world view. Nothing here copies
// iOS or PC shell code: iOS has no desktop Settings window and
// the pc's `View3DPanel` is a Swing panel with its own frame
// loop — the decision logic is the shared part and it is
// mirrored verbatim where portable (see F142.2).

import Foundation

/// A decision from `MacAdaptiveQualityController.evaluate`.
struct MacAdaptiveQualityDecision: Equatable {
    /// The preset level to apply, or nil = keep the current level.
    var targetLevel: Int?
    /// Why, for the status line / log ("low fps", "headroom", "cooldown").
    var reason: String
}

/// The pc's `PcAdaptiveQualityController`
/// (`PcRenderOptimization.kt`, modernization pass 2) verbatim
/// where portable: same constants, same counting, same
/// increment-before-check order, same reasons. The trunk's
/// SelfTest vectors V-P2 (adaptive quality) are the goldens —
/// see `docs/ADAPTIVE-QUALITY-MACOS.md` V-AQ-1..V-AQ-3.
final class MacAdaptiveQualityController {
    /// The user's chosen preset level: adaptive quality never exceeds it.
    var ceilingLevel: Int
    /// The level currently applied. Starts at the ceiling.
    var currentLevel: Int

    private var lowSamples = 0
    private var highSamples = 0
    private var samplesSinceChange = Self.cooldownSamples

    init(ceilingLevel: Int, currentLevel: Int? = nil) {
        self.ceilingLevel = ceilingLevel
        self.currentLevel = currentLevel ?? ceilingLevel
    }

    /// Feed one FPS sample (~2/sec from the frame loop once the
    /// 3D view exists). Returns a decision; `targetLevel` is
    /// non-nil only on the sample that should change the applied
    /// level.
    func evaluate(fps: Int) -> MacAdaptiveQualityDecision {
        guard fps > 0 else { return MacAdaptiveQualityDecision(targetLevel: nil, reason: "no sample") }
        samplesSinceChange += 1
        if fps < Self.lowFps {
            lowSamples += 1
            highSamples = 0
        } else if fps > Self.highFps {
            highSamples += 1
            lowSamples = 0
        } else {
            lowSamples = 0
            highSamples = 0
        }
        if samplesSinceChange < Self.cooldownSamples {
            return MacAdaptiveQualityDecision(targetLevel: nil, reason: "cooldown")
        }
        if lowSamples >= Self.lowSamplesToDrop && currentLevel > Self.minLevel {
            currentLevel -= 1
            lowSamples = 0
            samplesSinceChange = 0
            return MacAdaptiveQualityDecision(targetLevel: currentLevel, reason: "sustained low fps (\(fps))")
        }
        if highSamples >= Self.highSamplesToRestore && currentLevel < ceilingLevel {
            currentLevel += 1
            highSamples = 0
            samplesSinceChange = 0
            return MacAdaptiveQualityDecision(targetLevel: currentLevel, reason: "sustained headroom (\(fps))")
        }
        return MacAdaptiveQualityDecision(targetLevel: nil, reason: "holding")
    }

    /// The user picked a new preset by hand: it becomes the ceiling and the applied level.
    func onUserPreset(level: Int) {
        ceilingLevel = level
        currentLevel = level
        lowSamples = 0
        highSamples = 0
        samplesSinceChange = Self.cooldownSamples
    }

    // The pc's constants, verbatim (`PcAdaptiveQualityController.Companion`).
    static let lowFps = 24
    static let highFps = 55
    static let lowSamplesToDrop = 6
    static let highSamplesToRestore = 20
    static let cooldownSamples = 10
    static let minLevel = 0
}

// MARK: - FPS sampling seam (pc `View3DPanel.onFpsSample`)

/// The frame-rate sampling seam: the pc's `View3DPanel`
/// gains `var onFpsSample: ((Int) -> Unit)?`, invoked with each
/// computed FPS value (~2/sec, 500 ms window). The macOS
/// Filament world view will own one of these and call `emit`
/// from its frame loop once it exists; until then the source
/// stays unwired, no sample is ever fabricated, and the
/// controller never moves (O142-1). There is no timer here,
/// no synthetic feed, no guessed frame rate.
final class MacFpsSampleSource {
    /// Called with each computed FPS value (~2/sec). Nil until
    /// the world view wires it — exactly the pc's nullable hook.
    var onFpsSample: ((Int) -> Void)?

    /// Forward one real measured FPS value to the hook, if wired.
    func emit(fps: Int) {
        onFpsSample?(fps)
    }
}

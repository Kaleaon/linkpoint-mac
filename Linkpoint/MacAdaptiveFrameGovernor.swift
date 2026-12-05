import Foundation

// MARK: - Adaptive frame governor (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `AdaptiveFrameGovernor`
// (`viewer/world/shared/AdaptiveFrameGovernor.kt` at
// Android trunk `c6c98df0`, 165 lines) — the closed-loop
// adaptive frame-time governor targeting 60 FPS (or 30
// FPS when Battery Saver is active). Same EMA, same
// hysteresis, same budget table, translated to macOS
// parameters:
//
// - The trunk feeds it per-frame nanosecond durations
//   from both renderers; on macOS the feed is the Metal
//   frame loop via
//   `MacAdaptiveOptimizationSessionAdapter.noteFrameDurationNanos`
//   (`MacAdaptiveOptimizationSettings.swift`). Until the
//   Metal world view exists no sample ever arrives and
//   the snapshot stays FULL — never a fabricated frame
//   time (O185-1, the cycle-142 O142-1 precedent).
// - Battery Saver is macOS Low Power Mode
//   (`ProcessInfo.processInfo.isLowPowerModeEnabled`),
//   read by the adapter and passed in as
//   `batterySaverEnabled` — the governor itself takes
//   the flag, exactly like the trunk.
// - The trunk's `@Volatile currentSnapshot` becomes a
//   lock-guarded read: `recordFrameTimeNanos` and
//   `reset` take the lock, `currentSnapshot` reads under
//   it. The frame loop is the only writer; the status
//   line and the streamer read the snapshot.
// - Apple proof pending — no Xcode compile on this VM.

/// Closed-loop adaptive frame-time governor targeting 60
/// FPS (or 30 FPS when Battery Saver is active).
///
/// Uses rolling frame duration EMA with asymmetric
/// hysteresis so dense clubs/regions gracefully tighten
/// per-frame upload milliseconds, object build bursts,
/// distant particle budgets, LOD factor, and distant
/// J2K wavelet discard bias before dropping frames —
/// and cleanly restore full quality when GPU/CPU
/// headroom returns.
final class MacAdaptiveFrameGovernor {
    enum BudgetTier: Int, Comparable, Equatable {
        case full = 0
        case balanced = 1
        case conserve = 2

        var label: String {
            switch self {
            case .full: return "Full"
            case .balanced: return "Balanced"
            case .conserve: return "Conserve"
            }
        }

        static func < (lhs: BudgetTier, rhs: BudgetTier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    struct BudgetSnapshot: Equatable {
        var tier: BudgetTier
        var emaFrameTimeMs: Float
        var targetFrameTimeMs: Float
        var uploadTimeBudgetNs: Int64
        var maxUploadsPerFrame: Int
        var maxPreloadUploadsPerFrame: Int
        var maxUploadBytesPerFrame: Int64
        var maxCreatePerSync: Int
        var lodScaleMultiplier: Float
        var maxParticles: Int
        var particleStepDivisor: Int
        var distantDiscardBoost: Int
        var preferCompactOpaqueRgb565: Bool
        var predictivePreloadsAllowed: Bool
    }

    private let lock = NSLock()
    private let stepDownThresholdFrames: Int
    private let stepUpThresholdFrames: Int

    private var currentTier: BudgetTier = .full
    private var emaFrameMs: Float = 16.0
    private var overloadedFrames: Int = 0
    private var healthyFrames: Int = 0
    private var snapshotValue: BudgetSnapshot

    init(
        stepDownThresholdFrames: Int = Self.defaultStepDownFrames,
        stepUpThresholdFrames: Int = Self.defaultStepUpFrames
    ) {
        self.stepDownThresholdFrames = stepDownThresholdFrames
        self.stepUpThresholdFrames = stepUpThresholdFrames
        self.snapshotValue = Self.snapshotFor(.full, emaMs: 16.0, targetMs: 16.67)
    }

    var currentSnapshot: BudgetSnapshot {
        lock.lock(); defer { lock.unlock() }
        return snapshotValue
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        currentTier = .full
        emaFrameMs = 16.0
        overloadedFrames = 0
        healthyFrames = 0
        snapshotValue = Self.snapshotFor(.full, emaMs: 16.0, targetMs: 16.67)
    }

    /// Record the latest measured frame interval
    /// (nanoseconds) against `targetFps` and return the
    /// resolved `BudgetSnapshot` for the upcoming frame.
    @discardableResult
    func recordFrameTimeNanos(
        _ frameDurationNanos: Int64,
        targetFps: Float,
        batterySaverEnabled: Bool
    ) -> BudgetSnapshot {
        lock.lock(); defer { lock.unlock() }
        let safeTargetFps = min(max(targetFps, 24), 144)
        let targetMs: Float = 1000 / safeTargetFps
        if frameDurationNanos >= 1 && frameDurationNanos <= 250_000_000 {
            let sampleMs = Float(frameDurationNanos) / 1_000_000
            emaFrameMs = emaFrameMs * (1 - Self.emaAlpha) + sampleMs * Self.emaAlpha
        }

        if batterySaverEnabled {
            // In Battery Saver mode, force CONSERVE
            // upload/particle/mip budgets immediately.
            currentTier = .conserve
            overloadedFrames = 0
            healthyFrames = 0
            let snap = Self.snapshotFor(currentTier, emaMs: emaFrameMs, targetMs: targetMs)
            snapshotValue = snap
            return snap
        }

        let pressureThresholdMs = targetMs * Self.pressureRatio
        let relaxThresholdMs = targetMs * Self.relaxRatio

        if emaFrameMs > pressureThresholdMs {
            overloadedFrames += 1
            healthyFrames = 0
            if overloadedFrames >= stepDownThresholdFrames && currentTier != .conserve {
                currentTier = currentTier == .full ? .balanced : .conserve
                overloadedFrames = 0
            }
        } else if emaFrameMs < relaxThresholdMs {
            healthyFrames += 1
            overloadedFrames = 0
            if healthyFrames >= stepUpThresholdFrames && currentTier != .full {
                currentTier = currentTier == .conserve ? .balanced : .full
                healthyFrames = 0
            }
        } else {
            overloadedFrames = max(overloadedFrames - 1, 0)
            healthyFrames = max(healthyFrames - 1, 0)
        }

        let snap = Self.snapshotFor(currentTier, emaMs: emaFrameMs, targetMs: targetMs)
        snapshotValue = snap
        return snap
    }

    private static func snapshotFor(_ tier: BudgetTier, emaMs: Float, targetMs: Float) -> BudgetSnapshot {
        switch tier {
        case .full:
            return BudgetSnapshot(
                tier: tier,
                emaFrameTimeMs: emaMs,
                targetFrameTimeMs: targetMs,
                uploadTimeBudgetNs: 4_000_000,
                maxUploadsPerFrame: 8,
                maxPreloadUploadsPerFrame: 4,
                maxUploadBytesPerFrame: 4 * 1024 * 1024,
                maxCreatePerSync: 28,
                lodScaleMultiplier: 1.0,
                maxParticles: 1536,
                particleStepDivisor: 1,
                distantDiscardBoost: 0,
                preferCompactOpaqueRgb565: false,
                predictivePreloadsAllowed: true
            )
        case .balanced:
            return BudgetSnapshot(
                tier: tier,
                emaFrameTimeMs: emaMs,
                targetFrameTimeMs: targetMs,
                uploadTimeBudgetNs: 1_800_000,
                maxUploadsPerFrame: 4,
                maxPreloadUploadsPerFrame: 2,
                maxUploadBytesPerFrame: 2 * 1024 * 1024,
                maxCreatePerSync: 14,
                lodScaleMultiplier: 0.84,
                maxParticles: 768,
                particleStepDivisor: 2,
                distantDiscardBoost: 1,
                preferCompactOpaqueRgb565: false,
                predictivePreloadsAllowed: true
            )
        case .conserve:
            return BudgetSnapshot(
                tier: tier,
                emaFrameTimeMs: emaMs,
                targetFrameTimeMs: targetMs,
                uploadTimeBudgetNs: 900_000,
                maxUploadsPerFrame: 2,
                maxPreloadUploadsPerFrame: 0,
                maxUploadBytesPerFrame: 1 * 1024 * 1024,
                maxCreatePerSync: 8,
                lodScaleMultiplier: 0.68,
                maxParticles: 384,
                particleStepDivisor: 3,
                distantDiscardBoost: 2,
                preferCompactOpaqueRgb565: true,
                predictivePreloadsAllowed: false
            )
        }
    }

    static let emaAlpha: Float = 0.14
    static let pressureRatio: Float = 1.08
    static let relaxRatio: Float = 0.78
    static let defaultStepDownFrames = 10
    static let defaultStepUpFrames = 45
}

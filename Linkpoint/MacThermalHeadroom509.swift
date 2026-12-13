import Foundation

// Mirror cycle 509 (macOS): Android PR #389
// proactive thermal headroom forecasting +
// PerformanceHintManager session (merge 2fe085ab).
// PR #316 was CI tooling only; see docs.
//
// macOS translation, never an iOS/Android copy:
// - Android polls PowerManager.getThermalHeadroom(10)
//   (API 30+, 10 s rate limit) and reads
//   currentThermalStatus. macOS has no headroom
//   forecast API; it exposes ProcessInfo.thermalState
//   (nominal/fair/serious/critical) plus thermalState
//   change notifications. The proactive arm therefore
//   maps .fair to PRE_THROTTLE (step down before the
//   OS throttles, the PR's intent), .serious/.critical
//   to THROTTLED, and still accepts an optional
//   forecast headroom value from a future host/base
//   sensor with Android's exact 0.75 / 0.90 thresholds
//   so cross-platform telemetry stays comparable.
// - Android's ADPF hint session has no macOS twin;
//   the frame-work arm becomes a pure frame-budget
//   ledger (target duration from target FPS, actual
//   work reports, over-budget streak) the Metal loop
//   can feed to signposts / the adaptive governor.
// - Prior mac credit, untouched: GraphicsQuality-
//   Settings (binary thermalThrottling on serious/
//   critical, Low Power Mode, display monitor) and
//   MacAdaptiveFrameGovernor. Neither carried a
//   proactive tier, resolution caps, poll policy, or
//   frame-work ledger — that was the gap.
// - Policy only: no live ProcessInfo observer or
//   Metal-loop wiring is faked here.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacThermalHeadroom509 {
    static let warnThreshold = 0.75
    static let criticalThreshold = 0.90
    static let forecastSeconds = 10
    static let pollIntervalMs: Int64 = 10_000
    /// A cached forecast older than this is dropped
    /// when fresh readings keep arriving invalid.
    /// Android keeps the last valid reading forever,
    /// so one stuck sensor pins the tier; not copied.
    static let cacheExpiryMs: Int64 = 30_000
    static let preThrottleMaxResScale = 0.90
    static let protectMinResScale = 0.50
    static let protectMaxResScale = 0.72
    static let ecoTargetFps = 30.0
    static let defaultRefreshHz = 60.0
    static let sessionRetryIntervalMs: Int64 = 10_000

    /// Mirrors ProcessInfo.ThermalState raw values.
    enum ThermalState: Int, Equatable {
        case nominal = 0
        case fair = 1
        case serious = 2
        case critical = 3

        init?(processInfoRawValue: Int) {
            self.init(rawValue: processInfoRawValue)
        }
    }

    enum Tier: Int, Comparable, Equatable {
        case normal = 0
        case preThrottle = 1
        case throttled = 2

        static func < (lhs: Tier, rhs: Tier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var menuLabel: String {
            switch self {
            case .normal: return "Thermal: Normal"
            case .preThrottle: return "Thermal: Warming"
            case .throttled: return "Thermal: Limited"
            }
        }
    }

    /// Android sanitizeThermalHeadroom, exact:
    /// nil / NaN / infinite / negative are invalid.
    /// Values above 1 stay valid (forecast beyond the
    /// severe threshold) and read as throttled.
    static func sanitizeHeadroom(_ raw: Double?) -> Double? {
        guard let raw, raw.isFinite, raw >= 0 else { return nil }
        return raw
    }

    static func tier(state: ThermalState,
                     headroom: Double?) -> Tier {
        let stateTier: Tier
        switch state {
        case .nominal: stateTier = .normal
        case .fair: stateTier = .preThrottle
        case .serious, .critical: stateTier = .throttled
        }
        guard let headroom = sanitizeHeadroom(headroom) else {
            return stateTier
        }
        let forecastTier: Tier
        if headroom >= criticalThreshold {
            forecastTier = .throttled
        } else if headroom >= warnThreshold {
            forecastTier = .preThrottle
        } else {
            forecastTier = .normal
        }
        return max(stateTier, forecastTier)
    }

    struct ResolutionProfile: Equatable {
        var minScale: Double
        var maxScale: Double
        var capOptionalPostFx: Bool
        var lightweightUpscale: Bool
    }

    /// Android WorldRenderOptimization profile, exact
    /// constants: pre-throttle caps the ceiling at
    /// 0.90 and caps optional post-FX (bloom / DoF /
    /// water refraction); throttled or Low Power Mode
    /// engages 0.50...0.72 with lightweight upscaling.
    static func resolutionProfile(
        tier: Tier,
        baseMinScale: Double,
        lowPowerMode: Bool
    ) -> ResolutionProfile {
        let baseMin = baseMinScale.isFinite
            ? min(max(baseMinScale, 0.1), 1.0) : 0.5
        if lowPowerMode || tier == .throttled {
            return ResolutionProfile(
                minScale: protectMinResScale,
                maxScale: protectMaxResScale,
                capOptionalPostFx: true,
                lightweightUpscale: true)
        }
        if tier == .preThrottle {
            return ResolutionProfile(
                minScale: min(baseMin, preThrottleMaxResScale),
                maxScale: preThrottleMaxResScale,
                capOptionalPostFx: true,
                lightweightUpscale: false)
        }
        return ResolutionProfile(
            minScale: baseMin,
            maxScale: 1.0,
            capOptionalPostFx: false,
            lightweightUpscale: false)
    }

    static func sanitizeRefreshHz(_ rawHz: Double) -> Double {
        guard rawHz.isFinite, rawHz > 0 else {
            return defaultRefreshHz
        }
        return min(max(rawHz, 24.0), 240.0)
    }

    /// Pre-throttle maintains the target refresh rate
    /// (Android PR #389); only throttled / Low Power
    /// steps down to the 30 FPS eco target, never
    /// above the display's own rate.
    static func targetFps(displayHz: Double,
                          tier: Tier,
                          lowPowerMode: Bool) -> Double {
        let hz = sanitizeRefreshHz(displayHz)
        if lowPowerMode || tier == .throttled {
            return min(hz, ecoTargetFps)
        }
        return hz
    }

    struct PollDecision: Equatable {
        var shouldPoll: Bool
        var usableHeadroom: Double?
    }

    /// 10 s minimum poll interval (Android rate-limit
    /// guidance). A backwards clock reads as due, not
    /// as a negative wait that stalls polling.
    static func pollDecision(nowMs: Int64,
                             lastPollMs: Int64?,
                             cachedHeadroom: Double?,
                             cachedAtMs: Int64?) -> PollDecision {
        let usable = usableCache(nowMs: nowMs,
                                 cachedHeadroom: cachedHeadroom,
                                 cachedAtMs: cachedAtMs)
        guard let lastPollMs else {
            return PollDecision(shouldPoll: true,
                                usableHeadroom: usable)
        }
        let elapsed = nowMs - lastPollMs
        return PollDecision(
            shouldPoll: elapsed < 0 || elapsed >= pollIntervalMs,
            usableHeadroom: usable)
    }

    private static func usableCache(nowMs: Int64,
                                    cachedHeadroom: Double?,
                                    cachedAtMs: Int64?) -> Double? {
        guard let cached = sanitizeHeadroom(cachedHeadroom),
              let cachedAtMs else { return nil }
        let age = nowMs - cachedAtMs
        if age < 0 || age > cacheExpiryMs { return nil }
        return cached
    }

    struct Reading: Equatable {
        var headroom: Double?
        var atMs: Int64?
    }

    /// Invalid fresh readings keep the last valid one
    /// only until cacheExpiryMs, then clear it so the
    /// tier can recover (Android defect not copied).
    static func acceptReading(raw: Double?,
                              cachedHeadroom: Double?,
                              cachedAtMs: Int64?,
                              nowMs: Int64) -> Reading {
        if let fresh = sanitizeHeadroom(raw) {
            return Reading(headroom: fresh, atMs: nowMs)
        }
        if let cached = usableCache(nowMs: nowMs,
                                    cachedHeadroom: cachedHeadroom,
                                    cachedAtMs: cachedAtMs) {
            return Reading(headroom: cached, atMs: cachedAtMs)
        }
        return Reading(headroom: nil, atMs: nil)
    }

    /// Android targetWorkDurationNanosForFps, exact.
    static func targetWorkDurationNanos(targetFps: Double) -> Int64 {
        let fps = sanitizeRefreshHz(targetFps)
        return max(Int64(1_000_000_000.0 / fps), 1)
    }

    /// Frame-work ledger: the macOS stand-in for
    /// reportActualWorkDuration. Non-positive reports
    /// are ignored, exactly as Android ignores them.
    struct FrameWorkLedger: Equatable {
        var targetFps: Double
        private(set) var reportedFrames = 0
        private(set) var overBudgetStreak = 0
        private(set) var lastActualNanos: Int64 = 0

        init(targetFps: Double) {
            self.targetFps = MacThermalHeadroom509
                .sanitizeRefreshHz(targetFps)
        }

        var targetWorkDurationNanos: Int64 {
            MacThermalHeadroom509
                .targetWorkDurationNanos(targetFps: targetFps)
        }

        @discardableResult
        mutating func report(actualNanos: Int64) -> Bool {
            guard actualNanos > 0 else { return false }
            reportedFrames += 1
            lastActualNanos = actualNanos
            if actualNanos > targetWorkDurationNanos {
                overBudgetStreak += 1
            } else {
                overBudgetStreak = 0
            }
            return true
        }

        mutating func updateTargetFps(_ fps: Double) {
            targetFps = MacThermalHeadroom509
                .sanitizeRefreshHz(fps)
        }
    }

    /// Android's hint controller attempts session
    /// creation exactly once, so a transient factory
    /// failure disables hints for the process life.
    /// Not copied: retry is due after the interval.
    static func shouldRetrySessionCreation(
        failedAttempts: Int,
        lastFailureMs: Int64?,
        nowMs: Int64
    ) -> Bool {
        guard failedAttempts > 0, let lastFailureMs else {
            return failedAttempts == 0
        }
        let elapsed = nowMs - lastFailureMs
        return elapsed < 0 || elapsed >= sessionRetryIntervalMs
    }
}

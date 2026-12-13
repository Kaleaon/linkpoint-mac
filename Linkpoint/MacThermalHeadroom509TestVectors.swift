import Foundation

// Mirror cycle 509 (macOS): Android PR #389 thermal
// headroom tiers + frame-work reporting. Vectors pin
// thresholds, macOS thermalState mapping, resolution
// caps, poll/cache policy, and the frame ledger.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacThermalHeadroom509TestVectors {
    static func pinnedVectors509() -> [String: Bool] {
        typealias P = MacThermalHeadroom509
        var out: [String: Bool] = [:]

        // Constants match Android PR #389 exactly.
        out["constants"] = P.warnThreshold == 0.75
            && P.criticalThreshold == 0.90
            && P.forecastSeconds == 10
            && P.pollIntervalMs == 10_000
            && P.preThrottleMaxResScale == 0.90
            && P.protectMinResScale == 0.50
            && P.protectMaxResScale == 0.72

        // Sanitization.
        out["sanitizeNil"] = P.sanitizeHeadroom(nil) == nil
        out["sanitizeNaN"] = P.sanitizeHeadroom(.nan) == nil
        out["sanitizeInf"] = P.sanitizeHeadroom(.infinity) == nil
        out["sanitizeNegative"] = P.sanitizeHeadroom(-0.25) == nil
        out["sanitizeZero"] = P.sanitizeHeadroom(0) == 0
        out["sanitizeAboveOne"] = P.sanitizeHeadroom(1.4) == 1.4

        // Forecast thresholds (nominal state).
        out["tierBelowWarn"] =
            P.tier(state: .nominal, headroom: 0.74) == .normal
        out["tierAtWarn"] =
            P.tier(state: .nominal, headroom: 0.75) == .preThrottle
        out["tierBelowCritical"] =
            P.tier(state: .nominal, headroom: 0.89) == .preThrottle
        out["tierAtCritical"] =
            P.tier(state: .nominal, headroom: 0.90) == .throttled
        out["tierAboveOne"] =
            P.tier(state: .nominal, headroom: 1.4) == .throttled
        out["tierInvalidForecast"] =
            P.tier(state: .nominal, headroom: .nan) == .normal

        // macOS thermalState mapping (no forecast API).
        out["stateNominal"] =
            P.tier(state: .nominal, headroom: nil) == .normal
        out["stateFairPreThrottle"] =
            P.tier(state: .fair, headroom: nil) == .preThrottle
        out["stateSerious"] =
            P.tier(state: .serious, headroom: nil) == .throttled
        out["stateCritical"] =
            P.tier(state: .critical, headroom: 0.1) == .throttled
        out["stateRawValues"] =
            P.ThermalState(processInfoRawValue: 1) == .fair
            && P.ThermalState(processInfoRawValue: 9) == nil
        out["tierOrdering"] = P.Tier.normal < P.Tier.preThrottle
            && P.Tier.preThrottle < P.Tier.throttled
        out["menuLabels"] = P.Tier.preThrottle.menuLabel
            == "Thermal: Warming"

        // Resolution profiles.
        let normal = P.resolutionProfile(
            tier: .normal, baseMinScale: 0.6, lowPowerMode: false)
        out["profileNormal"] = normal.minScale == 0.6
            && normal.maxScale == 1.0 && !normal.capOptionalPostFx
        let pre = P.resolutionProfile(
            tier: .preThrottle, baseMinScale: 0.6,
            lowPowerMode: false)
        out["profilePre"] = pre.minScale == 0.6
            && pre.maxScale == 0.90 && pre.capOptionalPostFx
            && !pre.lightweightUpscale
        let preHighBase = P.resolutionProfile(
            tier: .preThrottle, baseMinScale: 0.95,
            lowPowerMode: false)
        out["profilePreMinClamped"] = preHighBase.minScale == 0.90
        let hot = P.resolutionProfile(
            tier: .throttled, baseMinScale: 0.6,
            lowPowerMode: false)
        out["profileThrottled"] = hot.minScale == 0.50
            && hot.maxScale == 0.72 && hot.capOptionalPostFx
            && hot.lightweightUpscale
        let eco = P.resolutionProfile(
            tier: .normal, baseMinScale: 0.6, lowPowerMode: true)
        out["profileLowPower"] = eco == hot
        let badBase = P.resolutionProfile(
            tier: .normal, baseMinScale: .nan, lowPowerMode: false)
        out["profileBadBase"] = badBase.minScale == 0.5

        // Target FPS: pre-throttle maintains rate.
        out["fpsNormal120"] = P.targetFps(
            displayHz: 120, tier: .normal,
            lowPowerMode: false) == 120
        out["fpsPreMaintains"] = P.targetFps(
            displayHz: 120, tier: .preThrottle,
            lowPowerMode: false) == 120
        out["fpsThrottled30"] = P.targetFps(
            displayHz: 120, tier: .throttled,
            lowPowerMode: false) == 30
        out["fpsLowPower30"] = P.targetFps(
            displayHz: 60, tier: .normal,
            lowPowerMode: true) == 30
        out["fpsNeverAboveDisplay"] = P.targetFps(
            displayHz: 24, tier: .throttled,
            lowPowerMode: false) == 24
        out["fpsBadHzDefaults"] = P.targetFps(
            displayHz: .nan, tier: .normal,
            lowPowerMode: false) == 60

        // Poll rate limit + cache expiry.
        out["pollFirstDue"] = P.pollDecision(
            nowMs: 1_000, lastPollMs: nil,
            cachedHeadroom: nil, cachedAtMs: nil).shouldPoll
        out["pollTooSoon"] = !P.pollDecision(
            nowMs: 6_000, lastPollMs: 1_000,
            cachedHeadroom: 0.5, cachedAtMs: 1_000).shouldPoll
        out["pollAtInterval"] = P.pollDecision(
            nowMs: 11_000, lastPollMs: 1_000,
            cachedHeadroom: 0.5, cachedAtMs: 1_000).shouldPoll
        out["pollClockBackwards"] = P.pollDecision(
            nowMs: 500, lastPollMs: 1_000,
            cachedHeadroom: nil, cachedAtMs: nil).shouldPoll
        out["cacheUsableFresh"] = P.pollDecision(
            nowMs: 6_000, lastPollMs: 1_000,
            cachedHeadroom: 0.5, cachedAtMs: 1_000)
            .usableHeadroom == 0.5
        out["cacheExpired"] = P.pollDecision(
            nowMs: 40_000, lastPollMs: 35_000,
            cachedHeadroom: 0.95, cachedAtMs: 1_000)
            .usableHeadroom == nil
        out["acceptFresh"] = P.acceptReading(
            raw: 0.8, cachedHeadroom: 0.5, cachedAtMs: 0,
            nowMs: 10_000) == P.Reading(headroom: 0.8, atMs: 10_000)
        out["acceptInvalidKeepsFreshCache"] = P.acceptReading(
            raw: .nan, cachedHeadroom: 0.8, cachedAtMs: 0,
            nowMs: 10_000) == P.Reading(headroom: 0.8, atMs: 0)
        out["acceptInvalidDropsStaleCache"] = P.acceptReading(
            raw: -1, cachedHeadroom: 0.95, cachedAtMs: 0,
            nowMs: 40_000) == P.Reading(headroom: nil, atMs: nil)

        // Frame-work ledger (ADPF stand-in).
        out["targetNanos60"] =
            P.targetWorkDurationNanos(targetFps: 60) == 16_666_666
        out["targetNanos30"] =
            P.targetWorkDurationNanos(targetFps: 30) == 33_333_333
        out["targetNanos120"] =
            P.targetWorkDurationNanos(targetFps: 120) == 8_333_333
        var ledger = P.FrameWorkLedger(targetFps: 60)
        out["ledgerIgnoresNonPositive"] =
            !ledger.report(actualNanos: 0)
            && !ledger.report(actualNanos: -100)
            && ledger.reportedFrames == 0
        _ = ledger.report(actualNanos: 9_500_000)
        _ = ledger.report(actualNanos: 20_000_000)
        _ = ledger.report(actualNanos: 21_000_000)
        out["ledgerStreak"] = ledger.reportedFrames == 3
            && ledger.overBudgetStreak == 2
            && ledger.lastActualNanos == 21_000_000
        _ = ledger.report(actualNanos: 8_000_000)
        out["ledgerStreakResets"] = ledger.overBudgetStreak == 0
        ledger.updateTargetFps(30)
        out["ledgerRetarget"] =
            ledger.targetWorkDurationNanos == 33_333_333

        // Session-creation retry (Android one-shot fix).
        out["retryFirstAttempt"] = P.shouldRetrySessionCreation(
            failedAttempts: 0, lastFailureMs: nil, nowMs: 0)
        out["retryTooSoon"] = !P.shouldRetrySessionCreation(
            failedAttempts: 1, lastFailureMs: 0, nowMs: 5_000)
        out["retryAfterInterval"] = P.shouldRetrySessionCreation(
            failedAttempts: 1, lastFailureMs: 0, nowMs: 10_000)

        return out
    }
}

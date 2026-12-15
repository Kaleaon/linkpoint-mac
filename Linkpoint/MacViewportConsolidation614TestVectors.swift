// Golden checks for mirror cycle 614 (Apple PR #216
// delta over #208 / cycle 604, macOS parameters).
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacViewportConsolidation614TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacViewportConsolidation614
        typealias Q = MacViewportConsolidation604

        check(P.experimentalFilamentDefaultsKey
              == "linkpoint.experimentalFilamentEngine",
              "opt-in-key-exact")
        let stableFull = P.decideEngine(
            tier: .fullMetal, experimentalOptIn: false)
        check(stableFull.engine == .stableMetal
              && stableFull.activeTier == .fullMetal
              && !stableFull.fellBackToReduced,
              "default-stable-full-not-forced-reduced")
        let stableReduced = P.decideEngine(
            tier: .reducedMetal, experimentalOptIn: false)
        check(stableReduced.engine == .stableMetal
              && stableReduced.activeTier == .reducedMetal,
              "default-stable-reduced")
        let filament = P.decideEngine(
            tier: .fullMetal, experimentalOptIn: true)
        check(filament.engine == .experimentalFilament
              && filament.activeTier == .fullMetal,
              "opt-in-full-selects-filament")
        let ignored = P.decideEngine(
            tier: .reducedMetal, experimentalOptIn: true)
        check(ignored.engine == .stableMetal
              && ignored.activeTier == .reducedMetal
              && !ignored.fellBackToReduced,
              "opt-in-reduced-ignored-not-error")
        let fallback = P.decideEngine(
            tier: .fullMetal, experimentalOptIn: true,
            filamentInitFailed: true)
        check(fallback.engine == .stableMetal
              && fallback.requestedTier == .fullMetal
              && fallback.activeTier == .reducedMetal
              && fallback.fellBackToReduced,
              "filament-init-failure-falls-back-reduced")
        check(stableFull.remountKey != filament.remountKey,
              "opt-in-toggle-remounts")
        check(P.decideEngine(tier: .fullMetal,
                             experimentalOptIn: true).remountKey
              == filament.remountKey, "remount-key-stable")

        let off = P.viewEffects(ssao: .off, antiAliasing: .none,
                                ssrEnabled: false)
        check(!off.ssaoEnabled && off.ssaoQuality == nil
              && !off.fxaaEnabled && !off.taaEnabled
              && !off.msaaEnabled && off.msaaSampleCount == 1
              && !off.ssrEnabled, "effects-off")
        let low = P.viewEffects(ssao: .low, antiAliasing: .fxaa,
                                ssrEnabled: true)
        check(low.ssaoEnabled && low.ssaoQuality == .low
              && low.ssaoLowPassFilter == .low
              && low.ssaoUpsampling == .low
              && low.ssaoResolution == 0.5
              && low.fxaaEnabled && !low.taaEnabled
              && low.ssrEnabled, "effects-low-fxaa-ssr")
        let medium = P.viewEffects(ssao: .medium,
                                   antiAliasing: .taa,
                                   ssrEnabled: false)
        check(medium.ssaoQuality == .medium
              && medium.ssaoLowPassFilter == .medium
              && medium.ssaoUpsampling == .low
              && medium.ssaoResolution == 0.5
              && medium.taaEnabled && !medium.fxaaEnabled
              && !medium.msaaEnabled, "effects-medium-taa")
        let high = P.viewEffects(ssao: .high,
                                 antiAliasing: .msaa4x,
                                 ssrEnabled: true)
        check(high.ssaoQuality == .high
              && high.ssaoLowPassFilter == .high
              && high.ssaoUpsampling == .high
              && high.ssaoResolution == 1.0
              && high.msaaEnabled && high.msaaSampleCount == 4
              && !high.fxaaEnabled && !high.taaEnabled,
              "effects-high-msaa4x")

        check(P.ingestMode(incomingCount: 0) == .none,
              "ingest-empty-none")
        check(P.ingestMode(incomingCount: 1) == .single,
              "ingest-one-single")
        check(P.ingestMode(incomingCount: 2) == .batch,
              "ingest-many-batch")

        func ref(_ id: Int64, avatar: Bool = false,
                 hud: Bool = false) -> Q.SceneObjectRef {
            Q.SceneObjectRef(
                localId: id, fullId: nil, isHud: hud,
                isAvatar: avatar,
                distanceMeters: 2, radiusMeters: 2)
        }
        let counts = Q.lodHistogram(
            objects: [ref(1), ref(2, avatar: true),
                      ref(3, hud: true)],
            hasDiagnostics: false,
            drawDistanceMeters: 192, lodFactor: 1)
        check(counts?.total == 1 && counts?.high == 1,
              "histogram-avatar-and-hud-excluded")
        return failed
    }
}

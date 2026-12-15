import Foundation

// Mirror cycle 597 pinned vectors: PlanetRenderer budgets
// (Android PR #798). Pure Foundation; verified on this VM by
// the python replica recorded in docs/MIRROR-CYCLE-597.md
// (no Xcode — UNVERIFIED-ON-APPLE).

enum MacPlanetRendererBudget597TestVectors {
    static func pinnedVectors597() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias B = MacPlanetRendererBudget597

        out["constants"] = B.constrainedTerrainResolution == 24
            && B.constrainedSeaResolution == 16
            && B.fullTerrainResolution == 48
            && B.fullSeaResolution == 32
            && B.vertexCount(terrain: 24, sea: 16) == 5_484
            && B.vertexCount(terrain: 48, sea: 32) == 20_940
            && B.frameIntervalNs == 33_333_333
            && B.frameToleranceNs == 2_000_000

        // Constrained: reduced mesh/AA/dither, MSAA 1, cap, 0.60-1.
        let constrained = B.resolveProfile(deviceTier: .constrained)
        out["constrained"] = constrained.terrainResolution == 24
            && constrained.seaResolution == 16
            && constrained.vertexCount == 5_484
            && constrained.postProcessingEnabled
            && !constrained.fxaaEnabled
            && !constrained.taaEnabled
            && !constrained.temporalDitheringEnabled
            && constrained.msaaSampleCap == 1
            && constrained.capTo30Fps
            && constrained.capReasons == [.constrainedTier]
            && constrained.minScale == 0.60
            && constrained.maxScale == 1.0

        // Standard/high normal: full mesh, AA on, no cap, 0.70-1.
        var standardOK = true
        for tier in [MacPlanetDeviceTier597.standard, .highEnd] {
            let p = B.resolveProfile(deviceTier: tier)
            standardOK = standardOK && p.terrainResolution == 48
                && p.seaResolution == 32 && p.vertexCount == 20_940
                && p.fxaaEnabled && p.taaEnabled
                && p.temporalDitheringEnabled
                && p.msaaSampleCap == nil && !p.capTo30Fps
                && p.minScale == 0.70 && p.maxScale == 1.0
        }
        out["standardHigh"] = standardOK

        // Thermal: pre-throttle caps scale only; throttled also
        // drops AA/dither, forces MSAA 1 and caps FPS at 0.50-0.72.
        let pre = B.resolveProfile(deviceTier: .standard,
                                   thermalTier: .preThrottle)
        let throttled = B.resolveProfile(deviceTier: .highEnd,
                                         thermalTier: .throttled)
        out["thermal"] = pre.fxaaEnabled && !pre.capTo30Fps
            && pre.maxScale == 0.90 && pre.minScale == 0.70
            && !throttled.fxaaEnabled && !throttled.taaEnabled
            && throttled.msaaSampleCap == 1 && throttled.capTo30Fps
            && throttled.capReasons == [.thermalThrottled]
            && throttled.minScale == 0.50
            && throttled.maxScale == 0.72
            && !throttled.highQualityUpscaling

        // Low Power Mode + occlusion cap; unified mesh resolver:
        // low power and Low quality force 24/16 on any tier,
        // Low-Mid 36/24 (origin profile/mesh disagreement fixed).
        let lowPower = B.resolveProfile(deviceTier: .standard,
                                        lowPowerMode: true)
        let occluded = B.resolveProfile(deviceTier: .standard,
                                        windowOccluded: true)
        let lowMid = B.resolveProfile(deviceTier: .standard,
                                      quality: .lowMid)
        let low = B.resolveProfile(deviceTier: .highEnd,
                                   quality: .low)
        out["powerOcclusionMesh"] = lowPower.capTo30Fps
            && lowPower.capReasons == [.lowPowerMode]
            && lowPower.terrainResolution == 24
            && lowPower.minScale == 0.50
            && lowPower.maxScale == 0.72
            && occluded.capReasons == [.windowOccluded]
            && occluded.terrainResolution == 48
            && lowMid.terrainResolution == 36
            && lowMid.seaResolution == 24
            && low.terrainResolution == 24
            && low.seaResolution == 16

        // Pacing: 60 Hz vsyncs capped render 30 of 60; uncapped
        // render all 60; first frame and clock regression render.
        func renderedCount(cap: Bool) -> Int {
            var rendered = 0
            var last: Int64?
            for tick in 0..<60 {
                let t = 1_000_000_000 + Int64(tick) * 16_666_667
                if B.shouldRenderFrame(frameTimeNs: t,
                                       lastRenderedFrameNs: last,
                                       capTo30Fps: cap) {
                    rendered += 1
                    last = t
                }
            }
            return rendered
        }
        out["pacing"] = renderedCount(cap: true) == 30
            && renderedCount(cap: false) == 60
            && B.shouldRenderFrame(frameTimeNs: 5,
                                   lastRenderedFrameNs: nil,
                                   capTo30Fps: true)
            && B.shouldRenderFrame(frameTimeNs: 5,
                                   lastRenderedFrameNs: 9,
                                   capTo30Fps: true)

        // Remesh is explicit and deferred while occluded.
        out["remesh"] = B.remeshPlan(builtTerrain: 48, builtSea: 32,
                                     profile: constrained,
                                     windowOccluded: false)
                == .rebuildNow
            && B.remeshPlan(builtTerrain: 48, builtSea: 32,
                            profile: constrained,
                            windowOccluded: true)
                == .rebuildWhenWindowVisible
            && B.remeshPlan(builtTerrain: 24, builtSea: 16,
                            profile: constrained,
                            windowOccluded: false) == .none

        // Pre-flight: unsupported never inits or constructs,
        // reason preserved, Leave always enabled.
        let ok = macPlanetPreFlight597(metalDeviceAvailable: true,
                                       filamentInitError: nil)
        let noMetal = macPlanetPreFlight597(
            metalDeviceAvailable: false, filamentInitError: nil)
        let failed = macPlanetPreFlight597(
            metalDeviceAvailable: true,
            filamentInitError: "libfilament missing")
        out["preFlight"] = ok == .supported
            && ok.mayInitialiseNativeGraphics && ok.notice == nil
            && noMetal == .metalUnavailable
            && !noMetal.mayInitialiseNativeGraphics
            && !noMetal.mayConstructRenderer
            && noMetal.leaveControlEnabled
            && failed == .filamentInitFailed(
                reason: "libfilament missing")
            && !failed.mayConstructRenderer
            && failed.leaveControlEnabled

        // Trim registry: planet + SL windows coexist, coalesce
        // to max tier, SL-only invalidation, drain plans, and
        // destroy/unregister touch only their own window.
        var registry = MacRenderTrimRegistry597()
        registry.register(windowID: "planet-1", kind: .planet)
        registry.register(windowID: "sl-1", kind: .secondLife)
        registry.setStarted(windowID: "planet-1", started: true)
        let reached = registry.dispatchTrim(tier: .moderate)
        _ = registry.dispatchTrim(tier: .aggressive)
        _ = registry.dispatchTrim(tier: .normal)
        let coalesced = registry.pendingTier(windowID: "planet-1")
            == .aggressive
            && registry.pendingTier(windowID: "sl-1") == .aggressive
        let planetDrain = registry.drainPlan(windowID: "planet-1")
        let slDrain = registry.drainPlan(windowID: "sl-1")
        registry.register(windowID: "planet-2", kind: .planet)
        registry.destroy(windowID: "planet-2")
        let reachedAfterDestroy = registry.dispatchTrim(tier: .normal)
        out["trimRegistry"] = reached == 2 && coalesced
            && planetDrain == .drainOnNextFrame(tier: .aggressive)
            && slDrain == .drainNowWithFlush(tier: .aggressive)
            && registry.invalidateGpuCachesWindowIDs() == ["sl-1"]
            && reachedAfterDestroy == 2
            && registry.drainPlan(windowID: "planet-2")
                == .droppedAfterDestroy
            && registry.unregister(windowID: "planet-1")
            && registry.pendingTier(windowID: "sl-1") == .normal
            && !registry.unregister(windowID: "missing")

        out["tiers"] = MacRenderTrimTier597.normal
                < MacRenderTrimTier597.moderate
            && MacRenderTrimTier597.aggressive.isAggressive
            && !MacRenderTrimTier597.moderate.isAggressive
            && constrained.menuLabel.contains("30 FPS")
            && !occluded.menuLabel.isEmpty

        return out
    }
}

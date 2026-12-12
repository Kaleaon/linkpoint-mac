import Foundation

// Mirror cycle 471 (macOS) pinned vectors: Android
// PR #295 AsyncMaterialPreloadAndStagedInitTest contract
// translated (core/optional partition, staged plan +
// cancellation checkpoints, attach guards, frame compile
// budget + failure memoization, deferred GPU gates,
// atomic cache write). First Xcode run must execute
// pinnedVectors471(); UNVERIFIED-ON-APPLE.

public enum MacStagedMaterialPreloadTestVectors471 {
    public static func pinnedVectors471() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacStagedMaterialPreload471

        // Partition: exact 13 core / 7 optional, disjoint,
        // union == cycle-466 canonical 20.
        check("core-count", P.coreMaterialNames.count == 13)
        check("optional-count",
              P.optionalMaterialNames.count == 7)
        check("core-first-last",
              P.coreMaterialNames.first == "prim"
                  && P.coreMaterialNames.last == "stars")
        check("optional-exact",
              P.optionalMaterialNames == [
                  "beacon", "prim_lit_skinned",
                  "prim_lit_skinned_mask",
                  "prim_unlit_skinned", "aurora_sky",
                  "god_rays", "weather_precip"])
        check("partition-disjoint",
              Set(P.coreMaterialNames)
                  .isDisjoint(with: P.optionalMaterialNames))
        check("partition-canonical466",
              Set(P.coreMaterialNames + P.optionalMaterialNames)
                  == Set(MacMaterialPrecompilePolicy466
                      .canonicalNames))
        check("is-core-optional",
              P.isCore("terrain") && !P.isCore("beacon")
                  && P.isOptional("god_rays")
                  && !P.isOptional("sky"))

        // Attach side-effect classification.
        check("beacon-upgrade",
              P.attachUpgradesFallback("beacon")
                  && !P.attachUpgradesFallback("aurora_sky"))
        check("skinned-resync",
              P.attachForcesSkinnedResync("prim_lit_skinned")
                  && P.attachForcesSkinnedResync(
                      "prim_unlit_skinned")
                  && !P.attachForcesSkinnedResync("beacon"))
        check("lazy-instances",
              P.lazyInstanceMaterialNames
                  == ["aurora_sky", "god_rays"])

        // Deferred GPU gates.
        check("weather-gate",
              P.shouldAllocateWeatherGpu(
                  precipitationActive: true,
                  weatherPrecipAttached: true)
                  && !P.shouldAllocateWeatherGpu(
                      precipitationActive: true,
                      weatherPrecipAttached: false)
                  && !P.shouldAllocateWeatherGpu(
                      precipitationActive: false,
                      weatherPrecipAttached: true))
        check("stereo-gate",
              P.shouldAllocateStereoRefraction(
                  stereoPreviewEnabled: true,
                  viewportWidth: 2)
                  && !P.shouldAllocateStereoRefraction(
                      stereoPreviewEnabled: true,
                      viewportWidth: 1)
                  && !P.shouldAllocateStereoRefraction(
                      stereoPreviewEnabled: false,
                      viewportWidth: 1920))

        // Atomic cache write policy.
        check("cache-temp-name",
              P.tempCacheFileName(forCacheFile: "beacon.filamat")
                  == "beacon.filamat.tmp")
        check("cache-steps-ok",
              P.cacheWriteSteps(renameSucceeded: true)
                  == [.writeTemp, .renameTempOverCache])
        check("cache-steps-fail",
              P.cacheWriteSteps(renameSucceeded: false)
                  == [.writeTemp,
                      .deleteTempOnRenameFailure])

        // Staged plan: full sequence shape.
        let full = P.stagePlan(needsCorePreload: true,
                               shouldStageOptional: true)
        check("plan-full-count",
              full.count == 2 + 3 + 7 * 4)
        check("plan-full-head",
              Array(full.prefix(5)) == [
                  .checkCancellation, .preloadCorePayloads,
                  .checkCancellation, .createEngine,
                  .publishEngine])
        check("plan-first-optional",
              Array(full[5..<9]) == [
                  .checkCancellation,
                  .prepareOptional("beacon"),
                  .checkCancellation,
                  .attachOptional("beacon")])
        check("plan-last-optional",
              full.last == .attachOptional("weather_precip"))
        // No core preload: engine created with nil payloads.
        check("plan-no-preload",
              P.stagePlan(needsCorePreload: false,
                          shouldStageOptional: false)
                  == [.checkCancellation, .createEngine,
                      .publishEngine])
        // Optional staging gated off after publish.
        check("plan-no-optional",
              P.stagePlan(needsCorePreload: true,
                          shouldStageOptional: false).count == 5)

        // Attach registry guards, Android order.
        var reg = MacOptionalMaterialRegistry471()
        func payload(_ name: String, _ bytes: Int)
            -> MacPreparedMaterialPayload471 {
            MacPreparedMaterialPayload471(
                name: name, byteCount: bytes, elapsedMs: 3,
                source: .diskCache)
        }
        check("attach-ok", reg.attach(payload("beacon", 34162)))
        check("attach-twice-refused",
              !reg.attach(payload("beacon", 34162)))
        check("attach-core-refused",
              !reg.attach(payload("prim", 42170)))
        check("attach-unknown-refused",
              !reg.attach(payload("nope", 10)))
        check("attach-empty-refused",
              !reg.attach(payload("god_rays", 0))
                  && !reg.isAttached("god_rays"))
        reg.destroy()
        check("attach-after-destroy-refused",
              !reg.attach(payload("god_rays", 40032))
                  && reg.attached.isEmpty && reg.destroyed)
        reg.resetForBackendSwitch()
        check("attach-after-switch",
              !reg.destroyed
                  && reg.attach(payload("god_rays", 40032)))

        // Frame compile budget: beginFrame(2), warmUpNext(1).
        var budget = MacStagedCompileBudget471()
        check("budget-defaults",
              P.defaultFrameCompileBudget == 2
                  && P.defaultWarmUpPerFrame == 1)
        check("warmup-first",
              budget.warmUpCandidates() == ["beacon"])
        budget.recordAttempt("beacon", succeeded: true)
        check("warmup-next",
              budget.warmUpCandidates()
                  == ["prim_lit_skinned"])
        budget.recordAttempt("prim_lit_skinned",
                             succeeded: false)
        // Budget exhausted (2/frame): no warm-up, no demand.
        check("budget-exhausted",
              budget.warmUpCandidates().isEmpty
                  && !budget.mayCompileOnDemand("aurora_sky"))
        budget.beginFrame()
        // Failure memoized: never retried on demand/warm-up.
        check("failure-memoized",
              !budget.mayCompileOnDemand("prim_lit_skinned")
                  && budget.warmUpCandidates()
                      == ["prim_lit_skinned_mask"])
        check("pending-deferred",
              budget.hasPendingDeferred())
        check("demand-ok",
              budget.mayCompileOnDemand("aurora_sky"))

        return failures
    }
}

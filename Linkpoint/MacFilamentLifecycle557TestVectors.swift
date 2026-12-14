import Foundation

// Mirror cycle 557 (macOS) test vectors for
// MacFilamentLifecycle557 (Android PR #549).
// Pure goldens; run from a debug harness or XCTest
// once Xcode proof lands. UNVERIFIED-ON-APPLE.

public enum MacFilamentLifecycle557TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // Skybox attach gating.
        check("installAttaches",
              MacSkyboxLifecycle557.installSteps(
                  backdropOverridesWorldSky: false)
                  == [.installNewSkyboxInScene,
                      .destroyOldSkybox])
        check("installGatedByBackdrop",
              MacSkyboxLifecycle557.installSteps(
                  backdropOverridesWorldSky: true)
                  == [.destroyOldSkybox])
        check("backdropExitRestoresFirst",
              MacSkyboxLifecycle557.backdropExitSteps()
                  == [.restoreActiveSkyboxInScene,
                      .destroyStudioSkybox])
        check("teardownStudioClearsFirst",
              MacSkyboxLifecycle557.teardownSteps(
                  studioBackdropActive: true)
                  == [.clearSceneSkybox,
                      .destroyStudioSkybox])
        check("teardownWorldClearsFirst",
              MacSkyboxLifecycle557.teardownSteps(
                  studioBackdropActive: false)
                  == [.clearSceneSkybox, .destroyOldSkybox])

        // Refraction detach-before-destroy, both paths.
        check("refractionDestroyOrder",
              MacRefractionLifecycle557.destroyTargetSteps(
                  hasTarget: true)
                  == [.detachViewRenderTarget,
                      .destroyRenderTarget,
                      .destroyColorTexture,
                      .destroyDepthTexture])
        check("refractionDestroyIdempotent",
              MacRefractionLifecycle557.destroyTargetSteps(
                  hasTarget: false)
                  == [.detachViewRenderTarget])

        // Water buffer swap ordering + failure paths.
        let ok = MacWaterBufferSwap557.steps(
            allocationSucceeded: true,
            hasRenderableInstance: true, bindSucceeded: true)
        check("swapOutcome", ok.outcome == .swapped)
        check("swapOrder",
              ok.steps == [.allocateNewBuffers,
                           .bindNewGeometry,
                           .swapBufferReferences,
                           .destroyOldBuffers])
        let bindFail = MacWaterBufferSwap557.steps(
            allocationSucceeded: true,
            hasRenderableInstance: true,
            bindSucceeded: false)
        check("bindFailKeepsOld",
              bindFail.outcome == .bindFailedKeptOld
                  && bindFail.steps.contains(.destroyNewBuffers)
                  && !bindFail.steps.contains(.destroyOldBuffers))
        let noInst = MacWaterBufferSwap557.steps(
            allocationSucceeded: true,
            hasRenderableInstance: false,
            bindSucceeded: false)
        check("noInstanceDefers",
              noInst.outcome == .noInstanceDeferred
                  && !noInst.steps.contains(.destroyOldBuffers)
                  && !noInst.steps.contains(
                      .swapBufferReferences))
        let allocFail = MacWaterBufferSwap557.steps(
            allocationSucceeded: false,
            hasRenderableInstance: true,
            bindSucceeded: false)
        check("allocFailKeepsOld",
              allocFail.outcome == .allocationFailedKeptOld
                  && allocFail.steps.last == .keepOldBinding)

        // FOV preservation across resize.
        let custom = MacResizeProjection557.resolve(
            customFovDegrees: 75, lastAppliedFov: 60,
            width: 1600, height: 900)
        check("customFovPreserved", custom.fovDegrees == 75)
        check("lastAppliedSynced",
              custom.lastAppliedFov == 75)
        check("aspect", abs(custom.aspect - 16.0 / 9.0) < 1e-9)
        let nan = MacResizeProjection557.resolve(
            customFovDegrees: .nan, lastAppliedFov: 72,
            width: 800, height: 600)
        check("nanFallsBackToLast", nan.fovDegrees == 72)
        let inf = MacResizeProjection557.resolve(
            customFovDegrees: .infinity,
            lastAppliedFov: nil, width: 800, height: 0)
        check("infFallsBackToDefault", inf.fovDegrees == 60)
        check("zeroHeightAspectSafe", inf.aspect == 800)
        let clamped = MacResizeProjection557.resolve(
            customFovDegrees: 300, lastAppliedFov: nil,
            width: 100, height: 100)
        check("fovClampedHigh", clamped.fovDegrees == 170)
        let clampedLow = MacResizeProjection557.resolve(
            customFovDegrees: 1, lastAppliedFov: nil,
            width: 100, height: 100)
        check("fovClampedLow", clampedLow.fovDegrees == 10)

        return failures
    }
}

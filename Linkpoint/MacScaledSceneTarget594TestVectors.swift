import Foundation

// Mirror cycle 594 pinned vectors: scaled-scene render target
// (Android PR #662). Pure Foundation; verified on this VM by the
// python replica recorded in docs/MIRROR-CYCLE-594.md (no Xcode —
// UNVERIFIED-ON-APPLE).

enum MacScaledSceneTarget594TestVectors {
    static func pinnedVectors594() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias C = MacRenderScaleController594
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 0.0001
        }
        func profile(_ enabled: Bool = true, _ lo: Float,
                     _ hi: Float) -> MacRenderScaleProfile594 {
            MacRenderScaleProfile594(
                enabled: enabled, minScale: lo, maxScale: hi,
                highQualityUpscaling: true)
        }

        out["constants"] = C.minScale == 0.50 && C.maxScale == 1.00
            && C.hysteresisBand == 0.03
            && C.loadPressureRatio == 1.08
            && C.defaultCooldownNanos == 500_000_000
            && C.discreteSteps
                == [0.50, 0.65, 0.72, 0.80, 0.90, 1.00]

        // Quantization (origin test values) + tie-to-lower +
        // non-finite fails closed to 1.00, not the origin's 0.50.
        out["quantize"] = near(C.quantizeScale(0.42), 0.50)
            && near(C.quantizeScale(0.65), 0.65)
            && near(C.quantizeScale(0.72), 0.72)
            && near(C.quantizeScale(0.81), 0.80)
            && near(C.quantizeScale(0.90), 0.90)
            && near(C.quantizeScale(0.98), 1.00)
            && near(C.quantizeScale(0.575), 0.50)
            && near(C.quantizeScale(.nan), 1.00)
            && near(C.quantizeScale(.infinity), 1.00)

        // Target resolution: disabled/broken/unsupported = 1.00;
        // load pressure square-root correction clamped to profile.
        out["targetScale"] =
            near(C.resolveTargetScale(
                profile: profile(false, 0.60, 0.90),
                offscreenSupported: true, targetBroken: false,
                emaFrameTimeMs: 30, targetFrameTimeMs: 16.67), 1.00)
            && near(C.resolveTargetScale(
                profile: profile(0.60, 0.90),
                offscreenSupported: false, targetBroken: false,
                emaFrameTimeMs: 30, targetFrameTimeMs: 16.67), 1.00)
            && near(C.resolveTargetScale(
                profile: profile(0.60, 0.90),
                offscreenSupported: true, targetBroken: true,
                emaFrameTimeMs: 30, targetFrameTimeMs: 16.67), 1.00)
            && near(C.resolveTargetScale(
                profile: profile(0.60, 0.90),
                offscreenSupported: true, targetBroken: false,
                emaFrameTimeMs: 16, targetFrameTimeMs: 16.67), 0.90)
            && near(C.resolveTargetScale(
                profile: profile(0.60, 0.90),
                offscreenSupported: true, targetBroken: false,
                emaFrameTimeMs: 26.67, targetFrameTimeMs: 16.67),
                0.7906)
            && near(C.resolveTargetScale(
                profile: profile(0.60, 0.90),
                offscreenSupported: true, targetBroken: false,
                emaFrameTimeMs: .nan, targetFrameTimeMs: 16.67),
                0.90)

        // Controller walk (origin test sequence): first transition
        // immediate, cooldown holds, expiry applies, forced mode
        // switch bypasses, return to full after cooldown.
        let controller = C()
        let t0: Int64 = 1_000_000_000
        let balanced = profile(0.60, 0.90)
        let conserve = profile(0.50, 0.72)
        let full = profile(0.70, 1.00)
        let step1 = controller.update(
            profile: balanced, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0)
        let step2 = controller.update(
            profile: conserve, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 24,
            targetFrameTimeMs: 16.67, nowNanos: t0 + 100_000_000)
        let step3 = controller.update(
            profile: conserve, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0 + 500_000_000)
        let step4 = controller.update(
            profile: profile(0.65, 0.65), offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67,
            nowNanos: t0 + 516_000_000, forceImmediate: true)
        let step5 = controller.update(
            profile: full, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 14,
            targetFrameTimeMs: 16.67, nowNanos: t0 + 1_100_000_000)
        out["controllerWalk"] = near(step1.scale, 0.90)
            && step1.decision == .applied
            && near(step2.scale, 0.90)
            && step2.decision == .heldByCooldown
            && near(step3.scale, 0.72)
            && step3.decision == .applied
            && near(step4.scale, 0.65)
            && step4.decision == .applied
            && near(step5.scale, 1.00)
            && !step5.rendersOffscreen
            && step1.appliedPercent == 90
            && step3.appliedPercent == 72

        // Broken/unsupported falls back immediately even inside
        // the cooldown; clock regression holds instead of the
        // origin's bypass.
        let fallback = C()
        _ = fallback.update(
            profile: balanced, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0)
        let broken = fallback.update(
            profile: balanced, offscreenSupported: true,
            targetBroken: true, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0 + 1_000_000)
        let regressed = C()
        _ = regressed.update(
            profile: balanced, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0)
        let held = regressed.update(
            profile: conserve, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0 - 5_000_000)
        out["fallbackAndClock"] = near(broken.scale, 1.00)
            && broken.decision == .directFallback
            && near(held.scale, 0.90)
            && held.decision == .heldByClockRegression

        // Hysteresis quirk pinned: the 0.03 band is narrower than
        // half of every ladder gap, so a raw target inside the
        // band always quantizes back to the current step and the
        // decision surfaces as alreadyAtTarget (origin behaviour).
        let hyst = C()
        _ = hyst.update(
            profile: balanced, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0)
        let small = hyst.update(
            profile: profile(0.60, 0.92), offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: 16,
            targetFrameTimeMs: 16.67, nowNanos: t0 + 600_000_000)
        out["hysteresis"] = near(small.scale, 0.90)
            && small.decision == .alreadyAtTarget

        // Scaled dimensions: even, floored, capped at native.
        let dims = C.scaledDimensions(
            nativeWidth: 2560, nativeHeight: 1440, scale: 0.72)
        let native = C.scaledDimensions(
            nativeWidth: 2560, nativeHeight: 1440, scale: 1.00)
        let tiny = C.scaledDimensions(
            nativeWidth: 20, nativeHeight: 20, scale: 0.50)
        out["scaledDimensions"] = dims.width == 1842
            && dims.height == 1036
            && native.width == 2560 && native.height == 1440
            && tiny.width == 16 && tiny.height == 16

        // Effective draw distance (origin test values).
        out["drawDistance"] =
            near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 160, drawDistanceScale: 1),
                160)
            && near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 160,
                drawDistanceScale: 0.80), 128)
            && near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 160,
                drawDistanceScale: 0.60), 96)
            && near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 80,
                drawDistanceScale: 0.60), 64)
            && near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 64,
                drawDistanceScale: 0.60), 64)
            && near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 48,
                drawDistanceScale: 0.60), 48)
            && near(C.effectiveDrawDistanceMeters(
                userDrawDistanceMeters: 160,
                drawDistanceScale: .nan), 160)

        // Allocation plans: scaled-only allocates scene alone;
        // bloom/DoF only when active; unsupported/broken/tiny/
        // oversize allocate nothing; broken retry only when
        // forced.
        typealias Plan = MacOffscreenAllocationPlan594
        let scaledOnly = Plan.resolve(
            offscreenSupported: true, targetBroken: false,
            sceneWidth: 1842, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: false,
            wantDofDepth: false, depthTextureSupported: true,
            hdrScene: false, generation: 7, forceImmediate: false)
        let fullPost = Plan.resolve(
            offscreenSupported: true, targetBroken: false,
            sceneWidth: 1842, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: true,
            wantDofDepth: true, depthTextureSupported: true,
            hdrScene: true, generation: 7, forceImmediate: false)
        let noDepth = Plan.resolve(
            offscreenSupported: true, targetBroken: false,
            sceneWidth: 1842, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: true,
            wantDofDepth: true, depthTextureSupported: false,
            hdrScene: false, generation: 7, forceImmediate: false)
        let brokenPlan = Plan.resolve(
            offscreenSupported: true, targetBroken: true,
            sceneWidth: 1842, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: true,
            wantDofDepth: true, depthTextureSupported: true,
            hdrScene: false, generation: 7, forceImmediate: false)
        let retryPlan = Plan.resolve(
            offscreenSupported: true, targetBroken: true,
            sceneWidth: 1842, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: false,
            wantDofDepth: false, depthTextureSupported: true,
            hdrScene: false, generation: 8, forceImmediate: true)
        let tinyPlan = Plan.resolve(
            offscreenSupported: true, targetBroken: false,
            sceneWidth: 8, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: false,
            wantDofDepth: false, depthTextureSupported: true,
            hdrScene: false, generation: 7, forceImmediate: false)
        let hugePlan = Plan.resolve(
            offscreenSupported: true, targetBroken: false,
            sceneWidth: 20000, sceneHeight: 1036,
            wantOffscreenScene: true, wantBloom: false,
            wantDofDepth: false, depthTextureSupported: true,
            hdrScene: false, generation: 7, forceImmediate: false)
        out["allocationPlans"] = scaledOnly.allocateSceneTarget
            && !scaledOnly.allocateBloomTargets
            && !scaledOnly.allocateDofTargets
            && !scaledOnly.allocateDepthTexture
            && scaledOnly.sceneFormat == .bgra8Unorm
            && scaledOnly.storageIsPrivate
            && fullPost.allocateBloomTargets
            && fullPost.allocateDofTargets
            && fullPost.allocateDepthTexture
            && fullPost.halfWidth == 921
            && fullPost.halfHeight == 518
            && fullPost.sceneFormat == .rgba16Float
            && fullPost.depthFormat == .depth32Float
            && noDepth.allocateBloomTargets
            && !noDepth.allocateDofTargets
            && !brokenPlan.allocateSceneTarget
            && !brokenPlan.mayRetryBrokenTarget
            && retryPlan.allocateSceneTarget
            && retryPlan.mayRetryBrokenTarget
            && !tinyPlan.allocateSceneTarget
            && !hugePlan.allocateSceneTarget

        // Lifetime: same generation/size reuses; effect toggle
        // adjusts; resize (new generation) reallocates; direct
        // plan renders direct.
        out["reuse"] =
            scaledOnly.reuseDecision(allocated: scaledOnly)
                == .reuse
            && fullPost.reuseDecision(allocated: scaledOnly)
                == .adjustEffectTargets
            && retryPlan.reuseDecision(allocated: scaledOnly)
                == .reallocateAll
            && brokenPlan.reuseDecision(allocated: scaledOnly)
                == .renderDirect
            && scaledOnly.reuseDecision(allocated: nil)
                == .reallocateAll

        // Composite: bilinear to native backing pixels, HUD
        // native, stale generation yields no composite.
        let composite = MacCompositePlan594.resolve(
            plan: scaledOnly, nativeWidth: 2560, nativeHeight: 1440,
            currentGeneration: 7)
        let stale = MacCompositePlan594.resolve(
            plan: scaledOnly, nativeWidth: 2560, nativeHeight: 1440,
            currentGeneration: 8)
        out["composite"] = composite?.sourceWidth == 1842
            && composite?.destinationWidth == 2560
            && composite?.bilinear == true
            && composite?.hudAtNativeResolution == true
            && stale == nil

        return out
    }
}

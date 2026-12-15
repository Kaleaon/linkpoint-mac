// MacScaledSceneTarget594.swift
// Mirror cycle 594 (macOS): Android PR #662 offscreen scaled-scene
// FBO, translated to Metal render targets in macOS parameters.
//
// Origin contract (GlesRenderScaleController + GlesPostBloomPass
// allocation plan + GlesWorldRenderer wiring): the 3D scene renders
// into an offscreen target at a discrete, governor-driven render
// scale (0.50/0.65/0.72/0.80/0.90/1.00) snapped with a 0.03
// hysteresis band and a 500 ms transition cooldown so load
// fluctuations never reallocate the target per frame; bloom/DoF
// half-resolution targets allocate only when those effects are
// active; without post-processing the scaled scene is bilinearly
// upscaled to the native viewport and the HUD then draws at full
// native resolution; unsupported/broken offscreen falls back
// immediately to 1.00 direct rendering; effective draw distance is
// governor-scaled with a 64 m floor without mutating the user's
// setting; telemetry reports the real applied scale percent.
//
// macOS translation (never an iOS/Android copy): each NSWindow owns
// its controller and targets (multi-window desktop; windows on
// different displays have different backing scale factors, so a
// window moved between Retina and non-Retina displays, a live-resize
// end, or a View-menu Dynamic Resolution toggle is an explicit
// force-immediate transition, while intermediate live-resize sizes
// ride the cooldown). The composite is a Metal blit / bilinear
// scale into the window's drawable; SwiftUI/HUD overlays composite
// afterwards at native backing pixels. No new entitlements: render
// targets are in-process GPU allocations under the existing
// sandbox. Credited, not redone: GraphicsQualitySettings already
// resolves the dynamic-resolution profile (enabled/min/max) and
// AdaptiveQuality already governs quality tiers; this file adds the
// discrete scale controller, allocation/composite plans, lifetime
// rules, and draw-distance/telemetry parity #662 introduced.
//
// Origin defects NOT copied:
// - Non-finite inputs: NaN raw scale silently quantized to the
//   0.50 floor and NaN frame times silently meant "no load". Here
//   non-finite scale/profile values fail closed to 1.00 direct
//   rendering and non-finite timings mean no load scaling.
// - Clock regression bypassed the cooldown (negative elapsed was
//   outside `0 until cooldown`). Here a regressed clock holds the
//   current scale unless forced or falling back.
// - A broken FBO latched forever. Here the broken latch is
//   per-window and an explicit force-immediate event (resize end,
//   display move, menu toggle) may retry allocation once; ordinary
//   frames never retry, so no per-frame allocation storm.
// - No maximum-dimension guard. Allocation fails closed above the
//   Metal texture dimension cap instead of requesting an
//   unallocatable target.
// - Bloom/DoF targets could outlive the scene target they were
//   sized from. Plans carry a generation token: any scene resize
//   invalidates half-resolution targets from an older generation.

import Foundation

/// Resolved dynamic-resolution profile for one window, mirroring
/// the shape GraphicsQualitySettings already produces.
public struct MacRenderScaleProfile594: Equatable {
    public var enabled: Bool
    public var minScale: Float
    public var maxScale: Float
    public var highQualityUpscaling: Bool

    public init(enabled: Bool, minScale: Float, maxScale: Float,
                highQualityUpscaling: Bool) {
        self.enabled = enabled
        self.minScale = minScale
        self.maxScale = maxScale
        self.highQualityUpscaling = highQualityUpscaling
    }
}

/// Why a scale decision came out the way it did (status line/log).
public enum MacRenderScaleDecision594: Equatable {
    case applied
    case alreadyAtTarget
    case heldByHysteresis
    case heldByCooldown
    case heldByClockRegression
    case directFallback
}

public struct MacRenderScaleResult594: Equatable {
    public var scale: Float
    public var decision: MacRenderScaleDecision594
    /// True when the scene must render offscreen and composite;
    /// false means render straight into the drawable at 1.00.
    public var rendersOffscreen: Bool { scale < 0.999 }
    /// Real applied scale for telemetry (origin parity:
    /// stats.maxRenderScalePercent tracks the applied scale).
    public var appliedPercent: Int { Int((scale * 100).rounded()) }
}

/// Per-window discrete render-scale controller. One instance per
/// NSWindow; never shared across windows or displays.
public final class MacRenderScaleController594 {
    public static let minScale: Float = 0.50
    public static let maxScale: Float = 1.00
    public static let hysteresisBand: Float = 0.03
    public static let loadPressureRatio: Float = 1.08
    public static let defaultCooldownNanos: Int64 = 500_000_000
    public static let discreteSteps: [Float] =
        [0.50, 0.65, 0.72, 0.80, 0.90, 1.00]

    private let cooldownNanos: Int64
    public private(set) var activeScale: Float = 1.00
    private var lastTransitionNanos: Int64 = 0
    private var hasTransitioned = false

    public init(cooldownNanos: Int64 =
                MacRenderScaleController594.defaultCooldownNanos) {
        self.cooldownNanos = max(0, cooldownNanos)
    }

    public func reset() {
        activeScale = 1.00
        lastTransitionNanos = 0
        hasTransitioned = false
    }

    /// Snap a raw scale onto the discrete ladder. Ties resolve to
    /// the lower step (origin behaviour, pinned). Non-finite input
    /// fails closed to 1.00 instead of the origin's silent 0.50.
    public static func quantizeScale(_ rawScale: Float) -> Float {
        guard rawScale.isFinite else { return maxScale }
        let clamped = min(max(rawScale, minScale), maxScale)
        var best = discreteSteps[0]
        var bestDistance = abs(clamped - best)
        for candidate in discreteSteps.dropFirst() {
            let distance = abs(clamped - candidate)
            if distance < bestDistance {
                best = candidate
                bestDistance = distance
            }
        }
        return best
    }

    /// Raw (pre-quantization) target scale for a profile under
    /// load. Fill rate scales quadratically with linear scale, so
    /// the load correction is a square root (origin parity).
    public static func resolveTargetScale(
        profile: MacRenderScaleProfile594,
        offscreenSupported: Bool,
        targetBroken: Bool,
        emaFrameTimeMs: Float,
        targetFrameTimeMs: Float
    ) -> Float {
        guard offscreenSupported, !targetBroken, profile.enabled,
              profile.minScale.isFinite, profile.maxScale.isFinite
        else { return maxScale }
        let ceiling = min(max(profile.maxScale, minScale), maxScale)
        let floor = min(max(profile.minScale, minScale), ceiling)
        if emaFrameTimeMs.isFinite, targetFrameTimeMs.isFinite,
           emaFrameTimeMs > 0, targetFrameTimeMs > 0,
           emaFrameTimeMs > targetFrameTimeMs * loadPressureRatio {
            let loadScale = (targetFrameTimeMs / emaFrameTimeMs)
                .squareRoot()
            return min(ceiling, min(max(loadScale, floor), ceiling))
        }
        return ceiling
    }

    /// Resolve the scale for the next frame of this window.
    /// `forceImmediate` is for explicit macOS events only: live-
    /// resize end, display/backing-scale change, View-menu toggle,
    /// Battery-Saver-equivalent mode switch. Ordinary frames pass
    /// false and ride hysteresis + cooldown.
    public func update(
        profile: MacRenderScaleProfile594,
        offscreenSupported: Bool,
        targetBroken: Bool,
        emaFrameTimeMs: Float,
        targetFrameTimeMs: Float,
        nowNanos: Int64,
        forceImmediate: Bool = false
    ) -> MacRenderScaleResult594 {
        if !offscreenSupported || targetBroken {
            if activeScale != 1.00 {
                activeScale = 1.00
                lastTransitionNanos = nowNanos
                hasTransitioned = true
            }
            return MacRenderScaleResult594(
                scale: 1.00, decision: .directFallback)
        }
        let rawTarget = Self.resolveTargetScale(
            profile: profile, offscreenSupported: true,
            targetBroken: false, emaFrameTimeMs: emaFrameTimeMs,
            targetFrameTimeMs: targetFrameTimeMs)
        let quantized = Self.quantizeScale(rawTarget)
        if abs(quantized - activeScale) < 0.001 {
            return MacRenderScaleResult594(
                scale: activeScale, decision: .alreadyAtTarget)
        }
        // A profile ceiling below the current scale (mode switch
        // to a capped profile) bypasses hysteresis, as in origin;
        // it does not bypass the cooldown unless forced.
        let exceedsCeiling = profile.maxScale.isFinite
            && activeScale > profile.maxScale + 0.001
        if !forceImmediate, !exceedsCeiling,
           abs(rawTarget - activeScale) < Self.hysteresisBand {
            return MacRenderScaleResult594(
                scale: activeScale, decision: .heldByHysteresis)
        }
        if !forceImmediate, hasTransitioned {
            let elapsed = nowNanos - lastTransitionNanos
            if elapsed < 0 {
                return MacRenderScaleResult594(
                    scale: activeScale,
                    decision: .heldByClockRegression)
            }
            if elapsed < cooldownNanos {
                return MacRenderScaleResult594(
                    scale: activeScale, decision: .heldByCooldown)
            }
        }
        activeScale = quantized
        lastTransitionNanos = nowNanos
        hasTransitioned = true
        return MacRenderScaleResult594(
            scale: activeScale, decision: .applied)
    }

    /// Even scene dimensions for clean half-resolution bloom/DoF
    /// and GPU alignment (origin parity), never below 16 px on an
    /// axis the window actually has, never above native.
    public static func scaledDimensions(
        nativeWidth: Int, nativeHeight: Int, scale: Float
    ) -> (width: Int, height: Int) {
        let safeWidth = max(1, nativeWidth)
        let safeHeight = max(1, nativeHeight)
        guard scale.isFinite, scale < 0.999 else {
            return (safeWidth, safeHeight)
        }
        let clamped = min(max(scale, minScale), maxScale)
        func axis(_ native: Int) -> Int {
            let raw = Int((Float(native) * clamped).rounded())
            let even = raw >= 2 ? raw & ~1 : raw
            return min(max(even, min(16, native)), native)
        }
        return (axis(safeWidth), axis(safeHeight))
    }

    /// Governor-scaled effective draw distance: 64 m floor, but a
    /// user who explicitly chose less keeps their lower floor; the
    /// stored user setting is never mutated (origin parity).
    /// Non-finite or out-of-range governor scale fails closed to
    /// the unscaled user distance.
    public static func effectiveDrawDistanceMeters(
        userDrawDistanceMeters: Float, drawDistanceScale: Float
    ) -> Float {
        guard userDrawDistanceMeters.isFinite,
              userDrawDistanceMeters > 0 else { return 0 }
        guard drawDistanceScale.isFinite else {
            return userDrawDistanceMeters
        }
        let scale = min(max(drawDistanceScale, 0), 1)
        let floor = min(64, userDrawDistanceMeters)
        return min(userDrawDistanceMeters,
                   max(userDrawDistanceMeters * scale, floor))
    }
}

/// Metal pixel-format / storage choices for the offscreen targets,
/// as values so plans are testable without a device.
public enum MacOffscreenFormat594: Equatable {
    case bgra8Unorm          // matches the CAMetalLayer drawable
    case rgba16Float         // HDR scene target
    case depth32Float        // sampleable depth for DoF
}

/// Conditional allocation plan (origin parity): Battery-Saver /
/// scaled-scene-only windows allocate the scene target alone;
/// bloom/DoF half-resolution targets exist only while those
/// effects are active; unsupported/broken allocates nothing and
/// the window renders directly into its drawable.
public struct MacOffscreenAllocationPlan594: Equatable {
    public var allocateSceneTarget: Bool
    public var allocateBloomTargets: Bool
    public var allocateDofTargets: Bool
    public var allocateDepthTexture: Bool
    public var sceneWidth: Int
    public var sceneHeight: Int
    public var halfWidth: Int
    public var halfHeight: Int
    public var sceneFormat: MacOffscreenFormat594
    public var depthFormat: MacOffscreenFormat594
    /// Storage mode is always private GPU memory; usage is
    /// render-target + shader-read for the composite. Pinned as
    /// values so a wiring change cannot silently widen access.
    public var storageIsPrivate: Bool
    /// Generation of the scene size this plan was built for; a
    /// resize bumps the window's generation and any plan or target
    /// from an older generation must be released, not reused.
    public var generation: UInt64
    /// True only on an explicit force-immediate event after a
    /// broken latch: one retry, never per-frame.
    public var mayRetryBrokenTarget: Bool

    public static let maxTextureDimension = 16384
    public static let minimumSceneDimension = 16

    public static func resolve(
        offscreenSupported: Bool,
        targetBroken: Bool,
        sceneWidth: Int,
        sceneHeight: Int,
        wantOffscreenScene: Bool,
        wantBloom: Bool,
        wantDofDepth: Bool,
        depthTextureSupported: Bool,
        hdrScene: Bool,
        generation: UInt64,
        forceImmediate: Bool
    ) -> MacOffscreenAllocationPlan594 {
        let retry = targetBroken && forceImmediate
            && offscreenSupported
        let canAllocate = offscreenSupported
            && (!targetBroken || retry)
            && wantOffscreenScene
            && sceneWidth >= minimumSceneDimension
            && sceneHeight >= minimumSceneDimension
            && sceneWidth <= maxTextureDimension
            && sceneHeight <= maxTextureDimension
        guard canAllocate else {
            return MacOffscreenAllocationPlan594(
                allocateSceneTarget: false,
                allocateBloomTargets: false,
                allocateDofTargets: false,
                allocateDepthTexture: false,
                sceneWidth: max(0, sceneWidth),
                sceneHeight: max(0, sceneHeight),
                halfWidth: 0, halfHeight: 0,
                sceneFormat: hdrScene ? .rgba16Float : .bgra8Unorm,
                depthFormat: .depth32Float,
                storageIsPrivate: true,
                generation: generation,
                mayRetryBrokenTarget: retry)
        }
        let needDepth = wantDofDepth && depthTextureSupported
        return MacOffscreenAllocationPlan594(
            allocateSceneTarget: true,
            allocateBloomTargets: wantBloom,
            allocateDofTargets: needDepth,
            allocateDepthTexture: needDepth,
            sceneWidth: sceneWidth,
            sceneHeight: sceneHeight,
            halfWidth: max(1, sceneWidth / 2),
            halfHeight: max(1, sceneHeight / 2),
            sceneFormat: hdrScene ? .rgba16Float : .bgra8Unorm,
            depthFormat: .depth32Float,
            storageIsPrivate: true,
            generation: generation,
            mayRetryBrokenTarget: retry)
    }

    /// Whether targets allocated under `allocated` may serve a
    /// frame planned by `self`: same generation, same scene size,
    /// and every target this plan needs was allocated. Extra
    /// bloom/DoF targets from an earlier plan must be released
    /// when this plan no longer wants them (origin parity).
    public func reuseDecision(
        allocated: MacOffscreenAllocationPlan594?
    ) -> MacTargetReuse594 {
        guard allocateSceneTarget else { return .renderDirect }
        guard let allocated, allocated.allocateSceneTarget,
              allocated.generation == generation,
              allocated.sceneWidth == sceneWidth,
              allocated.sceneHeight == sceneHeight,
              allocated.sceneFormat == sceneFormat
        else { return .reallocateAll }
        if allocateBloomTargets != allocated.allocateBloomTargets
            || allocateDofTargets != allocated.allocateDofTargets
            || allocateDepthTexture != allocated.allocateDepthTexture {
            return .adjustEffectTargets
        }
        return .reuse
    }
}

public enum MacTargetReuse594: Equatable {
    case renderDirect
    case reuse
    case adjustEffectTargets
    case reallocateAll
}

/// Composite plan: bilinear upscale of the scaled scene into the
/// window drawable at native backing pixels, then HUD/SwiftUI
/// overlays at native resolution (origin parity: HUD after blit,
/// viewport restored). Cubemap/stereo capture paths are untouched
/// and never route through this plan.
public struct MacCompositePlan594: Equatable {
    public var sourceWidth: Int
    public var sourceHeight: Int
    public var destinationWidth: Int
    public var destinationHeight: Int
    public var bilinear: Bool
    public var hudAtNativeResolution: Bool
    public var generation: UInt64

    /// Nil means no composite: either nothing rendered offscreen
    /// or the generation moved on (window resized/closed mid-
    /// frame) and the stale target must not reach the drawable.
    public static func resolve(
        plan: MacOffscreenAllocationPlan594,
        nativeWidth: Int,
        nativeHeight: Int,
        currentGeneration: UInt64
    ) -> MacCompositePlan594? {
        guard plan.allocateSceneTarget,
              plan.generation == currentGeneration,
              nativeWidth > 0, nativeHeight > 0,
              plan.sceneWidth > 0, plan.sceneHeight > 0
        else { return nil }
        return MacCompositePlan594(
            sourceWidth: plan.sceneWidth,
            sourceHeight: plan.sceneHeight,
            destinationWidth: nativeWidth,
            destinationHeight: nativeHeight,
            bilinear: true,
            hudAtNativeResolution: true,
            generation: plan.generation)
    }
}

import Foundation

// MARK: - Flexible-prim cull/throttle/pool policy (mirror cycle 665)
//
// macOS translation of the genuine shell-facing contract in Android
// b985a099..e3f0b8d6, PR #1057 "Cull, throttle, and pool buffers for
// CPU flexible prim deformation" (`SharedFlexiblePrimPolicy.kt`,
// blob 4741b505 at e3f0b8d6; the rest of that range is test-race /
// lint fixes with no shell contract). Constants and formulas are
// copied from that file, not re-derived: 48 m max flexi distance,
// 8 m near-camera frustum guard (NEAR_GUARD_DIST_SQ = 64 in
// SharedSceneCuller.kt), 0.5 m minimum frustum radius, step divisors
// full 1 / balanced 2 / conserve 3 / battery-saver 4, bend-radius
// padding ((softness clamped 0...3 + 1) * 0.08 / max(tension, 0.25)),
// and deterministic floor-mod slot staggering by localId.
//
// macOS parameters (translation, not an iOS/Android copy):
// - Multi-window: each viewer window's render instance owns its own
//   MacFlexiScratchBuffers665; never shared across windows/threads,
//   matching the Android per-renderer-instance rule.
// - No battery-saver toggle on desktop: the divisor-4 input is the
//   caller-supplied Low Power Mode flag; thermal throttling is the
//   caller-supplied ProcessInfo thermal-state reduction. This policy
//   reads neither itself, so it stays pure and testable.
// - Mouse/keyboard, menu bar and sandbox do not change the math.
// The deform itself and frustum culler remain base/renderer seams:
// `intersectsSphere` is injected, no protocol behaviour invented.
// No Xcode compile on this VM — UNVERIFIED-ON-APPLE.

enum MacFlexiblePrimPolicy665 {
    struct Vec3: Equatable {
        var x: Float
        var y: Float
        var z: Float
        var length: Float { sqrt(x * x + y * y + z * z) }
    }

    /// Mirror of base FlexibleParams fields the policy reads
    /// (softness/gravity/wind/tension/force; drag unused here).
    struct FlexibleParams: Equatable {
        var softness: Int = 2
        var gravity: Float = 0.3
        var wind: Float = 0
        var tension: Float = 1
        var force: Vec3 = Vec3(x: 0, y: 0, z: 0)
    }

    static let maxFlexiDistanceMeters: Float = 48
    static let maxFlexiDistanceSq: Float = 48 * 48
    static let nearCameraGuardDistSq: Float = 64
    static let minFrustumRadius: Float = 0.5
    static let fullStepDivisor = 1
    static let balancedStepDivisor = 2
    static let conserveStepDivisor = 3
    static let lowPowerStepDivisor = 4

    static func resolveStepDivisor(
        tier: MacAdaptiveFrameGovernor.BudgetTier,
        lowPowerModeEnabled: Bool = false,
        thermalThrottling: Bool = false
    ) -> Int {
        let tierDivisor: Int
        switch tier {
        case .full: tierDivisor = fullStepDivisor
        case .balanced: tierDivisor = balancedStepDivisor
        case .conserve: tierDivisor = conserveStepDivisor
        }
        if lowPowerModeEnabled {
            return max(tierDivisor, lowPowerStepDivisor)
        }
        if thermalThrottling {
            return max(tierDivisor, conserveStepDivisor)
        }
        return tierDivisor
    }

    static func expandedBoundingRadius(
        worldHalfExtents: Vec3,
        scale: Vec3,
        flex: FlexibleParams
    ) -> Float {
        let baseRadius = worldHalfExtents.length
        let flexScale = (Float(min(max(flex.softness, 0), 3) + 1) * 0.08)
            / max(flex.tension, 0.25)
        let absWind = abs(flex.wind)
        let maxBendX = (absWind + abs(flex.force.x)) * flexScale
        let maxBendY = (absWind + abs(flex.force.y)) * flexScale
        let maxBendZ = (abs(flex.gravity) * 0.45 + abs(flex.force.z))
            * flexScale * 0.5
        let maxLocalBend = sqrt(maxBendX * maxBendX
            + maxBendY * maxBendY + maxBendZ * maxBendZ)
        let maxScale = max(abs(scale.x), abs(scale.y), abs(scale.z), 0.01)
        return max(baseRadius + maxLocalBend * maxScale, minFrustumRadius)
    }

    static func shouldStepOnFrame(
        localId: Int64,
        frameIndex: Int64,
        stepDivisor: Int
    ) -> Bool {
        let divisor = Int64(max(stepDivisor, 1))
        if divisor == 1 { return true }
        let slot = ((localId % divisor) + divisor) % divisor
        let phase = ((frameIndex % divisor) + divisor) % divisor
        return slot == phase
    }

    static func shouldUpdateFlexiPrim(
        localId: Int64,
        worldCenterPos: Vec3,
        worldHalfExtents: Vec3,
        scale: Vec3,
        flex: FlexibleParams,
        cameraPos: Vec3,
        intersectsSphere: ((Vec3, Float) -> Bool)?,
        frameIndex: Int64,
        stepDivisor: Int,
        maxDistanceMeters: Float = maxFlexiDistanceMeters
    ) -> Bool {
        let dx = worldCenterPos.x - cameraPos.x
        let dy = worldCenterPos.y - cameraPos.y
        let dz = worldCenterPos.z - cameraPos.z
        let distSq = dx * dx + dy * dy + dz * dz
        if distSq > maxDistanceMeters * maxDistanceMeters { return false }
        if let intersectsSphere, distSq > nearCameraGuardDistSq {
            let radius = expandedBoundingRadius(
                worldHalfExtents: worldHalfExtents, scale: scale, flex: flex)
            if !intersectsSphere(worldCenterPos, radius) { return false }
        }
        return shouldStepOnFrame(
            localId: localId, frameIndex: frameIndex, stepDivisor: stepDivisor)
    }
}

/// Render-instance-owned reusable scratch (one per viewer window on
/// macOS), mirroring Android FlexiScratchBuffers: grow-only,
/// positions+normals resized together, 6-float bounds min/max.
final class MacFlexiScratchBuffers665 {
    private(set) var positions: [Float] = []
    private(set) var normals: [Float] = []
    var boundsMinMax: [Float] = [Float](repeating: 0, count: 6)

    func ensureCapacity(vertexCount: Int) {
        let needed = vertexCount * 3
        if positions.count < needed {
            positions = [Float](repeating: 0, count: needed)
            normals = [Float](repeating: 0, count: needed)
        }
    }
}

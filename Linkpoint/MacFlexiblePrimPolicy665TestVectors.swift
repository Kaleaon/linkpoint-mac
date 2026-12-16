import Foundation

// Test vectors for MacFlexiblePrimPolicy665 (mirror cycle 665).
// Pure checks, no XCTest dependency; runAll() returns failure names.
// UNVERIFIED-ON-APPLE until an Xcode run executes them.

enum MacFlexiblePrimPolicy665TestVectors {
    typealias Policy = MacFlexiblePrimPolicy665
    typealias Vec3 = MacFlexiblePrimPolicy665.Vec3

    static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ condition: Bool) {
            if !condition { failures.append(name) }
        }
        func near(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 0.0001 }

        // Divisors: tier, low-power floor 4, thermal floor 3.
        check("divisor-full", Policy.resolveStepDivisor(tier: .full) == 1)
        check("divisor-balanced",
              Policy.resolveStepDivisor(tier: .balanced) == 2)
        check("divisor-conserve",
              Policy.resolveStepDivisor(tier: .conserve) == 3)
        check("divisor-lowpower",
              Policy.resolveStepDivisor(tier: .full,
                                        lowPowerModeEnabled: true) == 4)
        check("divisor-thermal",
              Policy.resolveStepDivisor(tier: .balanced,
                                        thermalThrottling: true) == 3)
        check("divisor-lowpower-beats-thermal",
              Policy.resolveStepDivisor(tier: .conserve,
                                        lowPowerModeEnabled: true,
                                        thermalThrottling: true) == 4)

        // Radius: zero extents/force, default flex -> min radius floor
        // or gravity bend, whichever larger; softness clamps at 3.
        let still = Policy.FlexibleParams(softness: 0, gravity: 0,
                                          wind: 0, tension: 1)
        check("radius-min-floor",
              near(Policy.expandedBoundingRadius(
                    worldHalfExtents: Vec3(x: 0, y: 0, z: 0),
                    scale: Vec3(x: 1, y: 1, z: 1), flex: still), 0.5))
        let soft9 = Policy.FlexibleParams(softness: 9, gravity: 0,
                                          wind: 1, tension: 1)
        let soft3 = Policy.FlexibleParams(softness: 3, gravity: 0,
                                          wind: 1, tension: 1)
        check("radius-softness-clamp",
              near(Policy.expandedBoundingRadius(
                    worldHalfExtents: Vec3(x: 1, y: 0, z: 0),
                    scale: Vec3(x: 2, y: 1, z: 1), flex: soft9),
                   Policy.expandedBoundingRadius(
                    worldHalfExtents: Vec3(x: 1, y: 0, z: 0),
                    scale: Vec3(x: 2, y: 1, z: 1), flex: soft3)))
        // tension floor 0.25: tension 0 == tension 0.25.
        let slack = Policy.FlexibleParams(softness: 2, gravity: 0,
                                          wind: 1, tension: 0)
        let floorT = Policy.FlexibleParams(softness: 2, gravity: 0,
                                           wind: 1, tension: 0.25)
        check("radius-tension-floor",
              near(Policy.expandedBoundingRadius(
                    worldHalfExtents: Vec3(x: 0, y: 0, z: 0),
                    scale: Vec3(x: 1, y: 1, z: 1), flex: slack),
                   Policy.expandedBoundingRadius(
                    worldHalfExtents: Vec3(x: 0, y: 0, z: 0),
                    scale: Vec3(x: 1, y: 1, z: 1), flex: floorT)))

        // Staggering: divisor 1 always; slots partition frames;
        // negative ids floor-mod like Kotlin Math.floorMod.
        check("step-divisor1",
              Policy.shouldStepOnFrame(localId: 7, frameIndex: 99,
                                       stepDivisor: 1))
        check("step-slot-match",
              Policy.shouldStepOnFrame(localId: 5, frameIndex: 8,
                                       stepDivisor: 3))
        check("step-slot-miss",
              !Policy.shouldStepOnFrame(localId: 5, frameIndex: 9,
                                        stepDivisor: 3))
        check("step-negative-id",
              Policy.shouldStepOnFrame(localId: -1, frameIndex: 2,
                                       stepDivisor: 3))

        // Gate: beyond 48 m rejected; inside 8 m guard frustum is
        // not consulted; outside guard frustum rejection applies.
        let cam = Vec3(x: 0, y: 0, z: 0)
        let half = Vec3(x: 0.5, y: 0.5, z: 0.5)
        let unit = Vec3(x: 1, y: 1, z: 1)
        check("gate-beyond-48m",
              !Policy.shouldUpdateFlexiPrim(
                localId: 1, worldCenterPos: Vec3(x: 49, y: 0, z: 0),
                worldHalfExtents: half, scale: unit, flex: still,
                cameraPos: cam, intersectsSphere: { _, _ in true },
                frameIndex: 0, stepDivisor: 1))
        check("gate-near-guard-skips-frustum",
              Policy.shouldUpdateFlexiPrim(
                localId: 1, worldCenterPos: Vec3(x: 4, y: 0, z: 0),
                worldHalfExtents: half, scale: unit, flex: still,
                cameraPos: cam, intersectsSphere: { _, _ in false },
                frameIndex: 0, stepDivisor: 1))
        check("gate-frustum-rejects",
              !Policy.shouldUpdateFlexiPrim(
                localId: 1, worldCenterPos: Vec3(x: 20, y: 0, z: 0),
                worldHalfExtents: half, scale: unit, flex: still,
                cameraPos: cam, intersectsSphere: { _, _ in false },
                frameIndex: 0, stepDivisor: 1))
        check("gate-nil-frustum-passes",
              Policy.shouldUpdateFlexiPrim(
                localId: 1, worldCenterPos: Vec3(x: 20, y: 0, z: 0),
                worldHalfExtents: half, scale: unit, flex: still,
                cameraPos: cam, intersectsSphere: nil,
                frameIndex: 0, stepDivisor: 1))

        // Scratch: grow-only, positions+normals together.
        let scratch = MacFlexiScratchBuffers665()
        scratch.ensureCapacity(vertexCount: 10)
        check("scratch-grow",
              scratch.positions.count == 30 && scratch.normals.count == 30)
        scratch.ensureCapacity(vertexCount: 4)
        check("scratch-no-shrink", scratch.positions.count == 30)
        check("scratch-bounds", scratch.boundsMinMax.count == 6)

        return failures
    }
}

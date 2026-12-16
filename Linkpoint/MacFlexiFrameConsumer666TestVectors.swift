import Foundation

// Test vectors for MacFlexiFrameConsumer666 (mirror cycle 666).
// Pure checks, no XCTest dependency; runAll() returns failure names.
// UNVERIFIED-ON-APPLE until an Xcode run executes them.

enum MacFlexiFrameConsumer666TestVectors {
    typealias Consumer = MacFlexiFrameConsumer666
    typealias Vec3 = MacFlexiblePrimPolicy665.Vec3

    static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ condition: Bool) {
            if !condition { failures.append(name) }
        }
        func prim(_ id: Int64, x: Float = 4,
                  vertexCount: Int = 10) -> Consumer.Prim {
            Consumer.Prim(
                localId: id,
                worldCenterPos: Vec3(x: x, y: 0, z: 0),
                worldHalfExtents: Vec3(x: 0.5, y: 0.5, z: 0.5),
                scale: Vec3(x: 1, y: 1, z: 1),
                flex: MacFlexiblePrimPolicy665.FlexibleParams(),
                vertexCount: vertexCount)
        }
        let camera = Vec3(x: 0, y: 0, z: 0)
        var deformed: [Int64] = []

        // Full tier: every in-range prim steps, input order kept.
        let full = Consumer()
        let r0 = full.beginFrame(
            prims: [prim(3), prim(1), prim(2)],
            cameraPos: camera, tier: .full) { id, _ in
            deformed.append(id)
        }
        check("full-steps-all", r0.steppedLocalIds == [3, 1, 2])
        check("full-deform-order", deformed == [3, 1, 2])
        check("full-divisor", r0.stepDivisor == 1)
        check("frame-advanced", full.frameIndex == 1)

        // Low Power divisor 4: floor-mod stagger, frame 0 -> 0,4;
        // frame 1 -> 1,5. Deferred prims counted, not deformed.
        let staggered = Consumer()
        let ids = (0..<8).map { prim(Int64($0)) }
        let s0 = staggered.beginFrame(
            prims: ids, cameraPos: camera, tier: .full,
            lowPowerModeEnabled: true) { _, _ in }
        check("stagger-frame0", s0.steppedLocalIds == [0, 4])
        check("stagger-deferred", s0.notSteppedCount == 6)
        let s1 = staggered.beginFrame(
            prims: ids, cameraPos: camera, tier: .full,
            lowPowerModeEnabled: true) { _, _ in }
        check("stagger-frame1", s1.steppedLocalIds == [1, 5])

        // Distance cap and frustum: 49 m never steps; 20 m with a
        // rejecting frustum does not step; 4 m near-guard steps
        // even when the frustum rejects.
        let culled = Consumer()
        let c0 = culled.beginFrame(
            prims: [prim(1, x: 49), prim(2, x: 20), prim(3, x: 4)],
            cameraPos: camera, tier: .full,
            intersectsSphere: { _, _ in false }) { _, _ in }
        check("cull-distance-frustum-nearguard",
              c0.steppedLocalIds == [3] && c0.notSteppedCount == 2)

        // Invalid input: NaN centre, duplicate id, negative and
        // absurd vertex counts are skipped, never deformed.
        let guarded = Consumer()
        var guardedDeformed: [Int64] = []
        let g0 = guarded.beginFrame(
            prims: [prim(1, x: .nan), prim(2), prim(2),
                    prim(3, vertexCount: -1),
                    prim(4, vertexCount: Consumer.maxVertexCount + 1)],
            cameraPos: camera, tier: .full) { id, _ in
            guardedDeformed.append(id)
        }
        check("invalid-skipped",
              g0.steppedLocalIds == [2] && g0.skippedInvalidCount == 4)
        check("invalid-not-deformed", guardedDeformed == [2])

        // Non-finite camera: nothing steps, frame still advances.
        let nanCamera = Consumer()
        let n0 = nanCamera.beginFrame(
            prims: [prim(1), prim(2)],
            cameraPos: Vec3(x: .nan, y: 0, z: 0),
            tier: .full) { _, _ in }
        check("nan-camera",
              n0.steppedLocalIds.isEmpty && n0.skippedInvalidCount == 2
                  && nanCamera.frameIndex == 1)

        // Closed window: inert, counter frozen; reopening resumes
        // the stagger phase rather than restarting it.
        let windowed = Consumer()
        _ = windowed.beginFrame(
            prims: ids, cameraPos: camera, tier: .full,
            lowPowerModeEnabled: true) { _, _ in }
        windowed.setWindowOpen(false)
        let wClosed = windowed.beginFrame(
            prims: ids, cameraPos: camera, tier: .full,
            lowPowerModeEnabled: true) { _, _ in }
        check("closed-inert",
              wClosed.steppedLocalIds.isEmpty
                  && windowed.frameIndex == 1)
        windowed.setWindowOpen(true)
        let wOpen = windowed.beginFrame(
            prims: ids, cameraPos: camera, tier: .full,
            lowPowerModeEnabled: true) { _, _ in }
        check("reopen-resumes-phase", wOpen.steppedLocalIds == [1, 5])

        // Scratch: ensured before deform, grow-only across frames.
        let scratchy = Consumer()
        var capacities: [Int] = []
        _ = scratchy.beginFrame(
            prims: [prim(1, vertexCount: 100)],
            cameraPos: camera, tier: .full) { _, scratch in
            capacities.append(scratch.positions.count)
        }
        _ = scratchy.beginFrame(
            prims: [prim(1, vertexCount: 10)],
            cameraPos: camera, tier: .full) { _, scratch in
            capacities.append(scratch.positions.count)
        }
        check("scratch-grow-only", capacities == [300, 300])

        // Empty frame still advances the counter.
        let empty = Consumer()
        _ = empty.beginFrame(prims: [], cameraPos: camera,
                             tier: .balanced) { _, _ in }
        check("empty-advances", empty.frameIndex == 1)

        return failures
    }
}

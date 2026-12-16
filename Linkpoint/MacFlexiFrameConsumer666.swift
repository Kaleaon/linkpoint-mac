import Foundation

// MARK: - Flexible-prim frame consumer (mirror cycle 666)
//
// Queued follow-up to c665 MacFlexiblePrimPolicy665 ("wiring this
// policy into the mac renderer frame loop"). Origin Apple
// 23c27292..4fe41456 (s1382) is formatting/allowlist CI conformance
// only — nothing to mirror; this is the macOS queued-parity chunk.
//
// macOS parameters (translation, never an iOS copy):
// - Multi-window: one consumer per viewer window render instance,
//   owning its own MacFlexiScratchBuffers665 and frame counter.
//   Closing the window makes beginFrame inert (no deform, frame
//   counter frozen); reopening resumes the stagger phase instead
//   of restarting it, so windows never synchronise their flexi
//   steps after a close/reopen.
// - Low Power Mode / thermal inputs are caller-supplied flags
//   (desktop has no battery-saver toggle); the consumer reads no
//   ProcessInfo state itself and stays pure/testable.
// - The deform itself remains a base/renderer seam: injected
//   closure, called in input order only for prims the c665 policy
//   steps this frame, after scratch capacity is ensured. No
//   protocol behaviour invented, no renderer caller claimed yet.
//
// Defect guards (the c665 Linux leg's NaN finding, not copied):
// non-finite camera/centre/extents/scale/flex values are skipped
// rather than slipping past NaN distance comparisons into a step;
// duplicate localIds step at most once per frame (first wins);
// absurd vertex counts are rejected before scratch sizing.
// No Xcode compile on this VM — UNVERIFIED-ON-APPLE.

final class MacFlexiFrameConsumer666 {
    typealias Policy = MacFlexiblePrimPolicy665
    typealias Vec3 = MacFlexiblePrimPolicy665.Vec3

    struct Prim {
        var localId: Int64
        var worldCenterPos: Vec3
        var worldHalfExtents: Vec3
        var scale: Vec3
        var flex: Policy.FlexibleParams
        var vertexCount: Int
    }

    struct FrameResult: Equatable {
        var frameIndex: Int64
        var stepDivisor: Int
        var steppedLocalIds: [Int64] = []
        var notSteppedCount: Int = 0
        var skippedInvalidCount: Int = 0
    }

    /// Upper bound accepted for scratch sizing; a real flexi prim
    /// is far below this, anything above is corrupt input.
    static let maxVertexCount = 4_000_000

    private(set) var frameIndex: Int64 = 0
    private(set) var isWindowOpen: Bool = true
    let scratch = MacFlexiScratchBuffers665()

    func setWindowOpen(_ open: Bool) {
        isWindowOpen = open
    }

    private static func isFinite(_ v: Vec3) -> Bool {
        v.x.isFinite && v.y.isFinite && v.z.isFinite
    }

    private static func isValid(_ prim: Prim) -> Bool {
        guard isFinite(prim.worldCenterPos),
              isFinite(prim.worldHalfExtents),
              isFinite(prim.scale),
              prim.flex.gravity.isFinite,
              prim.flex.wind.isFinite,
              prim.flex.tension.isFinite,
              isFinite(prim.flex.force)
        else { return false }
        return prim.vertexCount >= 0
            && prim.vertexCount <= maxVertexCount
    }

    /// One renderer frame for this window. Advances the frame
    /// counter exactly once per open-window call (even for an
    /// empty prim list or a non-finite camera, so stagger phase
    /// tracks real frames); a closed window is fully inert.
    @discardableResult
    func beginFrame(
        prims: [Prim],
        cameraPos: Vec3,
        tier: MacAdaptiveFrameGovernor.BudgetTier,
        lowPowerModeEnabled: Bool = false,
        thermalThrottling: Bool = false,
        intersectsSphere: ((Vec3, Float) -> Bool)? = nil,
        deform: (Int64, MacFlexiScratchBuffers665) -> Void
    ) -> FrameResult {
        let divisor = Policy.resolveStepDivisor(
            tier: tier,
            lowPowerModeEnabled: lowPowerModeEnabled,
            thermalThrottling: thermalThrottling)
        var result = FrameResult(frameIndex: frameIndex,
                                 stepDivisor: divisor)
        guard isWindowOpen else { return result }
        defer { frameIndex &+= 1 }
        guard Self.isFinite(cameraPos) else {
            result.skippedInvalidCount = prims.count
            return result
        }
        var seen: Set<Int64> = []
        for prim in prims {
            guard Self.isValid(prim), seen.insert(prim.localId).inserted
            else {
                result.skippedInvalidCount += 1
                continue
            }
            let step = Policy.shouldUpdateFlexiPrim(
                localId: prim.localId,
                worldCenterPos: prim.worldCenterPos,
                worldHalfExtents: prim.worldHalfExtents,
                scale: prim.scale,
                flex: prim.flex,
                cameraPos: cameraPos,
                intersectsSphere: intersectsSphere,
                frameIndex: frameIndex,
                stepDivisor: divisor)
            if step {
                scratch.ensureCapacity(vertexCount: prim.vertexCount)
                deform(prim.localId, scratch)
                result.steppedLocalIds.append(prim.localId)
            } else {
                result.notSteppedCount += 1
            }
        }
        return result
    }
}

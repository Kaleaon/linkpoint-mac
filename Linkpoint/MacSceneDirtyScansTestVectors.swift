import Foundation

// Test vectors for mirror cycle 443 (Android PR66): the
// dirty-scan / motion-split policy constants and decisions.
// Pure checks, run by the Xcode test target when it exists;
// mirrored in Python on this VM. Apple proof pending.

enum MacSceneDirtyScansTestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("cap2048", MacSceneDirtyPolicy.maxDirtyMotionIds == 2_048)
        check("depth8", MacSceneDirtyPolicy.linksetExpansionDepth == 8)
        check("overflowSyncs", MacSceneDirtyPolicy.frameAction(
            structuralChanged: false, motionOverflowed: true,
            motionCount: 0, forceSync: false) == .fullSync)
        check("structuralSyncs", MacSceneDirtyPolicy.frameAction(
            structuralChanged: true, motionOverflowed: false,
            motionCount: 3, forceSync: false) == .fullSync)
        check("motionPatches", MacSceneDirtyPolicy.frameAction(
            structuralChanged: false, motionOverflowed: false,
            motionCount: 3, forceSync: false) == .patchMotion)
        check("idle", MacSceneDirtyPolicy.frameAction(
            structuralChanged: false, motionOverflowed: false,
            motionCount: 0, forceSync: false) == .idle)
        check("lodFloor", MacSceneDirtyPolicy.effectiveLodFactor(
            lodFactor: 0.1, lodScaleMultiplier: 1) == 0.25)
        check("transparentAlpha", MacSceneDirtyPolicy.isTransparentFace(
            alpha: 0.5, textureHasAlpha: false,
            bomClearAlphaSkin: false, useAlphaMask: false))
        check("maskedNotTransparent", !MacSceneDirtyPolicy.isTransparentFace(
            alpha: 0.5, textureHasAlpha: true,
            bomClearAlphaSkin: false, useAlphaMask: true))
        let batch = MacSceneDirtyPolicy.boundedBatch(count: 5, cap: 2) { $0 == 0 }
        check("batchLaunch", batch.launch == [1, 2])
        check("batchRequeue", batch.requeue == [0, 3, 4])
        return failures
    }
}

import Foundation

// MARK: - Scene dirty scans / motion split (mirror cycle 443, Android PR66 43b637ee)
//
// Policy pin for the renderer arms of PR66 that have no live
// macOS call site yet (no drawn-object registry / retained
// draw cache in the mac shell — the Filament-Metal frame loop
// does not patch transforms in place). The store half is live
// in MacSceneIndex (structuralVersion, dirty media/water/
// killed sets, bounded motion queues); this file pins the
// exact frame-loop decisions so the renderer cycle wires
// against tested constants, translated to macOS parameters
// (Filament on Metal, multi-window desktop — never an iOS or
// GLES copy: Android's GLES consumer becomes the background
// prep consumer, its 200 ms retained-cache cadence becomes
// the retained-draw-cache cadence when that cache lands).
// Apple proof pending — no Xcode compile on this VM.

enum MacSceneDirtyPolicy {
    /// Bounded moved-id queue cap per consumer (trunk
    /// `SceneStore.MAX_DIRTY_MOTION_IDS`).
    static let maxDirtyMotionIds = 2_048
    /// Linkset expansion depth cap for moved/dirty descendants
    /// (trunk `depth++ < 8` walks).
    static let linksetExpansionDepth = 8
    /// Effective LOD factor floor in the motion patch
    /// (`(lodFactor * lodScaleMultiplier).coerceAtLeast(0.25f)`).
    static let minEffectiveLodFactor: Float = 0.25
    /// Retained-draw-cache full-sync cadence ceiling, ns
    /// (Android GLES arm `200_000_000L`).
    static let retainedCacheSyncIntervalNs: Int64 = 200_000_000
    /// Face alpha below this counts transparent for draw-cache
    /// invalidation (Android GLES arm `alpha < 0.98f`); alpha
    /// mask cutoff 0.5 when the mask path applies.
    static let transparentAlphaThreshold: Float = 0.98
    static let alphaMaskCutoff: Float = 0.5
    /// Minimum mesh radius in the motion-patch LOD check
    /// (`maxOf(|scale|..., 0.5f)`).
    static let minMeshRadius: Float = 0.5

    enum FrameAction: Equatable {
        case fullSync
        case patchMotion
        case idle
    }

    /// Frame-loop decision (both Android renderer arms):
    /// motion overflow forces a full structural sync; a
    /// structural version change (or explicit force / stale
    /// retained cache) syncs; otherwise a non-empty motion
    /// batch patches transforms in place O(k); else idle.
    /// Poses updated during a full sync must not be re-run
    /// by the per-frame avatar update (`posesAlreadyUpdated`).
    static func frameAction(
        structuralChanged: Bool,
        motionOverflowed: Bool,
        motionCount: Int,
        forceSync: Bool,
        retainedCacheStale: Bool = false
    ) -> FrameAction {
        if motionOverflowed || forceSync || structuralChanged || retainedCacheStale {
            return .fullSync
        }
        return motionCount > 0 ? .patchMotion : .idle
    }

    static func effectiveLodFactor(lodFactor: Float, lodScaleMultiplier: Float) -> Float {
        max(lodFactor * lodScaleMultiplier, minEffectiveLodFactor)
    }

    /// A moved object invalidates the retained draw cache
    /// when it has a transparent face (depth-sort order) or
    /// its desired mesh LOD changed (the latter also forces
    /// the next full sync).
    static func motionPatchInvalidatesDrawCache(
        hasTransparentFace: Bool,
        lodChanged: Bool
    ) -> Bool {
        hasTransparentFace || lodChanged
    }

    static func isTransparentFace(
        alpha: Float,
        textureHasAlpha: Bool,
        bomClearAlphaSkin: Bool,
        useAlphaMask: Bool
    ) -> Bool {
        !useAlphaMask && (alpha < transparentAlphaThreshold
            || (!bomClearAlphaSkin && textureHasAlpha))
    }

    /// Bounded-batch selection with requeue (media + water
    /// arms): items past the per-sync cap, already in flight,
    /// or in cooldown are re-queued for the next batch, never
    /// dropped. Returns (launch indices, requeue indices).
    static func boundedBatch(
        count: Int,
        cap: Int,
        blocked: (Int) -> Bool
    ) -> (launch: [Int], requeue: [Int]) {
        var launch: [Int] = []
        var requeue: [Int] = []
        for i in 0..<count {
            if launch.count >= cap || blocked(i) {
                requeue.append(i)
            } else {
                launch.append(i)
            }
        }
        return (launch, requeue)
    }
}

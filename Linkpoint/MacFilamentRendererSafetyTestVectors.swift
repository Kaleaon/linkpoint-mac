import Foundation

// MARK: - Mirror cycle 441 vectors (Android PR70)
//
// Pinned checks for MacFilamentRendererSafety.swift,
// mirroring FilamentRendererSafetyTest's three crash paths.
// Run from a test target / debug menu on Apple hardware —
// pinned, not executed on the build VM (no Xcode here).

enum MacFilamentRendererSafetyTestVectors {
    static func checkAll() -> Bool {
        pinnedVectors441().allSatisfy { $0 }
    }

    static func pinnedVectors441() -> [Bool] {
        typealias S = MacFilamentRendererSafety441
        var checks: [Bool] = []

        // Safe handles: absent/destroyed -> 0, live passes.
        checks.append(S.safeMaterialNativeObject(
            present: false, handle: 7, destroyed: false) == 0)
        checks.append(S.safeMaterialNativeObject(
            present: true, handle: 7, destroyed: true) == 0)
        checks.append(S.safeMaterialNativeObject(
            present: true, handle: 7, destroyed: false) == 7)
        checks.append(S.safeTextureNativeObject(
            present: true, handle: 9, destroyed: true) == 0)
        checks.append(S.validTextureHandle(nil) == nil)
        checks.append(S.validTextureHandle(0) == nil)
        checks.append(S.validTextureHandle(42) == 42)

        // Slot resolution: dead base/emissive clear flag+key.
        let slots = S.resolveTextureSlots([0, 11, nil, 13])
        checks.append(slots.validHandles == [nil, 11, nil, 13])
        checks.append(slots.useFlags == [0, 1, 0, 1])
        checks.append(slots.cacheKeyHandles == [0, 11, 0, 13])
        checks.append(!S.reprojectActive(
            hasProjector: true, textureHandle: 0))
        checks.append(S.reprojectActive(
            hasProjector: true, textureHandle: 5))
        checks.append(!S.reprojectActive(
            hasProjector: false, textureHandle: 5))
        checks.append(S.destroyableHandles([0, 3, 0, 4]) == [3, 4])

        // 1. Retirement: bound at primitive index 7 and 0
        // survive (fresh wrappers, same handles); only the
        // unreferenced retired instance is batch-destroyed.
        var retired: [(String, Int64)] = [
            ("prim_blend#7", 0xBEEF_0007),
            ("prim_blend#0", 0xBEEF_0000),
            ("prim_blend#unused", 0xDEAD_0001),
        ]
        let active: Set<Int64> = [
            0xBEEF_0000, 0xAAAA_0001, 0xAAAA_0002, 0xAAAA_0003,
            0xAAAA_0004, 0xAAAA_0005, 0xAAAA_0006, 0xBEEF_0007,
        ]
        var destroyed: [String] = []
        let reclaimed = S.reclaimUnused(
            retired: &retired, activeNativeObjects: active,
            nativeObjectOf: { $0.1 },
            onBatchDestroy: { destroyed = $0.map { $0.0 } })
        checks.append(reclaimed == 1)
        checks.append(destroyed == ["prim_blend#unused"])
        checks.append(retired.map { $0.0 }
            == ["prim_blend#7", "prim_blend#0"])

        // Zero-handle stale purge: removed, batch fires with
        // empty destroy list, reclaimed count 0.
        var retired2: [(String, Int64)] = [
            ("stale", 0), ("active", 0x1234),
        ]
        var removed2: [String] = []
        var batch2: [String]? = nil
        let reclaimed2 = S.reclaimUnused(
            retired: &retired2, activeNativeObjects: [0x1234],
            nativeObjectOf: { $0.1 },
            onRemoveRetired: { removed2.append($0.0) },
            onBatchDestroy: { batch2 = $0.map { $0.0 } })
        checks.append(reclaimed2 == 0 && removed2 == ["stale"])
        checks.append(batch2 == [])
        checks.append(retired2.map { $0.0 } == ["active"])
        var emptyRetired: [(String, Int64)] = []
        var batchFired = false
        checks.append(S.reclaimUnused(
            retired: &emptyRetired, activeNativeObjects: [],
            nativeObjectOf: { $0.1 },
            onBatchDestroy: { _ in batchFired = true }) == 0
            && !batchFired)

        // Active collection: primitive-count handles, HUD,
        // beacon renderable + material; zeros/missing out;
        // destroyed HUD and custom-filamat beacon excluded.
        let world = [S.RenderablePrimitives(
            instanceExists: true,
            primitiveHandles: [10, 0, 12]),
            S.RenderablePrimitives(
                instanceExists: false, primitiveHandles: [99])]
        let hud = [S.RenderablePrimitives(
            instanceExists: true, primitiveHandles: [20])]
        let beacon = S.RenderablePrimitives(
            instanceExists: true, primitiveHandles: [30, 31])
        checks.append(S.collectActiveNativeObjects(
            world: world, hud: hud, hudDestroyed: false,
            beacon: beacon, beaconMaterialHandle: 40,
            beaconUsesCustomFilamat: false)
            == [10, 12, 20, 30, 31, 40])
        checks.append(S.collectActiveNativeObjects(
            world: world, hud: hud, hudDestroyed: true,
            beacon: nil, beaconMaterialHandle: 40,
            beaconUsesCustomFilamat: true) == [10, 12])

        // 2. Texture eviction: both prim_lit slots rebind to
        // white, use-flags clear, cache retired, count 2.
        final class FakeInstance {
            var params: [String: Int64] = [:]
            var flags: [String: Float] = [:]
        }
        struct FakeSlot {
            var instance: FakeInstance
            var handle: Int64
            var textureParam: String
            var useFlagParam: String
            var cacheKey: String
        }
        let primLit = FakeInstance()
        primLit.params = ["uTexture": 42, "uNormalMap": 42]
        primLit.flags = ["uUseTexture": 1, "uUseNormalMap": 1]
        var cache: [String: Bool] = ["lit_key_42": true]
        let evictSlots = [
            FakeSlot(instance: primLit, handle: 100,
                     textureParam: "uTexture",
                     useFlagParam: "uUseTexture",
                     cacheKey: "lit_key_42"),
            FakeSlot(instance: primLit, handle: 100,
                     textureParam: "uNormalMap",
                     useFlagParam: "uUseNormalMap",
                     cacheKey: "lit_key_42"),
        ]
        let rebound = S.rebindSlots(
            slots: evictSlots, hasReplacement: false,
            instanceHandleOf: { $0.handle },
            rebindSlot: { slot in
                slot.instance.params[slot.textureParam] = 1
                slot.instance.flags[slot.useFlagParam] = 0
            },
            trackReplacement: { _ in
                checks.append(false) // eviction: no replacement
            },
            retireSlot: { cache.removeValue(forKey: $0.cacheKey) })
        checks.append(rebound == 2)
        checks.append(primLit.params["uTexture"] == 1
            && primLit.flags["uUseTexture"] == 0
            && primLit.params["uNormalMap"] == 1
            && primLit.flags["uUseNormalMap"] == 0
            && cache.isEmpty)

        // Promotion re-tracks replacement; later eviction of
        // the replacement still rebinds the retired instance.
        let prim2 = FakeInstance()
        prim2.params = ["uTexture": 10]
        prim2.flags = ["uUseTexture": 1]
        var bindings: [Int64: [FakeSlot]] = [10: [FakeSlot(
            instance: prim2, handle: 200, textureParam: "uTexture",
            useFlagParam: "uUseTexture", cacheKey: "k1")]]
        _ = S.rebindSlots(
            slots: bindings.removeValue(forKey: 10),
            hasReplacement: true,
            instanceHandleOf: { $0.handle },
            rebindSlot: { $0.instance.params["uTexture"] = 20 },
            trackReplacement: {
                bindings[20, default: []].append($0)
            },
            retireSlot: { _ in })
        checks.append(prim2.params["uTexture"] == 20
            && prim2.flags["uUseTexture"] == 1
            && bindings[20]?.count == 1)
        _ = S.rebindSlots(
            slots: bindings.removeValue(forKey: 20),
            hasReplacement: false,
            instanceHandleOf: { $0.handle },
            rebindSlot: { slot in
                slot.instance.params["uTexture"] = 1
                slot.instance.flags["uUseTexture"] = 0
            },
            trackReplacement: { _ in },
            retireSlot: { _ in })
        checks.append(prim2.params["uTexture"] == 1
            && prim2.flags["uUseTexture"] == 0
            && bindings.isEmpty)

        // Dead instances skipped untouched; nil slots -> 0.
        var reboundHandles: [Int64] = []
        let skipCount = S.rebindSlots(
            slots: [FakeSlot(instance: FakeInstance(), handle: 0,
                             textureParam: "uTexture",
                             useFlagParam: "uUseTexture",
                             cacheKey: "k_dead"),
                    FakeSlot(instance: FakeInstance(), handle: 300,
                             textureParam: "uTexture",
                             useFlagParam: "uUseTexture",
                             cacheKey: "k_live")],
            hasReplacement: false,
            instanceHandleOf: { $0.handle },
            rebindSlot: { reboundHandles.append($0.handle) },
            trackReplacement: { _ in },
            retireSlot: { _ in })
        checks.append(skipCount == 1 && reboundHandles == [300])
        checks.append(S.rebindSlots(
            slots: [FakeSlot]?.none, hasReplacement: false,
            instanceHandleOf: { $0.handle },
            rebindSlot: { _ in }, trackReplacement: { _ in },
            retireSlot: { _ in }) == 0)

        // Before-destroy plan: invalid replacement = white +
        // clear flags/projector; white/cubemap not tracked;
        // real replacement tracked, nothing cleared.
        let deadPlan = S.beforeDestroyTexturePlan(
            replacementHandle: 0, whiteHandle: 1,
            whiteCubemapHandle: 2)
        checks.append(deadPlan.validReplacement == nil
            && deadPlan.bindsWhitePlaceholder
            && deadPlan.clearUseFlags && !deadPlan.trackReplacement
            && deadPlan.clearUseProjector
            && deadPlan.clearLastAppliedProjector)
        checks.append(!S.beforeDestroyTexturePlan(
            replacementHandle: 1, whiteHandle: 1,
            whiteCubemapHandle: 2).trackReplacement)
        let livePlan = S.beforeDestroyTexturePlan(
            replacementHandle: 77, whiteHandle: 1,
            whiteCubemapHandle: 2)
        checks.append(livePlan.validReplacement == 77
            && livePlan.trackReplacement
            && !livePlan.clearUseFlags
            && !livePlan.clearLastAppliedProjector)

        // Resident re-resolution: peek hit wins, miss and
        // no-id keep fetched (exact Android fallback).
        checks.append(S.reResolveResidentSlots(
            fetched: [10, 11, 12, 13],
            hasIds: [true, true, false, true],
            residentPeeks: [20, nil, 99, 23])
            == [20, 11, 12, 23])

        // 3. Cascades: every candidate input x cascades
        // -1...5 yields length-3 strictly increasing splits
        // in (0, 1); exact defaults pinned.
        let candidates: [[Float]] = [
            [0.06, 0.22, 0.54], [0.05, 0.20], [0.10], [],
            [.nan, .infinity, -.infinity], [-0.5, 0.0, 2.0],
        ]
        var cascadesOk = true
        for input in candidates {
            for cascades in [-1, 0, 1, 2, 3, 4, 5] {
                let splits = S.selectCascadeSplitPositions(
                    fullFourCascadeSplits: input,
                    cascades: cascades)
                if splits.count
                    != S.filamentCascadeSplitArrayLength
                    || !(splits[0] > 0 && splits[0] < 1)
                    || !(splits[1] > splits[0] && splits[1] < 1)
                    || !(splits[2] > splits[1] && splits[2] < 1) {
                    cascadesOk = false
                }
            }
        }
        checks.append(cascadesOk)
        checks.append(S.selectCascadeSplitPositions(
            fullFourCascadeSplits: [], cascades: 4)
            == [0.08, 0.25, 0.55])
        checks.append(S.selectCascadeSplitPositions(
            fullFourCascadeSplits: [0.06, 0.22, 0.54],
            cascades: 4) == [0.06, 0.22, 0.54])
        checks.append(S.clampedCascades(-1) == 1
            && S.clampedCascades(5) == 4
            && S.clampedCascades(3) == 3)

        // Sun-shadow sync: clamp first, splits only > 1,
        // map size 512...max, stable.
        let plan1 = S.sunShadowSyncPlan(
            cascades: 0, mapSize: 128, maxMapSize: 2048,
            splitFractions: [0.06, 0.22, 0.54])
        checks.append(plan1.shadowCascades == 1
            && plan1.mapSize == 512
            && plan1.cascadeSplitPositions == nil
            && plan1.stable)
        let plan5 = S.sunShadowSyncPlan(
            cascades: 9, mapSize: 8192, maxMapSize: 2048,
            splitFractions: [0.06, 0.22, 0.54])
        checks.append(plan5.shadowCascades == 4
            && plan5.mapSize == 2048
            && plan5.cascadeSplitPositions == [0.06, 0.22, 0.54])

        return checks
    }
}

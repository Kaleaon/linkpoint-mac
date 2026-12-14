// Golden checks for mirror cycle 585 (Android PR #676
// bounded session caches / anim byte bound / texture
// hint pruning). Pure data + self-check; mirrored by
// the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacBoundedSessionCaches585TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias C = MacBoundedSessionCaches585

        // Caps verbatim.
        check(C.maxObjectPropertiesEntries == 4_096, "cap-props")
        check(C.maxObjectOwnersEntries == 4_096, "cap-owners")
        check(C.maxGroupOwnedObjectsEntries == 4_096, "cap-group-owned")
        check(C.maxRequestedObjectPropsEntries == 8_192, "cap-req-props")
        check(C.maxLandmarkAssetCacheEntries == 512, "cap-landmark")
        check(C.maxKnownNamesEntries == 8_192, "cap-names")
        check(C.maxRequestedNamesEntries == 8_192, "cap-req-names")
        check(C.maxGroupNamesEntries == 2_048, "cap-group-names")
        check(C.maxRequestedGroupNamesEntries == 2_048, "cap-req-group")
        check(C.defaultMaxAnimCacheBytes == 8_388_608, "cap-anim-bytes")

        // LRU map: cap, access-order eviction, snapshot.
        let map = MacSynchronizedLruMap585<String, Int>(maxEntries: 3)
        map.put("a", 1); map.put("b", 2); map.put("c", 3)
        check(map.count == 3, "lru-count")
        _ = map.get("a")                 // a now newest
        map.put("d", 4)                  // evicts b, not a
        check(map.snapshot().map { $0.0 } == ["c", "a", "d"],
              "lru-snapshot")
        check(map.get("b") == nil && map.get("a") == 1, "lru-evict")
        check(map.put("a", 9) == 1 && map.count == 3, "lru-replace")
        check(map.compute("e") { _, old in (old ?? 0) + 1 } == 1,
              "lru-compute-new")
        check(map.compute("e") { _, _ in nil } == nil
              && !map.contains("e"), "lru-compute-remove")
        check(map.computeIfPresent("zz") { _, v in v } == nil,
              "lru-compute-absent")
        map.putAll([("x", 1), ("y", 2), ("z", 3), ("w", 4)])
        check(map.count == 3 && map.contains("w"), "lru-putall-cap")
        let clamped = MacSynchronizedLruMap585<String, Int>(maxEntries: 0)
        clamped.put("a", 1); clamped.put("b", 2)
        check(clamped.count == 1 && clamped.contains("b"), "lru-clamp")

        // LRU set.
        let set = MacSynchronizedLruSet585<Int>(maxEntries: 2)
        check(set.add(1) && !set.add(1) && set.add(2), "set-add")
        check(set.add(3) && !set.contains(1) && set.count == 2,
              "set-evict")
        check(set.remove(3) && !set.remove(3), "set-remove")

        // Estimator: 128+2*4 + (64+2*3+48*2+48*1)
        //          + (128+2*2+2*5) = 136 + 214 + 142.
        let bytes = C.estimateAnimBytes(
            emoteNameChars: 4,
            joints: [(nameChars: 3, rotations: 2, positions: 1)],
            constraints: [(sourceChars: 2, targetChars: 5)])
        check(bytes == 492, "anim-estimate")
        check(C.estimateAnimBytes(emoteNameChars: 0, joints: [],
                                  constraints: []) == 128,
              "anim-estimate-empty")
        check(C.estimateAnimBytes(
                emoteNameChars: -5,
                joints: [(nameChars: -1, rotations: -2, positions: -3)],
                constraints: []) == 128 + 64,
              "anim-estimate-negative-clamp")

        // Byte-bound admission.
        let resident: [(id: String, bytes: Int64)] =
            [("old", 5_000_000), ("mid", 3_000_000)]
        check(C.animEvictionPlan(residentEldestFirst: resident,
                                 incomingBytes: 100) == [],
              "anim-fits")
        check(C.animEvictionPlan(residentEldestFirst: resident,
                                 incomingBytes: 1_000_000) == ["old"],
              "anim-evict-eldest")
        check(C.animEvictionPlan(residentEldestFirst: resident,
                                 incomingBytes: 8_388_608)
              == ["old", "mid"], "anim-evict-all")
        check(C.animEvictionPlan(residentEldestFirst: resident,
                                 incomingBytes: 8_388_609) == nil,
              "anim-oversize-refused")

        // Texture hint pruning.
        typealias CS = C.TextureColorSpace585
        check(C.shouldPruneHints(hinted: [.srgb],
                                 residentFull: [.srgb],
                                 mediaResident: false,
                                 deferredThisFrame: false),
              "hint-prune-done")
        check(!C.shouldPruneHints(hinted: [.srgb, .linear],
                                  residentFull: [.srgb],
                                  mediaResident: false,
                                  deferredThisFrame: false),
              "hint-keep-partial")
        check(C.shouldPruneHints(hinted: [.srgb, .linear],
                                 residentFull: [],
                                 mediaResident: true,
                                 deferredThisFrame: false),
              "hint-media-counts")
        check(!C.shouldPruneHints(hinted: [.srgb],
                                  residentFull: [.srgb],
                                  mediaResident: false,
                                  deferredThisFrame: true),
              "hint-deferred-keeps")
        check(!C.shouldPruneHints(hinted: [],
                                  residentFull: [.srgb],
                                  mediaResident: false,
                                  deferredThisFrame: false),
              "hint-empty-noop")
        check(C.shouldDropHintsOnEvict(nonMediaResident: []),
              "hint-drop-last-evict")
        check(!C.shouldDropHintsOnEvict(nonMediaResident: [.linear]),
              "hint-keep-resident")

        // Session reset semantics.
        let state = MacBoundedSessionState585()
        let id = UUID()
        state.objectProperties.put(id, "p")
        state.requestedObjectProps.add(7)
        state.knownNames.put(id, "Name")
        state.groupNames.put(id, "Group")
        state.resetForRegionChange()
        check(state.objectProperties.count == 0
              && state.requestedObjectProps.count == 0,
              "reset-region-clears-objects")
        check(state.knownNames.get(id) == "Name"
              && state.groupNames.get(id) == "Group",
              "reset-region-keeps-names")
        state.resetAll()
        check(state.knownNames.count == 0
              && state.groupNames.count == 0,
              "reset-all-clears-names")
        _ = CS.srgb
        return failed
    }
}

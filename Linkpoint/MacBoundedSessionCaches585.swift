// Mirror cycle 585 (macOS) — bounded session caches,
// animation-cache byte bound, and texture-hint pruning.
// macOS translation of Android PR #676, merge 73d869cb
// ("bound anim cache, session maps, texture hints";
// 7 files, +598/-11 across the three production files
// and their tests). Merged to Android main; no shipped-
// build claim is made here. PR #619 remains owed.
//
// Android semantics, exactly:
//  1. Session maps that grew without bound become
//     access-ordered LRU collections with hard caps:
//     object properties 4096, object owners 4096,
//     group-owned objects 4096, requested object props
//     8192, landmark assets 512, known names 8192,
//     requested names 8192, group names 2048, requested
//     group names 2048. Reads refresh recency; inserting
//     past the cap evicts the eldest entry; snapshots are
//     taken under the same lock as mutation so packet
//     writers and UI readers never race a structural
//     update. On a region change the object-metadata
//     state and requested-props set reset while known
//     names survive.
//  2. The animation cache gains a byte bound: default
//     8 MiB, sized by an estimator — 128 + 2*emoteName
//     chars, per joint 64 + 2*name chars + 48 per
//     rotation key + 48 per position key, per constraint
//     128 + 2*(source+target volume chars).
//  3. Queued texture-upload hints are pruned once every
//     hinted colour space is resident-full (media counts
//     as resident-full) — but only on a frame where the
//     upload budget did not defer; and evicting the last
//     non-media resident of a texture drops its hints.
//
// Credited, not redone: MacViewerSession owns the live
// session, MacDiskCache/MacStreamingCacheController own
// disk budgets (cycle 584 added the multi-grid quota),
// MacSharedTextureStreamer/MacFilamentTextureUploads
// own texture residency, TextureEviction owns eviction
// order. What macOS lacked is these three bounds as one
// policy; live wiring is catch-up G-585-mac-1.
//
// macOS parameters (mouse + keyboard, multi-window
// resizable, menu bar, sandbox; Swift + SwiftUI,
// Filament/Metal; never an iOS/Android copy): each
// window owns its session, so caps are per window and
// the aggregate bound is windows x cap — closing a
// window releases its whole set, and no window's churn
// evicts another window's names. Texture hints are
// per-window renderer state for the same reason. No
// touch, safe-area, or single-window assumption.
//
// Defects not copied: Android's reset clears the
// published known-names flow but not its backing map
// (and never clears group names), so state resurrects
// on the next flush — here backing and published state
// reset together, and a full reset clears every map.
// A non-positive cap there evicts unpredictably — here
// it clamps to 1. The estimator can overflow on absurd
// key counts — here it saturates. An animation larger
// than the whole byte budget is not retained here
// rather than flushing every other entry for one item.

import Foundation

/// Thread-safe access-ordered LRU map. `get` and `set`
/// refresh recency; inserting past `maxEntries` evicts
/// the eldest entry. All operations, including snapshot
/// export, run under one lock.
final class MacSynchronizedLruMap585<Key: Hashable, Value> {
    let maxEntries: Int
    private let lock = NSLock()
    private var order: [Key] = []          // eldest first
    private var storage: [Key: Value] = [:]

    init(maxEntries: Int) {
        self.maxEntries = max(1, maxEntries)
    }

    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return storage.count
    }

    private func touchLocked(_ key: Key) {
        if let i = order.firstIndex(of: key) {
            order.remove(at: i)
            order.append(key)
        }
    }

    private func evictLocked() {
        while storage.count > maxEntries, let eldest = order.first {
            order.removeFirst()
            storage.removeValue(forKey: eldest)
        }
    }

    func get(_ key: Key) -> Value? {
        lock.lock(); defer { lock.unlock() }
        guard let value = storage[key] else { return nil }
        touchLocked(key)
        return value
    }

    /// Returns the previous value, if any.
    @discardableResult
    func put(_ key: Key, _ value: Value) -> Value? {
        lock.lock(); defer { lock.unlock() }
        let previous = storage[key]
        storage[key] = value
        if previous == nil { order.append(key) } else { touchLocked(key) }
        evictLocked()
        return previous
    }

    func putAll(_ entries: [(Key, Value)]) {
        lock.lock(); defer { lock.unlock() }
        for (key, value) in entries {
            if storage[key] == nil { order.append(key) } else { touchLocked(key) }
            storage[key] = value
        }
        evictLocked()
    }

    func contains(_ key: Key) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return storage[key] != nil
    }

    /// Atomic read-modify-write; returning nil removes.
    @discardableResult
    func compute(_ key: Key, _ remap: (Key, Value?) -> Value?) -> Value? {
        lock.lock(); defer { lock.unlock() }
        let next = remap(key, storage[key])
        if let next {
            if storage[key] == nil { order.append(key) } else { touchLocked(key) }
            storage[key] = next
            evictLocked()
        } else {
            storage.removeValue(forKey: key)
            order.removeAll { $0 == key }
        }
        return next
    }

    @discardableResult
    func computeIfPresent(_ key: Key, _ remap: (Key, Value) -> Value?) -> Value? {
        lock.lock(); defer { lock.unlock() }
        guard let current = storage[key] else { return nil }
        let next = remap(key, current)
        if let next {
            touchLocked(key)
            storage[key] = next
        } else {
            storage.removeValue(forKey: key)
            order.removeAll { $0 == key }
        }
        return next
    }

    @discardableResult
    func remove(_ key: Key) -> Value? {
        lock.lock(); defer { lock.unlock() }
        order.removeAll { $0 == key }
        return storage.removeValue(forKey: key)
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        order.removeAll()
        storage.removeAll()
    }

    /// Eldest-first snapshot, taken under the lock.
    func snapshot() -> [(Key, Value)] {
        lock.lock(); defer { lock.unlock() }
        return order.compactMap { key in storage[key].map { (key, $0) } }
    }
}

/// Thread-safe access-ordered LRU set, same contract.
final class MacSynchronizedLruSet585<Element: Hashable> {
    let maxEntries: Int
    private let backing: MacSynchronizedLruMap585<Element, Bool>

    init(maxEntries: Int) {
        self.maxEntries = max(1, maxEntries)
        self.backing = MacSynchronizedLruMap585(maxEntries: maxEntries)
    }

    var count: Int { backing.count }

    /// True when the element was newly added.
    @discardableResult
    func add(_ element: Element) -> Bool {
        backing.put(element, true) == nil
    }

    @discardableResult
    func remove(_ element: Element) -> Bool {
        backing.remove(element) != nil
    }

    func contains(_ element: Element) -> Bool { backing.contains(element) }
    func clear() { backing.clear() }
    func snapshot() -> [Element] { backing.snapshot().map { $0.0 } }
}

enum MacBoundedSessionCaches585 {
    // Caps, verbatim from Android PR #676.
    static let maxObjectPropertiesEntries = 4_096
    static let maxObjectOwnersEntries = 4_096
    static let maxGroupOwnedObjectsEntries = 4_096
    static let maxRequestedObjectPropsEntries = 8_192
    static let maxLandmarkAssetCacheEntries = 512
    static let maxKnownNamesEntries = 8_192
    static let maxRequestedNamesEntries = 8_192
    static let maxGroupNamesEntries = 2_048
    static let maxRequestedGroupNamesEntries = 2_048

    static let defaultMaxAnimCacheBytes: Int64 = 8 * 1024 * 1024

    /// Android estimator, saturating instead of wrapping.
    static func estimateAnimBytes(
        emoteNameChars: Int,
        joints: [(nameChars: Int, rotations: Int, positions: Int)],
        constraints: [(sourceChars: Int, targetChars: Int)]
    ) -> Int64 {
        func add(_ a: Int64, _ b: Int64) -> Int64 {
            let (sum, overflow) = a.addingReportingOverflow(b)
            return overflow ? Int64.max : sum
        }
        func term(_ base: Int64, _ chars: Int) -> Int64 {
            add(base, Int64(max(0, chars)) * 2)
        }
        var total = term(128, emoteNameChars)
        for joint in joints {
            var jointBytes = term(64, joint.nameChars)
            jointBytes = add(jointBytes, Int64(max(0, joint.rotations)) * 48)
            jointBytes = add(jointBytes, Int64(max(0, joint.positions)) * 48)
            total = add(total, jointBytes)
        }
        for constraint in constraints {
            var bytes = term(128, constraint.sourceChars)
            bytes = add(bytes, Int64(max(0, constraint.targetChars)) * 2)
            total = add(total, bytes)
        }
        return total
    }

    /// Byte-bounded animation cache admission: evict
    /// eldest entries until the new entry fits. An entry
    /// larger than the whole budget is refused (returns
    /// nil) instead of flushing the cache.
    static func animEvictionPlan(
        residentEldestFirst: [(id: String, bytes: Int64)],
        incomingBytes: Int64,
        maxCachedBytes: Int64 = defaultMaxAnimCacheBytes
    ) -> [String]? {
        let budget = max(0, maxCachedBytes)
        let incoming = max(0, incomingBytes)
        if incoming > budget { return nil }
        var total = residentEldestFirst.reduce(Int64(0)) {
            $0 + max(0, $1.bytes)
        }
        var evict: [String] = []
        for entry in residentEldestFirst {
            if total + incoming <= budget { break }
            evict.append(entry.id)
            total -= max(0, entry.bytes)
        }
        return evict
    }

    enum TextureColorSpace585: Hashable {
        case srgb
        case linear
    }

    /// Hint pruning after an upload frame: drop the
    /// queued hints for `id` only when the frame did not
    /// defer AND every hinted colour space is resident-
    /// full (a media texture counts as resident-full for
    /// both spaces, as on Android).
    static func shouldPruneHints(
        hinted: Set<TextureColorSpace585>,
        residentFull: Set<TextureColorSpace585>,
        mediaResident: Bool,
        deferredThisFrame: Bool
    ) -> Bool {
        if deferredThisFrame || hinted.isEmpty { return false }
        if mediaResident { return true }
        return hinted.isSubset(of: residentFull)
    }

    /// Evicting a texture drops its queued hints when no
    /// non-media resident remains in either colour space.
    static func shouldDropHintsOnEvict(
        nonMediaResident: Set<TextureColorSpace585>
    ) -> Bool {
        nonMediaResident.isEmpty
    }
}

/// One window's bounded session state. Region change
/// resets object metadata + requested props and keeps
/// known names; full reset clears everything, backing
/// and published state together.
final class MacBoundedSessionState585 {
    let objectProperties = MacSynchronizedLruMap585<UUID, String>(
        maxEntries: MacBoundedSessionCaches585.maxObjectPropertiesEntries)
    let objectOwners = MacSynchronizedLruMap585<UUID, UUID>(
        maxEntries: MacBoundedSessionCaches585.maxObjectOwnersEntries)
    let groupOwnedObjects = MacSynchronizedLruSet585<UUID>(
        maxEntries: MacBoundedSessionCaches585.maxGroupOwnedObjectsEntries)
    let requestedObjectProps = MacSynchronizedLruSet585<Int64>(
        maxEntries: MacBoundedSessionCaches585.maxRequestedObjectPropsEntries)
    let landmarkAssets = MacSynchronizedLruMap585<UUID, String>(
        maxEntries: MacBoundedSessionCaches585.maxLandmarkAssetCacheEntries)
    let knownNames = MacSynchronizedLruMap585<UUID, String>(
        maxEntries: MacBoundedSessionCaches585.maxKnownNamesEntries)
    let requestedNames = MacSynchronizedLruSet585<UUID>(
        maxEntries: MacBoundedSessionCaches585.maxRequestedNamesEntries)
    let groupNames = MacSynchronizedLruMap585<UUID, String>(
        maxEntries: MacBoundedSessionCaches585.maxGroupNamesEntries)
    let requestedGroupNames = MacSynchronizedLruSet585<UUID>(
        maxEntries: MacBoundedSessionCaches585.maxRequestedGroupNamesEntries)

    func resetForRegionChange() {
        objectProperties.clear()
        objectOwners.clear()
        groupOwnedObjects.clear()
        requestedObjectProps.clear()
        // Known names (and group names) survive a region
        // change, as on Android.
    }

    func resetAll() {
        resetForRegionChange()
        landmarkAssets.clear()
        knownNames.clear()
        requestedNames.clear()
        groupNames.clear()
        requestedGroupNames.clear()
    }
}

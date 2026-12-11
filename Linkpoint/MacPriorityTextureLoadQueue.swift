import Foundation

// MARK: - Priority texture load queue (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `PriorityTextureLoadQueue`
// (`viewer/world/shared/PriorityTextureLoadQueue.kt` at
// Android trunk `c6c98df0`, 117 lines) — the deduplicated
// priority queue for texture uploads and upgrades.
// Same ordering, same dedup/merge rules, same budget
// drain, translated to macOS parameters:
//
// - The trunk's `java.util.PriorityQueue` becomes a
//   hand-rolled binary heap: Swift has no heap in the
//   standard library, and the heap is the ordering —
//   (tier, distanceSq, generation) ascending — so it
//   lives here rather than behind a sort per drain.
// - The trunk's `synchronized(lock)` becomes one
//   `NSLock`; `drainBudgeted` still runs its consumer
//   outside the lock so it can safely trigger GPU
//   uploads (the trunk's note, kept).
// - Tier order is the trunk's drain order: self avatar
//   -> nearby avatars/HUDs -> near prims -> distant
//   world -> predictive preview mips, within the frame's
//   time and byte budget (the governor's snapshot sets
//   the budget; the streamer owns the drain).
// - Apple proof pending — no Xcode compile on this VM.

/// Lumiya `GLLoadQueue`-inspired deduplicated priority
/// queue for texture uploads and upgrades.
///
/// Keeps GPU uploads deterministic and stutter-free on
/// dense regions by always draining the closest,
/// highest-tier textures first within the frame's time
/// and byte budget.
final class MacPriorityTextureLoadQueue {
    struct Request: Comparable, Equatable {
        var id: UUID
        var priorityTier: Int
        var distanceSq: Float
        var targetMaxDimension: Int
        var highPriority: Bool
        var generation: Int64

        static func < (lhs: Request, rhs: Request) -> Bool {
            if lhs.priorityTier != rhs.priorityTier { return lhs.priorityTier < rhs.priorityTier }
            if lhs.distanceSq != rhs.distanceSq { return lhs.distanceSq < rhs.distanceSq }
            return lhs.generation < rhs.generation
        }
    }

    private let lock = NSLock()
    private var heap: [Request] = []
    private var latestById: [UUID: Request] = [:]
    private var nextGeneration: Int64 = 1

    var pendingCount: Int {
        lock.lock(); defer { lock.unlock() }
        return latestById.count
    }

    func enqueue(
        id: UUID,
        priorityTier: Int,
        distanceSq: Float,
        targetMaxDimension: Int,
        highPriority: Bool? = nil
    ) {
        let safeDistSq: Float = distanceSq.isFinite && distanceSq >= 0 ? distanceSq : 0
        let high = highPriority ?? (priorityTier <= Self.tierOtherAvatarOrHud)
        lock.lock(); defer { lock.unlock() }
        if let existing = latestById[id],
           existing.priorityTier <= priorityTier,
           existing.distanceSq <= safeDistSq * 1.15,
           existing.targetMaxDimension >= targetMaxDimension {
            return
        }
        let gen = nextGeneration
        nextGeneration += 1
        let mergedTier = latestById[id].map { min($0.priorityTier, priorityTier) } ?? priorityTier
        let mergedTarget = latestById[id].map { max($0.targetMaxDimension, targetMaxDimension) } ?? targetMaxDimension
        let mergedHigh = high || (latestById[id]?.highPriority == true)
        let req = Request(id: id, priorityTier: mergedTier, distanceSq: safeDistSq, targetMaxDimension: mergedTarget, highPriority: mergedHigh, generation: gen)
        latestById[id] = req
        heapAppend(req)
    }

    /// Cycle 442 (Android PR60 0cb89702): remove any queued
    /// entry for `id`; true if an active entry was removed.
    /// Stale heap nodes are skipped by `pollNext` as usual.
    @discardableResult
    func remove(id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return latestById.removeValue(forKey: id) != nil
    }

    /// Cycle 442 (PR60): remove and return the
    /// lowest-priority queued request — highest
    /// `priorityTier`, farthest `distanceSq`, oldest
    /// `generation` (the maximum under `Request.<`) —
    /// skipping `excludeId`. Ready-queue byte-cap victim.
    func pollLowestPriority(excludeId: UUID? = nil) -> Request? {
        lock.lock(); defer { lock.unlock() }
        var victim: Request? = nil
        for req in latestById.values {
            if req.id == excludeId { continue }
            if victim == nil || victim! < req { victim = req }
        }
        if let victim { latestById.removeValue(forKey: victim.id) }
        return victim
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        heap.removeAll()
        latestById.removeAll()
    }

    /// Pop highest-priority requests up to `maxItems`
    /// while `shouldContinue` returns `true`. The
    /// consumer executes outside the queue lock so it can
    /// safely trigger GPU uploads. Returning `false` from
    /// the consumer stops draining (e.g. if an upload hit
    /// the byte cap).
    @discardableResult
    func drainBudgeted(
        maxItems: Int,
        maxPriorityTier: Int = Int.max,
        shouldContinue: () -> Bool,
        consumer: (Request) -> Bool
    ) -> Int {
        if maxItems <= 0 { return 0 }
        var processed = 0
        while processed < maxItems && shouldContinue() {
            guard let next = pollNext(maxPriorityTier: maxPriorityTier) else { break }
            processed += 1
            if !consumer(next) { break }
        }
        return processed
    }

    func pollNext(maxPriorityTier: Int = Int.max) -> Request? {
        lock.lock(); defer { lock.unlock() }
        while !heap.isEmpty {
            guard let head = heap.first else { return nil }
            let current = latestById[head.id]
            if current == nil || current!.generation != head.generation {
                _ = heapRemoveFirst()
                continue
            }
            if head.priorityTier > maxPriorityTier { return nil }
            _ = heapRemoveFirst()
            latestById.removeValue(forKey: head.id)
            return head
        }
        return nil
    }

    // MARK: - Binary heap (min-heap on Request.<)

    private func heapAppend(_ req: Request) {
        heap.append(req)
        var i = heap.count - 1
        while i > 0 {
            let parent = (i - 1) / 2
            if heap[i] < heap[parent] {
                heap.swapAt(i, parent)
                i = parent
            } else {
                break
            }
        }
    }

    /// Remove and return the heap head (the minimum).
    /// Returns nil when empty. Must be called with the
    /// lock held.
    private func heapRemoveFirst() -> Request? {
        guard !heap.isEmpty else { return nil }
        let head = heap[0]
        let last = heap.removeLast()
        if !heap.isEmpty {
            heap[0] = last
            var i = 0
            while true {
                let left = 2 * i + 1
                let right = left + 1
                var smallest = i
                if left < heap.count && heap[left] < heap[smallest] { smallest = left }
                if right < heap.count && heap[right] < heap[smallest] { smallest = right }
                if smallest == i { break }
                heap.swapAt(i, smallest)
                i = smallest
            }
        }
        return head
    }

    static let tierSelfAvatar = 0
    static let tierOtherAvatarOrHud = 1
    static let tierWorldNear = 2
    static let tierWorldDistant = 3
    static let tierPreviewMip = 4
}

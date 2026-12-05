import Foundation
import simd

// MARK: - Background frame prep worker (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `BackgroundFramePrepWorker`
// (`viewer/world/shared/BackgroundFramePrepWorker.kt` at
// Android trunk `c6c98df0`, 136 lines) — the
// single-thread background scene preparation worker.
// Same schedule / consume / invalidate / shutdown
// contract, translated to macOS parameters:
//
// - The trunk's single-thread `ExecutorService` becomes
//   a serial `DispatchQueue`
//   ("linkpoint.frame-prep"); the trunk's
//   `AtomicBoolean` busy flag and `@Volatile` latest
//   snapshot become one `NSLock`-guarded pair.
// - The culling call is the indexed
//   `MacSharedSceneCuller.collectCandidates(index:...)`
//   (the trunk calls the same overload on `SceneStore`);
//   the prepared snapshot swaps lock-free onto the
//   render thread via the guarded `latest` slot, and
//   `consumeIfFresh` clears it on take.
// - The camera-cell freshness rule is the trunk's:
//   same scene version, draw distance, mouselook flag,
//   filter, self id, and camera within 1.5 m squared
//   (tolerance 2.25 m²).
// - No renderer consumes this yet and no 3D view exists
//   on macOS yet: the session adapter owns the worker
//   and the Metal world view schedules it per frame when
//   it lands (O185-1). Apple proof pending — no Xcode
//   compile on this VM.

/// Single-thread background scene preparation worker.
///
/// Offloads spatial octree frustum culling and candidate
/// sorting from the frame loop so dense regions keep
/// smooth frame pacing while the latest prepared snapshot
/// swaps onto the render thread.
final class MacBackgroundFramePrepWorker {
    struct PreparedScene: Equatable {
        var sceneVersion: Int64
        var camPos: simd_float3
        var drawDistanceMeters: Float
        var isMouselook: Bool
        var filter: MacRenderDebugFilter
        var selfLocalId: Int64?
        var culling: MacSceneCullingResult

        func matches(
            sceneVersion: Int64,
            camPos: simd_float3,
            drawDistanceMeters: Float,
            isMouselook: Bool,
            filter: MacRenderDebugFilter,
            selfLocalId: Int64?,
            toleranceMetersSq: Float = 2.25
        ) -> Bool {
            if self.sceneVersion != sceneVersion { return false }
            if self.drawDistanceMeters != drawDistanceMeters { return false }
            if self.isMouselook != isMouselook { return false }
            if self.filter != filter { return false }
            if self.selfLocalId != selfLocalId { return false }
            let d = self.camPos - camPos
            return (d.x * d.x + d.y * d.y + d.z * d.z) <= toleranceMetersSq
        }
    }

    private let worker = DispatchQueue(label: "linkpoint.frame-prep", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false
    private var closed = false
    private var latest: PreparedScene?

    init() {}

    /// Submit an async octree culling job if idle; drops
    /// duplicate overlapping work.
    func schedule(
        index: MacSceneIndex,
        camPos: simd_float3,
        drawDistanceMeters: Float,
        culler: MacFrustumCuller?,
        filter: MacRenderDebugFilter,
        selfLocalId: Int64?,
        isMouselook: Bool,
        waterHiddenLocalIds: Set<Int64>,
        isJellyDolledSnapshot: Set<Int64>
    ) {
        lock.lock()
        if closed || busy {
            lock.unlock()
            return
        }
        busy = true
        lock.unlock()
        let versionAtStart = index.version
        let hiddenCopy = waterHiddenLocalIds.isEmpty ? Set<Int64>() : waterHiddenLocalIds
        worker.async { [weak self] in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.busy = false
                self.lock.unlock()
            }
            self.lock.lock()
            let isClosed = self.closed
            self.lock.unlock()
            if isClosed { return }
            let result = MacSharedSceneCuller.collectCandidates(
                index: index,
                cam: camPos,
                drawDistanceMeters: drawDistanceMeters,
                culler: culler,
                filter: filter,
                selfLocalId: selfLocalId,
                isMouselook: isMouselook,
                waterHiddenLocalIds: hiddenCopy,
                isJellyDolled: { id in isJellyDolledSnapshot.contains(id) }
            )
            self.lock.lock()
            let stillOpen = !self.closed
            self.lock.unlock()
            if stillOpen {
                self.lock.lock()
                self.latest = PreparedScene(
                    sceneVersion: versionAtStart,
                    camPos: camPos,
                    drawDistanceMeters: drawDistanceMeters,
                    isMouselook: isMouselook,
                    filter: filter,
                    selfLocalId: selfLocalId,
                    culling: result
                )
                self.lock.unlock()
            }
        }
    }

    /// Consume and clear the latest prepared result if it
    /// matches the current scene & camera cell.
    func consumeIfFresh(
        sceneVersion: Int64,
        camPos: simd_float3,
        drawDistanceMeters: Float,
        isMouselook: Bool,
        filter: MacRenderDebugFilter,
        selfLocalId: Int64?
    ) -> MacSceneCullingResult? {
        lock.lock(); defer { lock.unlock() }
        guard let snap = latest else { return nil }
        if !snap.matches(
            sceneVersion: sceneVersion,
            camPos: camPos,
            drawDistanceMeters: drawDistanceMeters,
            isMouselook: isMouselook,
            filter: filter,
            selfLocalId: selfLocalId
        ) {
            return nil
        }
        latest = nil
        return snap.culling
    }

    func invalidate() {
        lock.lock(); defer { lock.unlock() }
        latest = nil
    }

    func shutdown() {
        lock.lock()
        closed = true
        latest = nil
        lock.unlock()
    }
}

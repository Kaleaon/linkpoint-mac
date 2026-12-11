import Foundation

// Mirror cycle 437 pinned vectors: the macOS analogue of
// Android's SwapChainLifecycleTest (PR81, 8 tests) plus the
// mac-only occlusion/minimize/resize rules. Fake chains, fake
// backend drain flag, recorded schedule/cancel — no Filament,
// no socket. Run from a debug harness / first Xcode test
// target; on this VM verified by the python mirror in the
// cycle record (no Xcode — Apple proof pending).

@MainActor
enum MacSwapChainLifecycleTestVectors {
    private final class FakeSwapChain {
        let name: String
        init(_ name: String) { self.name = name }
    }

    static func pinnedVectors437() -> [String: Bool] {
        var out: [String: Bool] = [:]
        var drained = true
        var destroyed: [String] = []
        var flushTimeouts: [Int64] = []
        var scheduledDelays: [Int64] = []
        var cancelCalls = 0

        func makeCoordinator()
            -> MacSwapChainLifecycleCoordinator<FakeSwapChain> {
            drained = true
            destroyed = []
            flushTimeouts = []
            scheduledDelays = []
            cancelCalls = 0
            return MacSwapChainLifecycleCoordinator<FakeSwapChain>(
                flushAndWait: { timeout in
                    flushTimeouts.append(timeout)
                    return drained
                },
                destroySwapChain: { destroyed.append($0.name) },
                scheduleDeferredDrain: { scheduledDelays.append($0) },
                cancelDeferredDrain: { cancelCalls += 1 })
        }

        // 1. Detach destroys synchronously when flush succeeds
        // within the 1.2 s budget.
        var c = makeCoordinator()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        let syncResult = c.onWindowSurfaceDetached()
        out["syncDestroy"] = syncResult && destroyed == ["w1"]
            && c.windowSwapChain == nil && !c.hasPendingDestroy
            && flushTimeouts == [1_200_000_000]

        // 2. Stalled backend: detach defers instead of blocking,
        // clears the window chain at once, schedules 50 ms
        // retry; drain destroys once the backend recovers.
        c = makeCoordinator()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        drained = false
        let deferredResult = c.onWindowSurfaceDetached()
        let deferredState = !deferredResult && destroyed.isEmpty
            && c.windowSwapChain == nil && c.pendingDestroyCount == 1
            && scheduledDelays == [50]
        _ = c.drainPending()
        let stillPending = destroyed.isEmpty && c.pendingDestroyCount == 1
        drained = true
        let drainedCount = c.drainPending()
        out["deferredDestroy"] = deferredState && stillPending
            && drainedCount == 1 && destroyed == ["w1"]
            && !c.hasPendingDestroy && cancelCalls == 1

        // 3. Rapid detach/attach while stalled: FIFO order, no
        // leak, new window chain usable immediately.
        c = makeCoordinator()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        drained = false
        _ = c.onWindowSurfaceDetached()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w2") }
        _ = c.onWindowSurfaceDetached()
        let fifoPending = c.pendingDestroyCount == 2 && destroyed.isEmpty
        drained = true
        _ = c.drainPending()
        out["rapidFifo"] = fifoPending && destroyed == ["w1", "w2"]
            && !c.hasPendingDestroy

        // 4. Duplicate attach without detach retires the
        // previous window chain (bounded), keeps the new one.
        c = makeCoordinator()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        let second = c.onWindowSurfaceAttached { FakeSwapChain("w2") }
        out["duplicateAttach"] = destroyed == ["w1"]
            && c.windowSwapChain === second

        // 5. Headless: lazy, only with no window chain, retired
        // with the 2 ms probe on attach.
        c = makeCoordinator()
        let headless = c.ensureHeadlessSwapChain { FakeSwapChain("h1") }
        let headlessAgain = c.ensureHeadlessSwapChain { FakeSwapChain("h2") }
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        let headlessWhileWindow = c.ensureHeadlessSwapChain {
            FakeSwapChain("h3")
        }
        out["headless"] = headless != nil && headless === headlessAgain
            && destroyed == ["h1"] && c.headlessSwapChain == nil
            && headlessWhileWindow == nil
            && flushTimeouts.contains(2_000_000)

        // 6. destroyAll cancels drains and destroys headless,
        // window, and pending chains.
        c = makeCoordinator()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        drained = false
        _ = c.onWindowSurfaceDetached()
        drained = true
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w2") }
        _ = c.ensureHeadlessSwapChain { FakeSwapChain("h1") }
        c.destroyAll()
        out["destroyAll"] = destroyed == ["w1", "w2"]
            && c.windowSwapChain == nil && c.headlessSwapChain == nil
            && !c.hasPendingDestroy && cancelCalls >= 1

        // 7. Constants stay far below any hang threshold.
        out["constants"] =
            MacSwapChainLifecycleCoordinator<FakeSwapChain>
                .defaultSurfaceDestroyFlushTimeoutNanos == 1_200_000_000
            && MacSwapChainLifecycleCoordinator<FakeSwapChain>
                .defaultProbeFlushTimeoutNanos == 2_000_000
            && MacSwapChainLifecycleCoordinator<FakeSwapChain>
                .defaultRetryDelayMs == 50

        // 8. beginFrame gating: update only inside a successful
        // beginFrame, endFrame balances, refusal reports
        // backpressure and skips update (window + headless).
        c = makeCoordinator()
        _ = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        var events: [String] = []
        let okFrame = c.runWindowFrame(
            beginFrame: { _ in events.append("begin"); return true },
            update: { events.append("update") },
            endFrame: { events.append("end") },
            onBackpressure: { events.append("pressure") })
        let refusedFrame = c.runWindowFrame(
            beginFrame: { _ in events.append("begin"); return false },
            update: { events.append("update") },
            endFrame: { events.append("end") },
            onBackpressure: { events.append("pressure") })
        out["beginFrameGating"] = okFrame && !refusedFrame
            && events == ["begin", "update", "end", "begin", "pressure"]

        // 9. mac-only: occlusion/minimize pause frames but keep
        // the chain; resize never recreates it.
        c = makeCoordinator()
        let kept = c.onWindowSurfaceAttached { FakeSwapChain("w1") }
        c.onWindowOcclusionChanged(occluded: true)
        var ranWhileOccluded = false
        _ = c.runWindowFrame(
            beginFrame: { _ in true },
            update: { ranWhileOccluded = true },
            endFrame: {},
            onBackpressure: {})
        c.onWindowOcclusionChanged(occluded: false)
        c.onWindowMiniaturized(true)
        let minimizedState = c.surfaceState == .minimized
        c.onWindowMiniaturized(false)
        c.onWindowResized(width: 1600, height: 900)
        out["occlusionMinimizeResize"] = !ranWhileOccluded
            && minimizedState && destroyed.isEmpty
            && c.windowSwapChain === kept
            && c.drawableSize.width == 1600
            && c.drawableSize.height == 900

        return out
    }
}

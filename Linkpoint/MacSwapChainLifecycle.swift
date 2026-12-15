import Foundation
import Observation

// MARK: - macOS SwapChain lifecycle (mirror cycle 437)
//
// Android PR81 (97376346, issue-36) stopped
// WorldRenderer.surfaceDestroyed from ANR-ing: Filament's
// Engine.destroySwapChain internally flushAndWaits unbounded,
// so the new SwapChainLifecycleCoordinator probes
// engine.flushAndWait(1.2 s) first, clears the window SwapChain
// immediately either way, defers destruction FIFO to a 50 ms
// main-thread retry loop (2 ms probe) when the backend is
// stalled, retires headless/stale chains on surfaceCreated,
// lazily creates the 1x1 headless chain only with no window
// chain, destroyAll()s on destroy(), and gates update() inside
// renderer.beginFrame(...) with endFrame() in finally and
// recordFrameHealth(true) on backpressure.
//
// macOS translation — NOT a copy. The mac shell has no live
// Filament NSView/CAMetalLayer surface yet (SessionView world
// pane is still a placeholder), so this lands the coordinator
// contract + the app-level surface store it will plug into,
// expressed in macOS parameters:
//   * Window close / view detach is the surfaceDestroyed
//     analogue (bounded teardown, never block the main thread
//     on a stalled Metal backend — a beachball, not an ANR).
//   * Minimize and occlusion (NSWindow.didMiniaturize /
//     occlusionState) PAUSE frame submission but KEEP the
//     SwapChain: a mac window and its CAMetalLayer persist
//     across minimize/occlusion, so tearing down and
//     recreating on deminiaturize would be pure churn. This
//     deliberately differs from Android surface loss.
//   * Live resize never recreates the SwapChain; it records
//     the new drawable size for the viewport only.
//   * Multi-window: one coordinator per window surface (the
//     store keys them by window identity); the headless 1x1
//     chain is the background-warmup analogue when every
//     window is closed/occluded.
//   * App termination destroyAll()s every coordinator (wired
//     in LinkpointApp next to the cycle-436 MCP teardown).
// The engine seam is nil until the Filament Metal view lands,
// so nothing creates a real SwapChain yet — honestly dormant,
// never faked parity. Base untouched (U-67).

/// Whether the window surface may submit frames right now.
enum MacWindowSurfaceState: Equatable {
    case detached
    case attached
    case occluded
    case minimized

    var canBeginFrame: Bool { self == .attached }
}

/// Bounded-flush SwapChain coordinator, generic over the
/// platform SwapChain handle so vectors run without Filament.
/// All calls on the main actor (the Filament engine thread).
@MainActor
final class MacSwapChainLifecycleCoordinator<SwapChain: AnyObject> {
    /// 1.2 s: generous for a heavy frame, far below any
    /// user-visible hang threshold (Android: 5 s ANR).
    static var defaultSurfaceDestroyFlushTimeoutNanos: Int64 { 1_200_000_000 }
    /// 2 ms probe for headless retirement / deferred drains.
    static var defaultProbeFlushTimeoutNanos: Int64 { 2_000_000 }
    /// 50 ms main-queue retry cadence while backend drains.
    static var defaultRetryDelayMs: Int64 { 50 }

    private let flushAndWait: (Int64) -> Bool
    private let destroySwapChain: (SwapChain) -> Void
    private let scheduleDeferredDrain: (Int64) -> Void
    private let cancelDeferredDrain: () -> Void
    private let surfaceDestroyFlushTimeoutNanos: Int64
    private let probeFlushTimeoutNanos: Int64
    private let retryDelayMs: Int64

    private(set) var windowSwapChain: SwapChain?
    private(set) var headlessSwapChain: SwapChain?
    private var pendingDestroy: [SwapChain] = []
    private var drainScheduled = false
    private(set) var surfaceState: MacWindowSurfaceState = .detached
    /// Last live-resize drawable size; resize never recreates.
    private(set) var drawableSize: (width: Int, height: Int) = (0, 0)

    var pendingDestroyCount: Int { pendingDestroy.count }
    var hasPendingDestroy: Bool { !pendingDestroy.isEmpty }

    init(flushAndWait: @escaping (Int64) -> Bool,
         destroySwapChain: @escaping (SwapChain) -> Void,
         scheduleDeferredDrain: @escaping (Int64) -> Void = { _ in },
         cancelDeferredDrain: @escaping () -> Void = {},
         surfaceDestroyFlushTimeoutNanos: Int64 =
            MacSwapChainLifecycleCoordinator.defaultSurfaceDestroyFlushTimeoutNanos,
         probeFlushTimeoutNanos: Int64 =
            MacSwapChainLifecycleCoordinator.defaultProbeFlushTimeoutNanos,
         retryDelayMs: Int64 =
            MacSwapChainLifecycleCoordinator.defaultRetryDelayMs) {
        self.flushAndWait = flushAndWait
        self.destroySwapChain = destroySwapChain
        self.scheduleDeferredDrain = scheduleDeferredDrain
        self.cancelDeferredDrain = cancelDeferredDrain
        self.surfaceDestroyFlushTimeoutNanos = surfaceDestroyFlushTimeoutNanos
        self.probeFlushTimeoutNanos = probeFlushTimeoutNanos
        self.retryDelayMs = retryDelayMs
    }

    /// Window surface attached (view moved into a window with a
    /// valid CAMetalLayer). Retires headless + any stale window
    /// chain with bounded flushes, drains pending, then creates.
    @discardableResult
    func onWindowSurfaceAttached(
        createWindowSwapChain: () -> SwapChain) -> SwapChain {
        retireHeadlessSwapChain()
        if let previous = windowSwapChain {
            windowSwapChain = nil
            retire(previous, flushTimeoutNanos: surfaceDestroyFlushTimeoutNanos)
        }
        if hasPendingDestroy { drainPending() }
        let created = createWindowSwapChain()
        windowSwapChain = created
        surfaceState = .attached
        return created
    }

    /// Window closing / view detaching. Clears the window chain
    /// immediately so no frame can target it; returns true when
    /// destroyed synchronously (or none active), false when
    /// deferred behind a stalled backend. The retained
    /// CAMetalLayer reference keeps the native surface alive
    /// until the deferred destroy runs.
    @discardableResult
    func onWindowSurfaceDetached() -> Bool {
        surfaceState = .detached
        guard let current = windowSwapChain else { return true }
        windowSwapChain = nil
        return retire(current, flushTimeoutNanos: surfaceDestroyFlushTimeoutNanos)
    }

    /// Minimize/occlusion transitions: pause, never tear down.
    func onWindowOcclusionChanged(occluded: Bool) {
        guard surfaceState != .detached else { return }
        surfaceState = occluded ? .occluded : .attached
    }

    func onWindowMiniaturized(_ miniaturized: Bool) {
        guard surfaceState != .detached else { return }
        surfaceState = miniaturized ? .minimized : .attached
    }

    /// Live resize: viewport/drawable size only, no recreate.
    func onWindowResized(width: Int, height: Int) {
        drawableSize = (max(width, 0), max(height, 0))
    }

    /// Lazy 1x1 headless chain for background warmup; nil while
    /// a window chain is active or creation fails.
    func ensureHeadlessSwapChain(
        createHeadlessSwapChain: () -> SwapChain?) -> SwapChain? {
        if windowSwapChain != nil { return nil }
        if let existing = headlessSwapChain { return existing }
        let created = createHeadlessSwapChain()
        headlessSwapChain = created
        return created
    }

    @discardableResult
    func retireHeadlessSwapChain() -> Bool {
        guard let current = headlessSwapChain else { return true }
        headlessSwapChain = nil
        return retire(current, flushTimeoutNanos: probeFlushTimeoutNanos)
    }

    /// Reclaim deferred chains FIFO once a probe confirms the
    /// backend drained; returns how many were destroyed.
    @discardableResult
    func drainPending(timeoutNanos: Int64? = nil) -> Int {
        drainScheduled = false
        guard hasPendingDestroy else { return 0 }
        guard flushAndWait(timeoutNanos ?? probeFlushTimeoutNanos) else {
            scheduleDrainIfNeeded()
            return 0
        }
        var destroyed = 0
        while !pendingDestroy.isEmpty {
            destroySwapChain(pendingDestroy.removeFirst())
            destroyed += 1
        }
        cancelDeferredDrain()
        return destroyed
    }

    /// Final teardown (app termination / engine destroy, after
    /// the engine's own flush): everything, synchronously.
    func destroyAll() {
        cancelDeferredDrain()
        drainScheduled = false
        if let headless = headlessSwapChain { destroySwapChain(headless) }
        headlessSwapChain = nil
        if let window = windowSwapChain { destroySwapChain(window) }
        windowSwapChain = nil
        while !pendingDestroy.isEmpty {
            destroySwapChain(pendingDestroy.removeFirst())
        }
        surfaceState = .detached
    }

    /// beginFrame gating (PR81): update runs ONLY inside a
    /// successful beginFrame, endFrame always balances it, and
    /// a refused beginFrame reports GPU backpressure instead
    /// of running update against a dead/full queue. Occluded
    /// or minimized windows skip submission entirely.
    @discardableResult
    func runWindowFrame(beginFrame: (SwapChain) -> Bool,
                        update: () -> Void,
                        endFrame: () -> Void,
                        onBackpressure: () -> Void) -> Bool {
        if hasPendingDestroy { drainPending() }
        guard surfaceState.canBeginFrame,
              let chain = windowSwapChain else { return false }
        guard beginFrame(chain) else {
            onBackpressure()
            return false
        }
        defer { endFrame() }
        update()
        return true
    }

    /// Headless warmup frame: same gating, 1x1 chain.
    @discardableResult
    func runHeadlessFrame(createHeadlessSwapChain: () -> SwapChain?,
                          beginFrame: (SwapChain) -> Bool,
                          update: () -> Void,
                          endFrame: () -> Void,
                          onBackpressure: () -> Void) -> Bool {
        guard let chain = ensureHeadlessSwapChain(
            createHeadlessSwapChain: createHeadlessSwapChain)
        else { return false }
        guard beginFrame(chain) else {
            onBackpressure()
            return false
        }
        defer { endFrame() }
        update()
        return true
    }

    private func retire(_ chain: SwapChain,
                        flushTimeoutNanos: Int64) -> Bool {
        if pendingDestroy.isEmpty && flushAndWait(flushTimeoutNanos) {
            destroySwapChain(chain)
            return true
        }
        pendingDestroy.append(chain)
        scheduleDrainIfNeeded()
        return false
    }

    private func scheduleDrainIfNeeded() {
        guard !drainScheduled, hasPendingDestroy else { return }
        drainScheduled = true
        scheduleDeferredDrain(retryDelayMs)
    }
}

/// Opaque handle the store vends until the real Filament
/// SwapChain type is linked into the mac shell.
final class MacSwapChainHandle {
    let windowKey: String
    init(windowKey: String) { self.windowKey = windowKey }
}

/// The Filament engine seam. Nil until the Metal NSView lands;
/// when it does, flushAndWait maps to Engine.flushAndWait(ns)
/// and destroy to Engine.destroySwapChain.
@MainActor
protocol MacSwapChainEngine: AnyObject {
    func flushAndWait(timeoutNanos: Int64) -> Bool
    func destroySwapChain(_ handle: MacSwapChainHandle)
    func createWindowSwapChain(windowKey: String) -> MacSwapChainHandle
    func createHeadlessSwapChain() -> MacSwapChainHandle?
}

/// App-level registry: one coordinator per window surface,
/// deferred drains retried on the main queue at 50 ms.
@MainActor
@Observable
final class MacSwapChainSurfaceStore { // c628 batch 11
    private(set) var pendingDestroyCount = 0
    private(set) var attachedWindowCount = 0

    @ObservationIgnored var engine: MacSwapChainEngine?
    @ObservationIgnored private var coordinators:
        [String: MacSwapChainLifecycleCoordinator<MacSwapChainHandle>] = [:]
    @ObservationIgnored private var drainWork: [String: DispatchWorkItem] = [:]

    private func coordinator(
        for windowKey: String)
        -> MacSwapChainLifecycleCoordinator<MacSwapChainHandle> {
        if let existing = coordinators[windowKey] { return existing }
        let created = MacSwapChainLifecycleCoordinator<MacSwapChainHandle>(
            flushAndWait: { [weak self] timeout in
                self?.engine?.flushAndWait(timeoutNanos: timeout) ?? true
            },
            destroySwapChain: { [weak self] handle in
                self?.engine?.destroySwapChain(handle)
            },
            scheduleDeferredDrain: { [weak self] delayMs in
                self?.scheduleDrain(windowKey: windowKey, delayMs: delayMs)
            },
            cancelDeferredDrain: { [weak self] in
                self?.drainWork[windowKey]?.cancel()
                self?.drainWork[windowKey] = nil
            })
        coordinators[windowKey] = created
        return created
    }

    private func scheduleDrain(windowKey: String, delayMs: Int64) {
        drainWork[windowKey]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.coordinators[windowKey]?.drainPending()
            self.refreshCounts()
        }
        drainWork[windowKey] = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + .milliseconds(Int(delayMs)), execute: work)
    }

    private func refreshCounts() {
        // Equality-suppressed (c628): attach/detach/drain
        // retries refresh even when nothing moved; equal
        // assignments would invalidate count readers.
        let pending = coordinators.values
            .reduce(0) { $0 + $1.pendingDestroyCount }
        if pendingDestroyCount != pending {
            pendingDestroyCount = pending
        }
        let attached = coordinators.values
            .filter { $0.windowSwapChain != nil }.count
        if attachedWindowCount != attached {
            attachedWindowCount = attached
        }
    }

    func windowSurfaceAttached(windowKey: String) {
        guard let engine else { return }
        coordinator(for: windowKey).onWindowSurfaceAttached {
            engine.createWindowSwapChain(windowKey: windowKey)
        }
        refreshCounts()
    }

    func windowSurfaceDetached(windowKey: String) {
        coordinators[windowKey]?.onWindowSurfaceDetached()
        refreshCounts()
    }

    func windowOcclusionChanged(windowKey: String, occluded: Bool) {
        coordinators[windowKey]?.onWindowOcclusionChanged(occluded: occluded)
    }

    func windowMiniaturized(windowKey: String, miniaturized: Bool) {
        coordinators[windowKey]?.onWindowMiniaturized(miniaturized)
    }

    func windowResized(windowKey: String, width: Int, height: Int) {
        coordinators[windowKey]?.onWindowResized(width: width, height: height)
    }

    /// App termination: destroy every chain synchronously.
    func handleAppTermination() {
        for work in drainWork.values { work.cancel() }
        drainWork.removeAll()
        for coordinator in coordinators.values { coordinator.destroyAll() }
        coordinators.removeAll()
        refreshCounts()
    }
}


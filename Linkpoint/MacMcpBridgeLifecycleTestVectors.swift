import Foundation

// Mirror cycle 436 pinned vectors: the macOS analogue of
// Android's McpBridgeServiceTimeoutAndLifecycleTest (PR80).
// Each check mirrors one Android test's assertions against the
// lifecycle controller with a fake transport and a fake clock.
// No socket is opened. Run from a debug harness / first Xcode
// test target; on this VM they are verified by the python mirror
// in the cycle record (no Xcode — Apple proof pending).

@MainActor
enum MacMcpBridgeLifecycleTestVectors {
    private final class FakeTransport: MacMcpBridgeTransport {
        var lastActivityAtMs: Int64
        var closed = false
        var startError: Error?
        init(nowMs: Int64) { lastActivityAtMs = nowMs }
        func start() throws {
            if let startError { throw startError }
        }
        func touchActivity(nowMs: Int64) { lastActivityAtMs = nowMs }
        func close() { closed = true }
    }

    private struct Boom: LocalizedError {
        var errorDescription: String? { "boom" }
    }

    static func pinnedVectors436() -> [String: Bool] {
        var out: [String: Bool] = [:]
        var clock: Int64 = 10_000
        var pref: Bool?

        func makeController() -> MacMcpBridgeLifecycleController {
            pref = nil
            return MacMcpBridgeLifecycleController(
                setEnabledPref: { pref = $0 },
                nowMs: { clock })
        }
        func request(_ fake: FakeTransport, enabled: Bool = true,
                     ready: Bool = true) -> MacMcpBridgeStartRequest {
            MacMcpBridgeStartRequest(
                enabled: enabled, hasPolicyAndBridge: ready,
                endpointLabel: "Loopback",
                makeTransport: { fake })
        }

        // System timeout: transport closed+cleared, Stopped,
        // pref cleared (Android onTimeout fgsType + fallback).
        clock = 10_000
        var c = makeController()
        var fake = FakeTransport(nowMs: clock)
        _ = c.start(request: request(fake))
        c.handleSystemTimeout()
        out["timeout"] = fake.closed && c.transport == nil
            && c.status == .stopped && pref == false

        // App termination (onTaskRemoved analogue).
        c = makeController(); fake = FakeTransport(nowMs: clock)
        _ = c.start(request: request(fake))
        c.handleAppTermination()
        out["termination"] = fake.closed && c.transport == nil
            && c.status == .stopped && pref == false

        // Nil request never resurrects; pref untouched.
        c = makeController()
        let started = c.start(request: nil)
        out["nullRestart"] = !started && c.transport == nil
            && c.status == .stopped && pref == nil

        // Disabled start clears pref, stays stopped.
        c = makeController(); fake = FakeTransport(nowMs: clock)
        out["disabled"] = !c.start(request: request(fake, enabled: false))
            && c.status == .stopped && pref == false

        // Missing policy/bridge: Failed, nothing started.
        c = makeController(); fake = FakeTransport(nowMs: clock)
        out["notReady"] = !c.start(request: request(fake, ready: false))
            && c.transport == nil
            && c.status == .failed("Viewer session is not initialized yet.")

        // Start failure: pref cleared, Failed status preserved.
        c = makeController(); fake = FakeTransport(nowMs: clock)
        fake.startError = Boom()
        out["startFailure"] = !c.start(request: request(fake))
            && c.status == .failed("boom") && pref == false
            && c.transport == nil

        // Idempotent restart closes the previous transport.
        c = makeController()
        let first = FakeTransport(nowMs: clock)
        let second = FakeTransport(nowMs: clock)
        _ = c.start(request: request(first))
        _ = c.start(request: request(second))
        out["restart"] = first.closed && !second.closed && c.isRunning

        // Idle watchdog, disconnected: 10 min ok, activity
        // resets, 15 min since last request stops.
        clock = 10_000
        c = makeController(); fake = FakeTransport(nowMs: clock)
        c.sessionConnected = false
        _ = c.start(request: request(fake))
        clock += 10 * 60 * 1_000
        var ok = !c.evaluateIdleWatchdog() && c.transport != nil
        c.noteRequestActivity()
        clock += 10 * 60 * 1_000
        ok = ok && !c.evaluateIdleWatchdog() && c.transport != nil
        clock += 5 * 60 * 1_000
        ok = ok && c.evaluateIdleWatchdog() && c.transport == nil
            && c.status == .stopped && pref == false
        out["idleDisconnected"] = ok

        // Idle watchdog, connected: 30 min ok, 60 min stops.
        clock = 10_000
        c = makeController(); fake = FakeTransport(nowMs: clock)
        c.sessionConnected = true
        _ = c.start(request: request(fake))
        clock += 30 * 60 * 1_000
        ok = !c.evaluateIdleWatchdog() && c.transport != nil
        clock += 30 * 60 * 1_000
        ok = ok && c.evaluateIdleWatchdog() && c.transport == nil
            && c.status == .stopped && pref == false
        out["idleConnected"] = ok

        // Kill switch: callback fires, bridge stays running,
        // notice set (notification-text analogue).
        c = makeController(); fake = FakeTransport(nowMs: clock)
        var killed = false
        c.onKillSwitch = { killed = true }
        _ = c.start(request: request(fake))
        c.triggerKillSwitch()
        out["killSwitch"] = killed && c.isRunning
            && c.notice == "Kill Switch engaged — agent actions halted"

        // Threshold constants are the exact PR80 values.
        out["constants"] =
            MacMcpBridgeLifecycleController.idleDisconnectedTimeoutMs == 900_000
            && MacMcpBridgeLifecycleController.idleConnectedTimeoutMs == 3_600_000
            && MacMcpBridgeLifecycleController.idleWatchdogCheckIntervalSeconds == 60

        return out
    }
}

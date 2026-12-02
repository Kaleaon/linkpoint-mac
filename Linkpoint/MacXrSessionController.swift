// Linkpoint for macOS — the XR session state machine (Phase 6 spike step 1, mirror cycle 71).
//
// The pure-Swift mirror of the Android trunk's XR seam (`core/.../xr/`,
// design §9, session 274, Dec 2, 2026) — written from the design §9
// semantics directly, in macOS parameters. The trunk seam code is still
// in flight/uncommitted at this leg's start; cycle 72 re-verifies this
// file against the landed trunk and closes any drift.
//
// States: IDLE → PROBING → READY → SESSION_RUNNING → SESSION_STOPPED →
// IDLE, with NO_RUNTIME as the probe-failure terminal from PROBING
// (reset returns to IDLE) and ERROR reachable from any state on a
// failed transition. Only the legal edges exist; anything else throws
// `MacXrSessionError.illegalTransition`.
//
// The controller owns no native handle — the native session (bridge
// step 2) attaches behind it on a device. No session, swapchain,
// controller profile or in-headset UI is built in this step
// (device-gated). No XR runtime is decided for macOS.

/// The XR session states (design §9).
public enum MacXrSessionState: String, Equatable {
    case idle = "IDLE"
    case probing = "PROBING"
    case ready = "READY"
    case sessionRunning = "SESSION_RUNNING"
    case sessionStopped = "SESSION_STOPPED"
    case noRuntime = "NO_RUNTIME"
    case error = "ERROR"
}

/// Errors thrown by `MacXrSessionController` on an illegal transition.
public enum MacXrSessionError: Error, Equatable {
    /// The requested edge does not exist in the design §9 state machine.
    case illegalTransition(from: MacXrSessionState, to: MacXrSessionState)
    /// A transition was attempted with no runtime name available.
    case missingRuntimeName
}

/// The XR session state machine (design §9). Owns no native handle:
/// the native session attaches behind it on a device (bridge step 2).
public final class MacXrSessionController {

    /// Current state. Starts at IDLE.
    public private(set) var state: MacXrSessionState = .idle

    /// The runtime name reported by the probe, once PROBING succeeds.
    /// Cleared on reset.
    public private(set) var runtimeName: String?

    public init() {}

    /// IDLE → PROBING. Starts a runtime probe.
    public func beginProbe() throws {
        try requireEdge(from: .idle, to: .probing)
        state = .probing
    }

    /// PROBING → READY. The probe found a runtime.
    public func probeSucceeded(runtimeName: String) throws {
        try requireEdge(from: .probing, to: .ready)
        guard !runtimeName.isEmpty else { throw MacXrSessionError.missingRuntimeName }
        self.runtimeName = runtimeName
        state = .ready
    }

    /// PROBING → NO_RUNTIME. The probe found no runtime (the honest
    /// degrade — never a crash). `runtimeName` stays nil.
    public func probeFailed() throws {
        try requireEdge(from: .probing, to: .noRuntime)
        state = .noRuntime
    }

    /// READY → SESSION_RUNNING. A session starts against the probed runtime.
    public func beginSession() throws {
        try requireEdge(from: .ready, to: .sessionRunning)
        state = .sessionRunning
    }

    /// SESSION_RUNNING → SESSION_STOPPED. The session ends.
    public func endSession() throws {
        try requireEdge(from: .sessionRunning, to: .sessionStopped)
        state = .sessionStopped
    }

    /// SESSION_STOPPED → IDLE, NO_RUNTIME → IDLE, ERROR → IDLE.
    /// Clears the probed runtime name. There is no reset edge out of
    /// READY or SESSION_RUNNING: a ready controller starts a session
    /// (or fails), a running controller ends its session first.
    public func reset() throws {
        switch state {
        case .sessionStopped, .noRuntime, .error:
            runtimeName = nil
            state = .idle
        default:
            throw MacXrSessionError.illegalTransition(from: state, to: .idle)
        }
    }

    /// Any state → ERROR. A failed transition lands here; `reset()`
    /// returns the controller to IDLE.
    public func fail() {
        state = .error
    }

    /// True while a session is live.
    public var isSessionRunning: Bool { state == .sessionRunning }

    private func requireEdge(from expected: MacXrSessionState, to next: MacXrSessionState) throws {
        guard state == expected else {
            throw MacXrSessionError.illegalTransition(from: state, to: next)
        }
    }
}

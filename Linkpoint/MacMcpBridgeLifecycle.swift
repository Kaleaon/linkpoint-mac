import Foundation
import Observation

// MARK: - macOS MCP bridge lifecycle (mirror cycle 436)
//
// Android PR80 (ea44e024) tightened McpBridgeService against the
// Android 15+ dataSync foreground-service timeout: never resurrect
// on a null-intent OS restart, START_NOT_STICKY everywhere, stop
// with the task, onTimeout (API 34 + 35 forms) tears down
// immediately, an idle watchdog (60 s check; 15 min disconnected /
// 60 min connected, activity = McpLocalServer.lastActivityAtMs
// stamped on start and on every processJsonRpc) stops the service
// proactively, start failures clear the enabled pref while keeping
// the Failed status, and ViewerHost wires isSessionConnected +
// guards the foreground-service start.
//
// macOS translation — NOT a copy. macOS has no foreground service,
// no dataSync quota, no onTimeout, no task stack, and no sticky
// restart. The same bounded-lifecycle contract expressed in macOS
// parameters:
//   * One app-level controller (multi-window app: one bridge for
//     the whole app, not one per window), owned by LinkpointApp
//     as @State; the menu bar is the persistent surface
//     (status line + Kill Switch / Stop), replacing Android's
//     persistent notification.
//   * "Null-intent restart" maps to a start request with no
//     explicit user intent (nil request): never silently
//     resurrect the bridge; shut down, keep the enabled pref
//     untouched, report Stopped.
//   * "stopWithTask / onTaskRemoved" maps to app termination
//     (NSApplication.willTerminateNotification, wired in
//     LinkpointApp): clean teardown, enabled pref cleared.
//   * "onTimeout" maps to handleSystemTimeout(): any future
//     system-imposed stop (sandbox/network revocation, base
//     server quota) funnels through the same immediate teardown.
//   * Idle watchdog keeps the exact Android thresholds
//     (15 / 60 min, 60 s check) so behaviour matches across
//     platforms even though macOS imposes no quota — an idle
//     listening socket in a sandboxed desktop app should not
//     linger indefinitely. Incoming connections are already
//     covered by com.apple.security.network.server in
//     Linkpoint.entitlements; no new entitlement, no file access.
//   * The transport seam is where the base McpLocalServer delta
//     lands (lastActivityAtMs on start + per request). Base is
//     untouched this cycle (U-67); no MCP server exists in the
//     mac shell yet, so nothing auto-starts — the controller is
//     live-wired (menu, termination, session-connected feed) and
//     honestly Stopped until the base server + Settings surface
//     land. Never faked parity.

enum MacMcpBridgeStatus: Equatable {
    case stopped
    case starting
    case running(endpointLabel: String)
    case failed(String)
}

/// The base-server seam. `lastActivityAtMs` is the PR80 core
/// delta: stamped when the server starts and on every processed
/// JSON-RPC request (`touchActivity`).
@MainActor
protocol MacMcpBridgeTransport: AnyObject {
    var lastActivityAtMs: Int64 { get }
    func start() throws
    func touchActivity(nowMs: Int64)
    func close()
}

/// One explicit start request. A nil request is the macOS
/// analogue of Android's null-intent OS restart.
struct MacMcpBridgeStartRequest {
    var enabled: Bool
    /// Access scope (mirror cycle 445, Android 5959400e A).
    var accessScope: MacMcpAccessScope = .loopback
    /// Public / relay URLs (mirror cycle 446, sub-chunk B:
    /// Android mcp_public_url / mcp_relay_url extras).
    var publicEndpointUrl: String? = nil
    var relayUrl: String? = nil
    var endpointUrl: String = ""
    var port: Int = MacMcpServerPolicy445.defaultPort
    /// Policy controller + session bridge both present
    /// (Android: McpRuntime.policyController / sessionBridge).
    var hasPolicyAndBridge: Bool
    var endpointLabel: String
    var makeTransport: @MainActor () throws -> MacMcpBridgeTransport
}

@MainActor
@Observable
final class MacMcpBridgeLifecycleController { // c628 batch 11
    // Exact PR80 thresholds.
    static let idleDisconnectedTimeoutMs: Int64 = 15 * 60 * 1_000
    static let idleConnectedTimeoutMs: Int64 = 60 * 60 * 1_000
    static let idleWatchdogCheckIntervalSeconds: TimeInterval = 60

    private(set) var status: MacMcpBridgeStatus = .stopped
    /// Menu-bar notice line (Android's notification text analogue).
    private(set) var notice: String?
    /// Live access scope of the running bridge (cycle 445).
    private(set) var accessScope: MacMcpAccessScope = .loopback
    /// Live relay connection state (cycle 446): the menu-bar
    /// analogue of Android's McpRuntime.relayState flow.
    private(set) var relayState = MacMcpRelayConnectionState()
    /// Running endpoint record (cycle 446), nil when stopped.
    private(set) var runningInfo: MacMcpRunningInfo?
    /// Control-center stored URLs (cycle 447): the menu-bar
    /// analogue of Android's mcpPublicEndpointUrl/mcpRelayUrl
    /// flows, persisted under the cycle-446 pref keys.
    private(set) var storedPublicEndpointUrl: String
    private(set) var storedRelayUrl: String
    /// Fed from LinkpointApp's login onChange — the analogue of
    /// ViewerHost wiring McpRuntime.isSessionConnected.
    @ObservationIgnored var sessionConnected = false
    @ObservationIgnored var onKillSwitch: (() -> Void)?
    /// Relay teardown hook (Android stopServerAndRelay also
    /// closes the WSS relay and marks relay state inactive).
    @ObservationIgnored var relayCloser: (() -> Void)?

    @ObservationIgnored private(set) var transport: MacMcpBridgeTransport?
    @ObservationIgnored private var watchdog: DispatchSourceTimer?
    @ObservationIgnored private let setEnabledPref: (Bool) -> Void
    @ObservationIgnored private let nowMs: () -> Int64

    init(setEnabledPref: @escaping (Bool) -> Void = { enabled in
             UserDefaults.standard.set(enabled, forKey: "mcpEnabled")
         },
         nowMs: @escaping () -> Int64 = {
             Int64(Date().timeIntervalSince1970 * 1_000)
         }) {
        self.setEnabledPref = setEnabledPref
        self.nowMs = nowMs
        // Cycle 447: restore control-center scope/URLs.
        let defaults = UserDefaults.standard
        self.accessScope = MacMcpPrefs446.resolveScope(
            savedRaw: defaults.string(forKey: MacMcpPrefs446.accessScopeKey),
            legacyLanEnabled: defaults.bool(forKey: MacMcpPrefs446.legacyLanKey))
        self.storedPublicEndpointUrl = MacMcpPrefs446.sanitizedUrl(
            defaults.string(forKey: MacMcpPrefs446.publicEndpointUrlKey) ?? "")
        self.storedRelayUrl = MacMcpPrefs446.sanitizedUrl(
            defaults.string(forKey: MacMcpPrefs446.relayUrlKey) ?? "")
    }

    /// Control-center status (cycle 447 status summary input).
    var status447: MacMcpRuntimeStatus447 {
        switch status {
        case .stopped: return .stopped
        case .starting: return .starting
        case .running: return .running(scope: runningInfo?.scope ?? accessScope)
        case .failed(let message): return .failed(message: message)
        }
    }

    var statusSummary447: String {
        MacMcpControlCenter447.statusSummary(
            status: status447, relayStatusText: relayState.statusText)
    }

    /// Per-scope display URL for the menu (cycle 447).
    var primaryDisplayUrl447: String {
        MacMcpControlCenter447.primaryDisplayUrl(
            scope: accessScope, running: runningInfo,
            storedPublicUrl: storedPublicEndpointUrl,
            storedRelayUrl: storedRelayUrl,
            port: runningInfo?.port ?? MacMcpServerPolicy445.defaultPort)
    }

    /// Scope picker selection: persists scope + legacy LAN
    /// flag exactly as Android Prefs does. Does not start or
    /// restart anything — transport is dormant (U-67).
    func selectAccessScope447(_ scope: MacMcpAccessScope) {
        if accessScope != scope { accessScope = scope }
        let defaults = UserDefaults.standard
        defaults.set(scope.rawValue, forKey: MacMcpPrefs446.accessScopeKey)
        defaults.set(MacMcpPrefs446.legacyLanEnabled(for: scope),
                     forKey: MacMcpPrefs446.legacyLanKey)
    }

    /// Apply Public URL: valid-only, stored sanitized.
    @discardableResult
    func applyPublicEndpointUrl447(_ raw: String) -> Bool {
        guard MacMcpControlCenter447.publicFieldState(
            input: raw, port: MacMcpServerPolicy445.defaultPort).applyEnabled
        else { return false }
        let sanitizedPublic = MacMcpPrefs446.sanitizedUrl(raw)
        if storedPublicEndpointUrl != sanitizedPublic {
            storedPublicEndpointUrl = sanitizedPublic
        }
        UserDefaults.standard.set(storedPublicEndpointUrl,
                                  forKey: MacMcpPrefs446.publicEndpointUrlKey)
        if notice != MacMcpControlCenter447.publicAppliedNotice {
            notice = MacMcpControlCenter447.publicAppliedNotice
        }
        return true
    }

    /// Apply Relay URL: valid-only, stored sanitized.
    @discardableResult
    func applyRelayUrl447(_ raw: String) -> Bool {
        guard MacMcpControlCenter447.relayFieldState(
            input: raw, relayStatusText: relayState.statusText).applyEnabled
        else { return false }
        let sanitizedRelay = MacMcpPrefs446.sanitizedUrl(raw)
        if storedRelayUrl != sanitizedRelay {
            storedRelayUrl = sanitizedRelay
        }
        UserDefaults.standard.set(storedRelayUrl,
                                  forKey: MacMcpPrefs446.relayUrlKey)
        if notice != MacMcpControlCenter447.relayAppliedNotice {
            notice = MacMcpControlCenter447.relayAppliedNotice
        }
        return true
    }

    var statusText: String {
        switch status {
        case .stopped: return "MCP bridge stopped"
        case .starting: return "Starting MCP bridge…"
        case .running(let label): return "MCP bridge running · \(label)"
        case .failed(let message): return "MCP bridge failed: \(message)"
        }
    }

    var isRunning: Bool {
        if case .running = status { return true }
        return false
    }

    /// Bounded, idempotent start. Returns true only when the
    /// bridge is running. Every path is non-sticky: nothing here
    /// ever arranges a silent restart.
    @discardableResult
    func start(request: MacMcpBridgeStartRequest?) -> Bool {
        guard let request else {
            // No explicit intent — never resurrect. Pref kept.
            shutdown(clearEnabledPref: false, updateStatusToStopped: true)
            return false
        }
        guard request.enabled else {
            shutdown(clearEnabledPref: true, updateStatusToStopped: true)
            return false
        }
        guard request.hasPolicyAndBridge else {
            let failed = MacMcpBridgeStatus.failed(
                "Viewer session is not initialized yet.")
            if status != failed { status = failed }
            if notice != nil { notice = nil }
            return false
        }
        // Idempotent restart: cancel watchdog, close the old
        // transport/relay before starting the new one.
        cancelIdleWatchdog()
        stopTransportAndRelay()
        if status != .starting { status = .starting }
        do {
            let next = try request.makeTransport()
            try next.start()
            transport = next
            accessScope = request.accessScope
            // Cycle 446: relay state + running record. The relay
            // socket itself is dormant (base U-67); a relay-scope
            // start publishes Connecting with the trimmed URL
            // until the client callback feeds updateRelayState,
            // other scopes publish Off (<label>) exactly.
            if MacMcpBridgeService446.relayRuns(scope: request.accessScope) {
                relayState = MacMcpRelayClient446.connectingState(
                    validatedUrl: (request.relayUrl ?? "")
                        .trimmingCharacters(in: .whitespaces))
            } else {
                relayState = .off(scope: request.accessScope)
            }
            runningInfo = MacMcpRunningInfo(
                endpointUrl: request.endpointUrl,
                lanEnabled: MacMcpBridgeService446.lanFlag(scope: request.accessScope),
                port: request.port, scope: request.accessScope,
                localLoopbackUrl: MacMcpBridgeService446.localUrl(
                    advertisedHost: MacMcpServerPolicy445.defaultLoopbackHost,
                    port: request.port),
                publicEndpointUrl: request.publicEndpointUrl,
                relayUrl: MacMcpBridgeService446.relayRuns(scope: request.accessScope)
                    ? (request.relayUrl ?? "").trimmingCharacters(in: .whitespaces)
                    : nil)
            setEnabledPref(true)
            status = .running(endpointLabel: request.endpointLabel)
            notice = request.endpointLabel
            startIdleWatchdog()
            return true
        } catch {
            status = .failed(error.localizedDescription)
            // Clear the pref, keep the Failed status visible.
            shutdown(clearEnabledPref: true, updateStatusToStopped: false)
            return false
        }
    }

    /// Kill switch (menu-bar analogue of the notification action):
    /// halt agent actions, keep the bridge itself up, say so.
    func triggerKillSwitch() {
        onKillSwitch?()
        let killNotice = "Kill Switch engaged — agent actions halted"
        if notice != killNotice { notice = killNotice }
    }

    /// System-imposed stop (Android onTimeout, both API forms).
    func handleSystemTimeout() {
        shutdown(clearEnabledPref: true, updateStatusToStopped: true)
    }

    /// App termination (Android stopWithTask / onTaskRemoved).
    func handleAppTermination() {
        shutdown(clearEnabledPref: true, updateStatusToStopped: true)
    }

    /// User stop from the menu bar.
    func stop() {
        shutdown(clearEnabledPref: true, updateStatusToStopped: true)
    }

    /// Relay client state feed (cycle 446): Android's
    /// onStateChanged -> McpRuntime.updateRelayState.
    func updateRelayState(_ next: MacMcpRelayConnectionState) {
        if relayState != next { relayState = next }
    }

    /// Per-request activity stamp (core processJsonRpc delta).
    func noteRequestActivity() {
        transport?.touchActivity(nowMs: nowMs())
    }

    /// One watchdog evaluation; true when it stopped the bridge.
    @discardableResult
    func evaluateIdleWatchdog() -> Bool {
        guard let active = transport else { return false }
        let idleMs = max(0, nowMs() - active.lastActivityAtMs)
        let threshold = sessionConnected
            ? Self.idleConnectedTimeoutMs
            : Self.idleDisconnectedTimeoutMs
        guard idleMs >= threshold else { return false }
        shutdown(clearEnabledPref: true, updateStatusToStopped: true)
        return true
    }

    func shutdown(clearEnabledPref: Bool, updateStatusToStopped: Bool) {
        cancelIdleWatchdog()
        stopTransportAndRelay()
        // Cycle 446 stopServerAndRelay: relay state resets to
        // the default Off and the running record clears.
        let offRelay = MacMcpRelayConnectionState()
        if relayState != offRelay { relayState = offRelay }
        if runningInfo != nil { runningInfo = nil }
        if clearEnabledPref { setEnabledPref(false) }
        if updateStatusToStopped, status != .stopped {
            status = .stopped
        }
        if notice != nil { notice = nil }
    }

    private func stopTransportAndRelay() {
        relayCloser?()
        relayCloser = nil
        transport?.close()
        transport = nil
    }

    private func startIdleWatchdog() {
        cancelIdleWatchdog()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + Self.idleWatchdogCheckIntervalSeconds,
                       repeating: Self.idleWatchdogCheckIntervalSeconds)
        timer.setEventHandler { [weak self] in
            Task { @MainActor in self?.evaluateIdleWatchdog() }
        }
        watchdog = timer
        timer.resume()
    }

    private func cancelIdleWatchdog() {
        watchdog?.cancel()
        watchdog = nil
    }
}


import Foundation

// MARK: - macOS MCP app-shell policy (mirror cycle 446, sub-chunk B)
//
// Android 5959400e sub-chunk B ONLY (app shell, zero core/base):
// McpOkHttpRelayClient +194 new, McpAppTestRunner +308 new,
// McpSessionBridgeImpl +801/-4, McpBridgeService +119/-20
// (PR80 lifecycle, cycle 436, credited — not re-mirrored) and
// ViewerHost +193/-6. Sub-chunk A (cycle 445,
// MacMcpCorePolicy) is credited, not repeated. Prefs scope/URL
// storage (+46) is included only where ViewerHost/BridgeService
// read it; teleport-history persistence and the local-grid
// service are noted as contract, their UI/service halves are
// sub-chunks C/D.
//
// macOS translation — NOT a copy. There is no foreground
// service, no OkHttp and no Android intent on macOS: the relay
// client becomes a URLSessionWebSocketTask-shaped contract
// (outbound wss under the network.client entitlement, frames
// dispatched off the socket callback onto a bounded 4-wide
// worker pool so approval waits never stall keepalive pings),
// intent extras become start-request fields on the one
// app-level lifecycle controller (cycle 436), the persistent
// notification becomes the menu bar, and ViewerHost's
// StateFlows become published state on that controller. No MCP
// server, relay socket or session-bridge host exists in the
// mac shell yet (base untouched, U-67), so the transport and
// tool execution are honestly dormant; the state machines,
// validation gates, backoff, navigation telemetry and pure
// argument parsers below are exact and live where a surface
// exists (lifecycle controller + MCP menu). Never faked parity.

// MARK: - Relay connection state + client (McpOkHttpRelayClient)

struct MacMcpRelayConnectionState: Equatable {
    var active: Bool = false
    var connected: Bool = false
    var relayUrl: String = ""
    var statusText: String = "Off"

    /// BridgeService non-relay start: Off (<scope label>).
    static func off(scope: MacMcpAccessScope) -> MacMcpRelayConnectionState {
        MacMcpRelayConnectionState(statusText: "Off (\(scope.label))")
    }
}

enum MacMcpRelayClient446 {
    static let protocolVersion = "2025-03-26" // McpCatalog.PROTOCOL_VERSION
    static let workerPoolSize = 4
    static let workerThreadName = "linkpoint-mcp-relay-worker"
    static let retryThreadName = "linkpoint-mcp-relay-retry"
    static let connectTimeoutSeconds = 15
    static let readTimeoutMs = 0 // no read timeout: long-lived socket
    static let pingIntervalSeconds = 25
    static let retryOnConnectionFailure = true
    static let defaultClientName = "Internet WSS Relay"
    static let allowUnenvelopedOnAuthenticatedSocket = true
    static let normalCloseCode = 1000
    static let closedOnOpenReason = "Service stopped"
    static let closeReason = "Stopped"
    static let maxReconnectAttempt = 5

    /// Handshake headers. The bearer token is never logged.
    static func handshakeHeaders(bearerToken: String) -> [String: String] {
        [
            "Authorization": "Bearer \(bearerToken)",
            "X-Linkpoint-Mcp-Protocol": protocolVersion,
        ]
    }

    /// Hello frame sent on open, without credentials (auth was
    /// verified at upgrade / per envelope).
    static var helloFrame: String {
        "{\"type\":\"linkpoint_ready\",\"protocolVersion\":\"\(protocolVersion)\"}"
    }

    /// start() validate gate: invalid publishes the reason with
    /// the RAW url and throws; valid dials the normalized url.
    static func startGate(rawRelayUrl: String)
        -> (state: MacMcpRelayConnectionState, validatedUrl: String?) {
        switch MacMcpRelayProtocol445.validateRelayUrl(rawRelayUrl) {
        case .invalid(let reason):
            return (MacMcpRelayConnectionState(
                active: false, connected: false,
                relayUrl: rawRelayUrl, statusText: reason), nil)
        case .valid(let normalizedUrl, _, _, _):
            return (connectingState(validatedUrl: normalizedUrl), normalizedUrl)
        }
    }

    static func connectingState(validatedUrl: String) -> MacMcpRelayConnectionState {
        MacMcpRelayConnectionState(
            active: true, connected: false, relayUrl: validatedUrl,
            statusText: "Connecting to internet relay…")
    }

    /// onOpen (not closed): attempt counter resets to 0.
    static func connectedState(validatedUrl: String) -> MacMcpRelayConnectionState {
        MacMcpRelayConnectionState(
            active: true, connected: true, relayUrl: validatedUrl,
            statusText: "Connected via encrypted WSS relay")
    }

    /// close() is idempotent (compareAndSet); the published
    /// state carries the validated url ("" if never validated).
    static func disconnectedState(validatedUrl: String) -> MacMcpRelayConnectionState {
        MacMcpRelayConnectionState(
            active: false, connected: false, relayUrl: validatedUrl,
            statusText: "Disconnected")
    }

    /// Backoff: attempt = min(attempt + 1, 5);
    /// delaySec = (1 << (attempt - 1)) coerced into 2...30,
    /// i.e. 2, 2, 4, 8, 16, 16, … — never reaches the 30 cap.
    static func reconnectDelaySeconds(attempt: Int) -> Int {
        let capped = min(max(attempt, 1), maxReconnectAttempt)
        return min(max(1 << (capped - 1), 2), 30)
    }

    static func reconnectState(status: String, attempt: Int,
                               validatedUrl: String) -> MacMcpRelayConnectionState {
        MacMcpRelayConnectionState(
            active: true, connected: false, relayUrl: validatedUrl,
            statusText: "\(status) · retry in \(reconnectDelaySeconds(attempt: attempt))s")
    }

    /// onClosing: close(1000, nil), then reconnect unless closed.
    static func closingStatus(code: Int) -> String { "Relay closed (\(code))" }

    /// onFailure label: HTTP code wins, else the exception's
    /// simple name, else "Network error". Token never included.
    static func failureStatus(httpCode: Int?, errorName: String?) -> String {
        let codeMsg = httpCode.map { "HTTP \($0)" } ?? errorName ?? "Network error"
        return "Reconnecting (\(codeMsg))…"
    }
}

// MARK: - Prefs scope / URL storage (read by ViewerHost + service)

enum MacMcpPrefs446 {
    static let legacyLanKey = "mcp_lan_enabled"
    static let accessScopeKey = "mcp_access_scope"
    static let publicEndpointUrlKey = "mcp_public_endpoint_url"
    static let relayUrlKey = "mcp_relay_url"
    static let portKey = "mcp_port"
    static let urlMaxLength = 512

    /// Saved scope wins; unparseable/absent falls back to the
    /// legacy LAN flag (true -> LAN, false -> LOOPBACK).
    static func resolveScope(savedRaw: String?, legacyLanEnabled: Bool) -> MacMcpAccessScope {
        if let savedRaw, let parsed = MacMcpAccessScope(rawValue: savedRaw) {
            return parsed
        }
        return legacyLanEnabled ? .lan : .loopback
    }

    /// Writing the scope also rewrites the legacy flag:
    /// LAN and REMOTE_PUBLIC read as LAN-enabled, others not.
    static func legacyLanEnabled(for scope: MacMcpAccessScope) -> Bool {
        scope == .lan || scope == .remotePublic
    }

    /// URL prefs trim on read and write, cap 512 on write.
    static func sanitizedUrl(_ raw: String) -> String {
        String(raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(urlMaxLength))
    }

    static func clampedPort(_ port: Int) -> Int {
        min(max(port, 1024), 65535)
    }
}

// MARK: - Bridge service residual (McpBridgeService +119/-20)
//
// PR80 lifecycle (watchdog, not-sticky, timeout teardown) is
// cycle 436 and is NOT repeated here; this is only the scope /
// public-URL / relay wiring 5959400e added around it.

struct MacMcpRunningInfo: Equatable {
    var endpointUrl: String
    var lanEnabled: Bool
    var port: Int
    var scope: MacMcpAccessScope
    var localLoopbackUrl: String
    var publicEndpointUrl: String?
    var relayUrl: String?

    /// Running defaults: scope derives from lanEnabled,
    /// localLoopbackUrl defaults to endpointUrl.
    init(endpointUrl: String, lanEnabled: Bool, port: Int,
         scope: MacMcpAccessScope? = nil,
         localLoopbackUrl: String? = nil,
         publicEndpointUrl: String? = nil,
         relayUrl: String? = nil) {
        self.endpointUrl = endpointUrl
        self.lanEnabled = lanEnabled
        self.port = port
        self.scope = scope ?? (lanEnabled ? .lan : .loopback)
        self.localLoopbackUrl = localLoopbackUrl ?? endpointUrl
        self.publicEndpointUrl = publicEndpointUrl
        self.relayUrl = relayUrl
    }
}

enum MacMcpBridgeService446 {
    // Android intent extras; on macOS these are start-request
    // fields, the key strings stay exact for parity records.
    static let extraEnabled = "mcp_enabled"
    static let extraLanEnabled = "mcp_lan_enabled"
    static let extraScope = "mcp_scope"
    static let extraPublicUrl = "mcp_public_url"
    static let extraRelayUrl = "mcp_relay_url"
    static let extraPort = "mcp_port"
    static let notificationChannelName = "MCP Agent Server" // was "Local MCP Agent Server"
    static let noLanAddressMessage =
        "No private Wi-Fi/LAN address found. Connect to Wi-Fi or use Device Only / WSS Relay mode."
    static let startFailureFallback = "Could not start MCP server"

    /// Scope precedence: explicit scope extra (unparseable ->
    /// ignored) > legacy LAN extra when present > stored pref.
    static func resolveScope(explicitRaw: String?, hasLanExtra: Bool,
                             lanExtra: Bool,
                             prefScope: MacMcpAccessScope) -> MacMcpAccessScope {
        if let explicitRaw, let parsed = MacMcpAccessScope(rawValue: explicitRaw) {
            return parsed
        }
        if hasLanExtra { return lanExtra ? .lan : .loopback }
        return prefScope
    }

    /// Public-URL gate: validated ONLY in REMOTE_PUBLIC with a
    /// non-blank URL; invalid throws the validator's reason,
    /// valid yields normalized URL + singleton allowed-host set.
    /// Other scopes pass the raw value through unvalidated.
    static func publicGate(scope: MacMcpAccessScope, rawPublicUrl: String)
        -> (validatedUrl: String?, allowedHosts: Set<String>, error: String?) {
        guard scope == .remotePublic,
              !rawPublicUrl.trimmingCharacters(in: .whitespaces).isEmpty else {
            return (nil, [], nil)
        }
        switch MacMcpRelayProtocol445.validatePublicEndpointUrl(rawPublicUrl) {
        case .invalid(let reason):
            return (nil, [], reason)
        case .valid(let normalizedUrl, let host, _, _):
            return (normalizedUrl, [host], nil)
        }
    }

    /// Advertised host / bind address per scope. LAN requires a
    /// private LAN address (error when absent); REMOTE_PUBLIC
    /// guesses the LAN address and falls back to loopback, both
    /// binding 0.0.0.0; LOOPBACK and INTERNET_RELAY stay on
    /// 127.0.0.1 (the relay dials out, nothing listens wide).
    static func bindPlan(scope: MacMcpAccessScope, lanAddress: String?)
        -> (advertisedHost: String, bindAddress: String, error: String?) {
        let loopback = MacMcpServerPolicy445.defaultLoopbackHost
        switch scope {
        case .loopback, .internetRelay:
            return (loopback, loopback, nil)
        case .lan:
            guard let lanAddress else { return (loopback, loopback, noLanAddressMessage) }
            return (lanAddress, "0.0.0.0", nil)
        case .remotePublic:
            return (lanAddress ?? loopback, "0.0.0.0", nil)
        }
    }

    static func lanFlag(scope: MacMcpAccessScope) -> Bool {
        MacMcpPrefs446.legacyLanEnabled(for: scope)
    }

    static func localUrl(advertisedHost: String, port: Int) -> String {
        "http://\(advertisedHost):\(port)/mcp"
    }

    /// Notification / menu-bar mode label per scope.
    static func modeLabel(scope: MacMcpAccessScope, endpointUrl: String,
                          activeRelayUrl: String?) -> String {
        switch scope {
        case .loopback: return "Device only · \(endpointUrl)"
        case .lan: return "Wi-Fi / LAN · \(endpointUrl)"
        case .remotePublic: return "Internet Tunnel · \(endpointUrl)"
        case .internetRelay: return "Internet WSS Relay · \(activeRelayUrl ?? "Connecting")"
        }
    }

    static func startingLabel(scope: MacMcpAccessScope) -> String {
        "Starting MCP server (\(scope.label))..."
    }

    /// Relay runs only in INTERNET_RELAY; its published
    /// activeRelayUrl is the trimmed raw URL. Every other scope
    /// publishes Off (<label>) instead.
    static func relayRuns(scope: MacMcpAccessScope) -> Bool {
        scope == .internetRelay
    }

    /// stopServerAndRelay order: close relay, reset relay
    /// state to the default Off, then close the server. Used on
    /// disable, restart, start failure and destroy (the PR80
    /// teardown paths, cycle 436).
    static let stopOrder = ["closeRelay", "resetRelayState", "closeServer"]
}

// MARK: - ViewerHost state + navigation telemetry (+193/-6)

/// App-navigation telemetry + pending-request stamps. Android
/// defaults: tab CHAT, moreScreen nil, worldTool NONE, zen
/// false, startupOverlay NONE; every pending request carries
/// the same nanoTime stamp as its siblings in one call.
/// macOS translation: tab/more/tool/overlay names are the
/// shared contract strings; the mac shell expresses them as
/// windows/menu destinations when the bridge host lands.
struct MacMcpNavigationState: Equatable {
    var activeAppTab = "CHAT"
    var pendingTabNavigation: (stamp: Int64, value: String)?
    var activeMoreSubscreen: String?
    var pendingMoreNavigation: (stamp: Int64, value: String?)?
    var activeWorldToolName = "NONE"
    var pendingWorldToolNavigation: (stamp: Int64, value: String)?
    var zenModeActive = false
    var pendingZenModeRequest: (stamp: Int64, value: Bool)?
    var activeStartupOverlay = "NONE"
    var pendingStartupOverlayNavigation: (stamp: Int64, value: String)?

    static func == (lhs: MacMcpNavigationState, rhs: MacMcpNavigationState) -> Bool {
        lhs.activeAppTab == rhs.activeAppTab
            && lhs.activeMoreSubscreen == rhs.activeMoreSubscreen
            && lhs.activeWorldToolName == rhs.activeWorldToolName
            && lhs.zenModeActive == rhs.zenModeActive
            && lhs.activeStartupOverlay == rhs.activeStartupOverlay
    }

    /// requestAppNavigation: blank strings are ignored, values
    /// trim + uppercase, clearMoreScreen beats moreScreen, one
    /// stamp for the whole call.
    mutating func requestNavigation(tab: String? = nil,
                                    moreScreen: String? = nil,
                                    clearMoreScreen: Bool = false,
                                    worldTool: String? = nil,
                                    zenMode: Bool? = nil,
                                    startupOverlay: String? = nil,
                                    stamp: Int64) {
        if let tab, !tab.trimmingCharacters(in: .whitespaces).isEmpty {
            let clean = tab.trimmingCharacters(in: .whitespaces).uppercased()
            activeAppTab = clean
            pendingTabNavigation = (stamp, clean)
        }
        if clearMoreScreen {
            activeMoreSubscreen = nil
            pendingMoreNavigation = (stamp, nil)
        } else if let moreScreen,
                  !moreScreen.trimmingCharacters(in: .whitespaces).isEmpty {
            let clean = moreScreen.trimmingCharacters(in: .whitespaces).uppercased()
            activeMoreSubscreen = clean
            pendingMoreNavigation = (stamp, clean)
        }
        if let worldTool, !worldTool.trimmingCharacters(in: .whitespaces).isEmpty {
            let clean = worldTool.trimmingCharacters(in: .whitespaces).uppercased()
            activeWorldToolName = clean
            pendingWorldToolNavigation = (stamp, clean)
        }
        if let zenMode {
            zenModeActive = zenMode
            pendingZenModeRequest = (stamp, zenMode)
        }
        if let startupOverlay,
           !startupOverlay.trimmingCharacters(in: .whitespaces).isEmpty {
            let clean = startupOverlay.trimmingCharacters(in: .whitespaces).uppercased()
            activeStartupOverlay = clean
            pendingStartupOverlayNavigation = (stamp, clean)
        }
    }

    // report* set the active value verbatim (no normalization);
    // consume* clear the pending request only on stamp match.
    mutating func reportAppTab(_ tabName: String) { activeAppTab = tabName }
    mutating func consumeTabNavigation(requestId: Int64) {
        if pendingTabNavigation?.stamp == requestId { pendingTabNavigation = nil }
    }
    mutating func reportMoreSubscreen(_ screenName: String?) {
        activeMoreSubscreen = screenName
    }
    mutating func consumeMoreNavigation(requestId: Int64) {
        if pendingMoreNavigation?.stamp == requestId { pendingMoreNavigation = nil }
    }
    mutating func reportWorldTool(_ toolName: String) { activeWorldToolName = toolName }
    mutating func consumeWorldToolNavigation(requestId: Int64) {
        if pendingWorldToolNavigation?.stamp == requestId {
            pendingWorldToolNavigation = nil
        }
    }
    mutating func reportZenMode(_ enabled: Bool) { zenModeActive = enabled }
    mutating func consumeZenModeRequest(requestId: Int64) {
        if pendingZenModeRequest?.stamp == requestId { pendingZenModeRequest = nil }
    }
    mutating func reportStartupOverlay(_ overlayName: String) {
        activeStartupOverlay = overlayName
    }
    mutating func consumeStartupOverlayNavigation(requestId: Int64) {
        if pendingStartupOverlayNavigation?.stamp == requestId {
            pendingStartupOverlayNavigation = nil
        }
    }
}

enum MacMcpViewerHost446 {
    /// setMcpServerEnabled extras: scope name, derived LAN
    /// flag, both URLs and the port ride every enable.
    static func enableExtras(scope: MacMcpAccessScope, publicUrl: String,
                             relayUrl: String, port: Int) -> [String: String] {
        [
            MacMcpBridgeService446.extraScope: scope.rawValue,
            MacMcpBridgeService446.extraLanEnabled:
                String(MacMcpPrefs446.legacyLanEnabled(for: scope)),
            MacMcpBridgeService446.extraPublicUrl: publicUrl,
            MacMcpBridgeService446.extraRelayUrl: relayUrl,
            MacMcpBridgeService446.extraPort: String(port),
        ]
    }

    /// Scope change restarts a running bridge; URL edits
    /// restart only a running bridge in the matching scope.
    static func restartOnScopeChange(isRunning: Bool) -> Bool { isRunning }
    static func restartOnPublicUrlChange(isRunning: Bool,
                                         scope: MacMcpAccessScope) -> Bool {
        isRunning && scope == .remotePublic
    }
    static func restartOnRelayUrlChange(isRunning: Bool,
                                        scope: MacMcpAccessScope) -> Bool {
        isRunning && scope == .internetRelay
    }

    /// setMcpLanEnabled is sugar over setMcpAccessScope.
    static func scope(forLanEnabled lan: Bool) -> MacMcpAccessScope {
        lan ? .lan : .loopback
    }
}

// MARK: - In-app test runner (McpAppTestRunner +308)

enum MacMcpTestStatus: String, Equatable {
    case pass = "PASS"
    case fail = "FAIL"
    case skip = "SKIP"
}

struct MacMcpTestCaseResult: Equatable {
    var suite: String
    var name: String
    var status: MacMcpTestStatus
    var durationMs: Int64
    var details: String
}

struct MacMcpTestSuiteReport: Equatable {
    var suite: String
    var passedCount: Int
    var failedCount: Int
    var skippedCount: Int
    var durationMs: Int64
    var results: [MacMcpTestCaseResult]

    var allPassed: Bool { failedCount == 0 }

    /// Report JSON keys, Android order.
    var jsonObject: [String: Any] {
        [
            "suite": suite,
            "allPassed": allPassed,
            "passedCount": passedCount,
            "failedCount": failedCount,
            "skippedCount": skippedCount,
            "durationMs": durationMs,
            "results": results.map { result in
                [
                    "suite": result.suite,
                    "name": result.name,
                    "status": result.status.rawValue,
                    "durationMs": result.durationMs,
                    "details": result.details,
                ] as [String: Any]
            },
        ]
    }

    static func aggregate(suite: String, durationMs: Int64,
                          results: [MacMcpTestCaseResult]) -> MacMcpTestSuiteReport {
        MacMcpTestSuiteReport(
            suite: suite,
            passedCount: results.filter { $0.status == .pass }.count,
            failedCount: results.filter { $0.status == .fail }.count,
            skippedCount: results.filter { $0.status == .skip }.count,
            durationMs: max(durationMs, 0),
            results: results)
    }
}

enum MacMcpTestRunner446 {
    static let defaultSuite = "all"
    static let navigationStepDelayMs: Int64 = 40
    static let connectedTabWalk = ["CHAT", "PEOPLE", "RADAR", "MAP", "MORE", "WORLD"]
    static let disconnectedOverlayWalk =
        ["SETTINGS", "DEVELOPER_SETTINGS", "DIAGNOSTICS", "MCP_AGENT"]
    static let minBearerTokenLength = 22
    static let slurlProbe = "secondlife://Ahern/128/64/32"

    /// Suite key: trim, lowercase, empty -> "all". Unknown
    /// suites run zero cases and still report allPassed.
    static func normalizeSuite(_ suite: String) -> String {
        let key = suite.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return key.isEmpty ? defaultSuite : key
    }

    /// Case plan in Android order. "shaders" aliases the
    /// renderer suite; the grid probe runs only when
    /// includeNetworkProbe is set (and networking is selected).
    static func casePlan(suite: String,
                         includeNetworkProbe: Bool = false) -> [(suite: String, name: String)] {
        let key = normalizeSuite(suite)
        let runAll = key == "all"
        var plan: [(String, String)] = []
        if runAll || key == "security" {
            plan += [("security", "bearer_token_entropy"),
                     ("security", "world_build_confirmation_floor"),
                     ("security", "internet_url_ssrf_and_tls_guards")]
        }
        if runAll || key == "storage" {
            plan += [("storage", "cache_manager_and_disk_quotas"),
                     ("storage", "graphics_preset_and_slurl_codecs")]
        }
        if runAll || key == "teleport_history" {
            plan += [("teleport_history", "history_merge_filter_and_codec")]
        }
        if runAll || key == "renderer" || key == "shaders" {
            plan += [("renderer", "render_backend_preflight"),
                     ("renderer", "mobile_filamat_shader_compilation"),
                     ("renderer", "live_world_render_stats")]
        }
        if runAll || key == "navigation" {
            plan += [("navigation", "ui_route_walkthrough")]
        }
        if runAll || key == "session" {
            plan += [("session", "live_session_and_mesh_scan")]
        }
        if runAll || key == "networking" {
            plan += [("networking", "connectivity_recovery_and_mcp_transport")]
            if includeNetworkProbe {
                plan += [("networking", "grid_info_live_probe")]
            }
        }
        return plan
    }

    /// A throwing case is FAIL "<SimpleName>: <message>", with
    /// "unexpected failure" when the message is absent.
    static func failureDetails(errorName: String, message: String?) -> String {
        "\(errorName): \(message ?? "unexpected failure")"
    }

    static func bearerTokenPasses(length: Int) -> Bool {
        length >= minBearerTokenLength
    }

    /// internet_url_ssrf_and_tls_guards, over the cycle-445
    /// validators: cleartext ws and metadata https rejected,
    /// wss accepted, https public normalized to /mcp.
    static func urlGuardsPass() -> Bool {
        func invalid(_ validation: MacMcpUrlValidation) -> Bool {
            if case .invalid = validation { return true }
            return false
        }
        let cleartext = MacMcpRelayProtocol445.validateRelayUrl("ws://relay.example.com/mcp")
        let metadata = MacMcpRelayProtocol445.validatePublicEndpointUrl("https://169.254.169.254/latest")
        let validWss = MacMcpRelayProtocol445.validateRelayUrl("wss://relay.example.com/ws")
        let validHttps = MacMcpRelayProtocol445.validatePublicEndpointUrl("https://mcp.example.com")
        guard invalid(cleartext), invalid(metadata), !invalid(validWss),
              case .valid(let normalized, _, _, _) = validHttps else { return false }
        return normalized.hasSuffix("/mcp")
    }

    /// cache_manager_and_disk_quotas: quota MB -> bytes, used >= 0.
    static func cacheQuotaPasses(limitMb: Int, totalBytesUsed: Int64) -> Bool {
        Int64(limitMb) * 1024 * 1024 > 0 && totalBytesUsed >= 0
    }

    /// live_world_render_stats (connected): drawn <= region
    /// objects, or an empty region. Disconnected is SKIP.
    static func drawnPasses(drawn: Int, objectsInRegion: Int) -> Bool {
        drawn <= objectsInRegion || objectsInRegion == 0
    }

    /// live_session_and_mesh_scan (connected): finite avatar
    /// position inside the 256 m region square. Else SKIP/FAIL.
    static func positionPasses(x: Double, y: Double) -> Bool {
        x.isFinite && y.isFinite && (0...256).contains(x) && (0...256).contains(y)
    }
}

// MARK: - Session bridge tool surface (McpSessionBridgeImpl +801/-4)
//
// Dispatch + argument contracts for the 13 tools / 3 resources
// cycle 445 catalogued. Execution needs the base session
// bridge host (U-67) and is dormant; validation, clamps,
// action vocabularies, error strings and JSON key sets are
// exact. Passwords pass through arguments only — never stored
// or echoed here (audit redaction is cycle 445).

enum MacMcpSessionBridge446 {
    static let dispatchedTools = [
        "get_app_state", "get_app_diagnostics", "list_saved_accounts",
        "navigate_app", "manage_session", "configure_viewer_settings",
        "capture_viewport_and_scene", "run_app_test_suite",
        "assert_app_state", "control_movement", "teleport_history_action",
        "send_social_message", "wear_or_detach_inventory",
    ]
    static let dispatchedResources = [
        "linkpoint://app/state", "linkpoint://app/diagnostics",
        "linkpoint://app/render-stats",
    ]

    // Argument defaults.
    static let diagnosticsIncludeBreadcrumbsDefault = true
    static let diagnosticsIncludeMeshScanDefault = false
    static let testSuiteIncludeNetworkProbeDefault = false
    static let testSuiteRestoreOriginalRouteDefault = true
    static let captureIncludeSceneDefault = true
    static let captureIncludeSnapshotDefault = true
    static let captureResolveMissingNamesDefault = false
    static let sceneMarkdownMaxLength = 16_000
    static let socialMessageMaxLength = 1024
    static let notConnectedError = "Not connected to a region."

    // navigate_app
    static let validTabs = ["CHAT", "PEOPLE", "RADAR", "MAP", "WORLD", "MORE"]
    static let validOverlays =
        ["NONE", "SETTINGS", "CONTROLS", "DEVELOPER_SETTINGS", "DIAGNOSTICS", "MCP_AGENT"]

    struct NavigatePlan: Equatable {
        var tab: String?
        var moreScreen: String?
        var clearMoreScreen: Bool
        var worldTool: String?
        var zenMode: Bool?
        var startupOverlay: String?
        var error: String?
    }

    /// Tab/overlay validated (trim + uppercase first); a
    /// moreScreen without a tab implies MORE; moreScreen NONE
    /// clears. worldTool is passed through unvalidated.
    static func navigatePlan(tab: String?, moreScreen: String?,
                             worldTool: String?, zenMode: Bool?,
                             startupOverlay: String?) -> NavigatePlan {
        func clean(_ raw: String?) -> String? {
            raw?.trimmingCharacters(in: .whitespaces).uppercased()
        }
        let rawTab = clean(tab)
        let rawMore = clean(moreScreen)
        let rawOverlay = clean(startupOverlay)
        if let rawTab, !validTabs.contains(rawTab) {
            return NavigatePlan(tab: nil, moreScreen: nil, clearMoreScreen: false,
                                worldTool: nil, zenMode: nil, startupOverlay: nil,
                                error: "Unknown tab '\(rawTab)'. Use one of: \(validTabs.joined(separator: ", "))")
        }
        if let rawOverlay, !validOverlays.contains(rawOverlay) {
            return NavigatePlan(tab: nil, moreScreen: nil, clearMoreScreen: false,
                                worldTool: nil, zenMode: nil, startupOverlay: nil,
                                error: "Unknown startupOverlay '\(rawOverlay)'. Use one of: \(validOverlays.joined(separator: ", "))")
        }
        let clearMore = rawMore == "NONE"
        let effectiveTab = (rawMore?.isEmpty == false && rawTab == nil) ? "MORE" : rawTab
        return NavigatePlan(tab: effectiveTab,
                            moreScreen: clearMore ? nil : rawMore,
                            clearMoreScreen: clearMore,
                            worldTool: clean(worldTool), zenMode: zenMode,
                            startupOverlay: rawOverlay, error: nil)
    }

    static let navigateResultKeys = [
        "navigated", "connectionState", "activeTab", "activeMoreScreen",
        "activeWorldTool", "zenMode", "startupOverlay",
    ]

    // manage_session
    static let manageSessionActions = [
        "login_saved", "login_credentials", "switch_alt", "logout",
        "start_local_grid", "stop_local_grid",
    ]
    static let localGridPollAttempts = 15
    static let localGridPollDelayMs: Int64 = 100

    static func manageSessionError(action: String) -> String {
        "Unsupported manage_session action '\(action)'. Use login_saved, login_credentials, switch_alt, logout, start_local_grid, or stop_local_grid."
    }

    // configure_viewer_settings, applied in this field order;
    // an all-unrecognized call errors instead of no-oping.
    static let settingsFieldOrder = [
        "renderBackend", "graphicsPreset", "showRenderStats",
        "developerMode", "performanceMonitor", "drawDistanceMeters",
        "palette", "layout", "rlvaEnabled", "miniMapVisible",
        "aoEnabled", "localHoverHeight",
    ]
    static let noSettingsError = "No recognized setting fields were supplied."
    static let drawDistanceRange: ClosedRange<Double> = 32...512

    /// Backend aliases: filament/pbr and gles/opengl_es/
    /// opengles/lumiya (macOS runs Filament-Metal; the GLES arm
    /// is contract only, never a mac renderer). Unknown values
    /// error with the exact Android text.
    static func renderBackendAlias(_ raw: String) -> String? {
        switch raw.trimmingCharacters(in: .whitespaces).lowercased() {
        case "filament", "pbr": return "FILAMENT"
        case "gles", "opengl_es", "opengles", "lumiya": return "OPENGL_ES"
        default: return nil
        }
    }

    static func clampedDrawDistance(_ meters: Double) -> Int {
        Int(min(max(meters, drawDistanceRange.lowerBound),
                drawDistanceRange.upperBound))
    }

    // capture_viewport_and_scene payload keys.
    static let capturePayloadKeys = [
        "sceneObjectCount", "sceneDrawnCount", "hasViewportImage",
        "imageWidthPx", "imageHeightPx", "activeBackend", "sceneMarkdown",
    ]

    // assert_app_state
    static let assertArgumentKeys = [
        "expectedConnectionState", "expectedTab", "expectedMoreScreen",
        "expectedRegionContains", "expectedRenderBackend",
        "requireZeroShaderErrors", "requireNoActiveRecoveryError",
    ]
    static let assertActualKeys = [
        "connectionState", "activeTab", "activeMoreScreen",
        "regionName", "renderBackend",
    ]

    /// Case-insensitive equality for state/tab/more, substring
    /// for region; passed = no failures, isError = !passed.
    static func assertFailures(expectedConnectionState: String?,
                               expectedTab: String?,
                               expectedMoreScreen: String?,
                               expectedRegionContains: String?,
                               actualConnectionState: String,
                               actualTab: String,
                               actualMoreScreen: String,
                               actualRegion: String) -> [String] {
        var failures: [String] = []
        func present(_ raw: String?) -> String? {
            guard let raw,
                  !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return raw.trimmingCharacters(in: .whitespaces)
        }
        if let exp = present(expectedConnectionState),
           actualConnectionState.lowercased() != exp.lowercased() {
            failures.append("Expected connectionState=\(exp) but was \(actualConnectionState)")
        }
        if let exp = present(expectedTab),
           actualTab.lowercased() != exp.lowercased() {
            failures.append("Expected activeTab=\(exp) but was \(actualTab)")
        }
        if let exp = present(expectedMoreScreen),
           actualMoreScreen.lowercased() != exp.lowercased() {
            failures.append("Expected activeMoreScreen=\(exp) but was \(actualMoreScreen)")
        }
        if let exp = present(expectedRegionContains),
           !actualRegion.lowercased().contains(exp.lowercased()) {
            failures.append("Expected regionName containing '\(exp)' but was '\(actualRegion)'")
        }
        return failures
    }

    // control_movement
    struct MovementVector: Equatable {
        var forward = 0
        var strafe = 0
        var up = 0
        var turn = 0
        var fly: Bool
        var isStop = false
        var error: String?
    }

    /// Action vocabulary exact: left strafes +1, right -1,
    /// up/ascend forces fly, stop zeroes with fly off.
    static func movementVector(action rawAction: String,
                               flyRequested: Bool) -> MovementVector {
        let action = rawAction.trimmingCharacters(in: .whitespaces).lowercased()
        var vector = MovementVector(fly: flyRequested)
        switch action {
        case "forward": vector.forward = 1
        case "back", "backward": vector.forward = -1
        case "left", "strafe_left": vector.strafe = 1
        case "right", "strafe_right": vector.strafe = -1
        case "up", "ascend": vector.up = 1; vector.fly = true
        case "down", "descend": vector.up = -1
        case "turn_left": vector.turn = 1
        case "turn_right": vector.turn = -1
        case "fly_on": vector.fly = true
        case "fly_off": vector.fly = false
        case "stop": vector.isStop = true; vector.fly = false
        default:
            vector.error = "Unsupported action '\(action)'. Use forward, back, left, right, up, down, turn_left, turn_right, fly_on, fly_off, or stop."
        }
        return vector
    }

    /// durationMs clamps to 50...3000; after the delay movement
    /// zeroes but the fly state is kept.
    static func clampedDurationMs(_ durationMs: Int64?) -> Int64? {
        durationMs.map { min(max($0, 50), 3000) }
    }

    static let flyRestrictedError = "Flying is restricted by active RLVa @fly lock."
    static let stopMovementText = "Avatar movement and autopilot stopped."

    // teleport_history_action / send_social_message /
    // wear_or_detach_inventory vocabularies + RLVa gates.
    static let teleportHistoryActions =
        ["list", "back", "forward", "home", "teleport_recent"]
    static let socialModes = ["im", "group_chat", "presence"]
    static let presenceValues = ["online", "away", "busy"]
    static let wearActions = ["wear_item", "detach_item", "wear_outfit"]
    static let wearReplaceOutfitDefault = true

    static func teleportHistoryError(action: String) -> String {
        "Unsupported teleport_history_action '\(action)'. Use list, back, forward, home, or teleport_recent."
    }
    static func socialModeError(mode: String) -> String {
        "Unsupported social mode '\(mode)'. Use im, group_chat, or presence."
    }
    static func wearActionError(action: String) -> String {
        "Unsupported action '\(action)'. Use wear_item, detach_item, or wear_outfit."
    }

    /// Social messages trim then cap at 1024 chars; empty
    /// after trim is an error before target resolution.
    static func cappedSocialMessage(_ raw: String?) -> String {
        String((raw ?? "").trimmingCharacters(in: .whitespaces)
            .prefix(socialMessageMaxLength))
    }

    // rez_prim shape error gained prism/torus in this commit.
    static let rezShapes = ["box", "sphere", "cylinder", "prism", "torus"]
    static func rezShapeError(shape: String) -> String {
        "Unsupported shape '\(shape)'. Use box, sphere, cylinder, prism, or torus."
    }

    // Resource / status JSON key sets.
    static let appStateKeys = [
        "connectionState", "regionName", "avatarName", "activeTab",
        "activeMoreScreen", "activeWorldTool", "zenMode",
        "startupOverlay", "renderBackend", "renderBackendRequested",
        "showRenderStats", "liveFps", "drawnObjects",
        "objectsInRegion", "vramUsedMb", "recentTeleportCount",
        "mcpAccessScope", "mcpRelayConnected", "mcpRelayStatus",
        "localGridStatus",
    ]
    static let renderStatsKeys = [
        "engineLabel", "activeBackend", "detectedGles", "fps",
        "targetFps", "frameTimeMs", "objectsInRegion", "drawn",
        "culled", "avatars", "jellyDolls", "attachments",
        "particles", "gpuSkinned", "waterPrims", "meshesPending",
        "meshesFailed", "texturesPending", "vramUsedMb",
        "sunShadowsActive", "dynamicSkyIbl", "iblRebuilds",
        "reflectionsRebuilds", "vsyncStatus", "maxRenderScalePercent",
    ]
    static let diagnosticsKeys = [
        "networkOnline", "renderBackend", "shaderCount",
        "shaderFailedCount", "shaders", "activeRecoveryError",
        "telemetryCount", "telemetryRecent", "bugReportCount",
        "cacheBytes", "cacheLimitMb", "breadcrumbs", "meshScan",
    ]
    static let diagnosticsTelemetryCap = 15
    static let diagnosticsBreadcrumbCap = 25
    static let savedAccountKeys = [
        "gridKey", "gridLabel", "residentName", "startLocation",
        "lastLoginMs", "hasSavedPassword",
    ]
    static let gridKeys = ["key", "label", "loginUrl", "tosAccepted"]
}

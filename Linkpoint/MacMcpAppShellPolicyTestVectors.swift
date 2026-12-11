import Foundation

// Mirror cycle 446 vectors: Android 5959400e sub-chunk B cases
// (relay client / test runner / bridge service / ViewerHost /
// session bridge, plus McpInternetAndBridgeTest prefs cases)
// as pure checks. No live sockets in this sandbox.
enum MacMcpAppShellPolicyTestVectors {
    static var checks: [Bool] {
        var out: [Bool] = []
        func check(_ value: Bool) { out.append(value) }

        // Relay state defaults + client constants
        let off = MacMcpRelayConnectionState()
        check(!off.active && !off.connected && off.relayUrl.isEmpty
              && off.statusText == "Off")
        check(MacMcpRelayConnectionState.off(scope: .lan).statusText
              == "Off (Private Wi-Fi / LAN)")
        check(MacMcpRelayClient446.workerPoolSize == 4)
        check(MacMcpRelayClient446.connectTimeoutSeconds == 15)
        check(MacMcpRelayClient446.readTimeoutMs == 0)
        check(MacMcpRelayClient446.pingIntervalSeconds == 25)
        check(MacMcpRelayClient446.retryOnConnectionFailure)
        check(MacMcpRelayClient446.protocolVersion == "2025-03-26")
        check(MacMcpRelayClient446.helloFrame
              == "{\"type\":\"linkpoint_ready\",\"protocolVersion\":\"2025-03-26\"}")
        let headers = MacMcpRelayClient446.handshakeHeaders(bearerToken: "tok")
        check(headers["Authorization"] == "Bearer tok")
        check(headers["X-Linkpoint-Mcp-Protocol"] == "2025-03-26")

        // Start validate gate: invalid keeps raw url + reason
        let badGate = MacMcpRelayClient446.startGate(
            rawRelayUrl: "ws://relay.example.com/mcp")
        check(badGate.validatedUrl == nil && !badGate.state.active
              && badGate.state.relayUrl == "ws://relay.example.com/mcp"
              && badGate.state.statusText.contains("ws://"))
        let goodGate = MacMcpRelayClient446.startGate(
            rawRelayUrl: "wss://relay.example.com/ws")
        check(goodGate.validatedUrl == "wss://relay.example.com/ws")
        check(goodGate.state.active && !goodGate.state.connected
              && goodGate.state.statusText == "Connecting to internet relay…")
        check(MacMcpRelayClient446.connectedState(validatedUrl: "wss://r/ws")
              .statusText == "Connected via encrypted WSS relay")
        check(MacMcpRelayClient446.disconnectedState(validatedUrl: "")
              .statusText == "Disconnected")

        // Backoff 2,2,4,8,16 then capped attempt stays 16
        check([1, 2, 3, 4, 5, 6, 99].map {
            MacMcpRelayClient446.reconnectDelaySeconds(attempt: $0)
        } == [2, 2, 4, 8, 16, 16, 16])
        check(MacMcpRelayClient446.reconnectState(
            status: "Relay closed (1006)", attempt: 3, validatedUrl: "wss://r/ws")
            .statusText == "Relay closed (1006) · retry in 4s")
        check(MacMcpRelayClient446.closingStatus(code: 1001) == "Relay closed (1001)")
        check(MacMcpRelayClient446.failureStatus(httpCode: 401, errorName: "X")
              == "Reconnecting (HTTP 401)…")
        check(MacMcpRelayClient446.failureStatus(httpCode: nil, errorName: "SocketTimeout")
              == "Reconnecting (SocketTimeout)…")
        check(MacMcpRelayClient446.failureStatus(httpCode: nil, errorName: nil)
              == "Reconnecting (Network error)…")

        // Prefs migration (McpInternetAndBridgeTest)
        check(MacMcpPrefs446.resolveScope(savedRaw: nil, legacyLanEnabled: true) == .lan)
        check(MacMcpPrefs446.resolveScope(savedRaw: nil, legacyLanEnabled: false) == .loopback)
        check(MacMcpPrefs446.resolveScope(savedRaw: "INTERNET_RELAY", legacyLanEnabled: true)
              == .internetRelay)
        check(MacMcpPrefs446.resolveScope(savedRaw: "bogus", legacyLanEnabled: true) == .lan)
        check(!MacMcpPrefs446.legacyLanEnabled(for: .internetRelay))
        check(MacMcpPrefs446.legacyLanEnabled(for: .remotePublic))
        check(MacMcpPrefs446.sanitizedUrl("  https://linkpoint.example.com/mcp  ")
              == "https://linkpoint.example.com/mcp")
        check(MacMcpPrefs446.sanitizedUrl("  wss://relay.example.com/ws  ")
              == "wss://relay.example.com/ws")
        check(MacMcpPrefs446.sanitizedUrl(String(repeating: "a", count: 600)).count == 512)
        check(MacMcpPrefs446.clampedPort(80) == 1024)
        check(MacMcpPrefs446.clampedPort(70000) == 65535)
        check(MacMcpPrefs446.clampedPort(8765) == 8765)

        // Bridge service residual
        check(MacMcpBridgeService446.resolveScope(
            explicitRaw: "REMOTE_PUBLIC", hasLanExtra: true, lanExtra: false,
            prefScope: .loopback) == .remotePublic)
        check(MacMcpBridgeService446.resolveScope(
            explicitRaw: "bogus", hasLanExtra: true, lanExtra: true,
            prefScope: .loopback) == .lan)
        check(MacMcpBridgeService446.resolveScope(
            explicitRaw: nil, hasLanExtra: false, lanExtra: true,
            prefScope: .internetRelay) == .internetRelay)
        let publicBad = MacMcpBridgeService446.publicGate(
            scope: .remotePublic, rawPublicUrl: "http://example.com/mcp")
        check(publicBad.error != nil && publicBad.validatedUrl == nil)
        let publicGood = MacMcpBridgeService446.publicGate(
            scope: .remotePublic, rawPublicUrl: "https://mcp.example.com")
        check(publicGood.validatedUrl == "https://mcp.example.com/mcp"
              && publicGood.allowedHosts == ["mcp.example.com"]
              && publicGood.error == nil)
        let publicSkipped = MacMcpBridgeService446.publicGate(
            scope: .lan, rawPublicUrl: "http://example.com/mcp")
        check(publicSkipped.validatedUrl == nil && publicSkipped.error == nil)
        let publicBlank = MacMcpBridgeService446.publicGate(
            scope: .remotePublic, rawPublicUrl: "  ")
        check(publicBlank.validatedUrl == nil && publicBlank.error == nil)

        let loopPlan = MacMcpBridgeService446.bindPlan(scope: .internetRelay, lanAddress: nil)
        check(loopPlan.advertisedHost == "127.0.0.1" && loopPlan.bindAddress == "127.0.0.1")
        let lanPlan = MacMcpBridgeService446.bindPlan(scope: .lan, lanAddress: "192.168.1.20")
        check(lanPlan.advertisedHost == "192.168.1.20" && lanPlan.bindAddress == "0.0.0.0")
        let lanMissing = MacMcpBridgeService446.bindPlan(scope: .lan, lanAddress: nil)
        check(lanMissing.error == MacMcpBridgeService446.noLanAddressMessage)
        let remotePlan = MacMcpBridgeService446.bindPlan(scope: .remotePublic, lanAddress: nil)
        check(remotePlan.advertisedHost == "127.0.0.1" && remotePlan.bindAddress == "0.0.0.0"
              && remotePlan.error == nil)
        check(MacMcpBridgeService446.localUrl(advertisedHost: "127.0.0.1", port: 8765)
              == "http://127.0.0.1:8765/mcp")
        check(MacMcpBridgeService446.modeLabel(
            scope: .loopback, endpointUrl: "http://127.0.0.1:8765/mcp", activeRelayUrl: nil)
            == "Device only · http://127.0.0.1:8765/mcp")
        check(MacMcpBridgeService446.modeLabel(
            scope: .internetRelay, endpointUrl: "x", activeRelayUrl: nil)
            == "Internet WSS Relay · Connecting")
        check(MacMcpBridgeService446.modeLabel(
            scope: .remotePublic, endpointUrl: "https://mcp.example.com/mcp",
            activeRelayUrl: nil) == "Internet Tunnel · https://mcp.example.com/mcp")
        check(MacMcpBridgeService446.startingLabel(scope: .lan)
              == "Starting MCP server (Private Wi-Fi / LAN)...")
        check(MacMcpBridgeService446.relayRuns(scope: .internetRelay))
        check(!MacMcpBridgeService446.relayRuns(scope: .remotePublic))
        check(MacMcpBridgeService446.stopOrder
              == ["closeRelay", "resetRelayState", "closeServer"])
        let running = MacMcpRunningInfo(
            endpointUrl: "http://192.168.1.20:8765/mcp", lanEnabled: true, port: 8765)
        check(running.scope == .lan
              && running.localLoopbackUrl == running.endpointUrl
              && running.publicEndpointUrl == nil && running.relayUrl == nil)
        check(MacMcpRunningInfo(endpointUrl: "u", lanEnabled: false, port: 1).scope
              == .loopback)

        // ViewerHost navigation telemetry
        var nav = MacMcpNavigationState()
        check(nav.activeAppTab == "CHAT" && nav.activeMoreSubscreen == nil
              && nav.activeWorldToolName == "NONE" && !nav.zenModeActive
              && nav.activeStartupOverlay == "NONE")
        nav.requestNavigation(tab: " map ", moreScreen: "settings",
                              worldTool: "build", zenMode: true,
                              startupOverlay: "mcp_agent", stamp: 42)
        check(nav.activeAppTab == "MAP" && nav.activeMoreSubscreen == "SETTINGS"
              && nav.activeWorldToolName == "BUILD" && nav.zenModeActive
              && nav.activeStartupOverlay == "MCP_AGENT")
        check(nav.pendingTabNavigation?.stamp == 42
              && nav.pendingMoreNavigation?.stamp == 42)
        nav.consumeTabNavigation(requestId: 41)
        check(nav.pendingTabNavigation != nil)
        nav.consumeTabNavigation(requestId: 42)
        check(nav.pendingTabNavigation == nil)
        nav.requestNavigation(tab: "  ", clearMoreScreen: true, stamp: 43)
        check(nav.activeAppTab == "MAP" && nav.activeMoreSubscreen == nil
              && nav.pendingMoreNavigation?.stamp == 43)
        nav.reportAppTab("WORLD")
        check(nav.activeAppTab == "WORLD")
        let extras = MacMcpViewerHost446.enableExtras(
            scope: .internetRelay, publicUrl: "", relayUrl: "wss://r/ws", port: 8765)
        check(extras["mcp_scope"] == "INTERNET_RELAY"
              && extras["mcp_lan_enabled"] == "false"
              && extras["mcp_relay_url"] == "wss://r/ws"
              && extras["mcp_port"] == "8765")
        check(MacMcpViewerHost446.restartOnScopeChange(isRunning: true))
        check(!MacMcpViewerHost446.restartOnPublicUrlChange(
            isRunning: true, scope: .lan))
        check(MacMcpViewerHost446.restartOnRelayUrlChange(
            isRunning: true, scope: .internetRelay))
        check(MacMcpViewerHost446.scope(forLanEnabled: true) == .lan)
        check(MacMcpViewerHost446.scope(forLanEnabled: false) == .loopback)

        // Test runner plan + predicates
        check(MacMcpTestRunner446.normalizeSuite("  ") == "all")
        check(MacMcpTestRunner446.normalizeSuite(" Security ") == "security")
        check(MacMcpTestRunner446.casePlan(suite: "all").count == 12)
        check(MacMcpTestRunner446.casePlan(
            suite: "all", includeNetworkProbe: true).count == 13)
        check(MacMcpTestRunner446.casePlan(suite: "shaders").count == 3)
        check(MacMcpTestRunner446.casePlan(suite: "renderer").first?.suite == "renderer")
        check(MacMcpTestRunner446.casePlan(suite: "bogus").isEmpty)
        check(MacMcpTestRunner446.casePlan(suite: "security").map { $0.name }
              == ["bearer_token_entropy", "world_build_confirmation_floor",
                  "internet_url_ssrf_and_tls_guards"])
        check(MacMcpTestRunner446.urlGuardsPass())
        check(MacMcpTestRunner446.bearerTokenPasses(length: 22))
        check(!MacMcpTestRunner446.bearerTokenPasses(length: 21))
        check(MacMcpTestRunner446.cacheQuotaPasses(limitMb: 512, totalBytesUsed: 0))
        check(!MacMcpTestRunner446.cacheQuotaPasses(limitMb: 0, totalBytesUsed: 0))
        check(MacMcpTestRunner446.drawnPasses(drawn: 10, objectsInRegion: 10))
        check(MacMcpTestRunner446.drawnPasses(drawn: 5, objectsInRegion: 0))
        check(!MacMcpTestRunner446.drawnPasses(drawn: 11, objectsInRegion: 10))
        check(MacMcpTestRunner446.positionPasses(x: 128, y: 64))
        check(!MacMcpTestRunner446.positionPasses(x: 300, y: 64))
        check(!MacMcpTestRunner446.positionPasses(x: .nan, y: 64))
        check(MacMcpTestRunner446.failureDetails(errorName: "Boom", message: nil)
              == "Boom: unexpected failure")
        let report = MacMcpTestSuiteReport.aggregate(
            suite: "bogus", durationMs: -5, results: [])
        check(report.allPassed && report.durationMs == 0
              && report.passedCount == 0 && report.failedCount == 0)
        let mixed = MacMcpTestSuiteReport.aggregate(suite: "all", durationMs: 9, results: [
            MacMcpTestCaseResult(suite: "security", name: "a", status: .pass,
                                 durationMs: 1, details: "ok"),
            MacMcpTestCaseResult(suite: "session", name: "b", status: .skip,
                                 durationMs: 0, details: "off"),
        ])
        check(mixed.allPassed && mixed.passedCount == 1 && mixed.skippedCount == 1)
        check((mixed.jsonObject["suite"] as? String) == "all")
        check((mixed.jsonObject["results"] as? [[String: Any]])?.count == 2)

        // Session bridge dispatch + navigate
        check(MacMcpSessionBridge446.dispatchedTools.count == 13)
        check(MacMcpSessionBridge446.dispatchedTools
              == MacMcpCatalog445.addedTools.map { $0.name })
        check(MacMcpSessionBridge446.dispatchedResources
              == MacMcpCatalog445.addedResources.map { $0.uri })
        let navBad = MacMcpSessionBridge446.navigatePlan(
            tab: "bogus", moreScreen: nil, worldTool: nil,
            zenMode: nil, startupOverlay: nil)
        check(navBad.error?.contains("Unknown tab 'BOGUS'") == true)
        let navOverlayBad = MacMcpSessionBridge446.navigatePlan(
            tab: nil, moreScreen: nil, worldTool: nil,
            zenMode: nil, startupOverlay: "nope")
        check(navOverlayBad.error?.contains("Unknown startupOverlay 'NOPE'") == true)
        let navMore = MacMcpSessionBridge446.navigatePlan(
            tab: nil, moreScreen: "settings", worldTool: nil,
            zenMode: nil, startupOverlay: nil)
        check(navMore.tab == "MORE" && navMore.moreScreen == "SETTINGS"
              && navMore.error == nil)
        let navClear = MacMcpSessionBridge446.navigatePlan(
            tab: "chat", moreScreen: "NONE", worldTool: nil,
            zenMode: false, startupOverlay: "none")
        check(navClear.tab == "CHAT" && navClear.moreScreen == nil
              && navClear.clearMoreScreen && navClear.startupOverlay == "NONE")

        // manage_session / settings / capture defaults
        check(MacMcpSessionBridge446.manageSessionActions.count == 6)
        check(MacMcpSessionBridge446.manageSessionError(action: "x")
              .contains("login_saved, login_credentials, switch_alt, logout"))
        check(MacMcpSessionBridge446.localGridPollAttempts == 15
              && MacMcpSessionBridge446.localGridPollDelayMs == 100)
        check(MacMcpSessionBridge446.settingsFieldOrder.count == 12)
        check(MacMcpSessionBridge446.renderBackendAlias(" PBR ") == "FILAMENT")
        check(MacMcpSessionBridge446.renderBackendAlias("lumiya") == "OPENGL_ES")
        check(MacMcpSessionBridge446.renderBackendAlias("metal") == nil)
        check(MacMcpSessionBridge446.clampedDrawDistance(10) == 32)
        check(MacMcpSessionBridge446.clampedDrawDistance(999) == 512)
        check(MacMcpSessionBridge446.clampedDrawDistance(128.9) == 128)
        check(MacMcpSessionBridge446.sceneMarkdownMaxLength == 16_000)

        // assert_app_state
        check(MacMcpSessionBridge446.assertFailures(
            expectedConnectionState: "connected", expectedTab: "world",
            expectedMoreScreen: nil, expectedRegionContains: "ahern",
            actualConnectionState: "CONNECTED", actualTab: "WORLD",
            actualMoreScreen: "NONE", actualRegion: "Ahern").isEmpty)
        check(MacMcpSessionBridge446.assertFailures(
            expectedConnectionState: "CONNECTED", expectedTab: nil,
            expectedMoreScreen: nil, expectedRegionContains: nil,
            actualConnectionState: "DISCONNECTED", actualTab: "CHAT",
            actualMoreScreen: "NONE", actualRegion: "—")
            == ["Expected connectionState=CONNECTED but was DISCONNECTED"])

        // control_movement vectors + duration clamp
        check(MacMcpSessionBridge446.movementVector(action: "forward", flyRequested: false)
              .forward == 1)
        check(MacMcpSessionBridge446.movementVector(action: "backward", flyRequested: false)
              .forward == -1)
        check(MacMcpSessionBridge446.movementVector(action: "left", flyRequested: false)
              .strafe == 1)
        check(MacMcpSessionBridge446.movementVector(action: "strafe_right", flyRequested: false)
              .strafe == -1)
        let ascend = MacMcpSessionBridge446.movementVector(
            action: "ascend", flyRequested: false)
        check(ascend.up == 1 && ascend.fly)
        let stop = MacMcpSessionBridge446.movementVector(action: "stop", flyRequested: true)
        check(stop.isStop && !stop.fly && stop.forward == 0)
        check(MacMcpSessionBridge446.movementVector(action: "jump", flyRequested: false)
              .error != nil)
        check(MacMcpSessionBridge446.clampedDurationMs(10) == 50)
        check(MacMcpSessionBridge446.clampedDurationMs(99_999) == 3000)
        check(MacMcpSessionBridge446.clampedDurationMs(nil) == nil)

        // Teleport / social / wear vocabularies
        check(MacMcpSessionBridge446.teleportHistoryActions.count == 5)
        check(MacMcpSessionBridge446.socialModes == ["im", "group_chat", "presence"])
        check(MacMcpSessionBridge446.wearActions.count == 3)
        check(MacMcpSessionBridge446.cappedSocialMessage(
            "  " + String(repeating: "x", count: 2000)).count == 1024)
        check(MacMcpSessionBridge446.cappedSocialMessage("  hi ").count == 2)
        check(MacMcpSessionBridge446.rezShapeError(shape: "cone")
              == "Unsupported shape 'cone'. Use box, sphere, cylinder, prism, or torus.")
        check(MacMcpSessionBridge446.appStateKeys.count == 20)
        check(MacMcpSessionBridge446.renderStatsKeys.count == 23)
        check(MacMcpSessionBridge446.diagnosticsTelemetryCap == 15)
        check(MacMcpSessionBridge446.diagnosticsBreadcrumbCap == 25)

        return out
    }
}

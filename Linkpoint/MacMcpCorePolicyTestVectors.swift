import Foundation

// Mirror cycle 445 vectors: Android 5959400e sub-chunk A cases
// (McpServerAndPolicyTest additions, socket cases excluded —
// no live-socket tests in this sandbox) as pure checks.
enum MacMcpCorePolicyTestVectors {
    static var checks: [Bool] {
        var out: [Bool] = []
        func check(_ value: Bool) { out.append(value) }

        // Catalog / scopes / profiles
        check(MacMcpCatalog445.serverVersion == "1.1.0")
        check(MacMcpAccessScope.allCases.count == 4)
        check(MacMcpAccessScope.loopback.label == "Device Only (127.0.0.1)")
        check(MacMcpAccessScope.internetRelay.label == "Internet WSS Relay")
        check(MacMcpPermissionProfile.allCases.count == 3)
        check(MacMcpToolCategory.appControl.label == "App Control & Navigation")
        check(MacMcpToolCategory.testing.label == "App Testing & QA")
        check(MacMcpCatalog445.addedTools.count == 13)
        check(MacMcpCatalog445.addedResources.count == 3)
        check(MacMcpCatalog445.addedPromptName == "run_full_app_qa")
        let schema = MacMcpCatalog445.objectSchema(
            [("action", MacMcpCatalog445.prop("string"))], required: ["action"])
        check((schema["type"] as? String) == "object")
        check((schema["required"] as? [String]) == ["action"])
        check(MacMcpCatalog445.emptyObjectSchema()["required"] == nil)

        // Image content block (Android: text + image, jpeg default)
        let image = MacMcpExecutionResult(
            text: "{}", imageBase64: "AQIDBA==", imageMimeType: "image/jpeg")
        check(image.contentBlocks.count == 2)
        check(image.contentBlocks[1]["type"] == "image")
        check(image.contentBlocks[1]["data"] == "AQIDBA==")
        check(image.contentBlocks[1]["mimeType"] == "image/jpeg")
        check(MacMcpExecutionResult(text: "x", imageBase64: "  ").contentBlocks.count == 1)
        check(MacMcpExecutionResult(text: "x", imageBase64: "AA==")
            .contentBlocks[1]["mimeType"] == "image/jpeg")

        // Relay URL validation
        func relayInvalid(_ url: String) -> Bool {
            if case .invalid = MacMcpRelayProtocol445.validateRelayUrl(url) { return true }
            return false
        }
        func publicInvalid(_ url: String) -> Bool {
            if case .invalid = MacMcpRelayProtocol445.validatePublicEndpointUrl(url) { return true }
            return false
        }
        check(relayInvalid("ws://relay.example.com/mcp")) // plain ws public
        check(relayInvalid("wss://user:pass@relay.example.com/ws")) // userinfo
        check(relayInvalid(""))
        check(relayInvalid("https://relay.example.com/ws")) // wrong scheme
        check(relayInvalid("wss://169.254.169.254/ws")) // metadata
        check(relayInvalid("wss://metadata.google.internal/ws"))
        check(relayInvalid("wss://100.100.100.200/ws"))
        check(relayInvalid("wss://169.254.10.1/ws")) // link-local
        check(!relayInvalid("ws://127.0.0.1:8765/ws")) // loopback ws ok
        check(!relayInvalid("ws://localhost/ws"))
        if case .valid(let url, let host, let port, let tls) =
            MacMcpRelayProtocol445.validateRelayUrl("wss://relay.example.com/ws") {
            check(url == "wss://relay.example.com/ws" && host == "relay.example.com"
                  && port == 443 && tls)
        } else { check(false) }

        // Public endpoint validation + /mcp normalization
        check(publicInvalid("https://169.254.169.254/latest"))
        check(publicInvalid("http://example.com/mcp")) // http public
        check(publicInvalid("https://user:pass@example.com/mcp"))
        check(!publicInvalid("http://192.168.1.20:8765/mcp")) // private LAN http
        check(!publicInvalid("http://10.0.0.5/mcp"))
        check(!publicInvalid("http://172.16.0.9/mcp"))
        check(publicInvalid("http://172.32.0.9/mcp")) // outside 172.16/12
        if case .valid(let url, _, let port, let tls) =
            MacMcpRelayProtocol445.validatePublicEndpointUrl("https://my-phone.example.org") {
            check(url == "https://my-phone.example.org/mcp" && port == 443 && tls)
        } else { check(false) }
        if case .valid(let url, _, _, _) =
            MacMcpRelayProtocol445.validatePublicEndpointUrl("https://example.org/") {
            check(url == "https://example.org/mcp")
        } else { check(false) }
        check(MacMcpRelayProtocol445.isPrivateLanIpv4("192.168.0.1"))
        check(!MacMcpRelayProtocol445.isPrivateLanIpv4("8.8.8.8"))
        check(!MacMcpRelayProtocol445.isPrivateLanIpv4("192.168.0.999"))

        // Relay frames: ping/pong, envelope auth, correlation
        let verify: (String?) -> Bool = { $0 == "secret-token" }
        var executed: [String] = []
        let process: (String, String) -> String? = { body, _ in
            executed.append(body)
            return #"{"jsonrpc":"2.0","id":1,"result":{}}"#
        }
        check(MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"type":"ping"}"#, verifyToken: verify,
            processJsonRpc: process) == .replyText(#"{"type":"pong"}"#))
        check(MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"type":"pong"}"#, verifyToken: verify,
            processJsonRpc: process) == .noReply)
        check(MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"type":"relay_ack"}"#, verifyToken: verify,
            processJsonRpc: process) == .noReply)
        if case .rejected(_, let error) = MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: "not json", verifyToken: verify, processJsonRpc: process) {
            check(error?.contains("-32700") == true)
        } else { check(false) }
        if case .rejected = MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"correlationId":"c1","payload":{"jsonrpc":"2.0","id":1}}"#,
            verifyToken: verify, processJsonRpc: process) {
            check(executed.isEmpty) // unauthenticated: nothing executed
        } else { check(false) }
        if case .replyText(let text) = MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"bearerToken":"secret-token","correlationId":"c2","payload":{"jsonrpc":"2.0","id":1,"method":"tools/call"}}"#,
            verifyToken: verify, processJsonRpc: process) {
            check(text.contains(#""type":"mcp_response""#)
                  && text.contains(#""correlationId":"c2""#)
                  && executed.count == 1)
        } else { check(false) }
        if case .rejected = MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"jsonrpc":"2.0","id":2}"#, verifyToken: verify,
            processJsonRpc: process) {
            check(true) // unenveloped rejected by default
        } else { check(false) }
        if case .replyText = MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"jsonrpc":"2.0","id":2}"#, verifyToken: verify,
            processJsonRpc: process, allowUnenvelopedOnAuthenticatedSocket: true) {
            check(true)
        } else { check(false) }

        // Endpoint URL / token / allowlists
        check(MacMcpServerPolicy445.mcpUrl(
            scope: .remotePublic, publicEndpointUrl: "https://mcp.linkpoint.example/mcp",
            advertisedHost: "127.0.0.1", port: 8765)
            == "https://mcp.linkpoint.example/mcp")
        check(MacMcpServerPolicy445.mcpUrl(
            scope: .loopback, publicEndpointUrl: "https://mcp.linkpoint.example/mcp",
            advertisedHost: "127.0.0.1", port: 8765) == "http://127.0.0.1:8765/mcp")
        check(MacMcpServerPolicy445.verifyRawToken("abc123", expected: "abc123"))
        check(!MacMcpServerPolicy445.verifyRawToken("abc124", expected: "abc123"))
        check(!MacMcpServerPolicy445.verifyRawToken(nil, expected: "abc123"))
        check(!MacMcpServerPolicy445.verifyRawToken("  ", expected: "abc123"))
        check(MacMcpServerPolicy445.verifyBearerToken("Bearer abc123", expected: "abc123"))
        check(!MacMcpServerPolicy445.verifyBearerToken("bearer abc123", expected: "abc123"))
        check(MacMcpServerPolicy445.isAllowedHostHeader(
            "tunnel.example.com", advertisedHost: "127.0.0.1", bindAddress: "127.0.0.1",
            scope: .remotePublic, allowedPublicHosts: ["tunnel.example.com"]))
        check(!MacMcpServerPolicy445.isAllowedHostHeader(
            "evil.example.com", advertisedHost: "127.0.0.1", bindAddress: "127.0.0.1",
            scope: .remotePublic, allowedPublicHosts: ["tunnel.example.com"]))
        check(!MacMcpServerPolicy445.isAllowedHostHeader(
            "tunnel.example.com", advertisedHost: "127.0.0.1", bindAddress: "127.0.0.1",
            scope: .loopback, allowedPublicHosts: ["tunnel.example.com"]))
        check(MacMcpServerPolicy445.isAllowedHostHeader(
            "192.168.1.50:8765", advertisedHost: "127.0.0.1", bindAddress: "0.0.0.0",
            scope: .lan))
        check(MacMcpServerPolicy445.isAllowedOriginHeader(
            "https://tunnel.example.com", advertisedHost: "127.0.0.1",
            allowedPublicHosts: ["tunnel.example.com"]))
        check(!MacMcpServerPolicy445.isAllowedOriginHeader(
            "null", advertisedHost: "127.0.0.1"))
        check(!MacMcpServerPolicy445.isAllowedOriginHeader(
            "https://evil.example.com", advertisedHost: "127.0.0.1",
            allowedPublicHosts: ["tunnel.example.com"]))

        // Auth rate limit: 5 failures -> locked, cooldown unlocks
        var now: Int64 = 1_000_000
        let limiter = MacMcpAuthRateLimiter445(clock: { now })
        for _ in 0..<5 {
            check(!limiter.isRateLimited(remoteIp: "203.0.113.7"))
            limiter.recordAuthFailure(remoteIp: "203.0.113.7")
        }
        check(limiter.isRateLimited(remoteIp: "203.0.113.7"))
        check(!limiter.isRateLimited(remoteIp: "203.0.113.8")) // per-IP
        now += MacMcpServerPolicy445.authLockoutMs + 1
        check(!limiter.isRateLimited(remoteIp: "203.0.113.7"))
        check(MacMcpServerPolicy445.maxAuthFailures == 5)
        check(MacMcpServerPolicy445.authLockoutMs == 60_000)

        // Permission profiles + audit redaction
        let tools = MacMcpCatalog445.addedTools + [
            MacMcpToolStub(name: "rez_prim", category: .worldBuilding,
                           defaultPermission: .off, requireConfirmationFloor: true),
            MacMcpToolStub(name: "stop_movement", category: .navigation,
                           defaultPermission: .allow),
        ]
        let full = MacMcpPolicy445.applyPermissionProfile(.fullAppTest, tools: tools)
        check(full["navigate_app"] == .allow)
        check(full["manage_session"] == .allow)
        check(full["run_app_test_suite"] == .allow)
        check(full["rez_prim"] == .ask) // floor clamps to ASK
        let guided = MacMcpPolicy445.applyPermissionProfile(.interactiveAsk, tools: tools)
        check(guided["get_app_state"] == .allow)
        check(guided["stop_movement"] == .allow)
        check(guided["rez_prim"] == .off) // floor -> OFF under Guided
        check(guided["navigate_app"] == .ask)
        let safe = MacMcpPolicy445.applyPermissionProfile(.safeDefault, tools: tools)
        check(safe["navigate_app"] == .ask && safe["rez_prim"] == .off)
        let summary = MacMcpPolicy445.summarizeArguments(
            [("password", "SuperSecretPassword123"), ("action", "login")])
        check(!summary.contains("SuperSecretPassword123"))
        // House-form redaction is [REDACTED] (Android ffc5db73; cycle-451
        // realignment superseding ***), exact form:
        check(summary == "password=[REDACTED], action=login")
        check(!summary.contains("<redacted>"))
        check(MacMcpPolicy445.summarizeArguments([]) == "(no arguments)")
        check(MacMcpPolicy445.summarizeArguments(
            [("bearerToken", "abc")]) == "bearerToken=[REDACTED]")

        // Health payload
        let health = MacMcpServerPolicy445.healthFields(
            scope: .internetRelay, killSwitchEngaged: false,
            serverName: "linkpoint", protocolVersion: "2025-03-26")
        check((health["status"] as? String) == "ok")
        check((health["version"] as? String) == "1.1.0")
        check((health["scope"] as? String) == "INTERNET_RELAY")

        return out
    }

    static var allPass: Bool { checks.allSatisfy { $0 } }
}

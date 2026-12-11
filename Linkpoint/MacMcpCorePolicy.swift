import Foundation

// MARK: - macOS MCP core policy (mirror cycle 445, sub-chunk A)
//
// Android 5959400e sub-chunk A only: core McpRelayProtocol (new),
// McpProtocol, McpLocalServer policy and McpPolicyController.
// NOT sub-chunks B-E (app relay client / test runner / session
// bridge / UI / scene), and PR80 lifecycle (cycle 436,
// MacMcpBridgeLifecycle) is credited, not re-mirrored.
//
// macOS translation — NOT a copy. No MCP server exists in the
// mac shell yet (base untouched, U-67), so this is the exact
// policy contract the base server will plug into: access scopes
// and permission profiles for the Settings/menu-bar surface,
// URL validation for the relay/public-endpoint fields (macOS
// sandbox: outbound wss needs network.client, inbound needs
// network.server — already entitled, nothing added here),
// per-IP auth rate limiting, Host/Origin allowlists, relay
// frame envelope routing, and audit redaction. The lifecycle
// controller (cycle 436) now carries the access scope live.
// Honestly dormant transport; never faked parity.

enum MacMcpAccessScope: String, CaseIterable, Equatable {
    case loopback = "LOOPBACK"
    case lan = "LAN"
    case remotePublic = "REMOTE_PUBLIC"
    case internetRelay = "INTERNET_RELAY"

    var label: String {
        switch self {
        case .loopback: return "Device Only (127.0.0.1)"
        case .lan: return "Private Wi-Fi / LAN"
        case .remotePublic: return "Public / Tunnel Direct"
        case .internetRelay: return "Internet WSS Relay"
        }
    }

    // Android summaries translated to macOS parameters (this Mac,
    // menu-bar/Settings surface) — same meaning, not copied text
    // where the platform differs.
    var summary: String {
        switch self {
        case .loopback:
            return "Reachable only on this Mac."
        case .lan:
            return "Reachable by laptops & MCP clients on your local Wi-Fi using Bearer token authentication."
        case .remotePublic:
            return "Accepts internet requests forwarded via an HTTPS tunnel, VPN, or reverse proxy to your configured public URL."
        case .internetRelay:
            return "Connects outbound over encrypted TLS WebSocket (wss://) so remote MCP clients work behind cellular CGNAT or firewalls."
        }
    }
}

enum MacMcpPermissionProfile: String, CaseIterable, Equatable {
    case safeDefault = "SAFE_DEFAULT"
    case interactiveAsk = "INTERACTIVE_ASK"
    case fullAppTest = "FULL_APP_TEST"

    var label: String {
        switch self {
        case .safeDefault: return "Safe Default"
        case .interactiveAsk: return "Guided (Ask)"
        case .fullAppTest: return "Full App & Test Mode"
        }
    }

    var profileDescription: String {
        switch self {
        case .safeDefault:
            return "Read-only inspection allowed; movement, social, app control, and tests ask first; world-building off."
        case .interactiveAsk:
            return "Read-only & diagnostics allowed; all mutating and navigation tools require live tap confirmation."
        case .fullAppTest:
            return "Allows MCP to drive UI navigation, graphics/settings, avatar controls, and full in-app test suites; world-building still asks."
        }
    }
}

enum MacMcpToolCategory: String, Equatable {
    case readOnly = "READ_ONLY"
    case navigation = "NAVIGATION"
    case social = "SOCIAL"
    case worldBuilding = "WORLD_BUILDING"
    // Added by 5959400e sub-chunk A:
    case appControl = "APP_CONTROL"
    case testing = "TESTING"

    var label: String {
        switch self {
        case .appControl: return "App Control & Navigation"
        case .testing: return "App Testing & QA"
        case .readOnly: return "Read Only"
        case .navigation: return "Navigation & Camera"
        case .social: return "Social"
        case .worldBuilding: return "World Building"
        }
    }
}

enum MacMcpToolPermission: String, Equatable {
    case allow = "ALLOW"
    case ask = "ASK"
    case off = "OFF"
}

/// Tool/resource outcome. imageBase64 + imageMimeType let tools
/// like capture_viewport_and_scene return an MCP image content
/// block alongside JSON telemetry (5959400e).
struct MacMcpExecutionResult: Equatable {
    var text: String
    var imageBase64: String? = nil
    var imageMimeType: String? = nil

    /// Content blocks in Android order: text first, then image
    /// (mimeType defaults to image/jpeg) only when non-blank.
    var contentBlocks: [[String: String]] {
        var blocks: [[String: String]] = [["type": "text", "text": text]]
        if let imageBase64, !imageBase64.trimmingCharacters(in: .whitespaces).isEmpty {
            blocks.append([
                "type": "image",
                "data": imageBase64,
                "mimeType": imageMimeType ?? "image/jpeg",
            ])
        }
        return blocks
    }
}

struct MacMcpToolStub: Equatable {
    var name: String
    var category: MacMcpToolCategory
    var defaultPermission: MacMcpToolPermission
    var requireConfirmationFloor: Bool = false
    var requiredProperties: [String] = []
}

enum MacMcpCatalog445 {
    static let serverVersion = "1.1.0" // was 1.0.0 pre-5959400e

    // Schema helpers (5959400e): prop / objectSchema /
    // emptyObjectSchema replace hand-built schema objects.
    static func prop(_ type: String) -> [String: Any] { ["type": type] }

    static func objectSchema(_ props: [(String, [String: Any])],
                             required: [String] = []) -> [String: Any] {
        var properties: [String: Any] = [:]
        for (key, value) in props { properties[key] = value }
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        return schema
    }

    static func emptyObjectSchema() -> [String: Any] { objectSchema([]) }

    /// Tools added by sub-chunk A (name/category/default/required
    /// exact; full descriptions live in the Android catalog and
    /// land with the base catalog, U-67).
    static let addedTools: [MacMcpToolStub] = [
        .init(name: "get_app_state", category: .readOnly, defaultPermission: .allow),
        .init(name: "get_app_diagnostics", category: .readOnly, defaultPermission: .allow),
        .init(name: "list_saved_accounts", category: .readOnly, defaultPermission: .allow),
        .init(name: "navigate_app", category: .appControl, defaultPermission: .ask),
        .init(name: "manage_session", category: .appControl, defaultPermission: .ask,
              requiredProperties: ["action"]),
        .init(name: "configure_viewer_settings", category: .appControl, defaultPermission: .ask),
        .init(name: "capture_viewport_and_scene", category: .testing, defaultPermission: .allow),
        .init(name: "run_app_test_suite", category: .testing, defaultPermission: .ask),
        .init(name: "assert_app_state", category: .testing, defaultPermission: .allow),
        .init(name: "control_movement", category: .navigation, defaultPermission: .ask,
              requiredProperties: ["action"]),
        .init(name: "teleport_history_action", category: .navigation, defaultPermission: .ask,
              requiredProperties: ["action"]),
        .init(name: "send_social_message", category: .social, defaultPermission: .ask,
              requiredProperties: ["mode"]),
        .init(name: "wear_or_detach_inventory", category: .social, defaultPermission: .ask,
              requiredProperties: ["action"]),
    ]

    static let addedResources: [(uri: String, name: String)] = [
        ("linkpoint://app/state", "Full App & Navigation State"),
        ("linkpoint://app/diagnostics", "Diagnostics & Shader Status"),
        ("linkpoint://app/render-stats", "Live Render Stats"),
    ]

    static let addedPromptName = "run_full_app_qa"
}

// MARK: - Relay / public URL validation + frame envelope

enum MacMcpUrlValidation: Equatable {
    case valid(normalizedUrl: String, host: String, port: Int, isTls: Bool)
    case invalid(reason: String)
}

enum MacMcpRelayFrameOutcome: Equatable {
    case replyText(String)
    case rejected(reason: String, errorResponseText: String?)
    case noReply
}

enum MacMcpRelayProtocol445 {
    static let blockedMetadataHosts: Set<String> = [
        "169.254.169.254",
        "metadata.google.internal",
        "metadata.goog",
        "100.100.100.200",
        "fd00:ec2::254",
    ]

    static func isLinkLocalIpv4(_ host: String) -> Bool {
        let octets = host.split(separator: ".").compactMap { Int($0) }
        return octets.count == 4 && octets[0] == 169 && octets[1] == 254
    }

    static func isPrivateLanIpv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        let octets = parts.compactMap { Int($0) }
        guard parts.count == 4, octets.count == 4,
              octets.allSatisfy({ (0...255).contains($0) }) else { return false }
        return octets[0] == 10
            || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
    }

    private static func parse(_ trimmed: String) -> URLComponents? {
        // Reject whitespace inside the URL (URI() throws on Android).
        guard !trimmed.contains(where: { $0.isWhitespace }),
              let components = URLComponents(string: trimmed),
              components.scheme != nil else { return nil }
        return components
    }

    private static func host(of components: URLComponents) -> String {
        (components.host ?? "").lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
    }

    static func validateRelayUrl(_ rawUrl: String) -> MacMcpUrlValidation {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .invalid(reason: "Enter a wss:// WebSocket relay URL.")
        }
        guard let uri = parse(trimmed) else {
            return .invalid(reason: "Malformed relay URL.")
        }
        let scheme = (uri.scheme ?? "").lowercased()
        guard scheme == "wss" || scheme == "ws" else {
            return .invalid(reason: "Relay URL must start with wss:// (or ws:// on localhost for testing).")
        }
        if uri.user != nil || uri.password != nil {
            return .invalid(reason: "Relay URL must not embed credentials.")
        }
        let host = host(of: uri)
        if host.isEmpty {
            return .invalid(reason: "Relay URL is missing a valid hostname.")
        }
        if blockedMetadataHosts.contains(host) || isLinkLocalIpv4(host) {
            return .invalid(reason: "Blocked link-local or cloud metadata host.")
        }
        let isLoopback = host == "127.0.0.1" || host == "localhost" || host == "::1"
        if scheme == "ws" && !isLoopback {
            return .invalid(reason: "Plain ws:// is allowed only on loopback; use encrypted wss:// for internet relays.")
        }
        let port = (uri.port ?? 0) > 0 ? uri.port! : (scheme == "wss" ? 443 : 80)
        return .valid(normalizedUrl: trimmed, host: host, port: port, isTls: scheme == "wss")
    }

    static func validatePublicEndpointUrl(_ rawUrl: String) -> MacMcpUrlValidation {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .invalid(reason: "Enter your public https:// tunnel or reverse-proxy URL (ending with /mcp or domain).")
        }
        guard let uri = parse(trimmed) else {
            return .invalid(reason: "Malformed public endpoint URL.")
        }
        let scheme = (uri.scheme ?? "").lowercased()
        guard scheme == "https" || scheme == "http" else {
            return .invalid(reason: "Public URL must start with https:// (or http:// on local LAN).")
        }
        if uri.user != nil || uri.password != nil {
            return .invalid(reason: "Public URL must not embed credentials.")
        }
        let host = host(of: uri)
        if host.isEmpty {
            return .invalid(reason: "Public URL is missing a hostname.")
        }
        if blockedMetadataHosts.contains(host) || isLinkLocalIpv4(host) {
            return .invalid(reason: "Blocked link-local or cloud metadata host.")
        }
        let isLocal = host == "127.0.0.1" || host == "localhost" || host == "::1"
            || isPrivateLanIpv4(host)
        if scheme == "http" && !isLocal {
            return .invalid(reason: "Use https:// for public internet access to protect Bearer tokens in transit.")
        }
        let path = uri.path
        let normalized: String
        if path.isEmpty || path == "/" {
            var base = trimmed
            while base.hasSuffix("/") { base.removeLast() }
            normalized = base + "/mcp"
        } else {
            normalized = trimmed
        }
        let port = (uri.port ?? 0) > 0 ? uri.port! : (scheme == "https" ? 443 : 80)
        return .valid(normalizedUrl: normalized, host: host, port: port, isTls: scheme == "https")
    }

    /// One incoming relay frame. verifyToken/processJsonRpc are
    /// the McpLocalServer seams (processJsonRpc nil = notification,
    /// no reply). Error codes/text exact from Android.
    static func handleIncomingRelayFrame(
        rawText: String,
        verifyToken: (String?) -> Bool,
        processJsonRpc: (String, String) -> String?,
        allowUnenvelopedOnAuthenticatedSocket: Bool = false,
        defaultClientName: String = "Internet Relay Client"
    ) -> MacMcpRelayFrameOutcome {
        guard let data = rawText.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .rejected(
                reason: "Malformed JSON frame",
                errorResponseText: #"{"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":"Parse error: invalid JSON"}}"#)
        }
        let frameType = root["type"] as? String
        if frameType == "ping" { return .replyText(#"{"type":"pong"}"#) }
        if frameType == "pong" || frameType == "relay_ack" { return .noReply }

        let tokenInFrame = root["bearerToken"] as? String
        func clientName() -> String {
            let raw = (root["clientName"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let capped = String(raw.prefix(48))
            return capped.isEmpty ? defaultClientName : capped
        }

        if let payload = root["payload"] as? [String: Any] {
            guard verifyToken(tokenInFrame) else {
                return .rejected(
                    reason: "Invalid or missing bearerToken in relay envelope",
                    errorResponseText: envelopeError(
                        correlationId: root["correlationId"], rpcId: payload["id"],
                        code: -32001, message: "Unauthorized: missing or invalid bearerToken"))
            }
            guard let response = processJsonRpc(jsonString(payload), clientName()) else {
                return .noReply
            }
            if let correlationId = root["correlationId"],
               let parsed = (try? JSONSerialization.jsonObject(
                   with: Data(response.utf8))) as? [String: Any] {
                return .replyText(jsonString([
                    "type": "mcp_response",
                    "correlationId": correlationId,
                    "payload": parsed,
                ]))
            }
            return .replyText(response)
        }

        if !allowUnenvelopedOnAuthenticatedSocket {
            guard verifyToken(tokenInFrame) else {
                return .rejected(
                    reason: "Unauthenticated relay frame rejected",
                    errorResponseText: #"{"jsonrpc":"2.0","id":null,"error":{"code":-32001,"message":"Unauthorized: relay envelope with bearerToken required"}}"#)
            }
        } else if tokenInFrame != nil && !verifyToken(tokenInFrame) {
            return .rejected(
                reason: "Invalid bearerToken on frame",
                errorResponseText: #"{"jsonrpc":"2.0","id":null,"error":{"code":-32001,"message":"Unauthorized: invalid bearerToken"}}"#)
        }
        var rpcBody = root
        rpcBody.removeValue(forKey: "bearerToken")
        rpcBody.removeValue(forKey: "clientName")
        guard let response = processJsonRpc(jsonString(rpcBody), clientName()) else {
            return .noReply
        }
        return .replyText(response)
    }

    private static func envelopeError(correlationId: Any?, rpcId: Any?,
                                      code: Int, message: String) -> String {
        let rpcErr: [String: Any] = [
            "jsonrpc": "2.0",
            "id": rpcId ?? NSNull(),
            "error": ["code": code, "message": message],
        ]
        if let correlationId {
            return jsonString(["type": "mcp_response",
                               "correlationId": correlationId, "payload": rpcErr])
        }
        return jsonString(rpcErr)
    }

    static func jsonString(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(
            withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }
}

// MARK: - Local server policy (scope / rate limit / allowlists)

enum MacMcpServerPolicy445 {
    static let defaultLoopbackHost = "127.0.0.1"
    static let defaultPort = 8765
    static let maxBodyBytes = 64 * 1024
    static let maxAuthFailures = 5
    static let authLockoutMs: Int64 = 60_000

    /// McpServerEndpoint.mcpUrl: public URL wins only in
    /// REMOTE_PUBLIC scope with a non-blank publicEndpointUrl.
    static func mcpUrl(scope: MacMcpAccessScope, publicEndpointUrl: String?,
                       advertisedHost: String, port: Int) -> String {
        if scope == .remotePublic,
           let publicEndpointUrl,
           !publicEndpointUrl.trimmingCharacters(in: .whitespaces).isEmpty {
            return publicEndpointUrl
        }
        return "http://\(advertisedHost):\(port)/mcp"
    }

    /// Constant-time raw token check (verifyRawToken): blank or
    /// length mismatch fails; equal lengths compare all bytes.
    static func verifyRawToken(_ rawToken: String?, expected: String) -> Bool {
        guard let rawToken,
              !rawToken.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        let provided = Array(rawToken.trimmingCharacters(in: .whitespaces).utf8)
        let token = Array(expected.utf8)
        guard provided.count == token.count else { return false }
        var diff: UInt8 = 0
        for index in provided.indices { diff |= provided[index] ^ token[index] }
        return diff == 0
    }

    static func verifyBearerToken(_ authHeader: String?, expected: String) -> Bool {
        guard let authHeader, authHeader.hasPrefix("Bearer ") else { return false }
        return verifyRawToken(String(authHeader.dropFirst(7)), expected: expected)
    }

    private static func stripPort(_ authority: String) -> String {
        if authority.hasPrefix("[") {
            if let close = authority.firstIndex(of: "]") {
                return String(authority[authority.index(after: authority.startIndex)..<close])
            }
            return authority
        }
        return String(authority.split(separator: ":", maxSplits: 1).first ?? "")
    }

    static func isAllowedHostHeader(_ hostHeader: String?, advertisedHost: String,
                                    bindAddress: String, scope: MacMcpAccessScope,
                                    allowedPublicHosts: Set<String> = []) -> Bool {
        guard let hostHeader,
              !hostHeader.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        let hostOnly = stripPort(hostHeader.trimmingCharacters(in: .whitespaces).lowercased())
        var allowed: Set<String> = ["127.0.0.1", "localhost", "::1",
                                    advertisedHost.lowercased()]
        if bindAddress != "0.0.0.0" { allowed.insert(bindAddress.lowercased()) }
        if scope == .remotePublic {
            for host in allowedPublicHosts { allowed.insert(host.lowercased()) }
        }
        if allowed.contains(hostOnly) { return true }
        return (scope == .lan || scope == .remotePublic)
            && bindAddress == "0.0.0.0"
            && MacMcpRelayProtocol445.isPrivateLanIpv4(hostOnly)
    }

    static func isAllowedOriginHeader(_ originHeader: String, advertisedHost: String,
                                      allowedPublicHosts: Set<String> = []) -> Bool {
        let cleaned = originHeader.trimmingCharacters(in: .whitespaces).lowercased()
        if cleaned == "null" { return false }
        let afterScheme: String
        if cleaned.hasPrefix("http://") { afterScheme = String(cleaned.dropFirst(7)) }
        else if cleaned.hasPrefix("https://") { afterScheme = String(cleaned.dropFirst(8)) }
        else { return false }
        let authority = String(afterScheme.split(separator: "/", maxSplits: 1).first ?? "")
        let host = stripPort(authority)
        return host == "127.0.0.1" || host == "localhost" || host == "::1"
            || host == advertisedHost.lowercased()
            || allowedPublicHosts.contains { $0.lowercased() == host }
    }

    /// Authenticated GET /health payload fields (5959400e).
    static func healthFields(scope: MacMcpAccessScope, killSwitchEngaged: Bool,
                             serverName: String, protocolVersion: String) -> [String: Any] {
        [
            "status": "ok",
            "server": serverName,
            "version": MacMcpCatalog445.serverVersion,
            "protocolVersion": protocolVersion,
            "scope": scope.rawValue,
            "killSwitchEngaged": killSwitchEngaged,
        ]
    }
}

/// Per-source-IP brute-force limiter: 5 failures -> 60 s lockout
/// (429 + Retry-After 60), success clears, expiry clears.
final class MacMcpAuthRateLimiter445 {
    private var buckets: [String: (failures: Int, blockedUntilMs: Int64)] = [:]
    private let clock: () -> Int64

    init(clock: @escaping () -> Int64) { self.clock = clock }

    func isRateLimited(remoteIp: String) -> Bool {
        guard let bucket = buckets[remoteIp] else { return false }
        let now = clock()
        if bucket.blockedUntilMs > now { return true }
        if bucket.blockedUntilMs >= 1 && bucket.blockedUntilMs <= now {
            buckets.removeValue(forKey: remoteIp)
        }
        return false
    }

    func recordAuthFailure(remoteIp: String) {
        let now = clock()
        let count = (buckets[remoteIp]?.failures ?? 0) + 1
        let blockedUntil = count >= MacMcpServerPolicy445.maxAuthFailures
            ? now + MacMcpServerPolicy445.authLockoutMs : 0
        buckets[remoteIp] = (count, blockedUntil)
    }

    func recordAuthSuccess(remoteIp: String) {
        buckets.removeValue(forKey: remoteIp)
    }
}

// MARK: - Policy controller (profiles + audit redaction)

enum MacMcpPolicy445 {
    /// applyPermissionProfile mapping, confirmation floors honoured.
    static func permission(profile: MacMcpPermissionProfile,
                           tool: MacMcpToolStub) -> MacMcpToolPermission {
        switch profile {
        case .safeDefault:
            return tool.defaultPermission
        case .interactiveAsk:
            if tool.category == .readOnly || tool.name == "stop_movement" { return .allow }
            if tool.requireConfirmationFloor { return .off }
            return .ask
        case .fullAppTest:
            return tool.requireConfirmationFloor ? .ask : .allow
        }
    }

    static func applyPermissionProfile(
        _ profile: MacMcpPermissionProfile, tools: [MacMcpToolStub]
    ) -> [String: MacMcpToolPermission] {
        var result: [String: MacMcpToolPermission] = [:]
        for tool in tools { result[tool.name] = permission(profile: profile, tool: tool) }
        return result
    }

    /// Audit summary: password/token values redacted to *** — the canonical
    /// shipped-log form (Android McpPolicyController.summarizeArguments);
    /// the E-test assertion "password=<redacted>" does not match shipped code
    /// (cycle 451). Each value capped at 48 chars, whole summary at 160.
    static func summarizeArguments(_ args: [(String, String)]) -> String {
        if args.isEmpty { return "(no arguments)" }
        let joined = args.map { key, value in
            let lowered = key.lowercased()
            let shown = (lowered.contains("password") || lowered.contains("token"))
                ? "***" : String(value.prefix(48))
            return "\(key)=\(shown)"
        }.joined(separator: ", ")
        return String(joined.prefix(160))
    }
}

import Foundation

// Mirror cycle 505 (macOS) — Android PR #369 "Pin
// validated IP addresses in UrlConnectionHttp to
// prevent DNS rebinding": merge 8f6955cd, feature
// 0c3739fc5d57f45308e98f9ad7516f2ad72db05a (parent
// bfc2a50d, in delta 30a0456e..44013776; 3 files:
// EndpointPolicy.kt +53/-20, Http.kt +135/-100,
// UrlConnectionHttpDnsRebindingTest.kt +242), read
// exactly via PAT (GH_LIMIT=1000000, uppercase GET).
// Rest of delta (#329/#345/#352/#363/#374) is
// outside this bounded chunk.
//
// Exact Android semantics:
//  - EndpointPolicy gains an injectable hostResolver
//    (default InetAddress.getAllByName) and an
//    internal withResolver(allowsLocal:resolver:)
//    test seam. resolveAndValidate resolves ONCE,
//    rejects empty host / loopback-or-mapped literal
//    under public-only BEFORE resolving, throws
//    UnknownHost on an empty result, validates EVERY
//    address, and returns the list to connect to.
//  - UrlConnectionHttp drops HttpURLConnection
//    entirely (it re-resolved DNS after validation:
//    the rebinding hole; the old raw-socket fallback
//    also re-resolved and used only the first
//    address). Every verb (GET/POST/PUT/DELETE/HEAD/
//    PATCH/MOVE/COPY) now goes through
//    pinnedSocketRequest with the validated list.
//  - Initial hop: resolveAndValidate once. Redirect
//    hop: validateRedirectHop returns (URI,
//    addresses) and that list is carried into the
//    next hop — exactly one lookup per hop, never a
//    transport re-resolution. Redirects: statuses
//    301/302/303/307/308 with a non-blank Location,
//    max 5 (the 6th redirect response throws "Too
//    many HTTP redirects"), blank Location is a
//    final response, cross-host (case-insensitive)
//    strips Authorization+Cookie, 303 or 301/302 on
//    POST rewrites to GET dropping body+content
//    type, 307/308 preserve method+body. Downgrade
//    and cross-origin POST rules are cycle-469's.
//  - Connect: try validated addresses IN RESOLVER
//    ORDER (no dedupe), each with the full timeout,
//    only connect IOException falls through to the
//    next; all-fail rethrows the LAST error; empty
//    list throws "No validated addresses for host";
//    cancellation is checked before each candidate
//    and after a failed connect.
//  - TLS wraps the pinned socket with peerHost =
//    original host trimmed/unbracketed (never the
//    pinned IP), HTTPS endpoint identification on.
//    Host header is that same host (IPv6 bracketed),
//    port omitted only for the scheme default
//    (80/http, 443/https; 443 on http is shown).
//  - Request head order: request line, Host,
//    Connection: close, caller headers in order
//    with caller Host/Connection/Content-Length
//    dropped case-insensitively, default
//    Content-Type application/octet-stream only
//    when a body is present and none was supplied,
//    Content-Length only when body present or
//    method is POST/PUT/PATCH (0 when bodyless).
//  - Interim 1xx (except 101) responses are skipped
//    (headers cleared, shared 64 KiB header budget);
//    101 is final. HEAD/204/304 bodies are empty
//    (pre-existing, pinned by the new test).
//
// macOS PARAMETERS (translation, never iOS/Android
// copy): URLSession cannot pin DNS and the core
// Http seam is base-owned (U-67), so — as in cycle
// 469, credited and reused for ranges/redirects —
// this shell pins the pure decisions a base
// Network-framework transport must implement:
// one-resolution-per-hop plans, fallback order,
// peer-name/Host derivation, request-head shape,
// interim/redirect outcomes, and a scripted
// simulator mirroring Android's rebinding tests.
// No ATS exemption, no sandbox/entitlement change,
// nothing touch/single-window/iOS-lifecycle; the
// plan is a value any window/menu command shares.
//
// Defects recorded, not copied: (1) caller header
// name/value, method and path reach the request
// head unsanitised — CRLF injection, now widened
// from the old fallback to every verb; here they
// are rejected. (2) EndpointPolicy.dynamic drops
// a custom resolver (keeps only allowsLocal); a
// mac dynamic policy must carry its resolver.
// (3) Per-address full timeout with no aggregate
// deadline: N addresses can take N timeouts; the
// live transport owes an overall deadline (the
// plan pins order, not the aggregate). Duplicate
// resolver addresses are retried as-is (kept).
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacDnsPinning505 {
    static let maxRedirects = MacTransportSecurity469.maxRedirects
    static let redirectStatuses = MacTransportSecurity469.redirectStatuses
    static let maxHeaderBytes = 64 * 1024

    struct Header: Equatable {
        let name: String
        let value: String
    }

    /// One hop's pinned plan: connect ONLY to
    /// `addresses`, in order; TLS peer name and Host
    /// header derive from the original host.
    struct Plan: Equatable {
        let peerHost: String
        let hostHeader: String
        let port: Int
        let isHttps: Bool
        let addresses: [String]
    }

    enum PlanResult: Equatable {
        case planned(Plan)
        case blocked(MacTransportBlock469)
    }

    static func peerHost(_ rawHost: String) -> String {
        MacTransportSecurity469.unbracket(
            rawHost.trimmingCharacters(in: .whitespaces))
    }

    static func effectivePort(explicit: Int?, isHttps: Bool) -> Int {
        explicit ?? (isHttps ? 443 : 80)
    }

    /// Android formatHostHeader, verbatim rules.
    static func formatHostHeader(
        host: String, port: Int, isHttps: Bool
    ) -> String {
        let clean = peerHost(host)
        let formatted = clean.contains(":") ? "[\(clean)]" : clean
        if (isHttps && port == 443) || (!isHttps && port == 80) {
            return formatted
        }
        return "\(formatted):\(port)"
    }

    /// Validate the ONE resolution for a hop and pin
    /// it. Reuses cycle-469 validateResolved (every
    /// address judged, literal blocked pre-resolve
    /// is the caller's ordering — see simulator).
    static func plan(
        rawHost: String, explicitPort: Int?, isHttps: Bool,
        resolved: [String], policy: MacEndpointPolicy469
    ) -> PlanResult {
        if let explicitPort, !(1...65535).contains(explicitPort) {
            return .blocked(.portOutOfRange)
        }
        if let block = MacTransportSecurity469.validateResolved(
            host: rawHost, resolved: resolved, policy: policy) {
            return .blocked(block)
        }
        let port = effectivePort(explicit: explicitPort, isHttps: isHttps)
        let peer = peerHost(rawHost)
        return .planned(Plan(
            peerHost: peer,
            hostHeader: formatHostHeader(
                host: rawHost, port: port, isHttps: isHttps),
            port: port, isHttps: isHttps, addresses: resolved))
    }

    enum Attempt: Equatable {
        case connect(address: String)
        case exhausted(lastAddress: String)
        case noValidatedAddresses(peerHost: String)
        case cancelled
    }

    /// Next connect attempt after `failedCount`
    /// connect failures, in resolver order.
    static func nextAttempt(
        plan: Plan, failedCount: Int, cancelled: Bool
    ) -> Attempt {
        if cancelled { return .cancelled }
        if plan.addresses.isEmpty {
            return .noValidatedAddresses(peerHost: plan.peerHost)
        }
        if failedCount < plan.addresses.count {
            return .connect(address: plan.addresses[failedCount])
        }
        return .exhausted(lastAddress: plan.addresses[plan.addresses.count - 1])
    }

    /// TLS SNI / endpoint identification name: the
    /// original host, never a pinned address.
    static func tlsPeerName(plan: Plan) -> String { plan.peerHost }

    static func sendsContentLength(method: String, hasBody: Bool) -> Bool {
        let upper = method.uppercased()
        return hasBody || upper == "POST" || upper == "PUT" || upper == "PATCH"
    }

    /// Request-head lines (no trailing blank line),
    /// or nil on CRLF/space injection Android allows.
    static func requestHead(
        method: String, pathAndQuery: String, plan: Plan,
        headers: [Header], hasBody: Bool, bodyCount: Int,
        contentType: String?
    ) -> [String]? {
        let upper = method.uppercased()
        func clean(_ text: String) -> Bool {
            !text.contains("\r") && !text.contains("\n")
        }
        guard !upper.isEmpty, !upper.contains(" "), clean(upper),
              clean(pathAndQuery), !pathAndQuery.contains(" "),
              headers.allSatisfy({ clean($0.name) && clean($0.value)
                  && !$0.name.contains(":") && !$0.name.contains(" ") })
        else { return nil }
        var lines = ["\(upper) \(pathAndQuery) HTTP/1.1",
                     "Host: \(plan.hostHeader)",
                     "Connection: close"]
        var hasContentType = false
        for header in headers {
            let lower = header.name.lowercased()
            if lower == "host" || lower == "connection"
                || lower == "content-length" { continue }
            if lower == "content-type" { hasContentType = true }
            lines.append("\(header.name): \(header.value)")
        }
        if hasBody && !hasContentType {
            lines.append("Content-Type: \(contentType ?? "application/octet-stream")")
        }
        if sendsContentLength(method: upper, hasBody: hasBody) {
            lines.append("Content-Length: \(hasBody ? bodyCount : 0)")
        }
        return lines
    }

    /// Interim responses skipped before the final
    /// head; 101 Switching Protocols is final.
    static func isInterim(status: Int) -> Bool {
        (100...199).contains(status) && status != 101
    }

    enum HopOutcome: Equatable {
        case redirect(status: Int, location: String)
        case final(status: Int)
    }

    static func hopOutcome(status: Int, location: String?) -> HopOutcome {
        if redirectStatuses.contains(status), let location,
           !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .redirect(status: status, location: location)
        }
        return .final(status: status)
    }

    // MARK: Scripted simulator (Android test mirror)

    struct HopScript: Equatable {
        let status: Int
        let location: String?
        /// Connect outcome per validated address.
        let connectOutcomes: [Bool]
    }

    struct SimResult: Equatable {
        var lookups: [String: Int] = [:]
        var contacted: [String] = []
        var finalStatus: Int? = nil
        var block: String? = nil
        var method: String = ""
        var headerNames: [String] = []
        var bodyDropped: Bool = false
        var hops: Int = 0
    }

    /// Pure mirror of the Android loop: resolve once
    /// per hop (resolver queues are consumed only by
    /// that one lookup; a rebinding second answer is
    /// never read), connect only to pinned
    /// addresses, carry redirect-hop addresses.
    static func simulate(
        initialUrl: String, method: String, headers: [Header],
        hasBody: Bool, policy: MacEndpointPolicy469,
        resolverQueues: [String: [[String]]], scripts: [HopScript]
    ) -> SimResult {
        _ = hasBody // body presence rides decision.dropBody
        var result = SimResult(method: method.uppercased(),
                               headerNames: headers.map { $0.name })
        var queues = resolverQueues
        var currentUrl = initialUrl
        var currentHeaders = headers
        var carried: [String]? = nil
        var redirects = 0
        var scriptIndex = 0
        while true {
            guard let parsed = MacTransportSecurity469
                .parseHttpUrl(currentUrl).value else {
                result.block = "invalidUrl"; return result
            }
            let resolved: [String]
            if let carried {
                resolved = carried
            } else {
                // Literal block precedes any lookup.
                if !policy.allowsLocal,
                   MacTransportSecurity469.isLoopbackHost(parsed.host)
                    || MacTransportSecurity469
                        .isIpv4MappedIpv6Literal(parsed.host) {
                    result.block = "nonPublicHost"; return result
                }
                result.lookups[parsed.host, default: 0] += 1
                var queue = queues[parsed.host] ?? []
                resolved = queue.isEmpty ? [] : queue.removeFirst()
                queues[parsed.host] = queue
            }
            carried = nil
            let planResult = plan(
                rawHost: parsed.host, explicitPort: parsed.port,
                isHttps: parsed.scheme == "https",
                resolved: resolved, policy: policy)
            let hopPlan: Plan
            switch planResult {
            case .blocked(let block):
                result.block = "\(block)"; return result
            case .planned(let value): hopPlan = value
            }
            guard scriptIndex < scripts.count else {
                result.block = "noScript"; return result
            }
            let script = scripts[scriptIndex]
            scriptIndex += 1
            result.hops += 1
            var connected = false
            for (index, address) in hopPlan.addresses.enumerated() {
                result.contacted.append(address)
                if index < script.connectOutcomes.count,
                   script.connectOutcomes[index] {
                    connected = true; break
                }
            }
            if !connected {
                result.block = "connectFailed"; return result
            }
            switch hopOutcome(status: script.status,
                              location: script.location) {
            case .final(let status):
                result.finalStatus = status
                result.headerNames = currentHeaders.map { $0.name }
                return result
            case .redirect(let status, let location):
                if redirects >= maxRedirects {
                    result.block = "tooManyRedirects"; return result
                }
                let decision = MacTransportSecurity469.redirectDecision(
                    method: result.method, status: status,
                    currentUrl: currentUrl, location: location,
                    redirectsSoFar: redirects, policy: policy)
                guard decision.allowed, let nextUrl = decision.nextUrl,
                      let nextParsed = MacTransportSecurity469
                        .parseHttpUrl(nextUrl).value else {
                    result.block = "\(decision.block as Any)"
                    return result
                }
                // The redirect hop's single lookup;
                // its addresses are carried, not
                // re-resolved at the top of the loop.
                if !policy.allowsLocal,
                   MacTransportSecurity469.isLoopbackHost(nextParsed.host)
                    || MacTransportSecurity469
                        .isIpv4MappedIpv6Literal(nextParsed.host) {
                    result.block = "nonPublicHost"; return result
                }
                result.lookups[nextParsed.host, default: 0] += 1
                var queue = queues[nextParsed.host] ?? []
                let nextResolved = queue.isEmpty ? [] : queue.removeFirst()
                queues[nextParsed.host] = queue
                if let block = MacTransportSecurity469.validateResolved(
                    host: nextParsed.host, resolved: nextResolved,
                    policy: policy) {
                    result.block = "\(block)"; return result
                }
                if decision.stripAuthorizationAndCookie {
                    currentHeaders = currentHeaders.filter {
                        $0.name.lowercased() != "authorization"
                            && $0.name.lowercased() != "cookie"
                    }
                }
                if decision.dropBody { result.bodyDropped = true }
                result.method = decision.nextMethod
                currentUrl = nextUrl
                carried = nextResolved
                redirects += 1
            }
        }
    }
}

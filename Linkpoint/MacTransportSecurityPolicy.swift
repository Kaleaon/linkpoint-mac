import Foundation

// MARK: - Transport SSRF / login-redirect / HTTPS policy (mirror cycle 469)
//
// macOS translation of Android PR #296 (merge
// 1cf86c091fa79ee770cbce799b2a791463962d47, 70 files
// +1665/-371; feature f6462b52): core EndpointPolicy
// (PUBLIC_ONLY default / ALLOW_LOCAL opt-in / dynamic),
// manual bounded redirects in both Http transports
// (followRedirects off, max 5, statuses 301/302/303/307/308,
// no https->http downgrade, no cross-origin POST redirect,
// Authorization/Cookie stripped cross-host, 303 and
// 301/302-on-POST rewrite to GET with body dropped),
// DNS resolve-and-validate-every-address + connect to the
// validated address (anti-rebinding), pinned Dns in OkHttp,
// HTTPS endpoint identification on the raw socket, login
// requireHttpsOrLoopback + validateLoginRedirectTarget
// (same registrable domain, code "redirect_blocked"),
// Caps seed/capability-URL filtering, Circuit/ViewerSession
// sim-address validation, OSgrid/Kitely built-ins moved to
// https, and network_security_config cleartext=false
// (debug-only loopback + 10.0.2.2 exception).
//
// macOS PARAMETERS (translation, never an Android/iOS copy):
// - No OkHttp, no network_security_config, no 10.0.2.2:
//   that is the Android emulator host alias; on macOS it is
//   just a private 10/8 address and is BLOCKED under
//   publicOnly, never treated as loopback. Loopback here is
//   exactly localhost / 127.0.0.1 / ::1 / expanded ::1.
// - Cleartext analogue is App Transport Security: Info.plist
//   carries no NSAppTransportSecurity exemption (no
//   NSAllowsArbitraryLoads), so ATS defaults stand; this
//   policy adds no exemption and is stricter than ATS.
// - URLSession cannot pin DNS the way OkHttp's Dns seam
//   can, and the core Http/login/caps/circuit seams are
//   base-owned (U-67 in flight). So this shell pins the
//   exact pure decisions (literal ranges, URL shape,
//   redirect hops, login same-site, caps filtering, grid
//   policy selection, resolved-address verdicts) and
//   live-wires the shell-owned surfaces that exist today:
//   LinkpointGrid OSgrid/Kitely login URLs (now https) and
//   MacUpdateChecker (release + asset URLs must pass
//   requireHttpsOrLoopback with loopback disallowed).
//   Resolved-address enforcement inside base transports is
//   G-469-1; a URLSession redirect delegate enforcing
//   redirectDecision per hop is G-469-2 (needs Xcode).
// - MacHttpByteCaps (cycle 455, PR #113) is credited and
//   untouched: byte caps and endpoint policy are orthogonal.
// - Desktop shape: decisions are values a menu-bar /
//   multi-window shell can surface identically in every
//   window; nothing here assumes touch, single-window, or
//   iOS lifecycle. Sandbox/entitlements unchanged.
//
// Apple proof pending (no Xcode on this VM),
// UNVERIFIED-ON-APPLE.

/// Android `EndpointPolicy`: strict by default, local only
/// by explicit opt-in (local grid / explicit local custom
/// grid / loopback test harness).
public enum MacEndpointPolicy469: Equatable {
    case publicOnly
    case allowLocal

    public var allowsLocal: Bool { self == .allowLocal }
}

/// Why a transport decision blocked. Cases carry no
/// credentials; hosts only, matching Android's messages.
public enum MacTransportBlock469: Equatable {
    case emptyHost
    case unresolvedHost(String)
    case nonPublicHost(String)
    case nonPublicAddress(String)
    case invalidUrl
    case unsupportedScheme
    case userinfoPresent
    case missingHost
    case portOutOfRange
    case httpsRequired(String)
    case emptyLocation
    case malformedLocation
    case httpsDowngrade(String)
    case crossOriginPostRedirect
    case crossDomainLoginRedirect(String)
    case localLoginTarget(String)
    case tooManyRedirects
}

public struct MacParsedHttpUrl469: Equatable {
    public let scheme: String
    public let host: String
    public let port: Int?
}

public struct MacRedirectDecision469: Equatable {
    public let block: MacTransportBlock469?
    public let nextUrl: String?
    public let nextMethod: String
    public let dropBody: Bool
    public let stripAuthorizationAndCookie: Bool
    public var allowed: Bool { block == nil }
}

public enum MacTransportSecurity469 {
    /// Both Android transports: MAX_REDIRECTS = 5.
    public static let maxRedirects = 5
    public static let redirectStatuses: Set<Int> = [301, 302, 303, 307, 308]
    /// LoginFailure code for a blocked login redirect.
    public static let loginRedirectBlockedCode = "redirect_blocked"
    /// Debug cleartext hosts, macOS form (Android debug
    /// config minus the emulator alias 10.0.2.2). Data only:
    /// no ATS exemption is added by this cycle.
    public static let debugCleartextHosts = ["127.0.0.1", "localhost"]

    // MARK: Host literals

    /// Exact loopback literals only; prefix-spoofed domains
    /// (`127.0.0.1.attacker.example`,
    /// `localhost.attacker.example`) never match.
    public static func isLoopbackHost(_ rawHost: String?) -> Bool {
        guard let rawHost else { return false }
        let host = unbracket(rawHost.trimmingCharacters(in: .whitespaces).lowercased())
        return host == "localhost" || host == "127.0.0.1"
            || host == "::1" || host == "0:0:0:0:0:0:0:1"
    }

    public static func isIpv4MappedIpv6Literal(_ rawHost: String) -> Bool {
        let host = unbracket(rawHost.trimmingCharacters(in: .whitespaces).lowercased())
        return host.hasPrefix("::ffff:")
            || host.hasPrefix("0:0:0:0:0:ffff:")
            || host.hasPrefix("0000:0000:0000:0000:0000:ffff:")
    }

    public static func isIpLiteral(_ rawHost: String) -> Bool {
        let host = unbracket(rawHost.trimmingCharacters(in: .whitespaces))
        if host.isEmpty { return false }
        if host.contains(":") { return ipv6Bytes(host) != nil }
        return ipv4Bytes(host) != nil
    }

    static func unbracket(_ host: String) -> String {
        if host.hasPrefix("[") && host.hasSuffix("]") && host.count >= 2 {
            return String(host.dropFirst().dropLast())
        }
        return host
    }

    public static func ipv4Bytes(_ rawHost: String) -> [UInt8]? {
        let parts = unbracket(rawHost).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isNumber }),
                  let value = Int(part), (0...255).contains(value) else { return nil }
            bytes.append(UInt8(value))
        }
        return bytes
    }

    public static func ipv6Bytes(_ rawHost: String) -> [UInt8]? {
        var host = unbracket(rawHost.trimmingCharacters(in: .whitespaces).lowercased())
        // Dotted tail (::ffff:127.0.0.1) -> two hex groups.
        if let lastColon = host.lastIndex(of: ":"),
           let tail = ipv4Bytes(String(host[host.index(after: lastColon)...])) {
            let hi = String(Int(tail[0]) * 256 + Int(tail[1]), radix: 16)
            let lo = String(Int(tail[2]) * 256 + Int(tail[3]), radix: 16)
            host = String(host[...lastColon]) + hi + ":" + lo
        }
        let halves = host.components(separatedBy: "::")
        guard halves.count <= 2 else { return nil }
        func groups(_ text: String) -> [UInt16]? {
            if text.isEmpty { return [] }
            var out: [UInt16] = []
            for part in text.split(separator: ":", omittingEmptySubsequences: false) {
                guard part.count >= 1, part.count <= 4,
                      let value = UInt16(part, radix: 16) else { return nil }
                out.append(value)
            }
            return out
        }
        guard let head = groups(halves[0]) else { return nil }
        var all: [UInt16]
        if halves.count == 2 {
            guard let tail = groups(halves[1]), head.count + tail.count < 8 else { return nil }
            all = head + Array(repeating: 0, count: 8 - head.count - tail.count) + tail
        } else {
            guard head.count == 8 else { return nil }
            all = head
        }
        var bytes: [UInt8] = []
        for group in all {
            bytes.append(UInt8(group >> 8))
            bytes.append(UInt8(group & 0xFF))
        }
        return bytes
    }

    // MARK: Non-public ranges (EndpointPolicy.isDisallowedPublicAddress)

    /// nil when `host` is not an IP literal (a hostname is
    /// judged by its resolved addresses, never by its name,
    /// except the exact loopback/mapped literals above).
    public static func isDisallowedPublicAddress(_ host: String) -> Bool? {
        if let b = ipv4Bytes(host) { return isDisallowedIpv4(b) }
        if host.contains(":"), let b = ipv6Bytes(host) { return isDisallowedIpv6(b) }
        return nil
    }

    static func isDisallowedIpv4(_ b: [UInt8]) -> Bool {
        guard b.count == 4 else { return true }
        let b0 = Int(b[0]); let b1 = Int(b[1])
        if b0 == 0 { return true }                       // 0.0.0.0/8
        if b0 == 10 { return true }                      // RFC 1918
        if b0 == 100 && (b1 & 0xC0) == 64 { return true } // 100.64/10 CGNAT
        if b0 == 127 { return true }                     // loopback /8
        if b0 == 169 && b1 == 254 { return true }        // link-local
        if b0 == 172 && (16...31).contains(b1) { return true }
        if b0 == 192 && b1 == 168 { return true }
        if (b0 & 0xF0) == 224 { return true }            // multicast /4
        if (b0 & 0xF0) == 240 { return true }            // reserved /4
        return false
    }

    static func isDisallowedIpv6(_ b: [UInt8]) -> Bool {
        guard b.count == 16 else { return true }
        if b[0..<15].allSatisfy({ $0 == 0 }) && (b[15] == 0 || b[15] == 1) {
            return true                                  // :: and ::1
        }
        if b[0..<10].allSatisfy({ $0 == 0 }) && b[10] == 0xFF && b[11] == 0xFF {
            return true                                  // ::ffff:0:0/96
        }
        let b0 = Int(b[0]); let b1 = Int(b[1])
        if (b0 & 0xFE) == 0xFC { return true }           // fc00::/7 ULA
        if b0 == 0xFE && (b1 & 0xC0) == 0x80 { return true } // fe80::/10
        if b0 == 0xFE && (b1 & 0xC0) == 0xC0 { return true } // fec0::/10
        if b0 == 0xFF { return true }                    // ff00::/8
        return false
    }

    /// Syntactic explicit-local test used to scope ALLOW_LOCAL
    /// strictly from a user-entered grid URL (ViewerHost).
    public static func isExplicitLocalUrl(_ rawUrl: String) -> Bool {
        guard let parsed = parseHttpUrl(rawUrl).value else { return false }
        if isLoopbackHost(parsed.host) { return true }
        guard isIpLiteral(parsed.host) else { return false }
        return isDisallowedPublicAddress(parsed.host) ?? false
    }

    // MARK: URL shape + HTTPS

    /// Strict http(s), non-blank host, no userinfo, port
    /// 1...65535 when present (EndpointPolicy.parseHttpUri).
    public static func parseHttpUrl(
        _ rawUrl: String
    ) -> (value: MacParsedHttpUrl469?, block: MacTransportBlock469?) {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return (nil, .invalidUrl) }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased() else {
            return (nil, .invalidUrl)
        }
        guard scheme == "http" || scheme == "https" else {
            return (nil, .unsupportedScheme)
        }
        if components.user != nil || components.password != nil {
            return (nil, .userinfoPresent)
        }
        guard let host = components.host, !host.isEmpty else {
            return (nil, .missingHost)
        }
        if let port = components.port, !(1...65535).contains(port) {
            return (nil, .portOutOfRange)
        }
        return (MacParsedHttpUrl469(scheme: scheme, host: host, port: components.port), nil)
    }

    /// HTTPS for every non-loopback host; cleartext only for
    /// an exact loopback literal when allowed.
    public static func requireHttpsOrLoopback(
        _ rawUrl: String, allowLoopback: Bool = true
    ) -> MacTransportBlock469? {
        let (parsed, block) = parseHttpUrl(rawUrl)
        if let block { return block }
        guard let parsed else { return .invalidUrl }
        if parsed.scheme == "https" { return nil }
        if allowLoopback && isLoopbackHost(parsed.host) { return nil }
        return .httpsRequired(parsed.host)
    }

    // MARK: Resolved-address verdict (resolveAndValidate)

    /// Every resolved address must be permitted; one bad
    /// address blocks the host (anti-rebinding: the caller
    /// connects to a validated address, G-469-1 in base).
    public static func validateResolved(
        host rawHost: String, resolved: [String],
        policy: MacEndpointPolicy469
    ) -> MacTransportBlock469? {
        let host = unbracket(rawHost.trimmingCharacters(in: .whitespaces))
        if host.isEmpty { return .emptyHost }
        if !policy.allowsLocal,
           isLoopbackHost(host) || isIpv4MappedIpv6Literal(host) {
            return .nonPublicHost(host)
        }
        if resolved.isEmpty { return .unresolvedHost(host) }
        if policy.allowsLocal { return nil }
        for address in resolved {
            if isDisallowedPublicAddress(address) ?? true {
                return .nonPublicAddress(address)
            }
        }
        return nil
    }

    /// Literal-only URL verdict (Caps filtering with
    /// allowUnresolvedHost: DNS failure defers to connect
    /// time, literal violations reject immediately).
    public static func isUrlAllowedLiteral(
        _ rawUrl: String, policy: MacEndpointPolicy469
    ) -> Bool {
        guard let parsed = parseHttpUrl(rawUrl).value else { return false }
        if policy.allowsLocal { return true }
        if isLoopbackHost(parsed.host) || isIpv4MappedIpv6Literal(parsed.host) {
            return false
        }
        if let disallowed = isDisallowedPublicAddress(parsed.host) {
            return !disallowed
        }
        return true
    }

    /// Caps.fetch: seed validated, each capability URL kept
    /// only when allowed under the active policy.
    public static func filterCapabilityUrls(
        _ caps: [String: String], policy: MacEndpointPolicy469
    ) -> [String: String] {
        caps.filter { isUrlAllowedLiteral($0.value, policy: policy) }
    }

    /// Circuit / ViewerSession sim address verdict.
    public static func circuitBlock(
        simAddress: String, policy: MacEndpointPolicy469
    ) -> MacTransportBlock469? {
        validateResolved(host: simAddress, resolved: [simAddress], policy: policy)
    }

    /// ViewerHost.endpointPolicyForGrid: the local grid, or
    /// a custom grid whose user-entered login URL is
    /// explicitly local, gets ALLOW_LOCAL; all else strict.
    public static func policyForGrid(
        key: String, isCustom: Bool, loginUrl: String
    ) -> MacEndpointPolicy469 {
        if key == "local" || (isCustom && isExplicitLocalUrl(loginUrl)) {
            return .allowLocal
        }
        return .publicOnly
    }

    // MARK: Redirect hop (validateRedirectHop + transports)

    public static func redirectDecision(
        method: String, status: Int, currentUrl: String,
        location: String, redirectsSoFar: Int,
        policy: MacEndpointPolicy469,
        resolvedTarget: [String] = []
    ) -> MacRedirectDecision469 {
        let upper = method.uppercased()
        func blocked(_ block: MacTransportBlock469) -> MacRedirectDecision469 {
            MacRedirectDecision469(
                block: block, nextUrl: nil, nextMethod: upper,
                dropBody: false, stripAuthorizationAndCookie: false)
        }
        if redirectsSoFar >= maxRedirects { return blocked(.tooManyRedirects) }
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return blocked(.emptyLocation) }
        guard let current = URL(string: currentUrl),
              let next = URL(string: trimmed, relativeTo: current)?.absoluteURL else {
            return blocked(.malformedLocation)
        }
        let nextString = next.absoluteString
        let (parsedNext, parseBlock) = parseHttpUrl(nextString)
        if let parseBlock { return blocked(parseBlock) }
        guard let parsedNext, let parsedCurrent = parseHttpUrl(currentUrl).value else {
            return blocked(.invalidUrl)
        }
        if parsedCurrent.scheme == "https" && parsedNext.scheme != "https" {
            return blocked(.httpsDowngrade(parsedNext.host))
        }
        if upper == "POST",
           parsedCurrent.scheme != parsedNext.scheme
            || parsedCurrent.host.lowercased() != parsedNext.host.lowercased() {
            return blocked(.crossOriginPostRedirect)
        }
        // Literal target judged now; resolved addresses, when
        // the caller has them, must all be permitted too.
        if !resolvedTarget.isEmpty {
            if let block = validateResolved(
                host: parsedNext.host, resolved: resolvedTarget, policy: policy) {
                return blocked(block)
            }
        } else if !isUrlAllowedLiteral(nextString, policy: policy) {
            return blocked(.nonPublicHost(parsedNext.host))
        }
        let rewriteToGet = status == 303
            || ((status == 301 || status == 302) && upper == "POST")
        return MacRedirectDecision469(
            block: nil, nextUrl: nextString,
            nextMethod: rewriteToGet ? "GET" : upper,
            dropBody: rewriteToGet,
            stripAuthorizationAndCookie:
                parsedCurrent.host.lowercased() != parsedNext.host.lowercased())
    }

    // MARK: Login redirect (validateLoginRedirectTarget)

    static let multiLabelPublicSuffixes: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "net.uk",
        "com.au", "net.au", "org.au", "edu.au", "gov.au",
        "co.nz", "org.nz", "net.nz",
        "co.jp", "or.jp", "ne.jp", "ac.jp", "go.jp",
        "com.br", "org.br", "net.br", "gov.br",
        "com.mx", "org.mx", "com.cn", "org.cn", "net.cn",
        "co.kr", "co.in", "org.in", "net.in", "co.za",
        "com.sg", "com.hk", "com.tw",
    ]

    public static func registrableDomain(_ rawHost: String) -> String {
        var host = unbracket(rawHost.trimmingCharacters(in: .whitespaces).lowercased())
        while host.hasSuffix(".") { host.removeLast() }
        if isIpLiteral(host) || !host.contains(".") { return host }
        let labels = host.split(separator: ".").map(String.init)
        if labels.count <= 2 { return host }
        let lastTwo = labels[labels.count - 2] + "." + labels[labels.count - 1]
        if multiLabelPublicSuffixes.contains(lastTwo) && labels.count >= 3 {
            return labels[labels.count - 3] + "." + lastTwo
        }
        return lastTwo
    }

    static func isLocalHostTarget(_ rawHost: String) -> Bool {
        let host = unbracket(rawHost.trimmingCharacters(in: .whitespaces).lowercased())
        if isLoopbackHost(host) { return true }
        if isIpLiteral(host) { return isDisallowedPublicAddress(host) ?? false }
        return false
    }

    /// `indeterminate` next_url / get_grid_info login
    /// override: no userinfo, no downgrade, same registrable
    /// domain, no private/loopback target unless the initial
    /// login already targeted that local host. A candidate
    /// hostname resolving (when known) to any non-public
    /// address blocks; unknown DNS defers, as on Android.
    public static func loginRedirectBlock(
        initialUrl: String, candidateUrl: String,
        resolvedCandidate: [String] = []
    ) -> MacTransportBlock469? {
        guard let initial = parseHttpUrl(initialUrl).value else { return .invalidUrl }
        guard let candidate = parseHttpUrl(candidateUrl).value else { return .invalidUrl }
        if initial.scheme == "https" && candidate.scheme != "https" {
            return .httpsDowngrade(candidate.host)
        }
        let initialHost = unbracket(initial.host.lowercased())
        let candidateHost = unbracket(candidate.host.lowercased())
        let sameSite: Bool
        if initialHost == candidateHost {
            sameSite = true
        } else if isIpLiteral(initialHost) || isIpLiteral(candidateHost) {
            sameSite = false
        } else {
            sameSite = registrableDomain(initialHost) == registrableDomain(candidateHost)
        }
        if !sameSite { return .crossDomainLoginRedirect(candidateHost) }
        if !isLocalHostTarget(initialHost) {
            if isLoopbackHost(candidateHost) || isIpv4MappedIpv6Literal(candidateHost) {
                return .localLoginTarget(candidateHost)
            }
            if isIpLiteral(candidateHost) {
                if isDisallowedPublicAddress(candidateHost) ?? true {
                    return .localLoginTarget(candidateHost)
                }
            } else if resolvedCandidate.contains(
                where: { isDisallowedPublicAddress($0) ?? true }) {
                return .localLoginTarget(candidateHost)
            }
        }
        return nil
    }
}

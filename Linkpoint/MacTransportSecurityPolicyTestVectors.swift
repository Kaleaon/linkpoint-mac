import Foundation

// Mirror cycle 469 (macOS) pinned vectors: Android PR #296
// merge 1cf86c09 — EndpointPolicy / transport redirects /
// login redirect / HTTPS rules as translated in
// MacTransportSecurityPolicy.swift, mirroring
// EndpointPolicyAndTransportSecurityTest,
// OkHttpViewerHttpSecurityTest and the LoginTest additions
// (literal ranges, spoofed loopback names, downgrade and
// cross-origin POST blocks, header stripping, method
// rewrite, same-site login rule). First Xcode run must
// execute pinnedVectors469(); UNVERIFIED-ON-APPLE.

public enum MacTransportSecurityPolicyTestVectors469 {
    public static func pinnedVectors469() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias Sec = MacTransportSecurity469

        check("constants", Sec.maxRedirects == 5
              && Sec.redirectStatuses == [301, 302, 303, 307, 308]
              && Sec.loginRedirectBlockedCode == "redirect_blocked"
              && Sec.debugCleartextHosts == ["127.0.0.1", "localhost"])

        // Exact loopback literals; spoofs and the Android
        // emulator alias never count on macOS.
        check("loopback", Sec.isLoopbackHost("localhost")
              && Sec.isLoopbackHost("127.0.0.1")
              && Sec.isLoopbackHost("[::1]")
              && Sec.isLoopbackHost("0:0:0:0:0:0:0:1")
              && !Sec.isLoopbackHost("127.0.0.1.attacker.example")
              && !Sec.isLoopbackHost("localhost.attacker.example")
              && !Sec.isLoopbackHost("10.0.2.2")
              && !Sec.isLoopbackHost(nil))

        // Non-public IPv4 ranges, boundaries included.
        let blockedV4 = ["0.0.0.0", "0.1.2.3", "10.0.0.1", "10.0.2.2",
                         "100.64.0.1", "100.127.255.1", "127.0.0.1",
                         "127.9.9.9", "169.254.1.1", "172.16.0.1",
                         "172.31.255.1", "192.168.1.1", "224.0.0.1",
                         "239.1.1.1", "240.0.0.1", "255.255.255.255"]
        check("blockedV4", blockedV4.allSatisfy {
            Sec.isDisallowedPublicAddress($0) == true })
        let publicV4 = ["1.1.1.1", "8.8.8.8", "100.63.255.1",
                        "100.128.0.1", "172.15.0.1", "172.32.0.1",
                        "192.169.0.1", "223.255.255.1"]
        check("publicV4", publicV4.allSatisfy {
            Sec.isDisallowedPublicAddress($0) == false })
        check("hostnameNotLiteral",
              Sec.isDisallowedPublicAddress("login.agni.lindenlab.com") == nil
              && !Sec.isIpLiteral("example.com")
              && Sec.isIpLiteral("192.168.0.1")
              && Sec.isIpLiteral("::1"))

        // Non-public IPv6 ranges.
        let blockedV6 = ["::", "::1", "::ffff:127.0.0.1",
                         "::ffff:7f00:1", "fc00::1", "fd12::1",
                         "fe80::1", "febf::1", "fec0::1", "ff02::1"]
        check("blockedV6", blockedV6.allSatisfy {
            Sec.isDisallowedPublicAddress($0) == true })
        check("publicV6", Sec.isDisallowedPublicAddress("2606:4700:4700::1111") == false
              && Sec.isDisallowedPublicAddress("2001:4860:4860::8888") == false)
        check("mappedLiteral", Sec.isIpv4MappedIpv6Literal("::ffff:127.0.0.1")
              && Sec.isIpv4MappedIpv6Literal("[0:0:0:0:0:ffff:7f00:1]")
              && !Sec.isIpv4MappedIpv6Literal("2606:4700::1111"))

        // URL shape: scheme, userinfo, host, port.
        check("parseOk", Sec.parseHttpUrl("https://login.osgrid.org/").value?.host
              == "login.osgrid.org")
        check("parseScheme", Sec.parseHttpUrl("ftp://example.com/").block
              == .unsupportedScheme)
        check("parseUserinfo", Sec.parseHttpUrl("https://user:pass@example.com/").block
              == .userinfoPresent)
        check("parseEmpty", Sec.parseHttpUrl("  ").block == .invalidUrl)
        check("parsePort", Sec.parseHttpUrl("https://example.com:8443/").value?.port == 8443)

        // HTTPS-or-loopback (login, grid info, splash).
        check("httpsRemote", Sec.requireHttpsOrLoopback("https://login.kitely.com/") == nil
              && Sec.requireHttpsOrLoopback("http://login.kitely.com/")
                 == .httpsRequired("login.kitely.com"))
        check("httpsLoopback", Sec.requireHttpsOrLoopback("http://127.0.0.1:9000/") == nil
              && Sec.requireHttpsOrLoopback("http://localhost:9000/") == nil
              && Sec.requireHttpsOrLoopback("http://127.0.0.1:9000/", allowLoopback: false)
                 == .httpsRequired("127.0.0.1")
              && Sec.requireHttpsOrLoopback("http://192.168.1.5:9000/")
                 == .httpsRequired("192.168.1.5"))

        // Explicit-local scoping + grid policy selection.
        check("explicitLocal", Sec.isExplicitLocalUrl("http://127.0.0.1:9000/")
              && Sec.isExplicitLocalUrl("http://192.168.1.5:9000/")
              && !Sec.isExplicitLocalUrl("https://login.agni.lindenlab.com/")
              && !Sec.isExplicitLocalUrl("https://mygrid.example.com/"))
        check("gridPolicy", Sec.policyForGrid(key: "local", isCustom: false,
                                              loginUrl: "http://127.0.0.1:19000/")
                 == .allowLocal
              && Sec.policyForGrid(key: "custom", isCustom: true,
                                   loginUrl: "http://10.0.0.5:9000/") == .allowLocal
              && Sec.policyForGrid(key: "custom", isCustom: true,
                                   loginUrl: "https://grid.example.com/") == .publicOnly
              && Sec.policyForGrid(key: "agni", isCustom: false,
                                   loginUrl: "https://login.agni.lindenlab.com/")
                 == .publicOnly)

        // Resolved-address verdict: every address must pass.
        check("resolvedPublic", Sec.validateResolved(
                host: "example.com", resolved: ["93.184.216.34"],
                policy: .publicOnly) == nil)
        check("resolvedMixed", Sec.validateResolved(
                host: "example.com", resolved: ["93.184.216.34", "10.0.0.1"],
                policy: .publicOnly) == .nonPublicAddress("10.0.0.1"))
        check("resolvedLoopbackName", Sec.validateResolved(
                host: "localhost", resolved: ["127.0.0.1"],
                policy: .publicOnly) == .nonPublicHost("localhost"))
        check("resolvedAllowLocal", Sec.validateResolved(
                host: "localhost", resolved: ["127.0.0.1"],
                policy: .allowLocal) == nil)
        check("resolvedEmpty", Sec.validateResolved(
                host: "example.com", resolved: [], policy: .publicOnly)
              == .unresolvedHost("example.com"))
        check("circuit", Sec.circuitBlock(simAddress: "192.168.1.9",
                                          policy: .publicOnly) != nil
              && Sec.circuitBlock(simAddress: "192.168.1.9",
                                  policy: .allowLocal) == nil
              && Sec.circuitBlock(simAddress: "8.8.8.8",
                                  policy: .publicOnly) == nil)

        // Caps filtering: literal violations dropped,
        // unresolved public hostnames deferred (kept).
        let caps = Sec.filterCapabilityUrls([
            "Seed": "https://sim.example.com/cap",
            "Local": "http://127.0.0.1:9000/cap",
            "Private": "https://192.168.1.1/cap",
            "Userinfo": "https://u:p@sim.example.com/cap",
            "Ftp": "ftp://sim.example.com/cap",
        ], policy: .publicOnly)
        check("capsFilter", caps == ["Seed": "https://sim.example.com/cap"])
        check("capsAllowLocal", Sec.filterCapabilityUrls(
                ["Local": "http://127.0.0.1:9000/cap"], policy: .allowLocal).count == 1)

        // Redirect hops.
        let sameHost = Sec.redirectDecision(
            method: "POST", status: 307,
            currentUrl: "https://login.example.com/cgi-bin/login.cgi",
            location: "/cgi-bin/login.cgi?next=1", redirectsSoFar: 0,
            policy: .publicOnly)
        check("redirectSameHostPost", sameHost.allowed
              && sameHost.nextMethod == "POST" && !sameHost.dropBody
              && !sameHost.stripAuthorizationAndCookie)
        check("redirectDowngrade", Sec.redirectDecision(
                method: "GET", status: 302,
                currentUrl: "https://example.com/a",
                location: "http://example.com/b", redirectsSoFar: 0,
                policy: .publicOnly).block == .httpsDowngrade("example.com"))
        check("redirectCrossOriginPost", Sec.redirectDecision(
                method: "POST", status: 307,
                currentUrl: "https://login.example.com/",
                location: "https://other.example.net/", redirectsSoFar: 0,
                policy: .publicOnly).block == .crossOriginPostRedirect)
        let crossHostGet = Sec.redirectDecision(
            method: "GET", status: 302,
            currentUrl: "https://example.com/a",
            location: "https://cdn.example.net/b", redirectsSoFar: 0,
            policy: .publicOnly)
        check("redirectCrossHostGetStrips", crossHostGet.allowed
              && crossHostGet.stripAuthorizationAndCookie)
        let rewrite303 = Sec.redirectDecision(
            method: "POST", status: 303,
            currentUrl: "https://example.com/a", location: "/b",
            redirectsSoFar: 0, policy: .publicOnly)
        check("redirect303Rewrite", rewrite303.allowed
              && rewrite303.nextMethod == "GET" && rewrite303.dropBody)
        let rewrite302 = Sec.redirectDecision(
            method: "POST", status: 302,
            currentUrl: "https://example.com/a", location: "/b",
            redirectsSoFar: 0, policy: .publicOnly)
        check("redirect302PostRewrite", rewrite302.nextMethod == "GET"
              && rewrite302.dropBody)
        check("redirectPrivateTarget", Sec.redirectDecision(
                method: "GET", status: 302,
                currentUrl: "https://example.com/a",
                location: "https://169.254.169.254/latest/meta-data",
                redirectsSoFar: 0, policy: .publicOnly).block != nil)
        check("redirectResolvedPrivate", Sec.redirectDecision(
                method: "GET", status: 302,
                currentUrl: "https://example.com/a",
                location: "https://rebind.example.net/b",
                redirectsSoFar: 0, policy: .publicOnly,
                resolvedTarget: ["127.0.0.1"]).block
              == .nonPublicAddress("127.0.0.1"))
        check("redirectBudget", Sec.redirectDecision(
                method: "GET", status: 302,
                currentUrl: "https://example.com/a", location: "/b",
                redirectsSoFar: 5, policy: .publicOnly).block
              == .tooManyRedirects)
        check("redirectEmptyLocation", Sec.redirectDecision(
                method: "GET", status: 302,
                currentUrl: "https://example.com/a", location: "  ",
                redirectsSoFar: 0, policy: .publicOnly).block == .emptyLocation)
        check("redirectUserinfo", Sec.redirectDecision(
                method: "GET", status: 302,
                currentUrl: "https://example.com/a",
                location: "https://u:p@example.com/b",
                redirectsSoFar: 0, policy: .publicOnly).block == .userinfoPresent)

        // Login redirect: same registrable domain only.
        check("loginSameSite", Sec.loginRedirectBlock(
                initialUrl: "https://login.agni.lindenlab.com/cgi-bin/login.cgi",
                candidateUrl: "https://login2.agni.lindenlab.com/cgi-bin/login.cgi")
              == nil)
        check("loginCrossDomain", Sec.loginRedirectBlock(
                initialUrl: "https://login.example.com/",
                candidateUrl: "https://login.evil.example.net/") != nil)
        check("loginDowngrade", Sec.loginRedirectBlock(
                initialUrl: "https://login.example.com/",
                candidateUrl: "http://login.example.com/") != nil)
        check("loginPrivateTarget", Sec.loginRedirectBlock(
                initialUrl: "https://login.example.com/",
                candidateUrl: "https://127.0.0.1/") != nil)
        check("loginLocalInitial", Sec.loginRedirectBlock(
                initialUrl: "http://127.0.0.1:9000/",
                candidateUrl: "http://127.0.0.1:9001/") == nil)
        check("loginResolvedPrivate", Sec.loginRedirectBlock(
                initialUrl: "https://login.example.com/",
                candidateUrl: "https://login.example.com/next",
                resolvedCandidate: ["10.1.2.3"]) != nil)
        check("registrable", Sec.registrableDomain("login.agni.lindenlab.com")
              == "lindenlab.com"
              && Sec.registrableDomain("a.b.example.co.uk") == "example.co.uk"
              && Sec.registrableDomain("example.com") == "example.com"
              && Sec.registrableDomain("127.0.0.1") == "127.0.0.1")

        // Live-wired built-ins + update surface.
        check("builtInHttps", LinkpointGrid.osgrid.loginUrl
              == "https://login.osgrid.org/"
              && LinkpointGrid.kitely.loginUrl == "https://login.kitely.com/"
              && Sec.requireHttpsOrLoopback(LinkpointGrid.agni.loginUrl) == nil
              && Sec.requireHttpsOrLoopback(LinkpointGrid.localOpenSim.loginUrl)
                 == nil)
        check("updateHttps", Sec.requireHttpsOrLoopback(
                MacUpdateInstaller.latestReleaseURL, allowLoopback: false) == nil)

        return failures
    }
}

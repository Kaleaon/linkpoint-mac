import Foundation

// Mirror cycle 505 (macOS): Android PR #369 DNS-
// rebinding pinning. Vectors mirror Android's
// UrlConnectionHttpDnsRebindingTest scenarios
// (rebind public->loopback, one lookup per hop,
// cross-host secret strip + POST->GET, multi-homed
// fallback, Host formatting, empty-body statuses,
// redirect cap) as pure decisions, plus request-
// head shape and the CRLF guard Android lacks.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacDnsPinning505TestVectors {
    static func pinnedVectors505() -> [String: Bool] {
        typealias P = MacDnsPinning505
        var out: [String: Bool] = [:]
        let auth = [P.Header(name: "Authorization", value: "Bearer x"),
                    P.Header(name: "Cookie", value: "sid=abc")]

        // Rebinding: first answer 192.0.2.1 (TEST-NET-1,
        // public) is pinned; the loopback second
        // answer is never looked up or contacted.
        let rebind = P.simulate(
            initialUrl: "http://rebind.example.invalid:18777/probe",
            method: "GET", headers: [], hasBody: false,
            policy: .publicOnly,
            resolverQueues: ["rebind.example.invalid":
                [["192.0.2.1"], ["127.0.0.1"]]],
            scripts: [P.HopScript(status: 200, location: nil,
                                  connectOutcomes: [false])])
        out["rebindResolvesOnce"] =
            rebind.lookups["rebind.example.invalid"] == 1
        out["rebindNeverContactsLoopback"] =
            rebind.contacted == ["192.0.2.1"]
            && rebind.block == "connectFailed"

        // One bad address in the single resolution
        // blocks the whole host before any connect.
        let mixed = P.simulate(
            initialUrl: "https://mixed.example.invalid/",
            method: "GET", headers: [], hasBody: false,
            policy: .publicOnly,
            resolverQueues: ["mixed.example.invalid":
                [["192.0.2.1", "127.0.0.1"]]],
            scripts: [P.HopScript(status: 200, location: nil,
                                  connectOutcomes: [true, true])])
        out["mixedResolutionBlocked"] =
            mixed.contacted.isEmpty && mixed.finalStatus == nil
        // Empty resolution is unresolved, not a connect.
        out["emptyResolutionBlocked"] = P.plan(
            rawHost: "gone.example.invalid", explicitPort: nil,
            isHttps: true, resolved: [], policy: .publicOnly)
            == .blocked(.unresolvedHost("gone.example.invalid"))
        // Loopback literal under public-only: blocked
        // with NO lookup at all.
        let literal = P.simulate(
            initialUrl: "http://127.0.0.1:18777/",
            method: "GET", headers: [], hasBody: false,
            policy: .publicOnly,
            resolverQueues: ["127.0.0.1": [["127.0.0.1"]]],
            scripts: [P.HopScript(status: 200, location: nil,
                                  connectOutcomes: [true])])
        out["loopbackLiteralNoLookup"] =
            literal.lookups.isEmpty && literal.contacted.isEmpty

        // Cross-host 302: one lookup per hop, secrets
        // stripped, second answers never read.
        let cross = P.simulate(
            initialUrl: "http://hop1.example.invalid:18777/start-get",
            method: "GET", headers: auth, hasBody: false,
            policy: .allowLocal,
            resolverQueues: [
                "hop1.example.invalid": [["127.0.0.1"], ["192.0.2.99"]],
                "hop2.example.invalid": [["127.0.0.1"], ["192.0.2.99"]]],
            scripts: [
                P.HopScript(status: 302,
                            location: "http://hop2.example.invalid:18777/final",
                            connectOutcomes: [true]),
                P.HopScript(status: 200, location: nil,
                            connectOutcomes: [true])])
        out["crossHostOneLookupPerHop"] =
            cross.lookups["hop1.example.invalid"] == 1
            && cross.lookups["hop2.example.invalid"] == 1
            && cross.finalStatus == 200 && cross.hops == 2
        out["crossHostStripsSecrets"] = cross.headerNames.isEmpty

        // Same-host 302 POST -> GET, body dropped,
        // still one lookup per hop (2 total).
        let post = P.simulate(
            initialUrl: "http://hop1.example.invalid:18777/start-post",
            method: "POST", headers: auth, hasBody: true,
            policy: .allowLocal,
            resolverQueues: ["hop1.example.invalid":
                [["127.0.0.1"], ["127.0.0.1"], ["192.0.2.99"]]],
            scripts: [
                P.HopScript(status: 302, location: "/final",
                            connectOutcomes: [true]),
                P.HopScript(status: 200, location: nil,
                            connectOutcomes: [true])])
        out["sameHostPostToGet"] =
            post.method == "GET" && post.bodyDropped
            && post.finalStatus == 200
        out["sameHostKeepsSecrets"] =
            post.headerNames == ["Authorization", "Cookie"]
        out["sameHostLookupPerHop"] =
            post.lookups["hop1.example.invalid"] == 2
        // 307 preserves method and body.
        let keep = P.simulate(
            initialUrl: "http://hop1.example.invalid:18777/start-post",
            method: "POST", headers: [], hasBody: true,
            policy: .allowLocal,
            resolverQueues: ["hop1.example.invalid":
                [["127.0.0.1"], ["127.0.0.1"]]],
            scripts: [
                P.HopScript(status: 307, location: "/final",
                            connectOutcomes: [true]),
                P.HopScript(status: 200, location: nil,
                            connectOutcomes: [true])])
        out["redirect307Preserves"] =
            keep.method == "POST" && !keep.bodyDropped

        // Multi-homed fallback in resolver order,
        // no re-query; duplicates kept as Android.
        let multi = P.simulate(
            initialUrl: "http://multi.example.invalid:18777/multi",
            method: "GET", headers: [], hasBody: false,
            policy: .allowLocal,
            resolverQueues: ["multi.example.invalid":
                [["192.0.2.1", "127.0.0.1"]]],
            scripts: [P.HopScript(status: 200, location: nil,
                                  connectOutcomes: [false, true])])
        out["multiHomedFallback"] =
            multi.contacted == ["192.0.2.1", "127.0.0.1"]
            && multi.lookups["multi.example.invalid"] == 1
            && multi.finalStatus == 200
        if case .planned(let dupPlan) = P.plan(
            rawHost: "dup.example.invalid", explicitPort: nil,
            isHttps: false, resolved: ["192.0.2.1", "192.0.2.1"],
            policy: .publicOnly) {
            out["duplicateAddressesKept"] =
                dupPlan.addresses == ["192.0.2.1", "192.0.2.1"]
                && P.nextAttempt(plan: dupPlan, failedCount: 1,
                                 cancelled: false)
                    == .connect(address: "192.0.2.1")
                && P.nextAttempt(plan: dupPlan, failedCount: 2,
                                 cancelled: false)
                    == .exhausted(lastAddress: "192.0.2.1")
                && P.nextAttempt(plan: dupPlan, failedCount: 0,
                                 cancelled: true) == .cancelled
        } else { out["duplicateAddressesKept"] = false }

        // Redirect cap: 5 followed, 6th response throws.
        let loopScripts = Array(repeating: P.HopScript(
            status: 302, location: "/loop",
            connectOutcomes: [true]), count: 8)
        let loop = P.simulate(
            initialUrl: "http://127.0.0.1:18777/loop",
            method: "GET", headers: [], hasBody: false,
            policy: .allowLocal,
            resolverQueues: ["127.0.0.1":
                Array(repeating: ["127.0.0.1"], count: 8)],
            scripts: loopScripts)
        out["redirectCapFive"] =
            loop.block == "tooManyRedirects" && loop.hops == 6
        // Blank Location and non-redirect statuses are final.
        out["blankLocationFinal"] =
            P.hopOutcome(status: 302, location: "  ")
                == .final(status: 302)
            && P.hopOutcome(status: 200, location: "/x")
                == .final(status: 200)
            && P.hopOutcome(status: 308, location: "/x")
                == .redirect(status: 308, location: "/x")
        // Interim 1xx skipped except 101.
        out["interimSkipped"] =
            P.isInterim(status: 100) && P.isInterim(status: 103)
            && !P.isInterim(status: 101) && !P.isInterim(status: 200)

        // Host header formatting (Android test verbatim).
        out["hostHeader"] =
            P.formatHostHeader(host: "example.org", port: 80,
                               isHttps: false) == "example.org"
            && P.formatHostHeader(host: "example.org", port: 443,
                                  isHttps: true) == "example.org"
            && P.formatHostHeader(host: "example.org", port: 8080,
                                  isHttps: false) == "example.org:8080"
            && P.formatHostHeader(host: "example.org", port: 443,
                                  isHttps: false) == "example.org:443"
            && P.formatHostHeader(host: "[::1]", port: 80,
                                  isHttps: false) == "[::1]"
            && P.formatHostHeader(host: "::1", port: 443,
                                  isHttps: true) == "[::1]"
            && P.formatHostHeader(host: "[::1]", port: 8443,
                                  isHttps: true) == "[::1]:8443"
        out["effectivePort"] =
            P.effectivePort(explicit: nil, isHttps: true) == 443
            && P.effectivePort(explicit: nil, isHttps: false) == 80
            && P.effectivePort(explicit: 18777, isHttps: true) == 18777
        out["portOutOfRange"] = P.plan(
            rawHost: "example.org", explicitPort: 70000,
            isHttps: true, resolved: ["192.0.2.1"],
            policy: .publicOnly) == .blocked(.portOutOfRange)

        // TLS peer name is the host, never the pinned IP.
        if case .planned(let tlsPlan) = P.plan(
            rawHost: "grid.example.org", explicitPort: nil,
            isHttps: true, resolved: ["192.0.2.1"],
            policy: .publicOnly) {
            out["tlsPeerIsHost"] =
                P.tlsPeerName(plan: tlsPlan) == "grid.example.org"
                && tlsPlan.hostHeader == "grid.example.org"
                && tlsPlan.port == 443
        } else { out["tlsPeerIsHost"] = false }

        // Request head: order, caller Host/Connection/
        // Content-Length dropped, defaults applied.
        if case .planned(let headPlan) = P.plan(
            rawHost: "hop2.example.invalid", explicitPort: 18777,
            isHttps: false, resolved: ["127.0.0.1"],
            policy: .allowLocal) {
            let head = P.requestHead(
                method: "post", pathAndQuery: "/final?x=1",
                plan: headPlan,
                headers: [P.Header(name: "Host", value: "evil"),
                          P.Header(name: "connection", value: "keep-alive"),
                          P.Header(name: "Content-Length", value: "999"),
                          P.Header(name: "X-Test", value: "1")],
                hasBody: true, bodyCount: 7, contentType: nil)
            out["requestHeadShape"] = head == [
                "POST /final?x=1 HTTP/1.1",
                "Host: hop2.example.invalid:18777",
                "Connection: close",
                "X-Test: 1",
                "Content-Type: application/octet-stream",
                "Content-Length: 7"]
            let getHead = P.requestHead(
                method: "GET", pathAndQuery: "/", plan: headPlan,
                headers: [], hasBody: false, bodyCount: 0,
                contentType: nil)
            out["getHeadNoContentLength"] =
                getHead?.contains(where: {
                    $0.hasPrefix("Content-Length") }) == false
            let patchHead = P.requestHead(
                method: "PATCH", pathAndQuery: "/", plan: headPlan,
                headers: [P.Header(name: "Content-Type",
                                   value: "text/plain")],
                hasBody: false, bodyCount: 0, contentType: nil)
            out["patchBodylessContentLengthZero"] =
                patchHead?.last == "Content-Length: 0"
            // CRLF injection rejected (Android defect).
            out["crlfRejected"] =
                P.requestHead(
                    method: "GET", pathAndQuery: "/", plan: headPlan,
                    headers: [P.Header(name: "X-A",
                                       value: "1\r\nInjected: 2")],
                    hasBody: false, bodyCount: 0,
                    contentType: nil) == nil
                && P.requestHead(
                    method: "GET\r\nX: 1", pathAndQuery: "/",
                    plan: headPlan, headers: [], hasBody: false,
                    bodyCount: 0, contentType: nil) == nil
        } else {
            out["requestHeadShape"] = false
        }
        return out
    }
}

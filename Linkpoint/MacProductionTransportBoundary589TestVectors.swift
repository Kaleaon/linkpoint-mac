// Golden checks for mirror cycle 589 (Android PR #756
// test-transport relocation, owed macOS leg). Pure
// data + self-check; mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacProductionTransportBoundary589TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacProductionTransportBoundary589
        func decl(
            _ name: String,
            _ kind: MacTransportKind589,
            _ target: MacTransportTarget589
        ) -> MacTransportDeclaration589 {
            MacTransportDeclaration589(
                name: name, kind: kind, target: target)
        }

        // Live transports allowed in the app target.
        for (name, kind) in [
            ("UrlSessionHttp", MacTransportKind589.liveHttpStack),
            ("HttpAisTransport", .liveAisBridge),
            ("CachingHttp", .cachingWrapper),
        ] {
            check(
                P.decision(for: decl(name, kind, .app)).isAllowed,
                "live-\(name)")
        }
        // Doubles/legacy forbidden in the app target,
        // any build configuration.
        for (name, kind) in [
            ("FakeAisTransport", MacTransportKind589.fakeAis),
            ("MockHttp", .mockHttp),
            ("LegacyRawSocketHttp", .legacyRawSocketHttp),
        ] {
            check(
                !P.decision(for: decl(name, kind, .app)).isAllowed,
                "app-double-\(name)")
        }
        // Doubles allowed in tests with honest names.
        check(
            P.decision(
                for: decl("FakeAisTransport", .fakeAis, .tests)
            ).isAllowed, "tests-fake")
        check(
            P.decision(for: decl("StubHttp", .mockHttp, .tests))
                .isAllowed, "tests-stub")
        // The Android defect: a closure double wearing a
        // live stack's name.
        check(
            !P.decision(
                for: decl("OkHttpAisTransport", .fakeAis, .tests)
            ).isAllowed, "fake-live-name-okhttp")
        check(
            !P.decision(
                for: decl(
                    "UrlSessionAisTransport", .fakeAis, .tests)
            ).isAllowed, "fake-live-name-urlsession")
        // Production type with a double name, empty name.
        check(
            !P.decision(
                for: decl("FakeHttp", .liveHttpStack, .app)
            ).isAllowed, "prod-double-name")
        check(
            !P.decision(
                for: decl("  ", .liveHttpStack, .app)).isAllowed,
            "empty-name")

        // Single app-global production stack: extra
        // windows never justify a second stack.
        let ok = [
            decl("UrlSessionHttp", .liveHttpStack, .app),
            decl("HttpAisTransport", .liveAisBridge, .app),
            decl("CachingHttp", .cachingWrapper, .app),
            decl("FakeAisTransport", .fakeAis, .tests),
        ]
        check(P.violations(in: ok) == [], "manifest-clean")
        let twoStacks = ok + [
            decl("LegacyRawSocketHttp", .legacyRawSocketHttp, .app)
        ]
        check(
            P.violations(in: twoStacks).contains {
                $0.contains("exactly one production stack")
            }, "manifest-two-stacks")

        // Violations deterministic and sorted.
        let manifest = [
            decl("MockHttp", .mockHttp, .app),
            decl("FakeAisTransport", .fakeAis, .app),
        ]
        let first = P.violations(in: manifest)
        let second = P.violations(in: Array(manifest.reversed()))
        check(first == second, "violations-deterministic")
        check(first == first.sorted(), "violations-sorted")
        check(first.count == 2, "violations-count")

        // Endpoint-policy subjects are live only.
        for kind in MacTransportKind589.allCases {
            check(
                P.isEndpointPolicySubject(kind) == kind.isLive,
                "subject-\(kind.rawValue)")
        }

        // Shared AIS status mapping.
        check(
            P.aisOutcome(status: 200, headers: [:])
                == .success(status: 200), "ais-200")
        check(
            P.aisOutcome(status: 204, headers: [:])
                == .success(status: 204), "ais-204")
        check(
            P.aisOutcome(status: 405, headers: [:])
                == .capabilityUnavailable(status: 405), "ais-405")
        check(
            P.aisOutcome(status: 501, headers: [:])
                == .capabilityUnavailable(status: 501), "ais-501")
        check(
            P.aisOutcome(status: 404, headers: [:])
                == .httpError(status: 404, retryAfterSeconds: nil),
            "ais-404")
        check(
            P.aisOutcome(
                status: 429, headers: ["Retry-After": "30"])
                == .httpError(status: 429, retryAfterSeconds: 30),
            "ais-429")

        // Retry-After parsing bounds.
        check(
            P.retryAfterSeconds(headers: ["retry-after": " 5 "])
                == 5, "retry-5")
        check(
            P.retryAfterSeconds(
                headers: ["RETRY-AFTER": "99999999"])
                == P.maxRetryAfterSeconds, "retry-clamp")
        check(P.retryAfterSeconds(headers: [:]) == nil, "retry-none")
        check(
            P.retryAfterSeconds(headers: ["Retry-After": "-3"])
                == nil, "retry-negative")
        check(
            P.retryAfterSeconds(headers: [
                "Retry-After": "Wed, 21 Oct 2026 07:28:00 GMT"
            ]) == nil, "retry-date")
        check(
            P.retryAfterSeconds(headers: ["Retry-After": "soon"])
                == nil, "retry-garbage")

        // macOS production plan constants: 28 pt pointer
        // target (not iOS 44 pt), menu-bar retry, stack
        // shared across windows, sandbox entitlements
        // already claimed and none added, no ATS
        // exemption.
        check(P.productionStackName == "URLSession", "plan-stack")
        check(P.stackSharedAcrossWindows, "plan-shared")
        check(P.requiresAppTransportSecurity, "plan-ats")
        check(!P.claimsAtsExemption, "plan-no-ats-exemption")
        check(!P.boundaryAddsEntitlements, "plan-no-new-ent")
        check(
            P.sandboxNetworkClientEntitlement
                == "com.apple.security.network.client",
            "plan-ent-client")
        check(
            P.sandboxNetworkServerEntitlement
                == "com.apple.security.network.server",
            "plan-ent-server")
        check(P.retryPointerTargetPt == 28, "plan-28pt")
        check(P.retryMenuShortcut == "Cmd-R", "plan-cmd-r")
        check(P.aisTimeoutSeconds == 30, "plan-ais-30s")

        return failed
    }
}

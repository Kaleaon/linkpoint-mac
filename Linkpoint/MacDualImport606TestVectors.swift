// Golden checks for mirror cycle 606 (Apple
// 5ffabfca dual-import header fix). Pure data +
// self-check; mirrored by the python replica run
// at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacDualImport606TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias D = MacDualImport606

        let dual = D.canonicalHeader + "\nimport XCTest\n"
        let bareApp = "@testable import Linkpoint\n"
        let bareCore = "@testable import LinkpointCore\n"
        let plain = "import Foundation\n\nenum X {}\n"

        // The Apple defect, in both hosts.
        check(D.verdict(source: bareApp,
                        context: .swiftPMCoreTests)
              == .bareAppImportBreaksCore,
              "bare-app-breaks-core")
        check(D.verdict(source: bareCore,
                        context: .xcodeTestHost)
              == .bareCoreImportBreaksApp,
              "bare-core-breaks-app")
        // Compiles-here bare forms still rejected.
        check(D.verdict(source: bareApp,
                        context: .xcodeTestHost)
              == .bareImportNotPortable,
              "bare-app-not-portable")
        check(D.verdict(source: bareCore,
                        context: .swiftPMCoreTests)
              == .bareImportNotPortable,
              "bare-core-not-portable")
        // The fix: verbatim dual header, both hosts.
        check(D.verdict(source: dual,
                        context: .swiftPMCoreTests) == .ok,
              "dual-ok-core")
        check(D.verdict(source: dual,
                        context: .xcodeTestHost) == .ok,
              "dual-ok-xcode")
        // Reformatted dual header is drift, not ok.
        let drifted = "#if canImport(LinkpointCore)\n"
            + "@testable import LinkpointCore\n#endif\n"
        check(D.verdict(source: drifted,
                        context: .swiftPMCoreTests)
              == .headerNotVerbatim, "drifted-header")
        // No import at all in a test file.
        check(D.verdict(source: plain,
                        context: .swiftPMCoreTests)
              == .missingImport, "missing-import")
        // macOS today: in-app vectors, no import.
        check(D.verdict(source: plain,
                        context: .inAppVectors) == .ok,
              "inapp-plain-ok")
        check(D.verdict(source: bareApp,
                        context: .inAppVectors)
              == .selfImport, "inapp-self-import")
        check(D.verdict(source: dual,
                        context: .inAppVectors)
              == .selfImport, "inapp-dual-self-import")
        check(D.verdict(source: plain,
                        context: .appSource) == .ok,
              "app-plain-ok")

        // Path classification.
        check(D.context(forPath:
              "LinkpointTests/EffectsBudgetPolicyTests.swift")
              == .swiftPMCoreTests, "path-tests")
        check(D.context(forPath:
              "Linkpoint/MacEffectsBudget598TestVectors.swift")
              == .inAppVectors, "path-vectors")
        check(D.context(forPath: "Linkpoint/App.swift")
              == .appSource, "path-app")

        // Audit ratchet: the three Apple files as
        // they were pre-fix all flag; post-fix clean.
        let preFix = [
            "LinkpointTests/EffectsBudgetPolicyTests.swift",
            "LinkpointTests/CanonicalCatalogOrderPolicyTests.swift",
            "LinkpointTests/SourceScrapingRatchetPolicyTests.swift",
        ].map { (path: $0, source: bareApp) }
        let flagged = D.audit(files: preFix)
        check(flagged.count == 3
              && flagged.allSatisfy {
                  $0.verdict == .bareAppImportBreaksCore
              }, "audit-prefix-three")
        let postFix = preFix.map {
            (path: $0.path, source: dual)
        }
        check(D.audit(files: postFix).isEmpty,
              "audit-postfix-clean")
        // Mixed mac tree: vectors clean, one stray
        // self-import flags alone, order preserved.
        let mixed = D.audit(files: [
            (path: "Linkpoint/MacA1TestVectors.swift",
             source: plain),
            (path: "Linkpoint/MacB2TestVectors.swift",
             source: bareApp),
            (path: "Linkpoint/App.swift", source: plain),
        ])
        check(mixed.count == 1
              && mixed[0].path
                  == "Linkpoint/MacB2TestVectors.swift"
              && mixed[0].verdict == .selfImport,
              "audit-mixed")

        // Host plan: policy tests windowless; UI
        // tests key window + menu bar; sandbox
        // inherited, no extra entitlements either way.
        let unit = D.hostPlan(uiTest: false)
        check(!unit.needsKeyWindow && !unit.needsMenuBar
              && unit.inheritsAppSandbox
              && unit.extraEntitlements.isEmpty,
              "host-unit")
        let ui = D.hostPlan(uiTest: true)
        check(ui.needsKeyWindow && ui.needsMenuBar
              && ui.inheritsAppSandbox
              && ui.extraEntitlements.isEmpty,
              "host-ui")

        return failed
    }
}

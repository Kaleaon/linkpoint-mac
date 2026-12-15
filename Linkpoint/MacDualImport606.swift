import Foundation

// Mirror cycle 606 (macOS): Apple landing 5ffabfca
// (parent 887d1fcf) "Fix bare @testable import
// Linkpoint in 3 policy tests (dual-import header)".
// EffectsBudgetPolicyTests (c598),
// CanonicalCatalogOrderPolicyTests (c599) and
// SourceScrapingRatchetPolicyTests (c603) used a
// bare `@testable import Linkpoint`, which fails the
// SwiftPM LinkpointCore test step with "no such
// module Linkpoint" (same class as s1273). The fix
// replaces it with the established
// `#if canImport(LinkpointCore)` dual-import header
// verbatim in all three files (+5/-1 each).
//
// macOS translation, never an iOS copy:
// - This repo has NO LinkpointTests target and NO
//   Package.swift today (verified on remote tree
//   0c062204): its golden checks are in-app
//   Linkpoint/*TestVectors.swift compiled into the
//   app module itself. There is no bare-import file
//   to patch here, and inventing a test target to
//   patch would fake the milestone.
// - What mirrors is the CONTRACT, in macOS terms:
//   (1) any future macOS test file that can be
//   compiled by both the Xcode app test host
//   (module Linkpoint) and a SwiftPM core package
//   (module LinkpointCore) must carry the dual
//   header verbatim — a bare import of either name
//   is a defect in the other context;
//   (2) in-app vector files must carry NO @testable
//   import at all: they are already inside module
//   Linkpoint, so importing it is at best noise and
//   breaks the moment the file moves to a package;
//   (3) the audit below is the ratchet: it classifies
//   a source by path and rejects every bare form,
//   so the c598/c599/c603 class cannot land here
//   when a macOS test target does arrive.
// - macOS parameters: unit/policy tests are
//   logic-only and need no window, key-window, or
//   menu-bar activation; mouse/keyboard UI tests are
//   a separate class that does. The test runner
//   inherits the app sandbox — the import header
//   grants no entitlement and needs none. Multi-
//   window state is never a test-host precondition
//   for a policy test.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacDualImport606 {
    /// The canonical header, verbatim from Apple
    /// 5ffabfca. Byte-for-byte; do not reformat.
    static let canonicalHeader = """
        #if canImport(LinkpointCore)
            @testable import LinkpointCore
        #else
            @testable import Linkpoint
        #endif
        """

    static let bareAppImport = "@testable import Linkpoint"
    static let bareCoreImport =
        "@testable import LinkpointCore"

    /// Where a Swift source is compiled.
    enum Context: Equatable {
        /// In-app golden vectors: same module as the
        /// code under check (this repo today).
        case inAppVectors
        /// Xcode test target hosted by the macOS app
        /// (module Linkpoint).
        case xcodeTestHost
        /// SwiftPM core package tests
        /// (module LinkpointCore).
        case swiftPMCoreTests
        /// Ordinary app source.
        case appSource
    }

    enum Verdict: Equatable {
        case ok
        /// Bare app import where LinkpointCore is the
        /// module: "no such module Linkpoint".
        case bareAppImportBreaksCore
        /// Bare core import where the app module is
        /// the only one present.
        case bareCoreImportBreaksApp
        /// Bare import that happens to compile here
        /// but breaks in the sibling context; the
        /// Apple fix rejects it for uniformity.
        case bareImportNotPortable
        /// @testable import inside the module itself.
        case selfImport
        /// Test file with no import of the module
        /// under test at all.
        case missingImport
        /// Dual header present but not verbatim
        /// (reformatted / partial): drift risk.
        case headerNotVerbatim
    }

    /// Path decides context, mirroring this repo's
    /// layout. Unknown paths are app source.
    static func context(forPath path: String) -> Context {
        if path.hasPrefix("LinkpointTests/")
            || path.contains("/LinkpointTests/") {
            // A macOS test file may be built by either
            // host; classify by the stricter core
            // context so a bare app import is caught.
            return .swiftPMCoreTests
        }
        if path.hasPrefix("Linkpoint/")
            && path.hasSuffix("TestVectors.swift") {
            return .inAppVectors
        }
        return .appSource
    }

    private static func hasLine(_ source: String,
                                _ line: String) -> Bool {
        source.split(separator: "\n").contains {
            $0.trimmingCharacters(in: .whitespaces) == line
        }
    }

    /// Classify one source. The dual header is the
    /// only acceptable import form in any test
    /// context; in-app vectors and app source must
    /// have none.
    static func verdict(source: String,
                        context: Context) -> Verdict {
        let dual = source.contains(canonicalHeader)
        let mentionsDual = source.contains(
            "canImport(LinkpointCore)")
        let bareApp = hasLine(source, bareAppImport)
        let bareCore = hasLine(source, bareCoreImport)
        switch context {
        case .inAppVectors, .appSource:
            if dual || mentionsDual || bareApp || bareCore {
                return .selfImport
            }
            return .ok
        case .xcodeTestHost, .swiftPMCoreTests:
            if dual { return .ok }
            if mentionsDual { return .headerNotVerbatim }
            if bareApp {
                return context == .swiftPMCoreTests
                    ? .bareAppImportBreaksCore
                    : .bareImportNotPortable
            }
            if bareCore {
                return context == .xcodeTestHost
                    ? .bareCoreImportBreaksApp
                    : .bareImportNotPortable
            }
            return .missingImport
        }
    }

    struct Violation: Equatable {
        var path: String
        var verdict: Verdict
    }

    /// The ratchet: every file that is not `.ok`,
    /// in input order. Empty means the tree is
    /// clean under the 5ffabfca contract.
    static func audit(
        files: [(path: String, source: String)]
    ) -> [Violation] {
        files.compactMap { file in
            let v = verdict(source: file.source,
                            context: context(forPath: file.path))
            return v == .ok
                ? nil
                : Violation(path: file.path, verdict: v)
        }
    }

    /// macOS test-host plan. Policy/unit tests never
    /// require a window or the menu bar; only
    /// mouse/keyboard UI tests do, and they run
    /// against a key window in the sandboxed app.
    struct HostPlan: Equatable {
        var needsKeyWindow: Bool
        var needsMenuBar: Bool
        var inheritsAppSandbox: Bool
        var extraEntitlements: [String]
    }

    static func hostPlan(uiTest: Bool) -> HostPlan {
        HostPlan(needsKeyWindow: uiTest,
                 needsMenuBar: uiTest,
                 inheritsAppSandbox: true,
                 extraEntitlements: [])
    }
}

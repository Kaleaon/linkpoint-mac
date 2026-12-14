// Mirror cycle 572 (macOS) test vectors for
// MacLocalizedContext572. Pure checks, no XCTest dependency;
// runAll() returns the names of any failing vectors.

import Foundation

public enum MacLocalizedContext572TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias L = MacLocalizedContext572

        // Canonicalization.
        check("canon-region",
              L.canonicalTag("en-us") == "en-US")
        check("canon-script-region",
              L.canonicalTag("zh-hans-cn") == "zh-Hans-CN")
        check("canon-pt-br",
              L.canonicalTag("PT-br") == "pt-BR")
        check("canon-numeric-region",
              L.canonicalTag("es-419") == "es-419")
        check("canon-plain", L.canonicalTag("JA") == "ja")
        check("canon-invalid-primary",
              L.canonicalTag("e-US") == nil)
        check("canon-invalid-empty-subtag",
              L.canonicalTag("en--US") == nil)
        check("canon-invalid-chars",
              L.canonicalTag("en-U$") == nil)
        check("canon-invalid-long-subtag",
              L.canonicalTag("en-abcdefghi") == nil)

        // Normalization: trim, dedupe, drop invalid (counted).
        let n = L.normalize(" en-us , EN-US, fr, bogus!, de-DE ")
        check("norm-tags", n.tags == ["en-US", "fr", "de-DE"])
        check("norm-dropped", n.droppedInvalid == 1)
        check("norm-joined", n.joined == "en-US,fr,de-DE")
        check("norm-nil", L.normalize(nil).isEmpty)
        check("norm-blank", L.normalize(" , ,").isEmpty)

        // Resolution ladder.
        var r = L.resolve(systemPerAppTags: "ja",
                          storedTags: "fr",
                          bundlePreferredTags: "de",
                          systemDefaultTag: "en-US")
        check("ladder-system-per-app",
              r.source == .systemPerApp && r.primaryTag == "ja")
        r = L.resolve(systemPerAppTags: "",
                      storedTags: "fr-CA",
                      bundlePreferredTags: "de",
                      systemDefaultTag: "en-US")
        check("ladder-stored",
              r.source == .storedInApp
                  && r.primaryTag == "fr-CA")
        r = L.resolve(systemPerAppTags: "bogus!",
                      storedTags: nil,
                      bundlePreferredTags: "de",
                      systemDefaultTag: "en-US")
        check("ladder-invalid-falls-through",
              r.source == .bundlePreferred)
        r = L.resolve(systemPerAppTags: nil, storedTags: nil,
                      bundlePreferredTags: nil,
                      systemDefaultTag: "en-gb")
        check("ladder-default",
              r.source == .systemDefault
                  && r.primaryTag == "en-GB")
        r = L.resolve(systemPerAppTags: nil, storedTags: "",
                      bundlePreferredTags: " ,",
                      systemDefaultTag: nil)
        check("ladder-und",
              r.source == .undetermined
                  && r.primaryTag == "und")

        // Change planning.
        var p = L.planChange(currentStoredTags: "en-US",
                             requestedTags: "en-us, EN-US",
                             systemPerAppOverrideChanges: false)
        check("plan-unchanged-noop",
              p.isNoOp && p.refreshSurfaces.isEmpty
                  && !p.announceOnKeyWindow)
        p = L.planChange(currentStoredTags: "en-US",
                         requestedTags: "ja",
                         systemPerAppOverrideChanges: false)
        check("plan-change-refreshes-all",
              !p.isNoOp
                  && p.refreshSurfaces == L.Surface.allCases
                  && p.persistTags == ["ja"]
                  && p.announceOnKeyWindow
                  && !p.relaunchRequiredForFullApply)
        p = L.planChange(currentStoredTags: "ja",
                         requestedTags: nil,
                         systemPerAppOverrideChanges: true)
        check("plan-follow-system-clears",
              p.clearsStoredSelection && p.persistTags.isEmpty
                  && p.relaunchRequiredForFullApply)
        p = L.planChange(currentStoredTags: nil,
                         requestedTags: "fr, nope!",
                         systemPerAppOverrideChanges: false)
        check("plan-dropped-counted",
              p.droppedInvalid == 1 && p.persistTags == ["fr"])

        // Fault-isolated refresh: failure never blocks rest,
        // and is reported retryable.
        struct Boom: Error {}
        let outcome = L.runRefresh(surfaces: L.Surface.allCases) {
            surface in
            if surface == .dockBadge { throw Boom() }
        }
        check("refresh-isolated",
              outcome.failed == [.dockBadge]
                  && outcome.refreshed.count
                      == L.Surface.allCases.count - 1
                  && outcome.retryable == [.dockBadge])

        // Coalescing gate: one trailing refresh at most.
        var gate = L.RefreshGate()
        check("gate-first-starts", gate.request())
        check("gate-second-queues", !gate.request())
        check("gate-third-coalesces", !gate.request())
        check("gate-trailing-runs", gate.finish())
        check("gate-then-idle", !gate.finish()
              && !gate.isRefreshing)
        check("gate-restart", gate.request())

        return failures
    }
}

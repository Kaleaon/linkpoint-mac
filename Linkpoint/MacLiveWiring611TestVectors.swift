// Golden checks for mirror cycle 611 (live wiring of
// the 609 world-tools + 608 localization contracts into
// SwiftUI entry points, macOS parameters). Pure logic
// over the adapter + locale routing; mirrored by the
// python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacLiveWiring611TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }

        // Signed out: no caps, generation 0, no probe is
        // ever accepted, menu verbs disabled.
        let adapter = MacWorldTools611Adapter()
        check(adapter.account == nil, "signed-out-account")
        check(adapter.caps.count == 0, "signed-out-caps")
        check(adapter.sessionGeneration == 0, "signed-out-gen")
        adapter.applyProbe(caps: .allLive, generation: 0,
                           finished: true)
        check(adapter.caps.count == 0, "gen0-probe-ignored")
        check(!adapter.menuEnabled(.deleteObject),
              "signed-out-menu-disabled")

        // Login: generation advances, caps still empty
        // until a probe for THIS generation lands; the
        // panel reads pending, never ready.
        adapter.setAccount("Resident One")
        check(adapter.sessionGeneration == 1, "login-gen")
        check(adapter.caps.count == 0, "login-caps-empty")
        if case .pending = adapter.panelState(.buyObject) {
        } else { failed.append("login-pending") }

        // Stale-generation probe ignored; current one
        // applied.
        adapter.applyProbe(caps: .allLive, generation: 99,
                           finished: true)
        check(adapter.caps.count == 0, "stale-probe-ignored")
        adapter.applyProbe(
            caps: MacWorldTools609.Capabilities(
                live: [.buyObject, .deleteObject]),
            generation: 1, finished: true)
        check(adapter.caps.count == 2, "probe-applied")
        check(adapter.panelState(.buyObject) == .ready,
              "panel-ready")
        if case .readOnly = adapter.panelState(.muteListSync) {
        } else { failed.append("panel-read-only") }

        // Menu bar follows the key window only.
        check(!adapter.menuEnabled(.buyObject),
              "menu-non-key-disabled")
        adapter.toolsWindowIsKey = true
        check(adapter.menuEnabled(.buyObject), "menu-key-enabled")
        check(!adapter.menuEnabled(.muteListSync),
              "menu-absent-cap-disabled")

        // Destructive needs capability + sheet confirm.
        check(!adapter.destructiveAllowed(
            .deleteObject, confirmedInSheet: false),
              "destructive-unconfirmed")
        check(adapter.destructiveAllowed(
            .deleteObject, confirmedInSheet: true),
              "destructive-confirmed")
        check(!adapter.destructiveAllowed(
            .buyObject, confirmedInSheet: true),
              "non-destructive-not-destructive")

        // Relogin drops caps and advances generation;
        // logout returns to generation 0.
        adapter.setAccount("Resident Two")
        check(adapter.sessionGeneration == 2, "relogin-gen")
        check(adapter.caps.count == 0, "relogin-caps-dropped")
        check(!adapter.toolsWindowIsKey, "relogin-not-key")
        adapter.setAccount(nil)
        check(adapter.sessionGeneration == 0, "logout-gen")

        // Localization routing: menu bar follows key
        // window, auxiliary window keeps its own, pre-auth
        // falls back to system.
        check(MacLocalization611.menuBarLocale(
            windowLocale: "fr", keyWindowLocale: "ja",
            systemLocale: "en", accountLocale: "fr") == "ja",
              "menu-locale-key-window")
        check(MacLocalization611.toolsWindowLocale(
            windowLocale: "fr", keyWindowLocale: "ja",
            systemLocale: "en", accountLocale: "ja") == "fr",
              "tools-locale-own-window")
        check(MacLocalization611.toolsWindowLocale(
            windowLocale: "", keyWindowLocale: "ja",
            systemLocale: "en", accountLocale: nil) == "en",
              "tools-locale-pre-auth-system")
        check(MacLocalization611.menuSurface.windowKind
                == .menuBar, "menu-surface-kind")
        check(MacLocalization611.auxiliaryKindSurface
                .windowKind == .auxiliary,
              "auxiliary-surface-kind")

        // Referenced catalog keys: 9 fixed + 12 capability
        // keys, all dotted, no duplicates.
        let keys = MacLocalization611.referencedKeys
        check(keys.count == 21, "keys-count")
        check(Set(keys).count == keys.count, "keys-unique")
        check(keys.allSatisfy {
            MacDailyDriverLocalization608.isDottedKey($0)
        }, "keys-dotted")

        return failed
    }
}

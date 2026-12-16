import Foundation

// Mirror cycle 661 (macOS) test vectors for
// MacDockedPaneReopenHost661. Pure host-seam
// checks; run under Xcode when available.
// UNVERIFIED-ON-APPLE on this VM (balance +
// replica proof only).

enum MacDockedPaneReopenHost661TestVectors {
    typealias H = MacDockedPaneReopenHost661
    typealias R = MacDockedPaneReopen660

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        check("people-is-friends",
              H.panelId(for: .people) == "friends")
        check("sound-mapped-c662",
              H.panelId(for: .sound) == "sound")
        check("round-trip",
              H.pane(forPanelId: "inventory")
                  == .inventory)
        check("unmapped-panel-nil",
              H.pane(forPanelId: "radar") == nil)

        check("docked-close-retains",
              H.retainedPane(panelId: "map",
                             open: true, slot: .right)
                  == .map)
        check("bottom-close-retains",
              H.retainedPane(panelId: "chat",
                             open: true, slot: .bottom)
                  == .chat)
        check("floating-close-no-retain",
              H.retainedPane(panelId: "map",
                             open: true, slot: .floating)
                  == nil)
        check("already-closed-no-retain",
              H.retainedPane(panelId: "map",
                             open: false, slot: .right)
                  == nil)
        check("unmapped-close-no-retain",
              H.retainedPane(panelId: "radar",
                             open: true, slot: .right)
                  == nil)

        var state = R.State660(facts: R.Facts660(
            isZen: false, cockpitDocked: true,
            collapsedPane: .inventory,
            hasHandler: true))
        check("stale-when-reopened-elsewhere",
              H.retentionIsStale(state) { $0 == "inventory" })
        check("not-stale-while-closed",
              !H.retentionIsStale(state) { _ in false })
        check("activate-exact-panel",
              state.activate() == .inventory
                  && H.panelId(for: .inventory)
                      == "inventory")
        check("exactly-once-host",
              state.activate() == nil)

        let first = H.nextFocusRequest(
            after: H.FocusRequest661(),
            panelId: "inventory")
        let second = H.nextFocusRequest(
            after: first, panelId: "inventory")
        check("focus-seq-advances",
              first.sequence == 1
                  && second.sequence == 2
                  && first != second)

        return failures
    }
}

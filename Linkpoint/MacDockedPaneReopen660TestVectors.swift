import Foundation

// Mirror cycle 660 (macOS) test vectors for
// MacDockedPaneReopen660. Pure policy checks; run
// under Xcode when available. UNVERIFIED-ON-APPLE
// on this VM (balance + replica proof only).

enum MacDockedPaneReopen660TestVectors {
    typealias R = MacDockedPaneReopen660

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        let shown = R.Facts660(
            isZen: false, cockpitDocked: true,
            collapsedPane: .inventory, hasHandler: true)
        check("shown", R.verdict(shown) == .shown)
        check("zen-first", R.verdict(R.Facts660(
            isZen: true, cockpitDocked: false,
            collapsedPane: nil, hasHandler: false))
            == .hiddenZen)
        check("not-docked", R.verdict(R.Facts660(
            isZen: false, cockpitDocked: false,
            collapsedPane: .chat, hasHandler: true))
            == .hiddenNotDocked)
        check("no-pane-never-chat", R.verdict(R.Facts660(
            isZen: false, cockpitDocked: true,
            collapsedPane: nil, hasHandler: true))
            == .hiddenNoCollapsedPane)
        check("no-handler", R.verdict(R.Facts660(
            isZen: false, cockpitDocked: true,
            collapsedPane: .chat, hasHandler: false))
            == .hiddenNoHandler)

        let presented = R.present(shown)
        check("label-own-pane",
              presented.label == "Inventory")
        check("a11y-label",
              presented.accessibilityLabel
                  == "Reopen Inventory pane")
        check("identifier",
              presented.identifier
                  == "world_cockpit_reopen_button")
        check("pointer-size",
              presented.minWidthPt == 48
                  && presented.minHeightPt == 28)
        check("menu-mirror",
              presented.menuItemEnabled
                  && presented.movesFocusIntoPane)
        let hidden = R.present(R.Facts660())
        check("hidden-empty",
              !hidden.visible && hidden.label.isEmpty
                  && hidden.accessibilityLabel.isEmpty
                  && !hidden.menuItemEnabled)
        check("unknown-key-empty",
              R.sourceText("nope").isEmpty)

        var state = R.State660(facts: shown)
        check("activate-exact-pane",
              state.activate() == .inventory)
        check("exactly-once", state.activate() == nil)

        var retained = R.State660(facts: shown)
        retained.setZen(true)
        check("hidden-activate-nil",
              retained.activate() == nil)
        retained.setZen(false)
        check("retained-across-zen",
              retained.activate() == .inventory)

        var replaced = R.State660(facts: shown)
        replaced.collapse(.map)
        check("re-collapse-replaces",
              replaced.activate() == .map)

        check("expand-exclusive-ok",
              R.mutuallyExclusiveWithExpand(
                  isWorldDestination: true,
                  availableWidthPt: 1024,
                  splitCockpitEnabled: true,
                  facts: shown))
        check("expand-exclusive-defect",
              !R.mutuallyExclusiveWithExpand(
                  isWorldDestination: true,
                  availableWidthPt: 1024,
                  splitCockpitEnabled: false,
                  facts: shown))

        let plan = R.notifyPlan(
            from: hidden, to: presented)
        check("notify-all-changed",
              plan.visibility && plan.label
                  && plan.accessibility)
        let idle = R.notifyPlan(
            from: presented, to: presented)
        check("notify-none-idle",
              !idle.visibility && !idle.label
                  && !idle.accessibility)

        return failures
    }
}

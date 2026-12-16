import Foundation

// Mirror cycle 670 (macOS) test vectors for
// MacUiCueCallSites670. Pure checks; run under
// Xcode when available. UNVERIFIED-ON-APPLE on
// this VM (balance + replica proof only).

enum MacUiCueCallSites670TestVectors {
    typealias P = MacUiCuePolicy667
    typealias C = MacUiCueCallSites670

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        let on = P.Settings()
        var uiOff = P.Settings()
        uiOff.uiSoundsOn = false
        var interactionOff = P.Settings()
        interactionOff.uiInteractionSoundsOn = false
        var muted = P.Settings()
        muted.masterMuted = true

        // M670-1 bell: user + key window taps;
        // programmatic and background are silent;
        // master mute does not gate (c667).
        check("bell-user-key",
              C.bellCues(origin: .user,
                         isKeyWindow: true,
                         settings: on) == [.buttonTap])
        check("bell-programmatic-silent",
              C.bellCues(origin: .programmatic,
                         isKeyWindow: true,
                         settings: on).isEmpty)
        check("bell-background-silent",
              C.bellCues(origin: .user,
                         isKeyWindow: false,
                         settings: on).isEmpty)
        check("bell-ui-off-silent",
              C.bellCues(origin: .user,
                         isKeyWindow: true,
                         settings: uiOff).isEmpty)
        check("bell-interaction-off-silent",
              C.bellCues(origin: .user,
                         isKeyWindow: true,
                         settings: interactionOff)
                  .isEmpty)
        check("bell-muted-still-cues",
              C.bellCues(origin: .user,
                         isKeyWindow: true,
                         settings: muted)
                  == [.buttonTap])

        // M670-2 selection: tick only on an
        // actual user change in the key window.
        check("selection-change-ticks",
              C.selectionCues(from: "orbital",
                              to: "compact",
                              origin: .user,
                              isKeyWindow: true,
                              settings: on)
                  == [.selectionTick])
        check("selection-same-silent",
              C.selectionCues(from: "orbital",
                              to: "orbital",
                              origin: .user,
                              isKeyWindow: true,
                              settings: on).isEmpty)
        check("selection-programmatic-silent",
              C.selectionCues(from: "orbital",
                              to: "compact",
                              origin: .programmatic,
                              isKeyWindow: true,
                              settings: on).isEmpty)
        check("selection-background-silent",
              C.selectionCues(from: "orbital",
                              to: "compact",
                              origin: .user,
                              isKeyWindow: false,
                              settings: on).isEmpty)
        check("selection-ui-off-silent",
              C.selectionCues(from: 1, to: 2,
                              origin: .user,
                              isKeyWindow: true,
                              settings: uiOff).isEmpty)

        // M670-3 tab: switch only on an actual
        // user change in the key window, never
        // stacked with button-tap.
        check("tab-change-switches",
              C.tabCues(from: "chat", to: "friends",
                        origin: .user,
                        isKeyWindow: true,
                        settings: on) == [.tabSwitch])
        check("tab-reselect-silent",
              C.tabCues(from: "chat", to: "chat",
                        origin: .user,
                        isKeyWindow: true,
                        settings: on).isEmpty)
        check("tab-programmatic-silent",
              C.tabCues(from: "chat", to: "friends",
                        origin: .programmatic,
                        isKeyWindow: true,
                        settings: on).isEmpty)
        check("tab-background-silent",
              C.tabCues(from: "chat", to: "friends",
                        origin: .user,
                        isKeyWindow: false,
                        settings: on).isEmpty)
        check("tab-interaction-off-silent",
              C.tabCues(from: 0, to: 1,
                        origin: .user,
                        isKeyWindow: true,
                        settings: interactionOff)
                  .isEmpty)
        check("tab-muted-still-cues",
              C.tabCues(from: 0, to: 1,
                        origin: .user,
                        isKeyWindow: true,
                        settings: muted)
                  == [.tabSwitch])

        return failures
    }
}

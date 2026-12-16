import Foundation

// Mirror cycle 667 (macOS) test vectors for
// MacUiCuePolicy667. Pure checks; run under
// Xcode when available. UNVERIFIED-ON-APPLE on
// this VM (balance + replica proof only).

enum MacUiCuePolicy667TestVectors {
    typealias P = MacUiCuePolicy667

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        let on = P.Settings()
        check("defaults-on",
              on.effectiveInteractionOn
                  && on.interactionSwitchEnabled
                  && !on.masterMuted)
        check("button-tap",
              P.buttonCues(on) == [.buttonTap])

        // Panel close: exactly one cue, every
        // user trigger, never stacked with tap.
        for trigger in [P.PanelCloseTrigger.mouse,
                        .keyboard, .menu] {
            check("panel-close-single",
                  P.panelCloseCues(
                      trigger: trigger,
                      isKeyWindow: true,
                      settings: on) == [.panelClose])
        }
        check("panel-close-programmatic-silent",
              P.panelCloseCues(
                  trigger: .programmatic,
                  isKeyWindow: true,
                  settings: on) == [])
        check("panel-close-background-silent",
              P.panelCloseCues(
                  trigger: .mouse,
                  isKeyWindow: false,
                  settings: on) == [])

        // Master mute: falling on mute, rising
        // on unmute, audible while muted.
        check("mute-falls",
              P.masterMuteCues(
                  nextMuted: true, settings: on)
                  == [.toggleOff])
        var muted = on
        muted.masterMuted = true
        check("unmute-rises-while-muted",
              P.masterMuteCues(
                  nextMuted: false, settings: muted)
                  == [.toggleOn])
        check("gate-ignores-master-mute",
              muted.effectiveInteractionOn
                  && P.buttonCues(muted)
                      == [.buttonTap])

        // Plain + inverted toggles (DND switch).
        check("toggle-on",
              P.toggleCues(nextOn: true, settings: on)
                  == [.toggleOn])
        check("toggle-off",
              P.toggleCues(
                  nextOn: false, settings: on)
                  == [.toggleOff])
        check("toggle-inverted",
              P.toggleCues(
                  nextOn: true, invert: true,
                  settings: on) == [.toggleOff])

        // Selection / tab: change only.
        check("selection-change-ticks",
              P.selectionCues(
                  from: "all", to: "mentions",
                  settings: on) == [.selectionTick])
        check("selection-same-silent",
              P.selectionCues(
                  from: "all", to: "all",
                  settings: on) == [])
        check("tab-change-switches",
              P.tabCues(from: 0, to: 1, settings: on)
                  == [.tabSwitch])
        check("tab-same-silent",
              P.tabCues(from: 1, to: 1, settings: on)
                  == [])

        // Zen toggle direction.
        check("zen-enter-rises",
              P.zenCues(enteringZen: true, settings: on)
                  == [.toggleOn])
        check("zen-leave-falls",
              P.zenCues(
                  enteringZen: false, settings: on)
                  == [.toggleOff])

        // Gates: interaction off silences cues
        // but leaves the switch enabled; UI
        // sounds off silences and disables it.
        var interactionOff = on
        interactionOff.uiInteractionSoundsOn = false
        check("interaction-off-silent",
              P.buttonCues(interactionOff) == []
                  && P.panelCloseCues(
                      trigger: .mouse,
                      isKeyWindow: true,
                      settings: interactionOff) == []
                  && interactionOff
                      .interactionSwitchEnabled)
        var uiOff = on
        uiOff.uiSoundsOn = false
        check("ui-off-silent-and-disabled",
              P.buttonCues(uiOff) == []
                  && !uiOff.interactionSwitchEnabled
                  && uiOff.effectiveVolume == 0)

        // Volume clamps, non-finite is silent.
        var loud = on
        loud.uiSoundsVolume = 1.4
        check("volume-clamped",
              loud.effectiveVolume == 1)
        var nan = on
        nan.uiSoundsVolume = .nan
        check("volume-nan-silent",
              nan.effectiveVolume == 0)

        return failures
    }
}

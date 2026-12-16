import Foundation

// Mirror cycle 669 (macOS) test vectors for
// MacUiCueCallSites669. Pure checks; run under
// Xcode when available. UNVERIFIED-ON-APPLE on
// this VM (balance + replica proof only).

enum MacUiCueCallSites669TestVectors {
    typealias P = MacUiCuePolicy667
    typealias C = MacUiCueCallSites669

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // M669-1 absent keys = c667 defaults.
        let absent = C.settings(
            masterMuted: nil, uiSoundsOn: nil,
            uiInteractionSoundsOn: nil,
            uiSoundsVolume: nil)
        check("absent-defaults",
              absent == P.Settings())
        let stored = C.settings(
            masterMuted: true, uiSoundsOn: false,
            uiInteractionSoundsOn: false,
            uiSoundsVolume: 0.25)
        check("stored-values",
              stored.masterMuted && !stored.uiSoundsOn
                  && !stored.uiInteractionSoundsOn
                  && stored.uiSoundsVolume == 0.25)
        check("volume-clamped-high",
              C.settings(
                  masterMuted: nil, uiSoundsOn: nil,
                  uiInteractionSoundsOn: nil,
                  uiSoundsVolume: 2)
                  .uiSoundsVolume == 1)
        check("volume-clamped-low",
              C.settings(
                  masterMuted: nil, uiSoundsOn: nil,
                  uiInteractionSoundsOn: nil,
                  uiSoundsVolume: -1)
                  .uiSoundsVolume == 0)
        check("volume-nan-default",
              C.settings(
                  masterMuted: nil, uiSoundsOn: nil,
                  uiInteractionSoundsOn: nil,
                  uiSoundsVolume: .nan)
                  .uiSoundsVolume
                  == P.Settings().uiSoundsVolume)

        // M669-2 coalescing: exactly one cue per
        // user close, however many surfaces fire.
        let on = P.Settings()
        var dispatcher = C.Dispatcher()
        check("close-first-cues",
              dispatcher.panelCloseCues(
                  panelId: "sound", trigger: .mouse,
                  isKeyWindow: true, at: 100,
                  settings: on) == [.panelClose])
        check("close-duplicate-silent",
              dispatcher.panelCloseCues(
                  panelId: "sound", trigger: .menu,
                  isKeyWindow: true, at: 100.1,
                  settings: on).isEmpty)
        check("close-other-panel-cues",
              dispatcher.panelCloseCues(
                  panelId: "chat", trigger: .keyboard,
                  isKeyWindow: true, at: 100.1,
                  settings: on) == [.panelClose])
        check("close-after-window-cues",
              dispatcher.panelCloseCues(
                  panelId: "chat", trigger: .mouse,
                  isKeyWindow: true,
                  at: 100.1
                      + C.Dispatcher.coalesceWindow,
                  settings: on) == [.panelClose])
        var silent = C.Dispatcher()
        check("programmatic-silent",
              silent.panelCloseCues(
                  panelId: "sound",
                  trigger: .programmatic,
                  isKeyWindow: true, at: 0,
                  settings: on).isEmpty)
        check("programmatic-does-not-arm",
              silent.panelCloseCues(
                  panelId: "sound", trigger: .mouse,
                  isKeyWindow: true, at: 0.1,
                  settings: on) == [.panelClose])
        check("background-silent",
              silent.panelCloseCues(
                  panelId: "map", trigger: .mouse,
                  isKeyWindow: false, at: 10,
                  settings: on).isEmpty)

        // M669-3 Window-menu mapping.
        check("menu-open-tap",
              C.windowMenuCues(
                  .openPanel, isKeyWindow: true,
                  settings: on) == [.buttonTap])
        check("menu-close-panel-close",
              C.windowMenuCues(
                  .closePanel, isKeyWindow: true,
                  settings: on) == [.panelClose])
        check("menu-close-background-silent",
              C.windowMenuCues(
                  .closePanel, isKeyWindow: false,
                  settings: on).isEmpty)
        check("menu-mute-falls",
              C.windowMenuCues(
                  .toggleMasterMute(nextMuted: true),
                  isKeyWindow: true,
                  settings: on) == [.toggleOff])
        check("menu-unmute-rises",
              C.windowMenuCues(
                  .toggleMasterMute(nextMuted: false),
                  isKeyWindow: true,
                  settings: on) == [.toggleOn])
        check("menu-zen-rise-fall",
              C.windowMenuCues(
                  .toggleZen(enteringZen: true),
                  isKeyWindow: true,
                  settings: on) == [.toggleOn]
                  && C.windowMenuCues(
                      .toggleZen(enteringZen: false),
                      isKeyWindow: true,
                      settings: on) == [.toggleOff])

        // Mute cue stays audible while muted:
        // the gate ignores masterMuted (c667).
        var muted = P.Settings()
        muted.masterMuted = true
        check("mute-cue-audible",
              C.windowMenuCues(
                  .toggleMasterMute(nextMuted: false),
                  isKeyWindow: true,
                  settings: muted) == [.toggleOn])

        return failures
    }
}

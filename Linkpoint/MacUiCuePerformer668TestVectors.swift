import Foundation

// Mirror cycle 668 (macOS) test vectors for
// MacUiCuePerformer668. Pure checks; run under
// Xcode when available. UNVERIFIED-ON-APPLE on
// this VM (balance + replica proof only).

enum MacUiCuePerformer668TestVectors {
    typealias P = MacUiCuePolicy667
    typealias F = MacUiCuePerformer668

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        let on = P.Settings()

        // M668-1 pitch directions.
        check("toggle-on-rises",
              F.spec(for: .toggleOn).endFrequency
                  > F.spec(for: .toggleOn)
                      .startFrequency)
        check("toggle-off-falls",
              F.spec(for: .toggleOff).endFrequency
                  < F.spec(for: .toggleOff)
                      .startFrequency)
        check("panel-close-falls",
              F.spec(for: .panelClose).endFrequency
                  < F.spec(for: .panelClose)
                      .startFrequency)
        check("tap-fixed-pitch",
              F.spec(for: .buttonTap).startFrequency
                  == F.spec(for: .buttonTap)
                      .endFrequency)
        check("all-durations-positive",
              [P.Cue.buttonTap, .selectionTick,
               .tabSwitch, .toggleOn, .toggleOff,
               .panelClose].allSatisfy {
                  F.spec(for: $0).duration > 0
                      && F.spec(for: $0)
                          .startFrequency > 0
              })

        // M668-2 sequential, non-overlapping,
        // exactly the policy cues in order.
        let plan = F.plan(
            cues: [.toggleOn, .buttonTap],
            settings: on)
        check("plan-order",
              plan.map(\.cue)
                  == [.toggleOn, .buttonTap])
        check("plan-first-offset-zero",
              plan.first?.offset == 0)
        check("plan-sequential",
              plan.count == 2
                  && abs(plan[1].offset
                      - (plan[0].spec.duration
                          + F.gap)) < 1e-9)
        check("plan-total",
              abs(F.totalDuration(plan)
                  - (plan[1].offset
                      + plan[1].spec.duration))
                  < 1e-9)
        check("plan-empty-total",
              F.totalDuration([]) == 0)

        // Panel close stays exactly one tone.
        let close = F.plan(
            cues: P.panelCloseCues(
                trigger: .keyboard,
                isKeyWindow: true, settings: on),
            settings: on)
        check("panel-close-one-tone",
              close.map(\.cue) == [.panelClose])

        // M668-3 volume + silence rules.
        check("plan-volume",
              plan.allSatisfy {
                  $0.volume == on.effectiveVolume
              })
        var muted = P.Settings()
        muted.masterMuted = true
        check("mute-cue-audible",
              F.plan(
                  cues: P.masterMuteCues(
                      nextMuted: true,
                      settings: muted),
                  settings: muted).map(\.cue)
                  == [.toggleOff])
        var uiOff = P.Settings()
        uiOff.uiSoundsOn = false
        check("ui-off-silent",
              F.plan(cues: [.buttonTap],
                     settings: uiOff).isEmpty)
        var zero = P.Settings()
        zero.uiSoundsVolume = 0
        check("zero-volume-silent",
              F.plan(cues: [.buttonTap],
                     settings: zero).isEmpty)
        var nan = P.Settings()
        nan.uiSoundsVolume = .nan
        check("nan-volume-silent",
              F.plan(cues: [.buttonTap],
                     settings: nan).isEmpty)
        check("empty-cues-silent",
              F.plan(cues: [], settings: on).isEmpty)
        var loud = P.Settings()
        loud.uiSoundsVolume = 2
        check("volume-clamped",
              F.plan(cues: [.buttonTap],
                     settings: loud).first?.volume
                  == 1)

        return failures
    }
}

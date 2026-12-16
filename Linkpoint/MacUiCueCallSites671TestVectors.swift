import Foundation

// Mirror cycle 671 (macOS) test vectors for
// MacUiCueCallSites671. Pure checks; run under
// Xcode when available. UNVERIFIED-ON-APPLE on
// this VM (balance + replica proof only).

enum MacUiCueCallSites671TestVectors {
    typealias P = MacUiCuePolicy667
    typealias C = MacUiCueCallSites671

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
        var zeroVolume = P.Settings()
        zeroVolume.uiSoundsVolume = 0

        // M671-1 volume: one tick on a user commit
        // in the key window; drag ticks, no-move,
        // programmatic, background, gate-off and
        // zero-volume commits are silent; master
        // mute does not gate (c667).
        check("volume-commit-ticks",
              C.volumeCommitCues(
                  from: 0.7, to: 0.4, origin: .user,
                  isKeyWindow: true, settings: on)
                  == [.selectionTick])
        check("volume-drag-silent",
              C.volumeDragCues(
                  from: 0.7, to: 0.4, origin: .user,
                  isKeyWindow: true, settings: on)
                  .isEmpty)
        check("volume-no-move-silent",
              C.volumeCommitCues(
                  from: 0.7, to: 0.7, origin: .user,
                  isKeyWindow: true, settings: on)
                  .isEmpty)
        check("volume-programmatic-silent",
              C.volumeCommitCues(
                  from: 0.7, to: 0.4,
                  origin: .programmatic,
                  isKeyWindow: true, settings: on)
                  .isEmpty)
        check("volume-background-silent",
              C.volumeCommitCues(
                  from: 0.7, to: 0.4, origin: .user,
                  isKeyWindow: false, settings: on)
                  .isEmpty)
        check("volume-ui-off-silent",
              C.volumeCommitCues(
                  from: 0.7, to: 0.4, origin: .user,
                  isKeyWindow: true, settings: uiOff)
                  .isEmpty)
        check("volume-interaction-off-silent",
              C.volumeCommitCues(
                  from: 0.7, to: 0.4, origin: .user,
                  isKeyWindow: true,
                  settings: interactionOff).isEmpty)
        check("volume-to-zero-silent",
              C.volumeCommitCues(
                  from: 0.7, to: 0, origin: .user,
                  isKeyWindow: true,
                  settings: zeroVolume).isEmpty)
        check("volume-nonfinite-silent",
              C.volumeCommitCues(
                  from: 0.7, to: .nan, origin: .user,
                  isKeyWindow: true, settings: on)
                  .isEmpty)
        check("volume-muted-still-cues",
              C.volumeCommitCues(
                  from: 0.7, to: 0.4, origin: .user,
                  isKeyWindow: true, settings: muted)
                  == [.selectionTick])

        // M671-2 frame gate: user cues coalesce
        // and drain exactly once in first-seen
        // order; programmatic events never
        // enqueue; gated/background drains drop
        // and clear.
        var gate = C.FrameCueGate()
        gate.enqueue(.buttonTap, origin: .user)
        gate.enqueue(.buttonTap, origin: .user)
        gate.enqueue(.tabSwitch, origin: .user)
        gate.enqueue(.panelClose,
                     origin: .programmatic)
        check("frame-pending-coalesced",
              gate.pendingCount == 2)
        check("frame-drain-once",
              gate.drainFrame(isKeyWindow: true,
                              settings: on)
                  == [.buttonTap, .tabSwitch])
        check("frame-second-drain-empty",
              gate.drainFrame(isKeyWindow: true,
                              settings: on).isEmpty)
        gate.enqueue(.selectionTick, origin: .user)
        check("frame-gated-drain-drops",
              gate.drainFrame(isKeyWindow: true,
                              settings: uiOff).isEmpty
                  && gate.pendingCount == 0)
        gate.enqueue(.selectionTick, origin: .user)
        check("frame-background-drain-drops",
              gate.drainFrame(isKeyWindow: false,
                              settings: on).isEmpty
                  && gate.pendingCount == 0)
        gate.enqueue(.toggleOn, origin: .user)
        check("frame-muted-still-drains",
              gate.drainFrame(isKeyWindow: true,
                              settings: muted)
                  == [.toggleOn])

        // M671-3 filter: tick only on an actual
        // user change in the key window.
        check("filter-change-ticks",
              C.filterCues(from: "Default",
                           to: "Quiet",
                           origin: .user,
                           isKeyWindow: true,
                           settings: on)
                  == [.selectionTick])
        check("filter-same-silent",
              C.filterCues(from: "Default",
                           to: "Default",
                           origin: .user,
                           isKeyWindow: true,
                           settings: on).isEmpty)
        check("filter-programmatic-silent",
              C.filterCues(from: "Default",
                           to: "Quiet",
                           origin: .programmatic,
                           isKeyWindow: true,
                           settings: on).isEmpty)
        check("filter-background-silent",
              C.filterCues(from: "Default",
                           to: "Quiet",
                           origin: .user,
                           isKeyWindow: false,
                           settings: on).isEmpty)
        check("filter-ui-off-silent",
              C.filterCues(from: "Default",
                           to: "Quiet",
                           origin: .user,
                           isKeyWindow: true,
                           settings: uiOff).isEmpty)

        return failures
    }
}

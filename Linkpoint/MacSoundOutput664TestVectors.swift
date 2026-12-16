import Foundation

// Mirror cycle 664 (macOS) test vectors for
// MacSoundOutput664Policy. Pure checks only —
// vectors never instantiate AVAudioEngine (no
// audio-hardware claim). UNVERIFIED-ON-APPLE on
// this VM (balance + replica proof only).

enum MacSoundOutput664TestVectors {
    typealias P = MacSoundOutput664Policy

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // M664-2 lifecycle gates mirror the core.
        check("start-only-from-stopped",
              P.canStart(state: .stopped)
                  && !P.canStart(state: .running)
                  && !P.canStart(state: .suspended))
        check("resume-only-from-suspended",
              P.canResume(state: .suspended)
                  && !P.canResume(state: .stopped)
                  && !P.canResume(state: .running))

        // M664-3 config change suspends only a
        // running engine; never starts one.
        check("config-change-suspends-running",
              P.shouldSuspendOnConfigurationChange(
                  state: .running))
        check("config-change-noop-otherwise",
              !P.shouldSuspendOnConfigurationChange(
                  state: .stopped)
                  && !P
                      .shouldSuspendOnConfigurationChange(
                          state: .suspended))

        // M664-4 master volume clamp/duck/NaN.
        check("volume-clamped",
              P.masterVolume(
                  gain: 2, voiceFocusHeld: false) == 1
                  && P.masterVolume(
                      gain: -1,
                      voiceFocusHeld: false) == 0)
        check("volume-nonfinite-silence",
              P.masterVolume(
                  gain: .nan,
                  voiceFocusHeld: false) == 0
                  && P.masterVolume(
                      gain: .infinity,
                      voiceFocusHeld: true) == 0)
        check("volume-ducks-and-restores",
              P.masterVolume(
                  gain: 0.8,
                  voiceFocusHeld: true) == 0.2
                  && P.masterVolume(
                      gain: 0.8,
                      voiceFocusHeld: false) == 0.8)

        // Policy + core agree end to end: a failed
        // hardware start (never calling core.start)
        // leaves the core stopped and startable.
        var core = MacSoundEngine663.Core()
        check("failed-start-leaves-core-stopped",
              P.canStart(state: core.state)
                  && core.state == .stopped)
        check("core-start-after-policy",
              core.start(route: .stereo)
                  && !P.canStart(state: core.state)
                  && P
                      .shouldSuspendOnConfigurationChange(
                          state: core.state))
        check("suspend-then-resume-gate",
              core.suspendForRouteLoss()
                  && P.canResume(state: core.state)
                  && core.resume(route: .stereo))
        core.stop()
        check("stop-reopens-start-gate",
              P.canStart(state: core.state))
        return failures
    }
}

import Foundation

// Mirror cycle 663 (macOS) test vectors for
// MacSoundEngine663. Pure checks; run under Xcode
// when available. UNVERIFIED-ON-APPLE on this VM
// (balance + replica proof only).

enum MacSoundEngine663TestVectors {
    typealias E = MacSoundEngine663

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func voice(
            _ channel: Int, _ gain: Double,
            _ distance: Double = 2
        ) -> MacSpatialVoiceCandidate553 {
            MacSpatialVoiceCandidate553(
                channel: channel, attenuation: gain,
                distanceMeters: distance)
        }
        var active = MacSpatialStatus553()
        active.osSupportsSpatial = true
        active.routeAvailable = true
        active.systemEnabled = true
        active.headTrackerAvailable = true
        active.canSpatializeMultichannel = true
        active.userPreferenceEnabled = true
        active.route = .headTrackedHeadphones

        var core = E.Core()
        check("starts-stopped", core.state == .stopped)
        check("resume-from-stopped-noop",
              !core.resume(route: .stereo)
                  && core.state == .stopped)
        check("suspend-from-stopped-noop",
              !core.suspendForRouteLoss())
        check("start", core.start(
            route: .headTrackedHeadphones))
        check("double-start-noop",
              !core.start(route: .stereo)
                  && core.route
                      == .headTrackedHeadphones)

        core.setVoices((1...10).map {
            voice($0, Double(11 - $0) / 10)
        } + [voice(1, 0.1), voice(99, .nan)])
        check("duplicate-channel-dropped",
              core.voices.count == 11)
        let routed = core.routing(status: active)
        check("spatial-cap-8",
              routed.spatial.count == 8)
        check("stereo-overflow",
              routed.stereo == [9, 10])
        check("nan-voice-unrouted",
              !routed.spatial.contains(99)
                  && !routed.stereo.contains(99))

        var inactive = active
        inactive.userPreferenceEnabled = false
        let fallback = core.routing(status: inactive)
        check("inactive-all-stereo",
              fallback.spatial.isEmpty
                  && fallback.stereo.count == 10)

        check("hot-swap-keeps-voices",
              core.hotSwap(route: .multichannel51)
                  && core.voices.count == 11
                  && core.state == .running)
        check("suspend", core.suspendForRouteLoss())
        check("suspended-routes-nothing",
              core.routing(status: active).spatial
                  .isEmpty
                  && core.routing(status: active)
                      .stereo.isEmpty)
        check("resume-keeps-voices",
              core.resume(route: .stereo)
                  && core.voices.count == 11
                  && core.route == .stereo)

        check("gain-clamped",
              core.effectiveGain(voice(1, 2)) == 1
                  && core.effectiveGain(voice(1, -1))
                      == 0
                  && core.effectiveGain(voice(1, .nan))
                      == 0)
        core.setVoiceFocusHeld(true)
        check("focus-ducks",
              core.effectiveGain(voice(1, 0.8))
                  == 0.2)
        core.setVoiceFocusHeld(false)
        check("focus-restores-exactly",
              core.effectiveGain(voice(1, 0.8))
                  == 0.8)

        core.stop()
        check("stop-clears",
              core.state == .stopped
                  && core.voices.isEmpty
                  && !core.voiceFocusHeld)
        return failures
    }
}

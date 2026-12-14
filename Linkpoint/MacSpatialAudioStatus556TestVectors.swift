import Foundation

// Mirror cycle 556 (macOS) test vectors for
// MacSpatialAudioStatus556 (design D627 Appendix C.8
// over cycle 553 fb13b96d). Pure goldens; run from a
// debug harness or XCTest once Xcode proof lands.
// UNVERIFIED-ON-APPLE.

public enum MacSpatialAudioStatus556TestVectors {
    private static func gates(
        os: Bool = true, pref: Bool = true,
        available: Bool = true, system: Bool = true,
        tracker: Bool = true, multi: Bool = true
    ) -> MacSpatialStatus553 {
        var g = MacSpatialStatus553()
        g.osSupportsSpatial = os
        g.userPreferenceEnabled = pref
        g.routeAvailable = available
        g.systemEnabled = system
        g.headTrackerAvailable = tracker
        g.canSpatializeMultichannel = multi
        return g
    }

    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func derive(
            _ g: MacSpatialStatus553
        ) -> MacSpatialDerivedStatus556 {
            MacSpatialStatusContract556.derive(g)
        }

        // Six-gate AND: all true is the only active row;
        // dropping any single gate deactivates.
        check("allGatesActive", derive(gates()).isActive)
        check("noOsInactive", !derive(gates(os: false)).isActive)
        check("noPrefInactive",
              !derive(gates(pref: false)).isActive)
        check("unavailableInactive",
              !derive(gates(available: false)).isActive)
        check("systemOffInactive",
              !derive(gates(system: false)).isActive)
        check("noTrackerInactive",
              !derive(gates(tracker: false)).isActive)
        check("noMultiInactive",
              !derive(gates(multi: false)).isActive)

        // Precedence: unsupported beats everything,
        // including preference-off with tracker ready.
        check("unsupportedFirst",
              derive(gates(os: false, pref: false)).kind
                  == .unsupported)
        check("offReadyBeatsOff",
              derive(gates(pref: false)).kind
                  == .offHeadphonesReady)
        check("offPlain",
              derive(gates(pref: false, tracker: false)).kind
                  == .off)
        check("activeKind", derive(gates()).kind == .active)
        check("systemOffKind",
              derive(gates(system: false)).kind == .systemOff)
        check("waitingNoTracker",
              derive(gates(tracker: false)).kind == .waiting)
        check("waitingUnavailable",
              derive(gates(available: false,
                           system: false)).kind == .waiting)
        check("waitingNoMulti",
              derive(gates(multi: false)).kind == .waiting)

        // Chip: spatializer only when active.
        check("activeChip",
              derive(gates()).chip == .spatializer51)
        check("activeChipText",
              derive(gates()).chip.rawValue == "5.1 SPATIALIZER")
        check("offChip",
              derive(gates(pref: false)).chip
                  == .stereoFallback)
        check("fallbackChipText",
              MacSpatialRouteChip556.stereoFallback.rawValue
                  == "STEREO FALLBACK")

        // Every summary ends object-only; voice separate.
        let rows = [
            gates(os: false), gates(pref: false),
            gates(pref: false, tracker: false), gates(),
            gates(system: false), gates(tracker: false),
        ]
        for (i, row) in rows.enumerated() {
            let s = derive(row)
            check("scopeSuffix\(i)",
                  s.englishSummary.hasSuffix(
                      "Object sounds only — voice is not "
                          + "rerouted."))
            check("voiceSeparate\(i)", !s.voiceRerouted)
        }
        check("activeSummary",
              derive(gates()).englishSummary
                  == "Active · Head-tracking headphones "
                  + "connected (5.1 spatializer). Object "
                  + "sounds only — voice is not rerouted.")

        // Live region: polite, atomic, change-only,
        // once app-globally, never assertive.
        var region = MacSpatialAnnouncement556()
        check("polite", region.priority == .polite)
        check("atomic", region.isAtomic)
        check("notAssertive", !region.isAssertive)
        check("onceGlobal", region.postsOnceAppGlobally)
        let first = region.announcement(for: derive(gates()))
        check("firstAnnounces",
              first == derive(gates()).englishSummary)
        check("noRepeatAnnounce",
              region.announcement(for: derive(gates())) == nil)
        check("changeAnnounces",
              region.announcement(
                  for: derive(gates(pref: false))) != nil)

        // Hot-swap: crossfade not restart, channel set
        // preserved/deduped/sorted, voice excluded,
        // no plan when chip unchanged or nothing playing.
        let plan = MacSpatialHotSwap556.plan(
            from: derive(gates()),
            to: derive(gates(tracker: false)),
            playingObjectChannels: [3, 1, 3, 2])
        check("planChannels", plan?.channels == [1, 2, 3])
        check("planDuration",
              plan?.durationMilliseconds == 250)
        check("noRestart", !MacSpatialHotSwap556
            .restartsChannels)
        check("preservesPosition", MacSpatialHotSwap556
            .preservesPlaybackPosition)
        check("voiceExcluded", !MacSpatialHotSwap556
            .includesVoiceChannels)
        check("sameChipNoPlan",
              MacSpatialHotSwap556.plan(
                  from: derive(gates()), to: derive(gates()),
                  playingObjectChannels: [1]) == nil)
        check("emptyNoPlan",
              MacSpatialHotSwap556.plan(
                  from: derive(gates()),
                  to: derive(gates(pref: false)),
                  playingObjectChannels: []) == nil)

        // Equal-power crossfade gains.
        let start = MacSpatialHotSwap556.gains(progress: 0)
        check("gainStart",
              start != nil && abs(start!.old - 1) < 1e-9
                  && abs(start!.new) < 1e-9)
        let mid = MacSpatialHotSwap556.gains(progress: 0.5)
        check("gainMidEnergy",
              mid != nil
                  && abs(mid!.old * mid!.old
                      + mid!.new * mid!.new - 1) < 1e-9)
        let end = MacSpatialHotSwap556.gains(progress: 1)
        check("gainEnd",
              end != nil && abs(end!.old) < 1e-9
                  && abs(end!.new - 1) < 1e-9)
        check("gainClamps",
              MacSpatialHotSwap556.gains(progress: 2)?.new
                  == 1)
        check("gainNaNRejected",
              MacSpatialHotSwap556.gains(progress: .nan) == nil)

        // Surface: app-global, menu checkmark, shortcut
        // credited from c553.
        check("appGlobal",
              MacSpatialSurface556.appGlobalAcrossWindows)
        check("menuCheckmark", MacSpatialSurface556
            .menuCheckmarkMirrorsPreference)
        check("shortcut", MacSpatialSurface556
            .shortcutKeyEquivalent == "s")

        return failures
    }
}

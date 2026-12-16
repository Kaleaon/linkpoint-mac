import Foundation

// Mirror cycle 662 (macOS) test vectors for
// MacSoundPanel662 + the sound registry wiring.
// Pure checks; run under Xcode when available.
// UNVERIFIED-ON-APPLE on this VM (balance +
// replica proof only).

enum MacSoundPanel662TestVectors {
    typealias S = MacSoundPanel662

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        check("panel-id", S.panelId == "sound")
        check("host-maps-sound",
              MacDockedPaneReopenHost661.panelId(
                  for: .sound) == "sound")
        check("host-round-trip",
              MacDockedPaneReopenHost661.pane(
                  forPanelId: "sound") == .sound)
        check("registry-has-sound",
              MacLayoutModel.def("sound")?.title
                  == "SOUND")
        check("registry-sound-floats-closed",
              MacLayoutModel.def("sound")?.defaultSlot
                  == .floating
                  && MacLayoutModel.def("sound")?
                      .defaultOpen == false)
        check("sound-migrated",
              MacDockedSessionStore.migratedPanelIds
                  .contains("sound"))
        check("sound-docked-close-retains",
              MacDockedPaneReopenHost661.retainedPane(
                  panelId: "sound", open: true,
                  slot: .right) == .sound)
        check("sound-floating-close-no-retain",
              MacDockedPaneReopenHost661.retainedPane(
                  panelId: "sound", open: true,
                  slot: .floating) == nil)

        let both = S.rows(
            spatialPreferenceOn: true,
            mediaAutoPlayOn: true)
        check("row-order",
              both.map { $0.id }
                  == ["spatial", "media", "focus",
                      "engine"])
        check("engine-always-pending",
              both.last?.state == .pending
                  && S.rows(
                      spatialPreferenceOn: false,
                      mediaAutoPlayOn: false)
                      .last?.state == .pending)
        check("summary-both-on",
              S.summaryLine(both)
                  == "Sound: 3 on, 0 off, "
                      + "engine pending.")
        check("summary-both-off",
              S.summaryLine(S.rows(
                  spatialPreferenceOn: false,
                  mediaAutoPlayOn: false))
                  == "Sound: 1 on, 2 off, "
                      + "engine pending.")
        check("spatial-default-on",
              S.spatialPreference(stored: nil))
        check("spatial-stored-off-kept",
              !S.spatialPreference(stored: false))

        return failures
    }
}

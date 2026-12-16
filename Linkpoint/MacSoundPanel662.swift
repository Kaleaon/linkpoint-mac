import Foundation
import SwiftUI

// Mirror cycle 662 (macOS) — the Sound registry
// panel. Queued since c661: the split-cockpit
// `sound` pane had no registry panel to raise, so
// the reopen host mapped it to nil (never a
// substitute). This lands the panel itself: a
// registry entry (LayoutModel extraDef "sound"),
// migrated/launcher membership, the c661 host
// mapping sound -> "sound", and docked content.
//
// Content is the existing macOS sound contracts,
// surfaced in one dockable/floating panel, not a
// second audio stack: head-tracked spatial audio
// preference (MacSpatialSettings553, default on,
// UserDefaults key headTrackedSpatialAudio),
// object-media auto-play (MediaPlaybackSettingsView
// over its own store, same UserDefaults keys the
// Settings pane writes), and the audio-focus
// contract status (MacAudioFocus520). No
// AVAudioEngine/PHASE wiring is claimed: the
// engine row says pending until G-553-mac-1.
//
// macOS parameters, translation not copy: mouse +
// keyboard first (Tab order, Space toggles), a
// resizable docked/floating panel reachable from
// the Panels launcher and Window menu, app-global
// preferences in UserDefaults (sandbox container).
// No iOS shell copied. UNVERIFIED-ON-APPLE.

enum MacSoundPanel662 {
    static let panelId = "sound"
    static let title = "SOUND"

    enum RowState: Equatable {
        case on
        case off
        case pending
    }

    struct Row: Equatable {
        var id: String
        var title: String
        var detail: String
        var state: RowState
    }

    /// M662-1 row order is fixed: spatial, media,
    /// focus, engine. The engine row is always
    /// pending in this build — never reported on.
    static func rows(
        spatialPreferenceOn: Bool,
        mediaAutoPlayOn: Bool
    ) -> [Row] {
        [
            Row(
                id: "spatial",
                title: "Head-tracked spatial audio",
                detail: spatialPreferenceOn
                    ? "Preference on; applies when a "
                        + "head-tracked route is present."
                    : "Preference off; plain stereo "
                        + "routing.",
                state: spatialPreferenceOn ? .on : .off),
            Row(
                id: "media",
                title: "Object-media auto-play",
                detail: mediaAutoPlayOn
                    ? "Parcel media may auto-play when "
                        + "the entry asks for it."
                    : "Parcel media waits for a manual "
                        + "start.",
                state: mediaAutoPlayOn ? .on : .off),
            Row(
                id: "focus",
                title: "Audio focus",
                detail: "Voice takes focus over media; "
                    + "media recovers after voice ends.",
                state: .on),
            Row(
                id: "engine",
                title: "Sound engine",
                detail: "Engine core (c663) + "
                    + "AVAudioEngine output attach "
                    + "(c664) landed; channel feed + "
                    + "PHASE pending (G-553-mac-1).",
                state: .pending),
        ]
    }

    /// M662-2 summary counts only on/off rows; the
    /// pending engine row never inflates either.
    static func summaryLine(_ rows: [Row]) -> String {
        let on = rows.filter { $0.state == .on }.count
        let off = rows.filter { $0.state == .off }.count
        return "Sound: \(on) on, \(off) off, "
            + "engine pending."
    }

    /// M662-3 spatial preference read: absent key
    /// means the c553 default (on), never off.
    static func spatialPreference(
        stored: Bool?
    ) -> Bool {
        stored ?? MacSpatialSettings553.defaultEnabled
    }
}

struct MacSoundPanelView662: View {
    @State private var mediaStore =
        MacMediaPlaybackSettingsStore()
    @AppStorage(MacSpatialSettings553.preferenceKey)
    private var spatialOn =
        MacSpatialSettings553.defaultEnabled
    // c669: ui-sound preference-key binding.
    @AppStorage(MacUiCueCallSites669.uiSoundsOnKey)
    private var uiSoundsOn = true
    @AppStorage(
        MacUiCueCallSites669.uiInteractionSoundsOnKey)
    private var uiInteractionSoundsOn = true
    @AppStorage(MacUiCueCallSites669.masterMutedKey)
    private var masterMuted = false
    @AppStorage(MacUiCueCallSites669.uiSoundsVolumeKey)
    private var uiSoundsVolume = 0.7
    // c671: slider value at drag start, so the
    // commit cue compares before/after exactly
    // once (drag ticks never cue).
    @State private var volumeDragStart: Double?

    private var cueSettings:
        MacUiCuePolicy667.Settings {
        MacUiCueCallSites669.settings(
            masterMuted: masterMuted,
            uiSoundsOn: uiSoundsOn,
            uiInteractionSoundsOn:
                uiInteractionSoundsOn,
            uiSoundsVolume: uiSoundsVolume)
    }

    var body: some View {
        let rows = MacSoundPanel662.rows(
            spatialPreferenceOn: spatialOn,
            mediaAutoPlayOn:
                mediaStore.settings.mediaAutoPlayEnable)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(MacSoundPanel662.title)
                    .font(.headline)
                Text(MacSoundPanel662.summaryLine(rows))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Toggle(
                    "Head-tracked spatial audio",
                    isOn: Binding(
                        get: { spatialOn },
                        set: { next in
                            // c668 first cue call
                            // site: plain toggle,
                            // rising on, falling off.
                            spatialOn = next
                            MacUiCueCallSitePlayer669
                                .shared.toggleChanged(
                                    nextOn: next,
                                    settings: cueSettings)
                        }))
                    .help(
                        "Stored preference (default on); "
                            + "applies when a head-tracked "
                            + "output route is present.")
                Toggle(
                    "UI sounds",
                    isOn: Binding(
                        get: { uiSoundsOn },
                        set: { next in
                            uiSoundsOn = next
                            MacUiCueCallSitePlayer669
                                .shared.toggleChanged(
                                    nextOn: next,
                                    settings: cueSettings)
                        }))
                    .help(
                        "Interface feedback cues; "
                            + "master mute does not "
                            + "silence them.")
                Toggle(
                    "Interaction cues",
                    isOn: Binding(
                        get: { uiInteractionSoundsOn },
                        set: { next in
                            uiInteractionSoundsOn = next
                            MacUiCueCallSitePlayer669
                                .shared.toggleChanged(
                                    nextOn: next,
                                    settings: cueSettings)
                        }))
                    .disabled(
                        !cueSettings
                            .interactionSwitchEnabled)
                    .help(
                        "Panel, menu and toggle cues; "
                            + "available while UI "
                            + "sounds are on.")
                Toggle(
                    "Master mute",
                    isOn: Binding(
                        get: { masterMuted },
                        set: { next in
                            // c669: inverted cue —
                            // muting falls, unmuting
                            // rises, audible either way.
                            masterMuted = next
                            MacUiCueCallSitePlayer669
                                .shared
                                .masterMuteChanged(
                                    nextMuted: next,
                                    settings: cueSettings)
                        }))
                    .help(
                        "Silences world audio; the "
                            + "mute cue itself stays "
                            + "audible.")
                // c671 volume slider row: user drag
                // or keyboard step cues once on
                // commit at the new level; writing
                // the preference elsewhere
                // (restore/reset) bypasses this and
                // stays silent.
                HStack {
                    Text("UI cue volume")
                    Slider(
                        value: $uiSoundsVolume,
                        in: 0...1,
                        onEditingChanged: { editing in
                            if editing {
                                volumeDragStart =
                                    uiSoundsVolume
                            } else if let start =
                                volumeDragStart {
                                volumeDragStart = nil
                                MacUiCueCallSitePlayer671
                                    .shared
                                    .volumeCommitted(
                                        from: start,
                                        to: uiSoundsVolume,
                                        settings:
                                            cueSettings)
                            }
                        })
                        .disabled(
                            !cueSettings
                                .effectiveInteractionOn)
                        .accessibilityLabel(
                            "UI cue volume")
                }
                .help(
                    "Level for interface cues; "
                        + "one preview tick sounds "
                        + "when you let go.")
                ForEach(rows, id: \.id) { row in
                    VStack(
                        alignment: .leading, spacing: 2
                    ) {
                        Text(row.title)
                            .font(.subheadline)
                        Text(row.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Divider()
                MediaPlaybackSettingsView(store: mediaStore)
            }
            .padding(12)
            .frame(
                maxWidth: .infinity,
                alignment: .leading)
        }
        .accessibilityIdentifier("sound-panel-662")
    }
}


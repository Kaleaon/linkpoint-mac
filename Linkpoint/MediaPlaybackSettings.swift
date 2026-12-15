import Foundation
import Observation
import SwiftUI

// MARK: - Object-media auto-play settings (design §6, Phase 5
// playback; mirror cycle 67; Android trunk sessions 267/268/269,
// remote main `5c7f4e60`, local `36ff396`, tree `62bbec66`)
//
// A Swift mirror of the trunk's `Prefs.mediaAutoPlayEnable` +
// `Prefs.mediaTentativeAutoPlay`
// (`app/.../data/Prefs.kt:69-80`, blob `bd83188c…` at remote
// `5c7f4e60`), wired from the session the way the trunk's
// `ViewerHost` wires them
// (`ViewerHost.kt:46-50`: `parcelMediaAutoPlayEnabled = {
// prefs.mediaAutoPlayEnable }`, `tentativeAutoPlay = {
// prefs.mediaTentativeAutoPlay }`).
//
// The viewer's settings (`settings.xml`, pinned at cf58687):
// `ParcelMediaAutoPlayEnable` is S32, default 1 — 0 no autoplay,
// 1 autoplay, 2 ask; the trunk reads it as a boolean, on for 1
// and 2. `MediaTentativeAutoPlay` is Boolean, default 1. Playback
// starts only when the entry's auto_play AND both of these are on
// (`isAutoPlayable`, `llviewermedia.cpp:4091–4096`). Both default
// true here, exactly like the trunk.
//
// macOS parameters (translation, never an iOS copy): the settings
// are per-INSTALL, not per-account — the trunk's `Prefs` is one
// `SharedPreferences` per install, and the shell mirrors that with
// `UserDefaults.standard` (the animesh-settings precedent: four
// plain values with no core file format of their own get
// UserDefaults; a core-format file would get a file). The pane is
// a tab of the app's Settings window (opened from the menu bar,
// ⌘, — the iOS app has no menu bar and no Settings window).
// Mouse + keyboard first: Tab moves through the controls in
// order, Space toggles, Escape closes the Settings window
// (standard macOS behaviour). No touch targets, no safe areas, no
// sheets — a resizable desktop window pane, like the rest of the
// app's settings.
//
// The store is the persistence owner (the Settings pane writes
// it) and the playback adapter is the session surface: the app
// passes the stored settings to the adapter's `applySettings`
// on change and on attach, and the adapter reads them when it
// starts impls (`startObjectMedia`). The settings still persist
// locally with no session — the viewer default (both on) is what
// a fresh install gets, and the adapter's own default matches it,
// so a session that starts before the store loads behaves the
// same either way.

/// The object-media auto-play settings as the macOS shell holds
/// them — a Swift mirror of the trunk's `Prefs` pair, field for
/// field, default for default.
struct MacMediaPlaybackSettings: Equatable {
    /// The viewer's `ParcelMediaAutoPlayEnable` (S32, default 1):
    /// media auto-plays when the entry asks for it and this is
    /// on. The trunk reads it as a boolean, on for 1 and 2.
    var mediaAutoPlayEnable: Bool = true
    /// The viewer's `MediaTentativeAutoPlay` (Boolean, default
    /// 1): the tentative auto-play flag — the second leg of the
    /// three-way AND in `isAutoPlayable`.
    var mediaTentativeAutoPlay: Bool = true

    static let viewerDefaults = MacMediaPlaybackSettings()
}

/// Owns the media auto-play settings in `UserDefaults`: loads
/// the stored values (or the viewer defaults when nothing is
/// stored), persists every change under the trunk's key names
/// (`media_auto_play_enable` / `media_tentative_auto_play`).
@MainActor
@Observable
final class MacMediaPlaybackSettingsStore {
    private(set) var settings: MacMediaPlaybackSettings

    @ObservationIgnored private let defaults: UserDefaults
    private static let autoPlayKey = "media_auto_play_enable"
    private static let tentativeKey = "media_tentative_auto_play"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Self.read(from: defaults)
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings pane; the app passes the new value to
    /// the playback adapter (`applySettings`) so a live session
    /// picks it up at once.
    func update(_ newValue: MacMediaPlaybackSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    private static func read(from defaults: UserDefaults) -> MacMediaPlaybackSettings {
        MacMediaPlaybackSettings(
            mediaAutoPlayEnable: defaults.object(forKey: autoPlayKey) as? Bool ?? true,
            mediaTentativeAutoPlay: defaults.object(forKey: tentativeKey) as? Bool ?? true)
    }

    private func save() {
        defaults.set(settings.mediaAutoPlayEnable, forKey: Self.autoPlayKey)
        defaults.set(settings.mediaTentativeAutoPlay, forKey: Self.tentativeKey)
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)

/// The media auto-play pane of the app's Settings window: the two
/// auto-play flags, both default on. `onChange` fires after every
/// change so the app can push the new settings into the playback
/// adapter at once; the settings still persist locally without a
/// session.
struct MediaPlaybackSettingsView: View {
    var store: MacMediaPlaybackSettingsStore

    var onChange: ((MacMediaPlaybackSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Object-media auto-play") {
                Toggle("Auto-play parcel media", isOn: binding(\.mediaAutoPlayEnable))
                    .help("The viewer's ParcelMediaAutoPlayEnable (default on): media on a prim auto-plays when the entry asks for it and this is on.")
                Toggle("Tentative auto-play", isOn: binding(\.mediaTentativeAutoPlay))
                    .help("The viewer's MediaTentativeAutoPlay (default on): the second leg of the three-way auto-play rule — the entry's auto_play, this flag, and parcel auto-play must all be on before playback starts.")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore auto-play (both flags on).")
            } footer: {
                Text("Playback starts only when the media entry's auto_play and both flags here are on (design §6, Phase 5). Turning either off stops new media from starting on its own — media you start by hand still plays. No video is decoded by this build: the flags gate the playback state machine, and the decoder lands with the plugin layer.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 240)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to UserDefaults and notifies `onChange` so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacMediaPlaybackSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }
}

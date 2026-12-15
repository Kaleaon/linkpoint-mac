import Observation
import SwiftUI

// MARK: - HUD settings (HUD contract §7) — macOS shell side
//
// The shared contract owns the semantic and the default:
//
//     showHudAttachments  "Show HUD Attachments"   default true
//
// (the desktop viewer's `sShowHUDAttachments`; contract §7: the
// switch is a session/render gate — when OFF no overlay pass runs,
// no HUD hit-testing occurs, and clicks pass to the world
// untouched). Base follow-up owed (contract §10): a core-side
// settings home so all shells read one default; until it lands,
// this file mirrors the default in Swift and owns only the macOS
// half — persistence (the AnimeshSettings pattern: per-account
// UserDefaults, the shell owns the file) and the Settings-window
// UI. The gate itself is enforced by the click-routing model in
// `HudSessionAdapter.swift`; the overlay pass it also gates lands
// with the renderer chunk. Nothing here touches the framework.

/// The HUD settings as the macOS shell holds them — a Swift
/// mirror of the contract §7 switch, default for default.
struct MacHudSettings: Codable, Equatable {
    /// "Show HUD Attachments" — the master visibility switch.
    /// Contract default ON. When off, the HUD overlay does not
    /// draw and HUD clicks are never taken: routing falls through
    /// to the world/camera untouched.
    var showHudAttachments: Bool = true

    static let viewerDefaults = MacHudSettings()
}

// MARK: - Persistence (per account, the AnimeshSettings pattern)

/// Owns the HUD settings for one account: loads the stored JSON
/// (or the contract defaults when nothing is stored), persists
/// every change. Settings are per-account, like the saved-account
/// profiles and the animesh settings — they are NOT cleared on
/// disconnect.
@MainActor
@Observable
final class HudSettingsStore {
    private(set) var settings: MacHudSettings

    /// The account these settings belong to (full name) — part of
    /// the UserDefaults key, so two accounts on one Mac keep
    /// separate HUD settings.
    let account: String

    init(account: String, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacHudSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session adapter's routing
    /// model reads the new value on the next click (or the caller
    /// applies it right away — see `HudSettingsView`).
    func update(_ newValue: MacHudSettings) {
        // Equality suppression (c616): an equal value is
        // already loaded/persisted; skip invalidation+write.
        guard newValue != settings else { return }
        settings = newValue
        if let data = try? JSONEncoder().encode(newValue) {
            defaults.set(data, forKey: Self.key(for: account))
        }
    }

    /// Back to the contract defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func key(for account: String) -> String {
        "app.linkpoint.mac.hudSettings.\(account)"
    }

    // True internal: never read by a view (c616 audit).
    @ObservationIgnored private let defaults: UserDefaults
}

// MARK: - Settings UI (menu-bar Settings window, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its HUD UI is a Preferences screen instead).
// Keyboard-first: Tab moves to the toggle, Space flips it, Escape
// closes the Settings window (standard macOS behaviour). No touch
// targets, no safe areas, no sheets — a resizable desktop window
// pane, like the rest of the app's settings.

struct HudSettingsView: View {
    var store: HudSettingsStore

    /// Called after every change so the session cycle can apply
    /// the new gate at once (the routing model takes the value per
    /// click, so this is a convenience, not a requirement). Nil
    /// until a session exists — the setting still persists locally
    /// without one.
    var onChange: ((MacHudSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("HUD attachments") {
                Toggle("Show HUD attachments", isOn: binding(\.showHudAttachments))
                    .help("When off, worn HUDs are not drawn and clicks pass through to the world — no HUD hit-testing happens at all (contract §7).")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore Show HUD attachments on.")
            } footer: {
                Text("One HUD is displayed at a time, fitted and centred on screen (the Lumiya model). Turning this off hides every HUD at once — it is a session gate, not a per-HUD switch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 200)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to UserDefaults and notifies `onChange` so a live
    /// session can apply the new gate at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacHudSettings, Value>) -> Binding<Value> {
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

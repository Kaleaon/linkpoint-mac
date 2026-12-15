import Observation
import SwiftUI

// MARK: - Animation Override settings (U-52, design §14) — macOS shell side
//
// The shared core owns the engine and the set model
// (linkpoint-base `AnimationOverride.kt`, read at base remote
// main f251ca87 — `AoSet` / `AoEngine` / `AoSetSerial`). This
// file mirrors the pane-level half in Swift and owns only the
// macOS half: the per-account selection (which set is active,
// whether the override is enabled) and the settings UI. The
// sets themselves are the core's LLSD-XML files under
// `~/Library/Application Support/Linkpoint/AnimationOverride/<account>/`
// (see `MacAoSetFile`); the selection is two plain values with
// no core file format of their own, so — like the animesh
// settings (U-58), the deliberate counter-example to the
// file-based stores — it lives in UserDefaults, keyed per
// account. The engine calls live in
// `AnimationOverrideSessionAdapter.swift`.
//
// The full editor/floater + ZHAO-II notecard import +
// reading Firestorm sets in place from inventory are
// FOLLOW-UP, not this chunk: this pane is the minimal set
// picker — enable, pick a set, cycle next/previous, read the
// current state and what is playing.

// MARK: - Persistence (per account, UserDefaults)

/// The animation-override selection as the macOS shell holds
/// it — enabled flag + selected set name. The core owns the
/// set contents; this struct owns only which set is active for
/// this account and whether the override runs.
struct MacAnimationOverrideSettings: Codable, Equatable {
    /// Whether the override runs (Firestorm's `mEnabled`).
    /// Viewer default off: a fresh account plays the Linden
    /// animations until the user opts in.
    var enabled: Bool = false

    /// The selected set's name, or nil when none is selected.
    /// The name is the set's in-file name; the file on disk is
    /// `MacAoSetFile.fileURL(for:account:)`.
    var selectedSetName: String? = nil

    static let viewerDefaults = MacAnimationOverrideSettings()
}

/// Owns the animation-override selection for one account:
/// loads the stored selection (or the viewer defaults when
/// nothing is stored), persists every change, and hands the
/// current value to the session adapter when a session
/// connects. The selection is per-account, like the
/// saved-account profiles — it is NOT cleared on disconnect.
@MainActor
@Observable
final class AnimationOverrideSettingsStore {
    private(set) var settings: MacAnimationOverrideSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — part of the UserDefaults key, so
    /// two accounts on one Mac keep separate selections.
    private(set) var account: String?

    init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        if let account,
           let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacAnimationOverrideSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's selection, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's selection must never
    /// leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        if let account,
           let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacAnimationOverrideSettings.self, from: data) {
            settings = stored
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the selection and persist it immediately. Called
    /// from the Settings window; the session adapter picks the
    /// new value up on the next apply (or the caller applies it
    /// right away — see `AnimationOverrideSettingsView`). With
    /// no account (signed out) the value still updates in
    /// memory but is not written anywhere — there is no account
    /// to file it under.
    func update(_ newValue: MacAnimationOverrideSettings) {
        guard newValue != settings else { return }
        settings = newValue
        if let account,
           let data = try? JSONEncoder().encode(newValue) {
            defaults.set(data, forKey: Self.key(for: account))
        }
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func key(for account: String) -> String {
        "app.linkpoint.mac.animationOverrideSettings.\(account)"
    }

    @ObservationIgnored private let defaults: UserDefaults
}

// MARK: - Settings UI (menu-bar Settings window, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and no
// Settings window; its AO UI is a Preferences screen instead).
// Mouse + keyboard first: Tab moves through the controls in order,
// the picker takes arrow keys, Return commits a picked set,
// Escape closes the Settings window (standard macOS behaviour).
// No touch targets, no safe areas, no sheets — a resizable desktop
// window pane, like the rest of the app's settings. The Camera /
// Animesh / Macro panes are the pattern; this pane does not copy
// iOS — iOS has no equivalent pane to copy from.

struct AnimationOverrideSettingsView: View {
    var store: AnimationOverrideSettingsStore
    @ObservedObject var adapter: MacAnimationOverrideSessionAdapter

    /// Called after every change so the session cycle can push
    /// the new selection into the connected session
    /// (`setAnimationOverrideEnabled` / `selectAoSet`). Nil
    /// until a session exists — the selection still persists
    /// locally without one.
    var onChange: ((MacAnimationOverrideSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Animation override") {
                Toggle("Enable animation override", isOn: binding(\.enabled))
                    .help("Replace the built-in animations with the selected set's (U-52). Enabling starts the Always animations and stops the overridden built-in on the grid — and only there (Firestorm enable():796).")
                Picker("Set", selection: setBinding) {
                    Text("None").tag(String?.none)
                    ForEach(adapter.availableSetNames(), id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
                .help("The AO set to play. Sets are the core's LLSD files under ~/Library/Application Support/Linkpoint/AnimationOverride/<account>/ — the full editor and ZHAO-II import are follow-up, not this pane.")
                HStack {
                    Button("Previous stand") {
                        adapter.cyclePrevious()
                    }
                    .help("Cycle the active state's step backward (Firestorm cycle PREVIOUS).")
                    .disabled(!adapter.isConnected || !store.settings.enabled)
                    Button("Next stand") {
                        adapter.cycleNext()
                    }
                    .help("Cycle the active state's step forward (Firestorm cycle NEXT).")
                    .disabled(!adapter.isConnected || !store.settings.enabled)
                }
            }

            Section("Now playing") {
                if adapter.isConnected {
                    Text("State: \(adapter.currentState?.displayName ?? "—")")
                    Text("Playing: \(playingSummary)")
                    if let error = adapter.lastError {
                        Text(error)
                            .foregroundStyle(.red)
                    }
                } else {
                    Text("Not connected — the override applies once a session exists.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Turn the override off and deselect the set.")
            } footer: {
                Text("The override watches your own avatar's animations only, and replaces the built-in ones with the set's steps and tracks. The toggle and set picker persist without a session and apply on connect (the LOD precedent). The editor, the set floater, ZHAO-II notecard import, and reading Firestorm sets in place from inventory are follow-up.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 280)
    }

    private var playingSummary: String {
        if adapter.playing.isEmpty { return "—" }
        if adapter.playing.count <= 3 { return adapter.playing.joined(separator: ", ") }
        return "\(adapter.playing.prefix(3).joined(separator: ", ")) (+\(adapter.playing.count - 3) more)"
    }

    /// A binding onto one field of the stored selection: writes
    /// through to UserDefaults and notifies `onChange` so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacAnimationOverrideSettings, Value>) -> Binding<Value> {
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

    /// A binding onto the selected set name: writes through to
    /// UserDefaults and notifies `onChange` so a live session
    /// can apply the new value at once (the app's onChange
    /// closure is the push seam — this view never calls the
    /// adapter's verbs itself, except the Cycle buttons below,
    /// which are actions, not state).
    private var setBinding: Binding<String?> {
        Binding(
            get: { store.settings.selectedSetName },
            set: { newValue in
                var next = store.settings
                next.selectedSetName = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }
}

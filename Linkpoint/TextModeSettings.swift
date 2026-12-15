import Foundation
import Observation
import SwiftUI

// MARK: - Text-mode settings (U-60, design §14) — macOS shell side
//
// The shared core owns the shape, the viewer default, and the
// file format (linkpoint-base `core/mode/TextModeSettings.kt` —
// read at base HEAD 608cccb "U-60 text-only client mode record"):
//
//     noAssetFetch    no_asset_fetch    default false
//
// This file mirrors that shape in Swift and owns only the macOS
// half: persistence (the D56.5 pattern — the shell owns the file,
// the core owns the format) and the settings UI. The settings file
// is written in the core's exact `# linkpoint-text-mode-settings
// v1` format, line for line, so the same file round-trips through
// core `TextModeSettings.parse` — the shell never invents its own
// format. Enforcement (the download gates in the Animation /
// Material / Mesh / Gesture fetchers and the TextureData /
// SoundFetcher / AssetFetcher early-returns) and the
// `updateTextModeSettings` call live in
// `TextModeSessionAdapter.swift`. Nothing here touches the
// framework, so this file compiles without it; the adapter and the
// text-mode window are the only files that need the built
// framework.
//
// What the setting does (D60.4 — the downloads-only rule): when
// on, the session never fetches a scene asset it cannot show —
// no object textures, no meshes, no materials, no animation
// assets, no sounds, no gesture assets. ObjectUpdate still flows
// into the SceneStore and the `nearby` list, so the text shell
// keeps its world model; nothing is replaced with a placeholder
// asset. The setting is per-account and survives disconnect
// (base `ViewerSession._textModeSettings` is a plain session
// flow, set by the shell — the shell re-applies it on connect).
//
// The Radegast model (design §14, U-60 survey): a full
// non-graphical client — chat, IM, inventory, groups, teleports,
// search, all without 3D — and the only route to a
// screen-reader-usable Second Life. macOS is the natural home of
// the native SwiftUI text shell: VoiceOver comes largely free
// from native controls. This cycle lands the settings pane + the
// verb UI; the full SwiftUI text shell (Chat / Friends / Groups /
// Inventory / Search / Map tabs) is follow-up, not this chunk.
//
// macOS file-access conventions: per-account data lives in the
// app's Application Support container —
// `~/Library/Application Support/Linkpoint/TextMode/<account>/` —
// created by the app itself, so no new sandbox entitlement and no
// security-scoped bookmark is needed for this one file.

/// The text-mode settings as the macOS shell holds them — a Swift
/// mirror of base `TextModeSettings`, field for field, default for
/// default. Send it to the core through
/// `LinkpointBaseTextModeAdapter.applySettings(_:)`; never hand
/// the shell's copy to the session directly.
struct MacTextModeSettings: Codable, Equatable {
    /// Skip every scene-asset download (textures, meshes,
    /// materials, animations, sounds, gestures). Viewer default
    /// off: a fresh account fetches everything, exactly like the
    /// graphical viewer.
    var noAssetFetch: Bool = false

    static let viewerDefaults = MacTextModeSettings()

    /// The core's file format, line for line
    /// (`TextModeSettings.serialize`): the version header, then
    /// one `key=value` line per field, in the core's order. The
    /// closing `"""` on its own line leaves the trailing newline
    /// the core's `appendLine` writes — the two serializations
    /// are byte-identical for the same value.
    func serialize() -> String {
        """
        # linkpoint-text-mode-settings v1
        no_asset_fetch=\(noAssetFetch)
        """
    }

    /// Parses the core's file format with the core's tolerant
    /// rules (`TextModeSettings.parse`): blank lines, `#`
    /// comments and unknown keys are ignored; a missing or
    /// unparseable value fails safe to its default —
    /// `no_asset_fetch` fails safe to false (assets fetch on a
    /// corrupt file, so a bad file can never silently blind the
    /// client). The key match is exact, as in the core; the
    /// value accepts `true` (any case) or `1`, as in the core.
    static func parse(_ text: String) -> MacTextModeSettings {
        var noAssetFetch = viewerDefaults.noAssetFetch
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "no_asset_fetch":
                noAssetFetch = value.lowercased() == "true" || value == "1"
            default:
                continue
            }
        }
        return MacTextModeSettings(noAssetFetch: noAssetFetch)
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the text-mode settings file for one account: loads the
/// stored settings (or the viewer defaults when nothing is
/// stored), persists every change in the core's v1 format. The
/// store is deliberately file-based, not UserDefaults: the
/// settings file is a core-format file the user can read, copy,
/// or hand-edit.
///
/// The store is deliberately file-based for the same reason as
/// the macro settings (U-59): the file is a core-format file the
/// user can read, copy, or hand-edit — and the animesh settings
/// (U-58) are the deliberate counter-example, kept in
/// UserDefaults because they are four plain values with no
/// core file format of their own. Text mode HAS a core format,
/// so it gets a file.
@MainActor
@Observable
final class TextModeSettingsStore {
    private(set) var settings: MacTextModeSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate text-mode settings.
    private(set) var account: String?

    /// The account's TextMode directory. Set alongside the
    /// account (init / setAccount) — stored, not computed, so
    /// init can read it before `settings` is assigned (Swift
    /// forbids touching a computed property on self until every
    /// stored property is initialised).
    @ObservationIgnored private var directory: URL?

    @ObservationIgnored private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("text-mode-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacTextModeSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's settings must never leak
    /// into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("text-mode-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacTextModeSettings.parse(text)
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session adapter picks the new
    /// value up on the next apply (or the caller applies it right
    /// away — see `TextModeSettingsView`). With no account (signed
    /// out) the value still updates in memory but is not written
    /// anywhere — there is no account to file it under.
    func update(_ newValue: MacTextModeSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("TextMode")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own TextMode directory. Same sanitiser as the
    /// macro settings (U-59) — the two stores must agree, so an
    /// account maps to the same directory name in both.
    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    private func save() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("textmode", "could not save text-mode settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its text-mode UI is a Preferences screen
// instead). Mouse + keyboard first: Tab moves through the controls
// in order, Return commits a typed value, Escape closes the
// Settings window (standard macOS behaviour). No touch targets, no
// safe areas, no sheets — a resizable desktop window pane, like
// the rest of the app's settings. This is the FIRST pane of the
// Settings window: the animesh pane (U-58) and the macro pane
// (U-59) were written waiting for it, and wire in when their
// stores gain a `setAccount` like this one's — a follow-up, not
// this chunk.

struct TextModeSettingsView: View {
    var store: TextModeSettingsStore

    /// Called after every change so the session cycle can push the
    /// new settings into the connected session
    /// (`updateTextModeSettings`). Nil until a session exists —
    /// the settings still persist locally without one.
    var onChange: ((MacTextModeSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Text-only client mode") {
                Toggle("Skip scene-asset downloads (text mode)", isOn: binding(\.noAssetFetch))
                    .help("When on, the session never fetches a scene asset it cannot show — no textures, meshes, materials, animations, sounds, or gesture assets (U-60, D60.4).")
                if let account = store.account {
                    Text("Settings for \(account).")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to keep these settings per account — changes now apply to this launch only.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore asset fetching (text mode off).")
            } footer: {
                Text("Text mode gates downloads only: nearby objects, chat, and inventory keep flowing, so the world model stays live while nothing is fetched. Gesture playback needs its asset fetched — playing a gesture while text mode is on reports that it cannot fetch it, instead of failing silently. This is the Radegast half of the viewer: the full text shell (Chat, Friends, Groups, Inventory, Search, Map) is a later chunk, and native controls keep it usable with VoiceOver.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 240)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the settings file and notifies `onChange` so a
    /// live session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacTextModeSettings, Value>) -> Binding<Value> {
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

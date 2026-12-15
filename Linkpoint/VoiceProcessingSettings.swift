import AppKit
import Foundation
import Observation
import SwiftUI

// MARK: - Voice-processing settings (U-62, design §14) — macOS shell side
//
// The "AI noise suppression" half of U-62: the three-setting
// model and the per-account file format, mirrored from the
// landed core (linkpoint-base remote main 17c9be78, record
// a2ebd045; cross-checked against remote main via the GitHub
// raw API — the local base-seed tree is dirty with U-63 WIP):
//
//   voice/VoiceProcessingSettings.kt — the model + the
//     `# linkpoint-voice-processing-settings v1` format
//   ViewerSession.kt:2157 — voiceProcessingSettingsText()
//   VoiceSession.kt applyVoiceProcessing — the engine call
//
// The model is the official viewer's, pinned from
// `llwebrtc.cpp:579-612` @ cf586871 (which builds
// `AudioProcessing::Config` from settings) and the viewer
// `settings.xml` defaults:
//   VoiceEchoCancellation      Boolean, default 1 (on)
//   VoiceAutomaticGainControl  Boolean, default 1 (on)
//   VoiceNoiseSuppressionLevel U32, default 4 (= VeryHigh):
//     None 0 / Low 1 / Moderate 2 / High 3 / VeryHigh 4
//
// This file owns only the macOS half: persistence (the D56.5
// pattern — the shell owns the file, the core owns the
// format) and the Settings-window pane. The settings file is
// written in the core's exact v1 format, line for line, so
// the same file round-trips through core
// `VoiceProcessingSettings.parse` — the shell never invents
// its own format.
//
// What this file is NOT: it builds no DSP. The APM itself is
// the engine's (U-32's half — Apple VoiceProcessingIO +
// `AVAudioSessionModeVoiceChat` on Apple; the engine applies
// these settings where its platform allows, at join and on
// update, via `VoiceEngine.applyVoiceProcessing`, default
// no-op). These settings are the knobs, not the effect — the
// pane says so, and no control here claims to suppress noise
// by itself.
//
// macOS file-access conventions: per-account data lives in
// the app's Application Support container —
// `~/Library/Application Support/Linkpoint/Voice/<account>/`
// — created by the app itself, so no new sandbox entitlement
// and no security-scoped bookmark is needed. The directory
// name is sanitised the same way as the macro (U-59) and
// text-mode (U-60) stores, so an account maps to the same
// directory name in all three.
//
// FIRST XCODE BUILD items: none in this file — it is
// Foundation-only and vector-verified. The session cycle's
// job is the `voiceProcessingHandler` attachment (the core's
// apply path) — see MacVoiceModerationAdapter.

/// The voice-processing settings as the macOS shell holds
/// them — a Swift mirror of base `VoiceProcessingSettings`,
/// field for field, default for default. Send it to the core
/// through the session cycle's `voiceProcessingHandler`; never
/// hand the shell's copy to the session directly.
struct MacVoiceProcessingSettings: Equatable {
    /// Echo cancellation on (viewer `VoiceEchoCancellation`,
    /// default 1).
    var echoCancellation: Bool = true
    /// Automatic gain control on (viewer
    /// `VoiceAutomaticGainControl`, default 1).
    var automaticGainControl: Bool = true
    /// Noise suppression level, 0..4: None 0 / Low 1 /
    /// Moderate 2 / High 3 / VeryHigh 4 (viewer
    /// `VoiceNoiseSuppressionLevel`, default 4). Out-of-range
    /// values clamp on parse.
    var noiseSuppressionLevel: Int = Self.nsVeryHigh

    static let nsNone: Int = 0
    static let nsLow: Int = 1
    static let nsModerate: Int = 2
    static let nsHigh: Int = 3
    static let nsVeryHigh: Int = 4

    /// The level names the viewer uses (None / Low /
    /// Moderate / High / VeryHigh).
    static let levelNames: [Int: String] = [
        nsNone: "None",
        nsLow: "Low",
        nsModerate: "Moderate",
        nsHigh: "High",
        nsVeryHigh: "Very High",
    ]

    static let viewerDefaults = MacVoiceProcessingSettings()

    /// The core's file format, line for line
    /// (`VoiceProcessingSettings.serialize`): the version
    /// header, then one `key=value` line per field, in the
    /// core's order.
    func serialize() -> String {
        """
        # linkpoint-voice-processing-settings v1
        echo_cancellation=\(echoCancellation)
        automatic_gain_control=\(automaticGainControl)
        noise_suppression_level=\(noiseSuppressionLevel)
        """
    }

    /// Parses the core's file format with the core's tolerant
    /// rules (`VoiceProcessingSettings.parse`): blank lines,
    /// `#` comments and unknown keys are ignored; a missing or
    /// unparseable value fails safe to its default, and a
    /// noise level outside 0..4 clamps into range — a bad file
    /// can never silently disable processing.
    static func parse(_ text: String) -> MacVoiceProcessingSettings {
        var echo = viewerDefaults.echoCancellation
        var agc = viewerDefaults.automaticGainControl
        var ns = viewerDefaults.noiseSuppressionLevel
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "echo_cancellation":
                if let parsed = parseBool(value) { echo = parsed }
            case "automatic_gain_control":
                if let parsed = parseBool(value) { agc = parsed }
            case "noise_suppression_level":
                if let parsed = Int(value) {
                    ns = min(max(parsed, nsNone), nsVeryHigh)
                }
            default:
                continue
            }
        }
        return MacVoiceProcessingSettings(
            echoCancellation: echo,
            automaticGainControl: agc,
            noiseSuppressionLevel: ns)
    }

    /// "true"/"1" → true, "false"/"0" → false, anything else
    /// → nil (keep the default).
    private static func parseBool(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return nil
        }
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the voice-processing settings file for one account:
/// loads the stored settings (or the viewer defaults when
/// nothing is stored), persists every change in the core's v1
/// format. Settings are per-account, like the saved-account
/// profiles — they are NOT cleared on disconnect (base
/// `ViewerSession._voiceProcessingSettings` is explicitly
/// "per-account preference, NOT cleared on
/// connect/disconnect").
///
/// The store is deliberately file-based, not UserDefaults:
/// the settings file is a core-format file the user can read,
/// copy, or hand-edit. The directory is the app's Application
/// Support container (see the header note) — no entitlement,
/// no bookmark, no user-selected-file dance.
@MainActor
@Observable
final class MacVoiceProcessingSettingsStore {
    private(set) var settings: MacVoiceProcessingSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two
    /// accounts on one Mac keep separate settings.
    private(set) var account: String?

    /// The account's Voice directory. Set alongside the
    /// account (init / setAccount) — stored, not computed, so
    /// init can read it before `settings` is assigned (Swift
    /// forbids touching a computed property on self until every
    /// stored property is initialised).
    @ObservationIgnored private var directory: URL?

    @ObservationIgnored private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("voice-processing-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacVoiceProcessingSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the
    /// login changes): reloads that account's file, or the
    /// viewer defaults when it has none. A nil account clears
    /// back to the defaults — another account's settings must
    /// never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("voice-processing-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacVoiceProcessingSettings.parse(text)
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings window; the session adapter
    /// picks the new value up on the next apply (or the caller
    /// applies it right away — see
    /// `VoiceProcessingSettingsView`). With no account (signed
    /// out) the value still updates in memory but is not
    /// written anywhere — there is no account to file it under.
    func update(_ newValue: MacVoiceProcessingSettings) {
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
            .appendingPathComponent("Voice")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory
    /// name must never be built from unchecked input: strip
    /// path separators and control characters so the account
    /// can never escape its own Voice directory. Same
    /// sanitiser as the macro (U-59) and text-mode (U-60)
    /// stores — the three stores must agree, so an account
    /// maps to the same directory name in all three.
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
            MacLog.e("voice", "could not save voice-processing settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings
// window (opened from the menu bar, ⌘, — the iOS app has no
// menu bar and no Settings window; its voice-processing UI is
// a Preferences screen instead). Mouse + keyboard first: Tab
// moves through the controls in order, Return commits a typed
// value, Escape closes the Settings window (standard macOS
// behaviour). No touch targets, no safe areas, no sheets — a
// resizable desktop window pane, like the rest of the app's
// settings.

struct VoiceProcessingSettingsView: View {
    var store: MacVoiceProcessingSettingsStore

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session
    /// (`updateVoiceProcessingSettings` / `applyVoiceProcessing`).
    /// Nil until a session exists — the settings still persist
    /// locally without one.
    var onChange: ((MacVoiceProcessingSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Voice processing") {
                Toggle("Echo cancellation", isOn: binding(\.echoCancellation))
                    .help("The viewer's VoiceEchoCancellation (default on). The engine's echo canceller — on Apple, VoiceProcessingIO (U-32's half).")
                Toggle("Automatic gain control", isOn: binding(\.automaticGainControl))
                    .help("The viewer's VoiceAutomaticGainControl (default on). Keeps quiet speakers audible and loud ones level.")
                Picker("Noise suppression", selection: binding(\.noiseSuppressionLevel)) {
                    ForEach(MacVoiceProcessingSettings.nsNone...MacVoiceProcessingSettings.nsVeryHigh, id: \.self) { level in
                        Text(MacVoiceProcessingSettings.levelNames[level] ?? "\(level)").tag(level)
                    }
                }
                .help("The viewer's VoiceNoiseSuppressionLevel (default Very High, 4). None 0 / Low 1 / Moderate 2 / High 3 / Very High 4 — the WebRTC audio-processing config the engine builds (llwebrtc.cpp:579-612).")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore echo cancellation on, automatic gain control on, noise suppression Very High (4).")
            } footer: {
                Text("These are the knobs, not the effect: the noise suppression itself runs in the voice engine (Apple VoiceProcessingIO, U-32's half), which applies these settings when a voice session joins and whenever they change. Nothing here claims to suppress noise by itself.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the settings file and notifies `onChange` so
    /// a live session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacVoiceProcessingSettings, Value>) -> Binding<Value> {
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

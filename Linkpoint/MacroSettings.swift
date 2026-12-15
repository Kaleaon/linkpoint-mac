import AppKit
import Foundation
import Observation
import SwiftUI

// MARK: - Macro settings (U-59, design §14) — macOS shell side
//
// The shared core owns the shape, the viewer defaults, and the
// file format (linkpoint-base `core/macro/MacroEngine.kt`,
// `MacroSettings` — read at base HEAD e33eb54 "U-59 Lua scripting /
// automation core side"):
//
//     automationScriptName  automation_script     default "automation.macro"
//     commandPrefix         command_prefix        default "/lua"
//     acceptLslCommands     accept_lsl_commands   default false
//     lslCommandPrefix      lsl_command_prefix    default "/lua"
//     maxStepsPerRun        max_steps_per_run     default 1000
//
// This file mirrors that shape in Swift and owns only the macOS
// half: persistence (the D56.5 pattern — the shell owns the file,
// the core owns the format) and the settings UI. The settings file
// is written in the core's exact `# linkpoint-macro-settings v1`
// format, line for line, so the same file round-trips through core
// `MacroSettings.parse` — the shell never invents its own format.
// The automation script file lives beside it. Enforcement (the
// `MacroEnforcement` gate, the LSL trust check, the step budget)
// and the `updateMacroSettings` / `runMacro` / `runMacroCommand`
// calls live in `MacroSessionAdapter.swift`. Nothing here touches
// the framework, so this file compiles without it; the adapter and
// the console are the only files that need the built framework.
//
// macOS file-access conventions: per-account data lives in the
// app's Application Support container —
// `~/Library/Application Support/Linkpoint/Macros/<account>/` —
// created by the app itself, so no new sandbox entitlement and no
// security-scoped bookmark is needed for these two files. Choosing
// a script file OUTSIDE that directory (an open panel + bookmark)
// is a follow-up, not this chunk: it needs the user-selected
// read/write entitlement and bookmark persistence, and the core
// only ever receives the script TEXT, never a path.
//
// Keychain: there is NO secret in this chunk, so nothing here uses
// the Keychain. The LSL command prefix looks password-like (Cool
// VL calls it the "password"), but it is a command filter string,
// not a credential: it is only ever compared against the start of
// an `llOwnerSay` line, it grants nothing on its own, and the real
// protection is the channel being OFF by default (`acceptLslCommands
// = false`) with an explicit opt-in. Storing it in the Keychain
// would be security theatre — it lives in the settings file in
// plaintext by design, exactly as the core's format writes it.

/// The macro settings as the macOS shell holds them — a Swift
/// mirror of base `MacroSettings`, field for field, default for
/// default. Send it to the core through
/// `LinkpointBaseMacroAdapter.applySettings(_:)`; never hand the
/// shell's copy to the session directly.
struct MacMacroSettings: Codable, Equatable {
    /// The automation script's file name (a macro script, not Lua
    /// — so not `automation.lua`). Resolved inside the account's
    /// Macros directory by `MacroSettingsStore`.
    var automationScriptName: String = "automation.macro"

    /// The chat-bar / console command prefix (Cool VL's `/lua`,
    /// kept for familiarity).
    var commandPrefix: String = "/lua"

    /// Whether an in-world object may drive the viewer via
    /// `llOwnerSay("<prefix> ...")`. OFF by default (D59.3):
    /// another resident's object must not be able to drive the
    /// user's viewer without an explicit opt-in.
    var acceptLslCommands: Bool = false

    /// The LSL command prefix — the "password", as in Cool VL.
    /// Only compared against incoming LSL lines; not a credential
    /// (see the Keychain note above).
    var lslCommandPrefix: String = "/lua"

    /// The watchdog step budget per run (D59.4). `wait` costs 1
    /// step, not its seconds.
    var maxStepsPerRun: Int = 1000

    static let viewerDefaults = MacMacroSettings()

    /// The step-budget clamp the UI enforces: the core clamps to
    /// 1...100000 on parse, and the UI clamps to the same range so
    /// a typed value can never disagree with the file.
    static let maxStepsRange: ClosedRange<Int> = 1...100_000
    static let maxStepsStep: Int = 100

    /// The core's file format, line for line
    /// (`MacroSettings.serialize`): the version header, then one
    /// `key=value` line per field, in the core's order.
    func serialize() -> String {
        """
        # linkpoint-macro-settings v1
        automation_script=\(automationScriptName)
        command_prefix=\(commandPrefix)
        accept_lsl_commands=\(acceptLslCommands)
        lsl_command_prefix=\(lslCommandPrefix)
        max_steps_per_run=\(maxStepsPerRun)
        """
    }

    /// Parses the core's file format with the core's tolerant rules
    /// (`MacroSettings.parse`): blank lines, `#` comments and
    /// unknown keys are ignored; a missing or unparseable value
    /// fails safe to its default — `accept_lsl_commands` fails safe
    /// to false (the channel stays OFF on a corrupt file) and
    /// `max_steps_per_run` is clamped to 1...100000.
    static func parse(_ text: String) -> MacMacroSettings {
        var script = viewerDefaults.automationScriptName
        var prefix = viewerDefaults.commandPrefix
        var acceptLsl = false
        var lslPrefix = viewerDefaults.lslCommandPrefix
        var maxSteps = viewerDefaults.maxStepsPerRun
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "automation_script":
                if !value.isEmpty { script = value }
            case "command_prefix":
                if !value.isEmpty { prefix = value }
            case "accept_lsl_commands":
                acceptLsl = value.lowercased() == "true" || value == "1"
            case "lsl_command_prefix":
                if !value.isEmpty { lslPrefix = value }
            case "max_steps_per_run":
                if let steps = Int(value) {
                    maxSteps = min(max(steps, 1), 100_000)
                }
            default:
                continue
            }
        }
        return MacMacroSettings(
            automationScriptName: script,
            commandPrefix: prefix,
            acceptLslCommands: acceptLsl,
            lslCommandPrefix: lslPrefix,
            maxStepsPerRun: maxSteps)
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the macro settings AND the automation script file for one
/// account: loads the stored settings (or the viewer defaults when
/// nothing is stored), persists every change in the core's v1
/// format, and loads/saves the automation script text. Settings
/// are per-account, like the saved-account profiles — they are NOT
/// cleared on disconnect (base `ViewerSession._macroSettings` is
/// explicitly "per-account preference, NOT cleared on
/// connect/disconnect").
///
/// The store is deliberately file-based, not UserDefaults: the
/// settings file is a core-format file the user can read, copy, or
/// hand-edit, and the script file is a plain text file the user can
/// open in any editor. The directory is the app's Application
/// Support container (see the header note) — no entitlement, no
/// bookmark, no user-selected-file dance for these two files.
@MainActor
@Observable
final class MacroSettingsStore {
    private(set) var settings: MacMacroSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate settings and scripts.
    let account: String

    /// The account's Macros directory. Created on first save, not
    /// on init — merely opening the console must not write files.
    @ObservationIgnored let directory: URL

    @ObservationIgnored private let settingsURL: URL

    /// The automation script file: the settings' script name
    /// resolved inside the account's Macros directory. Renaming
    /// the script in settings moves the file the console runs —
    /// the OLD file is left in place, never deleted (the user's
    /// script is theirs; a rename must not destroy it).
    var scriptURL: URL {
        directory.appendingPathComponent(settings.automationScriptName)
    }

    var scriptFileName: String { settings.automationScriptName }

    init(account: String) {
        self.account = account
        self.directory = Self.directory(for: account)
        self.settingsURL = directory.appendingPathComponent("macro-settings.txt")
        if let text = try? String(contentsOf: settingsURL, encoding: .utf8) {
            self.settings = MacMacroSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session adapter picks the new
    /// value up on the next apply (or the caller applies it right
    /// away — see `MacroSettingsView`).
    func update(_ newValue: MacMacroSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    /// The automation script's current text, or "" when the file
    /// does not exist yet (a fresh account has no script — that is
    /// normal, not an error; the console starts from an empty
    /// editor).
    func loadScript() -> String {
        (try? String(contentsOf: scriptURL, encoding: .utf8)) ?? ""
    }

    /// Write the script text to the account's script file,
    /// creating the directory first. The file is the source of
    /// truth: the console saves, then runs what it saved.
    func saveScript(_ text: String) {
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try text.write(to: scriptURL, atomically: true, encoding: .utf8)
        } catch {
            // The console reports a save failure as an error line
            // when it next runs; the store itself never throws out
            // of a UI action. The file is app-owned data, not a
            // credential — a failed save is a bug to surface, not
            // a secret to hide.
            MacLog.e("macro", "could not save macro script \(scriptURL.path)", error: error)
        }
    }

    /// Open the script file in the Finder (selected), so the user
    /// can open it in their own editor. No file is created by
    /// revealing — a missing script simply has nothing to select,
    /// so save an empty file first.
    func revealScriptInFinder() {
        if !FileManager.default.fileExists(atPath: scriptURL.path) {
            saveScript("")
        }
        NSWorkspace.shared.activateFileViewerSelecting([scriptURL])
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Macros")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own Macros directory.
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
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("macro", "could not save macro settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its macro UI is a Preferences screen
// instead). Mouse + keyboard first: Tab moves through the controls
// in order, Return commits a typed value, Escape closes the
// Settings window (standard macOS behaviour). No touch targets, no
// safe areas, no sheets — a resizable desktop window pane, like
// the rest of the app's settings. The Settings window itself does
// not exist yet (same as the animesh pane) — this view is the pane
// waiting for it.

struct MacroSettingsView: View {
    var store: MacroSettingsStore

    /// Called after every change so the session cycle can push the
    /// new settings into the connected session
    /// (`updateMacroSettings`). Nil until a session exists — the
    /// settings still persist locally without one.
    var onChange: ((MacMacroSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Automation script") {
                TextField("Script file name", text: binding(\.automationScriptName))
                    .help("The automation script's file name, inside this account's Macros folder (~/Library/Application Support/Linkpoint/Macros/<account>/). The script runs at the console's Run Script — it is a macro script, not Lua.")
                Stepper(
                    "Max steps per run: \(store.settings.maxStepsPerRun)",
                    value: binding(\.maxStepsPerRun),
                    in: MacMacroSettings.maxStepsRange,
                    step: MacMacroSettings.maxStepsStep
                )
                .help("The watchdog step budget per run (D59.4). wait costs 1 step, not its seconds. The core clamps this to 1…100,000.")
            }

            Section("Command prefix") {
                TextField("Console / chat prefix", text: binding(\.commandPrefix))
                    .help("The prefix that marks a chat-bar or console line as a macro command (Cool VL's /lua, kept for familiarity). The core strips it when present; a bare command runs too.")
            }

            Section("In-world objects (LSL)") {
                Toggle("Accept commands from in-world objects", isOn: binding(\.acceptLslCommands))
                    .help("OFF by default (D59.3): another resident's object must not be able to drive this viewer without an explicit opt-in. Turning this on lets an object drive the viewer with llOwnerSay(\"<prefix> ...\").")
                TextField("LSL command prefix", text: binding(\.lslCommandPrefix))
                    .disabled(!store.settings.acceptLslCommands)
                    .help("The LSL command prefix — the \"password\", as in Cool VL. It is a command filter string, not a credential: it only has to match the start of an llOwnerSay line, and the channel is OFF unless the toggle above is on.")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore automation.macro, /lua, LSL off, 1000 steps.")
            } footer: {
                Text("Macros are user-driven, not unattended botting: every macro action routes through the same enforcement points as the equivalent manual action (U-42 duty, §15 R-07), and unsafe sources (LSL, D-Bus) may only print and chat. The v1 grammar has no variables, conditionals, or loops — a script that tries them fails to parse, and the console shows the error with its line number.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the settings file and notifies `onChange` so a
    /// live session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacMacroSettings, Value>) -> Binding<Value> {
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

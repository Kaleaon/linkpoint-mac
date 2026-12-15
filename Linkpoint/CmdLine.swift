import Foundation
import Observation
import SwiftUI

// MARK: - CmdLine (U-65, design §14) — macOS shell side
//
// The shared core owns the word table, the parsing, the
// evaluator, and the dispatch (linkpoint-base
// `core/cmdline/CmdLine.kt` — read at base HEAD aeda00d "U-65
// Omnifilter + CmdLine (CORE side)", remote main 679aebeb;
// `ViewerSession.sendChatLine` / `runChatCommand`,
// ViewerSession.kt:5547-5779). This file mirrors that shape
// in Swift and owns only the macOS half: the per-word settings
// model + file (the line format is trivially reproducible,
// the MacroSettings precedent), the store, and the composer's
// pipeline order. The session verbs live in
// CmdLineSessionAdapter.swift. Nothing here touches the
// framework directly, so this file compiles without it.
//
// macOS parameters: the composer is the chat bar the session
// screen will gain — mouse + keyboard first (Return submits,
// the pipeline runs on Enter, results report as system lines
// in the chat pane). There is no chat composer in the mac
// shell yet (no `sendChat` call site exists in this tree), so
// `MacChatComposer` is the pipeline the future composer calls,
// and the adapter's `sendChatLine` is its one call — the
// CmdLine word match itself lives in the core, never here.
// The dispatch order is Firestorm's, with the Linkpoint `/lua`
// check first (WinUI spec §6.1).
//
// D-U65-M4 (no Swift re-implementation of dispatch): the shell
// never matches a word, never evaluates `calc`, never rolls
// `rolld`, never parses a position — `sendChatLine` does all
// of it in the core, including the offline local verbs (calc,
// rolld, clrchat, cpcampos work offline) and the "Not
// connected" reports. The pure helpers below (`firstWord` /
// `argsAfter`) exist only so the composer can classify a line
// for its own UI (macro vs chat) without calling the core —
// they never decide whether a line is a command.

// MARK: - Commands (core `CmdLine.Command`, 20 v1 words)

/// The 20 v1 CmdLine commands, in the core's dispatch order.
/// `defaultWord` is Firestorm 7.2.5's shipped default from
/// `settings.xml` (the core's `Command.defaultWord`). A word
/// is user-configurable — the settings map holds one string
/// per command, and an empty word disables that command (it
/// can never match, same as Firestorm's empty
/// `FSCmdLineCamBookmark`).
enum MacCmdLineCommand: String, CaseIterable, Identifiable {
    case teleportPosition = "TELEPORT_POSITION"
    case teleportHeight = "TELEPORT_HEIGHT"
    case teleportGround = "TELEPORT_GROUND"
    case teleportHome = "TELEPORT_HOME"
    case teleportRegion = "TELEPORT_REGION"
    case drawDistance = "DRAW_DISTANCE"
    case uuidToName = "UUID_TO_NAME"
    case offerTeleport = "OFFER_TELEPORT"
    case calc = "CALC"
    case cameraCopy = "CAMERA_COPY"
    case cameraPaste = "CAMERA_PASTE"
    case dice = "DICE"
    case bandwidth = "BANDWIDTH"
    case animationOverride = "ANIMATION_OVERRIDE"
    case clearChat = "CLEAR_CHAT"
    case teleportToCamera = "TELEPORT_TO_CAMERA"
    case teleportToPerson = "TELEPORT_TO_PERSON"
    case touch = "TOUCH"
    case sitOn = "SIT_ON"
    case standUp = "STAND_UP"

    var id: String { rawValue }

    /// Firestorm 7.2.5's shipped default word.
    var defaultWord: String {
        switch self {
        case .teleportPosition: return "gtp"
        case .teleportHeight: return "gth"
        case .teleportGround: return "flr"
        case .teleportHome: return "tph"
        case .teleportRegion: return "mapto"
        case .drawDistance: return "dd"
        case .uuidToName: return "key2name"
        case .offerTeleport: return "offertp"
        case .calc: return "calc"
        case .cameraCopy: return "cpcampos"
        case .cameraPaste: return "pstcampos"
        case .dice: return "rolld"
        case .bandwidth: return "bw"
        case .animationOverride: return "cao"
        case .clearChat: return "clrchat"
        case .teleportToCamera: return "tp2cam"
        case .teleportToPerson: return "tp2"
        case .touch: return "/touch"
        case .sitOn: return "/siton"
        case .standUp: return "/standup"
        }
    }

    /// What the word does, for the Settings pane's word list.
    var summary: String {
        switch self {
        case .teleportPosition: return "Teleport to position: gtp <x> <y> [z]"
        case .teleportHeight: return "Teleport to height: gth <height>"
        case .teleportGround: return "Teleport to ground: flr"
        case .teleportHome: return "Teleport home: tph"
        case .teleportRegion: return "Teleport to region: mapto <region>"
        case .drawDistance: return "Draw distance: dd [metres] (16–1024, +n/−n relative)"
        case .uuidToName: return "UUID → name: key2name <uuid>"
        case .offerTeleport: return "Offer teleport: offertp [partial name]"
        case .calc: return "Calculator: calc <expression>"
        case .cameraCopy: return "Copy camera as pos|focus|roll: cpcampos"
        case .cameraPaste: return "Paste camera: pstcampos <x,y,z|x,y,z|roll>"
        case .dice: return "Dice: rolld [dice] [faces] (default 1d6)"
        case .bandwidth: return "Bandwidth: bw [kbps] (50–3000)"
        case .animationOverride: return "Animation override: cao on|off"
        case .clearChat: return "Clear the chat pane: clrchat"
        case .teleportToCamera: return "Teleport to camera: tp2cam"
        case .teleportToPerson: return "Teleport to a person: tp2 <partial name>"
        case .touch: return "Touch an object: /touch <uuid>"
        case .sitOn: return "Sit on the ground: /siton"
        case .standUp: return "Stand up: /standup"
        }
    }

    /// Whether the word needs a live connection (the core
    /// reports "Not connected" while offline; the local verbs
    /// — calc, rolld, clrchat, cpcampos — work offline).
    var needsConnection: Bool {
        switch self {
        case .calc, .dice, .clearChat, .cameraCopy: return false
        default: return true
        }
    }
}

// MARK: - Settings (core `CmdLineSettings`)

/// The CmdLine settings as the macOS shell holds them — a
/// Swift mirror of base `CmdLineSettings`, word for word,
/// default for default. Send it to the core through
/// `LinkpointBaseCmdLineAdapter.applySettings(_:)`; never hand
/// the shell's copy to the session directly.
struct MacCmdLineSettings: Codable, Equatable {
    /// The `FSCmdLine` master toggle, shipped ON (the survey).
    /// OFF means the composer skips the CmdLine step entirely:
    /// every line goes to chat (the `/lua` check still runs —
    /// U-59 is independent of this toggle).
    var enabled: Bool = true

    /// One word per command, keyed by the command id
    /// (`TELEPORT_POSITION`, ...). An empty word disables that
    /// command (it can never match).
    var words: [String: String] = MacCmdLineCommand.allCases.reduce(into: [:]) {
        $0[$1.rawValue] = $1.defaultWord
    }

    static let viewerDefaults = MacCmdLineSettings()

    /// The word for a command ("" when the command is disabled
    /// by configuration).
    func word(_ command: MacCmdLineCommand) -> String {
        words[command.rawValue] ?? command.defaultWord
    }

    /// The command a word invokes, or nil when no command uses
    /// that word. First-word-match wins on a word collision
    /// (the core's `commandForWord`).
    func commandForWord(_ word: String) -> MacCmdLineCommand? {
        MacCmdLineCommand.allCases.first { self.word($0) == word }
    }

    /// The core's file format, line for line
    /// (`CmdLineSettings.serialize`): the version header, then
    /// `enabled=` + one `word.<command-id>=<word>` per command,
    /// in the core's order.
    func serialize() -> String {
        var lines = ["# linkpoint-cmdline v1", "enabled=\(enabled)"]
        for command in MacCmdLineCommand.allCases {
            lines.append("word.\(command.rawValue)=\(word(command))")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Parses the core's file format with the core's tolerant
    /// rules (`CmdLineSettings.parse`): blank lines, `#`
    /// comments and unknown keys are ignored; a missing word
    /// falls back to its Firestorm default; an empty word
    /// disables that command.
    static func parse(_ text: String) -> MacCmdLineSettings {
        var enabled = true
        var words = MacCmdLineCommand.allCases.reduce(into: [String: String]()) {
            $0[$1.rawValue] = $1.defaultWord
        }
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if key == "enabled" {
                enabled = value.lowercased() == "true" || value == "1"
            } else if key.hasPrefix("word.") {
                let id = String(key.dropFirst("word.".count))
                if words[id] != nil {
                    words[id] = value
                }
            }
        }
        return MacCmdLineSettings(enabled: enabled, words: words)
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the CmdLine settings file for one account — the
/// `MacMacroSettingsStore` shape, same directory pattern as
/// the Omnifilter store: `~/Library/Application
/// Support/Linkpoint/CmdLine/<account>/cmdline-settings.txt`.
/// Settings are per-account and survive disconnect (base
/// `ViewerSession._cmdLineSettings` is a per-account
/// preference, like the macro settings).
@MainActor
@Observable
final class MacCmdLineStore {
    private(set) var settings: MacCmdLineSettings

    private(set) var account: String?

    @ObservationIgnored private(set) var directory: URL
    @ObservationIgnored private var settingsURL: URL

    init(account: String? = nil) {
        self.account = account
        self.directory = Self.directory(for: account)
        self.settingsURL = directory.appendingPathComponent("cmdline-settings.txt")
        if let text = try? String(contentsOf: settingsURL, encoding: .utf8) {
            self.settings = MacCmdLineSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Re-point the store at a new account (login/logout):
    /// reloads that account's file (or the defaults), so
    /// another account's words never leak into the pane.
    /// Signed out (nil) it holds the viewer defaults and
    /// writes nothing.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        // Repoint the file too: previously directory/
        // settingsURL stayed on the init account, so
        // save()/loadFileText() hit the wrong account.
        directory = Self.directory(for: account)
        settingsURL = directory.appendingPathComponent("cmdline-settings.txt")
        let newSettingsURL = settingsURL
        if let text = try? String(contentsOf: newSettingsURL, encoding: .utf8) {
            self.settings = MacCmdLineSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings pane; the session adapter
    /// picks the new value up on the next apply (or the caller
    /// applies it right away).
    func update(_ newValue: MacCmdLineSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults (ON, Firestorm words),
    /// persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    /// The file's current text, if it can be read — the
    /// session cycle's load path (adapter
    /// `loadCmdLineSettings(text:)` takes the text).
    func loadFileText() -> String? {
        try? String(contentsOf: settingsURL, encoding: .utf8)
    }

    static func directory(for account: String?) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("CmdLine")
            .appendingPathComponent(MacOmnifilterStore.sanitizedAccount(account))
    }

    private func save() {
        guard account != nil else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("cmdline", "could not save cmdline settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - The composer's pipeline (WinUI spec §6.1)

/// What the composer does with one chat-bar line, before the
/// core sees it. The pipeline order is Firestorm's, with the
/// Linkpoint `/lua` check first:
///
///   1. Trim. Empty after trim → nothing happens (existing
///      `sendChat` behaviour).
///   2. `/lua` prefix (U-59). A line starting with the
///      configured prefix (default `/lua`) is a macro line,
///      never chat, never a CmdLine word — it runs through
///      `runMacroCommand(text, MacroSource.CHAT_LINE)`.
///   3. Chat-type triggers (`/me`, `/shout`, `/1` gestures).
///      RESERVED — the triggers are the session-window spec's
///      §2 gap (WinUI spec G-U65-13); the composer preserves
///      the step and never reorders around its absence.
///   4. Gesture expansion (when it exists). RESERVED — no
///      gesture expansion exists in the composer today (U-60
///      is playback, not expansion, G-U65-20).
///   5. CmdLine word match — IN THE CORE
///      (`ViewerSession.sendChatLine`): the first word is
///      looked up in the command-word table; a match consumes
///      the line and the result reports as a local system
///      line; a word that is not in the table falls through
///      to chat (D-U65-4).
///   6. Send as chat (`sendChat`, Say on channel 0).
///
/// `classify` performs steps 1–2 only — the shell's half.
/// Steps 3–4 are reserved gaps, step 5–6 are the core's
/// `sendChatLine`, which the adapter calls. A line whose first
/// word is a CmdLine word is classified `.chat` here (the
/// core decides it is a command); the composer must never
/// pre-empt the core's word table.
enum MacComposerLine: Equatable {
    /// Nothing after trim — nothing happens.
    case empty
    /// A macro line: the text after the `/lua` prefix is
    /// stripped by the core (`runMacroCommand` strips the
    /// configured prefix when present); the shell passes the
    /// whole line through.
    case macro(String)
    /// An ordinary line — hand to the core's `sendChatLine`
    /// (CmdLine match + chat send, steps 5–6).
    case chat(String)
}

enum MacChatComposer {
    /// Classify one chat-bar line: trim, then the `/lua`
    /// prefix check. Case sensitivity of the prefix match is
    /// the core's (`runMacroCommand` strips the configured
    /// prefix when present — the shell matches the prefix
    /// exactly, as configured).
    static func classify(_ line: String, macroPrefix: String) -> MacComposerLine {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        if !macroPrefix.isEmpty && trimmed.hasPrefix(macroPrefix) {
            return .macro(trimmed)
        }
        return .chat(trimmed)
    }

    /// The first word of a trimmed line ("" for a blank line)
    /// — the core's `CmdLine.firstWord`, mirrored here for the
    /// composer's own UI only (D-U65-M4: it never decides
    /// whether a line is a command).
    static func firstWord(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        return trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init) ?? ""
    }

    /// Everything after the first word, trimmed — the core's
    /// `CmdLine.argsAfter`, same restriction as `firstWord`.
    static func argsAfter(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = firstWord(trimmed)
        if first.isEmpty { return "" }
        return String(trimmed.dropFirst(first.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - CmdLine results (core `CmdLineResult`)

/// The result of running one chat-bar line as a CmdLine
/// command. Mirrors base `CmdLineResult`: `Consumed` carries
/// the local report line (the line is never sent as chat),
/// `NotACommand` means the line is ordinary chat, `Disabled`
/// means CmdLine is off and the line is sent as chat.
enum MacCmdLineResult: Equatable {
    case consumed(String)
    case notACommand
    case disabled
}

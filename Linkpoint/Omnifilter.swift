import Foundation
import Observation
import SwiftUI

// MARK: - Omnifilter (U-65, design §14) — macOS shell side
//
// The shared core owns the rule model, the matcher, the delivery
// hooks, and the FILE FORMAT (linkpoint-base `core/filter/` —
// `MessageRule.kt`, `OmnifilterSettings.kt`,
// `OmnifilterNotecard.kt` — read at base HEAD aeda00d "U-65
// Omnifilter + CmdLine (CORE side)", remote main 679aebeb). This
// file mirrors that model in Swift and owns only the macOS half:
// the editor's data, the per-account file, and the Settings /
// editor / filter-log views (OmnifilterView.swift). The session
// verbs live in OmnifilterSessionAdapter.swift. Nothing here
// touches the framework directly, so this file compiles without
// it; the adapter and the store's file round-trip (below) are the
// only places that need the built framework.
//
// macOS parameters: this is a desktop translation of the WinUI
// shell spec (`u65-omnifilter-spec.md` §§0–12, Session 189
// sweep) — never a copy of the WinUI form or the iOS form. The
// editor is a Settings-window pane AND a separate resizable
// desktop window (WindowGroup "message-rules", 720×560
// reference, remembers its size per machine via the window
// system); mouse + keyboard first (Tab order, Return submits,
// Escape dismisses); open/save panels for notecard
// import/export; per-account data under
// ~/Library/Application Support/Linkpoint/.
//
// D-U65-M1 (no Swift LLSD writer): the rule file's format is
// LLSD XML, and the core IS the format owner —
// `OmnifilterSettings.serialize()` / `.parse()` are the only
// writer/reader. This file never serializes LLSD itself: the
// store persists by calling the two free functions in
// OmnifilterSessionAdapter.swift (`macOmnifilterSettingsText` /
// `macOmnifilterSettingsFromText`), which call the core data
// class directly. A second Swift LLSD serializer would be a
// second format owner that could drift from the core's
// `Llsd.toXml` — the one-format-owner rule forbids it.
//
// D-U65-M2 (per-account file): the rule file is per-account —
// `Linkpoint/Omnifilter/<account>/omnifilter.xml` — following
// the core session's own wording ("per-account preference; the
// shell persists them", ViewerSession.kt:5259) and the macOS
// MacroSettingsStore precedent. This DIVERGES from the WinUI
// spec §8 (per-machine, Firestorm parity); the per-machine vs
// per-account question is the survey's O-U65-6, still open, and
// the macOS shell follows the core's per-account wording until
// Joe/design rules otherwise.
//
// D-U65-M3 (the editor writes one action): the core model
// carries three reply fields (`chatReplace` / `buttonReply` /
// `textBoxReply`) and derives the action from the hook path —
// empty `chatReplace` DROPS on chat/IM paths, a set
// `buttonReply` answers by label on dialogs/offers, a present
// `textBoxReply` (even "") submits a textbox reply. The editor
// presents one action picker (Chat Replace / Button Reply /
// Text Box Reply) and writes only the picked field, clearing
// the other two — a rule the editor writes never carries two
// actions. A rule imported from a notecard CAN carry more than
// one field set; the editor shows the effective one (chat
// paths read `chatReplace`, dialog paths read the reply
// fields) and never silently rewrites the other fields until
// the user picks an action.
//
// The cycle-26 hazard (recorded, NOT fixed here — it is outside
// this chunk's files): `LinkpointGrid.isSecondLife` substring
// check still used for the 16-char password truncation in
// `LinkpointBaseLoginService.hashPassword` — gate and truncation
// disagree on evil hosts. Owed to its own session.

// MARK: - Source types (core `MessageSourceType`, 13 — no ScriptError)

/// The 13 message source types the core matches on
/// (`MessageSourceType`, Firestorm `eType` ordinals). Ordinal 7
/// (ScriptError) has NO entry — the dead type is not in the
/// model (D65.2): debug chat arrives as Nearby/Object chat by
/// source type, and the editor never renders an Error checkbox
/// (WinUI spec D-U65-8). The order is the core enum's order.
enum MacMessageSourceType: Int, CaseIterable, Identifiable, Equatable, Hashable {
    case localChat = 0
    case groupChat = 1
    case notice = 2
    case invite = 3
    case instantMessage = 4
    case objectChat = 5
    case objectIm = 6
    case dialog = 8
    case friendship = 9
    case offer = 10
    case tpLure = 11
    case tpRequest = 12
    case loadUrl = 13

    var id: Int { rawValue }

    /// The Firestorm `eType` ordinal (== rawValue by construction).
    var firestormOrdinal: Int { rawValue }

    /// The C-ABI / JSON snake_case name (Session 189 sweep).
    var jsonName: String {
        switch self {
        case .localChat: return "local_chat"
        case .groupChat: return "group_chat"
        case .notice: return "notice"
        case .invite: return "invite"
        case .instantMessage: return "im"
        case .objectChat: return "obj_chat"
        case .objectIm: return "object_im"
        case .dialog: return "dialog"
        case .friendship: return "friendship"
        case .offer: return "offer"
        case .tpLure: return "tp_lure"
        case .tpRequest: return "tp_request"
        case .loadUrl: return "load_url"
        }
    }

    /// The editor label (WinUI spec §2.2 order, minus Error).
    var label: String {
        switch self {
        case .localChat: return "Local Chat"
        case .groupChat: return "Group Chat"
        case .notice: return "Notice"
        case .invite: return "Invite"
        case .instantMessage: return "IM"
        case .objectChat: return "Obj. Chat"
        case .objectIm: return "Object IM"
        case .dialog: return "Dialog"
        case .friendship: return "Friendship"
        case .offer: return "Offer"
        case .tpLure: return "TP Lure"
        case .tpRequest: return "TP Request"
        case .loadUrl: return "Load URL"
        }
    }

    /// Firestorm ordinal → type, or nil for 7 (ScriptError, dropped)
    /// and unknowns — the core's `fromFirestormOrdinal`.
    static func fromFirestormOrdinal(_ ordinal: Int) -> MacMessageSourceType? {
        MacMessageSourceType(rawValue: ordinal)
    }
}

// MARK: - Field match kinds (core `FieldMatchKind`)

/// Exact = 0, Substring = 1, Regex = 2 (Firestorm `eMatchType`).
enum MacFieldMatchKind: Int, CaseIterable, Identifiable, Equatable, Hashable {
    case exact = 0
    case substring = 1
    case regex = 2

    var id: Int { rawValue }

    var firestormOrdinal: Int { rawValue }

    var label: String {
        switch self {
        case .exact: return "Exact"
        case .substring: return "Substring"
        case .regex: return "Regex"
        }
    }

    static func fromFirestormOrdinal(_ ordinal: Int) -> MacFieldMatchKind? {
        MacFieldMatchKind(rawValue: ordinal)
    }
}

// MARK: - One rule (core `MessageRule`)

/// One Omnifilter rule ("needle"). A Swift mirror of base
/// `MessageRule`, field for field, default for default — the
/// mapping to/from the core lives in
/// OmnifilterSessionAdapter.swift (`init(base:)` / `toBase()`).
///
/// The editor's invariants (WinUI spec §2.2, editor-side UX
/// guards only — the core never rejects these; see
/// `MacMessageRuleValidation`):
///   * `order` is the rule's position in its set (0-based,
///     renumbered on add/delete/reorder — array order IS user
///     order, the core sorts by `order`).
///   * New rules are created enabled, case-insensitive
///     substring on both fields, empty content (matches
///     anything) — Firestorm's `newNeedle` defaults, except the
///     core's own default `enabled = false` is overridden by
///     the editor at creation time (the editor opens on the new
///     rule immediately, so an actionless rule is never saved
///     by accident).
///   * `replyDelayMs` is 0...3000 (Firestorm's 0–3 s in 0.1 s
///     steps); the delay applies only to Button Reply / Text
///     Box Reply — a Chat Replace has no delay (the rewrite is
///     synchronous with delivery).
struct MacMessageRule: Identifiable, Equatable {
    /// Stable within a set: the rule's position (see above).
    /// The editor selects rules by `order`.
    var id: Int { order }

    var name: String
    var enabled: Bool = false
    var order: Int = 0
    var sender: String = ""
    var senderMatch: MacFieldMatchKind = .substring
    var senderCaseInsensitive: Bool = true
    var content: String = ""
    var contentMatch: MacFieldMatchKind = .substring
    var contentCaseInsensitive: Bool = true
    var region: String = ""
    /// Nil = any owner; a set owner must equal the haystack's
    /// owner exactly. Stored as a UUID string (the core's
    /// `owner_id` LLSD key); the editor validates the shape.
    var ownerId: String? = nil
    /// Empty = any type.
    var types: Set<MacMessageSourceType> = []
    var chatReplace: String = ""
    var buttonReply: String = ""
    /// Present (even "") on a textbox dialog submits a reply —
    /// empty submits blank, which the wire carries as boolean
    /// `true` so submitted-blank differs from ignored.
    /// `hasTextBoxReply` records presence separately from the
    /// text, because "" is a real action here, not "no action".
    var textBoxReply: String = ""
    var hasTextBoxReply: Bool = false
    var replyDelayMs: Int = 0

    /// The delay the file/notecard stores (seconds, 0.1 s steps).
    var replyDelaySeconds: Double { Double(replyDelayMs) / 1000.0 }

    /// The rule as the editor's list shows it (sender / content
    /// truncated at 48 chars, WinUI spec §2.1).
    var summary: String {
        let senderPart = sender.isEmpty ? "any sender" : sender
        let contentPart = content.isEmpty ? "any message" : content
        return "\(senderPart) / \(contentPart)".prefix(48).description
    }

    /// The action chip the list shows: REPLACE / REPLY / TEXT
    /// REPLY / DROP — derived from the hook path (D-U65-M3).
    /// A rule with no reply field set drops on chat paths
    /// (empty `chatReplace` DROPS) — that is a real action, not
    /// an actionless rule: the landed core has no actionless
    /// state (Session 189 sweep), so the editor never calls a
    /// rule actionless; the chip says DROP so the consequence
    /// is visible.
    var actionChip: String {
        if hasTextBoxReply { return "TEXT REPLY" }
        if !buttonReply.isEmpty { return "REPLY" }
        if !chatReplace.isEmpty { return "REPLACE" }
        return "DROP"
    }

    /// The editor's action picker value, derived from the
    /// fields (D-U65-M3): textbox presence wins, then a set
    /// button label, else Chat Replace (whose empty text is
    /// the DROP action).
    var editorAction: MacRuleAction {
        if hasTextBoxReply { return .textBoxReply }
        if !buttonReply.isEmpty { return .buttonReply }
        return .chatReplace
    }

    /// Switch the editor's action picker: writes only the
    /// picked field and clears the other two, so a rule the
    /// editor writes never carries two actions (D-U65-M3).
    mutating func setEditorAction(_ action: MacRuleAction) {
        switch action {
        case .chatReplace:
            buttonReply = ""
            textBoxReply = ""
            hasTextBoxReply = false
        case .buttonReply:
            chatReplace = ""
            textBoxReply = ""
            hasTextBoxReply = false
        case .textBoxReply:
            chatReplace = ""
            buttonReply = ""
            hasTextBoxReply = true
        }
    }

    /// True when the rule matches every message of its source
    /// types (both match fields empty) — the editor warns on
    /// save: "This rule matches everything."
    var matchesEverything: Bool { sender.isEmpty && content.isEmpty }

    /// True when the rule can teleport the avatar (a Button
    /// Reply on a TP Lure) — the editor warns: "This rule can
    /// teleport you." (WinUI spec §5.2).
    var canTeleport: Bool {
        !buttonReply.isEmpty && types.contains(.tpLure)
    }

    /// The editor's new-rule defaults (WinUI spec §2.1).
    static func fresh(order: Int) -> MacMessageRule {
        MacMessageRule(name: "", enabled: true, order: order)
    }
}

// MARK: - Editor validation (editor-side UX guards only)

/// The editor's one-action picker (D-U65-M3). Exactly one
/// action per rule — a rule never carries two actions when the
/// editor writes it.
enum MacRuleAction: String, CaseIterable, Identifiable, Hashable {
    case chatReplace
    case buttonReply
    case textBoxReply

    var id: String { rawValue }

    var label: String {
        switch self {
        case .chatReplace: return "Chat Replace"
        case .buttonReply: return "Button Reply"
        case .textBoxReply: return "Text Box Reply"
        }
    }
}

// MARK: - Editor validation (editor-side UX guards only)

/// The editor's per-rule validation. These are UX guards in
/// the shell, never core rejections: the core accepts an empty
/// type set (matches ANY type) — the editor refuses to SAVE
/// one so a user never writes it by accident (WinUI spec
/// §2.2). There is NO "actionless" error: empty Chat Replace
/// is the DROP action (Session 189 sweep), and an empty Text
/// Box Reply submits blank. The `warnings` are non-blocking;
/// the `errors` block leaving the editor pane.
enum MacMessageRuleValidation {
    /// Blocking errors (the pane stays open on the rule).
    static func errors(for rule: MacMessageRule) -> [String] {
        var out: [String] = []
        if let owner = rule.ownerId, !owner.isEmpty, !isValidUuid(owner) {
            out.append("Owner must be a UUID or empty.")
        }
        if rule.types.isEmpty {
            out.append("Pick at least one message type.")
        }
        if rule.editorAction == .buttonReply && rule.buttonReply.isEmpty {
            out.append("Button label is empty — the rule would answer nothing.")
        }
        return out
    }

    /// Non-blocking warnings (shown inline, save proceeds).
    static func warnings(for rule: MacMessageRule) -> [String] {
        var out: [String] = []
        if rule.matchesEverything {
            out.append("This rule matches everything.")
        }
        if rule.canTeleport {
            out.append("This rule can teleport you.")
        }
        if rule.editorAction == .chatReplace && rule.chatReplace.isEmpty {
            out.append("Empty replacement drops the message.")
        }
        if rule.editorAction == .textBoxReply && rule.textBoxReply.isEmpty {
            out.append("Empty submits blank (not Ignore).")
        }
        return out
    }

    /// UUID shape check (the core's `Uuid.fromString` decides
    /// for real at the mapping — this is the editor's
    /// pre-check so a malformed owner never reaches the core).
    /// Accepts the canonical 8-4-4-4-12 hex form only.
    static func isValidUuid(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 5 else { return false }
        let lengths = [8, 4, 4, 4, 12]
        for (part, length) in zip(parts, lengths) {
            guard part.count == length else { return false }
            guard part.allSatisfy({ $0.isHexDigit }) else { return false }
        }
        return true
    }
}

// MARK: - Rule sets + settings (core `OmnifilterRuleSet` / `OmnifilterSettings`)

/// One named rule set. "Default" always exists and cannot be
/// removed (Firestorm: `removeCurrentRuleSet` returns 0 at
/// index 0; core `withoutRuleSet` is a no-op for it).
struct MacOmnifilterRuleSet: Equatable, Identifiable {
    var id: String { name }
    var name: String
    var rules: [MacMessageRule]

    /// Rules in user order, renumbered 0...n so `order` always
    /// equals the array position (the core sorts by `order`).
    func renumbered() -> MacOmnifilterRuleSet {
        var copy = self
        for i in copy.rules.indices {
            copy.rules[i].order = i
        }
        return copy
    }
}

/// The Omnifilter settings document. A Swift mirror of base
/// `OmnifilterSettings`: `enabled` + `selected` + `rule_sets`,
/// header `# linkpoint-omnifilter` v1 in the core's LLSD file
/// (the header string is the core's `HEADER`; the shell never
/// writes it — see D-U65-M1).
struct MacOmnifilterSettings: Equatable {
    static let defaultSetName = "Default"
    static let header = "linkpoint-omnifilter"
    static let version = 1

    var enabled: Bool = false
    var selectedRuleSet: String = defaultSetName
    var ruleSets: [MacOmnifilterRuleSet] = [MacOmnifilterRuleSet(name: defaultSetName, rules: [])]

    static let viewerDefaults = MacOmnifilterSettings()

    /// The selected set, or "Default" when the selection names
    /// nothing that exists.
    func selected() -> MacOmnifilterRuleSet {
        ruleSets.first { $0.name == selectedRuleSet }
            ?? ruleSets.first { $0.name == Self.defaultSetName }
            ?? MacOmnifilterRuleSet(name: Self.defaultSetName, rules: [])
    }

    /// The selected set's rules in user order.
    func selectedRules() -> [MacMessageRule] {
        selected().rules.sorted { $0.order < $1.order }
    }

    /// Adds a rule set (replaces one of the same name).
    /// "Default" is never lost.
    func withRuleSet(_ set: MacOmnifilterRuleSet) -> MacOmnifilterSettings {
        var copy = self
        copy.ruleSets = ruleSets.filter { $0.name != set.name } + [set]
        return copy
    }

    /// Removes a rule set by name; "Default" cannot be removed
    /// and the call is a no-op for it.
    func withoutRuleSet(_ name: String) -> MacOmnifilterSettings {
        guard name != Self.defaultSetName else { return self }
        var copy = self
        copy.ruleSets = ruleSets.filter { $0.name != name }
        if copy.selectedRuleSet == name {
            copy.selectedRuleSet = Self.defaultSetName
        }
        return copy
    }

    /// Renames a rule set ("Default" cannot be renamed).
    /// Returns nil when the old name does not exist, the new
    /// name is empty, or the new name already exists.
    func renamingRuleSet(_ oldName: String, to newName: String) -> MacOmnifilterSettings? {
        guard oldName != Self.defaultSetName, !newName.isEmpty else { return nil }
        guard ruleSets.contains(where: { $0.name == oldName }) else { return nil }
        guard !ruleSets.contains(where: { $0.name == newName }) else { return nil }
        var copy = self
        copy.ruleSets = ruleSets.map { $0.name == oldName ? MacOmnifilterRuleSet(name: newName, rules: $0.rules) : $0 }
        if copy.selectedRuleSet == oldName {
            copy.selectedRuleSet = newName
        }
        return copy
    }
}

// MARK: - Filter log (core `FilterLogEntry`)

/// One row of the visible filter log. The core stores only
/// (`timestampMs`, `ruleName`, `action`-sentence) — capped at
/// 200 rows, newest last, session-scoped (cleared on logout;
/// the file holds rules, never the log). The `action` sentence
/// is the core's verbatim text ("Dropped LOCAL_CHAT from
/// Alice", "Replaced ...", "Reply blocked by enforcement: ...",
/// "No button 'X' on dialog from ...; dialog shown",
/// "Suppressed LoadURL offer from ...") — the WinUI spec's
/// 4-way Action enum is superseded by the sentence (Session 189
/// sweep); the view derives a short chip from the sentence
/// prefix for display only, never as a second match record.
/// The log never carries the original message body (a replaced
/// line's original text is NOT logged — the log proves the rule
/// fired, it is not a second copy of chat). Two entries can
/// share a millisecond, so the view lists by index, never by
/// `timestampMs` (no `Identifiable` conformance on purpose).
struct MacFilterLogEntry: Equatable {
    let timestampMs: Int64
    let ruleName: String
    /// The core's verbatim action sentence.
    let action: String

    /// Local time, HH:mm:ss (WinUI spec §4).
    var timeText: String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    /// Display-only chip derived from the sentence prefix.
    var actionChip: String {
        if action.hasPrefix("Dropped") { return "DROPPED" }
        if action.hasPrefix("Replaced") { return "REPLACED" }
        if action.hasPrefix("Suppressed") { return "SUPPRESSED" }
        if action.hasPrefix("Reply blocked") { return "BLOCKED" }
        if action.hasPrefix("No button") { return "NO BUTTON" }
        if action.lowercased().contains("replied") || action.lowercased().contains("answered") { return "REPLIED" }
        return "LOGGED"
    }
}

// MARK: - Notecard interchange (core `OmnifilterNotecard`)

/// Firestorm notecard import/export constants. A rule set
/// travels as an inventory notecard named `[Omnifilter] <name>`,
/// carrying LLSD XML with header `omnifilter_rule_set`,
/// version ≤ 4 validated on import. The body build/parse is
/// the core's (`OmnifilterNotecard.serialize` / `.parse`,
/// reached through the adapter); this enum holds only the
/// names the shell renders. The shipped export-description
/// string misspells "Omnifiler" — the shell does NOT reproduce
/// the typo (WinUI spec K-U65-5). The import quirk
/// (`owner_id` only read when `enabled` is present) is NOT
/// reproduced either (K-U65-6): the core reads `owner_id`
/// whenever it is present (D65.12).
enum MacOmnifilterNotecard {
    static let header = "omnifilter_rule_set"
    static let version = 4
    static let filterName = "[Omnifilter]"

    /// The notecard's inventory name for a rule set.
    static func notecardName(setName: String) -> String {
        "\(filterName) \(setName)"
    }
}

// MARK: - Persistence (per account, D-U65-M2)

/// Owns the Omnifilter settings file for one account: loads
/// the stored settings (or the viewer defaults when nothing
/// is stored), persists every change in the core's LLSD v1
/// format (D-U65-M1 — via the adapter file's free functions,
/// which call the core data class; this store never writes
/// LLSD itself).
///
/// The file is `omnifilter.xml` in
/// `~/Library/Application Support/Linkpoint/Omnifilter/<account>/`
/// — created by the app itself, so no new sandbox entitlement
/// and no security-scoped bookmark is needed for this file.
/// Choosing a rule-set file OUTSIDE that directory is not a
/// thing: rule sets travel as inventory notecards (§2.3), not
/// as disk files.
///
/// A corrupt or unreadable file falls back to the empty
/// document (master OFF, "Default" set, zero rules) with the
/// status line "Message rules could not be read — starting
/// empty." — the corrupt file is left on disk, never deleted,
/// never silently repaired (WinUI spec §8: rules are
/// user-authored, not defaults).
@MainActor
@Observable
final class MacOmnifilterStore {
    private(set) var settings: MacOmnifilterSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two
    /// accounts on one Mac keep separate rule files. Nil while
    /// signed out: the store holds the viewer defaults and
    /// writes nothing (the account follows the login, the
    /// LinkpointApp pattern).
    private(set) var account: String?

    /// Set when the last load fell back (corrupt/unreadable
    /// file) — the editor shows it as a status line.
    private(set) var loadError: String?

    @ObservationIgnored private(set) var directory: URL
    @ObservationIgnored private var fileURL: URL

    init(account: String? = nil) {
        self.account = account
        self.directory = Self.directory(for: account)
        self.fileURL = directory.appendingPathComponent("omnifilter.xml")
        if let text = try? String(contentsOf: fileURL, encoding: .utf8) {
            self.settings = macOmnifilterSettingsFromText(text)
            // The core parse fails safe to DEFAULT on corrupt
            // input with no signal — a non-empty file that does
            // not even carry the header is corrupt, not empty
            // (a saved empty document DOES carry it).
            self.loadError = (!text.isEmpty && !text.contains(MacOmnifilterSettings.header))
                ? "Message rules could not be read — starting empty."
                : nil
        } else if FileManager.default.fileExists(atPath: fileURL.path) {
            // The file exists but could not be read as UTF-8 —
            // corrupt: fail safe to OFF, keep the file.
            self.settings = .viewerDefaults
            self.loadError = "Message rules could not be read — starting empty."
        } else {
            self.settings = .viewerDefaults
            self.loadError = nil
        }
    }

    /// Re-point the store at a new account (login/logout):
    /// reloads that account's file (or the defaults), so
    /// another account's rules never leak into the editor.
    /// Signed out (nil) it holds the viewer defaults and
    /// writes nothing.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        // Repoint the file too: previously directory/
        // fileURL stayed on the init account, so save()/
        // loadFileText() hit the wrong account.
        directory = Self.directory(for: account)
        fileURL = directory.appendingPathComponent("omnifilter.xml")
        let newFileURL = fileURL
        if let text = try? String(contentsOf: newFileURL, encoding: .utf8) {
            self.settings = macOmnifilterSettingsFromText(text)
            self.loadError = (!text.isEmpty && !text.contains(MacOmnifilterSettings.header))
                ? "Message rules could not be read — starting empty."
                : nil
        } else if FileManager.default.fileExists(atPath: newFileURL.path) {
            self.settings = .viewerDefaults
            self.loadError = "Message rules could not be read — starting empty."
        } else {
            self.settings = .viewerDefaults
            self.loadError = nil
        }
    }

    /// Replace the settings and persist them immediately
    /// (the core's canonical text, D-U65-M1). Called from the
    /// editor on every change and from the session cycle on
    /// connect; the session adapter picks the new value up on
    /// the next apply. Signed out, the settings change in
    /// memory only — nothing is written without an account.
    func update(_ newValue: MacOmnifilterSettings) {
        // Equal update still saves while loadError is set,
        // so a successful write clears the status line.
        guard newValue != settings || loadError != nil else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults (master OFF, "Default" set,
    /// zero rules), persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    /// The file's current text, if it can be read — the
    /// session cycle's load path (adapter
    /// `loadOmnifilterSettings(text:)` takes the text).
    func loadFileText() -> String? {
        try? String(contentsOf: fileURL, encoding: .utf8)
    }

    static func directory(for account: String?) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Omnifilter")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory
    /// name must never be built from unchecked input: strip
    /// path separators and control characters so the account
    /// can never escape its own Omnifilter directory.
    /// (The MacroSettingsStore precedent, same shape.)
    static func sanitizedAccount(_ account: String?) -> String {
        guard let account, !account.isEmpty else { return "unknown-account" }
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
        guard account != nil else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try macOmnifilterSettingsText(settings).write(
                to: fileURL, atomically: true, encoding: .utf8)
            loadError = nil
        } catch {
            MacLog.e("omnifilter", "could not save omnifilter settings \(fileURL.path)", error: error)
        }
    }
}

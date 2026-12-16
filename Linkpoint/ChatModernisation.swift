import AppKit
import Foundation
import Observation
import SwiftUI

// MARK: - Chat modernisation (mirror cycle 139, be19cf5b slice 2)
//
// The macOS shell-side mirror of the PC bridge's `ChatModern.kt`
// (pc `be19cf5b`, local twin `c257520` in
// `~/workspace/linkpoint-repos-work/pc-seed`; 190 lines, the
// chat-modernisation slice of the 7-feature "Modernization pass 2"
// bundle). **This leg mirrors ONLY the chat slice** — O7-a slice 1
// landed in cycle 138, and inventory favourites, minimap, adaptive
// quality, font scaling, and O4 panels are queued for later cycles
// and are NOT folded in here.
//
// The three behaviours, and where the official viewer / Firestorm /
// Catznip govern them (the trunk's header pins, carried over):
//   * @mentions — official viewer 26.5 / Firestorm: a whole-token,
//     case-insensitive match against the signed-in resident's name
//     forms, bare or '@'-prefixed, never a substring.
//   * per-group snooze — Catznip, where group snoozing originated:
//     1 hour, 8 hours, or until turned back on; chat still renders,
//     it just raises no unread / notification surface.
//   * torn-off IM — Firestorm-style detachable conversations: on
//     macOS a torn-off conversation is a REAL separate window.
//
// macOS parameters (DIFFERENT PARAMETERS RULE — translation, never
// an iOS copy): mouse + keyboard input, multi-window resizable
// desktop UI, menu bar. @mentions complete keyboard-first (arrow
// keys / Tab / Return / Escape) in the composer; group snooze lives
// in the Groups conversation list (context menu + "[snoozed]" tag)
// and the detail header's Snooze menu; torn-off IM opens a real
// `NSWindow` (per-window frame autosave, Window-menu listing via
// the Conversations menu in `LinkpointApp.swift`), never a sheet.
//
// This file is pure Swift + AppKit/SwiftUI: it never touches the
// generated framework. The session adapter
// (`ChatModernisationSessionAdapter.swift`) is the only file that
// maps the core's `ChatEntry` into the shapes below. No base
// change was needed on the trunk either (the pure logic runs over
// the core's existing `ChatEntry` fields) — and none is needed
// here: base-seed is read-only this cycle (U-67 in flight;
// Windows-loop Session 2 flag blocks base-seed ops).
//
// Apple proof pending: no Xcode compile on this VM. First-Xcode
// items live in the adapter's banner.

// MARK: - @mentions (ChatModern.kt: MentionDetector)


/// One detected mention: the matched span [start, endExclusive)
/// in the text, as character offsets (the trunk's `MentionMatch`).
public struct MacMentionMatch: Equatable {
    public let start: Int
    public let endExclusive: Int
    public let token: String

    public init(start: Int, endExclusive: Int, token: String) {
        self.start = start
        self.endExclusive = endExclusive
        self.token = token
    }
}

/// The chat-line fields mention detection reads: the sender, the
/// text, and the two flags that disqualify a line. The adapter
/// maps the core's `ChatEntry` onto this shape so the detector
/// never depends on the framework.
public struct MacMentionableLine: Equatable {
    public let fromName: String
    public let text: String
    public let outgoing: Bool
    public let history: Bool

    public init(fromName: String, text: String, outgoing: Bool, history: Bool) {
        self.fromName = fromName
        self.text = text
        self.outgoing = outgoing
        self.history = history
    }
}

/// The trunk's `MentionDetector`, ported field for field: a
/// mention is a whole-token match (word boundaries,
/// case-insensitive) against any of the resident's name forms.
public enum MacMentionDetector {

    /// The name forms that count as addressing [fullName]: the
    /// full name, the first name, and the last name when it is not
    /// the generic "Resident".
    public static func nameForms(fullName: String) -> [String] {
        let parts = fullName.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !parts.isEmpty else { return [] }
        var forms = [String]()
        func add(_ form: String) {
            if !forms.contains(form) { forms.append(form) }
        }
        add(parts.joined(separator: " "))
        add(parts.first!)
        if parts.count > 1 && parts.last!.lowercased() != "resident" {
            add(parts.last!)
        }
        return forms
    }

    private static func isWordChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_" || c == "."
    }

    /// All mention spans in [text] for [fullName], in order,
    /// non-overlapping. Longest form first, so "@Kaleaon Resident"
    /// wins over "@Kaleaon".
    public static func findMentions(text: String, fullName: String) -> [MacMentionMatch] {
        if text.isEmpty || fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return []
        }
        let forms = nameForms(fullName: fullName)
            .flatMap { form in ["@\(form)", form] }
            .sorted { $0.count > $1.count }
        let chars = Array(text)
        let lower = chars.map { Character(String($0).lowercased()) }
        var out = [MacMentionMatch]()
        var i = 0
        while i < chars.count {
            let atBoundary = i == 0 || !isWordChar(chars[i - 1])
            var matched = false
            if atBoundary {
                for form in forms {
                    let formChars = Array(form)
                    guard i + formChars.count <= chars.count else { continue }
                    let formLower = formChars.map { Character(String($0).lowercased()) }
                    var equal = true
                    for j in 0..<formChars.count where lower[i + j] != formLower[j] {
                        equal = false
                        break
                    }
                    if equal {
                        let end = i + formChars.count
                        if end >= chars.count || !isWordChar(chars[end]) {
                            let startIndex = text.index(text.startIndex, offsetBy: i)
                            let endIndex = text.index(text.startIndex, offsetBy: end)
                            out.append(MacMentionMatch(
                                start: i, endExclusive: end,
                                token: String(text[startIndex..<endIndex])))
                            i = end
                            matched = true
                            break
                        }
                    }
                }
            }
            if !matched { i += 1 }
        }
        return out
    }

    /// True when [line] should be surfaced as a mention of
    /// [fullName]: a live, incoming line (never our own words,
    /// never a history row, never a line from the resident
    /// themselves) whose text mentions the resident.
    public static func isMentionFor(line: MacMentionableLine, fullName: String) -> Bool {
        if line.outgoing || line.history { return false }
        if line.fromName.lowercased() == fullName.lowercased() { return false }
        return !findMentions(text: line.text, fullName: fullName).isEmpty
    }
}

/// The mention spans of [text] as an attributed string: mention
/// runs are strongly emphasised in the accent colour, the rest is
/// plain. Transcript rows render through this so a mention reads
/// as a mention without re-implementing detection in the view.
public func macMentionAttributedText(_ text: String, fullName: String) -> AttributedString {
    let matches = MacMentionDetector.findMentions(text: text, fullName: fullName)
    var out = AttributedString()
    var cursor = text.startIndex
    for match in matches {
        let start = text.index(text.startIndex, offsetBy: match.start)
        let end = text.index(text.startIndex, offsetBy: match.endExclusive)
        if cursor < start {
            out += AttributedString(String(text[cursor..<start]))
        }
        var run = AttributedString(String(text[start..<end]))
        run.inlinePresentationIntent = .stronglyEmphasized
        run.foregroundColor = .accentColor
        out += run
        cursor = end
    }
    if cursor < text.endIndex {
        out += AttributedString(String(text[cursor...]))
    }
    return out
}

// MARK: - @mention completion (keyboard-first, macOS)


/// Keyboard-first @mention completion for the chat composer. The
/// trunk has no composer completion (the bridge renders mentions,
/// it does not complete them); this is the macOS form of the
/// feature, built on the same detector: typing `@ka` in the
/// composer offers the nearby residents whose names start with
/// the token. Arrow keys move, Return / Tab accept, Escape
/// dismisses — the `MacMentionCompletionList` view owns the keys,
/// this type owns the pure text math.
public enum MacMentionCompletion {

    /// The `@token` the caret is inside, if the caret sits at the
    /// end of (or just after) an '@'-started word token: the token
    /// text without the '@', and its character range including the
    /// '@'. Nil when the caret is not completing a mention.
    public static func tokenAtCaret(draft: String, caret: Int) -> (token: String, range: Range<Int>)? {
        let chars = Array(draft)
        guard caret >= 1, caret <= chars.count else { return nil }
        var start = caret
        while start > 0 && isWordChar(chars[start - 1]) {
            start -= 1
        }
        guard start > 0, chars[start - 1] == "@" else { return nil }
        // The '@' must itself sit at a token boundary (start of
        // text, whitespace, or punctuation) — "@x" inside an email
        // address or a word is not a mention.
        if start - 1 > 0, isWordChar(chars[start - 2]) { return nil }
        let token = String(chars[start..<caret])
        guard !token.isEmpty else { return nil }
        return (token, (start - 1)..<caret)
    }

    /// Candidate display names for [token]: residents whose first
    /// name or full name starts with the token (case-insensitive),
    /// first-name matches first, then full-name matches, each name
    /// once, at most 8. The empty token lists nobody — "@" alone
    /// is not a completion yet.
    public static func candidates(token: String, names: [String]) -> [String] {
        guard !token.isEmpty else { return [] }
        let lower = token.lowercased()
        var seen = Set<String>()
        var firstNameMatches = [String]()
        var fullNameMatches = [String]()
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            let first = trimmed.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? trimmed
            if first.lowercased().hasPrefix(lower) {
                firstNameMatches.append(trimmed)
            } else if trimmed.lowercased().hasPrefix(lower) {
                fullNameMatches.append(trimmed)
            }
        }
        return Array((firstNameMatches + fullNameMatches).prefix(8))
    }

    /// The draft with the completing token replaced by "@Full Name
    /// " and the caret after the trailing space — ready for the
    /// next word.
    public static func apply(draft: String, tokenRange: Range<Int>, candidate: String) -> (draft: String, caret: Int) {
        let chars = Array(draft)
        let head = String(chars[..<tokenRange.lowerBound])
        let tail = String(chars[tokenRange.upperBound...])
        let inserted = "@\(candidate) "
        return (head + inserted + tail, head.count + inserted.count)
    }

    private static func isWordChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_" || c == "."
    }
}

/// The completion popup under the composer: a keyboard-first list
/// of candidate names. Arrow keys move the selection, Return or
/// Tab accepts, Escape dismisses — the hosting composer keeps the
/// `TextField` focus and forwards its key presses here through
/// the `onKeyPress` handlers on the field (the MinimapView
/// precedent). The list itself is display-only: it never takes
/// focus, so Tab never gets trapped inside it.
public struct MacMentionCompletionList: View {
    public let candidates: [String]
    @Binding public var selection: Int
    public var onSelect: (String) -> Void
    public var onDismiss: () -> Void

    public init(candidates: [String], selection: Binding<Int>, onSelect: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        self.candidates = candidates
        self._selection = selection
        self.onSelect = onSelect
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(candidates.indices, id: \.self) { index in
                Button {
                    onSelect(candidates[index])
                } label: {
                    HStack(spacing: 6) {
                        Text("@")
                            .foregroundStyle(.secondary)
                        Text(candidates[index])
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(selection == index ? Color.accentColor.opacity(0.2) : Color.clear)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mention \(candidates[index])")
            }
        }
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
    }

    /// Move the selection, clamped to the list. Called from the
    /// composer's `.onKeyPress` handlers.
    public func moveSelection(by delta: Int) {
        guard !candidates.isEmpty else { return }
        selection = min(max(selection + delta, 0), candidates.count - 1)
    }
}

// MARK: - Group snooze (ChatModern.kt: GroupSnooze)


/// Per-group notification snooze (Catznip pattern): while a group
/// is snoozed its chat still renders in the transcript, but it
/// does not raise unread / notification surfaces. Durations are
/// the trunk's: 1 hour, 8 hours, or until turned back on.
/// Group ids are the canonical lowercase UUID strings the shell
/// already uses for groups (`MacGroupChatSession.id`) — the
/// trunk's `Uuid` keys in string form.
public enum MacGroupSnooze {
    /// 1 hour in milliseconds.
    public static let oneHourMs: Int64 = 3_600_000
    /// 8 hours in milliseconds.
    public static let eightHoursMs: Int64 = 28_800_000
    /// Snoozed with no expiry (until unsnoozed).
    public static let indefinite: Int64 = .max

    /// The durations the Snooze menu offers, in order, with the
    /// label the menu shows.
    public static let menuDurations: [(label: String, ms: Int64)] = [
        ("1 hour", oneHourMs),
        ("8 hours", eightHoursMs),
        ("Until I turn it back on", indefinite),
    ]

    /// True while [groupId]'s snooze is in force at [nowMs].
    public static func isSnoozed(snoozes: [String: Int64], groupId: String, nowMs: Int64) -> Bool {
        guard let until = snoozes[groupId] else { return false }
        return until == indefinite || nowMs < until
    }

    /// The map with [groupId] snoozed for [durationMs] from [nowMs].
    public static func snooze(snoozes: [String: Int64], groupId: String, durationMs: Int64, nowMs: Int64) -> [String: Int64] {
        let until = durationMs == indefinite ? indefinite : nowMs + durationMs
        var next = snoozes
        next[groupId] = until
        return next
    }

    /// The map with [groupId]'s snooze removed.
    public static func unsnooze(snoozes: [String: Int64], groupId: String) -> [String: Int64] {
        var next = snoozes
        next.removeValue(forKey: groupId)
        return next
    }

    /// The map with expired timed snoozes dropped (indefinite kept).
    public static func pruneExpired(snoozes: [String: Int64], nowMs: Int64) -> [String: Int64] {
        snoozes.filter { $0.value == indefinite || nowMs < $0.value }
    }

    /// The trunk's v1 file format, line for line: a header, then
    /// one `uuid=untilMs` line per snooze, sorted by group id.
    public static func serialize(snoozes: [String: Int64]) -> String {
        var lines = ["# linkpoint-group-snooze v1"]
        for (id, until) in snoozes.sorted(by: { $0.key < $1.key }) {
            lines.append("\(id)=\(until)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Parse the v1 format, fail-open: blank lines, comments, bad
    /// UUIDs, and unparseable expiries are skipped, never fatal.
    public static func parse(_ text: String?) -> [String: Int64] {
        guard let text, !text.isEmpty else { return [:] }
        var out = [String: Int64]()
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            guard let eq = line.firstIndex(of: "="), eq > line.startIndex else { continue }
            let id = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            guard macIsCanonicalUuid(id) else { continue }
            guard let until = Int64(String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)) else { continue }
            out[id] = until
        }
        return out
    }
}

/// Owns the group-snooze map for one account: loads the stored
/// JSON (or empty when nothing is stored), persists every change,
/// and answers the snooze question the conversation list and the
/// adapter ask. The AnimeshSettingsStore pattern — per-account
/// UserDefaults JSON, `setAccount` follows the login — but the
/// payload is the trunk's v1 map, stored as JSON rather than the
/// trunk's properties file: the properties format is still the
/// interchange shape (`serialize` / `parse` above), so a snooze
/// file written by the PC bridge reads identically here.
@MainActor
@Observable
public final class MacGroupSnoozeStore {
    public private(set) var snoozes: [String: Int64] = [:]

    /// The account these snoozes belong to (full name, e.g.
    /// "Linkpoint Tester") — part of the UserDefaults key, so two
    /// accounts on one Mac keep separate snoozes.
    public private(set) var account: String?

    public init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        reload()
    }

    /// Follow the login: switch accounts, reload that account's
    /// snoozes (or empty when signed out — nothing is written for
    /// a nil account).
    public func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        reload()
    }

    public func isSnoozed(groupId: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Bool {
        MacGroupSnooze.isSnoozed(snoozes: snoozes, groupId: groupId, nowMs: nowMs)
    }

    public func snooze(groupId: String, durationMs: Int64, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let next = MacGroupSnooze.snooze(snoozes: snoozes, groupId: groupId, durationMs: durationMs, nowMs: nowMs)
        guard next != snoozes else { return }
        snoozes = next
        persist()
    }

    public func unsnooze(groupId: String) {
        let next = MacGroupSnooze.unsnooze(snoozes: snoozes, groupId: groupId)
        guard next != snoozes else { return }
        snoozes = next
        persist()
    }

    /// Drop expired timed snoozes (indefinite kept), persisted.
    /// The Groups window calls this when it appears; the adapter
    /// calls it on attach.
    public func pruneExpired(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let pruned = MacGroupSnooze.pruneExpired(snoozes: snoozes, nowMs: nowMs)
        if pruned != snoozes {
            snoozes = pruned
            persist()
        }
    }

    /// The line the conversation list shows for a snoozed group
    /// ("Snoozed until 14:32" / "Snoozed until turned back on"),
    /// or nil when the group is not snoozed.
    public func snoozeLabel(groupId: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String? {
        guard let until = snoozes[groupId], MacGroupSnooze.isSnoozed(snoozes: snoozes, groupId: groupId, nowMs: nowMs) else {
            return nil
        }
        if until == MacGroupSnooze.indefinite { return "Snoozed until turned back on" }
        let date = Date(timeIntervalSince1970: TimeInterval(until) / 1000)
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return "Snoozed until \(formatter.string(from: date))"
    }

    public static func key(for account: String) -> String {
        "app.linkpoint.mac.groupSnooze.\(account)"
    }

    private func reload() {
        guard let account, let data = defaults.data(forKey: Self.key(for: account)),
              let stored = try? JSONDecoder().decode([String: Int64].self, from: data) else {
            if !snoozes.isEmpty { snoozes = [:] }
            return
        }
        if stored != snoozes { snoozes = stored }
    }

    private func persist() {
        guard let account, let data = try? JSONEncoder().encode(snoozes) else { return }
        defaults.set(data, forKey: Self.key(for: account))
    }

    @ObservationIgnored private let defaults: UserDefaults
}

// MARK: - Torn-off IM conversations (ChatModern.kt: TornOffConversations)


/// Bookkeeping for torn-off (detached) IM conversations: the set
/// of partner ids whose conversation currently lives in its own
/// window. Pure set logic, the trunk's `TornOffConversations`
/// ported to the shell's String partner ids (canonical UUID text,
/// the `MacGroupChatSession.id` shape).
public enum MacTornOffConversations {
    public static func detach(detached: Set<String>, partner: String) -> Set<String> {
        detached.union([partner])
    }

    public static func reattach(detached: Set<String>, partner: String) -> Set<String> {
        detached.subtracting([partner])
    }

    public static func isDetached(detached: Set<String>, partner: String) -> Bool {
        detached.contains(partner)
    }

    /// Detached partners that still have a conversation (prune on
    /// rebuild, when the partner list is known).
    public static func prune(detached: Set<String>, livePartners: Set<String>) -> Set<String> {
        detached.intersection(livePartners)
    }
}

/// The content a torn-off IM window shows while the session
/// cycle's 1:1 IM transcript view does not exist yet: the partner,
/// the honest pending state, and the way back. The window itself
/// is real — this is only the placeholder body, swapped for the
/// transcript the moment the IM view lands.
public struct MacTornOffIMPlaceholderView: View {
    public let partnerName: String

    public init(partnerName: String) {
        self.partnerName = partnerName
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("IM — \(partnerName)")
                .font(.title3)
                .fontWeight(.semibold)
            Text("This conversation is torn off into its own window. The 1:1 IM transcript view lands with the session cycle — until then this window holds the conversation's place, and closing it keeps the conversation detached (reopen it from the Conversations menu).")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Opens and tracks the torn-off IM windows: one real `NSWindow`
/// per detached partner, each with its own frame autosave name
/// (per-window state — position and size survive relaunch), its
/// own entry in the Conversations menu, and its own close.
/// Closing a window keeps the conversation detached — the
/// Firestorm window closes, the conversation does not reattach
/// itself; Reattach is an explicit act from the menu. The
/// detached set persists per account in UserDefaults JSON, so a
/// relaunch offers the same windows back from the menu.
@MainActor
@Observable
public final class MacTornOffIMWindowManager {
    /// Partner id → display name, for every detached conversation.
    public private(set) var detached: [String: String] = [:]

    public private(set) var account: String?

    public init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        reload()
    }

    /// Follow the login: close this account's windows, reload the
    /// new account's detached set (or empty when signed out).
    public func setAccount(_ account: String?) {
        guard account != self.account else { return }
        closeAllWindows()
        self.account = account
        reload()
    }

    public func isDetached(partnerId: String) -> Bool {
        detached[partnerId] != nil
    }

    /// Detach a conversation: record it, persist, and open its
    /// window (bringing it to front when it is already open).
    public func detach(partnerId: String, displayName: String) {
        if detached[partnerId] != displayName {
            detached[partnerId] = displayName
            persist()
        }
        openWindow(partnerId: partnerId, displayName: displayName)
    }

    /// Reattach a conversation: close its window, forget it.
    public func reattach(partnerId: String) {
        closeWindow(partnerId: partnerId)
        guard detached.removeValue(forKey: partnerId) != nil else { return }
        persist()
    }

    /// Bring a detached conversation's window to front, opening
    /// it when it was closed (a closed window stays detached).
    public func bringToFront(partnerId: String) {
        guard let displayName = detached[partnerId] else { return }
        openWindow(partnerId: partnerId, displayName: displayName)
    }

    /// Drop detached partners with no live conversation left.
    /// The adapter calls this on attach with the live partner set.
    public func prune(livePartnerIds: Set<String>) {
        let kept = detached.filter { livePartnerIds.contains($0.key) }
        if kept.count != detached.count {
            for id in detached.keys where !livePartnerIds.contains(id) {
                closeWindow(partnerId: id)
            }
            detached = kept
            persist()
        }
    }

    /// Close every torn-off window (log out, detach). The
    /// detached set itself is kept — the menu offers the windows
    /// back after the next login.
    public func closeAllWindows() {
        for id in Array(windows.keys) {
            closeWindow(partnerId: id)
        }
    }

    public static func key(for account: String) -> String {
        "app.linkpoint.mac.tornOffIM.\(account)"
    }

    /// The autosave name for one partner's window frame.
    public static func autosaveName(for partnerId: String) -> String {
        "linkpoint-torn-off-im-\(sanitize(partnerId))"
    }

    private static func sanitize(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = value.unicodeScalars.map { allowed.contains($0) ? String($0) : "-" }.joined()
        return cleaned.isEmpty ? "window" : cleaned
    }

    private func openWindow(partnerId: String, displayName: String) {
        if let existing = windows[partnerId] {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false)
        window.title = "IM — \(displayName)"
        window.minSize = NSSize(width: 320, height: 240)
        window.contentViewController = NSHostingController(
            rootView: MacTornOffIMPlaceholderView(partnerName: displayName))
        window.setFrameAutosaveName(Self.autosaveName(for: partnerId))
        window.isReleasedWhenClosed = false
        window.center()
        windows[partnerId] = window
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.windows.removeValue(forKey: partnerId)
                }
            }
        window.makeKeyAndOrderFront(nil)
    }

    private func closeWindow(partnerId: String) {
        windows[partnerId]?.close()
        windows.removeValue(forKey: partnerId)
    }

    private func reload() {
        guard let account, let data = defaults.data(forKey: Self.key(for: account)),
              let stored = try? JSONDecoder().decode([String: String].self, from: data) else {
            if !detached.isEmpty { detached = [:] }
            return
        }
        if stored != detached { detached = stored }
    }

    private func persist() {
        guard let account, let data = try? JSONEncoder().encode(detached) else { return }
        defaults.set(data, forKey: Self.key(for: account))
    }

    @ObservationIgnored private var windows: [String: NSWindow] = [:]
    @ObservationIgnored private let defaults: UserDefaults
}

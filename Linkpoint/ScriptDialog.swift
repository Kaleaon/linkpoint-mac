import Foundation

// MARK: - Script dialogs (llDialog / llTextBox; design §6, mirror cycle 37)
//
// A framework-free Swift mirror of the dialog model the Android
// trunk landed in remote main `da6e1b062` (session: script dialogs
// + text boxes ported from React-Linkpoint) — translated into
// macOS parameters, and corrected in one place where the trunk
// is wrong (see F37.1 in docs/SCRIPT-DIALOGS-MACOS.md).
//
// THE WIRE NUMBERS ARE 190 / 191, NOT 430 / 431. The trunk's
// `Wire.kt` says ScriptDialog Low 430 / ScriptDialogReply Low
// 431 "per message_template.msg" — that is wrong. The
// authoritative master template
// (secondlife/master-message-template, version 2.0, fetched
// Dec 1, 2026) says:
//   ScriptDialog Low 190 Trusted Zerocoded
//   ScriptDialogReply Low 191 NotTrusted Zerocoded
// and Low 430 is LargeGenericMessage, Low 431 is
// ObjectBypassModUpdate. The trunk's decode would never fire
// on a real dialog packet, and its reply would go out as an
// ObjectBypassModUpdate — its ScriptDialogTest passes only
// because the FakeSim encodes with the same wrong numbers.
// linkpoint-base already has the RIGHT numbers
// (`Wire.kt:126-127`, `Messages.kt:1546` decode,
// `Messages.kt:665-676` reply builder), so the macOS shell
// rides the base and never re-states the numbers here. Do NOT
// "fix" this file to 430/431; the trunk landing needs a fix
// commit instead (O-SCR-3).
//
// Where the model lives: the base owns the wire decode
// (`Incoming.ScriptDialog`, Low 190: Data block — object id,
// owner first/last name, object name, message Variable 2,
// chat channel, image id — then the variable Buttons block,
// then the optional OwnerData block newer simulators append)
// and the session queue (`ViewerSession.offers`, U-24
// `PendingOffer.ScriptDialog`; mute gate + Omnifilter
// auto-answer happen in base `onScriptDialog`,
// `ViewerSession.kt:1783-1794`, before the shell ever sees a
// dialog). This file is only the shell-side shape: the marker,
// the 254-byte cap, and the queue rule the shell presents by.
//
// macOS parameters (translation, never an iOS copy):
// - One dialog at a time as a SHEET attached to the session
//   window (the trunk's AlertDialog beside OffersBanner, in
//   Android parameters) — a desktop sheet, not a phone alert.
// - Keyboard-first: Return submits a text-box answer, Escape
//   dismisses (Ignore, sends nothing) — mouse clicks are the
//   fallback, not the primary path.
// - The dialog queue is per-SESSION, not per-window: one
//   queue shared by every window of that session; the sheet
//   shows the oldest first.
// - Button answers go through base
//   `ViewerSession.respondToScriptDialog` (`:4879`); dismiss
//   through `declineOffer` (`:4856`, which sends nothing for a
//   dialog — the viewer's ignore path). Text-box answers are
//   BLOCKED on a base entry point that does not exist yet
//   (O-SCR-1): `respondToScriptDialog` takes only an index and
//   re-uses the button list's label, so it cannot send typed
//   text — the adapter validates and reports the block, and
//   the view shows the field with the reason instead of a
//   dead Submit. No ChatFromViewer substitution: the trunk's
//   explicit rule is that the reply is ScriptDialogReply, not
//   chat, so the script hears exactly one answer.
//
// FIRST XCODE BUILD pins (adapter file, not this one):
// - The `PendingOfferScriptDialog` subclass name and the
//   `offers.value` NSArray bridging are spelled in
//   ScriptDialogSessionAdapter.swift against the Kotlin/Native
//   export shapes — confirm them against the generated header
//   the way the Omnifilter adapter's banner requires.

/// A script dialog an object is showing us (llDialog), or a
/// text box (llTextBox) when one of the button labels is
/// [textBoxMarker] — the behaviour follows the official
/// viewer's dialog handling, as in React-Linkpoint's
/// interactions layer (`interactions.ts`, `ScriptDialogRequest`)
/// and the trunk's `Models.kt`: the typed text is sent back
/// as the label of the marker button. Nothing here is
/// invented: an instance exists only because the simulator
/// sent the ScriptDialog message (Low 190).
struct MacScriptDialog: Equatable, Identifiable {
    /// The base offer's id (the `PendingOffer.ScriptDialog`
    /// id — a fresh UUID per dialog, NOT the object id), as a
    /// string. The adapter uses it to find the base offer to
    /// answer or dismiss.
    var id: String
    /// The object showing the dialog.
    var objectId: String
    var objectName: String
    /// The object owner's name, first and last joined as the
    /// simulator sent them — when the source carries it. The
    /// base-offer mapping leaves this empty (the base drops
    /// the split names when it builds the offer; see
    /// ScriptDialogSessionAdapter) and keys the owner line
    /// off `ownerId` instead.
    var ownerName: String
    var message: String
    /// The chat channel the script listens on; the reply is
    /// addressed to it.
    var channel: Int
    var imageId: String
    /// Button labels in wire order, including the text-box
    /// marker when present.
    var buttons: [String]
    /// The owner's agent id when the simulator sent the
    /// OwnerData block, else nil.
    var ownerId: String?
    /// Milliseconds since the epoch when the adapter first saw
    /// this dialog (the base offer carries no timestamp).
    var receivedAtMs: Int64

    /// Index of the text-box marker button, or -1 for an
    /// ordinary button dialog.
    var textBoxIndex: Int { buttons.firstIndex(of: Self.textBoxMarker) ?? -1 }
    var isTextBox: Bool { textBoxIndex >= 0 }
    /// Labels offered as buttons; the text-box marker is a
    /// prompt for typed text, not a choice.
    var visibleButtons: [String] {
        isTextBox ? buttons.enumerated().filter { $0.offset != textBoxIndex }.map { $0.element } : buttons
    }

    /// The button label a script uses (llTextBox) to ask for
    /// typed text instead of a choice.
    static let textBoxMarker = "!!llTextBox!!"
    /// Longest reply label in UTF-8 bytes: a ScriptDialogReply
    /// label is a Variable 1 field, and the wire writer adds a
    /// NUL terminator inside the same 255-byte budget.
    static let maxReplyBytes = 254
    /// Unanswered script dialogs kept in the presentation
    /// queue; the oldest are dropped past this
    /// (React-Linkpoint's `MAX_INTERACTIONS`, the trunk's
    /// `MAX_PENDING_DIALOGS`). The base offers queue itself is
    /// uncapped — the cap is applied by the shell at
    /// presentation time only (D-SCR-3).
    static let maxPendingDialogs = 25
}

/// The UTF-8 byte length of [text] — the unit the 254-byte
/// reply cap is measured in (a label is a Variable 1 field;
/// multi-byte characters count as their UTF-8 bytes, not as
/// characters).
func macScriptDialogReplyByteCount(_ text: String) -> Int {
    text.utf8.count
}

/// Whether [text] may travel as a ScriptDialogReply label:
/// non-empty (React-Linkpoint's rule, matching the official
/// viewer — empty text is not an answer) and at most
/// [MacScriptDialog.maxReplyBytes] UTF-8 bytes. The trunk's
/// `answerDialog` / `answerDialogText` refuse the same two
/// cases and leave the dialog queued.
func macScriptDialogReplyIsSendable(_ text: String) -> Bool {
    !text.isEmpty && macScriptDialogReplyByteCount(text) <= MacScriptDialog.maxReplyBytes
}

/// Whether the button at [buttonIndex] names a real button of
/// [dialog] (the trunk's `answerDialog` returns false — and
/// leaves the dialog queued — when it does not, and when the
/// dialog is a text box, which must be answered with typed
/// text instead).
func macScriptDialogButtonIsAnswerable(_ dialog: MacScriptDialog, buttonIndex: Int) -> Bool {
    !dialog.isTextBox && buttonIndex >= 0 && buttonIndex < dialog.buttons.count
}


// MARK: - Persistent notification center / LoadURL / script debit caution (mirror cycle 434)
//
// macOS translation of Android PR76 f8a07de4 (15 files
// +2645/-58): persistent notification drawer, LoadURL /
// IM_GOTO_URL, simulator alerts, and the script debit
// caution modal. Shared decode/store belongs in
// linkpoint-base (U-67 in flight, base untouched); this is
// the shell policy the macOS window/menu-bar surface binds
// to — mouse-clicked drawer in a resizable window, keyboard
// dismiss/open, menu-bar unread badge — never an Android
// drawer or iOS sheet copy. UNVERIFIED-ON-APPLE (no Xcode).

enum MacNotification434 {
    // Wire / dialog ids (message_template.msg, llinstantmessage.h)
    static let alertMessageLow = 134
    static let agentAlertMessageLow = 135
    static let loadUrlLow = 194
    static let imMessageBox = 1
    static let imGotoUrl = 28
    static let imFromTaskAsAlert = 31
    static let maxHistory = 200

    enum Category: String, Codable { case actionable, links, alerts }
    enum Kind: String, Codable {
        case scriptPermission, webLink, offer, scriptDialog, simulatorAlert
    }
    enum Status: String, Codable { case unread, read, resolved, dismissed, expired }

    struct Record: Equatable, Codable, Identifiable {
        var id: String
        var category: Category
        var kind: Kind
        var title: String
        var subtitle: String = ""
        var body: String = ""
        var timestampMs: Int64
        var status: Status = .unread
        var resolutionSummary: String? = nil
        var requiresCaution: Bool = false
        var modal: Bool = false
        var url: String? = nil
        var host: String? = nil
        var senderId: String? = nil
        var senderName: String? = nil
        var senderIsObject: Bool = false
        var referenceId: String? = nil
        var sessionBound: Bool = false
        var isActive: Bool { status == .unread || status == .read }
        var isHistory: Bool { !isActive }
    }

    struct Persisted: Equatable, Codable {
        var items: [Record] = []
        var doNotDisturb: Bool = false
    }

    /// Retention: newest-first, capped at MAX_HISTORY on
    /// encode, decode, add, and every mutation.
    static func capped(_ items: [Record]) -> [Record] {
        Array(items.prefix(maxHistory))
    }
    static func unreadCount(_ items: [Record]) -> Int {
        items.filter { $0.status == .unread }.count
    }
    /// Do Not Disturb suppresses non-caution banners; the
    /// record still queues. Caution (debit) always banners.
    static func shouldBanner(_ record: Record, doNotDisturb: Bool) -> Bool {
        !doNotDisturb || record.requiresCaution
    }

    static func add(_ record: Record, to items: [Record]) -> [Record] {
        capped([record] + items.filter { $0.id != record.id })
    }
    static func markRead(id: String, in items: [Record]) -> [Record] {
        capped(items.map { item in
            var item = item
            if item.id == id && item.status == .unread { item.status = .read }
            return item
        })
    }
    static func markAllRead(_ items: [Record]) -> [Record] {
        capped(items.map { item in
            var item = item
            if item.status == .unread { item.status = .read }
            return item
        })
    }
    static func dismiss(id: String, in items: [Record]) -> [Record] {
        capped(items.map { item in
            var item = item
            if item.id == id && item.isActive {
                item.status = .dismissed
                if item.resolutionSummary == nil { item.resolutionSummary = "Dismissed" }
            }
            return item
        })
    }
    static func markWebLinkOpened(id: String, in items: [Record]) -> [Record] {
        capped(items.map { item in
            var item = item
            if item.id == id {
                item.status = .resolved
                item.resolutionSummary = "Opened"
            }
            return item
        })
    }
    /// Clear read/resolved/dismissed/expired; unread stays.
    static func clearRead(_ items: [Record]) -> [Record] {
        items.filter { $0.status == .unread }
    }
    static func resolve(referenceId: String, status: Status,
                        summary: String, in items: [Record]) -> [Record] {
        capped(items.map { item in
            var item = item
            if item.referenceId == referenceId {
                item.status = status
                item.resolutionSummary = summary
            }
            return item
        })
    }
    /// Session-bound records (dialogs/permissions) expire on
    /// restore ("Expired (previous session)") and on logout
    /// ("Expired (logged out)"); only active ones change.
    static func expireSessionBound(_ items: [Record], summary: String) -> [Record] {
        capped(items.map { item in
            var item = item
            if item.sessionBound && item.isActive {
                item.status = .expired
                if item.resolutionSummary == nil { item.resolutionSummary = summary }
            }
            return item
        })
    }

    static func scriptPermissionRefId(taskId: String, itemId: String, questions: Int) -> String {
        "perm:\(taskId):\(itemId):\(questions)"
    }
    static func scriptDialogRefId(objectId: String, channel: Int, receivedAtMs: Int64) -> String {
        "dlg:\(objectId):\(channel):\(receivedAtMs)"
    }

    // MARK: LoadURL validation (http/https + host only)

    enum LoadUrlResult: Equatable {
        case valid(url: String, scheme: String, host: String)
        case rejected(reason: String)
    }
    static func validateLoadUrl(_ raw: String?) -> LoadUrlResult {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .rejected(reason: "Empty URL") }
        if trimmed.unicodeScalars.contains(where: {
            CharacterSet.whitespacesAndNewlines.contains($0)
                || CharacterSet.controlCharacters.contains($0)
        }) {
            return .rejected(reason: "URL contains invalid whitespace or control characters")
        }
        guard let components = URLComponents(string: trimmed) else {
            return .rejected(reason: "Malformed URL")
        }
        guard let scheme = components.scheme?.lowercased() else {
            return .rejected(reason: "Missing URL scheme")
        }
        if scheme != "https" && scheme != "http" {
            return .rejected(reason: "Unsupported scheme '\(scheme)' (only https and http are allowed)")
        }
        guard let host = components.host, !host.isEmpty else {
            return .rejected(reason: "URL must include a destination host")
        }
        return .valid(url: trimmed, scheme: scheme, host: host)
    }

    /// IM_GOTO_URL (28): NUL-terminated URL in binaryBucket,
    /// prompt in message; else extract https?:// from message
    /// (trailing . , ; ) trimmed).
    static func parseGotoUrl(message: String, binaryBucket: [UInt8]) -> (prompt: String, url: String) {
        var bucket = String(decoding: binaryBucket, as: UTF8.self)
        while bucket.hasSuffix("\0") { bucket.removeLast() }
        bucket = bucket.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bucket.isEmpty {
            return (message.trimmingCharacters(in: .whitespacesAndNewlines), bucket)
        }
        if let range = message.range(of: "https?://\\S+",
                                      options: [.regularExpression, .caseInsensitive]) {
            var extracted = String(message[range])
            while let last = extracted.last, ".,;)".contains(last) { extracted.removeLast() }
            var prompt = message
            prompt.removeSubrange(range)
            return (prompt.trimmingCharacters(in: .whitespacesAndNewlines), extracted)
        }
        return (message.trimmingCharacters(in: .whitespacesAndNewlines), "")
    }

    // MARK: Script permissions (llscriptruntimeperms.h)

    static let permDebit = 0x0002
    static let permPrivilegedDebit = 0x80000
    static let cautionPermissions = permDebit | permPrivilegedDebit
    static func requiresCaution(questions: Int) -> Bool {
        questions & cautionPermissions != 0
    }
    static func isDebitRequest(questions: Int) -> Bool {
        questions & permDebit != 0
    }
    static func permissionLabels(questions: Int) -> [String] {
        let table: [(Int, String)] = [
            (0x0002, "Debit L$"), (0x0004, "Take Controls"),
            (0x0008, "Remap Controls"), (0x0010, "Animate Avatar"),
            (0x0020, "Attach to Avatar"), (0x0040, "Release Ownership"),
            (0x0080, "Change Links"), (0x0100, "Change Joints"),
            (0x0200, "Change Permissions"), (0x0400, "Track Camera"),
            (0x0800, "Control Camera"), (0x1000, "Teleport"),
            (0x2000, "Experience"), (0x4000, "Manage Estate"),
            (0x8000, "Override Animations"), (0x10000, "Return Objects"),
            (0x20000, "Force Sit Avatar"), (0x40000, "Change Environment"),
            (0x80000, "Transfer L$ (Elevated)"),
        ]
        let out = table.filter { questions & $0.0 != 0 }.map { $0.1 }
        return out.isEmpty ? ["Script Permission (0x\(String(questions, radix: 16)))"] : out
    }
    static func permissionTitle(questions: Int) -> String {
        if isDebitRequest(questions: questions) { return "L$ Debit Permission Warning" }
        if requiresCaution(questions: questions) { return "Elevated Script Permission Warning" }
        return "Script Permission Request"
    }
    static func permissionBody(questions: Int) -> String {
        let perms = permissionLabels(questions: questions).joined(separator: ", ")
        if isDebitRequest(questions: questions) {
            return "Granting Debit L$ lets this script take L$ from your account. Deny unless you trust the owner."
        }
        if requiresCaution(questions: questions) {
            return "This script requests elevated permissions (\(perms)). Deny unless you trust the owner."
        }
        return "Requests: \(perms)"
    }
    /// Audit line prefix on grant/deny.
    static func permissionAuditPrefix(questions: Int) -> String {
        requiresCaution(questions: questions)
            ? "[Script Security Audit] " : "[Script Permissions] "
    }

    // MARK: Record builders (exact titles/subtitles)

    static func alertRecord(id: String, message: String, modal: Bool,
                            senderName: String = "", senderId: String? = nil,
                            senderIsObject: Bool = false,
                            timestampMs: Int64) -> Record? {
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return nil }
        let subtitle = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        return Record(
            id: id, category: .alerts, kind: .simulatorAlert,
            title: senderIsObject ? "Object Alert" : "Simulator Alert",
            subtitle: subtitle, body: clean, timestampMs: timestampMs,
            modal: modal, senderId: senderId,
            senderName: subtitle.isEmpty ? nil : subtitle,
            senderIsObject: senderIsObject, sessionBound: false)
    }
    static func webLinkRecord(id: String, objectName: String,
                              objectId: String?, message: String,
                              url: String, timestampMs: Int64) -> Record {
        let cleanUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        var host: String? = nil
        if case .valid(_, _, let validHost) = validateLoadUrl(cleanUrl) { host = validHost }
        let sender = objectName.isEmpty ? "Scripted Object" : objectName
        return Record(
            id: id, category: .links, kind: .webLink,
            title: "Web Link Request", subtitle: sender,
            body: message.trimmingCharacters(in: .whitespacesAndNewlines),
            timestampMs: timestampMs, url: cleanUrl, host: host,
            senderId: objectId, senderName: sender,
            senderIsObject: true, sessionBound: false)
    }
    static func scriptDialogRecord(id: String, dialog: MacScriptDialog) -> Record {
        let objectLabel = dialog.objectName.isEmpty ? "Scripted Object" : dialog.objectName
        return Record(
            id: id, category: .actionable, kind: .scriptDialog,
            title: "Script Dialog",
            subtitle: dialog.ownerName.isEmpty
                ? objectLabel : "\(objectLabel) · by \(dialog.ownerName)",
            body: dialog.message.isEmpty ? "Script menu awaiting response" : dialog.message,
            timestampMs: dialog.receivedAtMs,
            senderId: dialog.objectId, senderName: objectLabel,
            senderIsObject: true,
            referenceId: scriptDialogRefId(objectId: dialog.objectId,
                                           channel: dialog.channel,
                                           receivedAtMs: dialog.receivedAtMs),
            sessionBound: true)
    }

    /// Pinned vectors mirroring Android test values.
    static var pinnedVectorsPass: Bool {
        let debit = permDebit | 0x0010
        let many = (0..<205).map {
            Record(id: "n\($0)", category: .alerts, kind: .simulatorAlert,
                   title: "t", timestampMs: Int64($0))
        }
        let dialog = MacScriptDialog(
            id: "d1", objectId: "obj", objectName: "", ownerName: "",
            message: "", channel: 7, imageId: "", buttons: [],
            ownerId: nil, receivedAtMs: 42)
        let goto = parseGotoUrl(message: "Visit https://example.com/x.",
                                binaryBucket: [])
        return alertMessageLow == 134 && agentAlertMessageLow == 135
            && loadUrlLow == 194 && imGotoUrl == 28 && imMessageBox == 1
            && imFromTaskAsAlert == 31 && maxHistory == 200
            && requiresCaution(questions: debit) && isDebitRequest(questions: debit)
            && requiresCaution(questions: permPrivilegedDebit)
            && !isDebitRequest(questions: permPrivilegedDebit)
            && !requiresCaution(questions: 0x0010)
            && permissionLabels(questions: debit) == ["Debit L$", "Animate Avatar"]
            && permissionLabels(questions: 0x0080) == ["Change Links"]
            && permissionLabels(questions: 0) == ["Script Permission (0x0)"]
            && permissionTitle(questions: debit) == "L$ Debit Permission Warning"
            && permissionTitle(questions: permPrivilegedDebit)
                == "Elevated Script Permission Warning"
            && capped(many).count == 200 && unreadCount(capped(many)) == 200
            && validateLoadUrl(" https://example.com/a ")
                == .valid(url: "https://example.com/a", scheme: "https", host: "example.com")
            && validateLoadUrl("") == .rejected(reason: "Empty URL")
            && validateLoadUrl("file:///etc/passwd")
                == .rejected(reason: "Unsupported scheme 'file' (only https and http are allowed)")
            && validateLoadUrl("https://") == .rejected(reason: "URL must include a destination host")
            && goto.prompt == "Visit" && goto.url == "https://example.com/x"
            && scriptDialogRefId(objectId: "obj", channel: 7, receivedAtMs: 42)
                == "dlg:obj:7:42"
            && scriptPermissionRefId(taskId: "t", itemId: "i", questions: 2)
                == "perm:t:i:2"
            && scriptDialogRecord(id: "x", dialog: dialog).subtitle == "Scripted Object"
            && scriptDialogRecord(id: "x", dialog: dialog).body
                == "Script menu awaiting response"
            && alertRecord(id: "a", message: "  ", modal: false, timestampMs: 1) == nil
            && !shouldBanner(many[0], doNotDisturb: true)
    }
}

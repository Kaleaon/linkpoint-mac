import Foundation

// MARK: - Group chat sessions, group notices, and pending offers (PR #5)
//
// The macOS shell-side piece of Android PR #5 ("feat: group chat
// sessions, group notices, and interactive pending offer cards",
// merged on Linkpoint-Android main as 0637ec86, mirror cycle 82).
// Android's core half lives in the ANDROID TRUNK core, not in
// linkpoint-base commonMain — so this file does NOT transliterate
// the trunk core. It translates the PR's shell behaviour onto the
// surface linkpoint-base ALREADY exposes (base ViewerSession.kt /
// GroupStore.kt / Models.kt — the pins below), and records the
// trunk-vs-base divergences as base follow-ups in
// docs/GROUP-CHAT-NOTICES-OFFERS-MACOS.md (F82-B1–F82-B4) instead
// of re-implementing the core in Swift.
//
// macOS parameters (DIFFERENT PARAMETERS RULE, Joe Nov 30): group
// chat sessions are a desktop source-list / detail surface, not
// phone tabs — a resizable window, keyboard-first (Tab order,
// Return to send, Escape to dismiss/close), sessions as a sidebar
// list. Group notices are list / detail / compose in the same
// resizable window. Pending offers are desktop cards/panels with
// Accept / Decline / Dismiss. Nothing here is copied from the iOS
// leg; iOS work goes only to Kaleaon/Linkpoint-Apple.
//
// FIRST XCODE BUILD: this file is pure Foundation (no
// LinkpointBase import) and has no Xcode-only surface. The adapter
// (`MacGroupChatSessionAdapter.swift`) carries the framework
// pins. No live group-chat leg exists from this code (needs a live
// session + a group — Joe-gated); the vectors file checks the pure
// logic against the trunk's GroupAndOffersTest contract.

// MARK: Caps (trunk ViewerSession.kt:70/73/76, merge 0637ec86)

/// Maximum concurrent active group chat sessions kept joined at
/// once, so large group lists never stall the network (trunk
/// `MAX_ACTIVE_GROUP_SESSIONS`, ViewerSession.kt:70). The base
/// keeps no cap of its own — `GroupStore.noteSession` grows
/// unbounded — so the shell enforces the eviction order (see
/// `macGroupSessionEvictionOrder`) and the base follow-up F82-B3
/// asks the base to bound it.
public let macMaxActiveGroupSessions = 16

/// Maximum received group notices retained in session memory
/// (trunk `MAX_GROUP_NOTICES`, ViewerSession.kt:73). The base
/// `GroupStore.notices` map is likewise unbounded; the shell caps
/// its presented list here (see `macGroupNoticeMerge`).
public let macMaxGroupNotices = 100

/// Maximum lines retained per open group chat session (trunk
/// `MAX_GROUP_CHAT_PER_SESSION`, ViewerSession.kt:76). The base
/// `chat` flow is uncapped; the shell caps the per-session
/// transcript here (see `macGroupChatMerge`).
public let macMaxGroupChatPerSession = 500

/// The presentation cap for pending offers (the Android banner
/// shows one offer at a time with a "1 of N" pager; the script
/// dialog precedent caps its presentation queue at 25 —
/// `MacScriptDialog.maxPendingDialogs`). The base offers queue
/// itself is uncapped; the shell never truncates the core's
/// queue, it pages through it.
public let macMaxPresentedOffers = 25

// MARK: - ImprovedInstantMessage dialog codes

/// Standard Second Life / OpenSimulator `ImprovedInstantMessage`
/// dialog codes (`EInstantMessage` in `llinstantmessage.h`).
/// Trunk: `Messages.kt:17` (ImDialog, merge 0637ec86). Base:
/// `Messages.kt:23` (ImDialog, same values). Two names differ
/// between the trunks and mean the same wire value — see the
/// comments on `sessionLeave` / `sessionDrop`.
public enum MacImDialog {
    public static let messageFromAgent = 0
    public static let groupInvitation = 3
    public static let inventoryOffered = 4
    public static let inventoryAccepted = 5
    public static let inventoryDeclined = 6
    public static let groupVote = 7
    public static let taskInventoryOffered = 9
    public static let taskInventoryAccepted = 10
    public static let taskInventoryDeclined = 11
    public static let sessionGroupStart = 15
    public static let sessionSend = 17
    /// Trunk name (`SESSION_LEAVE`, Messages.kt). The base calls
    /// the same value 18 `SESSION_DROP` (base Messages.kt:44) —
    /// same wire byte, different name. The shell sends 18 either
    /// way, via base `leaveGroupChat`.
    public static let sessionLeave = 18
    public static let sessionDrop = 18
    public static let messageFromObject = 19
    public static let lureUser = 22
    public static let acceptLure = 23
    public static let denyLure = 24
    public static let groupNotice = 32
    public static let groupNoticeInventoryAccepted = 33
    public static let groupNoticeInventoryDeclined = 34
    public static let groupInvitationAccept = 35
    public static let groupInvitationDecline = 36
    public static let groupNoticeRequested = 37
    public static let friendshipOffered = 38
    public static let friendshipAccepted = 39
    public static let friendshipDeclined = 40
    public static let typingStart = 41
    public static let typingStop = 42
}

// MARK: - Asset type labels (trunk Models.kt:201-219)

/// The viewer asset-type label for an inventory asset type
/// (trunk `PendingOffer.assetTypeLabelFor`, Models.kt:201).
/// Verbatim table — the shell never invents a label.
public func macAssetTypeLabelFor(_ assetType: Int) -> String {
    switch assetType {
    case 0: return "Texture"
    case 1: return "Sound"
    case 2: return "Calling Card"
    case 3: return "Landmark"
    case 5: return "Clothing"
    case 6: return "Object"
    case 7: return "Notecard"
    case 8: return "Folder"
    case 10: return "Script"
    case 13: return "Body Part"
    case 20: return "Animation"
    case 21: return "Gesture"
    case 49: return "Mesh"
    case 56: return "Settings"
    case 57: return "Material"
    default: return "Item"
    }
}

// MARK: - Group chat

/// One line in a group chat session, kept separate from 1-to-1
/// resident IMs (trunk `GroupChatEntry`, Models.kt:223). The base
/// has no `GroupChatEntry` type — group lines arrive in the base
/// `chat` flow as `ChatEntry` values whose `sessionId` is the
/// group id (base ViewerSession.kt:1612-1614, 1700-1702), so the
/// adapter builds these from `ChatEntry` (see F82-B2).
public struct MacGroupChatEntry: Equatable, Identifiable {
    public let id: Int64
    public let groupId: String
    public let fromId: String?
    public let fromName: String
    public let text: String
    public let outgoing: Bool
    public let timestampMs: Int64
    /// True when the grid held the message for offline delivery.
    public let offline: Bool

    public init(id: Int64, groupId: String, fromId: String?, fromName: String, text: String, outgoing: Bool, timestampMs: Int64, offline: Bool = false) {
        self.id = id
        self.groupId = groupId
        self.fromId = fromId
        self.fromName = fromName
        self.text = text
        self.outgoing = outgoing
        self.timestampMs = timestampMs
        self.offline = offline
    }
}

/// One group chat session as the sidebar shows it: the group, its
/// joined state from `GroupStore.chats` (base Models.kt:210
/// `GroupChatSession`), the last line for the preview, and the
/// notice count for the badge.
public struct MacGroupChatSession: Equatable, Identifiable {
    public let id: String
    public let name: String
    public let acceptNotices: Bool
    /// True once the simulator confirmed the session start
    /// (base `GroupChatSession.joined`).
    public let joined: Bool
    public let lastMessage: MacGroupChatEntry?
    public let noticeCount: Int
    /// True while a chat-session invitation for this group waits.
    public let hasInvite: Bool

    public init(id: String, name: String, acceptNotices: Bool, joined: Bool, lastMessage: MacGroupChatEntry?, noticeCount: Int, hasInvite: Bool) {
        self.id = id
        self.name = name
        self.acceptNotices = acceptNotices
        self.joined = joined
        self.lastMessage = lastMessage
        self.noticeCount = noticeCount
        self.hasInvite = hasInvite
    }

    /// The sidebar preview line, mirroring Android's
    /// `GroupsChat` preview (ChatScreen.kt, merge 0637ec86):
    /// last message, else the live/ tap-to-join hint.
    public var preview: String {
        if let last = lastMessage {
            return "\(last.fromName): \(last.text)"
        }
        if joined {
            return "Session active — select to send a message"
        }
        return "Select to join group chat on demand"
    }
}

/// Merge new group-chat lines into a session's transcript:
/// deduplicate by id (the simulator echoes our own optimistic
/// send back — trunk ViewerSession.kt:1665-1671), keep arrival
/// order, cap at `macMaxGroupChatPerSession` (500), oldest
/// dropped. Pure — the trunk's `appendGroupChatEntry` rule.
public func macGroupChatMerge(existing: [MacGroupChatEntry], new: [MacGroupChatEntry], cap: Int = macMaxGroupChatPerSession) -> [MacGroupChatEntry] {
    var seen = Set(existing.map { $0.id })
    var merged = existing
    for entry in new where !seen.contains(entry.id) {
        seen.insert(entry.id)
        merged.append(entry)
    }
    if merged.count > cap {
        merged = Array(merged.suffix(cap))
    }
    return merged
}

/// The LRU eviction order for active group sessions (trunk
/// `startGroupSession`, ViewerSession.kt:2736-2755): the oldest
/// joined session is the eviction candidate once the count
/// passes `macMaxActiveGroupSessions` (16). `order` is oldest
/// first; returns the ids to evict, oldest first.
public func macGroupSessionEvictionOrder(order: [String], cap: Int = macMaxActiveGroupSessions) -> [String] {
    guard order.count > cap else { return [] }
    return Array(order.prefix(order.count - cap))
}

// MARK: - Group notices

/// Whether a notice's inventory attachment is still answerable
/// (trunk `NoticeAttachmentState`, Models.kt:233). The base
/// `GroupNotice` (Models.kt:204) carries NO attachment state —
/// the adapter tracks accept/decline locally in this session
/// only (base follow-up F82-B1); a relogin shows AVAILABLE
/// again, and the view says so.
public enum MacNoticeAttachmentState: String, Equatable {
    case available = "AVAILABLE"
    case accepted = "ACCEPTED"
    case declined = "DECLINED"
}

/// A received group notice (`IM_GROUP_NOTICE`, dialog = 32)
/// with optional inventory attachment metadata (trunk
/// `GroupNotice`, Models.kt:236). The base model differs in two
/// fields — `timestampSec` (seconds, not ms) and `attachment`
/// (a `GroupNoticeAttachment` struct, not flat fields) — the
/// adapter maps them (see F82-B2).
public struct MacGroupNotice: Equatable, Identifiable {
    public let id: String
    public let groupId: String
    public let groupName: String
    public let senderName: String
    public let subject: String
    public let body: String
    public let timestampMs: Int64
    public let hasAttachment: Bool
    public let attachmentAssetType: Int?
    public let attachmentName: String?
    public let attachmentState: MacNoticeAttachmentState

    public init(id: String, groupId: String, groupName: String, senderName: String, subject: String, body: String, timestampMs: Int64, hasAttachment: Bool, attachmentAssetType: Int? = nil, attachmentName: String? = nil, attachmentState: MacNoticeAttachmentState = .available) {
        self.id = id
        self.groupId = groupId
        self.groupName = groupName
        self.senderName = senderName
        self.subject = subject
        self.body = body
        self.timestampMs = timestampMs
        self.hasAttachment = hasAttachment
        self.attachmentAssetType = attachmentAssetType
        self.attachmentName = attachmentName
        self.attachmentState = attachmentState
    }

    /// The attachment's type label, or nil when there is no
    /// attachment (trunk `GroupNotice.attachmentTypeLabel`,
    /// Models.kt:248-249).
    public var attachmentTypeLabel: String? {
        guard hasAttachment else { return nil }
        return macAssetTypeLabelFor(attachmentAssetType ?? -1)
    }

    /// The subject as shown, defaulting like the trunk card
    /// (InfoScreens.kt `GroupNoticeCard`).
    public var displaySubject: String {
        subject.isEmpty ? "Group Notice" : subject
    }

    /// The "Group · From sender" meta line of the trunk card.
    public var metaLine: String {
        "\(groupName.isEmpty ? "—" : groupName) · From \(senderName.isEmpty ? "—" : senderName)"
    }
}

/// One row of a group's archived notice list
/// (`GroupNoticesListReply`, Low 59; base `GroupNoticeSummary`,
/// Models.kt:191). The body is fetched per notice via base
/// `requestGroupNotice`.
public struct MacGroupNoticeSummary: Equatable, Identifiable {
    public let id: String
    public let timestampSec: Int64
    public let fromName: String
    public let subject: String
    public let hasAttachment: Bool
    public let assetType: Int

    public init(id: String, timestampSec: Int64, fromName: String, subject: String, hasAttachment: Bool, assetType: Int) {
        self.id = id
        self.timestampSec = timestampSec
        self.fromName = fromName
        self.subject = subject
        self.hasAttachment = hasAttachment
        self.assetType = assetType
    }
}

/// Merge a received notice into the newest-first list:
/// deduplicate by id (the list path and the IM path feed one
/// store — base Models.kt:201-203), newest first, cap at
/// `macMaxGroupNotices` (100). Pure — the trunk's
/// `GROUP_NOTICE` branch rule (ViewerSession.kt:1525).
public func macGroupNoticeMerge(existing: [MacGroupNotice], notice: MacGroupNotice, cap: Int = macMaxGroupNotices) -> [MacGroupNotice] {
    var merged = [notice] + existing.filter { $0.id != notice.id }
    if merged.count > cap {
        merged = Array(merged.prefix(cap))
    }
    return merged
}

// MARK: - Pending offers

/// Which kind of pending offer a card is (base `PendingOffer`,
/// Models.kt:288 — one sealed class, seven subclasses). The
/// trunk's `PendingOffer` (Models.kt:145) names two of them
/// differently: trunk `InventoryOffer` ≡ base `Inventory`
/// (dialog 4 / 9), trunk `GroupInvitation` ≡ base `GroupInvite`
/// (dialog 3) — same wire dialogs, different type names (F82-B2).
public enum MacPendingOfferKind: String, Equatable {
    case lure
    case friend
    case inventory
    case groupInvite
    case scriptDialog
    case scriptPermissions
    case loadUrl
}

/// Something another resident or scripted object asked of us
/// that needs an explicit answer (trunk `PendingOffer`,
/// Models.kt:145; base `PendingOffer`, Models.kt:288).
public struct MacPendingOffer: Equatable, Identifiable {
    public let id: String
    public let kind: MacPendingOfferKind
    public let fromId: String
    public let fromName: String
    public let text: String
    /// Inventory offers only: the asset type (trunk
    /// `InventoryOffer.assetType`, Models.kt:169).
    public let assetType: Int?
    /// Inventory offers only: true when the offer came from a
    /// scripted in-world object (dialog 9) rather than a
    /// resident (dialog 4).
    public let isTaskOffer: Bool
    /// Group invitations only: the enrollment fee in L$
    /// (trunk `GroupInvitation.membershipFee`, Models.kt:187).
    public let membershipFee: Int?
    /// Group invitations only: the group id / name.
    public let groupId: String?
    public let groupName: String?
    /// Load-URL offers only: the page to open (base
    /// `PendingOffer.LoadUrl.url`, Models.kt:370-373). Accepting
    /// one has no wire reply — the shell opens the URL.
    public let url: String?

    public init(id: String, kind: MacPendingOfferKind, fromId: String, fromName: String, text: String, assetType: Int? = nil, isTaskOffer: Bool = false, membershipFee: Int? = nil, groupId: String? = nil, groupName: String? = nil, url: String? = nil) {
        self.id = id
        self.kind = kind
        self.fromId = fromId
        self.fromName = fromName
        self.text = text
        self.assetType = assetType
        self.isTaskOffer = isTaskOffer
        self.membershipFee = membershipFee
        self.groupId = groupId
        self.groupName = groupName
        self.url = url
    }

    /// The card title, mirroring Android's `PendingOffersBanner`
    /// (InfoScreens.kt, merge 0637ec86).
    public var title: String {
        switch kind {
        case .lure: return "Teleport Offer"
        case .friend: return "Friendship Offer"
        case .inventory: return isTaskOffer ? "Object Inventory Offer" : "Inventory Offer"
        case .groupInvite: return "Group Invitation"
        case .scriptDialog: return "Script Dialog"
        case .scriptPermissions: return "Script Permissions"
        case .loadUrl: return "Web Page Offer"
        }
    }

    /// The sender line for inventory offers (the trunk banner
    /// appends " (scripted object)" for task offers).
    public var senderLabel: String {
        let base = fromName.isEmpty ? "—" : fromName
        if kind == .inventory && isTaskOffer {
            return base + " (scripted object)"
        }
        return base
    }

    /// The fee line for group invitations: "L$<fee> to join" or
    /// "Free to join" (the trunk banner shows the fee upfront).
    public var feeLine: String? {
        guard kind == .groupInvite else { return nil }
        guard let fee = membershipFee else { return nil }
        return fee > 0 ? "L$\(fee) to join" : "Free to join"
    }

    /// The asset-type label for inventory offers.
    public var assetTypeLabel: String? {
        guard kind == .inventory, let assetType = assetType else { return nil }
        return macAssetTypeLabelFor(assetType)
    }
}

/// An invitation to a chat session (`ChatterBoxInvitation`):
/// a group session when the session id is one of our groups
/// (base `GroupChatInvite`, Models.kt:217). Accepting joins via
/// the `ChatSessionRequest` capability; declining has no wire
/// form and is local only (base ViewerSession.kt:3765-3790).
public struct MacGroupChatInvite: Equatable, Identifiable {
    public let id: String
    public let fromId: String
    public let fromName: String
    public let text: String
    /// True for the voice-session form of the invitation (no
    /// instantmessage block).
    public let voice: Bool

    public init(id: String, fromId: String, fromName: String, text: String, voice: Bool = false) {
        self.id = id
        self.fromId = fromId
        self.fromName = fromName
        self.text = text
        self.voice = voice
    }
}

// MARK: - Event-like notices and .ics export (trunk Ics.kt)

/// The event hint the trunk uses to highlight calendar export
/// on event-oriented group notices (trunk `Ics.kt`,
/// `EVENT_HINT`): event / party / dj / live / meeting / class /
/// show / concert / set / slt / am / pm / an ISO date.
private let macIcsEventHintPattern = "\\b(event|party|dj|live|meeting|class|show|concert|set|slt|am|pm|20\\d{2}-\\d{1,2}-\\d{1,2})\\b"

/// The SLurl pattern the trunk matches in notice text
/// (trunk `Ics.kt`, `SLURL_REGEX`).
private let macIcsSlurlPattern = "secondlife://[^\\s<>\"]+"

/// Heuristic for highlighting calendar export on
/// event-oriented group notices (trunk `Ics.looksLikeEventNotice`).
public func macGroupNoticeLooksLikeEvent(subject: String, body: String) -> Bool {
    let combined = "\(subject)\n\(body)"
    if let hint = try? NSRegularExpression(pattern: macIcsEventHintPattern, options: [.caseInsensitive]),
       hint.firstMatch(in: combined, range: NSRange(combined.startIndex..., in: combined)) != nil {
        return true
    }
    if let slurl = try? NSRegularExpression(pattern: macIcsSlurlPattern, options: [.caseInsensitive]),
       slurl.firstMatch(in: combined, range: NSRange(combined.startIndex..., in: combined)) != nil {
        return true
    }
    return false
}

/// The SLurl mentioned in a notice, if any (trunk
/// `Ics.fromGroupNotice` location extraction).
public func macSlurlInNotice(subject: String, body: String) -> String? {
    let combined = "\(subject)\n\(body)"
    guard let regex = try? NSRegularExpression(pattern: macIcsSlurlPattern, options: [.caseInsensitive]),
          let match = regex.firstMatch(in: combined, range: NSRange(combined.startIndex..., in: combined)),
          let range = Range(match.range, in: combined) else {
        return nil
    }
    return String(combined[range])
}

private let macIcsIsoPattern = "\\b(20\\d{2})-(\\d{1,2})-(\\d{1,2})(?:[T\\s]+(\\d{1,2}):(\\d{2}))?\\b"
private let macIcsUsPattern = "\\b(\\d{1,2})/(\\d{1,2})/(20\\d{2})(?:\\s+(?:at\\s+)?(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm|AM|PM)?)?\\b"

/// The Second Life time zone: America/Los_Angeles (SLT).
/// The trunk uses `ZoneId.of("America/Los_Angeles")` for SLT /
/// PST / PDT mentions (trunk `Ics.kt`, `SLT_ZONE`).
public let macSltTimeZone = TimeZone(identifier: "America/Los_Angeles")!

/// Extract a notice's start instant from its text (trunk
/// `Ics.parseNoticeStartInstant`): an ISO date, a US date, or
/// an am/pm time — in SLT when the text says SLT / PST / PDT,
/// in UTC when it says UTC / GMT, else the default zone.
/// Defaults to the next upcoming hour when nothing parses.
public func macNoticeStartDate(subject: String, body: String, now: Date = Date(), defaultTimeZone: TimeZone = TimeZone(secondsFromGMT: 0)!) -> Date {
    let combined = "\(subject)\n\(body)"
    let lower = combined.lowercased()
    let zone: TimeZone
    if lower.contains("slt") || lower.contains("pst") || lower.contains("pdt") {
        zone = macSltTimeZone
    } else if lower.contains("utc") || lower.contains("gmt") {
        zone = TimeZone(secondsFromGMT: 0)!
    } else {
        zone = defaultTimeZone
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone

    func ints(_ text: String, _ regex: NSRegularExpression) -> [Int]? {
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        var out: [Int] = []
        for i in 1..<match.numberOfRanges {
            let r = match.range(at: i)
            guard r.location != NSNotFound, let range = Range(r, in: text) else { out.append(0); continue }
            out.append(Int(text[range]) ?? 0)
        }
        return out
    }

    if let iso = try? NSRegularExpression(pattern: macIcsIsoPattern),
       let parts = ints(combined, iso), parts.count >= 3 {
        var comps = DateComponents()
        comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]
        comps.hour = parts.count > 3 ? parts[3] : 12
        comps.minute = parts.count > 4 ? parts[4] : 0
        if let date = calendar.date(from: comps) {
            return date
        }
    }
    if let us = try? NSRegularExpression(pattern: macIcsUsPattern),
       let parts = ints(combined, us), parts.count >= 3 {
        var comps = DateComponents()
        comps.year = parts[2]; comps.month = parts[0]; comps.day = parts[1]
        var hour = parts.count > 3 ? parts[3] : 12
        let minute = parts.count > 4 ? parts[4] : 0
        let ampm = combined.lowercased()
        if ampm.contains("pm") && hour < 12 { hour += 12 }
        if ampm.contains("am") && hour == 12 { hour = 0 }
        comps.hour = hour; comps.minute = minute
        if let date = calendar.date(from: comps) {
            return date
        }
    }
    // Default: the next upcoming hour (trunk `Ics.kt`).
    var comps = calendar.dateComponents([.year, .month, .day, .hour], from: now)
    comps.hour = (comps.hour ?? 0) + 1
    comps.minute = 0
    comps.second = 0
    return calendar.date(from: comps) ?? now.addingTimeInterval(3600)
}

/// Build the `.ics` text for a group notice (trunk
/// `Ics.fromGroupNotice` + `IcsEvent`): UID `<notice-id>
/// @linkpoint`, the subject (or the group name, or "Second Life
/// group notice"), the parsed start, a 60-minute duration, a
/// 15-minute reminder, and the SLurl as the location. The
/// description carries "Group: <name>" + "From: <sender>" + the
/// body. Pure — the view saves it through NSSavePanel.
public func macIcsTextForNotice(_ notice: MacGroupNotice, now: Date = Date(), durationMinutes: Int = 60) -> String {
    let start = macNoticeStartDate(subject: notice.subject, body: notice.body, now: now)
    let end = start.addingTimeInterval(TimeInterval(max(durationMinutes, 15) * 60))
    let summary = notice.subject.isEmpty
        ? (notice.groupName.isEmpty || notice.groupName == "—" ? "Second Life group notice" : notice.groupName)
        : notice.subject
    var descriptionLines: [String] = []
    if !notice.groupName.isEmpty && notice.groupName != "—" {
        descriptionLines.append("Group: \(notice.groupName)")
    }
    if !notice.senderName.isEmpty {
        descriptionLines.append("From: \(notice.senderName)")
    }
    if !notice.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        if !descriptionLines.isEmpty { descriptionLines.append("") }
        descriptionLines.append(notice.body.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ";", with: "\\;")
    }
    var lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Linkpoint//Group Notice//EN",
        "BEGIN:VEVENT",
        "UID:\(notice.id)@linkpoint",
        "DTSTAMP:\(formatter.string(from: now))",
        "DTSTART:\(formatter.string(from: start))",
        "DTEND:\(formatter.string(from: end))",
        "SUMMARY:\(esc(summary))",
    ]
    if !descriptionLines.isEmpty {
        lines.append("DESCRIPTION:\(esc(descriptionLines.joined(separator: "\n")))")
    }
    if let location = macSlurlInNotice(subject: notice.subject, body: notice.body) {
        lines.append("LOCATION:\(esc(location))")
    }
    lines.append("BEGIN:VALARM")
    lines.append("TRIGGER:-PT15M")
    lines.append("ACTION:DISPLAY")
    lines.append("END:VALARM")
    lines.append("END:VEVENT")
    lines.append("END:VCALENDAR")
    return lines.joined(separator: "\r\n") + "\r\n"
}

/// The suggested file name for an exported notice (trunk
/// `Ics.fileName(title)` shape: a slugged title + ".ics").
public func macIcsFileNameForNotice(_ notice: MacGroupNotice) -> String {
    let base = notice.subject.isEmpty ? "group-notice" : notice.subject
    let slug = base.lowercased()
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }
        .joined(separator: "-")
    let trimmed = String(slug.prefix(48))
    return (trimmed.isEmpty ? "group-notice" : trimmed) + ".ics"
}

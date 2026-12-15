import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the group chat view) that
// touches the generated framework for group chat, group notices,
// and pending offers. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/GROUP-CHAT-NOTICES-OFFERS-MACOS.md — it has NOT been
// compiled against a built framework (no Xcode on this VM; base
// Apple targets UNVERIFIED), and no live `ViewerSession` exists
// in the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm: Kotlin/Native
// derives it from the base project name `linkpoint-base`, so it
// may arrive as `LinkpointBase` or `linkpoint_base`) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.groups.value` — a public `val` of type
//     `StateFlow<List<GroupInfo>>` (base ViewerSession.kt:165);
//     the `.value` read is the ScriptDialog adapter precedent
//     (`session.offers.value`); confirm the Kotlin List surfaces
//     as NSArray and `GroupInfo.id` (a `Uuid`) surfaces with
//     `.description`;
//   * `ViewerSession.chat.value` — `StateFlow<List<ChatEntry>>`
//     (base ViewerSession.kt:110); group lines are the entries
//     whose `sessionId` is a group id (base
//     ViewerSession.kt:1612-1614); confirm `ChatEntry.sessionId`
//     (a nullable `Uuid`) surfaces as `Uuid?` and `timestampMs`
//     as Int64;
//   * `ViewerSession.offers.value` — `StateFlow<List<
//     PendingOffer>>` (base ViewerSession.kt:169); confirm the
//     sealed subclasses surface as `PendingOfferLure`,
//     `PendingOfferFriend`, `PendingOfferInventory`,
//     `PendingOfferGroupInvite`, `PendingOfferScriptDialog`,
//     `PendingOfferScriptPermissions`, `PendingOfferLoadUrl`
//     (the ScriptDialog adapter precedent reads
//     `PendingOfferScriptDialog` this way);
//   * `ViewerSession.groupStore` — a public `val` (base
//     ViewerSession.kt:261) whose `chats` / `notices` /
//     `noticeLists` / `invites` are StateFlows (base
//     GroupStore.kt:32-55); confirm the Kotlin Map surfaces as
//     NSDictionary with `Uuid` keys;
//   * `ViewerSession.openGroupChat(groupId:)` (base
//     ViewerSession.kt:3736), `sendGroupChat(groupId:text:)`
//     (:3743), `leaveGroupChat(groupId:)` (:3753),
//     `acceptGroupChatInvite(invite:)` (:3765),
//     `dismissGroupChatInvite(invite:)` (:3788),
//     `requestGroupNotices(groupId:)` (:3793),
//     `requestGroupNotice(noticeId:)` (:3799),
//     `sendGroupNotice(groupId:subject:body:attachmentItemId:)`
//     (:3810 — the Kotlin default `attachmentItemId = null`
//     exports with all parameters in Swift; pass nil),
//     `setGroupAcceptNotices(groupId:acceptNotices:listInProfile:)`
//     (:3934), `acceptOffer(offer:)` (:4823),
//     `declineOffer(offer:)` (:4856),
//     `respondToGroupNoticeAttachment(notice:accept:)` (:4897);
//     confirm the generated parameter labels and the Kotlin
//     Int → Int32 mapping on the Int arguments;
//   * `LinkpointBase.Uuid.parse(text:)` — the failable parse
//     (base Uuid.kt:80, returns `Uuid?`); prefer it over the
//     throwing `fromString` (Uuid.kt:76). The AreaSearch
//     precedent calls `Uuid.fromString` with `if let` — that
//     spelling is uncompiled (no Xcode here) and may need the
//     same `parse` correction on the first build; do not copy it.
// Do NOT work around a mismatch by re-implementing the group
// chat, notice, or offer wire behaviour in Swift: shared
// behaviour travels via linkpoint-base, always.
//
// BASE GAPS (recorded in docs/GROUP-CHAT-NOTICES-OFFERS-MACOS.md,
// NOT worked around here):
//   * F82-B1 — base `GroupNotice` carries no attachment state,
//     so accept/decline is tracked shell-locally this session
//     (`acceptedNoticeIds` / `declinedNoticeIds` below).
//   * F82-B2 — base has no `GroupChatEntry` / trunk-shaped
//     `GroupNotice` / trunk `PendingOffer.InventoryOffer` /
//     `GroupInvitation` types; the adapter maps the base types.
//   * F82-B3 — base keeps no 16-session / 100-notice /
//     500-line caps; the shell caps presentation only.
//   * F82-B4 — base has no notice `.ics` export; the shell
//     builds the text from the notice (pure, in MacGroupChat.swift).

/// The outcome of a group-chat / notice / offer verb: sent to
/// the base, or refused with the reason (the
/// `MacScriptDialogAnswerResult` pattern).
public enum MacGroupChatActionResult: Equatable {
    case sent
    case refused(String)
    case noSession
}

/// The group-chat half of the base session, behind a class the
/// Groups window and the session screen read: our groups, the
/// open group chat sessions, received group notices, archived
/// notice summaries, chat-session invitations, and the pending
/// offers queue — plus the verbs that answer them. Polls the
/// core once a second while attached (the filter-log precedent);
/// each fire is one synchronous `.value` snapshot.
@Observable
public final class MacGroupChatSessionAdapter {
    /// The groups as the sidebar shows them, name-sorted (the
    /// base keeps `_groups` sorted by lowercase name).
    public private(set) var sessions: [MacGroupChatSession] = []
    /// The selected group's id (canonical UUID string), or nil
    /// when no session is picked.
    public private(set) var selectedGroupId: String?
    /// The selected group's transcript, oldest first.
    public private(set) var lines: [MacGroupChatEntry] = []
    /// Received group notices, newest first (capped at 100).
    public private(set) var notices: [MacGroupNotice] = []
    /// Archived notice summaries per group, newest first
    /// (from `GroupNoticesListReply`, Low 59).
    public private(set) var noticeSummaries: [String: [MacGroupNoticeSummary]] = [:]
    /// Pending offers in the banner's scope: lures, friend
    /// requests, inventory offers, group invitations, and
    /// load-URL offers (script dialogs and script permissions
    /// live in the dialog sheet — cycle 37 — not here).
    /// Capped at 25 for presentation; the core queue is never
    /// truncated.
    public private(set) var offers: [MacPendingOffer] = []
    /// Chat-session invitations waiting for an answer.
    public private(set) var invites: [MacGroupChatInvite] = []
    /// One-line status for the window subtitle.
    public private(set) var statusLine: String = "No session — groups are unavailable until login."
    /// Whether a live session is attached.
    public private(set) var isSessionAttached: Bool = false

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var linesByGroup: [String: [MacGroupChatEntry]] = [:]
    @ObservationIgnored private var acceptedNoticeIds: Set<String> = []
    @ObservationIgnored private var declinedNoticeIds: Set<String> = []
    @ObservationIgnored private var requestedNoticeGroups: Set<String> = []
    private var drafts: [String: String] = [:]
    private var groupNames: [String: String] = [:]

    // MARK: Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists; until then the adapter
    /// holds no groups and the window shows the no-session
    /// state. Selecting a group opens its session lazily (the
    /// trunk's on-demand rule) and fetches its archived notice
    /// summaries once.
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        isSessionAttached = true
        startPolling()
        refreshFromCore()
    }

    /// Detach on logout / teardown. The groups, lines, notices,
    /// and offers clear with the session — the core clears its
    /// own stores on connect, and the shell holds no group state
    /// past the session that produced it. The shell-local
    /// attachment answers clear too (they are this session's).
    public func detach() {
        stopPolling()
        session = nil
        if isSessionAttached != false { isSessionAttached = false }
        if sessions != [] { sessions = [] }
        if selectedGroupId != nil { selectedGroupId = nil }
        if lines != [] { lines = [] }
        if notices != [] { notices = [] }
        if noticeSummaries != [:] { noticeSummaries = [:] }
        if offers != [] { offers = [] }
        if invites != [] { invites = [] }
        linesByGroup = [:]
        acceptedNoticeIds = []
        declinedNoticeIds = []
        requestedNoticeGroups = []
        if drafts != [:] { drafts = [:] }
        if groupNames != [:] { groupNames = [:] }
        if statusLine != "No session — groups are unavailable until login." { statusLine = "No session — groups are unavailable until login." }
    }

    /// Alias the session window's Log Out path uses, matching
    /// the other adapters' `resetOnDisconnected` spelling.
    public func resetOnDisconnected() {
        detach()
    }

    // MARK: Polling

    /// Poll the core once a second while attached (the
    /// filter-log precedent). The timer fires on the main run
    /// loop; each fire is one synchronous snapshot.
    public func startPolling() {
        guard pollTimer == nil, session != nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshFromCore()
        }
    }

    public func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: Selection and drafts

    /// The selected group's display name ("" when unknown).
    public var selectedGroupName: String {
        guard let id = selectedGroupId else { return "" }
        return sessions.first { $0.id == id }?.name ?? groupNames[id] ?? ""
    }

    /// The notices for the selected group, newest first.
    public var selectedGroupNotices: [MacGroupNotice] {
        guard let id = selectedGroupId else { return [] }
        return notices.filter { $0.groupId == id }
    }

    /// The archived summaries for the selected group.
    public var selectedGroupSummaries: [MacGroupNoticeSummary] {
        guard let id = selectedGroupId else { return [] }
        return noticeSummaries[id] ?? []
    }

    /// Select a group: opens its chat session lazily on demand
    /// (the trunk's `LaunchedEffect(gid)` rule) and fetches its
    /// archived notice summaries once per attach. Selecting the
    /// same group again is a no-op.
    public func selectGroup(_ groupId: String) {
        guard groupId != selectedGroupId else { return }
        selectedGroupId = groupId
        lines = linesByGroup[groupId] ?? []
        if let baseId = macGroupChatCoreUuid(groupId) {
            session?.openGroupChat(groupId: baseId)
            if !requestedNoticeGroups.contains(groupId) {
                requestedNoticeGroups.insert(groupId)
                session?.requestGroupNotices(groupId: baseId)
            }
        }
        refreshFromCore()
    }

    /// Close the selected session's detail (Escape): leaves the
    /// session on the wire (the trunk's Leave rule) and clears
    /// the selection. The transcript stays in `linesByGroup`
    /// until detach — leaving is not forgetting.
    @discardableResult
    public func closeSelectedGroup() -> MacGroupChatActionResult {
        guard let id = selectedGroupId else { return .refused("No group selected") }
        guard let session = session else { return .noSession }
        guard let baseId = macGroupChatCoreUuid(id) else { return .refused("Bad group id") }
        session.leaveGroupChat(groupId: baseId)
        if selectedGroupId != nil { selectedGroupId = nil }
        if lines != [] { lines = [] }
        refreshFromCore()
        return .sent
    }

    /// The composer draft for a group (kept per group so
    /// switching sessions never loses typed text).
    public func draft(for groupId: String) -> String {
        drafts[groupId] ?? ""
    }

    public func setDraft(_ text: String, for groupId: String) {
        drafts[groupId] = text
    }

    // MARK: Reading the core

    /// Re-read the core's groups, chat flow, group store, and
    /// offers, and rebuild the published state. Group lines
    /// come from `chat` entries whose `sessionId` is a group id
    /// (base ViewerSession.kt:1612-1614); notices come from
    /// `groupStore.notices` (full) with summaries from
    /// `groupStore.noticeLists`; offers come from `offers`.
    public func refreshFromCore() {
        guard let session = session else {
            if sessions != [] { sessions = [] }
            if lines != [] { lines = [] }
            if notices != [] { notices = [] }
            if noticeSummaries != [:] { noticeSummaries = [:] }
            if offers != [] { offers = [] }
            if invites != [] { invites = [] }
            if statusLine != "No session — groups are unavailable until login." { statusLine = "No session — groups are unavailable until login." }
            return
        }
        // Groups (base ViewerSession.kt:165).
        let rawGroups = (session.groups.value as? NSArray) ?? []
        var names: [String: String] = [:]
        var acceptNotices: [String: Bool] = [:]
        for item in rawGroups {
            guard let g = item as? LinkpointBase.GroupInfo else { continue }
            let id = g.id.description
            names[id] = g.name
            acceptNotices[id] = g.acceptNotices
        }
        if groupNames != names { groupNames = names }

        // Group chat sessions (base GroupStore.kt:50-52).
        var joined: [String: Bool] = [:]
        var joinedNames: [String: String] = [:]
        if let chats = session.groupStore.chats.value as? NSDictionary {
            for (key, value) in chats {
                guard let uuid = key as? LinkpointBase.Uuid,
                      let chat = value as? LinkpointBase.GroupChatSession else { continue }
                joined[uuid.description] = chat.joined
                if let name = chat.name, !name.isEmpty {
                    joinedNames[uuid.description] = name
                }
            }
        }

        // Chat lines per group (base ViewerSession.kt:110):
        // entries whose sessionId names a group.
        let rawChat = (session.chat.value as? NSArray) ?? []
        var perGroup: [String: [MacGroupChatEntry]] = [:]
        for item in rawChat {
            guard let entry = item as? LinkpointBase.ChatEntry,
                  let sessionId = entry.sessionId else { continue }
            let gid = sessionId.description
            guard names[gid] != nil || joined[gid] != nil else { continue }
            let line = MacGroupChatEntry(
                id: Int64(entry.id),
                groupId: gid,
                fromId: entry.fromId?.description,
                fromName: entry.fromName,
                text: entry.text,
                outgoing: entry.outgoing,
                timestampMs: Int64(entry.timestampMs),
                offline: entry.offline
            )
            perGroup[gid, default: []].append(line)
        }
        for (gid, existing) in linesByGroup {
            perGroup[gid] = macGroupChatMerge(existing: existing, new: perGroup[gid] ?? [])
        }
        linesByGroup = perGroup

        // Notices (base GroupStore.kt:32-37): full notices first,
        // summaries second. A notice's group name resolves from
        // the group list; unknown groups show "—" until the grid
        // sends the list (the trunk's fallback).
        let rawNotices = session.groupStore.notices.value as? NSDictionary ?? [:]
        var mergedNotices: [MacGroupNotice] = notices
        for (_, value) in rawNotices {
            guard let n = value as? LinkpointBase.GroupNotice else { continue }
            let id = n.id.description
            let gid = n.groupId.description
            let state: MacNoticeAttachmentState
            if acceptedNoticeIds.contains(id) {
                state = .accepted
            } else if declinedNoticeIds.contains(id) {
                state = .declined
            } else {
                state = .available
            }
            let mapped = MacGroupNotice(
                id: id,
                groupId: gid,
                groupName: names[gid] ?? joinedNames[gid] ?? "—",
                senderName: n.fromName,
                subject: n.subject,
                body: n.body,
                timestampMs: Int64(n.timestampSec) * 1000,
                hasAttachment: n.attachment != nil,
                attachmentAssetType: n.attachment.map { Int($0.assetType) },
                attachmentName: n.attachment?.name,
                attachmentState: state
            )
            mergedNotices = macGroupNoticeMerge(existing: mergedNotices, notice: mapped)
        }
        // Notices the core dropped (session end) leave the list.
        let liveNoticeIds = Set(rawNotices.compactMap { ($0.value as? LinkpointBase.GroupNotice)?.id.description })
        if !liveNoticeIds.isEmpty {
            mergedNotices = mergedNotices.filter { liveNoticeIds.contains($0.id) }
        }
        if notices != mergedNotices { notices = mergedNotices }

        var summaries: [String: [MacGroupNoticeSummary]] = [:]
        if let lists = session.groupStore.noticeLists.value as? NSDictionary {
            for (key, value) in lists {
                guard let uuid = key as? LinkpointBase.Uuid,
                      let list = value as? NSArray else { continue }
                let mapped = list.compactMap { $0 as? LinkpointBase.GroupNoticeSummary }.map {
                    MacGroupNoticeSummary(
                        id: $0.id.description,
                        timestampSec: Int64($0.timestampSec),
                        fromName: $0.fromName,
                        subject: $0.subject,
                        hasAttachment: $0.hasAttachment,
                        assetType: Int($0.assetType)
                    )
                }.sorted { $0.timestampSec > $1.timestampSec }
                summaries[uuid.description] = mapped
            }
        }
        if noticeSummaries != summaries { noticeSummaries = summaries }

        // Chat-session invitations (base GroupStore.kt:53-55).
        let rawInvites = (session.groupStore.invites.value as? NSArray) ?? []
        invites = rawInvites.compactMap { $0 as? LinkpointBase.GroupChatInvite }.map {
            MacGroupChatInvite(
                id: $0.sessionId.description,
                fromId: $0.fromId.description,
                fromName: $0.fromName,
                text: $0.text,
                voice: $0.voice
            )
        }

        // Pending offers (base ViewerSession.kt:169), in the
        // banner's scope (see the `offers` doc comment).
        let rawOffers = (session.offers.value as? NSArray) ?? []
        var mappedOffers: [MacPendingOffer] = []
        for item in rawOffers {
            if let lure = item as? LinkpointBase.PendingOfferLure {
                mappedOffers.append(MacPendingOffer(id: lure.id.description, kind: .lure, fromId: lure.fromId.description, fromName: lure.fromName, text: lure.text))
            } else if let friend = item as? LinkpointBase.PendingOfferFriend {
                mappedOffers.append(MacPendingOffer(id: friend.id.description, kind: .friend, fromId: friend.fromId.description, fromName: friend.fromName, text: friend.text))
            } else if let inv = item as? LinkpointBase.PendingOfferInventory {
                mappedOffers.append(MacPendingOffer(id: inv.id.description, kind: .inventory, fromId: inv.fromId.description, fromName: inv.fromName, text: inv.text, assetType: Int(inv.assetType), isTaskOffer: inv.fromTask))
            } else if let invite = item as? LinkpointBase.PendingOfferGroupInvite {
                let gid = invite.fromId.description
                mappedOffers.append(MacPendingOffer(id: invite.id.description, kind: .groupInvite, fromId: gid, fromName: invite.fromName, text: invite.text, membershipFee: Int(invite.fee), groupId: gid, groupName: names[gid] ?? "—"))
            } else if let loadUrl = item as? LinkpointBase.PendingOfferLoadUrl {
                mappedOffers.append(MacPendingOffer(id: loadUrl.id.description, kind: .loadUrl, fromId: loadUrl.fromId.description, fromName: loadUrl.fromName, text: loadUrl.text, url: loadUrl.url))
            }
            // Script dialogs and script permissions are skipped
            // here: the dialog sheet (cycle 37) owns them.
        }
        if offers != Array(mappedOffers.prefix(macMaxPresentedOffers)) { offers = Array(mappedOffers.prefix(macMaxPresentedOffers)) }

        // Sidebar rows: every known group, plus any active /
        // chatted / noticed group the membership list has not
        // named yet (the trunk's `allGroups` rule).
        var rowIds: [String] = Array(names.keys)
        for extra in joined.keys + perGroup.keys + Set(notices.map { $0.groupId }) where !rowIds.contains(extra) {
            rowIds.append(extra)
        }
        let refreshedSessions = rowIds.sorted { (names[$0] ?? "").lowercased() < (names[$1] ?? "").lowercased() }.map { gid in
            MacGroupChatSession(
                id: gid,
                name: names[gid] ?? joinedNames[gid] ?? "—",
                acceptNotices: acceptNotices[gid] ?? true,
                joined: joined[gid] ?? false,
                lastMessage: perGroup[gid]?.last,
                noticeCount: notices.filter { $0.groupId == gid }.count,
                hasInvite: invites.contains { $0.id == gid }
            )
        }
        if sessions != refreshedSessions { sessions = refreshedSessions }
        if let selected = selectedGroupId {
            let refreshedLines = linesByGroup[selected] ?? []
            if lines != refreshedLines { lines = refreshedLines }
        }
        let refreshedStatus = sessions.isEmpty
            ? "No groups yet. Join a group or wait for the grid to send your group list."
            : "\(sessions.count) group\(sessions.count == 1 ? "" : "s") · \(notices.count) notice\(notices.count == 1 ? "" : "s") received · \(offers.count) pending offer\(offers.count == 1 ? "" : "s")"
        if statusLine != refreshedStatus { statusLine = refreshedStatus }
    }

    // MARK: Chat verbs

    /// Send a message to the selected group session (`IM_SESSION_SEND`,
    /// dialog = 17; base ViewerSession.kt:3743). The base starts the
    /// session lazily if needed; empty text is not sent (the base
    /// trims and drops it). The draft clears on send.
    @discardableResult
    public func sendGroupChat(text: String) -> MacGroupChatActionResult {
        guard let id = selectedGroupId else { return .refused("No group selected") }
        guard let session = session else { return .noSession }
        guard let baseId = macGroupChatCoreUuid(id) else { return .refused("Bad group id") }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .refused("Empty text is not a message") }
        session.sendGroupChat(groupId: baseId, text: trimmed)
        drafts[id] = ""
        refreshFromCore()
        return .sent
    }

    // MARK: Notice verbs

    /// Ask for one notice's full text; the answer (dialog 37)
    /// fills `groupStore.notices` (base ViewerSession.kt:3799).
    @discardableResult
    public func requestNotice(_ noticeId: String) -> MacGroupChatActionResult {
        guard let session = session else { return .noSession }
        guard let baseId = macGroupChatCoreUuid(noticeId) else { return .refused("Bad notice id") }
        session.requestGroupNotice(noticeId: baseId)
        refreshFromCore()
        return .sent
    }

    /// Post a notice to the selected group (base
    /// ViewerSession.kt:3810): an IM to the group, dialog 32,
    /// text packed as `subject + "|" + body`. No attachment in
    /// v1 — the attachment picker is a follow-up (F82-O-2);
    /// the base takes an optional inventory item id.
    @discardableResult
    public func sendNotice(subject: String, body: String) -> MacGroupChatActionResult {
        guard let id = selectedGroupId else { return .refused("No group selected") }
        guard let session = session else { return .noSession }
        guard let baseId = macGroupChatCoreUuid(id) else { return .refused("Bad group id") }
        guard !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .refused("A notice needs a subject or a body")
        }
        session.sendGroupNotice(groupId: baseId, subject: subject, body: body, attachmentItemId: nil)
        refreshFromCore()
        return .sent
    }

    /// Set whether a group's notices reach us and whether it
    /// lists in our profile (base ViewerSession.kt:3934,
    /// `SetGroupAcceptNotices`).
    @discardableResult
    public func setAcceptNotices(_ accept: Bool, listInProfile: Bool, for groupId: String) -> MacGroupChatActionResult {
        guard let session = session else { return .noSession }
        guard let baseId = macGroupChatCoreUuid(groupId) else { return .refused("Bad group id") }
        session.setGroupAcceptNotices(groupId: baseId, acceptNotices: accept, listInProfile: listInProfile)
        refreshFromCore()
        return .sent
    }

    /// Answer a notice's inventory attachment (base
    /// ViewerSession.kt:4897): dialog 33 on accept with the
    /// destination folder's id in the bucket, 34 with an empty
    /// bucket on decline. The state is shell-local this session
    /// (F82-B1); answering twice is refused — the trunk's
    /// `AVAILABLE` guard.
    @discardableResult
    public func respondToNoticeAttachment(_ notice: MacGroupNotice, accept: Bool) -> MacGroupChatActionResult {
        guard session != nil else { return .noSession }
        guard notice.hasAttachment else { return .refused("This notice has no attachment") }
        guard notice.attachmentState == .available else { return .refused("This attachment was already answered") }
        guard let baseNotice = baseNotice(for: notice) else { return .refused("Notice is no longer listed") }
        session?.respondToGroupNoticeAttachment(notice: baseNotice, accept: accept)
        if accept {
            acceptedNoticeIds.insert(notice.id)
        } else {
            declinedNoticeIds.insert(notice.id)
        }
        refreshFromCore()
        return .sent
    }

    private func baseNotice(for notice: MacGroupNotice) -> LinkpointBase.GroupNotice? {
        guard let session = session,
              let dict = session.groupStore.notices.value as? NSDictionary else { return nil }
        for (_, value) in dict {
            guard let n = value as? LinkpointBase.GroupNotice,
                  n.id.description == notice.id else { continue }
            return n
        }
        return nil
    }

    // MARK: Invite verbs

    /// Accept a chat-session invitation through the
    /// `ChatSessionRequest` capability (base
    /// ViewerSession.kt:3765). Declining has no wire form —
    /// dismissing is local only.
    @discardableResult
    public func acceptInvite(_ invite: MacGroupChatInvite) -> MacGroupChatActionResult {
        guard let session = session else { return .noSession }
        guard let baseInvite = baseInvite(for: invite) else { return .refused("Invitation is no longer listed") }
        session.acceptGroupChatInvite(invite: baseInvite)
        refreshFromCore()
        return .sent
    }

    /// Dismiss a chat-session invitation without joining (base
    /// ViewerSession.kt:3788 — no wire message exists).
    public func dismissInvite(_ invite: MacGroupChatInvite) {
        guard let session = session,
              let baseInvite = baseInvite(for: invite) else { return }
        session.dismissGroupChatInvite(invite: baseInvite)
        refreshFromCore()
    }

    private func baseInvite(for invite: MacGroupChatInvite) -> LinkpointBase.GroupChatInvite? {
        guard let session = session else { return nil }
        let raw = (session.groupStore.invites.value as? NSArray) ?? []
        return raw.compactMap { $0 as? LinkpointBase.GroupChatInvite }.first { $0.sessionId.description == invite.id }
    }

    // MARK: Offer verbs

    /// Accept a pending offer (base ViewerSession.kt:4823):
    /// lure (teleport), friend, inventory (files into its
    /// type's folder), group invitation (joins the group),
    /// load-URL (no wire reply — the view opens the URL).
    /// The offer leaves the queue either way.
    @discardableResult
    public func acceptOffer(_ offer: MacPendingOffer) -> MacGroupChatActionResult {
        guard let session = session else { return .noSession }
        guard let baseOffer = baseOffer(for: offer) else { return .refused("Offer is no longer queued") }
        session.acceptOffer(offer: baseOffer)
        refreshFromCore()
        return .sent
    }

    /// Decline a pending offer (base ViewerSession.kt:4856):
    /// friendship decline, lure decline (dialog 24), inventory
    /// decline (dialog +2), group-invitation decline, load-URL
    /// (local only). The offer leaves the queue either way.
    @discardableResult
    public func declineOffer(_ offer: MacPendingOffer) -> MacGroupChatActionResult {
        guard let session = session else { return .noSession }
        guard let baseOffer = baseOffer(for: offer) else { return .refused("Offer is no longer queued") }
        session.declineOffer(offer: baseOffer)
        refreshFromCore()
        return .sent
    }

    private func baseOffer(for offer: MacPendingOffer) -> LinkpointBase.PendingOffer? {
        guard let session = session else { return nil }
        let raw = (session.offers.value as? NSArray) ?? []
        return raw.compactMap { $0 as? LinkpointBase.PendingOffer }.first { $0.id.description == offer.id }
    }
}

/// Build a base Uuid from a Swift UUID string (the
/// AnimationOverride adapter precedent, `macAoCoreUuid` — but
/// via the failable `parse`, base Uuid.kt:80, not the throwing
/// `fromString`: a non-canonical string must fail here rather
/// than reach the core).
private func macGroupChatCoreUuid(_ string: String) -> LinkpointBase.Uuid? {
    LinkpointBase.Uuid.parse(text: string)
}

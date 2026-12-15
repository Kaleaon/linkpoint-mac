import Foundation
import Observation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the history view) that
// touches the generated framework for chat history. It is written
// against the standard Kotlin/Native Obj-C export shapes for the
// base symbols named in docs/U54-CHAT-HISTORY-MACOS.md — it has NOT
// been compiled against a built framework (no Xcode on this VM;
// base Apple targets UNVERIFIED), and no live `ViewerSession`
// exists in the shell yet, so no live session exists to construct
// this adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session exists,
// and it never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.chatHistoryStore` — a public `val` of type
//     `ChatHistoryStore` (`ViewerSession.kt:323`, base remote
//     `f251ca87`); confirm the property is exported (a `val`
//     on the class, not a getter-only shape the header drops);
//   * `ViewerSession.selfId` — a public `val` of type `Uuid?`
//     (`ViewerSession.kt:719`); confirm the optional `Uuid`
//     crosses as an optional and `.description` gives the
//     canonical lowercase string (the MacroSessionAdapter
//     precedent);
//   * `ChatHistoryStore.histories` — a public `val` of type
//     `StateFlow<Map<Uuid, ResidentHistory>>`
//     (`ChatHistory.kt`, `ChatHistoryStore.histories`); the
//     `.value` read is the Omnifilter adapter precedent
//     (`session.filterLog.value`) and the Area Search precedent
//     (`session.region.value as? LinkpointBase.RegionInfo`);
//     confirm the Kotlin `Map` → NSDictionary bridging with
//     `Uuid` keys, and that reading `.value` from the main actor
//     is safe (the camera adapter does the same);
//   * `ResidentHistory.syncing` (`Bool`), `.rows`
//     (`List<ServiceChatRow>`), `.lastSyncMs` (`Long` →
//     `Int64`) — the fields this adapter reads off the histories
//     map; confirm the data-class properties export with those
//     names and the list bridges as an NSArray;
//   * `ServiceChatRow` (`ChatHistory.kt`) — `conversationId`
//     (`String`), `msgId` (`String`), `fromId` (`Uuid`),
//     `fromName` (`String`), `message` (`String`), `dialog`
//     (`Int` → `Int32`), `createdAt` (`String`),
//     `createdAtUnix` (`Long` → `Int64`); confirm `fromId` is a
//     non-optional `Uuid` (`.description` for the String
//     direction) and `dialog` maps to `Int32`;
//   * `ChatHistoryStore.transcriptConsent` (`Bool`),
//     `.historySuppressed` (`Bool`), `.deletedBeforeTicks`
//     (`ULong` → `UInt64`) — public `var`s the shell sets
//     (`ChatHistory.kt`, `ChatHistoryStore`); confirm a Kotlin
//     `ULong` crosses as `UInt64` and is settable from Swift;
//   * `ViewerSession.requestChatHistory(residentId:)`
//     (`ViewerSession.kt:3411`) — confirm the generated
//     parameter label and that a `Uuid` argument is spelled
//     here as `LinkpointBase.Uuid`;
//   * `ViewerSession.chatHistoryEntries(residentId:limit:)`
//     (`ViewerSession.kt:3425`) — confirm the generated
//     parameter labels, that Kotlin `Int` maps to `Int32` for
//     `limit` (Kotlin default arguments do NOT cross into
//     Swift, so the 200 default is passed explicitly here),
//     and that the returned `List<ChatEntry>` bridges as an
//     NSArray of `ChatEntry`;
//   * `ChatEntry` (`Models.kt:9-38`) — `id` (`Long`),
//     `fromId` (`Uuid?`), `fromName` (`String`), `text`
//     (`String`), `timestampMs` (`Long`), `history` (`Bool`),
//     `outgoing` (`Bool`); confirm `fromId` is an optional
//     `Uuid` (`.description` for the String direction) and that
//     `history` is a plain `Bool`, not a getter-only property;
//   * `Uuid.fromString(_:)` — the Area Search precedent
//     (`LinkpointBase.Uuid.fromString(...)`); the Animation
//     Override adapter spells it
//     `LinkpointBase.Uuid.companion.fromString(string:)` — if
//     one form is missing from the header, use the other, in
//     this file only.
// Do NOT work around a mismatch by re-implementing the fetch,
// the pacing, the dedup, the merge, or the mute gate in Swift:
// shared behaviour travels via linkpoint-base, always. The shell
// reads the core's stitched view and hands the core the explicit
// request; the archive is the shell's own file, not a second
// fetch path.

import LinkpointBase

// MARK: - Conversation list entry

/// One resident in the history window's conversation picker: the
/// resident id, the display name the shell knows (from the last
/// live message or the archive index — "" when unknown), and
/// whether the core is syncing them right now.
public struct MacChatHistoryConversation: Equatable, Identifiable {
    public let id: String
    public let name: String
    public let isSyncing: Bool

    public init(id: String, name: String, isSyncing: Bool) {
        self.id = id
        self.name = name
        self.isSyncing = isSyncing
    }
}

// MARK: - The adapter

/// The chat-history half of the base session, behind a class the
/// history window drives once a session is connected. Attached
/// with the live `ViewerSession` — never before one exists.
///
/// Threading: the core owns the fetch, the 2.1 s pacing, the 429
/// gate, the dedup, the merge, the mute gate, and the per-login
/// store; this adapter adds no thread of its own. Reads of the
/// core's stitched view are synchronous
/// `chatHistoryEntries(residentId:limit:)` snapshots — the
/// camera/script-dialog precedent — and the view polls on a 1 s
/// timer while open (the filter-log precedent) instead of
/// subscribing, so no 1 Hz event flood and no new event kind.
///
/// The archive is the shell's durable half: the core's store is
/// cleared on each new login, so after login the adapter reads
/// the per-resident CSV back (oldest-first on disk, newest-first
/// in memory) and merges it with the core's stitched view by
/// occurrence — the core's `sameOccurrence` RECEIPT window
/// applied at display time, because `chatHistoryEntries` does
/// not surface the service `msg_id`. Archive WRITES go the
/// other way: the adapter reads the core store's
/// `ResidentHistory.rows` (full `ServiceChatRow`s, with ids) and
/// appends the new ones to the CSV. Display lines never become
/// rows — a line without a service id is never archived.
@Observable
public final class MacChatHistorySessionAdapter {
    /// The stitched conversation for the selected resident,
    /// oldest-first: archive rows + the core's stitched view,
    /// merged by occurrence, interleaved by timestamp.
    public private(set) var lines: [MacChatHistoryLine] = []
    /// The residents with history (from the core's list + the
    /// archive directory), for the picker's conversation list.
    public private(set) var conversations: [MacChatHistoryConversation] = []
    /// The selected resident's id (canonical lowercase UUID), or
    /// nil when no conversation is picked.
    public private(set) var selectedResidentId: String?
    /// The selected resident's display name ("" when unknown).
    public private(set) var selectedResidentName: String = ""
    /// One-line status for the menu bar / window subtitle.
    public private(set) var statusLine: String = "No session — history is unavailable until login."
    /// Whether the core is syncing the selected resident now.
    public private(set) var isSyncing: Bool = false
    /// Whether history may be presented at all (consent &&
    /// !suppressed) — the view's gate message reads this.
    public private(set) var historyAllowed: Bool = true
    /// Whether the grid offers the history caps. The core does
    /// not export a caps-available accessor, so this stays
    /// unknown until the first sync settles: it turns false only
    /// when a session is connected, the list has refreshed, and
    /// no conversation was ever listed — which on the local
    /// OpenSim is the caps-absent leg (the grid offers neither
    /// cap, so nothing is fetched). Until then the view says
    /// "no history yet", never "the grid has no history".
    public private(set) var capsAbsent: Bool = false

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var account: String?
    @ObservationIgnored private var archive: MacChatHistoryArchive?
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var listRefreshedOnce = false

    // MARK: Session cycle

    /// Attach the live session. The session cycle calls this once
    /// a `ViewerSession` exists; until then the adapter holds no
    /// lines and the window shows the no-session state. The
    /// account follows the login (see `setAccount`); the consent
    /// gate and the deletion cutoff are pushed into the core's
    /// store here, because the core's KDoc assigns those three
    /// fields to the shell.
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        pushShellGatesIntoCore()
        listRefreshedOnce = false
        refreshConversations()
        startPolling()
        refreshFromCore()
    }

    /// Detach on logout / teardown. The lines clear with the
    /// session — the core clears its own store on connect, and
    /// the shell holds no conversation past the session that
    /// produced it. The archive files stay on disk: they are the
    /// durable half, and the next login reads them back.
    public func detach() {
        stopPolling()
        session = nil
        if lines != [] { lines = [] }
        if conversations != [] { conversations = [] }
        if selectedResidentId != nil { selectedResidentId = nil }
        if selectedResidentName != "" { selectedResidentName = "" }
        if isSyncing != false { isSyncing = false }
        if capsAbsent != false { capsAbsent = false }
        listRefreshedOnce = false
        if statusLine != "No session — history is unavailable until login." { statusLine = "No session — history is unavailable until login." }
    }

    /// Alias the session window's Log Out path uses, matching the
    /// other adapters' `resetOnDisconnected` spelling.
    public func resetOnDisconnected() {
        detach()
    }

    /// Point the adapter (and its archive) at an account. Called
    /// from the app's login onChange, like the other adapters'
    /// `setAccount`. A nil account clears the archive pointer
    /// and the lines; a new account re-reads that account's
    /// archive directory for the conversation list. It never
    /// touches the session: the session cycle owns attach.
    public func setAccount(_ account: String?) {
        self.account = account
        archive = account.map { MacChatHistoryArchive(account: $0) }
        if lines != [] { lines = [] }
        if conversations != [] { conversations = [] }
        if selectedResidentId != nil { selectedResidentId = nil }
        if selectedResidentName != "" { selectedResidentName = "" }
        listRefreshedOnce = false
        if account == nil {
            if statusLine != "No session — history is unavailable until login." { statusLine = "No session — history is unavailable until login." }
        }
        pushShellGatesIntoCore()
        refreshConversations()
        refreshFromCore()
    }

    /// Push the shell-owned gates into the core's store: the
    /// transcript-consent setting (UserDefaults, default true)
    /// and the deletion cutoff from `chat_service_state.xml`.
    /// `historySuppressed` is left alone here — the session
    /// cycle sets it while a deletion or unsafe state is in
    /// flight, and this adapter must not clear another owner's
    /// suppression.
    private func pushShellGatesIntoCore() {
        guard let store = session?.chatHistoryStore else { return }
        store.transcriptConsent = MacChatHistoryConsent.transcriptConsent
        if let archive = archive {
            store.deletedBeforeTicks = archive.readDeletionCutoffTicks()
        }
    }

    /// Set the transcript-consent gate (the Settings CHAT pane's
    /// control) and push it into the core at once. Consent gates
    /// presentation, not capture.
    public func setTranscriptConsent(_ consent: Bool) {
        MacChatHistoryConsent.transcriptConsent = consent
        pushShellGatesIntoCore()
        refreshFromCore()
    }

    // MARK: Polling

    /// Poll the core's stitched view once a second while attached
    /// (the filter-log precedent). The timer fires on the main run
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

    // MARK: Conversations + selection

    /// Rebuild the conversation list from the core's histories map
    /// (listed residents) plus the archive directory (residents
    /// with a file but no live listing — e.g. after a relog before
    /// the hourly list refresh). The directory is the truth for
    /// archived residents; the core is the truth for sync state.
    public func refreshConversations() {
        var known = [String: MacChatHistoryConversation]()
        if let store = session?.chatHistoryStore,
           let histories = store.histories.value as? NSDictionary {
            listRefreshedOnce = true
            for (key, value) in histories {
                guard let uuid = key as? LinkpointBase.Uuid,
                      let history = value as? LinkpointBase.ResidentHistory else { continue }
                let id = uuid.description
                known[id] = MacChatHistoryConversation(
                    id: id,
                    name: known[id]?.name ?? "",
                    isSyncing: history.syncing)
            }
        }
        if let archive = archive {
            for id in archive.archivedResidentIds() where known[id] == nil {
                known[id] = MacChatHistoryConversation(id: id, name: "", isSyncing: false)
            }
        }
        let sorted = known.values.sorted { $0.id < $1.id }
        if conversations != sorted { conversations = sorted }
        if selectedResidentId == nil {
            if selectedResidentId != sorted.first?.id { selectedResidentId = sorted.first?.id }
            if selectedResidentName != sorted.first?.name ?? "" { selectedResidentName = sorted.first?.name ?? "" }
        }
        if let selected = selectedResidentId, known[selected] == nil {
            if selectedResidentId != sorted.first?.id { selectedResidentId = sorted.first?.id }
            if selectedResidentName != sorted.first?.name ?? "" { selectedResidentName = sorted.first?.name ?? "" }
        }
        // Caps-absent leg: a connected session whose list has
        // refreshed with no conversation ever listed offers no
        // history — on the local OpenSim that is the caps-absent
        // case (the grid offers neither cap). Before the first
        // refresh this stays false: "no history yet" is not
        // "the grid has no history".
        let nextCapsAbsent = session != nil && listRefreshedOnce && sorted.isEmpty
        if capsAbsent != nextCapsAbsent { capsAbsent = nextCapsAbsent }
    }

    /// Pick a conversation. Loads that resident's archive rows
    /// into the stitched view at once (the durable half is
    /// available immediately, before any fetch), then refreshes
    /// from the core.
    public func selectResident(id: String, name: String = "") {
        if selectedResidentId != id { selectedResidentId = id }
        if selectedResidentName != name { selectedResidentName = name }
        refreshFromCore()
    }

    // MARK: Reading the core's stitched view

    /// Re-read the core's stitched conversation for the selected
    /// resident and merge it with the archive rows: archive rows
    /// the core already covers are dropped by occurrence (same
    /// sender, same body, within the receipt window — the core's
    /// `sameOccurrence` RECEIPT window, applied at display time
    /// because the stitched view does not surface the service
    /// id), and the union is interleaved by timestamp, service
    /// rows first on a tie. Live lines keep their live order;
    /// history lines carry `isHistory` and are styled, not
    /// notified.
    public func refreshFromCore() {
        guard let session = session, let residentId = selectedResidentId else {
            if lines != [] { lines = [] }
            if isSyncing != false { isSyncing = false }
            return
        }
        let store = session.chatHistoryStore
        let nextAllowed = store.transcriptConsent && !store.historySuppressed
        if historyAllowed != nextAllowed { historyAllowed = nextAllowed }
        if !historyAllowed {
            if lines != [] { lines = [] }
            if isSyncing != false { isSyncing = false }
            let nextLine = store.historySuppressed
                ? "History is paused while a deletion is in progress."
                : "Chat history is off — turn on transcript logging in Settings → Chat."
            if statusLine != nextLine { statusLine = nextLine }
            return
        }
        guard let residentUuid = LinkpointBase.Uuid.fromString(residentId) else {
            if lines != [] { lines = [] }
            if isSyncing != false { isSyncing = false }
            if statusLine != "That conversation's id is not a UUID — nothing to show." { statusLine = "That conversation's id is not a UUID — nothing to show." }
            return
        }
        let raw = (session.chatHistoryEntries(residentId: residentUuid, limit: Int32(macChatHistoryStitchedLimit)) as? NSArray) ?? []
        let coreLines = raw.compactMap { $0 as? LinkpointBase.ChatEntry }.map { entry -> MacChatHistoryLine in
            MacChatHistoryLine(
                id: "core-\(entry.id)",
                fromId: entry.fromId?.description ?? "",
                fromName: entry.fromName,
                message: entry.text,
                dialog: 0,
                timestampMs: entry.timestampMs,
                isHistory: entry.history,
                isOutgoing: entry.outgoing,
                msgId: nil)
        }
        // The archive rows for this resident (newest-first in
        // memory). The archive's `rowFromFields` needs the agent
        // id to validate against; without a self id the load is
        // skipped rather than run unvalidated.
        let selfId = session.selfId?.description ?? ""
        var archiveLines: [MacChatHistoryLine] = []
        if let archive = archive, !selfId.isEmpty {
            archiveLines = archive.loadRows(residentId: residentId, agentId: selfId)
                .map { MacChatHistoryLine(row: $0, selfId: selfId) }
        }
        let liveCore = coreLines.filter { !$0.isHistory }
        let historyCore = coreLines.filter { $0.isHistory }
        let dedupedArchive = archiveLines.filter { line in
            !historyCore.contains { core in
                core.fromId == line.fromId && core.message == line.message
                    && abs(core.timestampMs - line.timestampMs) <= macChatHistoryMaxDeliveryDelaySec * 1000
            }
        }
        let allHistory = (historyCore + dedupedArchive).sorted { $0.timestampMs < $1.timestampMs }
        var merged = [MacChatHistoryLine]()
        merged.reserveCapacity(allHistory.count + liveCore.count)
        var h = 0
        for live in liveCore.sorted(by: { $0.timestampMs < $1.timestampMs }) {
            while h < allHistory.count && allHistory[h].timestampMs <= live.timestampMs {
                merged.append(allHistory[h])
                h += 1
            }
            merged.append(live)
        }
        while h < allHistory.count {
            merged.append(allHistory[h])
            h += 1
        }
        if lines != merged { lines = merged }
        if let histories = store.histories.value as? NSDictionary,
           let history = histories[residentUuid] as? LinkpointBase.ResidentHistory {
            if isSyncing != history.syncing { isSyncing = history.syncing }
        } else {
            if isSyncing { isSyncing = false }
        }
        let nextLine = statusLineFor(lines: merged, isSyncing: isSyncing, capsAbsent: capsAbsent)
        if statusLine != nextLine { statusLine = nextLine }
    }

    /// Ask the core for a prioritized sync of the selected
    /// resident — the shell calls this when a conversation is
    /// opened, so the newest rows arrive without waiting for the
    /// hourly list refresh. No-op when the caps are absent or
    /// history is gated off (the core's own guard, in
    /// `ViewerSession.requestChatHistory`): on the local OpenSim
    /// this is the caps-absent leg — nothing is fetched, 0
    /// `PersistentChat` URLs are requested, and the view stays
    /// on its empty state. Muted residents never sync (the
    /// session checks the mute list before fetching, failing
    /// closed) — the adapter never overrides that.
    public func requestOlder() {
        guard let session = session, let residentId = selectedResidentId,
              let residentUuid = LinkpointBase.Uuid.fromString(residentId) else { return }
        session.requestChatHistory(residentId: residentUuid)
        refreshFromCore()
    }

    /// Persist the selected resident's newly arrived service rows
    /// to the archive (oldest-first). Reads the core store's
    /// `ResidentHistory.rows` — full `ServiceChatRow`s, with
    /// service ids — and appends the ones the file does not
    /// already hold. Called by the view after a refresh that grew
    /// the history half: the core's store is per-login, the file
    /// is durable. Live lines are never archived — only rows the
    /// service vouched for.
    public func persistNewHistoryRows() {
        guard let archive = archive, let residentId = selectedResidentId,
              let session = session,
              let residentUuid = LinkpointBase.Uuid.fromString(residentId),
              let agentId = session.selfId?.description,
              let histories = session.chatHistoryStore.histories.value as? NSDictionary,
              let history = histories[residentUuid] as? LinkpointBase.ResidentHistory,
              let rows = history.rows as? NSArray else { return }
        let serviceRows = rows.compactMap { $0 as? LinkpointBase.ServiceChatRow }.compactMap { row -> MacServiceChatRow? in
            guard let key = macParseTimeUuid(row.msgId) else { return nil }
            return MacServiceChatRow(
                conversationId: row.conversationId,
                msgId: row.msgId,
                key: key,
                fromId: row.fromId.description,
                fromName: row.fromName,
                message: row.message,
                dialog: Int(row.dialog),
                createdAt: row.createdAt,
                createdAtUnix: row.createdAtUnix)
        }
        _ = archive.appendRows(serviceRows, residentId: residentId, agentId: agentId)
    }

    // MARK: Helpers

    private func statusLineFor(lines: [MacChatHistoryLine], isSyncing: Bool, capsAbsent: Bool) -> String {
        if capsAbsent {
            return "This grid does not offer cross-device chat history — nothing was fetched."
        }
        if lines.isEmpty {
            return isSyncing ? "Fetching history…" : "No history yet for this conversation."
        }
        let historyCount = lines.filter { $0.isHistory }.count
        if isSyncing {
            return "Fetching history… \(lines.count) messages (\(historyCount) from the service)."
        }
        return "\(lines.count) messages (\(historyCount) from the service)."
    }
}

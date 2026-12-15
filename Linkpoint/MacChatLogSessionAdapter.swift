import Foundation
import LinkpointBase
import Observation

// MARK: - FIRST XCODE BUILD: confirm the base export spellings
//
// This file is the ONLY place (besides the chat-log
// view) that touches the generated framework for chat
// logs. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base
// symbols named below — every one of them is ALREADY
// used by an in-tree adapter, so no new export shape
// is guessed here; the list is the confirmation
// checklist for the first Xcode build, not a set of
// unknowns (no Xcode on this VM; base Apple targets
// UNVERIFIED). It has NOT been compiled against a
// built framework, and no live `ViewerSession` exists
// in the shell yet, so no live session exists to
// construct this adapter with. The adapter takes the
// session as an attach parameter on purpose: it cannot
// be used before a session exists, and it never opens
// a UDP circuit or a login on its own.
//
// Confirm, in the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h):
//   * `ViewerSession.chat` — a public `val` of type
//     `StateFlow<List<ChatEntry>>`
//     (`ViewerSession.kt:110`, base remote `f251ca87`);
//     the `.value` read is the DockedLocalChat /
//     GroupChat precedent (`session.chat.value`);
//   * `ChatEntry` (`Models.kt:9-38`) — `id` (`Long`),
//     `kind` (`ChatKind`), `fromId` (`Uuid?`),
//     `fromName` (`String`), `text` (`String`),
//     `sessionId` (`Uuid?`), `outgoing` (`Bool`),
//     `timestampMs` (`Long`), `history` (`Bool`);
//     the DockedLocalChat adapter already reads
//     `entry.kind == .local / .objectIm / .system`,
//     `entry.chatType`, `entry.timestampMs`,
//     `entry.outgoing`; the ChatHistory adapter
//     already reads `entry.history`, `entry.id`,
//     `entry.fromId`, `entry.fromName`, `entry.text`;
//     the GroupChat adapter already reads
//     `entry.sessionId` (`Uuid?`, `.description` for
//     the String direction) and `entry.offline`;
//   * `ChatKind` — `LOCAL, IM, OBJECT_IM, SYSTEM`
//     (`Models.kt:6`); the DockedLocalChat adapter
//     already matches `.local`, `.objectIm`, `.system`;
//   * `ViewerSession.groupStore` — a public `val` of
//     type `GroupStore` (base `GroupStore.kt:50-52`);
//     `groupStore.chats.value` bridges as an
//     NSDictionary of `Uuid` → `GroupChatSession`,
//     the GroupChat adapter precedent
//     (`session.groupStore.chats.value as?
//     NSDictionary`); `GroupChatSession.name`
//     (`String?`) and `.joined` (`Bool`) are read
//     there too.
// Do NOT work around a mismatch by re-implementing
// the chat feed, the group list, or the name lookup
// in Swift: shared behaviour travels via
// linkpoint-base, always. The shell reads the core's
// live `chat` flow and hands the core nothing.

// MARK: - The adapter

/// The chat-log half of the base session, behind a
/// class the chat-log window drives once a session is
/// connected. Attached with the live `ViewerSession` —
/// never before one exists.
///
/// Threading: the core owns the chat feed; this
/// adapter adds no thread of its own. Reads of the
/// core's live flow are synchronous
/// `chat.value` snapshots — the camera / script-dialog
/// / docked-chat precedent — and the window polls on a
/// 1 s timer while open (the filter-log precedent)
/// instead of subscribing, so no 1 Hz event flood and
/// no new event kind.
///
/// The transcript is the shell's durable half: the
/// core's `chat` flow is per-login, so the adapter
/// appends each new live entry to the per-account
/// `transcript.log` (the trunk's `ChatLogStore`) as it
/// arrives, and the window reads the file back after
/// login. A line is appended ONCE: the adapter keeps
/// a high-water mark over the core's entry `id` (the
/// trunk's `lastRecordedChatId`), and the mark advances
/// for every entry seen — including SYSTEM lines and
/// lines seen while logging is off — so toggling the
/// gate on later logs only NEW arrivals, never the
/// back-catalogue.
///
/// Channel mapping (the trunk's `ViewerHost.kt:490-557`
/// wiring, translated to what the mac shell can see):
/// local chat (`LOCAL` / `OBJECT_IM`, `sessionId` nil)
/// → `local` / "Local Chat"; an entry whose
/// `sessionId` names a joined group (per
/// `groupStore.chats`) → `group_<gid>` /
/// "Group · <name>"; any other entry with a
/// `sessionId` → `im_<sid>` / "IM · <partner>".
/// SYSTEM lines are skipped (the trunk's rule — they
/// are session notices, not conversation), and
/// service-history rows (`history == true`) are
/// skipped too: they are already durable in the
/// ChatHistory per-resident archive, and the
/// transcript log is the live-arrival log —
///
/// The trunk resolves an outgoing IM's partner label
/// through the app-side `session.knownName` cache;
/// that helper does NOT exist in linkpoint-base (0
/// hits in the remote base tree), so this adapter
/// keeps its own small partner-name cache, filled
/// from incoming IMs (`fromName` keyed by
/// `sessionId`); an outgoing IM with no cached name
/// falls back to "IM", the trunk's own fallback.
@Observable
public final class MacChatLogSessionAdapter {
    /// The account's transcript, oldest-first: the
    /// file's contents on login, plus each live entry
    /// as it is appended. The window filters this list
    /// (channel + search) for display and export.
    public private(set) var records: [MacChatLogRecord] = []
    /// The distinct channels present in `records`,
    /// "All" first — for the window's channel picker.
    public private(set) var channels: [(key: String, label: String)] = [("all", "All")]
    /// The selected channel key ("all" = every
    /// channel) — the window owns the picker, the
    /// adapter owns the selection.
    public var selectedChannelKey: String = MacChatLogStore.channelAll
    /// One-line status for the window subtitle.
    public private(set) var statusLine: String = "No session — chat logs are unavailable until login."
    /// The last load / append / clear failure, in
    /// plain words, or nil when the last action
    /// succeeded. The window shows this; it never
    /// shows a stack trace.
    public private(set) var lastError: String?
    /// Whether live chat is being written to the
    /// transcript (the trunk's `chatLogsEnabled`,
    /// default true).
    public private(set) var chatLogsEnabled: Bool = MacChatLogConsent.chatLogsEnabled

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var account: String?
    @ObservationIgnored private var store = MacChatLogStore()
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var lastRecordedChatId: Int64 = Int64.min
    @ObservationIgnored private var partnerNames: [String: String] = [:]

    // MARK: Session cycle

    /// Attach the live session. The session cycle calls
    /// this once a `ViewerSession` exists; until then
    /// the adapter holds no records and the window shows
    /// the no-session state. The watermark and the
    /// partner-name cache reset: the core's `chat` flow
    /// is this login's live feed, so nothing from a
    /// previous login may suppress or mislabel a new
    /// arrival.
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        lastRecordedChatId = Int64.min
        partnerNames = [:]
        refreshChannels()
        startPolling()
        refreshFromCore()
    }

    /// Detach on logout / teardown. The records clear
    /// with the session — the core clears its own flow
    /// on disconnect, and the shell holds no transcript
    /// past the session that produced it. The file
    /// stays on disk: it is the durable half, and the
    /// next login reads it back.
    public func detach() {
        stopPolling()
        session = nil
        if !records.isEmpty { records = [] }
        if channels.count != 1
            || channels.first?.key != MacChatLogStore.channelAll
            || channels.first?.label != "All" {
            channels = [(MacChatLogStore.channelAll, "All")]
        }
        if selectedChannelKey != MacChatLogStore.channelAll {
            selectedChannelKey = MacChatLogStore.channelAll
        }
        lastRecordedChatId = Int64.min
        partnerNames = [:]
        let line = "No session — chat logs are unavailable until login."
        if statusLine != line { statusLine = line }
    }

    /// Alias the session window's Log Out path uses,
    /// matching the other adapters'
    /// `resetOnDisconnected` spelling.
    public func resetOnDisconnected() {
        detach()
    }

    /// Point the adapter at an account. Called from the
    /// app's login onChange, like the other adapters'
    /// `setAccount`. A nil account clears the records;
    /// a new account re-reads that account's transcript
    /// file at once (the durable half is available
    /// immediately, before any live arrival). It never
    /// touches the session: the session cycle owns
    /// attach. The watermark resets on an account
    /// switch so a new login's first entries are never
    /// suppressed by the old login's ids.
    public func setAccount(_ account: String?) {
        self.account = account
        lastRecordedChatId = Int64.min
        partnerNames = [:]
        loadLogs()
    }

    /// Set the logging gate (the window's "Keep chat
    /// logs" toggle) and persist it at once. Off means
    /// capture stops — the watermark still advances, so
    /// turning it back on logs only NEW arrivals. The
    /// file already on disk is NOT deleted.
    public func setChatLogsEnabled(_ enabled: Bool) {
        MacChatLogConsent.chatLogsEnabled = enabled
        if chatLogsEnabled != enabled { chatLogsEnabled = enabled }
        refreshStatusLine()
    }

    // MARK: Polling

    /// Poll the core's live chat flow once a second
    /// while attached (the filter-log precedent). The
    /// timer fires on the main run loop; each fire is
    /// one synchronous snapshot.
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

    // MARK: Reading the core + appending

    /// Re-read the core's live chat flow and append
    /// each new live entry to the per-account transcript
    /// file (and to the published records). SYSTEM
    /// lines and service-history rows are skipped (see
    /// the class header). With no account (signed out)
    /// nothing is written — there is no account to file
    /// it under — but the watermark still advances.
    public func refreshFromCore() {
        guard let session = session else {
            if !records.isEmpty { records = [] }
            let line = "No session — chat logs are unavailable until login."
            if statusLine != line { statusLine = line }
            return
        }
        let rawChat = (session.chat.value as? NSArray) ?? []
        // Group membership for the channel map (the
        // GroupChat adapter precedent): joined groups
        // by id, with their display names.
        var groupNames: [String: String] = [:]
        if let chats = session.groupStore.chats.value as? NSDictionary {
            for (key, value) in chats {
                guard let uuid = key as? LinkpointBase.Uuid,
                      let chat = value as? LinkpointBase.GroupChatSession else { continue }
                guard chat.joined else { continue }
                groupNames[uuid.description] = (chat.name?.isEmpty == false) ? chat.name! : "Group"
            }
        }
        var appended = 0
        for item in rawChat {
            guard let entry = item as? LinkpointBase.ChatEntry else { continue }
            let id = Int64(entry.id)
            if id <= lastRecordedChatId { continue }
            lastRecordedChatId = id
            // History rows are already durable in the
            // ChatHistory archive; SYSTEM lines are
            // session notices, not conversation. Both
            // are skipped — the trunk skips SYSTEM the
            // same way.
            if entry.history { continue }
            if entry.kind == .system { continue }
            if !chatLogsEnabled { continue }
            guard let account = account else { continue }
            let (channelKey, channelLabel) = channelFor(entry: entry, groupNames: groupNames)
            let record = MacChatLogRecord(
                timestampMs: Int64(entry.timestampMs),
                channelKey: channelKey,
                channelLabel: channelLabel,
                senderName: entry.fromName.isEmpty ? "Resident" : entry.fromName,
                message: entry.text,
                outgoing: entry.outgoing)
            if store.append(accountKey: account, record: record) {
                records.append(record)
                appended += 1
            } else if lastError != "Could not write to the chat log." {
                lastError = "Could not write to the chat log."
            }
        }
        if appended > 0 {
            if lastError != nil { lastError = nil }
            refreshChannels()
        }
        refreshStatusLine()
    }

    /// The trunk's channel map (see the class header).
    /// Group membership is checked first: a group
    /// message's `sessionId` names the group, and a
    /// 1:1 IM's never collides with one.
    private func channelFor(
        entry: LinkpointBase.ChatEntry,
        groupNames: [String: String]
    ) -> (key: String, label: String) {
        if let sessionId = entry.sessionId {
            let sid = sessionId.description
            if let groupName = groupNames[sid] {
                return ("group_\(sid)", "Group · \(groupName)")
            }
            let partner: String
            if !entry.outgoing {
                partner = entry.fromName.isEmpty ? "IM" : entry.fromName
                if !entry.fromName.isEmpty { partnerNames[sid] = entry.fromName }
            } else {
                partner = partnerNames[sid] ?? "IM"
            }
            return ("im_\(sid)", "IM · \(partner)")
        }
        return (MacChatLogStore.channelLocal, "Local Chat")
    }

    /// Rebuild the channel list from the published
    /// records ("All" first). A channel the user picked
    /// that no longer exists (after a clear) falls back
    /// to "All".
    private func refreshChannels() {
        let next = MacChatLogStore.channels(records: records)
        let unchanged = next.count == channels.count
            && zip(next, channels).allSatisfy {
                $0.key == $1.key && $0.label == $1.label
            }
        if !unchanged { channels = next }
        if !channels.contains(where: { $0.key == selectedChannelKey })
            && selectedChannelKey != MacChatLogStore.channelAll {
            selectedChannelKey = MacChatLogStore.channelAll
        }
    }

    private func refreshStatusLine() {
        let line: String
        if session == nil {
            line = "No session — chat logs are unavailable until login."
        } else if !chatLogsEnabled {
            line = "Chat logging is off — new messages are not being written to the transcript."
        } else if records.isEmpty {
            line = "No chat logged yet — say something."
        } else {
            line = "\(records.count) logged line\(records.count == 1 ? "" : "s") (\(channels.count - 1) channel\(channels.count - 1 == 1 ? "" : "s"))."
        }
        if statusLine != line { statusLine = line }
    }

    // MARK: Load / clear / export

    /// Re-read the account's transcript file into the
    /// published records (the window calls this on
    /// appear). Signed out this clears to empty.
    public func loadLogs() {
        let loaded = store.loadAll(accountKey: account)
        if loaded != records { records = loaded }
        refreshChannels()
        refreshStatusLine()
    }

    /// Delete the account's transcript file and clear
    /// the published records. The live feed is
    /// untouched — new arrivals log again at once.
    public func clearLogs() {
        store.clear(accountKey: account)
        if !records.isEmpty { records = [] }
        if lastError != nil { lastError = nil }
        refreshChannels()
        refreshStatusLine()
    }

    /// The records the window currently shows (the
    /// selected channel, unsearched — the window
    /// applies its own search on top).
    public func visibleRecords() -> [MacChatLogRecord] {
        MacChatLogStore.filter(records: records, query: "", channelKey: selectedChannelKey)
    }

    /// The plain-text export for the records the window
    /// currently shows (the trunk's
    /// `formatPlainTextExport()`): the `#` header, the
    /// entry count, one line per record.
    public func exportText() -> String {
        let visible = visibleRecords()
        let channelLabel: String
        if selectedChannelKey == MacChatLogStore.channelAll {
            channelLabel = "All Channels"
        } else {
            channelLabel = channels.first(where: { $0.key == selectedChannelKey })?.label ?? selectedChannelKey
        }
        return MacChatLogStore.formatPlainTextExport(
            records: visible,
            accountLabel: account ?? "Resident",
            channelLabel: channelLabel)
    }

    /// The transcript file URL for "Reveal in Finder",
    /// or nil when signed out or when no file exists
    /// yet (nothing logged).
    public func transcriptFileURL() -> URL? {
        guard let url = MacChatLogFile.fileURL(for: account),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}

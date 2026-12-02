import Foundation

// MARK: - U-54 cross-device chat history: the shell-owned CSV archive
//
// The core holds the model and the CSV format (`ChatHistory.kt`
// `ChatHistoryCsv` — mirrored in ChatHistory.swift); the shell owns
// the files, the same split as the U-51 asset blacklist. One file
// per resident, `chat_service_<uuid>.csv`, plus the
// `chat_service_index.csv` listing them and a
// `chat_service_state.xml` holding the account-wide deletion
// cutoff, all under the account's folder in the app's Application
// Support container:
//
//   ~/Library/Application Support/Linkpoint/ChatHistory/<account>/
//
// (macOS file-access conventions: per-user, per-account, inside
// the sandboxed Application Support container — the MacroSettings
// precedent, `Macros/<account>/`, and the TextMode precedent. No
// file is written outside this container, and no history file is
// ever written for an account that has not signed in.)
//
// Rows are written oldest-first, as the viewer publishes them; a
// reader reverses into newest-first order for the store. A torn
// tail (an open quote at end of file — the viewer drops it, never
// half-reads it) is dropped. A record that fails validation
// against the current account and resident is dropped, never
// repaired. The archive is the durable half of the store: the
// core's per-login store is cleared on each new login, and the
// adapter reads the archive back after login (see
// ChatHistorySessionAdapter.swift).

// MARK: - Transcript consent (the shell-owned gate)

/// The shell-owned transcript-consent gate, mirroring the viewer's
/// `servicePresentationAllowed()`: rollout (always true in this
/// core) && transcript consent (`KeepConversationLogTranscripts >
/// 1`, shell-owned) && !historySuppressed. The core's
/// `ChatHistoryStore.transcriptConsent` is the Bool form of the
/// viewer's tri-state setting; the shell setting below is the
/// same Bool, default true — the user opts out in the Settings
/// CHAT pane, and the adapter pushes the value into the store on
/// attach and on every account switch. Consent gates
/// PRESENTATION, not capture: the core still records live
/// occurrences while consent is off, it just never shows them.
public enum MacChatHistoryConsent {
    private static let defaultsKey = "LinkpointChatHistoryTranscriptConsent"

    public static var transcriptConsent: Bool {
        get {
            if UserDefaults.standard.object(forKey: defaultsKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: defaultsKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }
}

// MARK: - The archive

/// One account's per-resident chat-service archives.
public final class MacChatHistoryArchive {
    /// The account these files belong to (the login's full name,
    /// e.g. "Linkpoint Tester") — part of the directory, so two
    /// accounts never share an archive.
    public let account: String

    public init(account: String) {
        self.account = account
    }

    /// The account's ChatHistory folder:
    /// `~/Library/Application Support/Linkpoint/ChatHistory/<account>/`.
    /// The account segment is sanitized the same way the Macros
    /// folder is (MacroSettings.sanitizedAccount): path separators
    /// and control characters become `-`, so an account name can
    /// never escape its own folder.
    public static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("ChatHistory")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own ChatHistory directory. (The MacroSettings
    /// precedent, same rule, same wording — one idiom per tree.)
    public static func sanitizedAccount(_ account: String) -> String {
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

    /// The per-resident archive file: `chat_service_<uuid>.csv`
    /// (the viewer's file name, lowercase canonical UUID).
    public static func archiveFileName(residentId: String) -> String {
        "chat_service_\(residentId.lowercased()).csv"
    }

    public func archiveURL(residentId: String) -> URL {
        Self.directory(for: account).appendingPathComponent(Self.archiveFileName(residentId: residentId))
    }

    public func indexURL() -> URL {
        Self.directory(for: account).appendingPathComponent("chat_service_index.csv")
    }

    public func stateURL() -> URL {
        Self.directory(for: account).appendingPathComponent("chat_service_state.xml")
    }

    // MARK: Reading

    /// The rows held for a resident, newest-first (empty when
    /// nothing is archived). The header line is skipped; a torn
    /// tail is dropped; a record that fails validation against
    /// this account and resident is dropped. The file is read as
    /// UTF-8 — a file that is not valid UTF-8 reads as empty
    /// rather than half-decoded (the viewer never writes one,
    /// and the shell never repairs one).
    public func loadRows(residentId: String, agentId: String) -> [MacServiceChatRow] {
        let url = archiveURL(residentId: residentId)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let parsed = MacChatHistoryCsv.parseCsvRecords(text)
        // A torn tail is dropped, never half-read — the records
        // the parser already returned are complete; the tail
        // never became one.
        var rows = [MacServiceChatRow]()
        for (index, record) in parsed.records.enumerated() {
            if index == 0, record == MacChatHistoryCsv.header.components(separatedBy: ",") { continue }
            guard let row = MacChatHistoryCsv.rowFromFields(record, agentId: agentId, residentId: residentId) else { continue }
            rows.append(row)
        }
        // Rows are written oldest-first; the store holds them
        // newest-first.
        return rows.reversed()
    }

    /// The resident ids with an archive file in this account's
    /// folder (the index is advisory — the directory is the
    /// truth, so a file the index lost still loads).
    public func archivedResidentIds() -> [String] {
        let dir = Self.directory(for: account)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return names.compactMap { name -> String? in
            guard name.hasPrefix("chat_service_"), name.hasSuffix(".csv") else { return nil }
            let uuid = String(name.dropFirst("chat_service_".count).dropLast(".csv".count))
            return macIsCanonicalUuid(uuid) ? uuid : nil
        }.sorted()
    }

    // MARK: Writing

    /// Appends [rows] (oldest-first, as the viewer publishes them)
    /// to the resident's archive, creating the folder, the file
    /// with its header, and the index entry when they do not exist
    /// yet. Returns how many rows were appended. Rows already in
    /// the file (same `msg_id`) are skipped — the archive is a set
    /// by service id, and a re-sync must never duplicate a row.
    /// A write failure returns 0 and leaves the file as it was
    /// (the caller keeps the rows in memory; the next append
    /// retries them — the file is never left half-written by a
    /// failed append because the whole batch is one write).
    @discardableResult
    public func appendRows(_ rows: [MacServiceChatRow], residentId: String, agentId: String, agentName: String = "", displayName: String = "") -> Int {
        guard !rows.isEmpty else { return 0 }
        let dir = Self.directory(for: account)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            return 0
        }
        let url = archiveURL(residentId: residentId)
        let existing = loadRows(residentId: residentId, agentId: agentId)
        let knownIds = Set(existing.map { $0.msgId })
        let fresh = rows.filter { !knownIds.contains($0.msgId) }
        guard !fresh.isEmpty else { return 0 }
        var text = ""
        if !FileManager.default.fileExists(atPath: url.path) {
            text += MacChatHistoryCsv.header + "\n"
        }
        // Oldest-first on disk: the caller passes oldest-first;
        // sort by key to be sure regardless of arrival order.
        for row in fresh.sorted(by: { $0.key < $1.key }) {
            text += MacChatHistoryCsv.rowToCsv(row) + "\n"
        }
        guard let data = text.data(using: .utf8) else { return 0 }
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: url, options: [.atomic])
            }
        } catch {
            return 0
        }
        ensureIndexEntry(residentId: residentId, agentId: agentId, agentName: agentName, displayName: displayName)
        return fresh.count
    }

    /// Adds the resident to `chat_service_index.csv` when it is
    /// not already listed. The index is advisory (the directory
    /// is the truth); a failure to update it never blocks the
    /// archive write above.
    private func ensureIndexEntry(residentId: String, agentId: String, agentName: String, displayName: String) {
        let url = indexURL()
        let fileName = Self.archiveFileName(residentId: residentId)
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        if existing.contains(fileName) { return }
        let line = [fileName, agentId, agentName, displayName]
            .map { MacChatHistoryCsv.quoteCsv($0) }
            .joined(separator: ",")
        let text = (existing.isEmpty ? MacChatHistoryCsv.indexHeader + "\n" : "") + line + "\n"
        if FileManager.default.fileExists(atPath: url.path) {
            guard let data = text.data(using: .utf8),
                  let handle = try? FileHandle(forWritingTo: url) else { return }
            defer { try? handle.close() }
            try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? text.data(using: .utf8)?.write(to: url, options: [.atomic])
        }
    }

    // MARK: Deletion cutoff (chat_service_state.xml)

    /// The account-wide deletion cutoff in TimeUuid ticks (0 = no
    /// cutoff), read from `chat_service_state.xml`. Rows at or
    /// below the cutoff are suppressed, not flagged — the core's
    /// `deletedBeforeTicks`, which the adapter pushes into the
    /// store on attach. A missing or unreadable state file means
    /// no cutoff, never a cutoff of "everything".
    public func readDeletionCutoffTicks() -> UInt64 {
        guard let text = try? String(contentsOf: stateURL(), encoding: .utf8) else { return 0 }
        guard let start = text.range(of: "<deleted_before_ticks>"),
              let end = text.range(of: "</deleted_before_ticks>"),
              start.upperBound <= end.lowerBound else { return 0 }
        return UInt64(text[start.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    /// Writes the account-wide deletion cutoff. The whole state
    /// file is one atomic write, so a crash mid-write leaves the
    /// old cutoff, never a torn one.
    public func writeDeletionCutoffTicks(_ ticks: UInt64) {
        let dir = Self.directory(for: account)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let text = """
            <?xml version="1.0" encoding="UTF-8"?>
            <chat_service_state>
              <deleted_before_ticks>\(ticks)</deleted_before_ticks>
            </chat_service_state>

            """
        try? text.data(using: .utf8)?.write(to: stateURL(), options: [.atomic])
    }
}

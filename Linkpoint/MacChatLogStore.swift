import Foundation

// MARK: - Per-account chat & IM transcript store (mirror cycle 340)
//
// The ChatLogStore half of Android `a60b1d1c`
// ("feat(viewer): add new UI layout packs and movement
// preferences", v2.0.0.106 "Linkpoint 2.0.4") —
// `app/.../data/ChatLogStore.kt`, blob
// `5e2ffc127fba47783de2d6144c3b14450d3e5b0a` (168 lines,
// 6,392 B), re-read in full from the fresh `a60b1d1c`
// tree this cycle. Zero-permission, app-private
// per-account chat & IM transcript store:
//
//     ~/Library/Application Support/Linkpoint/ChatLogs/<account>/transcript.log
//
// FORMAT MAPPING (pinned — D-C340-1): the file bytes
// ARE the trunk's tab-delimited line records,
// byte-for-byte the same format Android keeps under
// `filesDir/chat_logs/<sanitized-account>/transcript.log`:
// `timestampMs\tchannelKey\tchannelLabel\tsenderName\toutgoing\tmessage`
// with `\`→`\\`, tab→`\t`, newline→`\n`, CR dropped.
// A transcript.log copied from Android decodes as-is; a
// file written here decodes on Android. The account
// directory uses the trunk's `sanitizeKey` (lowercase,
// `[^a-z0-9._-]`→`_`, blank→`default`) — NOT the
// `MacAoSetFile.sanitizedAccount` rule the AO /
// Animation Override stores use (that one keeps case
// and only strips `/`, `\`, and control characters),
// so the same account maps to the same ChatLogs
// directory on both platforms; the account KEY itself
// follows the macOS convention (the login fullName,
// like every other mac store — see D-C340-2).
//
// Retention is the trunk's: append trims at 4 MiB,
// keeping the last 8,000 lines. Blank messages are
// never appended. Signed out the store holds nothing
// and writes nothing (the file-store precedent's rule).

// MARK: - One persisted transcript line

/// One persisted local chat, direct IM, or group chat
/// transcript line — the trunk's `ChatLogRecord`.
public struct MacChatLogRecord: Equatable {
    public let timestampMs: Int64
    public let channelKey: String
    public let channelLabel: String
    public let senderName: String
    public let message: String
    public let outgoing: Bool

    public init(
        timestampMs: Int64,
        channelKey: String,
        channelLabel: String,
        senderName: String,
        message: String,
        outgoing: Bool
    ) {
        self.timestampMs = timestampMs
        self.channelKey = channelKey
        self.channelLabel = channelLabel
        self.senderName = senderName
        self.message = message
        self.outgoing = outgoing
    }
}

// MARK: - Per-account file layout

/// The per-account chat-log file: one `transcript.log`
/// per account, in the trunk's tab-delimited line
/// format (the format owner is the trunk's
/// `ChatLogStore`; this enum owns only the file
/// location).
public enum MacChatLogFile {
    public static let folderName = "ChatLogs"
    public static let fileName = "transcript.log"

    /// The account's ChatLogs directory. Nil when the
    /// account is nil (signed out) — the shell writes
    /// nothing then.
    public static func directory(for account: String?) -> URL? {
        guard let account, !account.isEmpty else { return nil }
        guard let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first else { return nil }
        return base
            .appendingPathComponent("Linkpoint", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent(MacChatLogStore.sanitizeKey(account), isDirectory: true)
    }

    /// The transcript file for an account. Nil when
    /// signed out.
    public static func fileURL(for account: String?) -> URL? {
        guard let dir = directory(for: account) else { return nil }
        return dir.appendingPathComponent(fileName)
    }
}

// MARK: - The consent gate

/// Whether live chat is written to the per-account
/// transcript log — the trunk's `Prefs.chatLogsEnabled`
/// (default true). Stored in UserDefaults (the
/// `MacChatHistoryConsent.transcriptConsent`
/// precedent): unset means on. Off means capture
/// stops; the file already on disk is NOT deleted,
/// and the window still shows what is stored.
public enum MacChatLogConsent {
    private static let defaultsKey = "LinkpointChatLogsEnabled"

    public static var chatLogsEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: defaultsKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: defaultsKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }
}

// MARK: - Store

/// Owns the per-account chat transcript file: append
/// (the session adapter calls this for each new live
/// entry), load, clear. Thread-safe (the trunk's
/// `synchronized(lock)`): the adapter polls on the
/// main run loop, but nothing here assumes it.
public final class MacChatLogStore {
    public static let channelAll = "all"
    public static let channelLocal = "local"
    private static let maxLogBytes: Int64 = 4 * 1024 * 1024
    private static let maxRetainedLines = 8_000

    private let lock = NSLock()

    public init() {}

    /// Append one record. Blank messages are skipped
    /// (the trunk's rule: trim, then return when
    /// empty). With no account (signed out) nothing is
    /// written. Returns false when the write failed.
    @discardableResult
    public func append(accountKey: String?, record: MacChatLogRecord) -> Bool {
        let cleanMsg = record.message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanMsg.isEmpty else { return true }
        guard let url = MacChatLogFile.fileURL(for: accountKey) else { return false }
        lock.lock()
        defer { lock.unlock() }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let line = Self.encodeRecord(MacChatLogRecord(
                timestampMs: record.timestampMs,
                channelKey: record.channelKey,
                channelLabel: record.channelLabel,
                senderName: record.senderName,
                message: cleanMsg,
                outgoing: record.outgoing))
            guard let data = (line + "\n").data(using: .utf8) else { return false }
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: url, options: .atomic)
            }
            trimIfOversized(url)
            return true
        } catch {
            return false
        }
    }

    /// Load every decodable record for an account,
    /// oldest-first. A missing file is an empty log, not
    /// an error. Malformed lines are skipped, never
    /// fatal (the trunk's `decodeRecord` nulls).
    public func loadAll(accountKey: String?) -> [MacChatLogRecord] {
        guard let url = MacChatLogFile.fileURL(for: accountKey) else { return [] }
        lock.lock()
        defer { lock.unlock() }
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Self.readLines(raw).compactMap { Self.decodeRecord($0) }
    }

    /// Delete the account's transcript file. A missing
    /// file is already clear.
    public func clear(accountKey: String?) {
        guard let url = MacChatLogFile.fileURL(for: accountKey) else { return }
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: url)
    }

    /// The trunk's trim: once the file passes 4 MiB,
    /// rewrite it holding only the last 8,000 lines.
    /// Called with the lock held.
    private func trimIfOversized(_ url: URL) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64,
              size > Self.maxLogBytes else { return }
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return }
        let lines = Self.readLines(raw)
        let kept = Array(lines.suffix(Self.maxRetainedLines))
        let text = kept.joined(separator: "\n") + (kept.isEmpty ? "" : "\n")
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// The trunk's `readLines`: split on `\n`, dropping
    /// the empty piece a trailing newline leaves.
    private static func readLines(_ raw: String) -> [String] {
        var lines = raw.components(separatedBy: "\n")
        if lines.last?.isEmpty == true { lines.removeLast() }
        return lines
    }

    // MARK: - Codec (verbatim from the trunk)

    /// The trunk's `sanitizeKey`: trim, lowercase
    /// (US), `[^a-z0-9._-]`→`_`, blank→`default`.
    public static func sanitizeKey(_ raw: String) -> String {
        let lowered = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(with: Locale(identifier: "en_US"))
        var out = ""
        out.reserveCapacity(lowered.count)
        for scalar in lowered.unicodeScalars {
            let v = scalar.value
            let ok = (v >= 0x61 && v <= 0x7A) || (v >= 0x30 && v <= 0x39)
                || scalar == "." || scalar == "_" || scalar == "-"
            out.unicodeScalars.append(ok ? scalar : "_")
        }
        return out.isEmpty ? "default" : out
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\t", with: "\\t")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "")
    }

    private static func unesc(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        var idx = s.startIndex
        while idx < s.endIndex {
            let ch = s[idx]
            if ch == "\\" {
                let next = s.index(after: idx)
                if next < s.endIndex {
                    switch s[next] {
                    case "\\": out.append("\\")
                    case "t": out.append("\t")
                    case "n": out.append("\n")
                    default: out.append(s[next])
                    }
                    idx = s.index(after: next)
                } else {
                    out.append(ch)
                    idx = next
                }
            } else {
                out.append(ch)
                idx = s.index(after: idx)
            }
        }
        return out
    }

    /// One tab-delimited line: `timestampMs`,
    /// channel key / label, sender, `1`/`0`, message.
    /// Fields past the sixth are dropped on decode —
    /// the trunk reads `parts[5]` and ignores the rest.
    public static func encodeRecord(_ r: MacChatLogRecord) -> String {
        "\(r.timestampMs)\t\(esc(r.channelKey))\t\(esc(r.channelLabel))\t\(esc(r.senderName))\t\(r.outgoing ? "1" : "0")\t\(esc(r.message))"
    }

    /// Decode one line, or nil when it is blank, has
    /// fewer than six fields, or has a bad timestamp.
    public static func decodeRecord(_ line: String) -> MacChatLogRecord? {
        if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard parts.count >= 6, let ts = Int64(parts[0]) else { return nil }
        return MacChatLogRecord(
            timestampMs: ts,
            channelKey: unesc(String(parts[1])),
            channelLabel: unesc(String(parts[2])),
            senderName: unesc(String(parts[3])),
            outgoing: parts[4] == "1",
            message: unesc(String(parts[5])))
    }

    /// Ordered list of distinct channels
    /// (`channelKey` to display label) present in
    /// `records`, with "All" first (the trunk's
    /// `channels()` — first-seen order, but the label
    /// is the LAST one seen for a repeated key: the
    /// trunk's `LinkedHashMap` overwrites the value
    /// while keeping the insertion position).
    public static func channels(records: [MacChatLogRecord]) -> [(key: String, label: String)] {
        var ordered: [(key: String, label: String)] = [(channelAll, "All")]
        var indexByKey = [String: Int]([channelAll: 0])
        for r in records where !r.channelKey.isEmpty {
            let label = r.channelLabel.isEmpty ? r.channelKey : r.channelLabel
            if let idx = indexByKey[r.channelKey] {
                ordered[idx].label = label
            } else {
                indexByKey[r.channelKey] = ordered.count
                ordered.append((r.channelKey, label))
            }
        }
        return ordered
    }

    /// Pure case-insensitive search and channel filter
    /// over loaded records (the trunk's `filter()`).
    public static func filter(
        records: [MacChatLogRecord],
        query: String,
        channelKey: String = channelAll
    ) -> [MacChatLogRecord] {
        let q = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(with: Locale(identifier: "en_US"))
        return records.filter { rec in
            let channelOk = channelKey == channelAll || rec.channelKey == channelKey
            let queryOk = q.isEmpty
                || rec.message.lowercased(with: Locale(identifier: "en_US")).contains(q)
                || rec.senderName.lowercased(with: Locale(identifier: "en_US")).contains(q)
                || rec.channelLabel.lowercased(with: Locale(identifier: "en_US")).contains(q)
            return channelOk && queryOk
        }
    }

    /// Format filtered records as a clean UTF-8
    /// plain-text transcript for export / sharing (the
    /// trunk's `formatPlainTextExport()`): the `#`
    /// header, the entry count, then one
    /// `[yyyy-MM-dd HH:mm:ss] [<channel>] <You|sender>:
    /// <msg>` line per record. Times are in the
    /// machine's local timezone, like the trunk's
    /// `SimpleDateFormat` default.
    public static func formatPlainTextExport(
        records: [MacChatLogRecord],
        accountLabel: String,
        channelLabel: String = "All Channels"
    ) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var out = "# Linkpoint Chat Log — \(accountLabel) (\(channelLabel))\n"
        out += "# Entries: \(records.count)\n\n"
        for r in records {
            let ts = fmt.string(from: Date(timeIntervalSince1970: TimeInterval(r.timestampMs) / 1000))
            let dir = r.outgoing ? "You" : (r.senderName.isEmpty ? "Unknown" : r.senderName)
            out += "[\(ts)] [\(r.channelLabel)] \(dir): \(r.message)\n"
        }
        return out
    }
}

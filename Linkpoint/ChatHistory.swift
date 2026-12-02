import Foundation

// MARK: - U-54 cross-device chat history: the Swift mirror of the core model
//
// This file mirrors `im/ChatHistory.kt` (linkpoint-base remote
// main `f251ca87`, the U-54 core landing, suite 1004) in plain
// Swift — the model, the wire validation, the CSV format, and
// the dedup/merge/interleave rules — so the shell can hold,
// validate, and stitch history rows without re-implementing
// any of it against the framework. The core remains the
// authority: the session fetches and stores (ViewerSession
// `chatHistoryStore` / `requestChatHistory` /
// `chatHistoryEntries`); this mirror exists so the shell can
// (a) read the shell-owned CSV archive back into displayable
// rows, (b) validate rows the archive hands it with exactly
// the core's rules, and (c) stitch archive rows with the
// core's stitched view by service id. Where the core and this
// file disagree, the core wins and this file is the bug —
// every constant below carries its core pin.
//
// Capability pin (official viewer `secondlife/viewer` @
// `cf5868712b8a6cad93f7bdca550206a318f6c7fa`, release 26.5.1;
// `llchatservicehistory.cpp` / `llchatservicehistorycore.cpp`):
// caps `PersistentChatConversationsRequest` (GET) and
// `PersistentChatHistoryRequest` (POST, limit 100, UUIDv1
// cursor paging); conversation id = min-UUID + "_" + max-UUID;
// rows carry msg_id (UUIDv1), from_id, from_name ≤ 256,
// message ≤ 1024, dialog in {0,3,4,20,22,26,38}, created_at
// ISO (offset-less = UTC); whole page invalidates on any bad
// row; rows at/below the deletion cutoff suppressed. Scope:
// 1:1 direct only. Muted residents never sync; transcript
// consent gates presentation.
//
// macOS parameters: the archive lives under the app's
// Application Support container (see ChatHistoryArchive.swift),
// never beside the app bundle; the history UI is a resizable
// desktop window with a keyboard-first list (see
// ChatHistoryView.swift). Nothing here is iOS code.

// MARK: - Constants (ChatHistory.kt, top of file)

/// How many rows one history page carries (the viewer's page size).
public let macChatHistoryPageLimit: Int = 100

/// Maximum rows in one conversation list answer.
public let macChatHistoryListLimit: Int = 10000

/// Maximum rows one sync pass may stage (the viewer's pass bound).
public let macChatHistoryMaxPassRows: Int = 50000

/// Maximum bytes one sync pass may stage (the viewer's 64 MB bound).
public let macChatHistoryMaxPassBytes: Int64 = 64 * 1024 * 1024

/// Seconds between history requests (the viewer's 2.1 s pacing).
public let macChatHistoryRequestSpacingMs: Int64 = 2100

/// HTTP timeout for a history request (the viewer's 30 s).
public let macChatHistoryHttpTimeoutMs: Int = 30_000

/// Delay before the single retry of a retryable history request.
public let macChatHistoryRetryDelayMs: Int64 = 5000

/// How long a 429 gates the history client (the viewer's 120 s).
public let macChatHistoryRateLimitDelayMs: Int64 = 120_000

/// How often the conversation list refreshes (the viewer's hourly refresh).
public let macChatHistoryListIntervalMs: Int64 = 3_600_000

/// Quiet time after the last direct-message activity before a refresh (the viewer's 15 s).
public let macChatHistoryActivityRefreshDelayMs: Int64 = 15_000

/// Clock skew admitted for a locally-sent message (the viewer's ±59 s).
public let macChatHistoryMaxLocalClockSkewSec: Int64 = 59

/// Delivery delay admitted for an online receipt (the viewer's −5 s / +60 s window).
public let macChatHistoryMaxDeliveryDelaySec: Int64 = 60

/// How far ahead of the service a receipt may claim to be (the viewer's 5 s lead).
public let macChatHistoryMaxServiceLeadSec: Int64 = 5

/// Live occurrences kept per resident (the viewer's session capture bound).
public let macChatHistoryMaxLiveOccurrences: Int = 500

/// The default stitched-view limit the shell asks the core for
/// (`ViewerSession.chatHistoryEntries(residentId:limit:)`,
/// `ViewerSession.kt:3425` — the core default is 200).
public let macChatHistoryStitchedLimit: Int = 200

/// The dialogs the chat service persists for direct conversations
/// (the viewer's `persistedDirectDialog`): MessageFromAgent (0),
/// GroupInvitation (3), InventoryOffered (4), BusyAutoResponse (20),
/// RequestTeleport (22), RequestLure (26), FriendshipOffered (38).
/// Dialog 21 (ConsoleAndChatHistory) is NOT persisted.
public let macPersistedDirectDialogs: Set<Int> = [0, 3, 4, 20, 22, 26, 38]

// MARK: - TimeUuidKey (ChatHistory.kt: TimeUuidKey)

/**
 * A UUIDv1 message key in the viewer's Cassandra order: the 60-bit
 * timestamp ticks first, then the final 8 UUID bytes compared as
 * signed bytes (exactly a signed big-endian Int64 comparison).
 * The zero key orders before every real key and formats as the
 * empty string, as in the viewer.
 */
public struct MacTimeUuidKey: Comparable, Equatable, Hashable {
    /// The UUIDv1 60-bit timestamp (100 ns ticks since 1582-10-15).
    public let ticks: UInt64
    /// The final 8 UUID bytes (clock sequence + node) as a signed big-endian long.
    public let tail: Int64

    public init(ticks: UInt64, tail: Int64) {
        self.ticks = ticks
        self.tail = tail
    }

    public static let zero = MacTimeUuidKey(ticks: 0, tail: 0)

    public static func < (lhs: MacTimeUuidKey, rhs: MacTimeUuidKey) -> Bool {
        if lhs.ticks != rhs.ticks { return lhs.ticks < rhs.ticks }
        return lhs.tail < rhs.tail
    }
}

/// Parses a UUIDv1 message id into its [MacTimeUuidKey], or nil when
/// the text is not a canonical lowercase UUID, its version nibble
/// is not 1, or its variant bits are not `10xx` — the viewer's
/// `parseTimeUuid` checks, in order.
public func macParseTimeUuid(_ text: String) -> MacTimeUuidKey? {
    guard let bytes = macCanonicalUuidBytes(text) else { return nil }
    // Version nibble: the high nibble of the time_hi field (byte 6).
    guard (bytes[6] >> 4) == 1 else { return nil }
    // Variant bits: the top two bits of byte 8 must be 10.
    guard (bytes[8] >> 6) == 0b10 else { return nil }
    let timeLow = UInt64(bytes[0]) << 24 | UInt64(bytes[1]) << 16 | UInt64(bytes[2]) << 8 | UInt64(bytes[3])
    let timeMid = UInt64(bytes[4]) << 8 | UInt64(bytes[5])
    let timeHi = UInt64(bytes[6] & 0x0F) << 8 | UInt64(bytes[7])
    let ticks = (timeHi << 48) | (timeMid << 32) | timeLow
    var tailBits: UInt64 = 0
    for i in 8..<16 { tailBits = (tailBits << 8) | UInt64(bytes[i]) }
    return MacTimeUuidKey(ticks: ticks, tail: Int64(bitPattern: tailBits))
}

/// Formats a [MacTimeUuidKey] back to its canonical UUIDv1 string —
/// the viewer's `formatTimeUuid`, which reverses the field layout.
/// The zero key formats as the empty string (the viewer's "no key"
/// wire value, used for the after-key of a send made before any
/// service row was known).
public func macFormatTimeUuid(_ key: MacTimeUuidKey) -> String {
    if key == .zero { return "" }
    let ticks = key.ticks
    let timeLow = UInt32(ticks & 0xFFFFFFFF)
    let timeMid = UInt16((ticks >> 32) & 0xFFFF)
    let timeHi = UInt16(((ticks >> 48) & 0xFFF) | 0x1000)
    let tailBits = UInt64(bitPattern: key.tail)
    var bytes = [UInt8](repeating: 0, count: 16)
    bytes[0] = UInt8((timeLow >> 24) & 0xFF); bytes[1] = UInt8((timeLow >> 16) & 0xFF)
    bytes[2] = UInt8((timeLow >> 8) & 0xFF); bytes[3] = UInt8(timeLow & 0xFF)
    bytes[4] = UInt8((timeMid >> 8) & 0xFF); bytes[5] = UInt8(timeMid & 0xFF)
    bytes[6] = UInt8((timeHi >> 8) & 0xFF); bytes[7] = UInt8(timeHi & 0xFF)
    for i in 0..<8 { bytes[8 + i] = UInt8((tailBits >> (56 - 8 * i)) & 0xFF) }
    return macUuidString(bytes)
}

/// The 16 raw bytes of a canonical lowercase UUID, or nil when the
/// text is not one (the viewer's `parseCanonicalUuid`).
public func macCanonicalUuidBytes(_ text: String) -> [UInt8]? {
    guard text.count == 36, text == text.lowercased() else { return nil }
    let chars = Array(text)
    let hyphenPositions: Set<Int> = [8, 13, 18, 23]
    for (i, ch) in chars.enumerated() {
        if hyphenPositions.contains(i) {
            guard ch == "-" else { return nil }
        } else {
            guard ch.isHexDigit, !ch.isUppercase else { return nil }
        }
    }
    let hex = chars.enumerated().filter { !hyphenPositions.contains($0.offset) }.map { $0.element }
    var bytes = [UInt8]()
    bytes.reserveCapacity(16)
    for i in stride(from: 0, to: 32, by: 2) {
        guard let byte = UInt8(String(hex[i...i + 1]), radix: 16) else { return nil }
        bytes.append(byte)
    }
    // Round-trip: the canonical form must reproduce the text.
    guard macUuidString(bytes) == text else { return nil }
    return bytes
}

/// Whether [text] is a canonical lowercase UUID.
public func macIsCanonicalUuid(_ text: String) -> Bool {
    macCanonicalUuidBytes(text) != nil
}

/// The canonical lowercase UUID string for 16 raw bytes.
public func macUuidString(_ bytes: [UInt8]) -> String {
    precondition(bytes.count == 16)
    let hex = bytes.map { String(format: "%02x", $0) }.joined()
    let h = Array(hex)
    return "\(String(h[0..<8]))-\(String(h[8..<12]))-\(String(h[12..<16]))-\(String(h[16..<20]))-\(String(h[20..<32]))"
}

/// The conversation id for a 1:1 direct conversation: the
/// lexicographically smaller canonical UUID, an underscore, then the
/// larger one — the viewer's `directConversationId`. Comparing the
/// canonical lowercase strings is the same order as comparing the
/// underlying bytes.
public func macDirectConversationId(agentId: String, residentId: String) -> String {
    agentId < residentId ? "\(agentId)_\(residentId)" : "\(residentId)_\(agentId)"
}

// MARK: - created_at (ChatHistory.kt: normalizeCreatedAt / createdAtUnix)

/**
 * Normalizes a service `created_at` value to the viewer's stored
 * form — `YYYY-MM-DDTHH:MM:SSZ`, second precision, UTC — or nil
 * when the text is not a well-formed ISO timestamp. An offset-less
 * value means UTC (the viewer's LLDate rule); an offset is converted
 * to UTC; a year of 0 or an impossible calendar date (including a
 * non-leap February 29) is rejected. Fractions are dropped: the
 * viewer's LLDate display form is second precision, and dedup
 * compares whole seconds.
 */
public func macNormalizeCreatedAt(_ text: String) -> String? {
    guard let parsed = macParseCreatedAt(text) else { return nil }
    return macFormatCreatedAtUTC(parsed.date)
}

/// Unix seconds for a service `created_at` value, or nil when it does not normalize.
public func macCreatedAtUnix(_ text: String) -> Int64? {
    guard let parsed = macParseCreatedAt(text) else { return nil }
    return Int64(parsed.date.timeIntervalSince1970)
}

private struct MacParsedCreatedAt {
    let date: Date
}

/// Strict ISO 8601 `created_at` shape:
/// `YYYY-MM-DDTHH:MM:SS[.frac](Z|±HH:MM)?` — the core's
/// CREATED_AT_PATTERN, re-expressed as a hand parser (no regex
/// engine dependency in the shell mirror). Returns the instant
/// in UTC, or nil on any shape, range, or calendar failure.
private func macParseCreatedAt(_ text: String) -> MacParsedCreatedAt? {
    let chars = Array(text)
    // Minimum shape: 19 chars "YYYY-MM-DDTHH:MM:SS".
    guard chars.count >= 19 else { return nil }
    func digits(_ range: Range<Int>) -> Int? {
        guard range.upperBound <= chars.count else { return nil }
        var value = 0
        for i in range {
            guard let d = chars[i].wholeNumberValue else { return nil }
            value = value * 10 + d
        }
        return value
    }
    guard chars[4] == "-", chars[7] == "-", chars[10] == "T",
          chars[13] == ":", chars[16] == ":" else { return nil }
    guard let year = digits(0..<4), year != 0,
          let month = digits(5..<7), (1...12).contains(month),
          let day = digits(8..<10), (1...31).contains(day),
          let hour = digits(11..<13), (0...23).contains(hour),
          let minute = digits(14..<16), (0...59).contains(minute),
          let second = digits(17..<19), (0...59).contains(second) else { return nil }
    var index = 19
    // Optional fraction: '.' followed by one or more digits.
    if index < chars.count, chars[index] == "." {
        index += 1
        let fracStart = index
        while index < chars.count, chars[index].wholeNumberValue != nil { index += 1 }
        guard index > fracStart else { return nil }
    }
    // Optional offset: 'Z', or ±HH:MM with HH 00-23, MM 00-59.
    var offsetSeconds = 0
    if index < chars.count {
        if chars[index] == "Z" {
            index += 1
        } else if chars[index] == "+" || chars[index] == "-" {
            let sign = chars[index] == "+" ? 1 : -1
            guard chars.count - index == 6, chars[index + 3] == ":" else { return nil }
            guard let offHour = digits((index + 1)..<(index + 3)),
                  let offMinute = digits((index + 4)..<(index + 6)),
                  (0...23).contains(offHour), (0...59).contains(offMinute) else { return nil }
            offsetSeconds = sign * (offHour * 3600 + offMinute * 60)
            index += 6
        } else {
            return nil
        }
    }
    guard index == chars.count else { return nil }
    // Calendar validity: build the date in UTC and require the
    // components to round-trip (rejects Feb 29 on a non-leap year
    // and every other impossible date).
    var components = DateComponents()
    components.year = year; components.month = month; components.day = day
    components.hour = hour; components.minute = minute; components.second = second
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    guard let date = calendar.date(from: components) else { return nil }
    let back = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    guard back.year == year, back.month == month, back.day == day,
          back.hour == hour, back.minute == minute, back.second == second else { return nil }
    return MacParsedCreatedAt(date: date.addingTimeInterval(TimeInterval(-offsetSeconds)))
}

private func macFormatCreatedAtUTC(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
    return formatter.string(from: date)
}

/**
 * The viewer's `cleanText`: a wire/CSV text value must be bounded in
 * UTF-8 bytes and NUL-free.
 */
public func macCleanText(_ value: String, limitBytes: Int) -> Bool {
    !value.contains("\0") && value.utf8.count <= limitBytes
}

/**
 * Parses a CSV-stored dialog value — a decimal integer with no
 * leading zero (the viewer stores dialogs as decimal text) — or
 * nil when it is not a persisted direct dialog.
 */
public func macParseDecimalDialog(_ text: String) -> Int? {
    guard !text.isEmpty else { return nil }
    if text.count > 1, text.first == "0" { return nil }
    guard text.allSatisfy({ $0.isNumber && $0.isASCII }) else { return nil }
    guard let dialog = Int(text) else { return nil }
    return macPersistedDirectDialogs.contains(dialog) ? dialog : nil
}

// MARK: - ServiceChatRow (ChatHistory.kt: ServiceChatRow)

/**
 * One persisted direct-message row, as the chat service stores it.
 * `msgId` is the raw UUIDv1 string (the service identity, kept for
 * cursors and CSV round-trips); [key] is its [MacTimeUuidKey] sort
 * order. [createdAt] is the normalized `created_at` string;
 * [createdAtUnix] its unix seconds, the value dedup compares.
 */
public struct MacServiceChatRow: Equatable, Hashable {
    public let conversationId: String
    public let msgId: String
    public let key: MacTimeUuidKey
    public let fromId: String
    public let fromName: String
    public let message: String
    public let dialog: Int
    public let createdAt: String
    public let createdAtUnix: Int64

    public init(conversationId: String, msgId: String, key: MacTimeUuidKey, fromId: String, fromName: String, message: String, dialog: Int, createdAt: String, createdAtUnix: Int64) {
        self.conversationId = conversationId
        self.msgId = msgId
        self.key = key
        self.fromId = fromId
        self.fromName = fromName
        self.message = message
        self.dialog = dialog
        self.createdAt = createdAt
        self.createdAtUnix = createdAtUnix
    }
}

// MARK: - CSV format (ChatHistory.kt: ChatHistoryCsv)

/// The durable per-resident archive format: one CSV file per
/// resident, `chat_service_<uuid>.csv`, plus the
/// `chat_service_index.csv` listing them. The core holds the format;
/// the shell owns the files (the U-51 blacklist split). Rows are
/// written oldest-first, as the viewer publishes them; a reader
/// reverses into newest-first order for the store.
public enum MacChatHistoryCsv {
    /// The header line of every archive file and of the index.
    public static let header = "conversation_id,msg_id,from_id,from_name,message,dialog,created_at"

    /// The header line of the archive index.
    public static let indexHeader = "filename,agent_id,agent_name,display_name"

    /// The viewer's `quoteCsv`: quote only when the value contains `,` `"` CR or LF, doubling embedded quotes.
    public static func quoteCsv(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\r") || value.contains("\n") else {
            return value
        }
        var out = "\""
        for ch in value {
            out.append(ch)
            if ch == "\"" { out.append("\"") }
        }
        out.append("\"")
        return out
    }

    /// One row as a CSV record line (no trailing newline).
    public static func rowToCsv(_ row: MacServiceChatRow) -> String {
        [row.conversationId, row.msgId, row.fromId, row.fromName, row.message, String(row.dialog), row.createdAt]
            .map { quoteCsv($0) }
            .joined(separator: ",")
    }

    /// The result of parsing archive text: the records in file order, and whether the tail was torn.
    public struct CsvParseResult {
        public let records: [[String]]
        /// True when the text ends mid-record (an open quote or a pending field) — the viewer's torn-tail case.
        public let tornTail: Bool
    }

    /**
     * Parses RFC-4180 records incrementally — quoted fields may span
     * newlines, `""` inside a quoted field is one `"`, and a record
     * ends at CR LF, LF or CR outside quotes — the viewer's
     * `readRecord`. A torn tail reports as [CsvParseResult.tornTail]
     * and is dropped, never half-read.
     */
    public static func parseCsvRecords(_ text: String) -> CsvParseResult {
        var records = [[String]]()
        var fields = [String]()
        var field = ""
        var inQuotes = false
        var fieldStarted = false
        var recordStarted = false
        var torn = false
        let chars = Array(text)
        var i = 0
        func endField() {
            fields.append(field)
            field = ""
            fieldStarted = false
        }
        func endRecord() {
            endField()
            records.append(fields)
            fields = []
        }
        while i < chars.count {
            let ch = chars[i]
            recordStarted = true
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 2
                    } else {
                        inQuotes = false
                        i += 1
                    }
                } else {
                    field.append(ch)
                    i += 1
                }
            } else {
                if ch == "\"" && !fieldStarted && field.isEmpty {
                    inQuotes = true
                    fieldStarted = true
                    i += 1
                } else if ch == "," {
                    endField()
                    i += 1
                } else if ch == "\r" || ch == "\n" {
                    if ch == "\r", i + 1 < chars.count, chars[i + 1] == "\n" { i += 1 }
                    endRecord()
                    recordStarted = false
                    i += 1
                } else {
                    field.append(ch)
                    fieldStarted = true
                    i += 1
                }
            }
        }
        if inQuotes {
            torn = true
        } else if recordStarted {
            // A trailing record without its newline is complete when
            // it closed cleanly; only an open quote tears it.
            endRecord()
        }
        return CsvParseResult(records: records, tornTail: torn)
    }

    /**
     * Validates one 7-field archive record into a row — the viewer's
     * `rowFromFields`: every field and cross-field identity
     * constraint must match the current account and resident, or the
     * whole record is dropped.
     */
    public static func rowFromFields(_ fields: [String], agentId: String, residentId: String) -> MacServiceChatRow? {
        guard fields.count == 7 else { return nil }
        guard fields[0] == macDirectConversationId(agentId: agentId, residentId: residentId) else { return nil }
        guard let key = macParseTimeUuid(fields[1]) else { return nil }
        guard macIsCanonicalUuid(fields[2]) else { return nil }
        let fromId = fields[2]
        guard fromId == agentId || fromId == residentId else { return nil }
        guard macCleanText(fields[3], limitBytes: 256), macCleanText(fields[4], limitBytes: 1024) else { return nil }
        guard let dialog = macParseDecimalDialog(fields[5]) else { return nil }
        guard let createdAt = macNormalizeCreatedAt(fields[6]),
              let createdAtUnix = macCreatedAtUnix(fields[6]) else { return nil }
        return MacServiceChatRow(
            conversationId: fields[0], msgId: fields[1], key: key,
            fromId: fromId, fromName: fields[3], message: fields[4],
            dialog: dialog, createdAt: createdAt, createdAtUnix: createdAtUnix)
    }
}

// MARK: - Dedup / merge / interleave (ChatHistory.kt)

/** What a live message was when the core captured it — the viewer's `chat_service_time_source`. */
public enum MacLiveTimeSource {
    /// An online arrival: the service row may lag the receipt by up to 60 s, or lead it by 5 s.
    case receipt
    /// One of our own sends, captured before any service echo: service rows at or below the after-key cannot be it.
    case local
    /// A saved send time (an offline message's stored timestamp): the service row must match to the second.
    case sent
}

/**
 * A live 1:1 message captured for dedup: the text as shown, the
 * pre-translation body ([originalText] — service bodies omit
 * offline notices and translations, so the comparison uses the
 * original), the sender, the capture time in unix seconds, the time
 * source, and — for our own sends — the latest service key known
 * when the message was sent ([afterKey]).
 */
public struct MacLiveOccurrence {
    public let text: String
    public let originalText: String
    public let fromId: String
    public let fromName: String
    public let timestampSec: Int64
    public let timeSource: MacLiveTimeSource
    public let afterKey: MacTimeUuidKey?

    public init(text: String, originalText: String, fromId: String, fromName: String, timestampSec: Int64, timeSource: MacLiveTimeSource, afterKey: MacTimeUuidKey? = nil) {
        self.text = text
        self.originalText = originalText
        self.fromId = fromId
        self.fromName = fromName
        self.timestampSec = timestampSec
        self.timeSource = timeSource
        self.afterKey = afterKey
    }
}

/**
 * Whether a service row and a live occurrence are the same message —
 * the viewer's `sameDirectHistoryOccurrence`: the same plaintext
 * body (against the live message's original, pre-translation text),
 * the same sender (UUIDs are authoritative here), and a timestamp
 * in the window the time source allows: receipt delay in [−5 s,
 * +60 s], local skew within ±59 s with the after-key exclusion,
 * sent exact to the second. A live occurrence with no timestamp
 * never matches.
 */
public func macSameOccurrence(row: MacServiceChatRow, live: MacLiveOccurrence) -> Bool {
    guard live.timestampSec > 0 else { return false }
    guard row.message == live.originalText else { return false }
    guard row.fromId == live.fromId else { return false }
    let serviceTs = row.createdAtUnix
    switch live.timeSource {
    case .receipt:
        let delay = live.timestampSec - serviceTs
        return (-macChatHistoryMaxServiceLeadSec...macChatHistoryMaxDeliveryDelaySec).contains(delay)
    case .local:
        if let after = live.afterKey, row.key <= after { return false }
        let skew = live.timestampSec - serviceTs
        return (-macChatHistoryMaxLocalClockSkewSec...macChatHistoryMaxLocalClockSkewSec).contains(skew)
    case .sent:
        return serviceTs == live.timestampSec
    }
}

/**
 * The service rows no live occurrence already covers — the viewer's
 * `filterDuplicates` for the service-only seam (no plaintext rows to
 * reconcile). Deliveries inside the historical window are reserved
 * in priority order (sent first, then receipt, then local, newest
 * first within a priority); exact sends and receipts claim the first
 * matching row in timestamp-descending order, and local echoes are
 * then matched set-wise per (sender, body) group, maximizing the
 * match count before minimizing total skew (the viewer's
 * `matchLocalOccurrences` objective). A service row is consumed at
 * most once.
 */
public func macFilterDuplicates(serviceRows: [MacServiceChatRow], live: [MacLiveOccurrence]) -> [MacServiceChatRow] {
    guard !serviceRows.isEmpty, !live.isEmpty else { return serviceRows }
    let minServiceTs = serviceRows.map { $0.createdAtUnix }.min()!
    let maxServiceTs = serviceRows.map { $0.createdAtUnix }.max()!
    let windowStart = minServiceTs - macChatHistoryMaxLocalClockSkewSec
    let windowEnd = maxServiceTs + macChatHistoryMaxDeliveryDelaySec
    let deliveries = live.filter { ($0.timestampSec >= windowStart) && ($0.timestampSec <= windowEnd) }
        .sorted {
            let pa = $0.timeSource == .sent ? 0 : ($0.timeSource == .receipt ? 1 : 2)
            let pb = $1.timeSource == .sent ? 0 : ($1.timeSource == .receipt ? 1 : 2)
            if pa != pb { return pa < pb }
            return $0.timestampSec > $1.timestampSec
        }
    var unmatched = serviceRows
    // Exact sends and receipts first, in the priority order above.
    for delivery in deliveries where delivery.timeSource != .local {
        let ordered = unmatched.sorted { $0.createdAtUnix > $1.createdAtUnix }
        for row in ordered where macSameOccurrence(row: row, live: delivery) {
            unmatched.removeAll { $0.msgId == row.msgId }
            break
        }
    }
    // Local echoes, set-wise per (sender, body) group.
    let locals = deliveries.filter { $0.timeSource == .local }
    var localGroups = [String: [MacLiveOccurrence]]()
    for local in locals {
        localGroups["\(local.fromId)\u{1} \(local.originalText)", default: []].append(local)
    }
    var serviceGroups = [String: [MacServiceChatRow]]()
    for row in unmatched {
        serviceGroups["\(row.fromId)\u{1} \(row.message)", default: []].append(row)
    }
    for (key, groupLocals) in localGroups {
        guard let groupService = serviceGroups[key] else { continue }
        for (_, row) in macMatchLocalOccurrences(locals: groupLocals, service: groupService) {
            unmatched.removeAll { $0.msgId == row.msgId }
        }
    }
    return unmatched
}

/**
 * Maximum-count, minimum-skew matching of one (sender, body)
 * group's local occurrences against its service rows — the
 * viewer's `matchLocalOccurrences` objective, computed here by a
 * plain dynamic program (the groups are small: a page holds at most
 * 100 rows). Both sides arrive sorted by timestamp; a pair is
 * valid only under [macSameOccurrence].
 */
private func macMatchLocalOccurrences(locals: [MacLiveOccurrence], service: [MacServiceChatRow]) -> [(MacLiveOccurrence, MacServiceChatRow)] {
    let sortedLocals = locals.sorted { $0.timestampSec < $1.timestampSec }
    let sortedService = service.sorted { $0.createdAtUnix < $1.createdAtUnix }
    let n = sortedLocals.count
    let m = sortedService.count
    // dp[i][j] = best (pairs, -totalSkew) over the first i locals and first j service rows.
    var count = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
    var skew = Array(repeating: Array(repeating: Int64(0), count: m + 1), count: n + 1)
    for i in 1...n {
        for j in 1...m {
            var bestCount = max(count[i - 1][j], count[i][j - 1])
            var bestSkew = count[i - 1][j] >= count[i][j - 1] ? skew[i - 1][j] : skew[i][j - 1]
            let local = sortedLocals[i - 1]
            let row = sortedService[j - 1]
            if macSameOccurrence(row: row, live: local) {
                let pairCount = count[i - 1][j - 1] + 1
                let pairSkew = skew[i - 1][j - 1] + abs(local.timestampSec - row.createdAtUnix)
                if pairCount > bestCount || (pairCount == bestCount && pairSkew < bestSkew) {
                    bestCount = pairCount
                    bestSkew = pairSkew
                }
            }
            count[i][j] = bestCount
            skew[i][j] = bestSkew
        }
    }
    // Trace back the chosen pairs.
    var pairs = [(MacLiveOccurrence, MacServiceChatRow)]()
    var i = n
    var j = m
    while i > 0 && j > 0 {
        let local = sortedLocals[i - 1]
        let row = sortedService[j - 1]
        if macSameOccurrence(row: row, live: local) {
            let pairCount = count[i - 1][j - 1] + 1
            let pairSkew = skew[i - 1][j - 1] + abs(local.timestampSec - row.createdAtUnix)
            if count[i][j] == pairCount && skew[i][j] == pairSkew {
                pairs.append((local, row))
                i -= 1
                j -= 1
                continue
            }
        }
        if count[i - 1][j] > count[i][j - 1] ||
            (count[i - 1][j] == count[i][j - 1] && skew[i - 1][j] <= skew[i][j - 1]) {
            i -= 1
        } else {
            j -= 1
        }
    }
    return pairs
}

/**
 * The union of loaded rows and freshly fetched rows by service id —
 * the viewer's `mergeHistory`: loaded rows win identity (a fresh row
 * with the same `msg_id` is the same row), and the result is
 * newest-first by key.
 */
public func macMergeHistoryRows(loaded: [MacServiceChatRow], fresh: [MacServiceChatRow]) -> [MacServiceChatRow] {
    var byId = [String: MacServiceChatRow]()
    // Loaded rows win identity: the loaded list is walked first, so
    // a fresh row with an id already held is skipped, never replaced.
    for row in loaded + fresh {
        if byId[row.msgId] == nil { byId[row.msgId] = row }
    }
    return byId.values.sorted { $0.key > $1.key }
}

// MARK: - Display lines + interleave

/**
 * One line of the stitched conversation the history window shows:
 * either a live 1:1 message from this login or a service row
 * (from the core's stitched view or from the shell's CSV archive).
 * `isHistory` is the viewer's history styling — history lines do
 * not count as unread and never notify — and `msgId` is the service
 * identity for archive rows (nil for live lines, which the core
 * dedups by occurrence, not by id).
 */
public struct MacChatHistoryLine: Equatable, Identifiable {
    public let id: String
    public let fromId: String
    public let fromName: String
    public let message: String
    public let dialog: Int
    public let timestampMs: Int64
    public let isHistory: Bool
    public let isOutgoing: Bool
    public let msgId: String?

    public init(id: String, fromId: String, fromName: String, message: String, dialog: Int, timestampMs: Int64, isHistory: Bool, isOutgoing: Bool, msgId: String? = nil) {
        self.id = id
        self.fromId = fromId
        self.fromName = fromName
        self.message = message
        self.dialog = dialog
        self.timestampMs = timestampMs
        self.isHistory = isHistory
        self.isOutgoing = isOutgoing
        self.msgId = msgId
    }

    /// A service row as a display line (the core's `toEntry` in
    /// `ViewerSession.chatHistoryEntries` does the same mapping:
    /// service `created_at` becomes the timestamp, `history` is set).
    public init(row: MacServiceChatRow, selfId: String) {
        self.init(
            id: "history-\(row.msgId)",
            fromId: row.fromId, fromName: row.fromName, message: row.message,
            dialog: row.dialog, timestampMs: row.createdAtUnix * 1000,
            isHistory: true, isOutgoing: row.fromId == selfId, msgId: row.msgId)
    }
}

/**
 * Interleaves service rows into a live conversation, oldest-first —
 * the viewer's `interleaveHistory` for the service-only seam: rows
 * land by their UTC timestamp among the live entries, service rows
 * first on a tie (they are the older record of the same moment),
 * and live order is otherwise preserved. [liveEntries] must already
 * be in timestamp order.
 */
public func macInterleaveHistory(serviceRows: [MacServiceChatRow], liveEntries: [MacChatHistoryLine], selfId: String) -> [MacChatHistoryLine] {
    if serviceRows.isEmpty { return liveEntries }
    if liveEntries.isEmpty {
        return serviceRows.sorted { $0.createdAtUnix < $1.createdAtUnix }.map { MacChatHistoryLine(row: $0, selfId: selfId) }
    }
    let rows = serviceRows.sorted { $0.createdAtUnix < $1.createdAtUnix }
    var merged = [MacChatHistoryLine]()
    merged.reserveCapacity(rows.count + liveEntries.count)
    var r = 0
    for live in liveEntries {
        while r < rows.count && rows[r].createdAtUnix * 1000 <= live.timestampMs {
            merged.append(MacChatHistoryLine(row: rows[r], selfId: selfId))
            r += 1
        }
        merged.append(live)
    }
    while r < rows.count {
        merged.append(MacChatHistoryLine(row: rows[r], selfId: selfId))
        r += 1
    }
    return merged
}

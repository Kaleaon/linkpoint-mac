import Foundation

// MARK: - Transactions / offline LocalGrid / routes, macOS (c577)
//
// Origin: Android PR #540, merge 7cbeceea0e4ebfd2c8f5d232fd8514ae21da2d99
// "shared state kit, live SimStats telemetry, 22-screen parity".
// Mac already landed the state kit (MacStateKit565, c565) and
// SimStats (MacSimTelemetry567, c567); audit of head 579584e5
// found no TransactionsLogic / LocalGridAccountStore /
// resolveSubViewKey and no transaction/offline/route files, so
// this lands the genuine remainder as one contract slice:
// transactions receipts, offline LocalGrid accounts + OAR, and
// CACHE/NOTICES/PROFILE routes. Translation, never a copy of
// Android Compose or the iOS c567 shell: resizable multi-window
// desktop windows, menu-bar commands, mouse + keyboard (Cmd-F
// search, Cmd-C copy receipt, arrow-key table selection), 28 pt
// pointer targets, NSOpenPanel/NSSavePanel for .oar under the
// macOS sandbox (security-scoped bookmarks, user-selected files
// only), residents.properties in Application Support. No
// protocol behaviour is invented. UNVERIFIED-ON-APPLE.

enum MacTxOffline577 {
    // MARK: Transactions

    enum Direction: String, Equatable {
        case incoming, outgoing, system
    }

    enum Status: String, Equatable {
        case completed, pending, failed
    }

    struct Notice: Equatable {
        var id: Int64
        var direction: Direction
        var status: Status
        var amount: Int
        var targetName: String
        var ownerName: String?
        var description: String
        var simulatorMessage: String
        var timestampMs: Int64
        var balanceAfter: Int?
    }

    struct Totals: Equatable {
        var inflow: Int
        var outflow: Int
    }

    static let lindexBuyURL = "https://secondlife.com/my/lindex/buy.php"
    static let transactionTabs = ["all", "payments", "receipts"]

    /// Origin filter: payments = outgoing, receipts = incoming,
    /// anything else = all; search matches counterparty, owner,
    /// description, simulator message, or id, case-insensitively.
    static func filter(_ notices: [Notice], tab: String,
                       query: String) -> [Notice] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return notices.filter { n in
            switch tab.lowercased() {
            case "payments": if n.direction != .outgoing { return false }
            case "receipts": if n.direction != .incoming { return false }
            default: break
            }
            if q.isEmpty { return true }
            let fields = [n.targetName, n.description,
                          n.simulatorMessage, String(n.id),
                          n.ownerName ?? ""]
            return fields.contains {
                $0.range(of: q, options: .caseInsensitive) != nil
            }
        }
    }

    /// Session inflow/outflow; failed notices never count and
    /// negative amounts clamp to zero (origin semantics).
    static func totals(_ notices: [Notice]) -> Totals {
        var inflow = 0
        var outflow = 0
        for n in notices where n.status != .failed {
            switch n.direction {
            case .incoming: inflow += max(0, n.amount)
            case .outgoing: outflow += max(0, n.amount)
            case .system: break
            }
        }
        return Totals(inflow: inflow, outflow: outflow)
    }

    /// Itemized receipt text (origin field order). Time zone is
    /// explicit so vectors are deterministic; the shell passes
    /// the current zone. Copying uses the pasteboard (Cmd-C).
    static func receiptText(_ n: Notice,
                            timeZone: TimeZone) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        fmt.timeZone = timeZone
        let when = fmt.string(
            from: Date(timeIntervalSince1970:
                        Double(n.timestampMs) / 1000.0))
        let signed: String
        switch n.direction {
        case .outgoing: signed = "-L$ \(n.amount)"
        case .incoming: signed = "+L$ \(n.amount)"
        case .system:
            signed = n.amount > 0 ? "L$ \(n.amount)" : "L$ \u{2014}"
        }
        var lines = [
            "Transaction ID: \(n.id)",
            "Counterparty: \(n.targetName.isEmpty ? "\u{2014}" : n.targetName)",
            "Amount: \(signed)",
            "Status: \(n.status.rawValue.uppercased())",
            "Timestamp: \(when)",
        ]
        if let balance = n.balanceAfter {
            lines.append("Balance After: L$ \(balance)")
        }
        let detail = n.description.isEmpty
            ? n.simulatorMessage : n.description
        if !detail.isEmpty { lines.append("Details: \(detail)") }
        return lines.joined(separator: "\n")
    }

    // MARK: Offline LocalGrid accounts

    /// UI-facing account summary. Deliberately has NO password
    /// hash field: the origin exposed `passwordHash` to the UI;
    /// mac carries only whether a custom password exists. The
    /// hash itself stays in the store layer / Keychain.
    struct AccountSummary: Equatable {
        var id: UUID
        var rootFolderId: UUID
        var firstName: String
        var lastName: String
        var hasCustomPassword: Bool
        var fullName: String { "\(firstName) \(lastName)" }
    }

    /// A malformed residents.properties line is quarantined with
    /// its raw text preserved for repair, never silently dropped
    /// (origin readMap deleted such lines on the next write).
    enum AccountLine: Equatable {
        case parsed(AccountSummary)
        case quarantined(raw: String, reason: String)
    }

    static func normalizeName(_ input: String,
                              fallback: String) -> String {
        let stripped = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: "|", with: "_")
        return stripped.isEmpty ? fallback : stripped
    }

    static func accountKey(first: String, last: String) -> String {
        "\(first.trimmingCharacters(in: .whitespaces).lowercased()) "
            + last.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Legacy `uuid|rootUuid|first|last`, extended with a fifth
    /// password-hash field whose value is never surfaced.
    static func parseAccountLine(_ raw: String) -> AccountLine {
        let fields = raw.split(separator: "|",
                               omittingEmptySubsequences: false)
            .map(String.init)
        guard fields.count == 4 || fields.count == 5 else {
            return .quarantined(raw: raw,
                                reason: "field-count-\(fields.count)")
        }
        guard let id = UUID(uuidString: fields[0]),
              let root = UUID(uuidString: fields[1]) else {
            return .quarantined(raw: raw, reason: "bad-uuid")
        }
        guard !fields[2].isEmpty, !fields[3].isEmpty else {
            return .quarantined(raw: raw, reason: "blank-name")
        }
        let hasPassword = fields.count == 5 && !fields[4].isEmpty
        return .parsed(AccountSummary(
            id: id, rootFolderId: root, firstName: fields[2],
            lastName: fields[3], hasCustomPassword: hasPassword))
    }

    enum AccountAction: Equatable {
        case create(key: String)
        case resetPassword(key: String)
        case rejected(reason: String)
    }

    static func planCreate(first: String, last: String,
                           existingKeys: Set<String>) -> AccountAction {
        let key = accountKey(
            first: normalizeName(first, fallback: "Resident"),
            last: normalizeName(last, fallback: "Visitor"))
        if existingKeys.contains(key) {
            return .rejected(reason: "already-exists")
        }
        return .create(key: key)
    }

    static func planResetPassword(first: String, last: String,
                                  newPassword: String,
                                  existingKeys: Set<String>)
        -> AccountAction {
        if newPassword.trimmingCharacters(
            in: .whitespacesAndNewlines).isEmpty {
            return .rejected(reason: "blank-password")
        }
        let key = accountKey(
            first: normalizeName(first, fallback: "Resident"),
            last: normalizeName(last, fallback: "Visitor"))
        if !existingKeys.contains(key) {
            return .rejected(reason: "not-found")
        }
        return .resetPassword(key: key)
    }

    // MARK: Offline LocalGrid OAR

    struct ScenePrim: Equatable {
        var localId: Int64
        var name: String
        var x: Double
        var y: Double
        var z: Double
        var sx: Double
        var sy: Double
        var sz: Double
    }

    static let oarMaxEntryBytes: Int64 = 16 * 1024 * 1024
    static let oarFirstLocalId: Int64 = 100
    static let offlineTabs = ["account", "oar", "assets", "cache"]

    enum OarEntryKind: String, Equatable {
        case archive, settings, object, asset, ignored, rejected
    }

    /// Classify one tar entry. Traversal (`..`, absolute paths)
    /// is rejected outright; oversized entries are rejected, not
    /// truncated (origin skipped-and-continued silently).
    static func classifyOarEntry(name: String,
                                 sizeBytes: Int64) -> OarEntryKind {
        let lower = name.lowercased()
        if name.hasPrefix("/") || lower.split(separator: "/")
            .contains("..") {
            return .rejected
        }
        if sizeBytes < 0 || sizeBytes > oarMaxEntryBytes {
            return .rejected
        }
        if lower == "archive.xml" { return .archive }
        if lower.hasPrefix("settings/") && lower.hasSuffix(".xml") {
            return .settings
        }
        if lower.hasPrefix("objects/") && lower.hasSuffix(".xml") {
            return .object
        }
        if lower.hasPrefix("assets/") && !lower.hasSuffix("/") {
            return .asset
        }
        return .ignored
    }

    /// Finite-or-default clamp: NaN/infinity fall back instead
    /// of passing through a clamp (origin coerceIn kept NaN).
    static func clamped(_ value: Double?, fallback: Double,
                        range: ClosedRange<Double>) -> Double {
        guard let value, value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// Structured prim fields for one objects/*.xml entry. The
    /// wiring layer parses XML properly (XMLParser) and unescapes
    /// entities; export writes the same fields back, so an
    /// export -> import round trip preserves name/position/scale
    /// (origin regex extraction was not round-trip safe).
    static func prim(localId: Int64, name: String,
                     position: (Double?, Double?, Double?),
                     scale: (Double?, Double?, Double?),
                     terrainHeight: Double) -> ScenePrim {
        ScenePrim(
            localId: localId,
            name: name.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty
                ? "object" : name,
            x: clamped(position.0, fallback: 128, range: 0...256),
            y: clamped(position.1, fallback: 128, range: 0...256),
            z: clamped(position.2, fallback: terrainHeight + 1,
                       range: 0...4096),
            sx: clamped(scale.0, fallback: 1, range: 0.05...64),
            sy: clamped(scale.1, fallback: 1, range: 0.05...64),
            sz: clamped(scale.2, fallback: 1, range: 0.05...64))
    }

    static func sanitizeFileName(_ value: String) -> String {
        let cleaned = value.trimmingCharacters(
            in: .whitespacesAndNewlines).map { ch -> Character in
            (ch.isLetter && ch.isASCII) || ch.isNumber
                || ch == "." || ch == "_" || ch == "-"
                ? ch : "_"
        }
        let name = String(cleaned)
        return name.isEmpty ? "object" : name
    }

    /// Export entry plan, origin order: archive.xml, region
    /// settings, then one objects/*.xml per prim.
    static func oarExportEntries(regionName: String,
                                 primNames: [String]) -> [String] {
        var entries = ["archive.xml",
                       "settings/\(sanitizeFileName(regionName)).xml"]
        for (index, name) in primNames.enumerated() {
            entries.append(
                "objects/\(sanitizeFileName(name))_\(index + 1).xml")
        }
        return entries
    }

    // MARK: CACHE / NOTICES / PROFILE routes (22-screen parity)

    enum Route: String, Equatable {
        case transactions, cache, notices, profile, offlineGrid
        var subViews: [String] {
            switch self {
            case .transactions: return MacTxOffline577.transactionTabs
            case .cache: return ["storage"]
            case .notices: return ["im", "system"]
            case .profile: return ["2nd_life", "picks"]
            case .offlineGrid: return MacTxOffline577.offlineTabs
            }
        }
        var defaultSubView: String { subViews[0] }
    }

    /// Canonical route keys, case-insensitive (origin
    /// resolveSubViewKey). Unknown keys resolve to nil so the
    /// shell keeps its current window instead of guessing.
    static func resolveRoute(key: String) -> Route? {
        switch key.trimmingCharacters(in: .whitespaces)
            .uppercased() {
        case "TRANSACTIONS": return .transactions
        case "CACHE": return .cache
        case "NOTICES": return .notices
        case "PROFILE": return .profile
        default: return nil
        }
    }

    enum NoticeKind: String, Equatable {
        case offer, webLink, simulatorAlert, scriptDialog
        case scriptPermission, groupNotice, other
    }

    /// Notices sub-views: im = offers + web links, system =
    /// simulator alerts + script dialogs/permissions. Group
    /// notices ride the system tab (origin appended them there);
    /// mark-all-read is a menu command, not a per-row action.
    static func noticeKinds(tab: String) -> [NoticeKind] {
        switch tab.lowercased() {
        case "im": return [.offer, .webLink]
        case "system":
            return [.simulatorAlert, .scriptDialog,
                    .scriptPermission, .groupNotice]
        default: return []
        }
    }

    // MARK: Desktop presentation plan

    struct Presentation: Equatable {
        var route: Route
        var windowTitle: String
        var menuTitle: String
        var keyEquivalent: String
        var minWidth: Double
        var minHeight: Double
        var pointerTargetPt: Double
        var perWindowState: Bool
        var searchField: Bool
        var copyReceiptCommand: Bool
        var filePanel: String?
    }

    /// One resizable window per route (state per window, never
    /// shared across windows), menu-bar entry with shortcut,
    /// 28 pt pointer targets. OAR import/export and the cache
    /// clear-all confirmation go through standard panels/alerts
    /// in the key window; Buy L$ hands off to the browser.
    static func presentation(route: Route) -> Presentation {
        switch route {
        case .transactions:
            return Presentation(
                route: route, windowTitle: "Transactions",
                menuTitle: "Transactions\u{2026}",
                keyEquivalent: "cmd-shift-t",
                minWidth: 560, minHeight: 420,
                pointerTargetPt: 28, perWindowState: true,
                searchField: true, copyReceiptCommand: true,
                filePanel: nil)
        case .cache:
            return Presentation(
                route: route, windowTitle: "Cache & Storage",
                menuTitle: "Cache & Storage\u{2026}",
                keyEquivalent: "cmd-shift-k",
                minWidth: 520, minHeight: 400,
                pointerTargetPt: 28, perWindowState: true,
                searchField: false, copyReceiptCommand: false,
                filePanel: nil)
        case .notices:
            return Presentation(
                route: route, windowTitle: "Notices",
                menuTitle: "Notices\u{2026}",
                keyEquivalent: "cmd-shift-n",
                minWidth: 520, minHeight: 420,
                pointerTargetPt: 28, perWindowState: true,
                searchField: false, copyReceiptCommand: false,
                filePanel: nil)
        case .offlineGrid:
            return offlinePresentation
        case .profile:
            return Presentation(
                route: route, windowTitle: "Profile",
                menuTitle: "Profile\u{2026}",
                keyEquivalent: "cmd-shift-p",
                minWidth: 540, minHeight: 440,
                pointerTargetPt: 28, perWindowState: true,
                searchField: false, copyReceiptCommand: false,
                filePanel: nil)
        }
    }

    /// Offline-grid window: four tabs, .oar via open/save panels
    /// (sandbox user-selected-file access + security-scoped
    /// bookmark for repeat access), searchable prim table.
    static let offlinePresentation = Presentation(
        route: .offlineGrid, windowTitle: "Offline Grid",
        menuTitle: "Offline Grid\u{2026}",
        keyEquivalent: "cmd-shift-o",
        minWidth: 640, minHeight: 460,
        pointerTargetPt: 28, perWindowState: true,
        searchField: true, copyReceiptCommand: false,
        filePanel: "oar-open-save")
}

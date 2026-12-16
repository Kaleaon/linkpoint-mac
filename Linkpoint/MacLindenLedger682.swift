import Foundation

// MARK: - Persisted L$ ledger (mirror cycle 682)
//
// G-681-mac-1, first half: the persisted ledger store of
// Android PR #1245, in macOS parameters. Cycle 681 landed
// the spend-guardrail evaluator, but it read session
// notices only, so the daily-cap total reset whenever the
// session ended. This layer persists each locally sent
// payment per account in UserDefaults (sandbox-safe
// desktop preferences, the same store the guardrail
// config uses), reloads it when the account is set, and
// feeds the merged ledger to the cycle-681 evaluator —
// daily totals and duplicate detection now survive
// relaunch. A pure CSV rendering of the ledger is
// included for export; the Settings pane for the caps
// and an NSSavePanel export button remain queued
// (G-682-mac-1), not faked here. UNVERIFIED-ON-APPLE.

/// Serialization + storage for the per-account L$ ledger.
/// Entries are the shell's existing `MacPaymentNotice`
/// records, newest first, capped so UserDefaults never
/// grows without bound.
enum MacLindenLedger682 {

    /// Newest entries kept per account. Older entries
    /// are pruned on save; the daily-cap window only
    /// needs today, and 500 rows is months of history
    /// for the CSV export.
    static let maxEntries = 500

    static func defaultsKey(accountScope: String) -> String {
        "linden_ledger_v1_"
            + MacLindenSpendGuardrailStore681
                .sanitizeScope(accountScope)
    }

    /// Identity of one recorded payment for merge
    /// de-duplication: a notice that was appended to the
    /// persisted ledger also sits in the session list,
    /// and must count once, not twice. The local notice
    /// id is deliberately excluded — ids restart each
    /// launch, so they cannot identify a payment across
    /// sessions.
    static func fingerprint(
        _ notice: MacPaymentNotice
    ) -> String {
        [
            String(notice.timestampMs),
            String(notice.amount),
            notice.targetId?.uuidString ?? "",
            notice.targetName,
            directionName(notice.direction),
            statusName(notice.status),
        ].joined(separator: "|")
    }

    /// The ledger the guardrail evaluator reads:
    /// persisted entries plus session notices that have
    /// not been recorded into the persisted ledger yet
    /// (incoming/system notices, or a send whose record
    /// step has not run). Recorded session notices are
    /// excluded by fingerprint so nothing double-counts.
    static func mergedLedger(
        session: [MacPaymentNotice],
        persisted: [MacPaymentNotice],
        recordedFingerprints: Set<String>
    ) -> [MacPaymentNotice] {
        persisted + session.filter {
            !recordedFingerprints.contains(fingerprint($0))
        }
    }

    /// Append one notice newest-first and prune to the
    /// cap. Pure: the caller persists the result.
    static func appending(
        _ notice: MacPaymentNotice,
        to entries: [MacPaymentNotice]
    ) -> [MacPaymentNotice] {
        Array(([notice] + entries).prefix(maxEntries))
    }

    // MARK: JSON

    static func directionName(
        _ direction: MacPaymentDirection
    ) -> String {
        switch direction {
        case .outgoing: return "OUTGOING"
        case .incoming: return "INCOMING"
        case .system: return "SYSTEM"
        }
    }

    static func statusName(
        _ status: MacPaymentStatus
    ) -> String {
        switch status {
        case .sent: return "SENT"
        case .confirmed: return "CONFIRMED"
        case .received: return "RECEIVED"
        case .failed: return "FAILED"
        }
    }

    static func toJson(
        _ entries: [MacPaymentNotice]
    ) -> String {
        let objects: [[String: Any]] = entries
            .prefix(maxEntries).map { notice in
                var object: [String: Any] = [
                    "id": notice.id,
                    "direction": directionName(notice.direction),
                    "status": statusName(notice.status),
                    "target_name": notice.targetName,
                    "is_resident": notice.isResident,
                    "amount": notice.amount,
                    "description": notice.description,
                    "simulator_message":
                        notice.simulatorMessage,
                    "timestamp_ms": notice.timestampMs,
                ]
                if let targetId = notice.targetId {
                    object["target_id"] = targetId.uuidString
                }
                if let ownerName = notice.ownerName {
                    object["owner_name"] = ownerName
                }
                if let balanceAfter = notice.balanceAfter {
                    object["balance_after"] = balanceAfter
                }
                return object
            }
        guard let data = try? JSONSerialization.data(
            withJSONObject: objects, options: [.sortedKeys]),
            let text = String(data: data, encoding: .utf8)
        else {
            return "[]"
        }
        return text
    }

    /// Blank or corrupt storage yields an empty ledger
    /// (never a crash, never a surprise hard block from
    /// invented history). Entries with an unknown
    /// direction or status are skipped; the rest of the
    /// ledger still loads. Result is newest-first,
    /// capped.
    static func fromJson(
        _ raw: String?
    ) -> [MacPaymentNotice] {
        guard let raw,
            !raw.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty,
            let data = raw.data(using: .utf8),
            let objects = try? JSONSerialization.jsonObject(
                with: data) as? [[String: Any]]
        else {
            return []
        }
        var entries: [MacPaymentNotice] = []
        for object in objects {
            let direction: MacPaymentDirection
            switch (object["direction"] as? String)?
                .uppercased() {
            case "OUTGOING": direction = .outgoing
            case "INCOMING": direction = .incoming
            case "SYSTEM": direction = .system
            default: continue
            }
            let status: MacPaymentStatus
            switch (object["status"] as? String)?
                .uppercased() {
            case "SENT": status = .sent
            case "CONFIRMED": status = .confirmed
            case "RECEIVED": status = .received
            case "FAILED": status = .failed
            default: continue
            }
            func int64Value(_ key: String) -> Int64 {
                (object[key] as? NSNumber)?.int64Value ?? 0
            }
            entries.append(MacPaymentNotice(
                id: int64Value("id"),
                direction: direction,
                status: status,
                targetId: (object["target_id"] as? String)
                    .flatMap { UUID(uuidString: $0) },
                targetName:
                    object["target_name"] as? String ?? "",
                isResident:
                    object["is_resident"] as? Bool ?? false,
                ownerName: object["owner_name"] as? String,
                amount: max(
                    (object["amount"] as? NSNumber)?
                        .intValue ?? 0, 0),
                description:
                    object["description"] as? String ?? "",
                simulatorMessage:
                    object["simulator_message"] as? String
                        ?? "",
                balanceAfter:
                    (object["balance_after"] as? NSNumber)?
                        .intValue,
                timestampMs: int64Value("timestamp_ms")))
            if entries.count >= maxEntries { break }
        }
        return entries
    }

    // MARK: UserDefaults store

    static func load(
        accountScope: String,
        defaults: UserDefaults = .standard
    ) -> [MacPaymentNotice] {
        fromJson(defaults.string(
            forKey: defaultsKey(accountScope: accountScope)))
    }

    static func save(
        _ entries: [MacPaymentNotice],
        accountScope: String,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(
            toJson(entries),
            forKey: defaultsKey(accountScope: accountScope))
    }

    // MARK: CSV export

    /// RFC 4180 field: quoted when it contains a comma,
    /// quote, or line break; inner quotes doubled.
    static func csvField(_ raw: String) -> String {
        if raw.contains(",") || raw.contains("\"")
            || raw.contains("\n") || raw.contains("\r") {
            return "\""
                + raw.replacingOccurrences(
                    of: "\"", with: "\"\"")
                + "\""
        }
        return raw
    }

    /// The ledger as CSV, oldest first (export order),
    /// UTC ISO-8601 timestamps. The save-panel button
    /// that writes this to a file is G-682-mac-1; the
    /// rendering itself is pinned here.
    static func csv(
        _ entries: [MacPaymentNotice]
    ) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        var lines = [
            "timestamp_utc,direction,status,target_name,"
                + "target_id,amount_linden,balance_after,"
                + "description"
        ]
        for notice in entries.reversed() {
            let stamp = formatter.string(from: Date(
                timeIntervalSince1970:
                    Double(notice.timestampMs) / 1_000))
            lines.append([
                stamp,
                directionName(notice.direction),
                statusName(notice.status),
                csvField(notice.targetName),
                notice.targetId?.uuidString ?? "",
                String(notice.amount),
                notice.balanceAfter.map(String.init) ?? "",
                csvField(notice.description),
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

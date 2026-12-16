import Foundation

// MARK: - Persisted-ledger vectors (mirror cycle 682)
//
// Pins the G-681-mac-1 ledger layer: JSON round-trip of
// every notice field, corrupt/unknown storage handling,
// the 500-entry prune, merge de-duplication by
// fingerprint (a recorded send counts once), per-account
// key shape, and RFC 4180 CSV rendering oldest-first.
// UNVERIFIED-ON-APPLE.

enum MacLindenLedger682TestVectors {

    static func notice(
        id: Int64,
        direction: MacPaymentDirection = .outgoing,
        status: MacPaymentStatus = .sent,
        targetId: UUID? = nil,
        targetName: String = "Resident One",
        amount: Int,
        description: String = "",
        balanceAfter: Int? = nil,
        timestampMs: Int64
    ) -> MacPaymentNotice {
        MacPaymentNotice(
            id: id, direction: direction, status: status,
            targetId: targetId, targetName: targetName,
            isResident: true, ownerName: nil, amount: amount,
            description: description, simulatorMessage: "",
            balanceAfter: balanceAfter,
            timestampMs: timestampMs)
    }

    static func runAll() -> Bool {
        typealias Ledger = MacLindenLedger682
        let alice = UUID(
            uuidString: "11111111-1111-1111-1111-111111111111")!
        // 2027-01-15 08:00:00 UTC.
        let now: Int64 = 1_800_000_000_000

        // Key shape reuses the guardrail scope
        // sanitization; accounts never share a ledger.
        if Ledger.defaultsKey(accountScope: "Alice Resident")
            != "linden_ledger_v1_alice_resident"
            || Ledger.defaultsKey(accountScope: "")
                != "linden_ledger_v1_default" {
            return false
        }

        // JSON round-trip preserves every field.
        let sent = notice(
            id: 7, targetId: alice, amount: 250,
            description: "rent, \"January\"",
            balanceAfter: 750, timestampMs: now)
        let received = notice(
            id: 8, direction: .incoming, status: .received,
            targetName: "Bob", amount: 100,
            timestampMs: now + 60_000)
        let roundTrip = Ledger.fromJson(
            Ledger.toJson([received, sent]))
        if roundTrip != [received, sent] {
            return false
        }

        // Blank/corrupt storage is an empty ledger;
        // unknown direction/status entries are skipped,
        // valid neighbours still load.
        if !Ledger.fromJson(nil).isEmpty
            || !Ledger.fromJson("  ").isEmpty
            || !Ledger.fromJson("not json").isEmpty
            || !Ledger.fromJson("{}").isEmpty {
            return false
        }
        let mixed = Ledger.fromJson(
            "[{\"direction\":\"SIDEWAYS\",\"status\":\"SENT\","
                + "\"amount\":5,\"timestamp_ms\":1},"
                + "{\"direction\":\"OUTGOING\","
                + "\"status\":\"SENT\",\"amount\":5,"
                + "\"timestamp_ms\":2}]")
        if mixed.count != 1 || mixed[0].amount != 5
            || mixed[0].timestampMs != 2 {
            return false
        }

        // Negative stored amounts clamp to zero.
        let negative = Ledger.fromJson(
            "[{\"direction\":\"OUTGOING\",\"status\":\"SENT\","
                + "\"amount\":-9,\"timestamp_ms\":3}]")
        if negative.count != 1 || negative[0].amount != 0 {
            return false
        }

        // Append is newest-first and prunes to the cap.
        var entries: [MacPaymentNotice] = []
        for index in 0..<(Ledger.maxEntries + 5) {
            entries = Ledger.appending(
                notice(
                    id: Int64(index), amount: 1,
                    timestampMs: now + Int64(index)),
                to: entries)
        }
        if entries.count != Ledger.maxEntries
            || entries.first?.id
                != Int64(Ledger.maxEntries + 4)
            || entries.last?.id != 5 {
            return false
        }

        // Merge: a recorded session send is excluded by
        // fingerprint (counts once, from the persisted
        // copy); an unrecorded session notice joins.
        let persisted = [sent]
        let unrecorded = notice(
            id: 9, direction: .incoming, status: .received,
            targetName: "Bob", amount: 40,
            timestampMs: now + 120_000)
        let merged = Ledger.mergedLedger(
            session: [unrecorded, sent],
            persisted: persisted,
            recordedFingerprints: [Ledger.fingerprint(sent)])
        if merged != [sent, unrecorded] {
            return false
        }
        // Same payment, different local id (next launch):
        // fingerprint still matches, still counts once.
        let relaunched = notice(
            id: 1, targetId: alice, amount: 250,
            description: "rent, \"January\"",
            balanceAfter: 750, timestampMs: now)
        if Ledger.fingerprint(relaunched)
            != Ledger.fingerprint(sent) {
            return false
        }

        // CSV: header, oldest first, RFC 4180 quoting.
        let csv = Ledger.csv([received, sent])
        let lines = csv.split(
            separator: "\n", omittingEmptySubsequences: false)
        if lines.count != 4
            || lines[0] != "timestamp_utc,direction,status,"
                + "target_name,target_id,amount_linden,"
                + "balance_after,description"
            || !lines[1].contains(
                "OUTGOING,SENT,Resident One,"
                    + "11111111-1111-1111-1111-111111111111,"
                    + "250,750,\"rent, \"\"January\"\"\"")
            || !lines[2].contains(
                "INCOMING,RECEIVED,Bob,,100,,")
            || lines[3] != "" {
            return false
        }
        if Ledger.csvField("plain") != "plain"
            || Ledger.csvField("a,b") != "\"a,b\""
            || Ledger.csvField("a\"b") != "\"a\"\"b\"" {
            return false
        }

        return true
    }
}

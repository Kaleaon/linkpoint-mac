import Foundation

// MARK: - Spend-guardrail vectors (mirror cycle 681)
//
// Pins the Android PR #1245 guardrail contract in macOS
// parameters: config clamping + JSON round-trip with
// trunk keys, today-outflow accounting (outgoing only,
// failed excluded, day boundary in the given zone),
// duplicate detection (window, UUID-then-name matching,
// most recent wins, future never counts), daily-cap
// strict-greater vs single-threshold greater-or-equal,
// soft-warning acknowledgement vs hard block (a
// duplicate alone never hard-blocks), and per-account
// UserDefaults key sanitization. UNVERIFIED-ON-APPLE.

enum MacLindenSpendGuardrails681TestVectors {

    static func notice(
        id: Int64,
        direction: MacPaymentDirection = .outgoing,
        status: MacPaymentStatus = .confirmed,
        targetId: UUID? = nil,
        targetName: String = "Resident One",
        amount: Int,
        timestampMs: Int64
    ) -> MacPaymentNotice {
        MacPaymentNotice(
            id: id, direction: direction, status: status,
            targetId: targetId, targetName: targetName,
            isResident: true, ownerName: nil, amount: amount,
            description: "", simulatorMessage: "",
            balanceAfter: nil, timestampMs: timestampMs)
    }

    static func runAll() -> Bool {
        typealias Config = MacLindenSpendGuardrailConfig681
        typealias Evaluator = MacLindenSpendGuardrailEvaluator681
        typealias Store = MacLindenSpendGuardrailStore681
        let utc = TimeZone(secondsFromGMT: 0)!
        // 2027-01-15 08:00:00 UTC.
        let now: Int64 = 1_800_000_000_000
        let hour: Int64 = 3_600_000
        let alice = UUID(
            uuidString: "11111111-1111-1111-1111-111111111111")!
        let bob = UUID(
            uuidString: "22222222-2222-2222-2222-222222222222")!

        // Config defaults + clamping.
        let fallback = Config()
        if fallback.dailyCapLinden != 0
            || fallback.singlePaymentThresholdLinden != 0
            || fallback.mode != .softWarning
            || fallback.duplicateWindowSeconds != 60 {
            return false
        }
        let clamped = Config(
            dailyCapLinden: -5,
            singlePaymentThresholdLinden: 99_000_000,
            mode: .hardBlock,
            duplicateWindowSeconds: 99_999).clamped()
        if clamped.dailyCapLinden != 0
            || clamped.singlePaymentThresholdLinden
                != Config.maxLindenLimit
            || clamped.duplicateWindowSeconds
                != Config.maxDuplicateWindowSeconds {
            return false
        }

        // JSON: trunk keys, round-trip, corrupt fallback,
        // missing duplicate window defaults to 60.
        let stored = Config(
            dailyCapLinden: 5_000,
            singlePaymentThresholdLinden: 1_000,
            mode: .hardBlock, duplicateWindowSeconds: 120)
        if Config.fromJson(stored.toJson()) != stored {
            return false
        }
        if !stored.toJson().contains("\"daily_cap_linden\"")
            || !stored.toJson().contains("\"HARD_BLOCK\"") {
            return false
        }
        if Config.fromJson(nil) != fallback
            || Config.fromJson("  ") != fallback
            || Config.fromJson("not json") != fallback {
            return false
        }
        let partial = Config.fromJson(
            "{\"daily_cap_linden\":250,\"mode\":\" hard_block \"}")
        if partial.dailyCapLinden != 250
            || partial.mode != .hardBlock
            || partial.duplicateWindowSeconds != 60 {
            return false
        }
        if MacSpendGuardrailMode681.fromWireName("bogus")
            != .softWarning {
            return false
        }

        // Today outflow: outgoing non-failed today only.
        let ledger = [
            notice(id: 1, amount: 300, timestampMs: now - hour),
            notice(id: 2, status: .sent, amount: 200,
                   timestampMs: now - 2 * hour),
            notice(id: 3, status: .failed, amount: 9_999,
                   timestampMs: now - hour),
            notice(id: 4, direction: .incoming, amount: 9_999,
                   timestampMs: now - hour),
            notice(id: 5, direction: .system, amount: 9_999,
                   timestampMs: now - hour),
            // Yesterday 23:00 UTC: outside today.
            notice(id: 6, amount: 9_999,
                   timestampMs: now - 9 * hour),
            notice(id: 7, amount: -50, timestampMs: now - hour),
        ]
        if Evaluator.computeTodayOutflow(
            notices: ledger, nowMs: now, timeZone: utc) != 500 {
            return false
        }

        // Daily cap is strict-greater; zero cap disables.
        let capConfig = Config(dailyCapLinden: 600)
        let atCap = Evaluator.evaluate(
            amount: 100, targetId: alice,
            targetName: "Alice", ledger: ledger,
            config: capConfig, checkDuplicate: false,
            nowMs: now, timeZone: utc)
        if atCap.todayOutflowLinden != 500
            || atCap.projectedDailyOutflowLinden != 600
            || atCap.exceedsDailyCap || atCap.hasAnyAlert {
            return false
        }
        let overCap = Evaluator.evaluate(
            amount: 101, targetId: alice,
            targetName: "Alice", ledger: ledger,
            config: capConfig, checkDuplicate: false,
            nowMs: now, timeZone: utc)
        if !overCap.exceedsDailyCap
            || !overCap.requiresExplicitConfirmation
            || overCap.isHardBlocked {
            return false
        }
        let uncapped = Evaluator.evaluate(
            amount: 9_999_999, targetId: alice,
            targetName: "Alice", ledger: ledger,
            config: Config(), checkDuplicate: false,
            nowMs: now, timeZone: utc)
        if uncapped.hasAnyAlert { return false }

        // Single threshold is greater-or-equal; hard mode
        // blocks, and acknowledgement cannot override it.
        let hardConfig = Config(
            singlePaymentThresholdLinden: 1_000,
            mode: .hardBlock)
        let atThreshold = Evaluator.evaluate(
            amount: 1_000, targetId: alice,
            targetName: "Alice", ledger: [],
            config: hardConfig, checkDuplicate: false,
            nowMs: now, timeZone: utc)
        if !atThreshold.exceedsSinglePaymentThreshold
            || !atThreshold.isHardBlocked
            || atThreshold.requiresExplicitConfirmation {
            return false
        }
        let underThreshold = Evaluator.evaluate(
            amount: 999, targetId: alice,
            targetName: "Alice", ledger: [],
            config: hardConfig, checkDuplicate: false,
            nowMs: now, timeZone: utc)
        if underThreshold.hasAnyAlert { return false }

        // Duplicate: same UUID + amount inside the window,
        // most recent wins; name fallback is
        // case-insensitive; UUID mismatch never falls
        // back to a matching name.
        let dupLedger = [
            notice(id: 10, targetId: alice,
                   targetName: "Alice", amount: 250,
                   timestampMs: now - 50_000),
            notice(id: 11, targetId: alice,
                   targetName: "Alice", amount: 250,
                   timestampMs: now - 10_000),
            notice(id: 12, targetId: bob,
                   targetName: "Alice", amount: 250,
                   timestampMs: now - 5_000),
            notice(id: 13, status: .failed, targetId: alice,
                   targetName: "Alice", amount: 250,
                   timestampMs: now - 1_000),
            notice(id: 14, targetId: alice,
                   targetName: "Alice", amount: 250,
                   timestampMs: now + 1_000),
        ]
        let duplicate = Evaluator.findRecentDuplicate(
            notices: dupLedger, targetId: alice,
            targetName: "Alice", amount: 250,
            windowSeconds: 60, nowMs: now)
        if duplicate?.id != 11 { return false }
        let byName = Evaluator.findRecentDuplicate(
            notices: dupLedger, targetId: nil,
            targetName: " alice ", amount: 250,
            windowSeconds: 60, nowMs: now)
        if byName?.id != 12 { return false }
        if Evaluator.findRecentDuplicate(
            notices: dupLedger, targetId: alice,
            targetName: "Alice", amount: 251,
            windowSeconds: 60, nowMs: now) != nil {
            return false
        }
        if Evaluator.findRecentDuplicate(
            notices: dupLedger, targetId: alice,
            targetName: "Alice", amount: 250,
            windowSeconds: 0, nowMs: now) != nil {
            return false
        }
        if Evaluator.findRecentDuplicate(
            notices: dupLedger, targetId: alice,
            targetName: "Alice", amount: 250,
            windowSeconds: 5, nowMs: now) != nil {
            return false
        }

        // A duplicate alone soft-warns even in hard mode.
        let dupOnly = Evaluator.evaluate(
            amount: 250, targetId: alice,
            targetName: "Alice", ledger: dupLedger,
            config: Config(mode: .hardBlock),
            nowMs: now, timeZone: utc)
        if dupOnly.recentDuplicate?.id != 11
            || dupOnly.isHardBlocked
            || !dupOnly.requiresExplicitConfirmation
            || dupOnly.alertLines.count != 1 {
            return false
        }
        let dupSkipped = Evaluator.evaluate(
            amount: 250, targetId: alice,
            targetName: "Alice", ledger: dupLedger,
            config: Config(), checkDuplicate: false,
            nowMs: now, timeZone: utc)
        if dupSkipped.hasAnyAlert { return false }

        // Per-account store keys: sanitized, isolated.
        if Store.sanitizeScope("  Grid/Acct One ")
            != "grid_acct_one"
            || Store.sanitizeScope("") != "default"
            || Store.defaultsKey(accountScope: "Acct")
                != "linden_spend_guardrails_v1_acct" {
            return false
        }
        return true
    }
}

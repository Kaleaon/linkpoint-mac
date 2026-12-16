import Foundation

// MARK: - L$ spend guardrails (mirror cycle 681)
//
// Mirrors the genuine slice of Android PR #1245
// (19c87d5a..ba6ec021, 68-commit burst; the rest is
// renderer-internal, Android-only, or host-queued):
// per-account local L$ ledger spend guardrails —
// `LindenSpendGuardrails.kt` daily-cap / single-payment /
// rapid-duplicate evaluation. Apple dc303ceb is the Revyl
// iOS simulator recipe: iOS tooling, nothing copied here
// (repo rule, different-parameters rule).
//
// macOS parameters: the evaluator runs over the shell's
// existing `MacPaymentNotice` session records, the config
// persists per account in UserDefaults (sandbox-safe
// desktop preferences, not Android SharedPreferences),
// and enforcement lands in the existing keyboard-first
// payment sheet — a warning banner in the CONFIRM step
// with a tabbable acknowledgement toggle for soft
// warnings, and a disabled Confirm button for hard
// blocks. The persisted ledger store + CSV export half
// of PR #1245 and a Settings pane for the caps are
// G-681-mac-1, not faked here. UNVERIFIED-ON-APPLE.

/// Enforcement policy when a proposed L$ payment crosses
/// a configured spend limit (the trunk's
/// `SpendGuardrailMode`).
enum MacSpendGuardrailMode681: Equatable {
    /// Prominent warning; explicit acknowledgement
    /// required before sending.
    case softWarning
    /// Sending is blocked until the user raises or
    /// relaxes the configured limit.
    case hardBlock

    var wireName: String {
        switch self {
        case .softWarning: return "SOFT_WARNING"
        case .hardBlock: return "HARD_BLOCK"
        }
    }

    /// Case-insensitive, trimmed; unknown or missing
    /// values fall back to the soft warning (never a
    /// surprise hard block from corrupt storage).
    static func fromWireName(_ raw: String?)
        -> MacSpendGuardrailMode681 {
        let clean = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        return clean == "HARD_BLOCK" ? .hardBlock : .softWarning
    }
}

/// Per-account spend guardrail configuration (the trunk's
/// `LindenSpendGuardrailConfig`). A zero daily cap or
/// single-payment threshold disables that check; a zero
/// duplicate window disables duplicate detection.
struct MacLindenSpendGuardrailConfig681: Equatable {
    var dailyCapLinden: Int = 0
    var singlePaymentThresholdLinden: Int = 0
    var mode: MacSpendGuardrailMode681 = .softWarning
    var duplicateWindowSeconds: Int =
        MacLindenSpendGuardrailConfig681
            .defaultDuplicateWindowSeconds

    static let defaultDuplicateWindowSeconds = 60
    static let maxDuplicateWindowSeconds = 3_600
    static let maxLindenLimit = 10_000_000

    func clamped() -> MacLindenSpendGuardrailConfig681 {
        MacLindenSpendGuardrailConfig681(
            dailyCapLinden: min(
                max(dailyCapLinden, 0), Self.maxLindenLimit),
            singlePaymentThresholdLinden: min(
                max(singlePaymentThresholdLinden, 0),
                Self.maxLindenLimit),
            mode: mode,
            duplicateWindowSeconds: min(
                max(duplicateWindowSeconds, 0),
                Self.maxDuplicateWindowSeconds))
    }

    /// Same JSON keys as the trunk, so a config written
    /// by either shell reads identically in the other.
    func toJson() -> String {
        let safe = clamped()
        let object: [String: Any] = [
            "daily_cap_linden": safe.dailyCapLinden,
            "single_payment_threshold_linden":
                safe.singlePaymentThresholdLinden,
            "mode": safe.mode.wireName,
            "duplicate_window_seconds":
                safe.duplicateWindowSeconds,
        ]
        guard let data = try? JSONSerialization.data(
            withJSONObject: object, options: [.sortedKeys]),
            let text = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return text
    }

    /// Blank or unparseable storage yields the default
    /// config; a missing duplicate window defaults to
    /// 60 s (the trunk's `optInt` default), other missing
    /// numbers to zero (check disabled).
    static func fromJson(_ raw: String?)
        -> MacLindenSpendGuardrailConfig681 {
        guard let raw,
            !raw.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty,
            let data = raw.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(
                with: data) as? [String: Any]
        else {
            return MacLindenSpendGuardrailConfig681()
        }
        func intValue(_ key: String, _ fallback: Int) -> Int {
            (object[key] as? NSNumber)?.intValue ?? fallback
        }
        return MacLindenSpendGuardrailConfig681(
            dailyCapLinden: intValue("daily_cap_linden", 0),
            singlePaymentThresholdLinden: intValue(
                "single_payment_threshold_linden", 0),
            mode: MacSpendGuardrailMode681.fromWireName(
                object["mode"] as? String),
            duplicateWindowSeconds: intValue(
                "duplicate_window_seconds",
                defaultDuplicateWindowSeconds)).clamped()
    }
}

/// Result of evaluating a proposed payment (the trunk's
/// `SpendGuardrailEvaluation`).
struct MacSpendGuardrailEvaluation681: Equatable {
    var todayOutflowLinden: Int
    var projectedDailyOutflowLinden: Int
    var dailyCapLinden: Int
    var singlePaymentThresholdLinden: Int
    var exceedsDailyCap: Bool
    var exceedsSinglePaymentThreshold: Bool
    var recentDuplicate: MacPaymentNotice?
    var mode: MacSpendGuardrailMode681

    /// True when the mode forbids sending outright.
    /// A duplicate alone never hard-blocks.
    var isHardBlocked: Bool {
        mode == .hardBlock
            && (exceedsDailyCap
                || exceedsSinglePaymentThreshold)
    }

    /// True when the user must explicitly acknowledge
    /// a limit or duplicate warning before sending.
    var requiresExplicitConfirmation: Bool {
        !isHardBlocked
            && (exceedsDailyCap
                || exceedsSinglePaymentThreshold
                || recentDuplicate != nil)
    }

    var hasAnyAlert: Bool {
        isHardBlocked || requiresExplicitConfirmation
    }

    /// Plain-words banner lines for the CONFIRM step,
    /// in daily / single / duplicate order. Empty when
    /// nothing alerts.
    var alertLines: [String] {
        var lines: [String] = []
        if exceedsDailyCap {
            lines.append(
                "Daily spend cap: L$ "
                    + "\(projectedDailyOutflowLinden) today "
                    + "would pass your L$ \(dailyCapLinden) "
                    + "cap (L$ \(todayOutflowLinden) already "
                    + "sent today).")
        }
        if exceedsSinglePaymentThreshold {
            lines.append(
                "Large payment: this reaches your L$ "
                    + "\(singlePaymentThresholdLinden) "
                    + "single-payment threshold.")
        }
        if let duplicate = recentDuplicate {
            lines.append(
                "Possible duplicate: L$ \(duplicate.amount) "
                    + "to \(duplicate.targetName) was already "
                    + "sent moments ago.")
        }
        return lines
    }
}

/// Pure, deterministic evaluator (the trunk's
/// `LindenSpendGuardrailEvaluator`, verbatim semantics).
enum MacLindenSpendGuardrailEvaluator681 {

    /// Today's cumulative outgoing L$ in `timeZone`,
    /// excluding failed and non-outgoing notices.
    /// Negative amounts count as zero; the total
    /// saturates at `Int.max` instead of overflowing.
    static func computeTodayOutflow(
        notices: [MacPaymentNotice],
        nowMs: Int64,
        timeZone: TimeZone = .current
    ) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(
            for: Date(timeIntervalSince1970:
                Double(nowMs) / 1_000))
        var total: Int64 = 0
        for notice in notices {
            if notice.direction != .outgoing { continue }
            if notice.status == .failed { continue }
            let day = calendar.startOfDay(
                for: Date(timeIntervalSince1970:
                    Double(notice.timestampMs) / 1_000))
            if day == today {
                total += Int64(max(notice.amount, 0))
                if total > Int64(Int.max) {
                    return Int.max
                }
            }
        }
        return Int(total)
    }

    /// Most recent outgoing non-failed notice matching
    /// the target (UUID when both sides have one, else
    /// case-insensitive trimmed name) and amount within
    /// the window, or nil. Future-dated notices never
    /// count as duplicates.
    static func findRecentDuplicate(
        notices: [MacPaymentNotice],
        targetId: UUID?,
        targetName: String,
        amount: Int,
        windowSeconds: Int,
        nowMs: Int64
    ) -> MacPaymentNotice? {
        if windowSeconds <= 0 || amount <= 0 { return nil }
        let windowMs = Int64(windowSeconds) * 1_000
        let cleanName = targetName.trimmingCharacters(
            in: .whitespacesAndNewlines)
        var best: MacPaymentNotice?
        for notice in notices {
            if notice.direction != .outgoing { continue }
            if notice.status == .failed { continue }
            if notice.amount != amount { continue }
            let ageMs = nowMs - notice.timestampMs
            if ageMs < 0 || ageMs > windowMs { continue }
            let sameTarget: Bool
            if let targetId, let noticeTarget = notice.targetId {
                sameTarget = noticeTarget == targetId
            } else if !cleanName.isEmpty
                && !notice.targetName
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines).isEmpty {
                sameTarget = notice.targetName
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(cleanName)
                    == .orderedSame
            } else {
                sameTarget = false
            }
            if !sameTarget { continue }
            if best == nil
                || notice.timestampMs > best!.timestampMs {
                best = notice
            }
        }
        return best
    }

    static func evaluate(
        amount: Int,
        targetId: UUID?,
        targetName: String,
        ledger: [MacPaymentNotice],
        config: MacLindenSpendGuardrailConfig681,
        checkDuplicate: Bool = true,
        nowMs: Int64,
        timeZone: TimeZone = .current
    ) -> MacSpendGuardrailEvaluation681 {
        let safeConfig = config.clamped()
        let safeAmount = max(amount, 0)
        let todayOutflow = computeTodayOutflow(
            notices: ledger, nowMs: nowMs, timeZone: timeZone)
        let projected = Int(min(
            Int64(todayOutflow) + Int64(safeAmount),
            Int64(Int.max)))
        let exceedsDaily = safeConfig.dailyCapLinden > 0
            && safeAmount > 0
            && projected > safeConfig.dailyCapLinden
        let exceedsSingle =
            safeConfig.singlePaymentThresholdLinden > 0
            && safeAmount
                >= safeConfig.singlePaymentThresholdLinden
        let duplicate = checkDuplicate
            ? findRecentDuplicate(
                notices: ledger,
                targetId: targetId,
                targetName: targetName,
                amount: safeAmount,
                windowSeconds: safeConfig.duplicateWindowSeconds,
                nowMs: nowMs)
            : nil
        return MacSpendGuardrailEvaluation681(
            todayOutflowLinden: todayOutflow,
            projectedDailyOutflowLinden: projected,
            dailyCapLinden: safeConfig.dailyCapLinden,
            singlePaymentThresholdLinden:
                safeConfig.singlePaymentThresholdLinden,
            exceedsDailyCap: exceedsDaily,
            exceedsSinglePaymentThreshold: exceedsSingle,
            recentDuplicate: duplicate,
            mode: safeConfig.mode)
    }
}

/// Per-account config persistence in UserDefaults under
/// the trunk's key shape
/// (`linden_spend_guardrails_v1_<accountScope>`), with
/// the ledger store's key sanitization. One account's
/// caps are never read for another.
enum MacLindenSpendGuardrailStore681 {

    static func sanitizeScope(_ raw: String) -> String {
        let lowered = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        var result = ""
        for scalar in lowered.unicodeScalars {
            let allowed = (scalar >= "a" && scalar <= "z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "." || scalar == "_"
                || scalar == "-"
            result.unicodeScalars.append(
                allowed ? scalar : "_")
        }
        return result.isEmpty ? "default" : result
    }

    static func defaultsKey(accountScope: String) -> String {
        "linden_spend_guardrails_v1_"
            + sanitizeScope(accountScope)
    }

    static func load(
        accountScope: String,
        defaults: UserDefaults = .standard
    ) -> MacLindenSpendGuardrailConfig681 {
        MacLindenSpendGuardrailConfig681.fromJson(
            defaults.string(
                forKey: defaultsKey(accountScope: accountScope)))
    }

    static func save(
        _ config: MacLindenSpendGuardrailConfig681,
        accountScope: String,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(
            config.clamped().toJson(),
            forKey: defaultsKey(accountScope: accountScope))
    }
}

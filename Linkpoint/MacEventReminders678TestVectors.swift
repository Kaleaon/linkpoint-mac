import Foundation

// MARK: - Event-reminder vectors (mirror cycle 678)
//
// Pins the Android PR #1098 reminder contract as
// translated into MacEventReminders678: lead-time
// fallback, trigger clamp, minimum duration, load-time
// sanitization, upsert dedupe/sort, expiry prune, due
// ordering, snooze floor, and canonical SLURL form.
// UNVERIFIED-ON-APPLE.

enum MacEventReminders678TestVectors {

    static func reminder(
        _ id: String, start: Int64, end: Int64,
        trigger: Int64, title: String = "Event",
        lead: Int = 15, slurl: String = "",
        region: String = "Ahern"
    ) -> MacScheduledEventReminder678 {
        MacScheduledEventReminder678(
            id: id, title: title, regionName: region,
            localX: 128, localY: 128, localZ: 25,
            slurl: slurl, startTimeUtcMs: start,
            endTimeUtcMs: end, leadTimeMinutes: lead,
            triggerAtUtcMs: trigger)
    }

    static func runAll() -> Bool {
        typealias P = MacEventReminderPolicy678
        let now: Int64 = 1_000_000_000_000

        // Lead-time fallback.
        if MacEventReminderLeadTime678.fromMinutes(30)
            != .minutes30 { return false }
        if MacEventReminderLeadTime678.fromMinutes(60)
            != .hour1 { return false }
        if MacEventReminderLeadTime678.fromMinutes(45)
            != .minutes15 { return false }

        // Make: trigger = start - lead, end floor applied.
        let made = P.make(
            id: "a", title: "Party", regionName: "Ahern",
            localX: 10, localY: 20, localZ: 30, slurl: "",
            startTimeUtcMs: now + 3_600_000,
            endTimeUtcMs: now + 3_600_000,
            leadTime: .minutes30, nowMs: now)
        if made.triggerAtUtcMs != now + 3_600_000 - 1_800_000 {
            return false
        }
        if made.endTimeUtcMs != now + 3_600_000 + 900_000 {
            return false
        }

        // Make: trigger clamped to now + 5 s.
        let soon = P.make(
            id: "b", title: "Soon", regionName: "Ahern",
            localX: 128, localY: 128, localZ: 25, slurl: "",
            startTimeUtcMs: now + 60_000,
            endTimeUtcMs: now + 3_600_000,
            leadTime: .hour1, nowMs: now)
        if soon.triggerAtUtcMs != now + 5_000 { return false }

        // Sanitization drops blank id/title, bad start.
        if P.sanitized(reminder(
            " ", start: now, end: now + 1, trigger: now))
            != nil { return false }
        if P.sanitized(reminder(
            "x", start: now, end: now + 1, trigger: now,
            title: "  ")) != nil { return false }
        if P.sanitized(reminder(
            "x", start: 0, end: 1, trigger: 0))
            != nil { return false }
        let coerced = P.sanitized(reminder(
            "x", start: now, end: now + 1, trigger: now,
            lead: 0))
        if coerced?.endTimeUtcMs != now + 900_000 {
            return false
        }
        if coerced?.leadTimeMinutes != 1 { return false }

        // Upsert dedupes by id and sorts by start.
        let r1 = reminder(
            "1", start: now + 200, end: now + 900_000,
            trigger: now)
        let r2 = reminder(
            "2", start: now + 100, end: now + 900_000,
            trigger: now)
        let r1b = reminder(
            "1", start: now + 300, end: now + 900_000,
            trigger: now, title: "Moved")
        let upserted = P.upsert(P.upsert([r1], r2), r1b)
        if upserted.map(\.id) != ["2", "1"] { return false }
        if upserted.last?.title != "Moved" { return false }

        // Prune: end <= now expires, end > now stays.
        let expired = reminder(
            "e", start: now - 900_000, end: now, trigger: now)
        let active = reminder(
            "f", start: now, end: now + 1, trigger: now)
        if P.pruneExpired([expired, active], nowMs: now)
            .map(\.id) != ["f"] { return false }

        // Due: trigger reached, not ended, trigger order.
        let dueLate = reminder(
            "g", start: now, end: now + 900_000,
            trigger: now - 1_000)
        let dueEarly = reminder(
            "h", start: now, end: now + 900_000,
            trigger: now - 5_000)
        let notDue = reminder(
            "i", start: now + 900_000, end: now + 1_800_000,
            trigger: now + 60_000)
        if P.due([dueLate, notDue, dueEarly], nowMs: now)
            .map(\.id) != ["h", "g"] { return false }

        // Snooze: default 10 min, floor 1 min.
        if P.snoozed(r1, nowMs: now).triggerAtUtcMs
            != now + 600_000 { return false }
        if P.snoozed(r1, nowMs: now, snoozeMinutes: 0)
            .triggerAtUtcMs != now + 60_000 { return false }

        // SLURL: canonical form, stored wins, region encoded.
        if P.formatAppSlurl(
            regionName: "Ahern", localX: 128, localY: 128,
            localZ: 25)
            != "secondlife://Ahern/128/128/25" { return false }
        if P.formatAppSlurl(
            regionName: "Cape Heron", localX: 1, localY: 2,
            localZ: 3)
            != "secondlife://Cape%20Heron/1/2/3" {
            return false
        }
        if P.teleportSlurl(r1)
            != "secondlife://Ahern/128/128/25" { return false }
        let stored = reminder(
            "s", start: now, end: now + 900_000,
            trigger: now,
            slurl: "secondlife://Elsewhere/1/2/3")
        if P.teleportSlurl(stored)
            != "secondlife://Elsewhere/1/2/3" { return false }

        return true
    }
}

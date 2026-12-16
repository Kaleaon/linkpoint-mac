import Foundation

// MARK: - Event-reminder notification vectors (cycle 679)
//
// Pins the G-678-mac-1 trigger-notification policy:
// identifier sanitization, desired filtering/ordering,
// plan diff (cancel stale, reschedule on snooze, never
// touch foreign pending), authorization actions.
// UNVERIFIED-ON-APPLE.

enum MacEventReminderNotifications679TestVectors {

    static func reminder(
        _ id: String, trigger: Int64, end: Int64,
        title: String = "Party", region: String = "Ahern"
    ) -> MacScheduledEventReminder678 {
        MacScheduledEventReminder678(
            id: id, title: title, regionName: region,
            localX: 128, localY: 128, localZ: 25, slurl: "",
            startTimeUtcMs: trigger + 900_000,
            endTimeUtcMs: end, leadTimeMinutes: 15,
            triggerAtUtcMs: trigger)
    }

    static func runAll() -> Bool {
        typealias P = MacEventReminderNotificationPolicy679
        let now: Int64 = 1_000_000_000_000

        // Identifier sanitization + stability.
        if P.identifier(forReminderId: "evt-1")
            != "linkpoint.event-reminder.evt-1" {
            return false
        }
        if P.identifier(forReminderId: "a/b c:d")
            != "linkpoint.event-reminder.a-b-c-d" {
            return false
        }
        if P.identifier(forReminderId: "///")
            != "linkpoint.event-reminder.reminder" {
            return false
        }

        // Desired: future trigger + unended only, sorted.
        let desired = P.desired([
            reminder("late", trigger: now + 7_200_000,
                     end: now + 10_800_000),
            reminder("past", trigger: now - 1,
                     end: now + 3_600_000),
            reminder("ended", trigger: now + 60_000,
                     end: now - 1),
            reminder("soon", trigger: now + 60_000,
                     end: now + 3_600_000, region: ""),
        ], nowMs: now)
        if desired.map(\.reminderId) != ["soon", "late"] {
            return false
        }
        if desired[0].body
            != "15 minutes before · Unknown region" {
            return false
        }
        if desired[0].slurl
            != "secondlife:///128/128/25" {
            return false
        }

        // Plan: unchanged pending is a no-op; foreign
        // pending is never cancelled.
        let pending = desired.map {
            MacPendingReminderNotification679(
                identifier: $0.identifier,
                triggerAtUtcMs: $0.triggerAtUtcMs)
        } + [MacPendingReminderNotification679(
            identifier: "other.feature.x",
            triggerAtUtcMs: now + 1_000)]
        let noop = P.plan(desired: desired, pending: pending)
        if !noop.toSchedule.isEmpty
            || !noop.toCancel.isEmpty {
            return false
        }

        // Snooze (trigger moved) cancels + reschedules;
        // removed reminder cancels only.
        var moved = pending
        moved[0] = MacPendingReminderNotification679(
            identifier: desired[0].identifier,
            triggerAtUtcMs: desired[0].triggerAtUtcMs
                + 600_000)
        let snoozed = P.plan(
            desired: desired, pending: moved)
        if snoozed.toCancel != [desired[0].identifier] {
            return false
        }
        if snoozed.toSchedule.map(\.reminderId)
            != ["soon"] {
            return false
        }
        let removed = P.plan(
            desired: [desired[1]], pending: pending)
        if removed.toCancel != [desired[0].identifier]
            || !removed.toSchedule.isEmpty {
            return false
        }

        // Authorization actions.
        if MacEventReminderNotificationAuth679
            .notDetermined.action != .requestAuthorization {
            return false
        }
        if MacEventReminderNotificationAuth679
            .authorized.action != .schedule {
            return false
        }
        if MacEventReminderNotificationAuth679
            .provisional.action != .schedule {
            return false
        }
        if MacEventReminderNotificationAuth679
            .denied.action != .skipDenied {
            return false
        }
        return true
    }
}

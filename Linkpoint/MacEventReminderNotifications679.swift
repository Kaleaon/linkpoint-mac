import Foundation
import UserNotifications

// MARK: - Event-reminder notifications (mirror cycle 679)
//
// Advances G-678-mac-1: cycle 678 landed the reminder
// store + auxiliary window but firing at trigger time was
// host work still owed. This file is that host leg in
// macOS parameters: UNUserNotificationCenter scheduled
// notifications (Notification Center, sandbox-safe, no
// EventKit entitlement claimed), synced from the store
// on every persist so upsert / snooze / delete / prune
// all re-plan. Default tap opens the app; the Teleport
// notification action + center delegate landed in cycle
// 680 (MacEventNotificationAction680). Event source
// feed + EventKit sync
// remain owed. UNVERIFIED-ON-APPLE.

public struct MacEventReminderNotification679:
    Equatable {
    public var identifier: String
    public var reminderId: String
    public var title: String
    public var body: String
    public var slurl: String
    public var triggerAtUtcMs: Int64
}

public struct MacPendingReminderNotification679:
    Equatable {
    public var identifier: String
    public var triggerAtUtcMs: Int64

    public init(identifier: String, triggerAtUtcMs: Int64) {
        self.identifier = identifier
        self.triggerAtUtcMs = triggerAtUtcMs
    }
}

public struct MacEventReminderNotificationPlan679:
    Equatable {
    public var toSchedule:
        [MacEventReminderNotification679]
    public var toCancel: [String]
}

public enum MacEventReminderNotificationAuth679 {
    case notDetermined
    case authorized
    case denied
    case provisional

    public enum Action: Equatable {
        case requestAuthorization
        case schedule
        case skipDenied
    }

    public var action: Action {
        switch self {
        case .notDetermined: return .requestAuthorization
        case .authorized, .provisional: return .schedule
        case .denied: return .skipDenied
        }
    }
}

public enum MacEventReminderNotificationPolicy679 {
    public static let identifierPrefix =
        "linkpoint.event-reminder."

    /// Stable per-reminder identifier; characters outside
    /// [A-Za-z0-9._-] collapse to "-" so arbitrary event
    /// ids stay valid notification identifiers.
    public static func identifier(
        forReminderId id: String
    ) -> String {
        let allowed = CharacterSet.alphanumerics
            .union(CharacterSet(charactersIn: "._-"))
        let cleaned = String(id.unicodeScalars.map {
            allowed.contains($0) ? Character($0) : "-"
        })
        let trimmed = cleaned.trimmingCharacters(
            in: CharacterSet(charactersIn: "-."))
        return identifierPrefix
            + (trimmed.isEmpty ? "reminder" : trimmed)
    }

    /// Notifications that should be pending: future
    /// trigger, event not yet ended, soonest first.
    public static func desired(
        _ reminders: [MacScheduledEventReminder678],
        nowMs: Int64
    ) -> [MacEventReminderNotification679] {
        reminders
            .filter {
                $0.triggerAtUtcMs > nowMs
                    && $0.endTimeUtcMs > nowMs
            }
            .sorted {
                $0.triggerAtUtcMs < $1.triggerAtUtcMs
            }
            .map { reminder in
                let lead = MacEventReminderLeadTime678
                    .fromMinutes(reminder.leadTimeMinutes)
                    .label
                let place = reminder.regionName.isEmpty
                    ? "Unknown region" : reminder.regionName
                return MacEventReminderNotification679(
                    identifier: identifier(
                        forReminderId: reminder.id),
                    reminderId: reminder.id,
                    title: reminder.title,
                    body: "\(lead) · \(place)",
                    slurl: MacEventReminderPolicy678
                        .teleportSlurl(reminder),
                    triggerAtUtcMs: reminder.triggerAtUtcMs)
            }
    }

    /// Diff desired against pending. Only our own prefix
    /// is managed — foreign pending requests are never
    /// cancelled. A trigger change (snooze) cancels and
    /// reschedules under the same identifier.
    public static func plan(
        desired: [MacEventReminderNotification679],
        pending: [MacPendingReminderNotification679]
    ) -> MacEventReminderNotificationPlan679 {
        let ours = pending.filter {
            $0.identifier.hasPrefix(identifierPrefix)
        }
        let desiredById = Dictionary(
            uniqueKeysWithValues: desired.map {
                ($0.identifier, $0)
            })
        let pendingById = Dictionary(
            ours.map { ($0.identifier, $0) },
            uniquingKeysWith: { first, _ in first })
        let toCancel = ours.compactMap { item -> String? in
            guard let want = desiredById[item.identifier]
            else { return item.identifier }
            return want.triggerAtUtcMs == item.triggerAtUtcMs
                ? nil : item.identifier
        }
        let toSchedule = desired.filter { want in
            pendingById[want.identifier]?.triggerAtUtcMs
                != want.triggerAtUtcMs
        }
        return MacEventReminderNotificationPlan679(
            toSchedule: toSchedule,
            toCancel: toCancel.sorted())
    }
}

/// Host adapter: keeps Notification Center in sync with
/// the reminder store. Authorization is requested lazily
/// on first sync with something to schedule; a denial
/// leaves the in-app window as the surface, never an
/// error loop.
public final class MacEventReminderNotificationScheduler679 {
    public static let shared =
        MacEventReminderNotificationScheduler679()

    public init() {}

    public func sync(
        reminders: [MacScheduledEventReminder678]
    ) {
        let nowMs = MacEventReminderStore678.nowMs()
        let desired = MacEventReminderNotificationPolicy679
            .desired(reminders, nowMs: nowMs)
        let center = UNUserNotificationCenter.current()
        Task {
            let settings = await center
                .notificationSettings()
            let auth: MacEventReminderNotificationAuth679
            switch settings.authorizationStatus {
            case .notDetermined: auth = .notDetermined
            case .authorized, .ephemeral: auth = .authorized
            case .provisional: auth = .provisional
            default: auth = .denied
            }
            switch auth.action {
            case .skipDenied:
                return
            case .requestAuthorization:
                guard !desired.isEmpty else { return }
                let granted = (try? await center
                    .requestAuthorization(
                        options: [.alert, .sound])) ?? false
                guard granted else { return }
            case .schedule:
                break
            }
            let pending = await center
                .pendingNotificationRequests()
                .compactMap {
                    request
                        -> MacPendingReminderNotification679? in
                    guard let trigger = request.trigger
                        as? UNCalendarNotificationTrigger,
                        let date = trigger.nextTriggerDate()
                    else { return nil }
                    return MacPendingReminderNotification679(
                        identifier: request.identifier,
                        triggerAtUtcMs: Int64(
                            date.timeIntervalSince1970
                                * 1_000))
                }
            let plan = MacEventReminderNotificationPolicy679
                .plan(desired: desired, pending: pending)
            if !plan.toCancel.isEmpty {
                center.removePendingNotificationRequests(
                    withIdentifiers: plan.toCancel)
            }
            for item in plan.toSchedule {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                content.categoryIdentifier =
                    MacEventNotificationActionPolicy680
                        .categoryIdentifier
                content.threadIdentifier =
                    "linkpoint.event-reminders"
                content.userInfo = [
                    "reminderId": item.reminderId,
                    "slurl": item.slurl,
                ]
                let date = Date(
                    timeIntervalSince1970:
                        Double(item.triggerAtUtcMs) / 1_000)
                let components = Calendar.current
                    .dateComponents(
                        [.year, .month, .day,
                         .hour, .minute, .second],
                        from: date)
                let trigger = UNCalendarNotificationTrigger(
                    dateMatching: components, repeats: false)
                try? await center.add(
                    UNNotificationRequest(
                        identifier: item.identifier,
                        content: content, trigger: trigger))
            }
        }
    }
}

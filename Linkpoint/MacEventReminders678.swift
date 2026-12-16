import Foundation
import Observation
import SwiftUI

// MARK: - Event teleport reminders (mirror cycle 678, macOS leg)
//
// Origin: Android 400e4663..9319d16e (75-commit burst),
// PR #1098 (7eaa86ef) native calendar sync + scheduled
// teleport reminders. The rest of the burst (cellular data
// saver / Game Mode, GLES media drain, PBR terrain, probe
// GGX, texture usage, outfit inline actions, size-cull
// exemption, RLVa COF sync, gradle heap) is Android- or
// renderer-internal on macOS or queued behind hosts macOS
// does not have yet; nothing else is copied this cycle.
//
// Contract mirrored from EventReminderManager /
// EventCalendarIntents: lead times 15/30/60 minutes
// (unknown minutes fall back to 15), trigger clamped to
// at least 5 s in the future, end at least start + 15 min,
// records with blank id/title or non-positive start are
// dropped on load, coordinate defaults 128/128/25, upsert
// dedupes by id and sorts by start, expired (end <= now)
// records prune, snooze defaults to 10 minutes (minimum
// 1), canonical secondlife://<region>/<x>/<y>/<z> SLURL.
//
// macOS translation, never an Android alarm/notification
// copy: an app-level @Observable store persisted in
// UserDefaults (sandbox-safe, no EventKit entitlement
// claimed), its own resizable auxiliary window (mouse +
// keyboard: Return teleports the selection through the
// existing SLURL confirm prompt, Delete removes, context
// menu offers Teleport / Snooze 10 Minutes / Delete), and
// a Teleport-menu entry. Firing a system notification at
// trigger time and EventKit calendar sync are host work
// still owed; this window never fakes either.
// UNVERIFIED-ON-APPLE.

public enum MacEventReminderLeadTime678: Int, CaseIterable {
    case minutes15 = 15
    case minutes30 = 30
    case hour1 = 60

    public static func fromMinutes(
        _ minutes: Int
    ) -> MacEventReminderLeadTime678 {
        allCases.first { $0.rawValue == minutes } ?? .minutes15
    }

    public var label: String {
        switch self {
        case .minutes15: return "15 minutes before"
        case .minutes30: return "30 minutes before"
        case .hour1: return "1 hour before"
        }
    }
}

public struct MacScheduledEventReminder678:
    Codable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var regionName: String
    public var localX: Int
    public var localY: Int
    public var localZ: Int
    public var slurl: String
    public var startTimeUtcMs: Int64
    public var endTimeUtcMs: Int64
    public var leadTimeMinutes: Int
    public var triggerAtUtcMs: Int64
    public var description: String

    public init(
        id: String, title: String, regionName: String,
        localX: Int, localY: Int, localZ: Int, slurl: String,
        startTimeUtcMs: Int64, endTimeUtcMs: Int64,
        leadTimeMinutes: Int, triggerAtUtcMs: Int64,
        description: String = ""
    ) {
        self.id = id
        self.title = title
        self.regionName = regionName
        self.localX = localX
        self.localY = localY
        self.localZ = localZ
        self.slurl = slurl
        self.startTimeUtcMs = startTimeUtcMs
        self.endTimeUtcMs = endTimeUtcMs
        self.leadTimeMinutes = leadTimeMinutes
        self.triggerAtUtcMs = triggerAtUtcMs
        self.description = description
    }
}

public enum MacEventReminderPolicy678 {
    public static let snoozeDurationMinutes = 10
    public static let minimumTriggerLeadMs: Int64 = 5_000
    public static let minimumDurationMs: Int64 = 15 * 60_000

    /// Builds a reminder from an event draft (Android
    /// `ScheduledEventReminder.fromDraft`).
    public static func make(
        id: String, title: String, regionName: String,
        localX: Int, localY: Int, localZ: Int, slurl: String,
        startTimeUtcMs: Int64, endTimeUtcMs: Int64,
        description: String = "",
        leadTime: MacEventReminderLeadTime678,
        nowMs: Int64
    ) -> MacScheduledEventReminder678 {
        let desired = startTimeUtcMs
            - Int64(leadTime.rawValue) * 60_000
        return MacScheduledEventReminder678(
            id: id, title: title, regionName: regionName,
            localX: localX, localY: localY, localZ: localZ,
            slurl: slurl,
            startTimeUtcMs: startTimeUtcMs,
            endTimeUtcMs: max(
                endTimeUtcMs,
                startTimeUtcMs + minimumDurationMs),
            leadTimeMinutes: leadTime.rawValue,
            triggerAtUtcMs: max(
                desired, nowMs + minimumTriggerLeadMs),
            description: description)
    }

    /// Load-time sanitization (Android `fromJson`): blank
    /// id/title or non-positive start drops the record;
    /// end and lead are coerced to their floors.
    public static func sanitized(
        _ reminder: MacScheduledEventReminder678
    ) -> MacScheduledEventReminder678? {
        let id = reminder.id.trimmingCharacters(
            in: .whitespacesAndNewlines)
        let title = reminder.title.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard !id.isEmpty, !title.isEmpty,
            reminder.startTimeUtcMs > 0
        else { return nil }
        var copy = reminder
        copy.id = id
        copy.title = title
        copy.endTimeUtcMs = max(
            reminder.endTimeUtcMs,
            reminder.startTimeUtcMs + minimumDurationMs)
        copy.leadTimeMinutes = max(1, reminder.leadTimeMinutes)
        return copy
    }

    /// Upsert dedupes by id, result sorted by start.
    public static func upsert(
        _ reminders: [MacScheduledEventReminder678],
        _ reminder: MacScheduledEventReminder678
    ) -> [MacScheduledEventReminder678] {
        (reminders.filter { $0.id != reminder.id } + [reminder])
            .sorted { $0.startTimeUtcMs < $1.startTimeUtcMs }
    }

    /// Expired = event already ended (end <= now).
    public static func pruneExpired(
        _ reminders: [MacScheduledEventReminder678],
        nowMs: Int64
    ) -> [MacScheduledEventReminder678] {
        reminders.filter { $0.endTimeUtcMs > nowMs }
    }

    /// Due = trigger reached and event not yet ended,
    /// earliest trigger first.
    public static func due(
        _ reminders: [MacScheduledEventReminder678],
        nowMs: Int64
    ) -> [MacScheduledEventReminder678] {
        reminders
            .filter {
                $0.triggerAtUtcMs <= nowMs
                    && $0.endTimeUtcMs > nowMs
            }
            .sorted { $0.triggerAtUtcMs < $1.triggerAtUtcMs }
    }

    public static func snoozed(
        _ reminder: MacScheduledEventReminder678,
        nowMs: Int64,
        snoozeMinutes: Int = snoozeDurationMinutes
    ) -> MacScheduledEventReminder678 {
        var copy = reminder
        copy.triggerAtUtcMs = nowMs
            + Int64(max(1, snoozeMinutes)) * 60_000
        return copy
    }

    /// Canonical native SLURL (Android `formatAppSlurl`).
    public static func formatAppSlurl(
        regionName: String, localX: Int, localY: Int,
        localZ: Int
    ) -> String {
        let trimmed = regionName.trimmingCharacters(
            in: .whitespacesAndNewlines)
        let encoded = trimmed.addingPercentEncoding(
            withAllowedCharacters: .urlPathAllowed) ?? trimmed
        return "secondlife://\(encoded)/\(localX)/\(localY)/\(localZ)"
    }

    /// Teleport target: the stored SLURL when present,
    /// else the canonical form from region + coordinates.
    public static func teleportSlurl(
        _ reminder: MacScheduledEventReminder678
    ) -> String {
        let stored = reminder.slurl.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if !stored.isEmpty { return stored }
        return formatAppSlurl(
            regionName: reminder.regionName,
            localX: reminder.localX, localY: reminder.localY,
            localZ: reminder.localZ)
    }
}

/// App-level reminder store. Persistence is UserDefaults
/// JSON under the same key shape Android uses; no
/// EventKit or notification entitlement is claimed.
@Observable
public final class MacEventReminderStore678 {
    public private(set) var reminders:
        [MacScheduledEventReminder678] = []

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let key = "linkpoint_event_reminders.scheduled_reminders_v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload(nowMs: Self.nowMs())
        // Cycle 679 (G-678-mac-1): keep Notification
        // Center triggers in sync with the store.
        MacEventReminderNotificationScheduler679.shared
            .sync(reminders: reminders)
    }

    public static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1_000)
    }

    public func reload(nowMs: Int64) {
        let loaded = loadFromDefaults()
        let active = MacEventReminderPolicy678.pruneExpired(
            loaded, nowMs: nowMs)
        if active != reminders { reminders = active }
        if active.count != loaded.count { persist(active) }
    }

    public func upsert(
        _ reminder: MacScheduledEventReminder678
    ) {
        guard let clean = MacEventReminderPolicy678
            .sanitized(reminder)
        else { return }
        let updated = MacEventReminderPolicy678.upsert(
            reminders, clean)
        if updated != reminders {
            reminders = updated
            persist(updated)
        }
    }

    public func remove(id: String) {
        let updated = reminders.filter { $0.id != id }
        if updated != reminders {
            reminders = updated
            persist(updated)
        }
    }

    public func snooze(id: String, nowMs: Int64) {
        guard let existing = reminders.first(
            where: { $0.id == id })
        else { return }
        upsert(MacEventReminderPolicy678.snoozed(
            existing, nowMs: nowMs))
    }

    private func loadFromDefaults()
        -> [MacScheduledEventReminder678]
    {
        guard let data = defaults.data(forKey: key),
            let decoded = try? JSONDecoder().decode(
                [MacScheduledEventReminder678].self,
                from: data)
        else { return [] }
        return decoded
            .compactMap(MacEventReminderPolicy678.sanitized)
            .sorted { $0.startTimeUtcMs < $1.startTimeUtcMs }
    }

    private func persist(
        _ reminders: [MacScheduledEventReminder678]
    ) {
        if let data = try? JSONEncoder().encode(reminders) {
            defaults.set(data, forKey: key)
        }
        MacEventReminderNotificationScheduler679.shared
            .sync(reminders: reminders)
    }
}

/// Auxiliary-window list of scheduled event reminders.
/// Teleport dispatches through the app's existing SLURL
/// confirm prompt via `onTeleport`; the view itself owns
/// no session state.
public struct MacEventReminders678View: View {
    @Bindable var store: MacEventReminderStore678
    var onTeleport: (String) -> Bool

    @State private var selection: String?
    @State private var status: String?

    public init(
        store: MacEventReminderStore678,
        onTeleport: @escaping (String) -> Bool
    ) {
        self.store = store
        self.onTeleport = onTeleport
    }

    private var selected: MacScheduledEventReminder678? {
        store.reminders.first { $0.id == selection }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if store.reminders.isEmpty {
                ContentUnavailableView(
                    "No Event Reminders",
                    systemImage: "bell.slash",
                    description: Text(
                        "Reminders you schedule for Second "
                            + "Life events will appear here."))
                    .frame(maxWidth: .infinity,
                           maxHeight: .infinity)
            } else {
                List(store.reminders, selection: $selection) {
                    reminder in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reminder.title)
                            .font(.headline)
                        Text(detailLine(reminder))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .contextMenu {
                        Button("Teleport") {
                            teleport(reminder)
                        }
                        Button("Snooze 10 Minutes") {
                            store.snooze(
                                id: reminder.id,
                                nowMs: MacEventReminderStore678
                                    .nowMs())
                        }
                        Divider()
                        Button("Delete", role: .destructive) {
                            store.remove(id: reminder.id)
                        }
                    }
                }
                .onDeleteCommand {
                    if let selected {
                        store.remove(id: selected.id)
                        selection = nil
                    }
                }
            }
            if let status {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity,
                           alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
            }
        }
        .frame(minWidth: 480, minHeight: 320)
        .navigationTitle("Event Reminders")
        .toolbar {
            ToolbarItemGroup {
                Button("Teleport") {
                    if let selected { teleport(selected) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selected == nil)
                .help("Teleport to the selected event "
                    + "(asks to confirm first).")
                Button("Snooze") {
                    if let selected {
                        store.snooze(
                            id: selected.id,
                            nowMs: MacEventReminderStore678
                                .nowMs())
                    }
                }
                .disabled(selected == nil)
                Button("Delete", role: .destructive) {
                    if let selected {
                        store.remove(id: selected.id)
                        selection = nil
                    }
                }
                .disabled(selected == nil)
            }
        }
        .onAppear {
            store.reload(
                nowMs: MacEventReminderStore678.nowMs())
        }
    }

    private func detailLine(
        _ reminder: MacScheduledEventReminder678
    ) -> String {
        let start = Date(
            timeIntervalSince1970:
                Double(reminder.startTimeUtcMs) / 1_000)
        let when = start.formatted(
            date: .abbreviated, time: .shortened)
        let lead = MacEventReminderLeadTime678.fromMinutes(
            reminder.leadTimeMinutes).label
        let place = reminder.regionName.isEmpty
            ? "Unknown region" : reminder.regionName
        return "\(when) · \(place) · remind \(lead)"
    }

    private func teleport(
        _ reminder: MacScheduledEventReminder678
    ) {
        let slurl = MacEventReminderPolicy678
            .teleportSlurl(reminder)
        status = onTeleport(slurl)
            ? "Teleport to \(reminder.title) requested."
            : "Connect first to teleport to "
                + "\(reminder.title)."
    }
}

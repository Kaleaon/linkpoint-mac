import Foundation

// Mirror cycle 518 (macOS): Android PR #393 presence
// widget + Quick Settings tiles, translated to macOS
// parameters — a menu-bar extra plus WidgetKit /
// Control Center surfaces, mouse + keyboard, multi-
// window. NOT an iOS copy and not a Glance/TileService
// port. Policy only: no MenuBarExtra, widget extension,
// App Group entitlement, or live session wiring is
// claimed here. UNVERIFIED-ON-APPLE.
//
// Android semantics preserved exactly: snapshot fields
// and OFFLINE normalization, 750 ms throttler with
// duplicate suppression + trailing coalescing, immediate
// bypass for connection / region / voice-active /
// voice-muted / presence-status changes and unread-IM
// *increases* only, presentation strings (Offline / — /
// "1 friend online" / "99+"), World/Chat/People wire
// values, and the voice/away control state tables with
// nextAwayToggleStatus (online→away, away→online,
// busy→online).
//
// macOS translation decisions:
//  * One session snapshot is shared by every world
//    window; destinations open-or-focus the existing
//    World/Chat/People window (the SINGLE_TOP/CLEAR_TOP
//    intent flags' desktop analogue), never spawn a
//    duplicate per click.
//  * Push-only refresh: periodicReloadIntervalSeconds
//    is 0 (Android updatePeriodMillis="0"); a widget
//    timeline reloads only when the throttler publishes.
//  * Counts only on system surfaces — never IM sender
//    or content. Region can be redacted by preference
//    (menu bar / desktop widget are visible to anyone
//    looking at the screen, unlike a phone shade).
//  * Defect not copied: Android's persisted widget
//    snapshot can keep rendering "connected" after the
//    process dies (only its tiles re-check isRunning).
//    Here every surface takes appRunning and renders
//    OFFLINE when the app is not running.

enum MacPresenceSurfaces518 {
    static let defaultMinIntervalMs: Int64 = 750
    static let periodicReloadIntervalSeconds = 0
    static let unreadBadgeCap = 99
    // Persistence keys match Android's SharedPreferences
    // names; the shared suite itself needs an App Group
    // entitlement decision before live wiring (catch-up).
    static let persistenceSuiteName = "linkpoint_session_presence"
    static let keyConnected = "connected"
    static let keyRegionName = "region_name"
    static let keyOnlineFriends = "online_friends"
    static let keyUnreadIm = "unread_im"
    static let keyVoiceActive = "voice_active"
    static let keyVoiceMuted = "voice_muted"
    static let keyPresenceStatus = "presence_status"

    enum Status: String, Equatable {
        case online
        case away
        case busy

        var badge: String {
            switch self {
            case .online: return "Online"
            case .away: return "Away"
            case .busy: return "Busy"
            }
        }
    }

    struct Snapshot: Equatable {
        var connected: Bool = false
        var regionName: String? = nil
        var onlineFriendsCount: Int = 0
        var unreadImCount: Int = 0
        var voiceActive: Bool = false
        var voiceMuted: Bool = false
        var presenceStatus: Status = .online

        static let offline = Snapshot()

        // Android's isAway: away OR busy while connected.
        var isAway: Bool {
            connected && (presenceStatus == .away || presenceStatus == .busy)
        }

        func normalized() -> Snapshot {
            if !connected { return .offline }
            var copy = self
            let trimmed = regionName?.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.regionName = (trimmed?.isEmpty == false) ? trimmed : nil
            copy.onlineFriendsCount = max(0, onlineFriendsCount)
            copy.unreadImCount = max(0, unreadImCount)
            copy.voiceMuted = voiceActive ? voiceMuted : false
            return copy
        }
    }

    /// Snapshot a system surface may render. A persisted
    /// snapshot from a dead process is stale, not live.
    static func effectiveSnapshot(_ snapshot: Snapshot, appRunning: Bool) -> Snapshot {
        appRunning ? snapshot.normalized() : .offline
    }

    static func isImmediatePriorityChange(previous: Snapshot, current: Snapshot) -> Bool {
        previous.connected != current.connected
            || previous.regionName != current.regionName
            || previous.voiceActive != current.voiceActive
            || previous.voiceMuted != current.voiceMuted
            || previous.presenceStatus != current.presenceStatus
            || current.unreadImCount > previous.unreadImCount
    }

    struct Throttler {
        let minIntervalMs: Int64
        private(set) var lastPublished: Snapshot? = nil
        private(set) var lastPublishedAtMs: Int64 = 0
        private(set) var pendingSnapshot: Snapshot? = nil

        init(minIntervalMs: Int64 = MacPresenceSurfaces518.defaultMinIntervalMs) {
            self.minIntervalMs = max(0, minIntervalMs)
        }

        var hasPending: Bool { pendingSnapshot != nil }

        mutating func submit(
            _ candidate: Snapshot,
            nowMs: Int64,
            forceImmediate: Bool = false
        ) -> Snapshot? {
            let normalized = candidate.normalized()
            if normalized == lastPublished {
                pendingSnapshot = nil
                return nil
            }
            let immediate = forceImmediate
                || lastPublished == nil
                || (lastPublished.map {
                    MacPresenceSurfaces518.isImmediatePriorityChange(
                        previous: $0, current: normalized)
                } ?? false)
                || (nowMs - lastPublishedAtMs) >= minIntervalMs
            if immediate {
                lastPublished = normalized
                lastPublishedAtMs = nowMs
                pendingSnapshot = nil
                return normalized
            }
            pendingSnapshot = normalized
            return nil
        }

        mutating func flushIfDue(nowMs: Int64, force: Bool = false) -> Snapshot? {
            guard let pending = pendingSnapshot else { return nil }
            if !force && (nowMs - lastPublishedAtMs) < minIntervalMs {
                return nil
            }
            pendingSnapshot = nil
            if pending == lastPublished { return nil }
            lastPublished = pending
            lastPublishedAtMs = nowMs
            return pending
        }

        mutating func reset() {
            lastPublished = nil
            lastPublishedAtMs = 0
            pendingSnapshot = nil
        }
    }

    struct Presentation: Equatable {
        var regionTitle: String
        var statusBadge: String
        var friendsSummary: String
        var unreadImBadge: String?
        var isConnected: Bool
        var isAway: Bool
        var isVoiceActive: Bool
        var isVoiceMuted: Bool
    }

    static func presentation(
        _ snapshot: Snapshot,
        appRunning: Bool = true,
        redactRegion: Bool = false
    ) -> Presentation {
        let normalized = effectiveSnapshot(snapshot, appRunning: appRunning)
        if !normalized.connected {
            return Presentation(
                regionTitle: "Offline",
                statusBadge: "Offline",
                friendsSummary: "—",
                unreadImBadge: nil,
                isConnected: false,
                isAway: false,
                isVoiceActive: false,
                isVoiceMuted: false
            )
        }
        let badge: String?
        if normalized.unreadImCount <= 0 {
            badge = nil
        } else if normalized.unreadImCount > unreadBadgeCap {
            badge = "99+"
        } else {
            badge = String(normalized.unreadImCount)
        }
        return Presentation(
            regionTitle: redactRegion ? "—" : (normalized.regionName ?? "—"),
            statusBadge: normalized.presenceStatus.badge,
            friendsSummary: normalized.onlineFriendsCount == 1
                ? "1 friend online"
                : "\(normalized.onlineFriendsCount) friends online",
            unreadImBadge: badge,
            isConnected: true,
            isAway: normalized.isAway,
            isVoiceActive: normalized.voiceActive,
            isVoiceMuted: normalized.voiceMuted
        )
    }

    enum Destination: String, Equatable, CaseIterable {
        case world
        case chat
        case people

        var wireValue: String { rawValue }
        var label: String {
            switch self {
            case .world: return "World"
            case .chat: return "Chat"
            case .people: return "People"
            }
        }

        static func fromWireValue(_ raw: String?) -> Destination? {
            guard let raw else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            return allCases.first { $0.wireValue == trimmed }
        }
    }

    enum WindowAction: Equatable {
        case openOrFocusExisting
    }

    /// Multi-window rule: a destination click focuses the
    /// existing window of that kind; it never duplicates.
    static func windowAction(for destination: Destination) -> WindowAction {
        _ = destination
        return .openOrFocusExisting
    }

    enum ControlState: Equatable {
        case unavailable
        case inactive
        case active
    }

    struct ControlModel: Equatable {
        var state: ControlState
        var label: String
        var subtitle: String
        var symbolName: String
        var isEnabled: Bool { state != .unavailable }
    }

    static func voiceControl(_ snapshot: Snapshot, appRunning: Bool = true) -> ControlModel {
        let normalized = effectiveSnapshot(snapshot, appRunning: appRunning)
        if !normalized.connected {
            return ControlModel(
                state: .unavailable, label: "Linkpoint Voice",
                subtitle: "Offline", symbolName: "mic.slash")
        }
        if !normalized.voiceActive {
            return ControlModel(
                state: .unavailable, label: "Linkpoint Voice",
                subtitle: "Voice off", symbolName: "mic.slash")
        }
        if normalized.voiceMuted {
            return ControlModel(
                state: .inactive, label: "Linkpoint Voice",
                subtitle: "Muted", symbolName: "mic.slash")
        }
        return ControlModel(
            state: .active, label: "Linkpoint Voice",
            subtitle: "Mic live", symbolName: "mic")
    }

    static func awayControl(_ snapshot: Snapshot, appRunning: Bool = true) -> ControlModel {
        let normalized = effectiveSnapshot(snapshot, appRunning: appRunning)
        if !normalized.connected {
            return ControlModel(
                state: .unavailable, label: "Linkpoint Away",
                subtitle: "Offline", symbolName: "moon")
        }
        switch normalized.presenceStatus {
        case .online:
            return ControlModel(
                state: .inactive, label: "Linkpoint Away",
                subtitle: "Online", symbolName: "moon")
        case .away:
            return ControlModel(
                state: .active, label: "Linkpoint Away",
                subtitle: "Away", symbolName: "moon.fill")
        case .busy:
            return ControlModel(
                state: .active, label: "Linkpoint Busy",
                subtitle: "Busy", symbolName: "moon.fill")
        }
    }

    static func nextAwayToggleStatus(_ current: Status) -> Status {
        switch current {
        case .online: return .away
        case .away: return .online
        case .busy: return .online
        }
    }

    /// Target mute state for a voice-control click, or
    /// nil when the control is unavailable (no-op).
    static func voiceToggleTargetMuted(
        _ snapshot: Snapshot,
        appRunning: Bool = true
    ) -> Bool? {
        let normalized = effectiveSnapshot(snapshot, appRunning: appRunning)
        guard normalized.connected && normalized.voiceActive else { return nil }
        return !normalized.voiceMuted
    }

    /// Target presence status for an away-control click,
    /// or nil when offline (no-op).
    static func awayToggleTarget(
        _ snapshot: Snapshot,
        appRunning: Bool = true
    ) -> Status? {
        let normalized = effectiveSnapshot(snapshot, appRunning: appRunning)
        guard normalized.connected else { return nil }
        return nextAwayToggleStatus(normalized.presenceStatus)
    }

    struct MenuBarModel: Equatable {
        var symbolName: String
        var badgeText: String?
        var accessibilityLabel: String
    }

    static func menuBarModel(
        _ snapshot: Snapshot,
        appRunning: Bool = true,
        redactRegion: Bool = false
    ) -> MenuBarModel {
        let model = presentation(
            snapshot, appRunning: appRunning, redactRegion: redactRegion)
        let symbol: String
        if !model.isConnected {
            symbol = "person.crop.circle.badge.xmark"
        } else if model.isAway {
            symbol = "moon.fill"
        } else {
            symbol = "person.crop.circle.badge.checkmark"
        }
        var label = "Linkpoint \(model.statusBadge)"
        if model.isConnected {
            label += ", \(model.regionTitle), \(model.friendsSummary)"
            if let badge = model.unreadImBadge {
                label += ", \(badge) unread IMs"
            }
        }
        return MenuBarModel(
            symbolName: symbol,
            badgeText: model.unreadImBadge,
            accessibilityLabel: label
        )
    }

    /// Push-only: reload system surfaces exactly when the
    /// throttler publishes, never on a timer.
    static func shouldReloadSystemSurfaces(published: Snapshot?) -> Bool {
        published != nil
    }
}

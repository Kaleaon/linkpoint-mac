import Foundation

// Mirror cycle 512 (macOS): Android PR #382 (merge
// fea8865c) background-notification consolidation,
// translated to macOS parameters. Android channels map
// to UNUserNotification category identifiers, the
// foreground gate becomes "a Linkpoint window is key"
// (multi-window: any key window, not a single activity),
// and deep links route to window/tab targets instead of
// an Android Intent. Pure policy only: no
// UserNotifications import, no live posting — wiring the
// UNUserNotificationCenter delegate is a follow-up.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.
//
// Credited prior work: cycle 426/434 notification
// centre + group notices, cycle 507 disconnect ordering.
// This slice adds only the #382 delta: per-entry-id
// group-chat tracking, group-notice observation with
// id dedupe, consistent Do-Not-Disturb guards, legacy
// channel retirement, showNotices deep-link routing,
// and Local Chat deep-link tab targeting.
//
// Android defects recorded, NOT copied:
//  (1) observeGroupChat clears lastIds on an empty
//      emission and retainAll drops departed groups, so
//      a group that empties/reappears re-notifies its
//      whole history. Here tombstone last-ids survive
//      empty emissions and group departure.
//  (2) observeGroupNotices clears seen ids on empty
//      and an empty first emission flips firstEmission,
//      so pre-existing notices then notify as new.
//      Here the baseline is taken on the first
//      non-empty emission and seen ids never clear.
//  (3) RETIRED_LEGACY_CHANNEL_IDS duplicates the
//      pre-existing LEGACY_CHANNEL_IDS verbatim. One
//      list here, and registration never deletes a
//      canonical id even if lists overlap later.
//  (4) Seen-notice set is unbounded on Android; here
//      it is FIFO-capped.

enum MacBackgroundNotification512 {

    // MARK: Channels (Android BackgroundNotificationChannel)

    enum Channel: String, CaseIterable, Equatable {
        case privateIm = "private_im"
        case groupChat = "group_chat"
        case localChat = "local_chat"
        case worldAlerts = "world_alerts"
    }

    /// Retired parallel-manager channel ids (PR #382).
    static let retiredLegacyChannelIds: [String] = [
        "localChat", "groupChat", "privateIM",
    ]

    struct RegistrationPlan: Equatable {
        var create: [String]
        var deleteLegacy: [String]
    }

    /// Create every canonical channel first, then delete
    /// retired legacy ids (never a canonical id, deduped,
    /// order preserved) — registerBackgroundChannels.
    static func registrationPlan(
        canonical: [String] = Channel.allCases.map(\.rawValue),
        legacy: [String] = retiredLegacyChannelIds
    ) -> RegistrationPlan {
        var seen = Set<String>()
        let create = canonical.filter { seen.insert($0).inserted }
        var deleted = Set<String>()
        let deleteLegacy = legacy.filter {
            !seen.contains($0) && deleted.insert($0).inserted
        }
        return RegistrationPlan(create: create,
                                deleteLegacy: deleteLegacy)
    }

    // MARK: Delivery gate (DND guards, PR #382)

    enum Kind: Equatable {
        case privateIm, groupChat, groupNotice
        case localChat, worldAlert

        var channel: Channel {
            switch self {
            case .privateIm: return .privateIm
            case .groupChat, .groupNotice: return .groupChat
            case .localChat: return .localChat
            case .worldAlert: return .worldAlerts
            }
        }
    }

    struct Gate: Equatable {
        /// Any Linkpoint window key (macOS foreground).
        var appActive: Bool
        var doNotDisturb: Bool
        var outgoing: Bool
        var notifyPrivateIm: Bool = true
        var notifyGroupChat: Bool = true
        var notifyLocalChat: Bool = true
    }

    enum Decision: Equatable {
        case deliver(channel: Channel, threadId: String)
        case suppress(reason: String)
    }

    /// Android order: foreground, then Do Not Disturb,
    /// then outgoing, then the per-kind preference.
    /// Group notices ride the group-chat channel and
    /// preference (onIncomingGroupNotice). World alerts
    /// already had the DND guard pre-#382 and have no
    /// outgoing/preference arm.
    static func decide(kind: Kind, gate: Gate,
                       threadId: String) -> Decision {
        if gate.appActive { return .suppress(reason: "foreground") }
        if gate.doNotDisturb {
            return .suppress(reason: "doNotDisturb")
        }
        if kind != .worldAlert && gate.outgoing {
            return .suppress(reason: "outgoing")
        }
        switch kind {
        case .privateIm where !gate.notifyPrivateIm:
            return .suppress(reason: "preference")
        case .groupChat, .groupNotice:
            if !gate.notifyGroupChat {
                return .suppress(reason: "preference")
            }
        case .localChat where !gate.notifyLocalChat:
            return .suppress(reason: "preference")
        default:
            break
        }
        return .deliver(channel: kind.channel, threadId: threadId)
    }

    // Thread identifiers (Android notification keys).
    static func privateImThread(_ id: UUID) -> String {
        "im:\(id.uuidString.lowercased())"
    }
    static func groupChatThread(_ id: UUID) -> String {
        "group:\(id.uuidString.lowercased())"
    }
    static func groupNoticeThread(_ id: UUID) -> String {
        "notice:\(id.uuidString.lowercased())"
    }

    // MARK: Group-chat fresh-entry tracking

    struct GroupEntry: Equatable {
        var id: Int64
        var outgoing: Bool = false
    }

    /// Per-group last-seen entry id (PR #382 replacing
    /// list-size seenCounts): the first emission is a
    /// silent baseline, a group first appearing after
    /// the baseline notifies from its first entry, and
    /// id comparison survives the 500-entry session cap
    /// evicting old entries (size stops growing there).
    struct GroupChatTracker: Equatable {
        private(set) var lastIdByGroup: [UUID: Int64] = [:]
        private(set) var baselineTaken = false

        /// Returns fresh entries per group, in list order.
        /// Empty emissions and departed groups keep their
        /// tombstone last-id (defect (1) repair).
        mutating func ingest(
            _ byGroup: [UUID: [GroupEntry]]
        ) -> [UUID: [GroupEntry]] {
            if !baselineTaken {
                baselineTaken = true
                for (gid, list) in byGroup {
                    if let maxId = list.map(\.id).max() {
                        lastIdByGroup[gid] = maxId
                    }
                }
                return [:]
            }
            var fresh: [UUID: [GroupEntry]] = [:]
            for (gid, list) in byGroup where !list.isEmpty {
                let lastId = lastIdByGroup[gid] ?? -1
                let new = list.filter { $0.id > lastId }
                if let maxId = list.map(\.id).max() {
                    lastIdByGroup[gid] = max(lastId, maxId)
                }
                if !new.isEmpty { fresh[gid] = new }
            }
            return fresh
        }
    }

    // MARK: Group-notice dedupe

    /// First non-empty emission is a silent baseline;
    /// later notices notify once per id. Seen ids are
    /// FIFO-capped and never cleared on empty
    /// (defects (2) and (4) repairs). Chat-log
    /// persistence stays outside this gate: Android
    /// keeps logging notices regardless of foreground
    /// or Do Not Disturb, and so does the macOS shell.
    struct GroupNoticeTracker: Equatable {
        static let seenCap = 1000
        private(set) var seenOrder: [UUID] = []
        private var seen: Set<UUID> = []
        private(set) var baselineTaken = false

        mutating func ingest(_ noticeIds: [UUID]) -> [UUID] {
            if noticeIds.isEmpty { return [] }
            if !baselineTaken {
                baselineTaken = true
                for id in noticeIds { remember(id) }
                return []
            }
            var fresh: [UUID] = []
            for id in noticeIds where !seen.contains(id) {
                remember(id)
                fresh.append(id)
            }
            return fresh
        }

        private mutating func remember(_ id: UUID) {
            guard seen.insert(id).inserted else { return }
            seenOrder.append(id)
            if seenOrder.count > Self.seenCap {
                let evicted = seenOrder.removeFirst()
                seen.remove(evicted)
            }
        }
    }

    // MARK: Deep-link routing

    enum Destination: String, Equatable {
        case privateIm = "PRIVATE_IM"
        case groupChat = "GROUP_CHAT"
        case localChat = "LOCAL_CHAT"
        case worldAlerts = "WORLD_ALERTS"
    }

    struct DeepLink: Equatable {
        var destination: Destination
        var targetId: UUID?
        var displayName: String?
        var showNotices: Bool = false
        var reconnect: Bool = false
    }

    /// showNotices/reconnect arrive as a Bool extra or
    /// the string "true" (case-insensitive); anything
    /// else is false (parseFromIntent, PR #382).
    static func parseFlag(bool: Bool?, string: String?) -> Bool {
        if let string {
            return string.lowercased() == "true"
        }
        return bool ?? false
    }

    enum Route: Equatable {
        case openPrivateIm(id: UUID, label: String)
        case openGroupChat(id: UUID, label: String,
                           showNotices: Bool)
        /// Local Chat sub-view: bump the nav sequence and
        /// select tab index 0 (chatTabTarget fix, #382).
        case openLocalChat(navSeq: Int, tabIndex: Int)
        case openChatTab
        case openWorldAlerts
    }

    /// applyNotificationDeepLink, with label fallbacks
    /// Resident / Group and missing-target -> chat tab.
    /// The caller clears the matching unread thread and
    /// brings the target window forward (macOS), which
    /// Android does via clearPrivateIm/clearGroupChat/
    /// clearLocalChat inside its callbacks.
    static func route(
        _ link: DeepLink,
        knownName: (UUID) -> String?,
        knownGroupName: (UUID) -> String?,
        currentNavSeq: Int
    ) -> Route {
        switch link.destination {
        case .privateIm:
            guard let id = link.targetId else {
                return .openChatTab
            }
            let label = nonBlank(link.displayName)
                ?? knownName(id) ?? "Resident"
            return .openPrivateIm(id: id, label: label)
        case .groupChat:
            guard let id = link.targetId else {
                return .openChatTab
            }
            let label = nonBlank(link.displayName)
                ?? knownGroupName(id) ?? "Group"
            return .openGroupChat(id: id, label: label,
                                  showNotices: link.showNotices)
        case .localChat:
            return .openLocalChat(navSeq: currentNavSeq + 1,
                                  tabIndex: 0)
        case .worldAlerts:
            return .openWorldAlerts
        }
    }

    private static func nonBlank(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(
            in: .whitespaces).isEmpty else { return nil }
        return s
    }
}

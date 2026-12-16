import Foundation
import LinkpointBase
import Observation

// Mirror cycle 648 (macOS) - G-647M-1 base friends feed
// attach: the c647 Friends window's adapter now has its
// session-side feeder, following the group-chat adapter
// precedent (attach/detach, 1s poll, synchronous `.value`
// snapshot, equality-suppressed ingest in the c647 core).
//
// Base surface (linkpoint-base 4fa5741c, read this cycle):
// `ViewerSession.friends: StateFlow<List<Friend>>`
// (ViewerSession.kt:134-135); `Friend(id: Uuid,
// name: String?, online: Boolean?, rightsGiven: Int,
// rightsHas: Int)` (model/Models.kt:41). Login seeds the
// list from the buddy list with name/online null, then
// requestNames + OnlineStatus fill them in - so null is
// a real, transient state, never rendered as fact:
//   * name nil/blank -> row withheld (counted as pending
//     name resolution), never a ghost or a UUID-as-name;
//   * online nil -> row shown with presence Unknown,
//     never faked Offline (c647 row gained isOnlineKnown).
// Rights bits are not surfaced here; no verb is sent.
//
// FIRST XCODE BUILD: confirm in the generated header the
// `friends` spelling, Kotlin List -> NSArray, Friend
// fields, Uuid `.description`, and Boolean? -> NSNumber?
// (read via boolValue below). No live ViewerSession
// exists in the shell yet, so nothing attaches this
// until the session cycle - until then the Friends
// window keeps its honest no-session state and this
// adapter holds no session, opens no circuit, and
// fabricates no friend. UNVERIFIED-ON-APPLE (no Xcode).

/// One base `Friend` as the mapper consumes it; vectors
/// drive the mapper with these, no framework needed.
struct MacFriends648FeedEntry: Equatable {
    let id: String
    var name: String?
    var online: Bool?
}

enum MacFriends648Mapper {
    struct Result: Equatable {
        var rows: [MacFriends647Row] = []
        /// Entries withheld pending name resolution.
        var pendingNameCount = 0
        /// Duplicate ids collapsed (last entry wins).
        var duplicateCount = 0
    }

    static func map(
        _ entries: [MacFriends648FeedEntry]
    ) -> Result {
        var result = Result()
        var byId: [String: MacFriends647Row] = [:]
        var order: [String] = []
        for entry in entries {
            let name = entry.name?.trimmingCharacters(
                in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else {
                result.pendingNameCount += 1
                continue
            }
            if byId[entry.id] != nil {
                result.duplicateCount += 1
            } else {
                order.append(entry.id)
            }
            byId[entry.id] = MacFriends647Row(
                id: entry.id,
                displayName: name,
                isOnline: entry.online ?? false,
                isOnlineKnown: entry.online != nil)
        }
        result.rows = order.compactMap { byId[$0] }
        return result
    }
}

/// Session-side feeder for the c647 Friends adapter.
/// The session cycle calls attach once a live
/// ViewerSession exists; Log Out / account switch calls
/// detach, which stops polling and clears the window
/// so no previous account's friends leak across.
@Observable
@MainActor
final class MacFriends648SessionAdapter {
    private(set) var isSessionAttached = false
    private(set) var pendingNameCount = 0

    @ObservationIgnored
    private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored
    private weak var friends: MacFriends647Adapter?
    @ObservationIgnored private var selfName: String?
    @ObservationIgnored private var pollTimer: Timer?

    func attach(
        session: LinkpointBase.ViewerSession,
        selfName: String?,
        into friends: MacFriends647Adapter
    ) {
        self.session = session
        self.selfName = selfName
        self.friends = friends
        isSessionAttached = true
        startPolling()
        refreshFromCore()
    }

    func detach() {
        stopPolling()
        session = nil
        selfName = nil
        if isSessionAttached { isSessionAttached = false }
        if pendingNameCount != 0 { pendingNameCount = 0 }
        friends?.reset()
        friends = nil
    }

    /// Alias matching the other adapters' Log Out spelling.
    func resetOnDisconnected() {
        detach()
    }

    private func startPolling() {
        guard pollTimer == nil, session != nil else { return }
        pollTimer = Timer.scheduledTimer(
            withTimeInterval: 1.0, repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshFromCore() }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    /// One synchronous snapshot of base `friends`, mapped
    /// and ingested; the c647 core suppresses identical
    /// snapshots, so a steady list never churns the window.
    func refreshFromCore() {
        guard let session, let friends else { return }
        let raw = (session.friends.value as? NSArray) ?? []
        var entries: [MacFriends648FeedEntry] = []
        entries.reserveCapacity(raw.count)
        for item in raw {
            guard let friend = item as? LinkpointBase.Friend
            else { continue }
            entries.append(MacFriends648FeedEntry(
                id: friend.id.description,
                name: friend.name,
                online: (friend.online as? NSNumber)?.boolValue))
        }
        let mapped = MacFriends648Mapper.map(entries)
        if pendingNameCount != mapped.pendingNameCount {
            pendingNameCount = mapped.pendingNameCount
        }
        friends.ingest(selfName: selfName, rows: mapped.rows)
    }
}

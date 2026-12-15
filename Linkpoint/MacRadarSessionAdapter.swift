import Observation
import Foundation

// MARK: - Radar session adapter (mirror cycle 184, Android c1c850b5)
//
// The session-adapter wiring of the cycle-184 Radar chunk:
// the per-session adapter the docked local-chat composer, the
// minimap window, the menu bar, and the radar status strip
// read. It owns the session's teleport history
// (`MacTeleportHistoryState`) and Auto-Pilot state
// (`MacAutoPilotState`), gates the Back / Forward / Stop
// actions, and carries the seams the session cycle fills in
// once a live `ViewerSession` exists. It invents no live value:
// until the core flows are pinned, every outbound action is
// an explicit `MacRadarOutbound` value the session cycle sends,
// and unrecognised/missing maps to unknown (nil), never to a
// fabricated phase.
//
// macOS parameters: keyboard-first, menu-bar / window surface,
// resizable multi-window desktop UI — the adapter is
// per-SESSION, not per-window (one teleport history and one
// Auto-Pilot shared by every world-view window of that
// session, the same rule as the teleport adapter). Back /
// Forward are History-menu items (⌘[ / ⌘], the standard macOS
// history shortcuts) plus toolbar buttons; the composer
// submits on Return; radar clicks are mouse clicks (see
// `MacRadarMap`). No iOS code, no touch assumptions.
//
// Wiring map (Android → macOS):
// - `WorldChatBar` + `ChatScreen` local-chat composers → the
//   docked local-chat composer (`DockedLocalChatView`): typed
//   text goes through `MacSlashCommandParser.parse`, and the
//   resulting `MacSlashDispatch` is handed to
//   `dispatch(_:)` here.
// - `Root.kt` Back/Forward icon buttons → History-menu items
//   + toolbar buttons, enabled from `canGoBack` /
//   `canGoForward`.
// - `PeopleScreens.kt` radar tap gestures → minimap-window
//   mouse clicks via `MacRadarMap.resolveTap`.
// - `PeopleScreens.kt` friend rows (remove / rights /
//   teleport-request) → the Friends panel actions here.
// - `MapScreen.kt` tile taps → minimap-window tile clicks:
//   centre tile teleports in-region, other tiles teleport
//   cross-region by region handle.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the History-menu item
// titles and ⌘[ / ⌘] shortcuts, the toolbar button shapes,
// and the session-cycle feed points below
// (`performOutbound`, the named-region / landmark launch).
// The history, Auto-Pilot, parser, wire, and map units are
// Foundation-only and vector-verified (cycle 184, R63).

/// The five known follow-ups from the s474 audit §4 —
// recorded here and in `docs/RADAR-PARITY-MACOS.md`, NOT
// fixed silently in this cycle.
enum MacRadarFollowUp: String, CaseIterable {
    /// Landmark synthetic item never reconciled:
    /// `UpdateCreateInventoryItem` Low 267 has a constant but
    /// no decoder, so the phantom id stands until an inventory
    /// refresh.
    case landmarkSyntheticItemNeverReconciled = "F184-1"
    /// `teleportToAvatar` coarse branch: tz =
    /// max(coarseZ, myZ) — a flying user teleports above the
    /// target, then falls.
    case teleportToAvatarCoarseAltitude = "F184-2"
    /// Back/Forward mutate history before the attempt; a failed
    /// attempt still consumes the step.
    case historyMutatedBeforeAttempt = "F184-3"
    /// Auto-Pilot has no stall/timeout: an unreachable target
    /// is walked toward forever.
    case autoPilotNoStallTimeout = "F184-4"
    /// `/follow` / `/lookat` with no name match silently do
    /// nothing (input cleared) — surface a "Resident not
    /// nearby" notice.
    case followLookAtSilentNoMatch = "F184-5"
}

/// One outbound action the session cycle must perform for the
/// Radar chunk. The adapter computes the action; the cycle
/// sends the packet / drives the session. Nothing here touches
/// a socket.
enum MacRadarOutbound: Equatable {
    /// Send a chat message (`ChatFromViewer`).
    case sendChat(message: String, chatType: Int, channel: Int)
    /// Local system line (cycle 433: safe slash-teleport notice).
    case systemMessage(text: String)
    /// Same-region jump (`TeleportLocationRequest`).
    case teleportLocal(x: Float, y: Float, z: Float)
    /// Cross-region teleport by region name (async lookup).
    case teleportDestination(regionName: String, x: Float, y: Float, z: Float)
    /// Teleport home (`TeleportHome`).
    case teleportHome
    /// Set Home (`SetStartLocationRequest`, Low 324).
    case setHomeHere
    /// Create a Landmark (`CreateInventoryItem`, Low 305).
    case createLandmarkHere(name: String?)
    /// Stop Auto-Pilot and halt movement.
    case stopAutoPilot(reason: String?)
    /// Walk-to destination (Auto-Pilot WalkingTo).
    case walkTo(label: String, x: Float, y: Float, z: Float)
    /// Resolve a `/follow <query>` against the nearby list
    /// (first name containing the query, case-insensitive);
    /// the cycle then calls `startFollow`. No match is silent
    /// (F184-5).
    case followQuery(query: String)
    /// Resolve a `/lookat <query>` against the nearby list;
    /// the cycle then points the camera at the match. No match
    /// is silent (F184-5).
    case lookAtQuery(query: String)
    /// Follow a resident (Auto-Pilot Following).
    case followResident(id: UUID, name: String?)
    /// Point the camera at a resident.
    case lookAtResident(id: UUID, name: String?, scenePosition: (x: Float, y: Float, z: Float)?)
    /// Teleport to a nearby avatar (1.5 m offset, see
    /// `MacRadarMap.teleportToAvatarDestination`).
    case teleportToAvatar(id: UUID)
    /// Ask a resident for a teleport (`IM_TELEPORT_REQUEST`,
    /// dialog 26, fresh session UUID).
    case requestTeleport(id: UUID, message: String)
    /// Send a teleport lure to a resident who asked
    /// (`offerTeleport`).
    case offerTeleport(id: UUID, message: String)
    /// Remove a friend (`TerminateFriendship`, Low 300).
    case removeFriend(id: UUID)
    /// Grant rights (`GrantUserRights`, Low 320, mask clamped
    /// to 1|2|4).
    case grantFriendRights(id: UUID, rightsMask: Int)
    /// Teleport by region handle (`TeleportLocationRequest`
    /// with the handle from `MacRadarMap.regionHandleForGrid`).
    case teleportByRegionHandle(handle: Int64, x: Float, y: Float, z: Float, label: String)
}

/// An incoming teleport request — Android
/// `PendingOffer.TeleportRequest` (`Models.kt`): another
/// resident asks us to send them a teleport offer
/// (`IM_TELEPORT_REQUEST`, dialog 26).
struct MacTeleportRequestOffer: Equatable {
    var id: UUID
    var fromName: String
    var text: String
    var fromId: UUID
}

/// The Radar session adapter: session-scoped teleport history
/// + Auto-Pilot state + pending teleport-request offers, with
/// the dispatch the composers, menu, and minimap window call.
/// The session cycle observes `history` / `autoPilot` /
/// `teleportRequests` and performs each `MacRadarOutbound`.
/// Observable (mirror cycle 357, D-C357-8): the root
/// dispatcher owns the first adapter instance and its
/// radar screen reads history / Auto-Pilot live.
@Observable
final class MacRadarSessionAdapter {
    /// Session teleport history (Back / Forward stacks).
    private(set) var history = MacTeleportHistoryState()
    /// Session Auto-Pilot state.
    private(set) var autoPilot = MacAutoPilotState.idle
    /// Pending incoming teleport requests (dialog 26).
    private(set) var teleportRequests: [MacTeleportRequestOffer] = []
    /// Stop distance for walk-to (m), clamped 0.8...10.
    @ObservationIgnored private(set) var walkStopDistance: Float = 2.0
    /// Stop distance for follow (m), clamped 1...10.
    @ObservationIgnored private(set) var followStopDistance: Float = 2.5

    /// History-menu Back item: enabled exactly when the back
    /// stack is non-empty — Android `Root.kt` enables the
    /// Back button from `teleportHistory.canGoBack`.
    var canGoBack: Bool { history.canGoBack }
    /// History-menu Forward item: enabled exactly when the
    /// forward stack is non-empty.
    var canGoForward: Bool { history.canGoForward }

    /// Record a departure (a teleport the session itself
    /// started). Called by the session cycle before every
    /// outbound teleport — never by the Back / Forward
    /// navigation, which passes `recordHistory = false`.
    func recordDeparture(current: MacTeleportHistoryEntry?) {
        let next = MacTeleportHistory.recordDeparture(history, current: current)
        if next != history { history = next }
    }

    /// History-menu Back: pop the back stack, push the current
    /// location onto the forward stack, and return the entry to
    /// teleport to. The stacks mutate BEFORE the attempt
    /// (F184-3); the caller teleports with
    /// `recordHistory = false`.
    func navigateBack(current: MacTeleportHistoryEntry?) -> MacTeleportHistoryEntry? {
        let (next, target) = MacTeleportHistory.navigateBack(history, current: current)
        if next != history { history = next }
        return target
    }

    /// History-menu Forward: symmetric with `navigateBack`.
    func navigateForward(current: MacTeleportHistoryEntry?) -> MacTeleportHistoryEntry? {
        let (next, target) = MacTeleportHistory.navigateForward(history, current: current)
        if next != history { history = next }
        return target
    }

    /// Reset history + Auto-Pilot on logout — Android
    /// `ViewerSession.logout` clears both and zeroes the
    /// control flags.
    func resetOnLogout() {
        if history != MacTeleportHistoryState() {
            history = MacTeleportHistoryState()
        }
        if autoPilot != .idle { autoPilot = .idle }
        if !teleportRequests.isEmpty { teleportRequests = [] }
    }

    /// Start following a resident — Android `startFollowAvatar`:
    /// refuses self-follow and unknown residents; resolves the
    /// display name (given name, else the names cache, else
    /// the coarse name, else "Resident").
    func startFollow(
        targetId: UUID,
        selfId: UUID?,
        targetName: String?,
        knownName: String?,
        coarseName: String?,
        targetKnown: Bool,
        distanceMeters: Float
    ) -> MacRadarOutbound? {
        if let selfId, targetId == selfId { return nil }
        if !targetKnown { return nil }
        let resolvedName: String
        if let targetName, !targetName.isEmpty, targetName != "—" {
            resolvedName = targetName
        } else if let knownName {
            resolvedName = knownName
        } else if let coarseName {
            resolvedName = coarseName
        } else {
            resolvedName = "Resident"
        }
        followStopDistance = MacAutoPilot.clampedFollowStopDistance(followStopDistance)
        let next = MacAutoPilotState.following(targetId: targetId, targetName: resolvedName, distanceMeters: distanceMeters)
        if autoPilot != next { autoPilot = next }
        return .followResident(id: targetId, name: resolvedName)
    }

    /// Start an Auto-Pilot walk-to — Android
    /// `startAutoPilotTo`: clamps the destination to the region
    /// (0...256, z 0...4096) and the stop distance to 0.8...10.
    func startWalkTo(
        x: Float,
        y: Float,
        z: Float?,
        label: String?,
        myPosition: (x: Float, y: Float, z: Float)
    ) -> MacRadarOutbound {
        let tx = min(max(x, 0), 256)
        let ty = min(max(y, 0), 256)
        let tz = min(max(z ?? myPosition.z, 0), 4096)
        let dx = tx - myPosition.x
        let dy = ty - myPosition.y
        let dz = tz - myPosition.z
        let dist = Float((Double(dx * dx) + Double(dy * dy) + Double(dz * dz)).squareRoot())
        let destLabel = (label?.isEmpty == false) ? label! : "(\(Int(tx)), \(Int(ty)))"
        walkStopDistance = MacAutoPilot.clampedWalkStopDistance(walkStopDistance)
        let next = MacAutoPilotState.walkingTo(
            label: destLabel, targetX: tx, targetY: ty, targetZ: tz,
            distanceMeters: dist)
        if autoPilot != next { autoPilot = next }
        return .walkTo(label: destLabel, x: tx, y: ty, z: tz)
    }

    /// Cancel any active Auto-Pilot walk-to or Follow and halt
    /// movement — Android `stopAutoPilot`. A no-op when idle.
    /// The session cycle sends the halt (`setMovement(0,0,0)`)
    /// only when connected; the `stopAutoPilot` outbound
    /// carries the reason for the system line.
    func stopAutoPilot(reason: String?) -> MacRadarOutbound? {
        if autoPilot == .idle { return nil }
        autoPilot = .idle
        return .stopAutoPilot(reason: reason)
    }

    /// Dispatch one parsed slash action — Android
    /// `dispatchChatOrSlashCommand`. Returns the outbound the
    /// session cycle must perform, or `nil` when nothing is
    /// dispatched (not connected, no async scope + foreign
    /// region, or a silent no-match — F184-5).
    func dispatch(
        _ action: MacSlashCommandAction,
        connected: Bool,
        currentRegionZ: Float?,
        currentRegionName: String?,
        hasAsyncScope: Bool
    ) -> MacRadarOutbound? {
        if !connected { return nil }
        // Cycle 433 (PR74): no async scope + foreign region is no
        // longer silent — surface the exact could-not-start notice.
        if case let .teleportDestination(regionName, _, _, _) = action,
           !hasAsyncScope,
           currentRegionName?.compare(regionName, options: .caseInsensitive) != .orderedSame {
            return .systemMessage(
                text: MacWorldMap433.teleportCouldNotStartNotice(regionName: regionName))
        }
        guard let dispatched = MacSlashCommandParser.dispatch(
            for: action,
            currentRegionZ: currentRegionZ,
            currentRegionName: currentRegionName,
            hasAsyncScope: hasAsyncScope) else { return nil }
        switch dispatched {
        case let .sendChat(message, chatType, channel):
            return .sendChat(message: message, chatType: chatType, channel: channel)
        case let .teleportLocal(x, y, z):
            return .teleportLocal(x: x, y: y, z: z)
        case let .teleportDestination(regionName, x, y, z):
            return .teleportDestination(regionName: regionName, x: x, y: y, z: z)
        case .teleportHome:
            return .teleportHome
        case .setHomeHere:
            return .setHomeHere
        case let .createLandmarkHere(name):
            return .createLandmarkHere(name: name)
        case .stopAutoPilot:
            return stopAutoPilot(reason: "Auto-Pilot stopped")
        case let .followResident(query):
            // The session cycle resolves the query against the
            // nearby list first (first name containing the
            // query, case-insensitive) and comes back through
            // `startFollow`. The adapter holds no nearby list
            // and never fabricates an id. A nil resolution
            // means "no match" — silent (F184-5).
            return .followQuery(query: query)
        case let .lookAtResident(query):
            return .lookAtQuery(query: query)
        }
    }

    /// Surface an incoming teleport request — Android
    /// `Incoming.ImprovedInstantMessage` dialog-26 branch: the
    /// offer id reuses the IM session id when non-zero, else a
    /// fresh UUID; duplicates by id are ignored.
    func receiveTeleportRequest(id: UUID, fromName: String, text: String, fromId: UUID) {
        let offer = MacTeleportRequestOffer(id: id, fromName: fromName, text: text, fromId: fromId)
        if !teleportRequests.contains(where: { $0.id == offer.id }) {
            teleportRequests.append(offer)
        }
    }

    /// Accept a teleport request: send the requester a lure —
    /// Android `acceptOffer` on `PendingOffer.TeleportRequest`
    /// calls `offerTeleport(fromId, ...)`.
    func acceptTeleportRequest(_ offer: MacTeleportRequestOffer) -> MacRadarOutbound {
        if teleportRequests.contains(where: { $0.id == offer.id }) {
            teleportRequests.removeAll(where: { $0.id == offer.id })
        }
        return .offerTeleport(id: offer.fromId, message: "Here is a teleport to my location")
    }

    /// Decline a teleport request: NO packet is sent (a refusal
    /// needs none — Android `declineOffer` on
    /// `PendingOffer.TeleportRequest` is a no-op); the offer is
    /// just dropped from the banner.
    func declineTeleportRequest(_ offer: MacTeleportRequestOffer) {
        if teleportRequests.contains(where: { $0.id == offer.id }) {
            teleportRequests.removeAll(where: { $0.id == offer.id })
        }
    }

    /// Ask a resident for a teleport — Android
    /// `requestTeleport`: refuses self-requests; sends IM
    /// dialog 26 with a fresh session UUID.
    func requestTeleport(toId: UUID, selfId: UUID?, message: String = "Could you send me a teleport?") -> MacRadarOutbound? {
        if let selfId, toId == selfId { return nil }
        return .requestTeleport(id: toId, message: message.trimmingCharacters(in: .whitespaces))
    }

    /// Remove a friend — Android `removeFriend`: sends
    /// `TerminateFriendship` (Low 300) and drops the friend
    /// optimistically.
    func removeFriend(id: UUID) -> MacRadarOutbound {
        .removeFriend(id: id)
    }

    /// Grant friend rights — Android `grantFriendRights`: the
    /// mask is clamped to 1|2|4 before sending (`GrantUserRights`,
    /// Low 320); the local copy updates optimistically.
    func grantFriendRights(id: UUID, rightsMask: Int) -> MacRadarOutbound {
        .grantFriendRights(id: id, rightsMask: MacFriendRights.clamped(rightsMask))
    }
}

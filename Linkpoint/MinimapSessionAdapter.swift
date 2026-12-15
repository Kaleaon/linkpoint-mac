import Foundation
import Observation
import SwiftUI

// MARK: - Minimap session adapter (U-79, mirror cycle 44)
//
// The per-session adapter the minimap window, the session
// window, the Window menu, and the text-mode MARKERS section
// read. It owns the waypoint store, the zoom, and the derived
// marker snapshot; it publishes exactly what the last feed
// held, and unrecognised/missing maps to unknown (nil /
// "Not connected"), never to a fabricated position.
//
// macOS parameters: per-SESSION, not per-window (one minimap
// shared by every world-view window of that session, the same
// rule as the teleport adapter). Keyboard-first, menu-bar /
// window surface, resizable multi-window desktop UI. No iOS
// code, no touch assumptions.
//
// Feeds (all seams until the session cycle attaches the live
// `ViewerSession` — the shell has no live session yet, and no
// `ViewerSession.connect` in the shell):
// - Self position + region: position on the decoupled
//   agentPosition channel (mirror cycle 465, Android
//   PR #119 — RegionInfo is static metadata only, name /
//   handle via `lp_region_json`). Null position → the self
//   marker is omitted, never `128, 128, 26` by default (map
//   spec §3 rule).
// - Nearby avatars: `_nearby` via `lp_nearby_json`
//   (`NearbyAvatar` — x/y/z ints, z already ×4 to metres,
//   sorted by distance). The adapter consumes
//   `avatarRootPosition(id)`'s result — the `_nearby`-backed
//   helper (`ViewerSession.kt:2654`, PRIVATE) — never
//   re-derives a root position.
// - Region tile: `MapTiles.tileUrl(x, y)` — SL grids only.
//   The macOS shell has no tile fetch yet (no MAP tab
//   surface owns it), so the view always draws the vector
//   fallback in M2 and the status line says so; the tile
//   fetch lands with the MAP tab (G-U79-8).
// - Own waypoint: the U-75 getter `lp_ping_json`'s `waypoint`
//   field — one owner per key (audit C10). The minimap reads
//   it when U-75 lands; until then the waypoint lives in this
//   adapter's store only, and no second waypoint getter is
//   minted (§12).
// - Live pings: `lp_ping_json`'s `pings` array (U-75 §8) —
//   transient slots, expiry from `expires_at_ms` on the 1 s
//   poll. No U-75 ping surface exists in the macOS shell yet,
//   so the feed's ping list is empty until U-75 lands; the
//   adapter never invents a pin.
// - Party members: the U-78 party snapshot (U-78 §12 shape) —
//   positions joined on member id from `_nearby`, never a
//   second feed (§8). No U-78 party surface exists in the
//   macOS shell yet, so the feed's party list is empty until
//   U-78 lands; the adapter never locates a member from the
//   nearby feed without SEE_ON_MAP + online (§8).
//
// Refresh (spec §4.7): re-read on `LP_EVENT_NEARBY` (kind 3)
// + `LP_EVENT_REGION` (kind 7) + `LP_EVENT_PING` (U-75) and
// on the 1 s poll (`refreshTick`, called by the view's timer
// while attached — ping expiry, waypoint arrival, edge-clamp
// labels are all derived from the stored feed, no 1 Hz event
// flood). No new event kind is proposed for the minimap.
//
// What is NOT wired (the spec's gates, honoured):
// - ROTATE: `rotateEnabled == false`, always. The toggle is
//   shown disabled with the honest line `Rotate arrives with
//   the 3D view — no heading source yet.` (D-U79-4). The
//   heading source is the M3 claim item (`bodyYawRadians`
//   :5132, compass convention unverified).
// - TELEPORT TO WAYPOINT: the row never offers TELEPORT
//   (D-U79-8). The button does not exist in the view until
//   the direct-handle verb lands (G-U79-9); the adapter
//   carries no teleport call and never synthesises one from
//   `teleport(regionName, …)` (D-U79-S6).
// - Self arrow + FOV wedge: the wedge geometry + drawing landed
//   in mirror cycle 141 (pass 2) with a camera-yaw provider seam
//   on this adapter; the wedge draws only when the provider
//   yields a yaw, and the macOS shell has no 3D view yet, so the
//   provider is nil until the 3D view lands (O141-1) and no wedge
//   is drawn meanwhile — never invented. D-U79-5 retires
//   halfway: the self arrow is still M3 (no arrow is drawn).
// - Beacon column: M3 (§6.7) — no 3D view, no beacon.
// - Muted-avatar dots: render normally in M2; the setting
//   row shows the honest line `Muted-avatar dots arrive with
//   the U-79 core.` (spec §11). U-67 (mute surface) is still
//   IN PROGRESS, so until it lands the shell cannot know
//   muted state (G-U79-14) and a muted avatar's dot renders
//   normally — recorded, not faked.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the framework module name
// and the session-cycle feed points below (`refresh(feed:)`,
// the named-region / chat-link launch). The store and the
// geometry are Foundation-only and vector-verified.

/// One nearby avatar, as the session cycle feeds it from
/// `lp_nearby_json` — the `NearbyAvatar` shape
/// (`model/Models.kt:80`) plus the friend / party flags the
/// minimap's kind rules need. Positions are region-local
/// metres (x/y/z ints from the wire, z already ×4).
struct MacMinimapNearbyAvatar: Equatable {
    var id: String
    var name: String?
    var x: Double
    var y: Double
    var z: Double
    var isFriend: Bool
    /// A party member who is also a friend shows the party
    /// shape, not the friend shape — one marker per avatar,
    /// the party kind wins (§5.4).
    var isPartyMember: Bool
    var isPartyLeader: Bool
    /// `Friend.rightsHas`: the party-located rule (§8) is
    /// `rightsHas 3 → located, 1/2/0 → hidden` — SEE_ON_MAP
    /// (bit 2) needs the online bit (bit 1) with it.
    var rightsHas: Int
}

/// One live ping pin, as the session cycle feeds it from
/// `lp_ping_json`'s `pings` array (U-75 §8). A person-ping
/// is a position snapshot, never a live track — the pin
/// stays where the ping was sent even if the sender moves.
struct MacMinimapPingPin: Equatable {
    var id: String
    var senderName: String
    /// The U-75 §2.1 type word (`GOING`, `DEFENDING`, …).
    var typeWord: String
    var x: Double
    var y: Double
    var z: Double
    /// Wall-clock expiry, milliseconds since the Unix epoch —
    /// compared against `Date()` on the 1 s poll.
    var expiresAtUnixMs: Double
}

/// The minimap's whole input, as the session cycle feeds it.
/// Every field is optional-or-empty by design: an unattached
/// adapter feeds nothing and the view says "Not connected".
struct MacMinimapFeed: Equatable {
    var selfPosition: (x: Double, y: Double, z: Double)?
    var regionName: String?
    var regionHandle: Int64?
    /// True when the current region's tile image is available
    /// (SL grids only). False on OpenSim and until the MAP tab
    /// lands the tile fetch — the view draws the vector
    /// fallback either way in M2.
    var tileAvailable: Bool = false
    var nearby: [MacMinimapNearbyAvatar] = []
    var pings: [MacMinimapPingPin] = []
    /// Party members with NO position (off-region, or no
    /// SEE_ON_MAP + online): they show as "in party,
    /// elsewhere" rows, never a dot (§8). Names only — no
    /// position is ever carried for them.
    var partyElsewhereNames: [String] = []

    static func == (lhs: MacMinimapFeed, rhs: MacMinimapFeed) -> Bool {
        lhs.selfPosition?.x == rhs.selfPosition?.x
            && lhs.selfPosition?.y == rhs.selfPosition?.y
            && lhs.selfPosition?.z == rhs.selfPosition?.z
            && lhs.regionName == rhs.regionName
            && lhs.regionHandle == rhs.regionHandle
            && lhs.tileAvailable == rhs.tileAvailable
            && lhs.nearby == rhs.nearby
            && lhs.pings == rhs.pings
            && lhs.partyElsewhereNames == rhs.partyElsewhereNames
    }
}

/// What setting a waypoint from a map tap did. The minimap
/// shows only the current region, so a tap can never set a
/// cross-region waypoint — a tap without a self position or
/// a region sets nothing and says why.
enum MacMapTapResult: Equatable {
    case set(MacWaypoint)
    case noSelfPosition
    case noRegion
}

/// The per-session minimap adapter.
@Observable
final class MacMinimapSessionAdapter {

    /// The ROTATE toggle's honest line (spec §4.3, D-U79-4).
    static let rotateHonestLine = "Rotate arrives with the 3D view — no heading source yet."

    /// The muted-avatar dots honest line (spec §11).
    static let mutedDotHonestLine = "Muted-avatar dots arrive with the U-79 core."

    /// The 1 s poll interval (spec §4.7).
    static let pollIntervalSeconds: TimeInterval = 1.0

    @ObservationIgnored private let waypointStore = MacWaypointStore()

    /// The account the waypoint file belongs to, or nil when
    /// signed out. Set by the app on login change; a new
    /// account loads that account's saved waypoint, a logout
    /// clears back to none so another account's waypoint never
    /// leaks into the window.
    private(set) var account: String?

    private(set) var isConnected: Bool = false
    /// The self position from the last feed, or nil before one
    /// arrives — the view places markers as offsets from it.
    private(set) var selfPosition: (x: Double, y: Double, z: Double)?
    private(set) var markers: [MacMinimapMarker] = []
    private(set) var zoom: MacMinimapZoom = .medium
    /// Range rings on/off (pass 2, mirror cycle 141): the pc's
    /// RINGS toggle, as adapter state — default ON, the rings
    /// draw around SELF whenever the map draws.
    private(set) var showRangeRings: Bool = true
    /// Camera heading provider (pass 2, mirror cycle 141): the
    /// orbit camera's yaw in radians, or nil when no 3D view
    /// exists — the wedge is simply not drawn then, never
    /// invented. The 3D view wires this when it lands (O141-1).
    var cameraYawProvider: (() -> Double?)?

    /// The camera's bearing on the north-up minimap, or nil
    /// when no camera yaw is available (no wedge is drawn).
    var cameraBearing: Double? {
        cameraYawProvider?().map {
            MinimapGeometry.cameraBearingDegrees(yawRadians: $0)
        }
    }
    /// The cross-region waypoint's region bearing, when the
    /// waypoint is in another region (§6.3) — the minimap
    /// draws the bearing line from the self marker to the edge
    /// circle in this direction. Nil for a same-region
    /// waypoint (the flag + bearing line come from the
    /// waypoint marker itself).
    private(set) var waypointRegionBearing: Double?
    /// Party members with no position, for the Elsewhere rows
    /// (§8). Names only, never a dot.
    private(set) var partyElsewhereNames: [String] = []

    private var lastFeed: MacMinimapFeed?

    /// Decoupled position channel (mirror cycle 465):
    /// walking updates position only, never region
    /// metadata; the minimap/autopilot HUD is a scoped
    /// position reader, metadata readers key on
    /// (handle, name) only.
    let agentPositionChannel = MacAgentPositionChannel465()

    var waypoint: MacWaypoint? { waypointStore.waypoint }
    var hasWaypoint: Bool { waypointStore.hasWaypoint }

    /// The current region's name, or nil before the first feed
    /// (mirror cycle 81 — the map grid's centre label reads it).
    var regionName: String? { lastFeed?.regionName }
    /// The current region's handle, or nil before the first feed
    /// (the map grid's coordinates derive from it via
    /// `MinimapGeometry.gridCoords`).
    var regionHandle: Int64? { lastFeed?.regionHandle }

    /// The radar spatial summary for the nearby feed — Android
    /// `RadarAccessibility.summarizeRadar` (PR #7), translated:
    /// "Region radar: <N> avatars nearby, nearest <M> meters
    /// <compass>". Read live by the minimap view and the
    /// text-mode MARKERS section; empty (0 avatars) while
    /// disconnected, so the views only show it when connected.
    var radarSummary: String {
        MacRadarAccessibility.summarizeRadar(
            nearby: lastFeed?.nearby ?? [],
            selfPosition: lastFeed?.selfPosition)
    }

    /// The nearby avatars from the last feed, or empty before
    /// one arrives — the radar screen's dot layer + tap
    /// hit-test read it (mirror cycle 357, D-C357-7); same
    /// `lastFeed` pattern as `regionName` / `radarSummary`.
    var nearbyAvatars: [MacMinimapNearbyAvatar] { lastFeed?.nearby ?? [] }

    /// ROTATE is M3-gated (no verified heading source) —
    /// always false in M2.
    var rotateEnabled: Bool { false }

    /// The minimap status line (spec §2): real text only —
    /// `live minimap · span 128 m · north-up` when live;
    /// `vector grid — no map tiles on this grid` on OpenSim;
    /// never a mock count.
    var statusLine: String {
        guard isConnected else { return "Not connected" }
        var line = "live minimap · span \(Int(zoom.spanMeters)) m · north-up"
        if let feed = lastFeed, !feed.tileAvailable {
            line += " · vector grid — no map tiles on this grid"
        }
        return line
    }

    /// The WAYPOINT row text, or the empty state (spec T8).
    var waypointRowText: String {
        guard let waypoint = waypointStore.waypoint else {
            return MacWaypointStore.emptyStateText
        }
        return waypoint.rowText(
            selfPosition: lastFeed?.selfPosition,
            currentHandle: lastFeed?.regionHandle)
    }

    /// The text-mode MARKERS rows (spec §10): the waypoint
    /// row, then one row per marker, then the Elsewhere rows.
    /// Empty while disconnected — the section shows the honest
    /// `Not connected` line instead.
    var markerRows: [String] {
        guard isConnected, let selfPosition = lastFeed?.selfPosition else { return [] }
        var rows: [String] = []
        if waypointStore.hasWaypoint {
            rows.append(waypointRowText)
        }
        for marker in markers {
            rows.append(marker.textRow(selfPosition: selfPosition))
        }
        for name in partyElsewhereNames {
            rows.append("\(name) — in party, elsewhere · PARTY")
        }
        return rows
    }

    // MARK: - Account

    /// Point the adapter at an account (called when the login
    /// changes): loads that account's saved waypoint from its
    /// per-account file, or none. A logout (nil) clears the
    /// live markers; the saved waypoint stays in its file and
    /// reloads on the next login.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        markers = []
        selfPosition = nil
        agentPositionChannel.resetForTeardown()
        lastFeed = nil
        isConnected = false
        partyElsewhereNames = []
        waypointRegionBearing = nil
        waypointStore.clear()
        if let account, let saved = MacWaypointFile.load(for: account) {
            waypointStore.set(saved)
        }
    }

    /// Drop the live feed on disconnect (called from Log Out):
    /// the markers clear, the view says "Not connected", the
    /// waypoint stays saved in its per-account file for the
    /// next login.
    func resetOnDisconnected() {
        lastFeed = nil
        isConnected = false
        selfPosition = nil
        agentPositionChannel.resetForTeardown()
        markers = []
        partyElsewhereNames = []
        waypointRegionBearing = nil
    }

    // MARK: - Feed

    /// Re-derive the whole snapshot from a fresh feed. Called
    /// on `LP_EVENT_NEARBY` / `LP_EVENT_REGION` /
    /// `LP_EVENT_PING` and on the 1 s poll — the derivation is
    /// pure, so re-running it on a tick is free and cannot
    /// invent a marker the feed does not hold.
    func refresh(feed: MacMinimapFeed) {
        // Cycle 631: 1 s poll — suppress equal values.
        if lastFeed != feed { lastFeed = feed }
        if isConnected != (feed.selfPosition != nil) {
            isConnected = feed.selfPosition != nil
        }
        // Cycle 465: route through the decoupled channel —
        // metadata applies only on change, position follows
        // with the 0.01 m suppression, so a walk never
        // re-emits region metadata to other windows.
        agentPositionChannel.applyRegionMetadata(
            MacRegionMetadata465(
                name: feed.regionName, access: nil,
                handle: feed.regionHandle ?? 0,
                waterHeight: nil, hasTerrain: false))
        if let p = feed.selfPosition {
            agentPositionChannel.apply(
                source: .followOwnAvatar,
                position: MacVec3_465(
                    x: Float(p.x), y: Float(p.y),
                    z: Float(p.z)))
        } else {
            agentPositionChannel.resetForTeardown()
        }
        let nextSelfPosition = agentPositionChannel.position.map {
            (x: Double($0.x), y: Double($0.y),
             z: Double($0.z))
        } ?? feed.selfPosition
        if selfPosition?.x != nextSelfPosition?.x
            || selfPosition?.y != nextSelfPosition?.y
            || selfPosition?.z != nextSelfPosition?.z {
            selfPosition = nextSelfPosition
        }
        if partyElsewhereNames != feed.partyElsewhereNames {
            partyElsewhereNames = feed.partyElsewhereNames
        }
        deriveMarkers(now: Date())
        checkArrival()
    }

    /// The 1 s poll's tick (spec §4.7): ping expiry from
    /// `expires_at_ms`, waypoint arrival from the live
    /// distance, edge-clamp labels from the live positions.
    /// No feed is needed — the tick re-derives from the last
    /// feed, so a tick with no feed changes nothing.
    func refreshTick() {
        guard lastFeed != nil else { return }
        deriveMarkers(now: Date())
        checkArrival()
    }

    private func deriveMarkers(now: Date) {
        guard let feed = lastFeed, let selfPosition = feed.selfPosition else {
            if !markers.isEmpty { markers = [] }
            if waypointRegionBearing != nil {
                waypointRegionBearing = nil
            }
            return
        }
        var next: [MacMinimapMarker] = []

        // Self: always centred, a plain dot + YOU in M2 — no
        // arrow (D-U79-5: a north-pointing arrow would be a lie
        // whenever the avatar faces elsewhere). The camera FOV
        // wedge is drawn by the view from `cameraBearing`,
        // not by the marker layer.
        next.append(MacMinimapMarker(
            id: "self", name: "YOU", kind: .selfMarker,
            x: selfPosition.x, y: selfPosition.y, z: selfPosition.z))

        // Waypoint flag (same-region only — §6.3): a
        // cross-region waypoint is a bearing line, never a dot.
        if let waypoint = waypointStore.waypoint,
           !waypoint.isCrossRegion(currentHandle: feed.regionHandle) {
            next.append(MacMinimapMarker(
                id: "waypoint", name: waypoint.regionName, kind: .waypointFlag,
                x: waypoint.x, y: waypoint.y, z: waypoint.z,
                altitudeMark: .none,
                isEdgeClamped: false,
                edgeDistanceMeters: nil))
            if waypointRegionBearing != nil {
                waypointRegionBearing = nil
            }
        } else if let waypoint = waypointStore.waypoint {
            let bearing = MinimapGeometry.regionBearing(
                fromHandle: feed.regionHandle ?? waypoint.regionHandle,
                toHandle: waypoint.regionHandle)
            if waypointRegionBearing != bearing {
                waypointRegionBearing = bearing
            }
        } else if waypointRegionBearing != nil {
            waypointRegionBearing = nil
        }

        // Ping pins (U-75 §6.3 adapter output): transient —
        // a pin lives while its ping is live and dies with it.
        // A person-ping is a snapshot, never a live track.
        for pin in feed.pings where pin.expiresAtUnixMs > now.timeIntervalSince1970 * 1000.0 {
            next.append(markerForPin(pin, selfPosition: selfPosition))
        }

        // Nearby avatars: one marker per avatar, the party
        // kind wins over friend (§5.4). A party member is
        // only located when we hold SEE_ON_MAP over them AND
        // the online bit with it (§8: rightsHas 3 → located,
        // 1/2/0 → hidden) — a member who has not granted the
        // right shows no dot, ever. In-region dots are
        // SL-canonical (§11): every avatar in the region is
        // visible by design, friend or not.
        for avatar in feed.nearby {
            if avatar.isPartyMember && (avatar.rightsHas & 3) != 3 { continue }
            let kind: MacMarkerKind
            if avatar.isPartyMember {
                kind = .party(isLeader: avatar.isPartyLeader)
            } else if avatar.isFriend {
                kind = .friend
            } else {
                kind = .other
            }
            let dz = avatar.z - selfPosition.z
            next.append(MacMinimapMarker(
                id: avatar.id, name: avatar.name, kind: kind,
                x: avatar.x, y: avatar.y, z: avatar.z,
                altitudeMark: .mark(for: dz),
                isEdgeClamped: false,
                edgeDistanceMeters: nil))
        }

        // Edge clamp (spec §5.5): a marker outside the current
        // span clamps to the edge circle with the distance in
        // its label. The kind's shape is kept in miniature
        // where it matters — waypoint and ping pins keep their
        // flag/pin glyph at the edge; avatars keep the
        // triangle. The view draws the triangle from
        // `isEdgeClamped`; the marker keeps its kind.
        let derivedMarkers = next.map { marker in
            guard marker.kind != .selfMarker else { return marker }
            let dx = marker.x - selfPosition.x
            let dy = marker.y - selfPosition.y
            let distance = MinimapGeometry.distance(dx: dx, dy: dy)
            if distance > zoom.spanMeters / 2.0 {
                var clamped = marker
                clamped.isEdgeClamped = true
                clamped.edgeDistanceMeters = distance
                return clamped
            }
            return marker
        }
        if markers != derivedMarkers {
            markers = derivedMarkers
        }
    }

    private func markerForPin(_ pin: MacMinimapPingPin, selfPosition: (x: Double, y: Double, z: Double)) -> MacMinimapMarker {
        MacMinimapMarker(
            id: "ping-\(pin.id)", name: pin.senderName,
            kind: .pingPin(typeWord: pin.typeWord),
            x: pin.x, y: pin.y, z: pin.z,
            altitudeMark: .mark(for: pin.z - selfPosition.z))
    }

    private func checkArrival() {
        guard let feed = lastFeed else { return }
        if waypointStore.checkArrival(
            selfPosition: feed.selfPosition, currentHandle: feed.regionHandle) {
            MacLog.i("minimap", "Waypoint cleared on arrival (< 4 m).")
            // The saved file goes with it — a cleared waypoint
            // must not resurrect on the next login.
            if let account { MacWaypointFile.delete(for: account) }
        }
    }

    // MARK: - Zoom

    func setZoom(_ zoom: MacMinimapZoom) {
        guard self.zoom != zoom else { return }
        self.zoom = zoom
        // A zoom change re-clamps the edge arrows against the
        // new span — re-derive from the last feed.
        if lastFeed != nil { deriveMarkers(now: Date()) }
    }

    /// Set the range-rings toggle (pass 2, mirror cycle 141).
    /// The view reads `showRangeRings` on every draw, so no
    /// re-derive is needed — the rings are drawn from the zoom
    /// span, not from the feed.
    func setShowRangeRings(_ show: Bool) {
        if showRangeRings != show { showRangeRings = show }
    }

    // MARK: - Waypoint set paths (spec §6.2)

    /// Map tap: tap the minimap canvas. Same-region only —
    /// the minimap shows only the current region, so a tap can
    /// never set a cross-region waypoint. The tapped point
    /// becomes region-local (x, y) at the avatar's z.
    func setWaypointFromMapTap(point: MacMapPoint, mapSize: Double) -> MacMapTapResult {
        guard let feed = lastFeed, let selfPosition = feed.selfPosition else {
            return .noSelfPosition
        }
        guard let regionHandle = feed.regionHandle, let regionName = feed.regionName else {
            return .noRegion
        }
        let centre = MacMapPoint(x: mapSize / 2.0, y: mapSize / 2.0)
        let offset = MinimapGeometry.offset(
            for: point, centre: centre, spanMeters: zoom.spanMeters, mapSize: mapSize)
        let waypoint = MacWaypoint(
            regionHandle: regionHandle, regionName: regionName,
            x: selfPosition.x + offset.dx, y: selfPosition.y + offset.dy, z: selfPosition.z,
            source: .mapTap, senderName: nil, typeWord: nil, createdAt: Date())
        setWaypoint(waypoint)
        return .set(waypoint)
    }

    /// Chat coordinate link: click a
    /// `secondlife://<region>/<x>/<y>/<z>` link in chat →
    /// context menu → SET WAYPOINT. Any region: the SLURL
    /// carries region + coords. The resolver is the teleport
    /// spec's §4 resolver — the shell reuses it, it does not
    /// re-implement SLURL parsing. The macOS shell has no
    /// SLURL resolver yet, so this takes the RESOLVED values;
    /// the chat wiring calls it once the resolver lands. The
    /// chat line's existing action (open the Teleport screen
    /// with the SLURL prefilled) stays; SET WAYPOINT is a
    /// second menu item, not a replacement.
    func setWaypointFromChatLink(regionName: String, regionHandle: Int64, x: Double, y: Double, z: Double) {
        setWaypoint(MacWaypoint(
            regionHandle: regionHandle, regionName: regionName,
            x: x, y: y, z: z,
            source: .chatLink, senderName: nil, typeWord: nil, createdAt: Date()))
    }

    /// Promoted ping (U-75 §5.3/§6.1): PROMOTE TO WAYPOINT
    /// from a ping line. A ping becomes a waypoint only when
    /// the receiver promotes it; a ping on its own stays
    /// transient (8 s). The promoted waypoint keeps its sender
    /// + type in the row. The pin goes, the flag appears, the
    /// chat line stays as history (U-75 §10 T11). No U-75 ping
    /// surface exists in the macOS shell yet — this is the seam
    /// it calls.
    func promotePingToWaypoint(pin: MacMinimapPingPin, regionName: String, regionHandle: Int64) {
        setWaypoint(MacWaypoint(
            regionHandle: regionHandle, regionName: regionName,
            x: pin.x, y: pin.y, z: pin.z,
            source: .promotedPing, senderName: pin.senderName,
            typeWord: pin.typeWord, createdAt: Date()))
    }

    /// Full-map tap: tap a tile on the full-map canvas. Only
    /// when the tapped tile is the CURRENT region — otherwise
    /// the tap selects the region (map spec §2), it does not
    /// set a waypoint. No position data exists for another
    /// region. The macOS shell has no full-map canvas yet, so
    /// this is the seam the MAP tab calls: same-region taps
    /// set, other-region taps return false (select, don't set).
    func setWaypointFromFullMapTap(regionHandle: Int64, regionName: String, x: Double, y: Double, z: Double) -> Bool {
        guard let currentHandle = lastFeed?.regionHandle, currentHandle == regionHandle else {
            return false
        }
        setWaypoint(MacWaypoint(
            regionHandle: regionHandle, regionName: regionName,
            x: x, y: y, z: z,
            source: .mapTap, senderName: nil, typeWord: nil, createdAt: Date()))
        return true
    }

    private func setWaypoint(_ waypoint: MacWaypoint) {
        waypointStore.set(waypoint)
        if let account { MacWaypointFile.save(waypoint, for: account) }
        if lastFeed != nil { deriveMarkers(now: Date()) }
    }

    /// Clear the waypoint (CLEAR WAYPOINT row button). The
    /// saved file goes with it.
    func clearWaypoint() {
        waypointStore.clear()
        if let account { MacWaypointFile.delete(for: account) }
        if lastFeed != nil { deriveMarkers(now: Date()) }
    }
}


import Foundation

// MARK: - Live minimap + waypoint model (U-79, mirror cycle 44)
//
// Pure-Swift (Foundation-only) mirror of the U-79 shell spec
// (Windows loop session 222, `u79-shell-spec.md`, 790 lines,
// §§0–17) translated to macOS parameters — never a copy of the
// WinUI 3 controls and never a copy of the iOS shell (the iOS
// shell has no minimap surface to copy; the two platforms'
// parameters differ — see the DIFFERENT PARAMETERS RULE).
//
// macOS parameters: mouse + keyboard input, a resizable desktop
// minimap window (the M2 strip lives there until the MAP tab
// lands — the shell has no MAP tab yet, so the window IS the
// minimap surface), menu-bar / Window-menu home, keyboard-first
// navigation (Tab order top to bottom, arrow keys in the marker
// list, Return activates, Escape closes). No touch targets, no
// safe areas, no sheets.
//
// Base pins (read-only, base-seed local HEAD `9ab9dd4` — the same
// HEAD the U-79 spec §0 pinned; remote main `f251ca87` is the
// U-67 claim, unchanged since cycle 43):
// - `net/Messages.kt:405` MapBlocks / `:411` MapBlockInfo /
//   `:1667` CoarseLocationUpdate / `:1713` MapBlockReply (decode
//   `:1717`) — the map + radar feeds.
// - `tools/MapTiles.kt:8` around() / `:20` tileUrl /
//   `WATER_COLOR 0xFF1B3A5C` — the tile + vector background.
// - `ViewerSession.kt:113-114` `_nearby` / `nearby` / `:3109`
//   applyCoarse / `:2654` avatarRootPosition (PRIVATE — the
//   shell consumes it via the `nearby` flow, never re-derives
//   it) / `:5058` teleport(regionName, …) / `:5132`
//   bodyYawRadians (heading source, convention UNVERIFIED).
// - `model/Models.kt:60` SEE_ON_MAP / `:69` givenSeeOnMap /
//   `:75` hasSeeOnMap / `:80` NearbyAvatar (x/y/z ints,
//   z already ×4 to metres).
// - ZERO waypoint / marker / ping / beacon types in
//   `commonMain` (re-grepped this cycle: the only "ping" hits
//   are the circuit start-ping, `pingFrame`, and the Ping RTT
//   diagnostics string — no ping model). The marker layer is
//   shell-side until the U-79 base claim lands (G-U79-10 — no
//   WORK-QUEUE home; do NOT claim one).
//
// What this file does NOT do (the spec's gates, honoured):
// - NO ROTATE: the toggle is M3-gated (no verified heading
//   source — `bodyYawRadians` exists but the compass
//   convention is unverified, G-U79-12). The adapter reports
//   `rotateEnabled == false` with the honest line; this file
//   records the rotate math (T2) as a vector only.
// - NO teleport synthesis: TELEPORT TO WAYPOINT is never
//   offered and double-click only SETS the waypoint — the
//   direct-handle verb does not exist yet (D-U79-8, G-U79-9).
//   Nothing here calls `teleport(regionName, …)`.
// - NO C-ABI names: the provisional +4 shape (0 events + 1
//   capabilities getter + 3 actions → 177 / 243) is
//   PROPOSED-ONLY in the doc; this file mints no `lp_` name.
// - NO M3 corner overlay: specified-not-built (D-U79-2). The
//   3D view does not exist yet; the overlay is a doc section,
//   not code.
// - NO minimap object blocks (cyan/fuchsia/grey — no feed,
//   G-U79-11), NO multi-region minimap (F353.10), NO
//   road-following routes (no nav mesh).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none beyond the shared
// module-name / framework-link pins; this file is Foundation
// only and imports no framework.

// MARK: - Zoom (spec §4.2, D-U79-3)

/// The three fixed zoom spans, in metres. The shell's stand-in
/// steps — the exact SL Close/Medium/Far metre spans are
/// unpinned (O353.2, G-U79-1), so the shell never presents
/// these as the SL values.
enum MacMinimapZoom: String, CaseIterable, Equatable {
    case close
    case medium
    case far

    /// Fixed spans 64 / 128 / 256 m; default MEDIUM.
    var spanMeters: Double {
        switch self {
        case .close: return 64
        case .medium: return 128
        case .far: return 256
        }
    }

    var label: String {
        switch self {
        case .close: return "CLOSE"
        case .medium: return "MEDIUM"
        case .far: return "FAR"
        }
    }

    static var `default`: MacMinimapZoom { .medium }
}

// MARK: - Geometry (spec §4.1)

/// A point in the minimap view, in points. Plain Doubles so
/// this model stays Foundation-only; the view converts to
/// `CGPoint` at the draw site.
struct MacMapPoint: Equatable {
    var x: Double
    var y: Double
}

enum MinimapGeometry {

    /// North-up mapping (survey T1): `px = centre + dx*scale`,
    /// `py = centre − dy*scale` (north is +y, screen y flips).
    /// `scale = mapSize / spanMeters`.
    static func point(for offset: (dx: Double, dy: Double), centre: MacMapPoint, spanMeters: Double, mapSize: Double) -> MacMapPoint {
        let scale = mapSize / spanMeters
        return MacMapPoint(x: centre.x + offset.dx * scale, y: centre.y - offset.dy * scale)
    }

    /// The inverse of `point`: a tap in view points back to a
    /// region-local offset in metres from the self position.
    static func offset(for point: MacMapPoint, centre: MacMapPoint, spanMeters: Double, mapSize: Double) -> (dx: Double, dy: Double) {
        let scale = mapSize / spanMeters
        return (dx: (point.x - centre.x) / scale, dy: (centre.y - point.y) / scale)
    }

    /// Straight-line distance in metres (2D — the arrival rule
    /// and the edge labels are 2D; altitude is a mark, not a
    /// distance term).
    static func distance(dx: Double, dy: Double) -> Double {
        (dx * dx + dy * dy).squareRoot()
    }

    /// Bearing in degrees from north, clockwise (survey T4):
    /// `atan2(dx, dy)`, normalised to [0, 360).
    static func bearing(dx: Double, dy: Double) -> Double {
        var degrees = atan2(dx, dy) * 180.0 / Double.pi
        if degrees < 0 { degrees += 360.0 }
        return degrees
    }

    /// The 8-way direction word for a bearing (text mode §10).
    static func directionWord(bearing: Double) -> String {
        let words = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int(((bearing + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0)
        return words[index]
    }

    /// Clamp an offset to the edge circle: the marker renders at
    /// the circle (radius = half the map size) with the true
    /// distance in its label (survey T3). Returns the clamped
    /// view point and whether the marker was clamped.
    static func clampToEdge(offset: (dx: Double, dy: Double), centre: MacMapPoint, spanMeters: Double, mapSize: Double) -> (point: MacMapPoint, clamped: Bool) {
        let radius = mapSize / 2.0
        let point = point(for: offset, centre: centre, spanMeters: spanMeters, mapSize: mapSize)
        let vx = point.x - centre.x
        let vy = point.y - centre.y
        let length = (vx * vx + vy * vy).squareRoot()
        guard length > radius, length > 0 else { return (point, false) }
        let factor = radius / length
        return (MacMapPoint(x: centre.x + vx * factor, y: centre.y + vy * factor), true)
    }

    /// Rotate an offset by −heading so facing is up (survey
    /// T2). M3 ONLY — the ROTATE toggle is disabled in M2 and
    /// this function is never called by the M2 view; it is
    /// pinned here so the heading claim has the exact math to
    /// verify against (heading 90° → north appears screen-right).
    static func rotate(offset: (dx: Double, dy: Double), headingDegrees: Double) -> (dx: Double, dy: Double) {
        let radians = -headingDegrees * Double.pi / 180.0
        let cosValue = cos(radians)
        let sinValue = sin(radians)
        return (dx: offset.dx * cosValue - offset.dy * sinValue, dy: offset.dx * sinValue + offset.dy * cosValue)
    }

    /// Region-handle math (map spec §5.1 step 3, survey T6):
    /// `((blockX*256)<<32)|(blockY*256)`.
    static func regionHandle(gridX: Int, gridY: Int) -> Int64 {
        ((Int64(gridX) * 256) << 32) | (Int64(gridY) * 256)
    }

    /// Grid coords from a handle (spec §3): `(handle ushr
    /// 32)/256`, `(handle and 0xFFFFFFFF)/256`. Handles are
    /// non-negative, so the arithmetic shift is the logical one.
    static func gridCoords(handle: Int64) -> (x: Int, y: Int) {
        (x: Int((handle >> 32) / 256), y: Int((handle & 0xFFFFFFFF) / 256))
    }

    /// The region-to-region bearing for a cross-region waypoint
    /// (spec §6.3): from the two regions' grid positions. The
    /// line is a REGION bearing, not a position bearing — there
    /// is no dx/dy for another region. Nil when both handles
    /// are the same region.
    static func regionBearing(fromHandle: Int64, toHandle: Int64) -> Double? {
        guard fromHandle != toHandle else { return nil }
        let from = gridCoords(handle: fromHandle)
        let to = gridCoords(handle: toHandle)
        let dx = Double(to.x - from.x) * 256.0
        let dy = Double(to.y - from.y) * 256.0
        return bearing(dx: dx, dy: dy)
    }

    /// Region-to-region distance in metres (spec §6.3): never
    /// more precise than the region-to-region distance — the
    /// shell never invents coordinates for another region.
    static func regionDistance(fromHandle: Int64, toHandle: Int64) -> Double {
        let from = gridCoords(handle: fromHandle)
        let to = gridCoords(handle: toHandle)
        let dx = Double(to.x - from.x) * 256.0
        let dy = Double(to.y - from.y) * 256.0
        return distance(dx: dx, dy: dy)
    }

    // MARK: Range rings + camera wedge (pass 2, mirror cycle 141)

    /// A ring's radius in canvas points at [spanMetres] (the
    /// same scale as [point]: `scale = mapSize / spanMeters`).
    static func ringRadiusPx(rangeMetres: Double, spanMetres: Double, mapSize: Double) -> Double {
        rangeMetres * (mapSize / spanMetres)
    }

    /// The rings that fit inside the edge circle at this zoom
    /// (a ring larger than the span is not drawn, never
    /// clipped into a lie).
    static func visibleRangeRings(spanMetres: Double, mapSize: Double) -> [MacMinimapRangeRing] {
        MAC_MINIMAP_RANGE_RINGS.filter {
            ringRadiusPx(rangeMetres: $0.rangeMetres, spanMetres: spanMetres, mapSize: mapSize) <= mapSize / 2.0
        }
    }

    /// The camera's bearing on the north-up minimap, from the
    /// orbit camera's yaw: forward2d is (-sin yaw, cos yaw),
    /// whose bearing (atan2(dx, dy), clockwise from north) is
    /// exactly -yaw. Normalised to [0, 360).
    static func cameraBearingDegrees(yawRadians: Double) -> Double {
        var degrees = (-yawRadians * 180.0 / Double.pi).truncatingRemainder(dividingBy: 360.0)
        if degrees < 0 { degrees += 360.0 }
        return degrees
    }

    /// A point on the canvas at [bearingDeg] and [radiusPx]
    /// from the centre (north-up).
    static func bearingPoint(centre: MacMapPoint, bearingDeg: Double, radiusPx: Double) -> MacMapPoint {
        let radians = bearingDeg * Double.pi / 180.0
        return MacMapPoint(
            x: centre.x + radiusPx * sin(radians),
            y: centre.y - radiusPx * cos(radians))
    }

    /// The camera FOV wedge polygon (centre + two edge points
    /// at ±[halfAngleDeg] around [bearingDeg]).
    static func cameraWedgePoints(centre: MacMapPoint, bearingDeg: Double, radiusPx: Double, halfAngleDeg: Double = 30.0) -> [MacMapPoint] {
        [
            centre,
            bearingPoint(centre: centre, bearingDeg: bearingDeg - halfAngleDeg, radiusPx: radiusPx),
            bearingPoint(centre: centre, bearingDeg: bearingDeg + halfAngleDeg, radiusPx: radiusPx),
        ]
    }
}

// MARK: - Range rings + camera wedge (modernization pass 2, mirror cycle 141)
//
// Pure-Swift mirror of the pc's Minimap.kt slice (+83 lines in
// c257520): the SL voice/chat ranges — whisper 10 m, say 20 m,
// shout 100 m — drawn as concentric rings around the self marker
// (Firestorm minimap parity), and the camera FOV wedge from the
// orbit camera's yaw. The ranges are the SL chat ranges the
// official viewer / Firestorm publish — not invented here.
// Cycle 146 corrected Shout 96 → 100: Firestorm's
// LFSimFeatureHandler defaults mShoutRange to 100 (the sim may
// override it per region via SimulatorFeatures "shout-range"),
// and llnetmap.cpp draws the Shout ring at shoutRange(). No
// viewer source anywhere says 96 — the pc's 96 had no source.
//
// macOS parameters: rings + wedge draw on the resizable desktop
// canvas in points (the pc's pixels); the RINGS toggle is a
// SwiftUI Toggle beside the zoom picker (keyboard-operable); the
// wedge draws ONLY when the adapter's camera-yaw provider yields
// a yaw — the macOS shell has no 3D view yet, so the provider is
// nil until the 3D view lands and no wedge is drawn meanwhile
// (never invented). The D-U79-5 gate therefore retires only
// halfway: the wedge geometry + drawing land now; the live
// heading still waits on the 3D view (O141-1).

/// One chat-range ring: the SL voice/chat ranges — whisper 10 m,
/// say 20 m, shout 100 m (Firestorm minimap parity; cycle 146:
/// lfsimfeaturehandler.cpp default 100).
struct MacMinimapRangeRing: Equatable {
    var label: String
    var rangeMetres: Double
}

/// The three range rings, in metres.
let MAC_MINIMAP_RANGE_RINGS: [MacMinimapRangeRing] = [
    MacMinimapRangeRing(label: "Whisper", rangeMetres: 10.0),
    MacMinimapRangeRing(label: "Chat", rangeMetres: 20.0),
    MacMinimapRangeRing(label: "Shout", rangeMetres: 100.0),
]

// MARK: - Markers (spec §5)

/// The altitude mark (spec §4.5): `^` above / `v` below per the
/// SL legend. Threshold 10 m PROPOSED (O353.3, G-U79-2) — the
/// claim pins it; the mark rides the marker shape, never colour
/// alone.
enum MacAltitudeMark: Equatable {
    case none
    case above
    case below

    var glyph: String {
        switch self {
        case .none: return ""
        case .above: return "^"
        case .below: return "v"
        }
    }

    static func mark(for dz: Double, threshold: Double = 10.0) -> MacAltitudeMark {
        if dz >= threshold { return .above }
        if dz <= -threshold { return .below }
        return .none
    }
}

/// Marker kinds, shapes, and rules (spec §5). Markers are never
/// colour-only (U-74 F347.5 — shape + label per marker). The
/// U-74 cue table's radar rows are the same two shapes, applied
/// here: friend = filled circle `#009E73`, other resident =
/// hollow diamond `#D55E00` (ACCESSIBILITY-MACOS.md cue table).
/// The colour is the Ktheme cue; the shape + label is the
/// differentiator.
enum MacMarkerKind: Equatable {
    case selfMarker
    case friend
    case other
    case party(isLeader: Bool)
    case pingPin(typeWord: String)
    case waypointFlag
    case edgeArrow

    /// The shape the view draws — a word the vectors assert,
    /// so a shape regression is a test failure, not a look.
    var shapeDescription: String {
        switch self {
        case .selfMarker: return "filled circle + white ring + YOU"
        case .friend: return "filled circle"
        case .other: return "hollow diamond"
        case .party(let isLeader): return isLeader ? "filled circle + double ring + LEADER" : "filled circle + double ring"
        case .pingPin(let typeWord): return "pin glyph + \(typeWord)"
        case .waypointFlag: return "flag glyph"
        case .edgeArrow: return "triangle at edge circle"
        }
    }

    /// The kind word the text-mode MARKERS section prints
    /// (spec §10).
    var kindWord: String {
        switch self {
        case .selfMarker: return "YOU"
        case .friend: return "FRIEND"
        case .other: return "RESIDENT"
        case .party: return "PARTY"
        case .pingPin: return "PING"
        case .waypointFlag: return "WAYPOINT"
        case .edgeArrow: return "EDGE"
        }
    }
}

/// One marker on the minimap. `isEdgeClamped` + `edgeDistance`
/// carry the §5.5 edge-arrow state: the label is the distance,
/// not a name — the name appears on hover/select, same as an
/// in-map marker.
struct MacMinimapMarker: Equatable, Identifiable {
    var id: String
    var name: String?
    var kind: MacMarkerKind
    var x: Double
    var y: Double
    var z: Double
    var altitudeMark: MacAltitudeMark = .none
    var isEdgeClamped: Bool = false
    var edgeDistanceMeters: Double?

    /// The text-mode row (spec §10): `<name> — <N> m away ·
    /// <bearing>° <direction> · <KIND>` + altitude mark where it
    /// applies. The self marker is always centred, so its row
    /// reads `YOU — here` instead of a distance.
    func textRow(selfPosition: (x: Double, y: Double, z: Double)) -> String {
        if kind == .selfMarker {
            return "YOU — here · \(kindWordSuffix)"
        }
        let dx = x - selfPosition.x
        let dy = y - selfPosition.y
        let distance = MinimapGeometry.distance(dx: dx, dy: dy)
        let bearing = MinimapGeometry.bearing(dx: dx, dy: dy)
        let direction = MinimapGeometry.directionWord(bearing: bearing)
        let displayName = name ?? "Someone"
        return "\(displayName) — \(Int(distance.rounded())) m away · \(Int(bearing.rounded()))° \(direction) · \(kindWordSuffix)"
    }

    private var kindWordSuffix: String {
        var suffix = kind.kindWord
        if altitudeMark != .none {
            suffix += " \(altitudeMark.glyph)"
        }
        return suffix
    }
}

// MARK: - Waypoint (spec §6)

/// The four set paths (spec §6.2). One slot, shared by U-75
/// and U-79 (D-U79-S5) — there is no second waypoint surface
/// (K-U79-6).
enum MacWaypointSource: String, Equatable {
    case mapTap
    case chatLink
    case promotedPing

    var label: String {
        switch self {
        case .mapTap: return "map tap"
        case .chatLink: return "chat link"
        case .promotedPing: return "promoted ping"
        }
    }
}

/// One waypoint per session: region handle + x/y/z + source +
/// created time (spec §6.1, proposed v1 model — the claim pins
/// it). A waypoint is NOT a landmark: landmarks are inventory
/// items that teleport; waypoints are session-local pins that
/// do not teleport — until the claim lands the verb (§6.5).
struct MacWaypoint: Equatable {
    var regionHandle: Int64
    var regionName: String
    var x: Double
    var y: Double
    var z: Double
    var source: MacWaypointSource
    /// The ping's sender, kept only for a promoted ping (§6.2).
    var senderName: String?
    /// The ping's type word (`GOING`, `DEFENDING`, … — the U-75
    /// §2.1 enum), kept only for a promoted ping.
    var typeWord: String?
    var createdAt: Date

    /// True when the waypoint is in another region: it shows
    /// as a region-name + bearing line, never a dot (§6.3).
    func isCrossRegion(currentHandle: Int64?) -> Bool {
        guard let currentHandle else { return false }
        return regionHandle != currentHandle
    }

    /// 2D distance from a region-local position, in metres.
    /// The arrival rule is 2D (survey T7: (200,200) vs
    /// (198,197) = 3.61 m).
    func distance(from position: (x: Double, y: Double, z: Double)) -> Double {
        MinimapGeometry.distance(dx: x - position.x, dy: y - position.y)
    }

    /// Bearing from a region-local position (spec §6.3).
    func bearing(from position: (x: Double, y: Double, z: Double)) -> Double {
        MinimapGeometry.bearing(dx: x - position.x, dy: y - position.y)
    }

    /// The WAYPOINT row text (spec §2 / §10). Promoted ping:
    /// `WAYPOINT · <sender> <TYPE> <x, y, z> · <N> m`. Any
    /// other same-region set: `WAYPOINT · <region> · <x, y, z>
    /// · <N> m · <bearing>°`. Cross-region: `WAYPOINT ·
    /// <region> · <N> m · <bearing>°` (region-to-region
    /// distance + bearing — never a dot, never invented coords).
    func rowText(selfPosition: (x: Double, y: Double, z: Double)?, currentHandle: Int64?) -> String {
        let coords = "<\(Int(x)), \(Int(y)), \(Int(z))>"
        if isCrossRegion(currentHandle: currentHandle), let currentHandle {
            let distance = MinimapGeometry.regionDistance(fromHandle: currentHandle, toHandle: regionHandle)
            let bearing = MinimapGeometry.regionBearing(fromHandle: currentHandle, toHandle: regionHandle) ?? 0
            return "WAYPOINT · \(regionName) · \(Int(distance.rounded())) m · \(Int(bearing.rounded()))°"
        }
        guard let selfPosition else {
            return "WAYPOINT · \(regionName) · \(coords)"
        }
        let distance = distance(from: selfPosition)
        let bearing = bearing(from: selfPosition)
        if let senderName, let typeWord {
            return "WAYPOINT · \(senderName) \(typeWord) \(coords) · \(Int(distance.rounded())) m"
        }
        return "WAYPOINT · \(regionName) · \(coords) · \(Int(distance.rounded())) m · \(Int(bearing.rounded()))°"
    }
}

/// The one-slot waypoint store. Setting a new waypoint
/// replaces the old one (FFXIV Flag rule — one at a time, no
/// queue, no history). Arrival radius 4 m PROPOSED (O353.4,
/// G-U79-3 — SL's world-map beacon clears "within a few
/// meters", unpinned): when the live distance drops below 4 m
/// the waypoint clears and the row returns to its empty state.
final class MacWaypointStore {

    /// Arrival radius in metres (spec §6.1, proposed).
    static let arrivalRadiusMeters: Double = 4.0

    /// The empty-state text (spec T8).
    static let emptyStateText = "No waypoint — promote a ping from chat to set one."

    private(set) var waypoint: MacWaypoint?

    var hasWaypoint: Bool { waypoint != nil }

    func set(_ next: MacWaypoint) {
        waypoint = next
    }

    func clear() {
        waypoint = nil
    }

    /// The 1 s poll's arrival check (spec §4.7): true when the
    /// waypoint was cleared by arrival, false otherwise. A
    /// cross-region waypoint never clears by arrival — there is
    /// no position to arrive at until the avatar is in its
    /// region. The store never clears for any other reason on
    /// a tick.
    @discardableResult
    func checkArrival(selfPosition: (x: Double, y: Double, z: Double)?, currentHandle: Int64?) -> Bool {
        guard let waypoint, let selfPosition else { return false }
        guard !waypoint.isCrossRegion(currentHandle: currentHandle) else { return false }
        if waypoint.distance(from: selfPosition) < Self.arrivalRadiusMeters {
            waypoint = nil
            return true
        }
        return false
    }
}

// MARK: - Waypoint persistence (spec §6.6, D-U79-11)
//
// Per-account file, pinned for macOS (this leg's brief — the
// file name + format are the macOS pin; do NOT invent a base
// format, there is none). The claim decides persistence
// (O353.5, G-U79-4): if it decides session-only, the store's
// save/load call sites are removed and the store is
// session-local — the file, its name, and its format stay the
// record of what was proposed. The waypoint file is
// per-account and local; no position history is written, no
// marker log is kept (§11).

/// The versioned waypoint file. One waypoint per account,
/// written on set/clear, loaded on login. Fail-safe parse: a
/// missing file is no waypoint; a corrupt file is no waypoint
/// (rewritten on the next set); an unknown `source` word is no
/// waypoint — a stale file must never resurrect a waypoint the
/// shell cannot describe.
enum MacWaypointFile {

    /// `~/Library/Application Support/Linkpoint/Waypoints/
    /// <account>/waypoint-v1.json` — the same Application
    /// Support + per-account directory convention as the
    /// camera presets (`Linkpoint/Cameras/<account>/`) and
    /// the controller mappings (`Linkpoint/Controller/
    /// <account>/`), and the same account sanitiser (strip
    /// path separators + control characters, trim, empty →
    /// `unknown-account`) — the stores must agree, so an
    /// account maps to the same directory name in all of them.
    static func fileURL(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Waypoints")
            .appendingPathComponent(sanitizedAccount(account))
            .appendingPathComponent("waypoint-v1.json")
    }

    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    /// Encode a waypoint to the v1 JSON shape. `createdAt`
    /// is Unix seconds (Double) — the same epoch the ping
    /// expiry (`expires_at_ms`) is compared against.
    static func encode(_ waypoint: MacWaypoint) -> Data? {
        var object: [String: Any] = [
            "version": 1,
            "regionHandle": waypoint.regionHandle,
            "regionName": waypoint.regionName,
            "x": waypoint.x,
            "y": waypoint.y,
            "z": waypoint.z,
            "source": waypoint.source.rawValue,
            "createdAtUnix": waypoint.createdAt.timeIntervalSince1970,
        ]
        if let senderName = waypoint.senderName { object["sender"] = senderName }
        if let typeWord = waypoint.typeWord { object["type"] = typeWord }
        return try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    /// Fail-safe decode: any missing key, wrong type, unknown
    /// version, or unknown `source` word returns nil.
    static func decode(_ data: Data) -> MacWaypoint? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            object["version"] as? Int == 1,
            let regionHandle = (object["regionHandle"] as? Int64) ?? (object["regionHandle"] as? NSNumber)?.int64Value,
            let regionName = object["regionName"] as? String,
            let x = (object["x"] as? Double) ?? (object["x"] as? NSNumber)?.doubleValue,
            let y = (object["y"] as? Double) ?? (object["y"] as? NSNumber)?.doubleValue,
            let z = (object["z"] as? Double) ?? (object["z"] as? NSNumber)?.doubleValue,
            let sourceRaw = object["source"] as? String,
            let source = MacWaypointSource(rawValue: sourceRaw),
            let createdAtUnix = (object["createdAtUnix"] as? Double) ?? (object["createdAtUnix"] as? NSNumber)?.doubleValue
        else { return nil }
        return MacWaypoint(
            regionHandle: regionHandle,
            regionName: regionName,
            x: x, y: y, z: z,
            source: source,
            senderName: object["sender"] as? String,
            typeWord: object["type"] as? String,
            createdAt: Date(timeIntervalSince1970: createdAtUnix))
    }

    /// Atomic write (a half-written waypoint file must never
    /// parse as a waypoint at half coordinates).
    static func save(_ waypoint: MacWaypoint, for account: String) {
        guard let data = encode(waypoint) else { return }
        let url = fileURL(for: account)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic])
    }

    /// Load the saved waypoint, or nil when there is none or
    /// the file does not parse.
    static func load(for account: String) -> MacWaypoint? {
        guard let data = try? Data(contentsOf: fileURL(for: account)) else { return nil }
        return decode(data)
    }

    /// Delete the saved waypoint (clear path).
    static func delete(for account: String) {
        try? FileManager.default.removeItem(at: fileURL(for: account))
    }
}

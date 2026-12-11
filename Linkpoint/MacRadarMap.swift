import Foundation

// MARK: - Radar / Map coordinate mapping (mirror cycle 184, Android c1c850b5)
//
// The macOS translation of the Android Radar parity chunk's
// map/radar geometry (`MapScreen.kt`:
// `MapScreenAccessibility.tileTapToLocalCoords`,
// `regionHandleForGrid`; `PeopleScreens.kt`:
// `RadarAccessibility.regionCoordsToCanvasOffset`,
// `canvasOffsetToRegionCoords`, `hitTestAvatarOnCanvas`) —
// never a copy of the iOS shell (iOS has its own repo and its
// own leg) and never a copy of the Compose code.
//
// macOS parameters throughout: the Map is the 5×5 tile grid in
// the minimap window, CLICKED with the mouse (mouse
// hit-testing, not touch); radar tap-to-TP becomes
// click-to-TP. A click on an avatar dot selects that avatar
// (the radar dialog / profile actions); a click on empty
// canvas teleports (tap-to-teleport mode) or walks there
// (Auto-Pilot walk-to mode). The hit radius is 24 pt (Android
// 24 dp). Tiles never set a waypoint to another region — a
// tile in another region has no coordinates to aim at (the
// cross-region waypoint rule, cycle 81).
//
// Coordinate rules, verbatim from Android:
// - Region coordinates are metres, 0...256 per axis; north
//   (+Y) is at the TOP of the canvas (canvas Y is flipped).
// - Tile taps clamp to 1...254 on both axes; radar-canvas
//   taps clamp to 0...256.
// - Region handle: (gridX * 256 << 32) | (gridY * 256) — the
//   standard LL handle.
// - Hit test: the nearest avatar dot within the radius wins;
//   on an exact distance tie the LATER avatar in the list
//   wins (Android's `dist <= bestDist` comparison —
//   preserved verbatim, not "fixed").
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none — this file is
// Foundation-only and vector-verified (cycle 184, R63).

/// Pure map/radar geometry — Android `MapScreenAccessibility`
/// + `RadarAccessibility`, transliterated.
enum MacRadarMap {
    /// A Second Life region is 256 m on a side.
    static let regionSizeMeters: Float = 256
    /// Mouse hit radius for avatar dots on the radar canvas (pt).
    static let avatarHitRadiusPt: Float = 24

    /// Map tile tap → local region coordinates — Android
    /// `MapScreenAccessibility.tileTapToLocalCoords`: X scales
    /// with the tap, Y is flipped (north at top), both clamped
    /// to 1...254. Tile width/height coerce to at least 1.
    static func tileTapToLocalCoords(
        tapX: Float,
        tapY: Float,
        tileWidth: Float,
        tileHeight: Float
    ) -> (x: Float, y: Float) {
        let w = max(tileWidth, 1)
        let h = max(tileHeight, 1)
        let localX = min(max(tapX / w * regionSizeMeters, 1), 254)
        let localY = min(max((1 - tapY / h) * regionSizeMeters, 1), 254)
        return (localX, localY)
    }

    /// Build a 64-bit Second Life / OpenSim region handle from
    /// grid coordinates — Android
    /// `MapScreenAccessibility.regionHandleForGrid`:
    /// `(gridX * 256 << 32) | (gridY * 256)`.
    static func regionHandleForGrid(gridX: Int, gridY: Int) -> Int64 {
        ((Int64(gridX) * 256) << 32) | (Int64(gridY) * 256)
    }

    /// Convert local region coordinates (0...256) to radar
    /// canvas pixel offset — Android
    /// `RadarAccessibility.regionCoordsToCanvasOffset`: X scales
    /// with the canvas, Y is flipped (north at top).
    static func regionCoordsToCanvasOffset(
        regionX: Float,
        regionY: Float,
        canvasWidth: Float,
        canvasHeight: Float
    ) -> (x: Float, y: Float) {
        let u = min(max(regionX / regionSizeMeters, 0), 1)
        let v = 1 - min(max(regionY / regionSizeMeters, 0), 1)
        return (u * canvasWidth, v * canvasHeight)
    }

    /// Convert a radar canvas tap to clamped region coordinates
    /// (0...256) — Android
    /// `RadarAccessibility.canvasOffsetToRegionCoords`.
    static func canvasOffsetToRegionCoords(
        tapX: Float,
        tapY: Float,
        canvasWidth: Float,
        canvasHeight: Float
    ) -> (x: Float, y: Float) {
        let w = max(canvasWidth, 1)
        let h = max(canvasHeight, 1)
        let rx = min(max(tapX / w * regionSizeMeters, 0), regionSizeMeters)
        let ry = min(max((1 - tapY / h) * regionSizeMeters, 0), regionSizeMeters)
        return (rx, ry)
    }

    /// Find the nearest avatar dot within `hitRadiusPx` of a
    /// canvas tap, or `nil` if none was hit — Android
    /// `RadarAccessibility.hitTestAvatarOnCanvas`. On an exact
    /// distance tie the later avatar in `nearby` wins (`<=`).
    static func hitTestAvatarOnCanvas(
        tapX: Float,
        tapY: Float,
        canvasWidth: Float,
        canvasHeight: Float,
        nearby: [MacMinimapNearbyAvatar],
        hitRadiusPx: Float
    ) -> MacMinimapNearbyAvatar? {
        var best: MacMinimapNearbyAvatar?
        var bestDist = hitRadiusPx
        for avatar in nearby {
            let pos = regionCoordsToCanvasOffset(
                regionX: Float(avatar.x), regionY: Float(avatar.y),
                canvasWidth: canvasWidth, canvasHeight: canvasHeight)
            let dist = Float(hypot(Double(pos.x - tapX), Double(pos.y - tapY)))
            if dist <= bestDist {
                bestDist = dist
                best = avatar
            }
        }
        return best
    }
}

/// What a radar-canvas mouse click does — Android
/// `PeopleScreens.kt` radar `detectTapGestures`: a hit selects
/// the avatar; a miss teleports (tap-to-teleport mode) or
/// walks there (walk-to mode) at the agent's current z, else 30.
enum MacRadarTapResolution: Equatable {
    /// The click hit an avatar dot — select that avatar.
    case selectAvatar(id: String)
    /// Tap-to-teleport mode: same-region jump to the clicked spot.
    case teleportLocal(x: Float, y: Float, z: Float)
    /// Walk-to mode: Auto-Pilot to the clicked spot.
    case walkTo(x: Float, y: Float, z: Float)
}

extension MacRadarMap {
    static func resolveTap(
        tapX: Float,
        tapY: Float,
        canvasWidth: Float,
        canvasHeight: Float,
        nearby: [MacMinimapNearbyAvatar],
        tapToTeleportMode: Bool,
        selfZ: Float?
    ) -> MacRadarTapResolution {
        if let hit = hitTestAvatarOnCanvas(
            tapX: tapX, tapY: tapY,
            canvasWidth: canvasWidth, canvasHeight: canvasHeight,
            nearby: nearby, hitRadiusPx: avatarHitRadiusPt) {
            return .selectAvatar(id: hit.id)
        }
        let (rx, ry) = canvasOffsetToRegionCoords(
            tapX: tapX, tapY: tapY,
            canvasWidth: canvasWidth, canvasHeight: canvasHeight)
        let z = selfZ ?? 30
        if tapToTeleportMode {
            return .teleportLocal(x: rx, y: ry, z: z)
        }
        return .walkTo(x: rx, y: ry, z: z)
    }

    /// Teleport-to-avatar destination — Android
    /// `ViewerSession.teleportToAvatar`: the scene position
    /// when the avatar is within draw distance, else the coarse
    /// position; a 1.5 m personal-space offset TOWARD the
    /// agent's current position; the result clamps to 1...255
    /// on X/Y and 1...4095 on Z. `nil` when the avatar is in
    /// neither (Android: "Resident is not in the current
    /// region").
    ///
    /// The coarse branch clamps z to at least the agent's z
    /// (`tz = coarseZ.coerceAtLeast(myZ)`) — a user flying
    /// above the target teleports to their own altitude above
    /// the target, then falls (F184-2 — recorded, not fixed).
    static func teleportToAvatarDestination(
        scenePosition: (x: Float, y: Float, z: Float)?,
        coarsePosition: (x: Float, y: Float, z: Float)?,
        myPosition: (x: Float, y: Float, z: Float)
    ) -> (x: Float, y: Float, z: Float)? {
        let tx: Float
        let ty: Float
        let tz: Float
        if let scene = scenePosition {
            tx = scene.x
            ty = scene.y
            tz = scene.z
        } else if let coarse = coarsePosition {
            tx = coarse.x
            ty = coarse.y
            tz = max(coarse.z, myPosition.z)
        } else {
            return nil
        }
        let dx = myPosition.x - tx
        let dy = myPosition.y - ty
        let len = Float(hypot(Double(dx), Double(dy)))
        let offsetX: Float = len > 0.1 ? (dx / len) * 1.5 : -1.5
        let offsetY: Float = len > 0.1 ? (dy / len) * 1.5 : 0
        let destX = min(max(tx + offsetX, 1), 255)
        let destY = min(max(ty + offsetY, 1), 255)
        let destZ = min(max(tz, 1), 4095)
        return (destX, destY, destZ)
    }
}

// MARK: - Grid-aware world map / search teleports (mirror cycle 433, Android PR74 d7d60550)
//
// macOS translation: mouse-clicked map window + keyboard search
// inspector; never a copy of iOS/Android shell. Core wire/session
// (ParcelInfo/EventInfo/JoinGroup/MapBlock codecs, waits, terrain
// PNG, LocalGridServer) is base-candidate under U-67 — constants
// and pure policy pinned here, no protocol invented.

enum MacWorldMap433 {
    // Wire ids (Low): exact PR74 additions.
    static let parcelInfoRequestLow = 54
    static let parcelInfoReplyLow = 55
    static let eventInfoRequestLow = 179
    static let eventInfoReplyLow = 180
    static let joinGroupRequestLow = 343
    static let joinGroupReplyLow = 344
    static let mapBlockRequestLow = 407

    /// SimAccess: 13 PG, 21 Mature, 42 Adult, 254 Down, 255 Water.
    static func ratingName(access: Int?) -> String {
        switch access {
        case 13: return "General"
        case 21: return "Moderate"
        case 42: return "Adult"
        case 254: return "Offline"
        case 255: return "Water"
        default: return "Unknown"
        }
    }

    struct Block: Equatable {
        var x: Int; var y: Int; var name: String; var access: Int
    }

    static func isBlockOnline(_ block: Block?) -> Bool {
        guard let block else { return false }
        return !block.name.trimmingCharacters(in: .whitespaces).isEmpty
            && block.access != 254 && block.access != 255
    }

    static func regionHandle(gridX: Int, gridY: Int) -> Int64 {
        ((Int64(gridX) * 256) << 32) | ((Int64(gridY) * 256) & 0xFFFF_FFFF)
    }

    static func globalToRegionHandle(globalX: Double, globalY: Double) -> Int64 {
        regionHandle(gridX: max(Int(floor(globalX / 256.0)), 0),
                     gridY: max(Int(floor(globalY / 256.0)), 0))
    }

    static func globalToLocal(_ globalCoord: Double) -> Float {
        let m = ((globalCoord.truncatingRemainder(dividingBy: 256.0)) + 256.0)
            .truncatingRemainder(dividingBy: 256.0)
        return min(max(Float(m), 1), 254)
    }

    /// Grid-aware tile URL from login `map-server-url`; nil (never
    /// Second Life Agni fallback) when absent/invalid/userinfo.
    static func tileUrl(x: Int, y: Int, mapServerUrl: String?,
                        zoomLevel: Int = 1) -> String? {
        if x < 0 || y < 0 { return nil }
        guard let base = sanitizeMapServerBase(mapServerUrl) else { return nil }
        let z = min(max(zoomLevel, 1), 8)
        let step = 1 << (z - 1)
        return "\(base)/map-\(z)-\((x / step) * step)-\((y / step) * step)-objects.jpg"
    }

    static func sanitizeMapServerBase(_ raw: String?) -> String? {
        guard var trimmed = raw?.trimmingCharacters(in: .whitespaces) else { return nil }
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        if trimmed.isEmpty { return nil }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return trimmed
    }

    /// Directory (parcel/event) derived coordinates + maturity:
    /// flags 0x02 Adult wins over 0x01 Moderate, else General.
    struct DirectoryPlace: Equatable {
        var globalX: Double; var globalY: Double; var globalZ: Double
        var flags: Int64
        var gridX: Int { max(Int(globalX / 256.0), 0) }
        var gridY: Int { max(Int(globalY / 256.0), 0) }
        var localX: Float { MacWorldMap433.globalToLocal(globalX) }
        var localY: Float { MacWorldMap433.globalToLocal(globalY) }
        var localZ: Float { min(max(Float(globalZ), 0), 4096) }
        var regionHandle: Int64 {
            (globalX > 0 || globalY > 0)
                ? MacWorldMap433.regionHandle(gridX: gridX, gridY: gridY) : 0
        }
        var maturityLabel: String {
            if flags & 0x02 != 0 { return "Adult" }
            if flags & 0x01 != 0 { return "Moderate" }
            return "General"
        }
    }

    /// requestMapBlocks bounds: order-normalised, clamped 0...65535.
    static func mapBlockBounds(minX: Int, maxX: Int, minY: Int, maxY: Int)
        -> (loX: Int, hiX: Int, loY: Int, hiY: Int) {
        func c(_ v: Int) -> Int { min(max(v, 0), 65535) }
        return (c(min(minX, maxX)), c(max(minX, maxX)),
                c(min(minY, maxY)), c(max(minY, maxY)))
    }

    // Safe slash teleport notices (exact Android strings; blank
    // failure reason defaults, cancellation never converted).
    static func teleportFailedNotice(regionName: String, reason: String?) -> String {
        let r = (reason?.trimmingCharacters(in: .whitespaces).isEmpty == false)
            ? reason! : "Region lookup failed"
        return "Teleport to \"\(regionName)\" failed: \(r)"
    }
    static func teleportCouldNotStartNotice(regionName: String) -> String {
        "Teleport to \"\(regionName)\" could not be started"
    }

    static func pinnedVectorFailures433() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        check("rating", ratingName(access: 13) == "General"
            && ratingName(access: 21) == "Moderate"
            && ratingName(access: 42) == "Adult"
            && ratingName(access: 254) == "Offline"
            && ratingName(access: 255) == "Water"
            && ratingName(access: nil) == "Unknown"
            && ratingName(access: 99) == "Unknown")
        check("online", isBlockOnline(Block(x: 1000, y: 1000, name: "Ahern", access: 13))
            && !isBlockOnline(Block(x: 1000, y: 1000, name: "OfflineSim", access: 254))
            && !isBlockOnline(Block(x: 1000, y: 1000, name: "", access: 255))
            && !isBlockOnline(nil))
        check("handle", regionHandle(gridX: 1000, gridY: 1000)
            == globalToRegionHandle(globalX: 256128, globalY: 256064))
        check("local", globalToLocal(256128) == 128
            && globalToLocal(256000) == 1 && globalToLocal(256255) == 254
            && globalToLocal(-10) == 246)
        check("tileNil", tileUrl(x: 1000, y: 1000, mapServerUrl: nil) == nil
            && tileUrl(x: 1000, y: 1000, mapServerUrl: "   ") == nil
            && tileUrl(x: 1000, y: 1000, mapServerUrl: "javascript:alert(1)") == nil
            && tileUrl(x: 1000, y: 1000, mapServerUrl: "https://user:pass@example.com/map") == nil
            && tileUrl(x: -1, y: 1000, mapServerUrl: "https://map.example.org") == nil)
        check("tileUrl", tileUrl(x: 1000, y: 1001, mapServerUrl: "https://map.example.org/")
            == "https://map.example.org/map-1-1000-1001-objects.jpg"
            && tileUrl(x: 1001, y: 1001, mapServerUrl: "http://127.0.0.1:19000/map", zoomLevel: 2)
            == "http://127.0.0.1:19000/map/map-2-1000-1000-objects.jpg"
            && tileUrl(x: 1001, y: 1001, mapServerUrl: "https://m.example", zoomLevel: 99)
            == "https://m.example/map-8-896-896-objects.jpg")
        let place = DirectoryPlace(globalX: 256120.5, globalY: 256088.25,
                                   globalZ: 28, flags: 0x03)
        check("directory", place.gridX == 1000 && place.gridY == 1000
            && place.localX == 120.5 && place.localZ == 28
            && place.maturityLabel == "Adult"
            && DirectoryPlace(globalX: 0, globalY: 0, globalZ: -5, flags: 0x01).regionHandle == 0
            && DirectoryPlace(globalX: 0, globalY: 0, globalZ: -5, flags: 0x01).maturityLabel == "Moderate"
            && DirectoryPlace(globalX: 1, globalY: 1, globalZ: 9999, flags: 0).localZ == 4096)
        let b = mapBlockBounds(minX: 70000, maxX: -5, minY: 10, maxY: 3)
        check("bounds", b.loX == 0 && b.hiX == 65535 && b.loY == 3 && b.hiY == 10)
        check("notices", teleportFailedNotice(regionName: "Ahern", reason: nil)
            == "Teleport to \"Ahern\" failed: Region lookup failed"
            && teleportFailedNotice(regionName: "Ahern", reason: "nope")
            == "Teleport to \"Ahern\" failed: nope"
            && teleportCouldNotStartNotice(regionName: "Ahern")
            == "Teleport to \"Ahern\" could not be started")
        check("wireIds", parcelInfoRequestLow == 54 && parcelInfoReplyLow == 55
            && eventInfoRequestLow == 179 && eventInfoReplyLow == 180
            && joinGroupRequestLow == 343 && joinGroupReplyLow == 344
            && mapBlockRequestLow == 407)
        return failures
    }
}

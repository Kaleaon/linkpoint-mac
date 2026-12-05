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

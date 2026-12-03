import AppKit
import Foundation
import SwiftUI

// MARK: - Map / radar / logo accessibility (mirror cycle 81, PR #7 + 1440e2c4)
//
// The macOS translation of Android PR #7 (merge `ccfab4bf`, "Fix map
// tile grid semantics, radar spatial summary, and logo 200% font
// scaling & reduced motion") plus the 1440e2c4 enforcement trio's
// view-side half — never a copy of the iOS shell (iOS has its own
// repo and its own leg) and never a copy of the Compose code.
//
// macOS parameters throughout: mouse + keyboard input, multi-window
// resizable desktop UI, menu bar, macOS entitlements/sandbox; the
// map surface is the minimap window (no MAP tab yet, no tile fetch
// — G-U79-8), the radar is the nearby-feed marker list, the logo
// lives on the login window. VoiceOver is the screen reader (no
// TalkBack roles — `NSAccessibility` / SwiftUI accessibility
// modifiers carry the same meaning), and reduced motion is read
// live from `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`
// (the AppKit analogue of Android's animator-duration-scale read;
// the stored `MacAccessibilitySettings.reduceMotion` is a separate
// user override — see MacAccessibility.swift D-A11Y-6).
//
// What PR #7 changed on Android, and what each piece becomes here:
//
//  1. Map tile grid semantics (`MapScreen.kt`): the 5x5 tile grid
//     gets ONE VoiceOver stop — role Image + "5 by 5 region map
//     centered on current region <name>" — the 25 tiles stop
//     announcing individually, and the centre tile carries a
//     reticle ring + a "YOU" badge. On macOS the minimap canvas is
//     a single-region vector drawing (no tile images until the MAP
//     tab lands), so the translation is: the canvas carries the
//     same single summary stop, the centre self marker gains the
//     reticle ring (drawn in `MinimapView.drawMarker`), and the
//     5x5 region grid around the current region becomes a REAL
//     keyboard-navigable grid — 25 focusable tile buttons in the
//     minimap window, arrow keys moving focus between tiles,
//     each tile labelled "Region <x>, <y>" (centre: "YOU — current
//     region <name>"). Tiles never set a waypoint: a tile in
//     another region has no coordinates to aim at, and this shell
//     never invents them (the cross-region waypoint rule).
//  2. Radar spatial summary (`PeopleScreens.kt`): the radar canvas
//     announces "Region radar: <N> avatars nearby, nearest <M>
//     meters <compass>" (8-point compass, distance + bearing from
//     the self position; never a bearing when the self position
//     is unknown). On macOS there is no RadarScreen — the nearby
//     feed is the minimap marker list — so the summary is a pure
//     model over `MacMinimapNearbyAvatar` plus a visible + VoiceOver
//     summary line above the marker list (and in the text-mode
//     MARKERS section). One difference from Android, recorded
//     honestly: Android prefers the avatar's stored `distance`
//     when present; macOS stores no per-avatar distance, so the
//     summary always computes the 3D distance from positions.
//     The strings are otherwise identical, including the
//     "at current position" case (dx == 0, dy == 0).
//  3. Logo 200% font scaling + reduced motion (`LinkpointLogo.kt`,
//     `CrystalLoader.kt`, `LinkpointCrystal.kt`,
//     `TeleportCrystalHero.kt`): the Full lockup's text moves out
//     of the Canvas into composable Text nodes sized from the
//     container width WITHOUT dividing by fontScale, so 200%
//     system text scales linearly and wraps instead of clipping;
//     lockup title/subtitle colours are enforced to 4.5:1 text
//     against bg + surf; the crystal/hero animations freeze to
//     their static frame when reduced motion is on. On macOS
//     there is NO logo view and NO crystal geometry port yet —
//     the mark and the teleport hero are not drawn here, and this
//     file does not invent them. What lands is the pure spec
//     (`MacLinkpointLogoSpec`, `MacCrystalDefaults`) plus the Full
//     lockup as composable Text nodes (`MacLinkpointLogoLockupView`,
//     wired into `LoginView`), which is the piece PR #7 actually
//     changed for 200% scaling. macOS has no Android-style
//     fontScale to divide by, so the translation's guarantee is
//     the same shape as Android's: sizes derive from the
//     container width, nothing ever divides them back down, the
//     text wraps (`.fixedSize(horizontal: false, vertical: true)`)
//     and never clips in a resizable window, and the pure scaling
//     math (linear in fontScale, doubling at 200%) is asserted by
//     the cycle-81 vectors. The reduced-motion gate is the pure
//     `shouldAnimate` + the live `NSWorkspace` read; the crystal
//     mark / teleport hero views that will consult it do not exist
//     yet (open item O81.1).
//
// The 1440e2c4 trio's builder half lives in `MacTheme.swift`
// (statusToken surf2 enforcement + `onColorFor`); this file owns
// only the PR #7 view-side models. No palette token values change
// anywhere in this cycle.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): `Grid` / `.onKeyPress` /
// `@FocusState` / `.accessibilityElement(children:)` shapes, the
// `NSWorkspace` read, and the LoginView wiring.

// MARK: - 1. Map tile grid

/// Pure model for the 5x5 region grid around the current region —
/// Android `MapScreenAccessibility` (`MapScreen.kt`, PR #7),
/// translated to macOS parameters. Foundation-only; the vectors
/// harness transliterates these functions exactly.
enum MacMapGridAccessibility {

    /// The grid is always 5 by 5 regions, centred on the current
    /// region — Android `MapTiles.around(r.gridX, r.gridY, 2)`.
    static let gridSize = 5

    /// The centre-tile badge word — Android
    /// `MapScreenAccessibility.CENTER_BADGE_LABEL`.
    static let centerBadgeLabel = "YOU"

    /// The canvas's single VoiceOver stop when no region is known
    /// yet (never a fake region name or fake coordinates).
    static let noRegionDescription = "Region map — no region yet"

    /// The region name when present and non-blank, else
    /// "<gridX>, <gridY>". Exact Android wording (PR #7 test
    /// pins all three cases).
    static func formatMapGridDescription(regionName: String?, gridX: Int, gridY: Int) -> String {
        "5 by 5 region map centered on current region \(displayName(regionName: regionName, gridX: gridX, gridY: gridY))"
    }

    /// The display name for a region: the trimmed name when
    /// present and non-blank, else its grid coordinates.
    static func displayName(regionName: String?, gridX: Int, gridY: Int) -> String {
        if let name = regionName?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
            return name
        }
        return "\(gridX), \(gridY)"
    }

    /// One tile of the grid. Row 0 is the northernmost row
    /// (gridY + 2); column 0 is the westernmost column
    /// (gridX - 2) — north-up, matching the minimap canvas.
    struct Tile: Hashable {
        var row: Int
        var col: Int
        var gridX: Int
        var gridY: Int
        var isCentre: Bool
    }

    /// All 25 tiles around (`gridX`, `gridY`), row-major.
    static func tilesAround(gridX: Int, gridY: Int) -> [Tile] {
        var tiles: [Tile] = []
        tiles.reserveCapacity(gridSize * gridSize)
        for row in 0..<gridSize {
            for col in 0..<gridSize {
                tiles.append(Tile(
                    row: row,
                    col: col,
                    gridX: gridX + (col - 2),
                    gridY: gridY + (2 - row),
                    isCentre: row == 2 && col == 2))
            }
        }
        return tiles
    }

    /// The centre tile — the current region.
    static func centreTile(gridX: Int, gridY: Int) -> Tile {
        Tile(row: 2, col: 2, gridX: gridX, gridY: gridY, isCentre: true)
    }

    /// The VoiceOver label for one tile. Centre: "YOU — current
    /// region <name>"; any other tile: "Region <x>, <y>". The
    /// centre tile's name falls back to its coordinates, exactly
    /// like the grid description.
    static func tileLabel(tile: Tile, regionName: String?) -> String {
        if tile.isCentre {
            return "YOU — current region \(displayName(regionName: regionName, gridX: tile.gridX, gridY: tile.gridY))"
        }
        return "Region \(tile.gridX), \(tile.gridY)"
    }

    /// Arrow-key directions on the grid.
    enum Direction {
        case up, down, left, right
    }

    /// Move keyboard focus one tile in `direction`, clamping at
    /// the grid edge (focus stays put — it never wraps to the
    /// far side and never leaves the grid).
    static func moveFocus(from tile: Tile, direction: Direction) -> Tile {
        var row = tile.row
        var col = tile.col
        switch direction {
        case .up: row = max(0, row - 1)
        case .down: row = min(gridSize - 1, row + 1)
        case .left: col = max(0, col - 1)
        case .right: col = min(gridSize - 1, col + 1)
        }
        return Tile(
            row: row,
            col: col,
            gridX: tile.gridX + (col - tile.col),
            gridY: tile.gridY - (row - tile.row),
            isCentre: row == 2 && col == 2)
    }
}

// MARK: - 2. Radar spatial summary

/// Pure model for the radar spatial summary — Android
/// `RadarAccessibility` (`PeopleScreens.kt`, PR #7), translated
/// to macOS parameters. Foundation-only; the vectors harness
/// transliterates these functions exactly.
///
/// macOS difference, recorded honestly (see file header): Android
/// prefers the avatar's stored `distance` when present;
/// `MacMinimapNearbyAvatar` carries no stored distance, so the
/// summary always computes the 3D distance from positions.
/// All strings are otherwise identical to Android's.
enum MacRadarAccessibility {

    /// The empty-list summary — Android `RadarAccessibility.EMPTY_SUMMARY`.
    static let emptySummary = "Region radar: 0 other avatars nearby"

    private static let compassDirections = [
        "North", "North-East", "East", "South-East",
        "South", "South-West", "West", "North-West",
    ]

    /// Maps a Second Life horizontal offset (dx East, dy North)
    /// to an 8-point compass bearing. 0° = North (+Y), 90° = East
    /// (+X). Exact Android math: `atan2(dx, dy)`, sector
    /// `floor((normalized + 22.5) / 45) % 8`.
    static func compassBearing(dx: Double, dy: Double) -> String {
        let degrees = atan2(dx, dy) * 180.0 / Double.pi
        let normalized = ((degrees.truncatingRemainder(dividingBy: 360.0)) + 360.0)
            .truncatingRemainder(dividingBy: 360.0)
        let sector = Int(floor((normalized + 22.5) / 45.0)) % 8
        return compassDirections[sector]
    }

    /// "Region radar: <N> avatars nearby, nearest <M> meters
    /// <compass>" — the nearest avatar by 3D distance from the
    /// self position. Never invents a bearing when the self
    /// position is unknown: then the summary carries the distance
    /// only when it can be computed, else the count alone.
    /// A nearest avatar at the self position (dx == 0, dy == 0)
    /// reports "at current position". Distances round to the
    /// nearest metre (`.rounded()`, away from zero — the same
    /// rounding the minimap marker rows already use).
    static func summarizeRadar(
        nearby: [MacMinimapNearbyAvatar],
        selfPosition: (x: Double, y: Double, z: Double)?
    ) -> String {
        if nearby.isEmpty { return emptySummary }

        let countLabel = nearby.count == 1
            ? "1 avatar nearby"
            : "\(nearby.count) avatars nearby"

        let selfPos = selfPosition.flatMap { pos -> (x: Double, y: Double, z: Double)? in
            guard pos.x.isFinite && pos.y.isFinite && pos.z.isFinite else { return nil }
            return pos
        }

        func effectiveDistance(_ avatar: MacMinimapNearbyAvatar) -> Double? {
            guard let selfPos else { return nil }
            let dx = avatar.x - selfPos.x
            let dy = avatar.y - selfPos.y
            let dz = avatar.z - selfPos.z
            return (dx * dx + dy * dy + dz * dz).squareRoot()
        }

        guard let nearest = nearby.min(by: {
            (effectiveDistance($0) ?? Double.greatestFiniteMagnitude)
                < (effectiveDistance($1) ?? Double.greatestFiniteMagnitude)
        }) else {
            return "Region radar: \(countLabel)"
        }

        let nearestDistance = effectiveDistance(nearest)
        guard let selfPos else {
            guard let nearestDistance else { return "Region radar: \(countLabel)" }
            let meters = Int(nearestDistance.rounded())
            let unit = meters == 1 ? "meter" : "meters"
            return "Region radar: \(countLabel), nearest \(meters) \(unit)"
        }

        let dx = nearest.x - selfPos.x
        let dy = nearest.y - selfPos.y
        let meters = Int((nearestDistance ?? (dx * dx + dy * dy).squareRoot()).rounded())
        let unit = meters == 1 ? "meter" : "meters"
        if dx == 0.0 && dy == 0.0 {
            return "Region radar: \(countLabel), nearest \(meters) \(unit) at current position"
        }
        let bearing = compassBearing(dx: dx, dy: dy)
        return "Region radar: \(countLabel), nearest \(meters) \(unit) \(bearing)"
    }
}

// MARK: - 3. Reduced motion + crystal defaults

/// The live reduced-motion read — Android reads
/// `Settings.Global.ANIMATOR_DURATION_SCALE` (0 means reduced
/// motion); macOS reads the system setting live. The stored
/// `MacAccessibilitySettings.reduceMotion` is a separate user
/// override and is NOT consulted here: the crystal/logo gate
/// follows the system, exactly like Android's.
enum MacReducedMotion {
    /// Live system reduced-motion state.
    static var systemReducedMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

/// The crystal animation defaults — Android
/// `CrystalLoaderDefaults` / `LinkpointCrystalDefaults` /
/// `TeleportCrystalHeroDefaults` (PR #7), translated. Pure;
/// the vectors harness asserts the gates. The crystal mark and
/// the teleport hero views that will consult these do not exist
/// on macOS yet (open item O81.1) — the defaults land with the
/// spec so the views cannot be built without them.
enum MacCrystalDefaults {
    /// The loading indicator's description — Android
    /// `CrystalLoaderDefaults.DEFAULT_CONTENT_DESCRIPTION`.
    static let loadingDescription = "Loading"
    /// The crystal mark's description — Android
    /// `LinkpointCrystalDefaults.DEFAULT_CONTENT_DESCRIPTION`.
    static let crystalDescription = "Linkpoint crystal logo"
    /// The teleport hero's description — Android
    /// `TeleportCrystalHeroDefaults.DEFAULT_CONTENT_DESCRIPTION`.
    static let teleportDescription = "Teleport transition progress"
    /// The static frame's convergence progress — Android
    /// `CrystalLoaderDefaults.STATIC_CONVERGENCE_PROGRESS`. Under
    /// reduced motion the loader renders the converged crystal
    /// (progress 1) and starts no animation.
    static let staticConvergenceProgress: Double = 1.0

    /// Pure reduced-motion gate: true when the animator scale is
    /// 0 — Android `CrystalLoaderDefaults.isReducedMotion`.
    /// (On macOS the caller passes 0 when
    /// `MacReducedMotion.systemReducedMotion` is on, 1 otherwise;
    /// the scale itself does not exist here.)
    static func isReducedMotion(animatorDurationScale: Double) -> Bool {
        animatorDurationScale <= 0
    }

    /// True when the crystal may animate: the caller asked for
    /// animation AND reduced motion is off — Android
    /// `LinkpointCrystalDefaults.shouldAnimate`.
    static func shouldAnimate(animated: Bool, reducedMotion: Bool) -> Bool {
        animated && !reducedMotion
    }
}

// MARK: - 4. Logo spec (200% font scaling + reduced motion)

/// The logo lockup spec — Android `LinkpointLogoSpec`
/// (`LinkpointLogo.kt`, PR #7), translated to macOS parameters.
/// Pure; the vectors harness transliterates these functions
/// exactly and asserts the lockup contrast across all 240
/// palette × layout combinations.
enum MacLinkpointLogoSpec {
    /// The mark's description — Android
    /// `LinkpointLogoSpec.DEFAULT_CONTENT_DESCRIPTION`.
    static let defaultContentDescription = "Linkpoint logo"
    /// The Full variant's upgraded description — Android
    /// `LinkpointLogoSpec.DEFAULT_FULL_CONTENT_DESCRIPTION`.
    static let fullContentDescription = "Linkpoint, SecondLife Communicator"
    /// The lockup title — Android `LinkpointLogoSpec.LOCKUP_TITLE`.
    static let lockupTitle = "LINKPOINT"
    /// The lockup subtitle — Android `LinkpointLogoSpec.LOCKUP_SUBTITLE`.
    static let lockupSubtitle = "SECONDLIFE COMMUNICATOR"

    /// Pure reduced-motion gate — Android
    /// `LinkpointLogoSpec.shouldAnimate`: false when `animated`
    /// is false or the system animator scale is 0.
    static func shouldAnimate(animated: Bool, animatorDurationScale: Double) -> Bool {
        animated && animatorDurationScale > 0
    }

    /// Resolves the accessible description for `variant` — Android
    /// `LinkpointLogoSpec.resolveContentDescription`: `nil` stays
    /// `nil` (a decorative logo beside a "Linkpoint" heading emits
    /// no duplicate VoiceOver stop); the default "Linkpoint logo"
    /// upgrades to "Linkpoint, SecondLife Communicator" for the
    /// Full variant.
    static func resolveContentDescription(
        variant: MacLinkpointLogoVariant,
        contentDescription: String?
    ) -> String? {
        guard let contentDescription else { return nil }
        if variant == .full && contentDescription == defaultContentDescription {
            return fullContentDescription
        }
        return contentDescription
    }

    /// Resolves lockup title + subtitle colours from the theme
    /// text tokens (`ink` / `ink2`), enforcing WCAG AA >= 4.5:1
    /// text contrast against both `bg` and `surf` — Android
    /// `LinkpointLogoSpec.resolveLockupTextColours`.
    static func resolveLockupTextColours(
        ink: MacRGB,
        ink2: MacRGB,
        bg: MacRGB,
        surf: MacRGB
    ) -> (title: MacRGB, subtitle: MacRGB) {
        let title = MacColorContrast.ensureMinContrastAgainstBoth(
            ink, bg, surf, minRatio: MacColorContrast.wcagAAText)
        let subtitle = MacColorContrast.ensureMinContrastAgainstBoth(
            ink2, bg, surf, minRatio: MacColorContrast.wcagAAText)
        return (title, subtitle)
    }

    /// Lockup base font sizes in points from the container width
    /// in points, WITHOUT dividing by any font scale — Android
    /// `LinkpointLogoSpec.lockupFontSizesSp`. Dividing by the
    /// system scale was the PR #7 bug (it cancelled the system's
    /// scaling); this function never divides, so system text
    /// scaling applies linearly. A non-finite or non-positive
    /// width falls back to 256 pt.
    static func lockupFontSizes(containerWidthPt: Double) -> (title: Double, subtitle: Double) {
        let effectiveWidth = (containerWidthPt.isFinite && containerWidthPt > 0)
            ? containerWidthPt : 256.0
        let title = min(max(effectiveWidth * 0.074, 14.0), 28.0)
        let subtitle = min(max(effectiveWidth * 0.043, 11.0), 16.0)
        return (title, subtitle)
    }

    /// Effective pixel height of lockup text for a size in points,
    /// a density, and a font scale — Android
    /// `LinkpointLogoSpec.scaledTextPx`. Linear in the scale: at
    /// 200% the height doubles (the vectors assert this).
    static func scaledTextPx(sizePt: Double, density: Double, fontScale: Double) -> Double {
        sizePt * density * fontScale
    }
}

/// The logo variants — Android `LinkpointLogoVariant`. Only the
/// Full variant's lockup is rendered on macOS yet (the Mark's
/// crystal geometry has no macOS port — open item O81.1).
enum MacLinkpointLogoVariant {
    case mark
    case full
}

// MARK: - 5. Logo lockup view (Full variant)

/// The Full lockup as composable Text nodes — Android's PR #7
/// `LinkpointLogo` Full branch, translated: the title and
/// subtitle are real Text (never Canvas-drawn glyphs), sized
/// from the container width by `MacLinkpointLogoSpec` with no
/// font-scale division, wrapping instead of clipping in a
/// resizable window. The crystal mark above the text is NOT
/// rendered here — there is no CrystalGeometry port on macOS
/// (open item O81.1) — so this view is the lockup text only,
/// used on the login window above the grid picker. It carries no
/// animation, so there is nothing for reduced motion to suppress
/// in this view; the gate lives in the spec for the animated
/// mark/hero when they land.
struct MacLinkpointLogoLockupView: View {
    /// The resolved theme the lockup colours come from.
    let resolved: MacResolvedTheme

    var body: some View {
        GeometryReader { geometry in
            let sizes = MacLinkpointLogoSpec.lockupFontSizes(
                containerWidthPt: Double(geometry.size.width))
            let colours = MacLinkpointLogoSpec.resolveLockupTextColours(
                ink: resolved.ink,
                ink2: resolved.ink2,
                bg: resolved.background,
                surf: resolved.surface)
            VStack(spacing: 2) {
                Text(MacLinkpointLogoSpec.lockupTitle)
                    .font(.system(size: CGFloat(sizes.title), weight: .heavy))
                    .foregroundStyle(Color(macRGB: colours.title))
                    .multilineTextAlignment(.center)
                Text(MacLinkpointLogoSpec.lockupSubtitle)
                    .font(.system(size: CGFloat(sizes.subtitle), weight: .medium))
                    .foregroundStyle(Color(macRGB: colours.subtitle))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Wrap, never clip: at 200% text the lockup grows
            // downward inside its fixed frame instead of
            // truncating (the PR #7 fix, in macOS form).
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(MacLinkpointLogoSpec.fullContentDescription)
        }
        .frame(height: 72)
    }
}

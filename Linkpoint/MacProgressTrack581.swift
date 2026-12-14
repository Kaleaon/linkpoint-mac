// MacProgressTrack581.swift
// Mirror cycle 581 (macOS) — Android PR #640 "Add progress
// track tokens to LookResolver and migrate shared kits to
// ThemedCard" (merge e63c6fe3, head 0219763a, 8 files).
// Newest substantive Android landing in b576dba4..e63c6fe3,
// so queued delta PR #589 stays queued.
//
// Origin semantics:
//   LookResolver.trackShapeFor(layout) by look.card:
//     FLAT          -> Rectangle
//     CAP, TONAL    -> Rounded(999) pill
//     CHAMFER       -> CutCorner(max(cornerSmall, 4))
//     BOX           -> cornerSmall == 0 ? Rectangle
//                      : Rounded(cornerSmall)
//     RULE, QUIET   -> same as BOX
//     SOFT          -> cornerSmall >= 10 ? Rounded(999)
//                      : Rounded(max(cornerSmall, 6))
//   ResolvedLook.progressTrackShape = trackShapeFor, and
//   controlBorderWidth = max(borderWidth, 1).
//   ThemedLinearTrack (height 6) / ThemedStackedTrack
//   (height 16, min segment 3): shape override wins, else
//   progressTrackShape; border = controlBorderWidth;
//   linear fill fraction clamped 0...1, drawn only if > 0;
//   stacked segments skip fraction <= 0, each width =
//   min(max(3, clamp(fraction) * width), remaining).
//   Explicit MaterialTheme.shapes overrides at call sites
//   (CacheSettingsSection, TeleportModalSheet) removed.
//   Shared kits migrated raw Surface -> ThemedCard:
//   state block / skeleton list / skeleton detail (icon box
//   badgeShape, diagnostic/detail box tileShape + control
//   border, SkeletonBar progressTrackShape), async failure
//   card + inline banner (semantic error/primary container,
//   content, 45%-alpha accent border when the look has a
//   card border, accent bar), and 6 destination cards
//   (Transactions / OfflineGrid / GridConsole) with
//   one-line ellipsis on inflow/outflow amounts and
//   badgeShape on the 3 Grid Console severity counters.
//   badgeShape: FLAT rectangle; CAP/TONAL pill; CHAMFER
//   cut max(cornerSmall,4); BOX/RULE/QUIET cornerSmall or
//   rectangle at 0; SOFT chips ? pill : max(cornerSmall,6).
//   tileShape: FLAT rectangle; CHAMFER cut 5; CAP
//   rounded(cornerMedium); BOX cornerSmall/rectangle;
//   RULE/QUIET cornerMedium/rectangle; SOFT/TONAL
//   rounded(cornerMedium).
//
// Credited prior macOS work, not duplicated:
// MacLookPrimitives544 (card styles, ThemedCard chrome,
// accent/rule/elevation), MacAsyncState571 (async state
// contract), MacLayoutPacks (17 packs, corner/border
// geometry; no look.card field), MacSettingsThemeStyle
// (settings badge table). No progressTrack/trackShape/
// ThemedCard surface existed on mac main 2ce57ef6.
//
// macOS translation (never an iOS/Android copy): pure
// stateless token + geometry contract shared by every
// window, so a resizable multi-window shell cannot drift
// per window; the app-scoped look resolves once and menu
// bar / toolbar / status-area tracks read the same token.
// Pointer + keyboard: tracks are non-interactive meters
// (VoiceOver value, no focus stop), retry/dismiss stay
// Tab/Cmd-R/Esc reachable per MacAsyncState571. No touch
// target, safe area, or lifecycle surface. Live SwiftUI
// wiring (state kit, destination windows, cache/teleport
// sheets) is G-581-mac-1; UNVERIFIED-ON-APPLE (no Xcode),
// G-581-mac-2. Pack -> look.card mapping for the 17 mac
// packs is still owed with the look registry (only the
// PR #345 deltas are pinned in MacLookPrimitives544), so
// this contract takes card + corners explicitly and
// invents no mapping.
//
// Origin defects not copied: NaN progress/fraction/corner
// propagated through coerceIn/coerceAtLeast into layout
// (here non-finite sanitises to 0); negative height/width
// accepted (here clamped >= 0); stacked min-segment width
// can starve later segments silently — kept as origin
// layout, but the result reports `truncated` so the UI
// can badge it instead of hiding data.

import Foundation

/// Shape token in macOS points (origin dp, same numbers).
enum MacTrackShape581: Equatable {
    case rectangle
    case rounded(radius: Double)
    case cutCorner(radius: Double)
    /// Origin RoundedCornerShape(999.dp).
    case pill
}

enum MacProgressTrack581 {
    static let linearHeight = 6.0
    static let stackedHeight = 16.0
    static let minSegmentWidth = 3.0
    static let pillRadius = 999.0

    static func sanitised(_ value: Double) -> Double {
        value.isFinite ? max(value, 0) : 0
    }

    /// Origin `trackShapeFor`, exact table above.
    static func progressTrackShape(
        card: MacLookCard544, cornerSmall: Double
    ) -> MacTrackShape581 {
        let corner = sanitised(cornerSmall)
        switch card {
        case .flat:
            return .rectangle
        case .cap, .tonal:
            return .pill
        case .chamfer:
            return .cutCorner(radius: max(corner, 4))
        case .box, .rule, .quiet:
            return corner == 0
                ? .rectangle : .rounded(radius: corner)
        case .soft:
            return corner >= 10
                ? .pill : .rounded(radius: max(corner, 6))
        }
    }

    /// Origin `badgeShapeFor` (icon/severity boxes).
    static func badgeShape(
        card: MacLookCard544, cornerSmall: Double,
        chips: Bool
    ) -> MacTrackShape581 {
        let corner = sanitised(cornerSmall)
        switch card {
        case .flat:
            return .rectangle
        case .cap, .tonal:
            return .pill
        case .chamfer:
            return .cutCorner(radius: max(corner, 4))
        case .box, .rule, .quiet:
            return corner == 0
                ? .rectangle : .rounded(radius: corner)
        case .soft:
            return chips
                ? .pill : .rounded(radius: max(corner, 6))
        }
    }

    /// Origin `tileShape` (diagnostic/detail boxes).
    static func tileShape(
        card: MacLookCard544, cornerSmall: Double,
        cornerMedium: Double
    ) -> MacTrackShape581 {
        let small = sanitised(cornerSmall)
        let medium = sanitised(cornerMedium)
        switch card {
        case .flat:
            return .rectangle
        case .chamfer:
            return .cutCorner(radius: 5)
        case .cap, .soft, .tonal:
            return .rounded(radius: medium)
        case .box:
            return small == 0
                ? .rectangle : .rounded(radius: small)
        case .rule, .quiet:
            return medium == 0
                ? .rectangle : .rounded(radius: medium)
        }
    }

    /// Origin `controlBorderWidth = max(borderWidth, 1)`.
    static func controlBorderWidth(
        borderWidth: Double
    ) -> Double {
        max(sanitised(borderWidth), 1)
    }

    struct ResolvedTrack: Equatable {
        let shape: MacTrackShape581
        let borderWidth: Double
        let height: Double
        /// Clamped fill fraction; fill drawn only if > 0.
        let fillFraction: Double
        var drawsFill: Bool { fillFraction > 0 }
    }

    /// ThemedLinearTrack geometry: explicit shape override
    /// wins, else the look's progressTrackShape.
    static func linearTrack(
        progress: Double, card: MacLookCard544,
        cornerSmall: Double, borderWidth: Double,
        height: Double = linearHeight,
        shapeOverride: MacTrackShape581? = nil
    ) -> ResolvedTrack {
        ResolvedTrack(
            shape: shapeOverride ?? progressTrackShape(
                card: card, cornerSmall: cornerSmall),
            borderWidth: controlBorderWidth(
                borderWidth: borderWidth),
            height: sanitised(height),
            fillFraction: progress.isFinite
                ? min(max(progress, 0), 1) : 0)
    }

    struct StackedSegment: Equatable {
        let index: Int
        let x: Double
        let width: Double
    }

    struct StackedTrack: Equatable {
        let shape: MacTrackShape581
        let borderWidth: Double
        let height: Double
        let segments: [StackedSegment]
        /// True when min-width/overflow hid a segment
        /// (origin hid this; defect fix, see header).
        let truncated: Bool
    }

    /// ThemedStackedTrack geometry, origin order: skip
    /// fraction <= 0, width = min(max(minSegment,
    /// clamp(fraction) * total), remaining).
    static func stackedTrack(
        fractions: [Double], totalWidth: Double,
        card: MacLookCard544, cornerSmall: Double,
        borderWidth: Double,
        height: Double = stackedHeight,
        minSegment: Double = minSegmentWidth,
        shapeOverride: MacTrackShape581? = nil
    ) -> StackedTrack {
        let total = sanitised(totalWidth)
        let floorWidth = sanitised(minSegment)
        var cursor = 0.0
        var segments: [StackedSegment] = []
        var truncated = false
        for (index, fraction) in fractions.enumerated() {
            guard fraction.isFinite, fraction > 0 else {
                continue
            }
            if cursor >= total {
                truncated = true
                continue
            }
            let raw = min(fraction, 1) * total
            let width = min(
                max(floorWidth, raw), total - cursor)
            if width > 0 {
                segments.append(StackedSegment(
                    index: index, x: cursor, width: width))
                cursor += width
            }
        }
        return StackedTrack(
            shape: shapeOverride ?? progressTrackShape(
                card: card, cornerSmall: cornerSmall),
            borderWidth: controlBorderWidth(
                borderWidth: borderWidth),
            height: sanitised(height),
            segments: segments, truncated: truncated)
    }

    // MARK: ThemedCard kit migration (PR #640)

    /// Which themed surface a migrated kit element uses.
    /// Raw bordered Surface is forbidden in migrated kits.
    enum KitSurface581: Equatable {
        case themedCard
        case badgeBox
        case tileBox
        case skeletonBar
        case severityBadge
    }

    static func kitShape(
        _ surface: KitSurface581, card: MacLookCard544,
        cornerSmall: Double, cornerMedium: Double,
        chips: Bool
    ) -> MacTrackShape581? {
        switch surface {
        case .themedCard:
            // Card shape/chrome: MacLookPrimitives544.
            return nil
        case .badgeBox, .severityBadge:
            return badgeShape(
                card: card, cornerSmall: cornerSmall,
                chips: chips)
        case .tileBox:
            return tileShape(
                card: card, cornerSmall: cornerSmall,
                cornerMedium: cornerMedium)
        case .skeletonBar:
            return progressTrackShape(
                card: card, cornerSmall: cornerSmall)
        }
    }

    /// Async failure/banner chrome: semantic container +
    /// accent, border only when the look has a card
    /// border, at controlBorderWidth and 45% accent alpha.
    struct BannerChrome581: Equatable {
        let isError: Bool
        let borderWidth: Double?
        let borderAlpha: Double
        let hasAccentBar: Bool
    }

    static func bannerChrome(
        isError: Bool, lookHasCardBorder: Bool,
        borderWidth: Double
    ) -> BannerChrome581 {
        BannerChrome581(
            isError: isError,
            borderWidth: lookHasCardBorder
                ? controlBorderWidth(
                    borderWidth: borderWidth) : nil,
            borderAlpha: 0.45, hasAccentBar: true)
    }

    /// Destination inflow/outflow cards: one-line ellipsis
    /// always; compact leading pad only under the CAP/FLAT
    /// accent bars that eat into the two-column layout.
    struct AmountCard581: Equatable {
        let maxLines: Int
        let ellipsises: Bool
        let compactLeadingPad: Bool
    }

    static func amountCard(
        card: MacLookCard544
    ) -> AmountCard581 {
        AmountCard581(
            maxLines: 1, ellipsises: true,
            compactLeadingPad: card == .cap || card == .flat)
    }
}

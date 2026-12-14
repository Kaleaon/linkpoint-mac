// MacProgressTrack581TestVectors.swift
// Golden checks for mirror cycle 581 (Android PR #640
// progress track tokens + ThemedCard kit migration).
// Pure data + self-check; mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacProgressTrack581TestVectors {
    typealias Shape = MacTrackShape581
    typealias Track = MacProgressTrack581

    /// Returns failing check names; empty means all pass.
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }

        // trackShapeFor table, every card style.
        check(Track.progressTrackShape(
            card: .flat, cornerSmall: 12) == .rectangle,
            "flat-rectangle")
        check(Track.progressTrackShape(
            card: .cap, cornerSmall: 0) == .pill, "cap-pill")
        check(Track.progressTrackShape(
            card: .tonal, cornerSmall: 2) == .pill,
            "tonal-pill")
        check(Track.progressTrackShape(
            card: .chamfer, cornerSmall: 2)
            == .cutCorner(radius: 4), "chamfer-floor-4")
        check(Track.progressTrackShape(
            card: .chamfer, cornerSmall: 9)
            == .cutCorner(radius: 9), "chamfer-corner")
        for card in [MacLookCard544.box, .rule, .quiet] {
            check(Track.progressTrackShape(
                card: card, cornerSmall: 0) == .rectangle,
                "\(card)-zero-rectangle")
            check(Track.progressTrackShape(
                card: card, cornerSmall: 3)
                == .rounded(radius: 3), "\(card)-rounded")
        }
        check(Track.progressTrackShape(
            card: .soft, cornerSmall: 10) == .pill,
            "soft-10-pill")
        check(Track.progressTrackShape(
            card: .soft, cornerSmall: 9)
            == .rounded(radius: 9), "soft-9-rounded")
        check(Track.progressTrackShape(
            card: .soft, cornerSmall: 2)
            == .rounded(radius: 6), "soft-floor-6")
        // Defect fix: non-finite/negative corners sanitise.
        check(Track.progressTrackShape(
            card: .box, cornerSmall: .nan) == .rectangle,
            "nan-corner")
        check(Track.progressTrackShape(
            card: .chamfer, cornerSmall: -5)
            == .cutCorner(radius: 4), "negative-corner")

        // badgeShape / tileShape spot table.
        check(Track.badgeShape(
            card: .soft, cornerSmall: 2, chips: true)
            == .pill, "badge-soft-chips-pill")
        check(Track.badgeShape(
            card: .soft, cornerSmall: 2, chips: false)
            == .rounded(radius: 6), "badge-soft-floor-6")
        check(Track.tileShape(
            card: .chamfer, cornerSmall: 9, cornerMedium: 9)
            == .cutCorner(radius: 5), "tile-chamfer-5")
        check(Track.tileShape(
            card: .cap, cornerSmall: 0, cornerMedium: 14)
            == .rounded(radius: 14), "tile-cap-medium")
        check(Track.tileShape(
            card: .rule, cornerSmall: 9, cornerMedium: 0)
            == .rectangle, "tile-rule-zero")

        // controlBorderWidth floor of 1.
        check(Track.controlBorderWidth(borderWidth: 0) == 1,
            "border-floor")
        check(Track.controlBorderWidth(borderWidth: 1.5)
            == 1.5, "border-kept")
        check(Track.controlBorderWidth(borderWidth: .nan)
            == 1, "border-nan")

        // Linear track: default shape, override wins,
        // clamp, NaN -> no fill.
        let linear = Track.linearTrack(
            progress: 0.25, card: .cap, cornerSmall: 0,
            borderWidth: 0)
        check(linear.shape == .pill && linear.height == 6
            && linear.borderWidth == 1
            && linear.fillFraction == 0.25
            && linear.drawsFill, "linear-default")
        let overridden = Track.linearTrack(
            progress: 2, card: .cap, cornerSmall: 0,
            borderWidth: 2, shapeOverride: .rectangle)
        check(overridden.shape == .rectangle
            && overridden.fillFraction == 1,
            "linear-override-clamp")
        let nanLinear = Track.linearTrack(
            progress: .nan, card: .box, cornerSmall: 3,
            borderWidth: 1)
        check(nanLinear.fillFraction == 0
            && !nanLinear.drawsFill, "linear-nan")

        // Stacked track: skip <= 0, min width, cap at
        // remaining, truncation reported.
        let stacked = Track.stackedTrack(
            fractions: [0.5, 0, -1, 0.25], totalWidth: 100,
            card: .flat, cornerSmall: 0, borderWidth: 1)
        check(stacked.height == 16
            && stacked.shape == .rectangle
            && stacked.segments.count == 2
            && stacked.segments[0].width == 50
            && stacked.segments[1].x == 50
            && stacked.segments[1].width == 25
            && !stacked.truncated, "stacked-basic")
        let tiny = Track.stackedTrack(
            fractions: [0.001, 0.001], totalWidth: 100,
            card: .box, cornerSmall: 3, borderWidth: 1)
        check(tiny.segments.map(\.width) == [3, 3],
            "stacked-min-width")
        let over = Track.stackedTrack(
            fractions: [0.8, 0.8, 0.8], totalWidth: 100,
            card: .box, cornerSmall: 3, borderWidth: 1)
        check(over.segments.count == 2
            && over.segments[1].width == 20
            && over.truncated, "stacked-truncated")
        let nanStacked = Track.stackedTrack(
            fractions: [.nan, 0.5], totalWidth: 100,
            card: .box, cornerSmall: 3, borderWidth: 1)
        check(nanStacked.segments.count == 1
            && nanStacked.segments[0].index == 1,
            "stacked-nan-skip")

        // Kit migration surfaces + banner + amount card.
        check(Track.kitShape(
            .skeletonBar, card: .cap, cornerSmall: 0,
            cornerMedium: 0, chips: false) == .pill,
            "kit-skeleton-track")
        check(Track.kitShape(
            .themedCard, card: .cap, cornerSmall: 0,
            cornerMedium: 0, chips: false) == nil,
            "kit-card-544")
        let banner = Track.bannerChrome(
            isError: true, lookHasCardBorder: true,
            borderWidth: 0)
        check(banner.borderWidth == 1
            && banner.borderAlpha == 0.45
            && banner.hasAccentBar, "banner-border")
        check(Track.bannerChrome(
            isError: false, lookHasCardBorder: false,
            borderWidth: 2).borderWidth == nil,
            "banner-no-border")
        check(Track.amountCard(card: .cap)
            .compactLeadingPad, "amount-cap-pad")
        check(!Track.amountCard(card: .box)
            .compactLeadingPad
            && Track.amountCard(card: .box).ellipsises,
            "amount-box-ellipsis")

        return failed
    }
}

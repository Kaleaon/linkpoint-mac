import SwiftUI

// MARK: - Radar scope 4-pack style branches (mirror cycle 351, Android a60b1d1c)
//
// The macOS translation of the `RadarScreen` 4-pack style
// branches in Android `PeopleScreens.kt` (+208/−13 in
// `a60b1d1c` — all six hunks live inside `RadarScreen`,
// :462–:890): the scope frame (shape / surface / border /
// black backdrop veil), the canvas frame + crosshairs, the
// per-pack scope reticles, and the say/shout rings + heading
// cone + sweep rim/ray. Third bounded piece (R3) of the §1c
// remainder split R1..R5 decided in cycle 349 (D348-18):
// R1 SettingsThemeStyle (cycle 349), R2 AppearancePicker
// (cycle 350), R3 this file, R4 MoreScreens, R5
// DesignPackShells + Root dispatch + CRT riders.
//
// macOS parameters throughout: mouse + keyboard input,
// multi-window resizable desktop UI, menu bar, macOS
// entitlements/sandbox — a TRANSLATION, never a copy of the
// Android Compose code or of the iOS shell (iOS has its own
// repo and its own leg; iOS `RadarParity.swift` is data-only
// and carries no RadarScreen view either).
//
// What is NOT here (scope negatives, D-C351-10):
// - No `RadarScreen` host exists on macOS yet
//   (`MacMapRadarLogoAccessibility.swift`: the nearby feed is
//   the minimap marker list; the radar spatial summary is a
//   pure model). `MacRadarScopeView` is therefore UNMOUNTED
//   this cycle — it is the scope dressing, ready to mount
//   when the People/Radar surface lands; the R5 Root
//   dispatch work owns the mount. It is NOT grafted onto
//   `MinimapView`: the minimap is the map surface with its
//   own cycle-141 range rings, a different surface with
//   different semantics.
// - No avatar dots, no self dot, no tap-to-teleport /
//   walk-to handling, no profile dialogs, no FilterChips —
//   all pre-existing RadarScreen behaviour outside the
//   4-pack branches. Tap geometry already lives in
//   `MacRadarMap` (cycle 184); marker drawing already lives
//   in `MinimapView`.
// - No map-backdrop tile fetch (no tile URL on macOS yet);
//   see D-C351-3 on the backdrop veil.
// - No `setMovement`, no forward/back dispatch, no pad, no
//   joystick state (D-C351-10).
//
// Colour mapping (established precedent, not invented here):
// Android `cs.onSurface` → macOS `theme.ink`
// (`MacNavChromeGeometry.swift:71–72`); `cs.outline` in this
// file is `cs.outlineVariant` → `theme.outlineVariant`;
// `cs.surfaceContainer` → `theme.surface`,
// `cs.surfaceContainerLow` → `theme.surfaceLow`
// (D-C353-1, mirror cycle 353 — SUPERSEDES D-C350-6, which
// mapped Low → `surface2`). Angles: Android `drawArc` startAngle is
// degrees clockwise from 3 o'clock with y down; SwiftUI
// `Path.addArc` in a y-down Canvas measures the same way,
// so `startAngle = yawDeg − 25`, `endAngle = yawDeg + 25`,
// `clockwise: true` — see the FIRST XCODE BUILD checklist.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): the `StrokeStyle`
// dash form for the shout ring (`dash: [8, 6]` — no dashed
// stroke exists anywhere else in this tree yet, so the
// spelling is unchecked); the wedge `addArc` direction
// convention above (verify the cone points along the
// heading, not mirrored); the `MacRadarScopeView` Canvas
// closure compiles against the `GraphicsContext` API used
// here (`stroke` with `StrokeStyle`, `fill` with a closed
// arc path). The style tables are Foundation-only and
// vector-verified.

/// Radar scope geometry + style, as pure data — a verbatim
/// port of the `when (navChrome)` switches in Android
/// `PeopleScreens.kt` `RadarScreen`. Every function is
/// exhaustive over `MacNavChrome` (12 cases) and pure: same
/// inputs, same outputs, no views, no session. All numbers
/// are Android's, in points (dp == pt at 1×).
enum MacRadarScopeStyle {

    // MARK: Ranges (Android `RadarAccessibility`)

    /// Say range, metres — `SAY_RANGE_METERS = 20f`.
    static let sayRangeMeters: Double = 20
    /// Shout range, metres — `SHOUT_RANGE_METERS = 96f`.
    static let shoutRangeMeters: Double = 96

    /// Say-ring radius for a canvas width — Android
    /// `(SAY / REGION) * size.width` (`:760`).
    static func sayRadius(canvasWidth: CGFloat) -> CGFloat {
        CGFloat(sayRangeMeters / Double(MacRadarMap.regionSizeMeters)) * canvasWidth
    }

    /// Shout-ring radius for a canvas width — Android
    /// `(SHOUT / REGION) * size.width` (`:761`).
    static func shoutRadius(canvasWidth: CGFloat) -> CGFloat {
        CGFloat(shoutRangeMeters / Double(MacRadarMap.regionSizeMeters)) * canvasWidth
    }

    // MARK: Scope frame (Android `:536–575`)

    /// Scope centre — Android `Offset(size.width / 2f,
    /// size.height / 2f)`.
    static func scopeCenter(size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2, y: size.height / 2)
    }

    /// Scope radius — Android `min(size.width, size.height)
    /// * 0.46f`.
    static func scopeRadius(size: CGSize) -> CGFloat {
        min(size.width, size.height) * 0.46
    }

    /// Frame colour — Android `:617–623`: PIP_BOY primary
    /// α0.72, STARGATE_COMMAND primary α0.52, LIQUID_GLASS
    /// onSurface α0.24, M3_EXPRESSIVE primary α0.42, else
    /// outline (the parent's `drawRect(outline, …)`).
    static func frameFill(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .pipBoy: return MacChromeFill(color: theme.primary, alpha: 0.72)
        case .stargateCommand: return MacChromeFill(color: theme.primary, alpha: 0.52)
        case .liquidGlass: return MacChromeFill(color: theme.ink, alpha: 0.24)
        case .m3Expressive: return MacChromeFill(color: theme.primary, alpha: 0.42)
        default: return MacChromeFill(color: theme.outlineVariant, alpha: 1.0)
        }
    }

    /// Frame stroke width — Android `:625`: 2.5 iff
    /// M3_EXPRESSIVE, else 2.0.
    static func frameWidth(chrome: MacNavChrome) -> CGFloat {
        chrome == .m3Expressive ? 2.5 : 2.0
    }

    /// Crosshair colour — Android `:627–633`: PIP_BOY
    /// primary α0.42 (CRT on) / α0.30 (CRT off),
    /// STARGATE_COMMAND primary α0.34, LIQUID_GLASS
    /// onSurface α0.20, else outline α0.35 (the parent's
    /// `outline.copy(alpha = 0.35f)`).
    static func crosshairFill(
        chrome: MacNavChrome,
        theme: MacResolvedTheme,
        crtEnabled: Bool
    ) -> MacChromeFill {
        switch chrome {
        case .pipBoy: return MacChromeFill(color: theme.primary, alpha: crtEnabled ? 0.42 : 0.30)
        case .stargateCommand: return MacChromeFill(color: theme.primary, alpha: 0.34)
        case .liquidGlass: return MacChromeFill(color: theme.ink, alpha: 0.20)
        default: return MacChromeFill(color: theme.outlineVariant, alpha: 0.35)
        }
    }

    /// Scope-frame corner radius — Android `radarShape`:
    /// `MaterialTheme.shapes.medium` for LIQUID_GLASS /
    /// M3_EXPRESSIVE, `shapes.small` otherwise (D-C351-2).
    /// macOS has no theme-level shape tokens, so the pack's
    /// own radii carry the distinction: medium →
    /// `layout.cornerMedium`, small → `layout.cornerSmall`.
    static func radarCornerRadius(layout: MacLayoutPack) -> CGFloat {
        switch layout.navChrome {
        case .liquidGlass, .m3Expressive: return layout.cornerMedium
        default: return layout.cornerSmall
        }
    }

    /// Scope-frame surface colour — Android `:541–546`:
    /// PIP_BOY / BOTTOM_TERMINAL → background;
    /// LIQUID_GLASS → surfaceContainerLow α0.78;
    /// M3_EXPRESSIVE → surfaceContainer; else
    /// surfaceContainerLow.
    static func surfaceFill(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .pipBoy, .bottomTerminal:
            return MacChromeFill(color: theme.background, alpha: 1.0)
        case .liquidGlass:
            return MacChromeFill(color: theme.surfaceLow, alpha: 0.78)
        case .m3Expressive:
            return MacChromeFill(color: theme.surface, alpha: 1.0)
        default:
            return MacChromeFill(color: theme.surfaceLow, alpha: 1.0)
        }
    }

    /// Scope-frame border — Android `:547–553`: PIP_BOY
    /// 1.5pt primary α0.78, STARGATE_COMMAND 1.5pt primary
    /// α0.58, LIQUID_GLASS 1pt onSurface α0.22,
    /// M3_EXPRESSIVE 1.25pt primary α0.45, else 1pt outline.
    static func border(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeBorder {
        switch chrome {
        case .pipBoy:
            return MacChromeBorder(width: 1.5, fill: MacChromeFill(color: theme.primary, alpha: 0.78))
        case .stargateCommand:
            return MacChromeBorder(width: 1.5, fill: MacChromeFill(color: theme.primary, alpha: 0.58))
        case .liquidGlass:
            return MacChromeBorder(width: 1.0, fill: MacChromeFill(color: theme.ink, alpha: 0.22))
        case .m3Expressive:
            return MacChromeBorder(width: 1.25, fill: MacChromeFill(color: theme.primary, alpha: 0.45))
        default:
            return MacChromeBorder(width: 1.0, fill: MacChromeFill(color: theme.outlineVariant, alpha: 1.0))
        }
    }

    /// Map-backdrop veil alpha — Android `:577`: black
    /// α0.54 iff PIP_BOY, else α0.42 (D-C351-3: the veil
    /// belongs to the map-backdrop layer, which does not
    /// exist on macOS yet; the table is ported verbatim and
    /// the mount site applies it over its backdrop when one
    /// lands — `MacRadarScopeView` does not paint it).
    static func backgroundOverlayAlpha(chrome: MacNavChrome) -> Double {
        chrome == .pipBoy ? 0.54 : 0.42
    }

    // MARK: Per-pack scope reticles (Android `:640–758`)

    /// PIP_BOY phosphor perimeter ring alpha — Android
    /// `:643`: α0.32 (CRT on) / α0.22 (CRT off), stroke 1.4.
    static func pipBoyRingAlpha(crtEnabled: Bool) -> Double {
        crtEnabled ? 0.32 : 0.22
    }

    /// PIP_BOY perimeter ring stroke width — 1.4pt.
    static let pipBoyRingWidth: CGFloat = 1.4

    /// PIP_BOY tick ring: 16 ticks at 22.5° steps; cardinal
    /// (every 4th) 9pt long / 2pt wide / α0.72, minor 4.5pt
    /// long / 1.2pt wide / α0.38 (Android `:651–666`).
    static let pipBoyTickCount = 16
    static let pipBoyTickStepDegrees: Double = 22.5
    static let pipBoyCardinalTickLength: CGFloat = 9
    static let pipBoyMinorTickLength: CGFloat = 4.5
    static let pipBoyCardinalTickWidth: CGFloat = 2
    static let pipBoyMinorTickWidth: CGFloat = 1.2
    static let pipBoyCardinalTickAlpha: Double = 0.72
    static let pipBoyMinorTickAlpha: Double = 0.38

    /// PIP_BOY grid ticks: steps 1...7 skipping 4, at
    /// `size * step / 8`, ±4pt, α0.45, 1.2pt wide (Android
    /// `:667–688`).
    static let pipBoyGridTickHalfLength: CGFloat = 4
    static let pipBoyGridTickAlpha: Double = 0.45
    static let pipBoyGridTickWidth: CGFloat = 1.2

    /// STARGATE_COMMAND dial ring — Android `:692–697`:
    /// primary α0.36, stroke 1.75.
    static let stargateRingAlpha: Double = 0.36
    static let stargateRingWidth: CGFloat = 1.75

    /// STARGATE_COMMAND chevron dial: 7 chevrons starting
    /// at −90°, outer `scopeRadius + 4`, inner
    /// `scopeRadius − 8`; index 0 is primary 3.2pt wide,
    /// the rest secondary α0.85, 2.2pt wide (Android
    /// `:698–713`).
    static let stargateChevronCount = 7
    static let stargateChevronStartDegrees: Double = -90
    static let stargateChevronOuterOffset: CGFloat = 4
    static let stargateChevronInnerOffset: CGFloat = 8
    static let stargateChevronPrimaryWidth: CGFloat = 3.2
    static let stargateChevronSecondaryWidth: CGFloat = 2.2
    static let stargateChevronSecondaryAlpha: Double = 0.85

    /// STARGATE_COMMAND corner brackets: 14pt legs, primary
    /// α0.85, 2.5pt wide (Android `:714–728`).
    static let stargateBracketLength: CGFloat = 14
    static let stargateBracketAlpha: Double = 0.85
    static let stargateBracketWidth: CGFloat = 2.5

    /// LIQUID_GLASS halo ring — Android `:731–738`: primary
    /// α0.14, stroke 5pt.
    static let liquidHaloAlpha: Double = 0.14
    static let liquidHaloWidth: CGFloat = 5

    /// LIQUID_GLASS scope ring — Android `:739–745`:
    /// onSurface α0.24, stroke 1.2pt.
    static let liquidRingAlpha: Double = 0.24
    static let liquidRingWidth: CGFloat = 1.2

    /// LIQUID_GLASS say-ring halo — Android `:775–782`:
    /// primary α0.16, stroke 6pt.
    static let liquidSayHaloAlpha: Double = 0.16
    static let liquidSayHaloWidth: CGFloat = 6

    /// M3_EXPRESSIVE tonal ring fill — Android `:748–754`:
    /// primaryContainer α0.14 (filled, no stroke).
    static let m3RingFillAlpha: Double = 0.14

    /// M3_EXPRESSIVE scope ring — Android `:755–761`:
    /// primary α0.34, stroke 2pt.
    static let m3RingAlpha: Double = 0.34
    static let m3RingWidth: CGFloat = 2

    /// M3_EXPRESSIVE say-ring fill — Android `:783–789`:
    /// primaryContainer α0.18 (filled, no stroke).
    static let m3SayFillAlpha: Double = 0.18

    // MARK: Say / shout rings + heading cone (Android `:762–858`)

    /// Shout-ring alpha — Android `:765`: tertiary α0.52
    /// iff PIP_BOY, else α0.42 (the parent's 0.42).
    static func shoutRingAlpha(chrome: MacNavChrome) -> Double {
        chrome == .pipBoy ? 0.52 : 0.42
    }

    /// Shout-ring stroke width — Android `:769–772`: 2pt
    /// iff M3_EXPRESSIVE, else 1.5pt.
    static func shoutRingWidth(chrome: MacNavChrome) -> CGFloat {
        chrome == .m3Expressive ? 2.0 : 1.5
    }

    /// Shout-ring dash — Android `:771`: `floatArrayOf(8f,
    /// 6f)` (8 on, 6 off).
    static let shoutRingDash: [CGFloat] = [8, 6]

    /// Say-ring alpha — Android `:791`: primary α0.85 iff
    /// PIP_BOY, else α0.65 (the parent's 0.65).
    static func sayRingAlpha(chrome: MacNavChrome) -> Double {
        chrome == .pipBoy ? 0.85 : 0.65
    }

    /// Say-ring stroke width — Android `:795`: 2.4pt iff
    /// M3_EXPRESSIVE, else 1.75pt.
    static func sayRingWidth(chrome: MacNavChrome) -> CGFloat {
        chrome == .m3Expressive ? 2.4 : 1.75
    }

    /// Heading-cone radius — Android `:799`: `(sayRadius *
    /// 1.45f).coerceAtLeast(24f)`.
    static func coneRadius(sayRadius: CGFloat) -> CGFloat {
        max(sayRadius * 1.45, 24)
    }

    /// Heading degrees from body yaw — Android `:800`:
    /// `-Math.toDegrees(bodyYawRadians)`.
    static func yawDegrees(bodyYawRadians: Double) -> Double {
        -bodyYawRadians * 180 / Double.pi
    }

    /// Heading-cone half-angle — Android `:802–808`: the
    /// 50° FOV wedge is `startAngle = yawDeg − 25`,
    /// `sweepAngle = 50`.
    static let coneHalfAngleDegrees: Double = 25
    /// Heading-cone sweep — 50°.
    static let coneSweepDegrees: Double = 50

    /// Heading-cone fill alpha — Android `:801–807`:
    /// PIP_BOY α0.34 (CRT on) / α0.26 (CRT off),
    /// STARGATE_COMMAND α0.30, LIQUID_GLASS α0.22,
    /// M3_EXPRESSIVE α0.32, else α0.26 (the parent's 0.26).
    static func coneAlpha(chrome: MacNavChrome, crtEnabled: Bool) -> Double {
        switch chrome {
        case .pipBoy: return crtEnabled ? 0.34 : 0.26
        case .stargateCommand: return 0.30
        case .liquidGlass: return 0.22
        case .m3Expressive: return 0.32
        default: return 0.26
        }
    }

    /// Whether the cone carries the sweep arc rim + leading
    /// vector ray — Android `:809`: PIP_BOY or
    /// STARGATE_COMMAND only.
    static func hasSweepRim(chrome: MacNavChrome) -> Bool {
        chrome == .pipBoy || chrome == .stargateCommand
    }

    /// Sweep arc rim — Android `:812–821`: primary α0.82,
    /// stroke 1.75pt.
    static let sweepRimAlpha: Double = 0.82
    static let sweepRimWidth: CGFloat = 1.75

    /// Leading vector ray — Android `:822–835`: primary
    /// α0.90, stroke 1.75pt.
    static let vectorRayAlpha: Double = 0.90
    static let vectorRayWidth: CGFloat = 1.75
}

// MARK: - Radar scope view

/// The radar scope dressing — frame, crosshairs, per-pack
/// reticle, say/shout rings, heading cone — drawn with
/// SwiftUI Canvas from `MacRadarScopeStyle`. The mount site
/// supplies the pack (`layout`), the resolved theme, the CRT
/// preference, the self position already converted to canvas
/// coordinates (`MacRadarMap.regionCoordsToCanvasOffset`),
/// and the heading in degrees (`MacRadarScopeStyle
/// .yawDegrees(bodyYawRadians:)`); `selfPoint == nil` draws
/// the frame + reticle only (no rings, no cone — Android
/// gates both on `me != null`), and `yawDegrees == nil`
/// draws the rings without the cone (the macOS yaw provider
/// is nil until a 3D view exists — the honest nil, not a
/// guessed heading).
///
/// UNMOUNTED this cycle (D-C351-4): no RadarScreen host
/// exists on macOS yet, so no view mounts this one; the R5
/// Root dispatch work owns the mount.
struct MacRadarScopeView: View {
    let layout: MacLayoutPack
    let theme: MacResolvedTheme
    /// CRT preference — `MacAppearanceSettings
    /// .crtEffectsEnabled`, default `true` (cycle 350).
    let crtEnabled: Bool
    /// Self position in canvas coordinates, or nil when the
    /// self position has not arrived.
    let selfPoint: CGPoint?
    /// Heading in degrees, or nil when no yaw provider
    /// exists yet.
    let yawDegrees: Double?
    /// VoiceOver label for the whole scope, e.g. the radar
    /// spatial summary; empty suppresses the label.
    let accessibilityLabel: String

    var body: some View {
        let chrome = layout.navChrome
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let centre = MacRadarScopeStyle.scopeCenter(size: size)
            let scopeRadius = MacRadarScopeStyle.scopeRadius(size: size)
            let primary = theme.primary

            func line(_ from: CGPoint, _ to: CGPoint, _ color: MacRGB, _ width: CGFloat, _ alpha: Double = 1.0) {
                var path = Path()
                path.move(to: from)
                path.addLine(to: to)
                context.stroke(path, with: .color(Color(macRGB: color).opacity(alpha)), lineWidth: width)
            }
            func circleStroke(_ center: CGPoint, _ radius: CGFloat, _ color: MacRGB, _ width: CGFloat, _ alpha: Double = 1.0) {
                context.stroke(
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(Color(macRGB: color).opacity(alpha)),
                    lineWidth: width)
            }
            func circleFill(_ center: CGPoint, _ radius: CGFloat, _ color: MacRGB, _ alpha: Double = 1.0) {
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(Color(macRGB: color).opacity(alpha)))
            }

            // Scope frame — Android `drawRect(frameColor,
            // Stroke(...))` over the whole canvas.
            let frame = MacRadarScopeStyle.frameFill(chrome: chrome, theme: theme)
            context.stroke(
                Path(CGRect(x: 0, y: 0, width: w, height: h)),
                with: .color(frame.swiftUIColor),
                lineWidth: MacRadarScopeStyle.frameWidth(chrome: chrome))

            // Quadrant crosshairs — 1pt, through the centre.
            let crosshair = MacRadarScopeStyle.crosshairFill(chrome: chrome, theme: theme, crtEnabled: crtEnabled)
            line(CGPoint(x: w / 2, y: 0), CGPoint(x: w / 2, y: h), crosshair.color, 1, crosshair.alpha)
            line(CGPoint(x: 0, y: h / 2), CGPoint(x: w, y: h / 2), crosshair.color, 1, crosshair.alpha)

            // Per-pack scope reticles.
            switch chrome {
            case .pipBoy:
                circleStroke(centre, scopeRadius, primary, MacRadarScopeStyle.pipBoyRingWidth, MacRadarScopeStyle.pipBoyRingAlpha(crtEnabled: crtEnabled))
                for i in 0..<MacRadarScopeStyle.pipBoyTickCount {
                    let angle = Double(i) * MacRadarScopeStyle.pipBoyTickStepDegrees * Double.pi / 180
                    let isCardinal = i % 4 == 0
                    let tickLen = isCardinal ? MacRadarScopeStyle.pipBoyCardinalTickLength : MacRadarScopeStyle.pipBoyMinorTickLength
                    let inner = scopeRadius - tickLen
                    let cosA = cos(angle)
                    let sinA = sin(angle)
                    line(
                        CGPoint(x: centre.x + cosA * inner, y: centre.y + sinA * inner),
                        CGPoint(x: centre.x + cosA * scopeRadius, y: centre.y + sinA * scopeRadius),
                        primary,
                        isCardinal ? MacRadarScopeStyle.pipBoyCardinalTickWidth : MacRadarScopeStyle.pipBoyMinorTickWidth,
                        isCardinal ? MacRadarScopeStyle.pipBoyCardinalTickAlpha : MacRadarScopeStyle.pipBoyMinorTickAlpha)
                }
                for step in 1...7 where step != 4 {
                    let tx = w * CGFloat(step) / 8
                    let ty = h * CGFloat(step) / 8
                    let half = MacRadarScopeStyle.pipBoyGridTickHalfLength
                    line(CGPoint(x: tx, y: centre.y - half), CGPoint(x: tx, y: centre.y + half), primary, MacRadarScopeStyle.pipBoyGridTickWidth, MacRadarScopeStyle.pipBoyGridTickAlpha)
                    line(CGPoint(x: centre.x - half, y: ty), CGPoint(x: centre.x + half, y: ty), primary, MacRadarScopeStyle.pipBoyGridTickWidth, MacRadarScopeStyle.pipBoyGridTickAlpha)
                }
            case .stargateCommand:
                circleStroke(centre, scopeRadius, primary, MacRadarScopeStyle.stargateRingWidth, MacRadarScopeStyle.stargateRingAlpha)
                for i in 0..<MacRadarScopeStyle.stargateChevronCount {
                    let angle = (MacRadarScopeStyle.stargateChevronStartDegrees + Double(i) * (360.0 / Double(MacRadarScopeStyle.stargateChevronCount))) * Double.pi / 180
                    let cosA = cos(angle)
                    let sinA = sin(angle)
                    let inner = scopeRadius - MacRadarScopeStyle.stargateChevronInnerOffset
                    let outer = scopeRadius + MacRadarScopeStyle.stargateChevronOuterOffset
                    let isFirst = i == 0
                    line(
                        CGPoint(x: centre.x + cosA * inner, y: centre.y + sinA * inner),
                        CGPoint(x: centre.x + cosA * outer, y: centre.y + sinA * outer),
                        isFirst ? primary : theme.secondary,
                        isFirst ? MacRadarScopeStyle.stargateChevronPrimaryWidth : MacRadarScopeStyle.stargateChevronSecondaryWidth,
                        isFirst ? 1.0 : MacRadarScopeStyle.stargateChevronSecondaryAlpha)
                }
                let b = MacRadarScopeStyle.stargateBracketLength
                let corners: [(CGPoint, CGPoint, CGPoint)] = [
                    (CGPoint(x: 0, y: 0), CGPoint(x: b, y: 0), CGPoint(x: 0, y: b)),
                    (CGPoint(x: w, y: 0), CGPoint(x: w - b, y: 0), CGPoint(x: w, y: b)),
                    (CGPoint(x: 0, y: h), CGPoint(x: b, y: h), CGPoint(x: 0, y: h - b)),
                    (CGPoint(x: w, y: h), CGPoint(x: w - b, y: h), CGPoint(x: w, y: h - b)),
                ]
                for (corner, leg1, leg2) in corners {
                    line(corner, leg1, primary, MacRadarScopeStyle.stargateBracketWidth, MacRadarScopeStyle.stargateBracketAlpha)
                    line(corner, leg2, primary, MacRadarScopeStyle.stargateBracketWidth, MacRadarScopeStyle.stargateBracketAlpha)
                }
            case .liquidGlass:
                circleStroke(centre, scopeRadius, primary, MacRadarScopeStyle.liquidHaloWidth, MacRadarScopeStyle.liquidHaloAlpha)
                circleStroke(centre, scopeRadius, theme.ink, MacRadarScopeStyle.liquidRingWidth, MacRadarScopeStyle.liquidRingAlpha)
            case .m3Expressive:
                circleFill(centre, scopeRadius, theme.primaryContainer, MacRadarScopeStyle.m3RingFillAlpha)
                circleStroke(centre, scopeRadius, primary, MacRadarScopeStyle.m3RingWidth, MacRadarScopeStyle.m3RingAlpha)
            default:
                break
            }

            // Say / shout rings + heading cone — gated on the
            // self position, exactly as Android gates them on
            // `me != null`.
            if let selfPoint {
                let sayRadius = MacRadarScopeStyle.sayRadius(canvasWidth: w)
                let shoutRadius = MacRadarScopeStyle.shoutRadius(canvasWidth: w)
                context.stroke(
                    Path(ellipseIn: CGRect(x: selfPoint.x - shoutRadius, y: selfPoint.y - shoutRadius, width: shoutRadius * 2, height: shoutRadius * 2)),
                    with: .color(Color(macRGB: theme.tertiary).opacity(MacRadarScopeStyle.shoutRingAlpha(chrome: chrome))),
                    style: StrokeStyle(lineWidth: MacRadarScopeStyle.shoutRingWidth(chrome: chrome), dash: MacRadarScopeStyle.shoutRingDash))
                switch chrome {
                case .liquidGlass:
                    circleStroke(selfPoint, sayRadius, primary, MacRadarScopeStyle.liquidSayHaloWidth, MacRadarScopeStyle.liquidSayHaloAlpha)
                case .m3Expressive:
                    circleFill(selfPoint, sayRadius, theme.primaryContainer, MacRadarScopeStyle.m3SayFillAlpha)
                default:
                    break
                }
                circleStroke(selfPoint, sayRadius, primary, MacRadarScopeStyle.sayRingWidth(chrome: chrome), MacRadarScopeStyle.sayRingAlpha(chrome: chrome))

                if let yawDegrees {
                    let coneRadius = MacRadarScopeStyle.coneRadius(sayRadius: sayRadius)
                    let half = MacRadarScopeStyle.coneHalfAngleDegrees
                    let start = Angle(degrees: yawDegrees - half)
                    let end = Angle(degrees: yawDegrees + half)
                    var wedge = Path()
                    wedge.move(to: selfPoint)
                    wedge.addArc(center: selfPoint, radius: coneRadius, startAngle: start, endAngle: end, clockwise: true)
                    wedge.closeSubpath()
                    context.fill(wedge, with: .color(Color(macRGB: primary).opacity(MacRadarScopeStyle.coneAlpha(chrome: chrome, crtEnabled: crtEnabled))))
                    if MacRadarScopeStyle.hasSweepRim(chrome: chrome) {
                        var rim = Path()
                        rim.addArc(center: selfPoint, radius: coneRadius, startAngle: start, endAngle: end, clockwise: true)
                        context.stroke(rim, with: .color(Color(macRGB: primary).opacity(MacRadarScopeStyle.sweepRimAlpha)), lineWidth: MacRadarScopeStyle.sweepRimWidth)
                        let yawRad = yawDegrees * Double.pi / 180
                        line(
                            selfPoint,
                            CGPoint(x: selfPoint.x + cos(yawRad) * coneRadius, y: selfPoint.y + sin(yawRad) * coneRadius),
                            primary,
                            MacRadarScopeStyle.vectorRayWidth,
                            MacRadarScopeStyle.vectorRayAlpha)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel.isEmpty ? "Radar scope" : accessibilityLabel)
    }
}

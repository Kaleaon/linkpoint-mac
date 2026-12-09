import Foundation
import SwiftUI

// MARK: - Layout packs (mirror cycle 35)
//
// A verbatim port of Android's `LayoutPacks.kt` (Linkpoint-Android
// commit `4c7ea6f7`, theme/LayoutPacks.kt, 216 lines) into macOS
// parameters. The contract is NEW-VERSION-DESIGN.md §7: geometry ⊥
// colour — any layout pack pairs with any colour pack.
//
// The catalogue is 17 packs, not the 9 the design doc names (§7 lists
// Ink Terminal, LCARS Console, Metro Tiles, Frutiger Aero, Art Deco,
// Press, Modern Glass, Material3, Cyberpunk). Android landed 6 at
// cycle 35 — polished (= Modern Glass), terminal (= Ink Terminal),
// lcars (= LCARS Console / LCARS), metro (= Metro Tiles),
// rule_rail (= Art Deco), press (= Press) — and Joe's Studio push
// e71692c4 (kept by the takeover repair 9caf359c) added 2 more —
// orbital (3D cockpit canopy) and compact (ultra-slim spatial dock) —
// neither of which the design doc names; they are Android's own
// additions, mirrored here verbatim in cycle 80. Cycle 337 (mirror
// cycle 337, Dec 8, 2026) adds 4 more from Android `a60b1d1c` —
// pipboy (Pip-Boy CRT wrist console), stargate (Stargate Command
// chevron console), liquid_glass (Liquid Glass capsule dock),
// m3_expressive (Material 3 Expressive) — each with its own new
// NavChrome case, geometry verbatim from the landed Android defs.
// Cycle 370 (mirror cycle 370, Dec 9, 2026) adds 5 more from Android
// `853f4c00` — winamp (Winamp Classic), win95 (Windows 95),
// frutiger_aero (Frutiger Aero — the design doc's named pack, now
// with landed geometry), psp_xmb (PSP XMB), mac_aqua (Mac OS Aqua).
// The other two (Material3, Cyberpunk) have no landed geometry or
// chrome enum value on any platform to mirror. Do NOT invent them:
// their geometry is a catch-up item (O-THEME-2) until Android — or
// the design doc — defines corner radii, chrome, and typography
// for them.
//
// Display names follow design D219 (mirror cycle 152, Android
// 8a5f81cc): the canonical JSON short forms — LCARS, Art Deco,
// Terminal, Metro — are the user-facing names. Keys ("lcars",
// "rule_rail", …) are stable identifiers and never change with a
// display rename; the Appearance pane reads `pack.name`, so the
// rename flows to the picker with no view change.
//
// macOS translation of the Android fields:
//   * `cornerSmall/Medium/Large` Dp → CGFloat points (same numbers;
//     macOS points and Android dp are both density-independent units
//     at 1×, and the packs' relative geometry is what matters).
//   * `displayFontFamily`/`bodyFontFamily` (SansSerif/Monospace/Serif)
//     → SwiftUI `Font.Design` (.default/.monospaced/.serif).
//   * `headerLetterSpacing` sp → CGFloat points of tracking.
//   * `shapesFor`/`typographyFor` → `cornerRadius(for:)` +
//     `headlineWeight` + `displayFont(_:)`/`bodyFont(_:)` helpers the
//     views call directly; there is no Material `Shapes`/`Typography`
//     on macOS, and inventing a parallel theme-object graph would
//     overbuild a first leg.
//   * `NavChrome` keeps Android's eight cases verbatim — the wireframe
//     preview in `AppearanceSettingsView` draws the same eight
//     schematics, so a pack reads the same on both platforms.

/// Structural navigation chrome for a layout pack.
enum MacNavChrome: String, CaseIterable {
    /// Floating rounded glass/pill bottom dock (swaps to side rail on wide screens).
    case bottomDock = "BOTTOM_DOCK"
    /// 1dp wireframe monospace terminal command bar (swaps to wireframe rail on wide screens).
    case bottomTerminal = "BOTTOM_TERMINAL"
    /// Authentic LCARS split-frame elbow spine on a pure-black void.
    case lcarsSplitFrame = "LCARS_SPLIT_FRAME"
    /// Bold oversized flat header + horizontally scrollable Metro top pivot bar.
    case topPivot = "TOP_PIVOT"
    /// Persistent architectural left rail with crisp hairline vertical/horizontal rules.
    case leftRail = "LEFT_RAIL"
    /// Serif masthead top bar with editorial rules + ruled bottom index strip.
    case bottomEditorial = "BOTTOM_EDITORIAL"
    /// Floating translucent canopy + glowing capsule dock tailored for 3D cockpit immersion.
    case orbitalHud = "ORBITAL_HUD"
    /// Ultra-slim spatial dock/rail with compact spacing to maximize 3D viewport space.
    case compactDock = "COMPACT_DOCK"
    /// Retro-futuristic Pip-Boy CRT wrist console with notched top tabs, monospace telemetry, and optional scanlines.
    case pipBoy = "PIP_BOY"
    /// Stargate Command chevron console with 7-chevron telemetry strip and angular tactical framing.
    case stargateCommand = "STARGATE_COMMAND"
    /// Translucent floating Liquid Glass capsule dock with AGSL refractive shaders and frosted panels.
    case liquidGlass = "LIQUID_GLASS"
    /// Bold Material Design 3 Expressive geometry with high-contrast pill indicators and expressive typography.
    case m3Expressive = "M3_EXPRESSIVE"
    /// Classic Winamp beveled gunmetal player with sunken LED readout, live spectrum EQ, and transport dock.
    case winampClassic = "WINAMP_CLASSIC"
    /// Authentic Windows 95/98 chiseled 3D beveled desktop chrome with titlebars and bottom Start taskbar.
    case win95Classic = "WIN95_CLASSIC"
    /// Late-2000s Frutiger Aero glossy wet-glass panels, 48% specular horizon reflection, and glowing orb taskbar.
    case frutigerAero = "FRUTIGER_AERO"
    /// PlayStation PSP XMB minimalist cross-media bar floating over animated undulating silk wave ribbons.
    case pspXmb = "PSP_XMB"
    /// Classic Mac OS X Aqua brushed pinstripe chrome, left traffic-light gel controls, and floating glass dock.
    case macAqua = "MAC_AQUA"

    /// True when this layout pack utilizes frosted backdrop blur,
    /// refractive AGSL shaders, or animated glass atmosphere
    /// (Android `NavChrome.supportsGlassEffects`, 853f4c00).
    /// The glass-effects toggle in the Settings window is shown
    /// only for these packs; every other pack ignores the flag.
    var supportsGlassEffects: Bool {
        switch self {
        case .liquidGlass, .frutigerAero, .macAqua, .orbitalHud, .bottomDock, .pspXmb:
            return true
        default:
            return false
        }
    }
}

/// The font design a pack's display/body text uses.
enum MacPackFont: String {
    /// The system sans face (Android `FontFamily.SansSerif`).
    case sans = "sans"
    /// The system monospaced face (Android `FontFamily.Monospace`).
    case mono = "mono"
    /// The system serif face (Android `FontFamily.Serif`).
    case serif = "serif"

    var swiftUIDesign: Font.Design {
        switch self {
        case .sans: return .default
        case .mono: return .monospaced
        case .serif: return .serif
        }
    }
}

/// Immutable structural geometry & typography contract for a layout pack.
struct MacLayoutPack: Equatable {
    let key: String
    let name: String
    let subtitle: String
    let navChrome: MacNavChrome
    let cornerSmall: CGFloat
    let cornerMedium: CGFloat
    let cornerLarge: CGFloat
    let borderWidth: CGFloat
    let useVoidBackground: Bool
    let uppercaseHeaders: Bool
    let displayFont: MacPackFont
    let bodyFont: MacPackFont
    let spacingUnit: CGFloat
    let headerLetterSpacing: CGFloat

    /// Headline weight, by the same rule as Android's
    /// `typographyFor`: Metro + PSP XMB's oversized flat headers
    /// are light; LCARS + Terminal + Orbital HUD + Pip-Boy +
    /// Stargate Command + M3 Expressive + Winamp Classic +
    /// Windows 95 are bold; Press + Liquid Glass + Frutiger Aero
    /// + Mac OS Aqua + everything else semibold.
    var headlineWeight: Font.Weight {
        switch navChrome {
        case .topPivot, .pspXmb: return .light
        case .lcarsSplitFrame, .bottomTerminal, .orbitalHud, .pipBoy, .stargateCommand, .m3Expressive, .winampClassic, .win95Classic: return .bold
        default: return .semibold
        }
    }

    /// Corner radius for a size class (Android `Shapes` mapping:
    /// extraSmall/small = cornerSmall, medium = cornerMedium,
    /// large/extraLarge = cornerLarge).
    func cornerRadius(for size: MacCornerSize) -> CGFloat {
        switch size {
        case .small: return cornerSmall
        case .medium: return cornerMedium
        case .large: return cornerLarge
        }
    }
}

enum MacCornerSize {
    case small
    case medium
    case large
}

enum MacLayoutPacks {
    static let polished = MacLayoutPack(
        key: "polished", name: "Polished / Glass",
        subtitle: "Rounded glass dock, soft surfaces, airy spacing",
        navChrome: .bottomDock,
        cornerSmall: 10, cornerMedium: 16, cornerLarge: 22,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 12, headerLetterSpacing: 0.25
    )

    static let terminal = MacLayoutPack(
        key: "terminal", name: "Terminal",
        subtitle: "Sharp 2dp wireframes, monospace telemetry, command bar",
        navChrome: .bottomTerminal,
        cornerSmall: 2, cornerMedium: 2, cornerLarge: 4,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: true,
        displayFont: .mono, bodyFont: .mono,
        spacingUnit: 8, headerLetterSpacing: 1.2
    )

    static let lcars = MacLayoutPack(
        key: "lcars", name: "LCARS",
        subtitle: "LCARS split-frame elbow rail on pure-black void",
        navChrome: .lcarsSplitFrame,
        cornerSmall: 12, cornerMedium: 20, cornerLarge: 28,
        borderWidth: 0, useVoidBackground: true, uppercaseHeaders: true,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 8, headerLetterSpacing: 1.5
    )

    static let metro = MacLayoutPack(
        key: "metro", name: "Metro",
        subtitle: "Flat 0dp tiles, oversized typography, top pivot strip",
        navChrome: .topPivot,
        cornerSmall: 0, cornerMedium: 0, cornerLarge: 0,
        borderWidth: 0, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 12, headerLetterSpacing: -0.25
    )

    static let ruleRail = MacLayoutPack(
        key: "rule_rail", name: "Art Deco",
        subtitle: "Architectural side rail, fine hairline rules, crisp corners",
        navChrome: .leftRail,
        cornerSmall: 4, cornerMedium: 6, cornerLarge: 8,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: true,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 10, headerLetterSpacing: 1.4
    )

    static let press = MacLayoutPack(
        key: "press", name: "Press",
        subtitle: "Editorial serif masthead, ink hairlines, ruled index bar",
        navChrome: .bottomEditorial,
        cornerSmall: 0, cornerMedium: 2, cornerLarge: 4,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .serif, bodyFont: .sans,
        spacingUnit: 12, headerLetterSpacing: 0.4
    )

    static let orbital = MacLayoutPack(
        key: "orbital", name: "Orbital HUD",
        subtitle: "Floating translucent canopy, capsule chips, wide 3D viewport",
        navChrome: .orbitalHud,
        cornerSmall: 14, cornerMedium: 20, cornerLarge: 26,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: true,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 10, headerLetterSpacing: 1.0
    )

    static let compact = MacLayoutPack(
        key: "compact", name: "Compact Dock",
        subtitle: "Ultra-slim spatial dock & rail, tight chrome, max world area",
        navChrome: .compactDock,
        cornerSmall: 6, cornerMedium: 10, cornerLarge: 14,
        borderWidth: 0.75, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 8, headerLetterSpacing: 0.2
    )

    static let pipBoy = MacLayoutPack(
        key: "pipboy", name: "Pip-Boy",
        subtitle: "CRT wrist console, notched tabs, scanlines & telemetry bar",
        navChrome: .pipBoy,
        cornerSmall: 2, cornerMedium: 3, cornerLarge: 4,
        borderWidth: 1.5, useVoidBackground: false, uppercaseHeaders: true,
        displayFont: .mono, bodyFont: .mono,
        spacingUnit: 8, headerLetterSpacing: 1.3
    )

    static let stargate = MacLayoutPack(
        key: "stargate", name: "Stargate Command",
        subtitle: "7-chevron telemetry strip, angular frames & tactical dock",
        navChrome: .stargateCommand,
        cornerSmall: 4, cornerMedium: 6, cornerLarge: 10,
        borderWidth: 1.25, useVoidBackground: false, uppercaseHeaders: true,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 10, headerLetterSpacing: 1.4
    )

    static let liquidGlass = MacLayoutPack(
        key: "liquid_glass", name: "Liquid Glass",
        subtitle: "Frosted refractive AGSL glass capsules, specular rims & HUD lenses",
        navChrome: .liquidGlass,
        cornerSmall: 16, cornerMedium: 22, cornerLarge: 28,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 12, headerLetterSpacing: 0.15
    )

    static let m3Expressive = MacLayoutPack(
        key: "m3_expressive", name: "Material 3 Expressive",
        subtitle: "Bold pill indicators, expressive type & tactile M3 depth",
        navChrome: .m3Expressive,
        cornerSmall: 12, cornerMedium: 20, cornerLarge: 28,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 12, headerLetterSpacing: 0.1
    )

    static let winamp = MacLayoutPack(
        key: "winamp", name: "Winamp Classic",
        subtitle: "3D beveled gunmetal chassis, LED spectrum EQ & transport dock",
        navChrome: .winampClassic,
        cornerSmall: 0, cornerMedium: 1, cornerLarge: 2,
        borderWidth: 1.5, useVoidBackground: false, uppercaseHeaders: true,
        displayFont: .mono, bodyFont: .mono,
        spacingUnit: 8, headerLetterSpacing: 1.1
    )

    static let win95 = MacLayoutPack(
        key: "win95", name: "Windows 95",
        subtitle: "Chiseled 3D beveled frames, classic titlebars & Start taskbar",
        navChrome: .win95Classic,
        cornerSmall: 0, cornerMedium: 0, cornerLarge: 0,
        borderWidth: 1.5, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 8, headerLetterSpacing: 0.0
    )

    static let frutigerAero = MacLayoutPack(
        key: "frutiger_aero", name: "Frutiger Aero",
        subtitle: "Glossy wet-glass sheen, aurora glow & Vista/7 luminous dock",
        navChrome: .frutigerAero,
        cornerSmall: 10, cornerMedium: 14, cornerLarge: 18,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 10, headerLetterSpacing: 0.2
    )

    static let pspXmb = MacLayoutPack(
        key: "psp_xmb", name: "PSP XMB",
        subtitle: "Cross-Media icon bar floating over animated silk wave ribbons",
        navChrome: .pspXmb,
        cornerSmall: 8, cornerMedium: 12, cornerLarge: 16,
        borderWidth: 0.75, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 10, headerLetterSpacing: 0.45
    )

    static let macAqua = MacLayoutPack(
        key: "mac_aqua", name: "Mac OS Aqua",
        subtitle: "Brushed pinstripe chrome, traffic-light gels & floating glass dock",
        navChrome: .macAqua,
        cornerSmall: 8, cornerMedium: 12, cornerLarge: 16,
        borderWidth: 1, useVoidBackground: false, uppercaseHeaders: false,
        displayFont: .sans, bodyFont: .sans,
        spacingUnit: 10, headerLetterSpacing: 0.15
    )

    static let all: [MacLayoutPack] = [polished, terminal, lcars, metro, ruleRail, press, orbital, compact, pipBoy, stargate, liquidGlass, m3Expressive, winamp, win95, frutigerAero, pspXmb, macAqua]
    static let `default`: MacLayoutPack = polished

    static func byKey(_ key: String?) -> MacLayoutPack {
        all.first(where: { $0.key == key }) ?? `default`
    }
}

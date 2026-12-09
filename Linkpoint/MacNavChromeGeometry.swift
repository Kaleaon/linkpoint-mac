import Foundation
import SwiftUI

// MARK: - NavChrome geometry, 4 new packs (mirror cycle 348) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c` "feat(viewer): add new UI layout
// packs and movement preferences", v2.0.0.106): the NavChrome
// branches of `ThemedToolChrome.kt` (890 lines at `d7557524`,
// blob `f86fefbb7ee86699b50aa080eaae02a036cfdd96`, SHA-verified
// this cycle), `WorldChatBar.kt` (741 lines, blob
// `dabd1dbf0232af6ea1257951e0f556826eb9c3a0`, SHA-verified),
// and `AdaptiveSplitCockpit.kt` (122 lines, blob
// `d4f62ae97b5deae72e54ecd61844ef66b0b26285`, SHA-verified).
// The compare `cea65f1a...a60b1d1c` (46 files) was read fresh
// this cycle; the three patches are `/tmp/c348-navchrome-patches.txt`.
//
// SCOPE — exactly the a60b1d1c diff hunks in those three files,
// minus what cycles 337–347 already covered:
//   * Cycle 337 landed the 4 new packs' enum cases + pack
//     geometry (`MacLayoutPacks` pipBoy / stargateCommand /
//     liquidGlass / m3Expressive) — NOT re-landed here.
//   * Cycle 347 (W9) landed `WorldChatBar.onMessageSent` +
//     the focus-clear on a made send (`DockedLocalChatView`)
//     — NOT re-landed here; the chat-bar functions below
//     carry geometry ONLY.
//   * What this leg DOES land: every NavChrome switch value
//     the diff adds or changes in the three files — the 4 new
//     branches (PIP_BOY / STARGATE_COMMAND / LIQUID_GLASS /
//     M3_EXPRESSIVE) plus the changed values on existing
//     branches (chat-bar border 1dp -> 1.25dp and unfocused
//     alpha 0.55 -> 0.65 for BOTTOM_TERMINAL, chat container
//     alpha 0.90 -> 0.92, ORBITAL_HUD chat container alpha
//     0.88 -> 0.90, the `elevatedChrome` boolean).
//   * The 8 pre-existing chrome values in each switch are
//     carried verbatim from the same d7557524 blobs SOLELY to
//     make the switches exhaustive — a Swift switch over
//     `MacNavChrome` cannot leave them out. They are not
//     re-mirrored work: no earlier cycle ported these three
//     files' geometry at all (MacTheme.swift: "there is no
//     ThemedToolChrome port"). The old-chrome panel branch
//     BODIES (LCARS elbow, Metro tile, Art Deco rail, Press
//     masthead, Orbital badge, Compact header) are view
//     layouts, not geometry, and remain unported — the views
//     do not exist on macOS yet. Only the NEW branch bodies'
//     distinguishing geometry is modelled here, as data
//     (`MacToolPanelHeaderStyle`).
//   * `ThemedSectionTitle` gains no new-pack case in the
//     diff — out of scope. `WorldChatBar`'s range-accent
//     switch (SAY/SHOUT/WHISPER) is not NavChrome — out of
//     scope.
//
// macOS parameters throughout (DIFFERENT PARAMETERS RULE):
// mouse + keyboard input, multi-window resizable desktop UI,
// no touch, no haptics, no Compose. `MacRGB` is opaque-only
// (MacColorContrast.swift), so every Android `copy(alpha = …)`
// is a `MacChromeFill` (colour + alpha) applied at the SwiftUI
// boundary via `.opacity(alpha)` — the MacVirtualJoystick
// precedent. Shapes are pure values (`MacPanelShape`);
// the view renders `.rectangle` as `Rectangle`, `.uniform`
// as `RoundedRectangle`, `.asymmetric` as
// `UnevenRoundedRectangle` (no precedent in-tree yet —
// first use lands with the views).
//
// SLOT MAP (Android Theme.kt:174–178 + MacThemeBuilder,
// verbatim — no invented token): surfaceContainerLowest =
// surfaceLowest, surfaceContainerLow = surfaceLow,
// surfaceContainer = surface, surfaceContainerHigh =
// surface2 (= surfaceHigh), surfaceContainerHighest =
// surfaceHighest; cs.surface = theme.surface,
// cs.background = theme.background, cs.onSurface =
// theme.ink, cs.onSurfaceVariant = theme.ink2,
// cs.primary/secondary = theme.primary/secondary,
// cs.outlineVariant = theme.outlineVariant.
//
// FORWARD/BACK: this leg changes NO forward/back behaviour
// on macOS. It adds pure chrome geometry values; there is no
// live forward/back path on macOS today (no viewport, no
// dispatch loop, no prior `setMovement` call site), and none
// is added. When the world view lands, forward/back will
// MOVE via the cycle-346 dispatch adapter.
//
// STALE STICK: this leg adds no joystick state, so there is
// nothing to reset here. The cycle-347 pad model
// (`MacWorldMovementPadModel`) already observes the
// cycle-338 store and resets joystick state to NEUTRAL on
// EVERY movement-style change from any path; a layout-pack
// change does not alter the stick's meaning (its fwd/turn
// channels are pack-independent), and the geometry values
// below are pure — they cannot hold a stale stick.
//
// Full parity spec + decision list:
// `docs/NAVCHROME-GEOMETRY-MACOS.md`.

// MARK: - Value types

/// An opaque colour plus the translucency Android applies with
/// `copy(alpha = …)`. The view applies it as
/// `Color(macRGB: fill.color).opacity(fill.alpha)`.
struct MacChromeFill: Equatable {
    let color: MacRGB
    let alpha: Double

    /// Fully opaque fill.
    static func opaque(_ color: MacRGB) -> MacChromeFill {
        MacChromeFill(color: color, alpha: 1.0)
    }

    /// The SwiftUI colour for a view.
    var swiftUIColor: Color { Color(macRGB: color).opacity(alpha) }
}

/// A panel/chip border: width in points plus its fill.
struct MacChromeBorder: Equatable {
    let width: CGFloat
    let fill: MacChromeFill

    /// The SwiftUI colour for a view.
    var swiftUIColor: Color { fill.swiftUIColor }
}

/// A corner shape, as pure data. `.uniform(999)` is the trunk's
/// `RoundedCornerShape(999.dp)` — effectively a pill; the view
/// renders it as a capsule.
enum MacPanelShape: Equatable {
    /// `RectangleShape` — sharp corners (TOP_PIVOT).
    case rectangle
    /// One radius on all four corners.
    case uniform(CGFloat)
    /// Per-corner radii, clockwise from the top leading corner:
    /// topLeading, topTrailing, bottomLeading, bottomTrailing.
    /// (Android `RoundedCornerShape(topStart, topEnd,
    /// bottomStart, bottomEnd)` in LTR order.)
    case asymmetric(topLeading: CGFloat, topTrailing: CGFloat, bottomLeading: CGFloat, bottomTrailing: CGFloat)
}

/// Which panel-header layout a chrome uses, plus the numbers
/// that distinguish the NEW branch bodies. The old-chrome
/// bodies are view layouts and are not modelled beyond their
/// kind — the views do not exist on macOS yet.
enum MacToolPanelHeaderStyle: Equatable {
    /// LCARS elbow spine + top sweep bar.
    case lcars
    /// Terminal band; `pipBoyTopRule` is the 2pt accent rule
    /// PIP_BOY draws above the header row (new in a60b1d1c).
    case terminal(pipBoyTopRule: Bool)
    /// Metro flat tile + 4pt accent top strip.
    case topPivot
    /// Art Deco hairline left accent rule.
    case leftRail
    /// Press serif masthead + double hairline rule.
    case bottomEditorial
    /// Orbital HUD glowing badge header.
    case orbital
    /// Compact Dock tight header.
    case compact
    /// Stargate Command chevron header band (new in a60b1d1c):
    /// accent lock segment + uppercase tracked title.
    case stargate
    /// Polished / Liquid Glass / M3 Expressive sculpted card;
    /// `m3AccentPill` is the 4×22 accent pill M3_EXPRESSIVE
    /// draws before the title (new in a60b1d1c).
    case polished(m3AccentPill: Bool)

    /// PIP_BOY top accent rule height (pt) — `height(2.dp)`.
    static let pipBoyTopRuleHeight: CGFloat = 2
    /// STARGATE_COMMAND chevron lock segment size (pt) —
    /// `size(width = 14.dp, height = 6.dp)`.
    static let stargateChevronWidth: CGFloat = 14
    static let stargateChevronHeight: CGFloat = 6
    /// STARGATE_COMMAND chevron corner radius (pt) —
    /// `RoundedCornerShape(2.dp)`.
    static let stargateChevronCorner: CGFloat = 2
    /// STARGATE_COMMAND header band background alpha —
    /// `accentColor.copy(alpha = 0.14f)`.
    static let stargateHeaderBandAlpha: Double = 0.14
    /// STARGATE_COMMAND title tracking (pt) — `1.4.sp`.
    static let stargateTitleTracking: CGFloat = 1.4
    /// STARGATE_COMMAND divider thickness (pt) and alpha —
    /// `HorizontalDivider(thickness = 1.25.dp, … alpha = 0.55f)`.
    static let stargateDividerThickness: CGFloat = 1.25
    static let stargateDividerAlpha: Double = 0.55
    /// M3_EXPRESSIVE accent pill size (pt) —
    /// `width(4.dp).height(22.dp)`.
    static let m3PillWidth: CGFloat = 4
    static let m3PillHeight: CGFloat = 22
    /// M3_EXPRESSIVE pill-to-title gap (pt) — `Spacer(10.dp)`.
    static let m3PillGap: CGFloat = 10
}

// MARK: - Geometry

/// Pure NavChrome geometry for the tool chrome, HUD chips,
/// world chat bar, and split-cockpit pane — a verbatim port of
/// the `when (pack.navChrome)` switches in
/// `ThemedToolChrome.kt`, `WorldChatBar.kt`, and
/// `AdaptiveSplitCockpit.kt` at Android `d7557524`.
/// Every function is exhaustive over `MacNavChrome` (12 cases)
/// and pure: same inputs, same outputs, no views, no session.
enum MacNavChromeGeometry {

    // MARK: Shared

    /// Android `activeAccentForeground` (`ThemedToolChrome.kt`):
    /// the matched semantic on-colour for the accent (the
    /// `MacResolvedTheme.onColorFor` rule — MacTheme.swift),
    /// falling back to the on-surface colour, at >= 4.5:1.
    static func activeAccentForeground(accent: MacRGB, theme: MacResolvedTheme) -> MacRGB {
        MacColorContrast.bestOnColor(
            accent,
            preferred: theme.onColorFor(accent: accent),
            alternate: theme.ink,
            minRatio: MacColorContrast.wcagAAText
        )
    }

    // MARK: ThemedToolPanel header colours

    /// Android `panelHeaderColors` (`ThemedToolChrome.kt`):
    /// (header foreground, header background) for a chrome.
    static func panelHeaderColors(
        chrome: MacNavChrome,
        accent: MacRGB,
        theme: MacResolvedTheme
    ) -> (fg: MacRGB, bg: MacRGB) {
        switch chrome {
        case .lcarsSplitFrame:
            let bg = accent
            return (activeAccentForeground(accent: bg, theme: theme), bg)
        case .bottomTerminal, .pipBoy:
            let bg = MacColorContrast.blend(theme.background, accent, 0.14)
            return (MacColorContrast.ensureMinContrast(accent, bg), bg)
        case .stargateCommand:
            let bg = MacColorContrast.blend(theme.surfaceLow, accent, 0.14)
            return (MacColorContrast.ensureMinContrast(accent, bg), bg)
        case .orbitalHud, .liquidGlass:
            let bg = MacColorContrast.blend(theme.surface2, accent, 0.10)
            return (MacColorContrast.ensureMinContrast(theme.ink, bg), bg)
        case .m3Expressive:
            let bg = theme.surface2
            return (MacColorContrast.ensureMinContrast(theme.ink, bg), bg)
        case .topPivot:
            let bg = theme.surface
            return (MacColorContrast.ensureMinContrast(theme.ink, bg), bg)
        case .bottomDock:
            let bg = theme.surface2
            return (MacColorContrast.ensureMinContrast(theme.ink, bg), bg)
        case .leftRail, .bottomEditorial, .compactDock:
            let bg = theme.surface
            return (MacColorContrast.ensureMinContrast(theme.ink, bg), bg)
        }
    }

    // MARK: ThemedToolPanel shape / container / border / elevation

    /// Android `ThemedToolPanel` shape switch.
    static func panelShape(chrome: MacNavChrome, pack: MacLayoutPack) -> MacPanelShape {
        switch chrome {
        case .topPivot:
            return .rectangle
        case .lcarsSplitFrame:
            return .asymmetric(topLeading: 24, topTrailing: 10, bottomLeading: 24, bottomTrailing: 10)
        case .bottomTerminal, .pipBoy:
            return .uniform(2)
        case .bottomEditorial:
            return .uniform(2)
        case .leftRail, .stargateCommand:
            return .uniform(6)
        case .orbitalHud, .liquidGlass, .m3Expressive:
            return .uniform(pack.cornerLarge)
        case .compactDock:
            return .uniform(pack.cornerMedium)
        case .bottomDock:
            return .uniform(pack.cornerLarge)
        }
    }

    /// Android `ThemedToolPanel` container-colour switch.
    static func panelContainerFill(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .lcarsSplitFrame:
            return MacChromeFill(color: .black, alpha: 0.94)
        case .bottomTerminal, .pipBoy:
            return MacChromeFill(color: theme.background, alpha: 0.95)
        case .stargateCommand:
            return MacChromeFill(color: theme.surfaceLow, alpha: 0.95)
        case .topPivot:
            return MacChromeFill(color: theme.surface, alpha: 0.97)
        case .orbitalHud:
            return MacChromeFill(color: theme.surface2, alpha: 0.89)
        case .liquidGlass:
            return MacChromeFill(color: theme.surface2, alpha: 0.85)
        case .m3Expressive:
            return MacChromeFill(color: theme.surface2, alpha: 0.96)
        case .compactDock:
            return MacChromeFill(color: theme.surface, alpha: 0.94)
        case .bottomDock:
            return MacChromeFill(color: theme.surface2, alpha: 0.92)
        case .leftRail, .bottomEditorial:
            return MacChromeFill(color: theme.surface, alpha: 0.96)
        }
    }

    /// Android `ThemedToolPanel` border switch (`nil` = no border).
    static func panelBorder(
        chrome: MacNavChrome,
        accent: MacRGB,
        theme: MacResolvedTheme
    ) -> MacChromeBorder? {
        switch chrome {
        case .bottomTerminal:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: accent, alpha: 0.70))
        case .pipBoy:
            return MacChromeBorder(width: 1.5, fill: MacChromeFill(color: accent, alpha: 0.85))
        case .stargateCommand:
            return MacChromeBorder(width: 1.25, fill: MacChromeFill(color: accent, alpha: 0.65))
        case .orbitalHud:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: accent, alpha: 0.48))
        case .liquidGlass:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.ink, alpha: 0.24))
        case .m3Expressive:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.outlineVariant, alpha: 0.50))
        case .compactDock:
            return MacChromeBorder(width: 0.75, fill: MacChromeFill(color: theme.outlineVariant, alpha: 0.65))
        case .leftRail, .bottomEditorial:
            return MacChromeBorder(width: 1, fill: .opaque(theme.outlineVariant))
        case .bottomDock:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.outlineVariant, alpha: 0.55))
        case .lcarsSplitFrame, .topPivot:
            return nil
        }
    }

    /// Android `elevatedChrome` (`ThemedToolChrome.kt`): the four
    /// chromes with tonal elevation 6pt / shadow elevation 8pt;
    /// every other chrome is 0 / 0.
    static func panelIsElevated(chrome: MacNavChrome) -> Bool {
        switch chrome {
        case .bottomDock, .orbitalHud, .liquidGlass, .m3Expressive:
            return true
        case .lcarsSplitFrame, .bottomTerminal, .pipBoy, .stargateCommand,
             .topPivot, .leftRail, .bottomEditorial, .compactDock:
            return false
        }
    }

    /// Tonal elevation (pt) for the elevated chromes — 6 else 0.
    static func panelTonalElevation(chrome: MacNavChrome) -> CGFloat {
        panelIsElevated(chrome: chrome) ? 6 : 0
    }

    /// Shadow elevation (pt) for the elevated chromes — 8 else 0.
    static func panelShadowElevation(chrome: MacNavChrome) -> CGFloat {
        panelIsElevated(chrome: chrome) ? 8 : 0
    }

    /// Which header layout a chrome's panel uses.
    static func panelHeaderStyle(chrome: MacNavChrome) -> MacToolPanelHeaderStyle {
        switch chrome {
        case .lcarsSplitFrame:
            return .lcars
        case .bottomTerminal:
            return .terminal(pipBoyTopRule: false)
        case .pipBoy:
            return .terminal(pipBoyTopRule: true)
        case .topPivot:
            return .topPivot
        case .leftRail:
            return .leftRail
        case .bottomEditorial:
            return .bottomEditorial
        case .orbitalHud:
            return .orbital
        case .compactDock:
            return .compact
        case .stargateCommand:
            return .stargate
        case .bottomDock, .liquidGlass:
            return .polished(m3AccentPill: false)
        case .m3Expressive:
            return .polished(m3AccentPill: true)
        }
    }

    // MARK: ThemedHudChip

    /// Android `hudChipColors` (`ThemedToolChrome.kt`): (fg, opaque
    /// reference bg) for a chip. The ACTIVE bg is the opaque
    /// accent; the inactive bg is the chrome's reference surface.
    static func hudChipColors(
        active: Bool,
        accent: MacRGB,
        chrome: MacNavChrome,
        theme: MacResolvedTheme
    ) -> (fg: MacRGB, bg: MacRGB) {
        if active {
            let bg = accent
            return (activeAccentForeground(accent: bg, theme: theme), bg)
        }
        switch chrome {
        case .lcarsSplitFrame:
            return (MacColorContrast.ensureMinContrast(accent, .black), .black)
        case .bottomTerminal, .pipBoy:
            return (MacColorContrast.ensureMinContrast(accent, theme.background), theme.background)
        case .stargateCommand:
            return (MacColorContrast.ensureMinContrast(theme.ink, theme.surfaceLow), theme.surfaceLow)
        case .topPivot, .leftRail, .bottomEditorial, .orbitalHud,
             .compactDock, .bottomDock, .liquidGlass, .m3Expressive:
            return (MacColorContrast.ensureMinContrast(theme.ink, theme.surface2), theme.surface2)
        }
    }

    /// Android `ThemedHudChip` shape switch.
    static func hudChipShape(chrome: MacNavChrome, pack: MacLayoutPack) -> MacPanelShape {
        switch chrome {
        case .topPivot:
            return .rectangle
        case .lcarsSplitFrame, .orbitalHud, .bottomDock, .liquidGlass, .m3Expressive:
            return .uniform(999)
        case .bottomTerminal, .pipBoy:
            return .uniform(2)
        case .leftRail, .bottomEditorial, .stargateCommand:
            return .uniform(4)
        case .compactDock:
            return .uniform(8)
        }
    }

    /// Android `ThemedHudChip` background switch (the translucent
    /// fill actually drawn; the active case is the opaque accent
    /// from `hudChipColors` — the caller passes the same accent).
    static func hudChipBackground(
        active: Bool,
        accent: MacRGB,
        chrome: MacNavChrome,
        theme: MacResolvedTheme
    ) -> MacChromeFill {
        if active {
            return .opaque(accent)
        }
        switch chrome {
        case .lcarsSplitFrame:
            return MacChromeFill(color: .black, alpha: 0.85)
        case .bottomTerminal, .pipBoy:
            return MacChromeFill(color: theme.background, alpha: 0.88)
        case .stargateCommand:
            return MacChromeFill(color: theme.surfaceLow, alpha: 0.88)
        case .liquidGlass:
            return MacChromeFill(color: theme.surface2, alpha: 0.78)
        case .orbitalHud:
            return MacChromeFill(color: theme.surface2, alpha: 0.82)
        case .topPivot, .leftRail, .bottomEditorial, .compactDock,
             .bottomDock, .m3Expressive:
            return MacChromeFill(color: theme.surface2, alpha: 0.86)
        }
    }

    /// Android `ThemedHudChip` border switch (`nil` = no border).
    static func hudChipBorder(
        active: Bool,
        accent: MacRGB,
        chrome: MacNavChrome,
        theme: MacResolvedTheme
    ) -> MacChromeBorder? {
        switch chrome {
        case .bottomTerminal:
            return MacChromeBorder(width: 1, fill: .opaque(active ? accent : theme.outlineVariant))
        case .pipBoy:
            return MacChromeBorder(
                width: 1.5,
                fill: active ? .opaque(accent) : MacChromeFill(color: accent, alpha: 0.55))
        case .stargateCommand:
            return MacChromeBorder(width: 1.25, fill: .opaque(active ? accent : theme.outlineVariant))
        case .orbitalHud:
            return MacChromeBorder(width: 1, fill: .opaque(active ? accent : theme.outlineVariant))
        case .liquidGlass:
            return MacChromeBorder(
                width: 1,
                fill: active ? .opaque(accent) : MacChromeFill(color: theme.ink, alpha: 0.22))
        case .m3Expressive:
            return MacChromeBorder(width: 1, fill: .opaque(active ? accent : theme.outlineVariant))
        case .lcarsSplitFrame:
            return MacChromeBorder(width: 1.5, fill: .opaque(accent))
        case .leftRail, .bottomEditorial:
            return MacChromeBorder(width: 1, fill: .opaque(theme.outlineVariant))
        case .compactDock:
            return MacChromeBorder(width: 0.75, fill: .opaque(active ? accent : theme.outlineVariant))
        case .bottomDock:
            return MacChromeBorder(width: 1, fill: .opaque(active ? accent : theme.outlineVariant))
        case .topPivot:
            return nil
        }
    }

    // MARK: WorldChatBar

    /// Android `WorldChatBar` input-surface shape switch.
    static func chatBarInputShape(chrome: MacNavChrome, pack: MacLayoutPack) -> MacPanelShape {
        switch chrome {
        case .topPivot:
            return .rectangle
        case .lcarsSplitFrame:
            return .asymmetric(topLeading: 20, topTrailing: 10, bottomLeading: 20, bottomTrailing: 10)
        case .bottomTerminal, .bottomEditorial, .pipBoy:
            return .uniform(2)
        case .stargateCommand:
            return .uniform(4)
        case .leftRail:
            return .uniform(6)
        case .orbitalHud, .liquidGlass:
            return .uniform(999)
        case .compactDock:
            return .uniform(pack.cornerMedium)
        case .bottomDock, .m3Expressive:
            return .uniform(pack.cornerLarge)
        }
    }

    /// Android `WorldChatBar` mini-feed shape switch.
    static func chatBarFeedShape(chrome: MacNavChrome, pack: MacLayoutPack) -> MacPanelShape {
        switch chrome {
        case .topPivot:
            return .rectangle
        case .bottomTerminal, .bottomEditorial, .pipBoy:
            return .uniform(2)
        case .stargateCommand:
            return .uniform(4)
        case .lcarsSplitFrame:
            return .asymmetric(topLeading: 16, topTrailing: 8, bottomLeading: 8, bottomTrailing: 8)
        case .liquidGlass:
            return .uniform(24)
        case .m3Expressive:
            return .uniform(20)
        case .leftRail, .orbitalHud, .compactDock, .bottomDock:
            return .uniform(pack.cornerMedium)
        }
    }

    /// Android `WorldChatBar` container-colour switch.
    static func chatBarContainerFill(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .lcarsSplitFrame:
            return MacChromeFill(color: .black, alpha: 0.88)
        case .bottomTerminal, .pipBoy:
            return MacChromeFill(color: theme.background, alpha: 0.92)
        case .stargateCommand:
            return MacChromeFill(color: theme.surfaceLow, alpha: 0.92)
        case .liquidGlass:
            return MacChromeFill(color: theme.surface2, alpha: 0.80)
        case .orbitalHud, .m3Expressive:
            return MacChromeFill(color: theme.surface2, alpha: 0.90)
        case .topPivot, .leftRail, .bottomEditorial, .compactDock, .bottomDock:
            return MacChromeFill(color: theme.surface, alpha: 0.90)
        }
    }

    /// Android `WorldChatBar` border switch. Focused = the primary
    /// colour at full opacity; unfocused = the chrome's colour at
    /// its pinned alpha.
    static func chatBarBorder(
        chrome: MacNavChrome,
        theme: MacResolvedTheme,
        focused: Bool
    ) -> MacChromeBorder {
        if focused {
            return MacChromeBorder(width: chatBarBorderWidth(chrome: chrome), fill: .opaque(theme.primary))
        }
        switch chrome {
        case .bottomTerminal, .pipBoy:
            return MacChromeBorder(width: 1.25, fill: MacChromeFill(color: theme.primary, alpha: 0.65))
        case .stargateCommand:
            return MacChromeBorder(width: 1.25, fill: MacChromeFill(color: theme.primary, alpha: 0.55))
        case .lcarsSplitFrame:
            return MacChromeBorder(width: 1.5, fill: MacChromeFill(color: theme.secondary, alpha: 0.70))
        case .liquidGlass:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.ink, alpha: 0.24))
        case .orbitalHud, .m3Expressive:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.primary, alpha: 0.45))
        case .topPivot, .leftRail, .bottomEditorial, .compactDock, .bottomDock:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.outlineVariant, alpha: 0.75))
        }
    }

    /// The chat-bar border width for a chrome (focused and
    /// unfocused share it — Android builds one `BorderStroke`
    /// per chrome with the width outside the focus ternary).
    static func chatBarBorderWidth(chrome: MacNavChrome) -> CGFloat {
        switch chrome {
        case .bottomTerminal, .pipBoy, .stargateCommand:
            return 1.25
        case .lcarsSplitFrame:
            return 1.5
        case .topPivot, .leftRail, .bottomEditorial, .orbitalHud,
             .compactDock, .bottomDock, .liquidGlass, .m3Expressive:
            return 1
        }
    }

    /// Android `WorldChatBar` tonal elevation: 4pt for
    /// BOTTOM_DOCK / ORBITAL_HUD, else 0. (Unchanged by
    /// a60b1d1c — carried verbatim so the model is complete.)
    static func chatBarTonalElevation(chrome: MacNavChrome) -> CGFloat {
        switch chrome {
        case .bottomDock, .orbitalHud:
            return 4
        case .lcarsSplitFrame, .bottomTerminal, .pipBoy, .stargateCommand,
             .topPivot, .leftRail, .bottomEditorial, .compactDock,
             .liquidGlass, .m3Expressive:
            return 0
        }
    }

    // MARK: AdaptiveSplitCockpit

    /// Android `AdaptiveSplitCockpitPane` header-background
    /// switch (`AdaptiveSplitCockpit.kt`).
    static func splitCockpitHeaderBackground(
        chrome: MacNavChrome,
        theme: MacResolvedTheme
    ) -> MacRGB {
        switch chrome {
        case .lcarsSplitFrame:
            return theme.surface
        case .bottomTerminal, .pipBoy:
            return theme.background
        case .orbitalHud, .liquidGlass, .m3Expressive:
            return theme.surface2
        case .stargateCommand:
            return theme.surfaceLow
        case .topPivot, .leftRail, .bottomEditorial, .compactDock, .bottomDock:
            return theme.surfaceLow
        }
    }
}

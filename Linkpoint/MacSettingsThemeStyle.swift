import Foundation
import SwiftUI

// MARK: - Settings theme style, 4 new packs (mirror cycle 349) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c` "feat(viewer): add new UI layout
// packs and movement preferences", v2.0.0.106): the 4-new-pack
// branches of `SettingsThemeStyle.kt` (419 lines at `d7557524`,
// blob `28b87d21bab361ff6e01efa1bed129aa6962ecb1`, SHA-verified
// this cycle — recomputed `blob <len>\0` SHA-1 over the decoded
// contents matches the tree entry; the `gh.py` print adds one
// trailing newline, stripped before hashing). The compare
// `cea65f1a...a60b1d1c` (46 files) was read fresh this cycle;
// the `SettingsThemeStyle.kt` patch (+30/−11) is
// `/tmp/c349-SettingsThemeStyle.kt.patch`.
//
// SCOPE — exactly the a60b1d1c diff hunks in that one file:
//   * `listSpacing`: PIP_BOY joins the 10pt row, STARGATE_COMMAND
//     joins the 12pt row, LIQUID_GLASS + M3_EXPRESSIVE join the
//     14pt row.
//   * `buttonShape`: PIP_BOY joins the 2pt row, STARGATE_COMMAND
//     joins the 4pt row, LIQUID_GLASS + M3_EXPRESSIVE join the
//     999pt (pill) row.
//   * `badgeShape`: same pattern as `buttonShape` (PIP_BOY 2pt,
//     STARGATE_COMMAND 4pt, LIQUID_GLASS + M3_EXPRESSIVE 999pt).
//   * `PresetGroupHeaderStrip`: PIP_BOY joins the BOTTOM_TERMINAL
//     text-marker branch with the "[::]" marker (vs "::");
//     STARGATE_COMMAND gains a new 14×6 chevron box (radius 2pt).
//   * A grep of the full d7557524 blob confirms these are the
//     ONLY 4-pack mentions in the file — no other 4-pack branch
//     exists to mirror. The brief's "+41 lines" is the file's
//     gross added-line count as briefed; the compare says
//     +30/−11 (net +19). The test file
//     `SettingsThemeStyleTest.kt` (blob
//     `e2a1a10a00883fa0959ff12e0da9e76ae27a2c18`,
//     SHA-verified) was NOT touched by a60b1d1c — it asserts
//     `listSpacing >= 8` for every pack, which the ported values
//     (10/12/14) satisfy; see the vectors Part B.
//   * The 8 pre-existing chrome values in each switch are
//     carried verbatim from the same d7557524 blob SOLELY to
//     make the switches exhaustive — a Swift switch over
//     `MacNavChrome` cannot leave them out. They are not
//     re-mirrored work: no earlier cycle ported this file's
//     style tables at all (the macOS preset-group header view
//     in `AppearanceSettings.swift` resolves its own accent and
//     draws its own swatches; it does NOT read these tables
//     yet). The view wiring that consumes these tables lands
//     with the Settings/Appearance views — this leg is pure
//     style data, following the cycle-348 precedent.
//   * `formatTitle` is carried verbatim (pre-existing Android,
//     unchanged by a60b1d1c) because the header strip calls it
//     and macOS has no equivalent yet. `presetGroupTagline`,
//     `presetGroupAccent`, and `sectionAccent` are NOT in this
//     file — the diff does not touch them and macOS already
//     carries their equivalents (`MacPresetGroupHeader` taglines
//     in `AppearanceSettings.swift`, `MacResolvedTheme`
//     accents in `MacTheme.swift`).
//
// macOS parameters throughout (DIFFERENT PARAMETERS RULE):
// mouse + keyboard input, multi-window resizable desktop UI,
// no touch, no haptics, no Compose. Dp → CGFloat points (same
// numbers; macOS points and Android dp are both
// density-independent units at 1×). Shapes are pure values
// (`MacPanelShape`, cycle 348); the view renders `.uniform(999)`
// as a capsule. The header marker is pure data
// (`MacPresetGroupHeaderMarker`); the view draws the text,
// chevron, bar, or badge-shaped box in the preset-group accent
// colour, which this file does not resolve.
//
// V-910.1 (cycle 348): the LCARS chat-bar inputShape is
// 20/10/20/10 and the feed shape is 16/8/8/8 — those live in
// `MacNavChromeGeometry.swift`, NOT in this file, and this leg
// does not touch them. The vectors Part D re-asserts both
// values still hold after this change.
//
// FORWARD/BACK: this leg changes NO forward/back behaviour on
// macOS. It adds pure style-table values; there is no live
// forward/back path on macOS today (no viewport, no dispatch
// loop, no prior `setMovement` call site), and none is added.
// When the world view lands, forward/back will MOVE via the
// cycle-346 dispatch adapter.
//
// STALE STICK: this leg adds no joystick state, so there is
// nothing to reset here. The cycle-347 pad model
// (`MacWorldMovementPadModel`) already observes the cycle-338
// store and resets joystick state to NEUTRAL on EVERY
// movement-style change from any path; a layout-pack change
// does not alter the stick's meaning, and the style values
// here are pure — they cannot hold a stale stick.
//
// Full parity spec + decision list:
// `docs/SETTINGSTHEME-STYLE-MACOS.md`.

// MARK: - Value types

/// The preset-group header marker `PresetGroupHeaderStrip`
/// draws before the group label — pure data; the view draws it
/// in the preset-group accent colour. Android draws every
/// marker with `groupAccent` (`SettingsThemeStyle.kt:331–360`
/// at `d7557524`).
enum MacPresetGroupHeaderMarker: Equatable {
    /// LCARS elbow pill — `size(width = 22.dp, height = 10.dp)`
    /// clipped to `RoundedCornerShape(999.dp)`.
    case pill(width: CGFloat, height: CGFloat, cornerRadius: CGFloat)
    /// Terminal text marker — `"::"` for BOTTOM_TERMINAL,
    /// `"[::]"` for PIP_BOY.
    case text(String)
    /// Stargate chevron — `size(width = 14.dp, height = 6.dp)`
    /// clipped to `RoundedCornerShape(2.dp)`.
    case chevron(width: CGFloat, height: CGFloat, cornerRadius: CGFloat)
    /// Art Deco / Press vertical bar — `size(width = 3.dp,
    /// height = 16.dp)`, square corners.
    case verticalBar(width: CGFloat, height: CGFloat)
    /// Default 10pt box, clipped to `badgeShape(layout)` by the
    /// view — used by every chrome without its own branch
    /// (TOP_PIVOT, BOTTOM_DOCK, ORBITAL_HUD, COMPACT_DOCK,
    /// LIQUID_GLASS, M3_EXPRESSIVE).
    case badgeBox(size: CGFloat)
}

// MARK: - Style tables

/// Pure settings-theme style tables for the Settings screen and
/// the Appearance picker — a verbatim port of the `when
/// (layout.navChrome)` switches in Android's
/// `SettingsThemeStyle.kt` at `d7557524`. Every function is
/// exhaustive over `MacNavChrome` (12 cases) and pure: same
/// inputs, same outputs, no views, no session.
enum MacSettingsThemeStyle {

    /// Android `formatTitle` (`SettingsThemeStyle.kt`): uppercases
    /// the title when the pack uppercases headers, else verbatim.
    /// Carried, not new — unchanged by a60b1d1c.
    static func formatTitle(_ raw: String, layout: MacLayoutPack) -> String {
        layout.uppercaseHeaders ? raw.uppercased() : raw
    }

    /// Android `listSpacing` (`SettingsThemeStyle.kt:87–94`):
    /// vertical spacing between settings list rows, in points.
    static func listSpacing(layout: MacLayoutPack) -> CGFloat {
        switch layout.navChrome {
        case .compactDock, .bottomTerminal, .pipBoy:
            return 10
        case .lcarsSplitFrame, .stargateCommand:
            return 12
        case .bottomDock, .bottomEditorial, .topPivot,
             .liquidGlass, .m3Expressive:
            return 14
        case .leftRail, .orbitalHud:
            return 12
        }
    }

    /// Android `buttonShape` (`SettingsThemeStyle.kt:96–108`):
    /// the corner shape for settings buttons and chips.
    static func buttonShape(layout: MacLayoutPack) -> MacPanelShape {
        switch layout.navChrome {
        case .topPivot:
            return .rectangle
        case .bottomTerminal, .pipBoy:
            return .uniform(2)
        case .bottomEditorial:
            return .uniform(2)
        case .leftRail, .stargateCommand:
            return .uniform(4)
        case .compactDock:
            return .uniform(8)
        case .lcarsSplitFrame, .orbitalHud, .liquidGlass, .m3Expressive:
            return .uniform(999)
        case .bottomDock:
            return .uniform(layout.cornerSmall)
        }
    }

    /// Android `badgeShape` (`SettingsThemeStyle.kt:110–121`):
    /// the corner shape for accent badges and the preset-group
    /// header marker's default box. Same 4-pack pattern as
    /// `buttonShape`, except BOTTOM_DOCK is a pill here (not
    /// `cornerSmall`) and COMPACT_DOCK is 6pt (not 8pt).
    static func badgeShape(layout: MacLayoutPack) -> MacPanelShape {
        switch layout.navChrome {
        case .topPivot:
            return .rectangle
        case .bottomTerminal, .bottomEditorial, .pipBoy:
            return .uniform(2)
        case .leftRail, .stargateCommand:
            return .uniform(4)
        case .compactDock:
            return .uniform(6)
        case .lcarsSplitFrame, .orbitalHud, .bottomDock,
             .liquidGlass, .m3Expressive:
            return .uniform(999)
        }
    }

    /// Android `PresetGroupHeaderStrip` marker switch
    /// (`SettingsThemeStyle.kt:331–360`): which marker the header
    /// strip draws before the group label for a layout pack.
    static func presetGroupHeaderMarker(layout: MacLayoutPack) -> MacPresetGroupHeaderMarker {
        switch layout.navChrome {
        case .lcarsSplitFrame:
            return .pill(width: 22, height: 10, cornerRadius: 999)
        case .bottomTerminal:
            return .text("::")
        case .pipBoy:
            return .text("[::]")
        case .stargateCommand:
            return .chevron(width: 14, height: 6, cornerRadius: 2)
        case .leftRail, .bottomEditorial:
            return .verticalBar(width: 3, height: 16)
        case .topPivot, .bottomDock, .orbitalHud, .compactDock,
             .liquidGlass, .m3Expressive:
            return .badgeBox(size: 10)
        }
    }
}

import Foundation
import SwiftUI

// MARK: - Theme & layout test vectors (mirror cycle 370, Android 853f4c00)
//
// Golden vectors mirroring the trunk's `ThemeAndLayoutTest`
// (`app/src/test/kotlin/app/linkpoint/viewer/theme/
// ThemeAndLayoutTest.kt` at Android `853f4c00`, 427 lines) —
// same cases, same inputs, same expected values, translated
// to macOS parameters:
//
// - The trunk's JUnit asserts become pure-Swift checks in
//   `checkAll()`, which returns one failure string per
//   failed vector (empty = all pass). macOS has no test
//   target in this repo, so the vectors live as data +
//   a checker the first Xcode run (or a Swift script
//   harness) can execute — the same pattern the trunk's
//   vectors use on the Apple side (`vectors.py` in the
//   Apple goal's `hidden_files` runs the equivalent
//   checks from Python; this file is the Swift source of
//   truth it checks against).
// - Deliberate translations: `FontFamily.SansSerif` /
//   `Monospace` become `MacPackFont.sans` / `.mono`;
//   `dp` geometry becomes CGFloat points (same numbers);
//   `NavChrome` cases become `MacNavChrome` cases;
//   `LayoutPacks.FEATURED_COMBOS` becomes
//   `MacFeaturedDesignCombos.all`. Every name, key,
//   hex token, corner, border, spacing, and tracking
//   value is verbatim from the landed Android defs.
// - The trunk's 56 × 17 WCAG matrix (952 combinations)
//   is NOT re-run here: `MacThemeBuilder` already
//   carries it and the cycle-35 vectors assert it —
//   this file asserts the cycle-370 deltas (counts,
//   new rows, predicate, combos, glass default) on top
//   of the existing catalogue.
// - Apple proof pending — no Xcode compile on this VM;
//   the vectors are verified here by the Python mirror
//   in the cycle record (`docs/MIRROR-CYCLE-370.md`).

/// Golden vectors for `MacPalettes`, `MacLayoutPacks`,
/// `MacNavChrome.supportsGlassEffects`,
/// `MacFeaturedDesignCombos`, and the glass-effects
/// preference in `MacAppearanceSettings`.
enum MacThemeAndLayoutTestVectors {
    /// Run every vector; returns failure descriptions,
    /// empty when all pass.
    static func checkAll() -> [String] {
        var failures: [String] = []
        failures += checkCatalogueCounts()
        failures += checkNewPalettes()
        failures += checkPaletteTokensAndFamilies()
        failures += checkNewLayoutPacks()
        failures += checkGlassEffectsPredicate()
        failures += checkFeaturedCombos()
        failures += checkGlassEffectsDefault()
        return failures
    }

    // MARK: - V1: counts (trunk `allPalettes…` / `allLayoutPacks…`)

    /// 56 Ktheme palettes × 17 layout packs = 952
    /// combinations; 17 distinct nav-chrome values; the
    /// 6 original packs + the 4 linkpoint-design packs +
    /// the 5 classic app-skin packs all present; unknown
    /// keys fall back to the defaults.
    static func checkCatalogueCounts() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append("V1 \(label)") }
        }
        check(MacPalettes.all.count == 56, "expected 56 palettes, got \(MacPalettes.all.count)")
        check(MacLayoutPacks.all.count == 17, "expected 17 layout packs, got \(MacLayoutPacks.all.count)")
        let layoutKeys = Set(MacLayoutPacks.all.map(\.key))
        check(layoutKeys.count == 17, "layout keys must be unique")
        check(Set(MacLayoutPacks.all.map(\.navChrome)).count == 17, "nav-chrome values must be distinct")
        check(layoutKeys.isSuperset(of: ["polished", "terminal", "lcars", "metro", "rule_rail", "press"]),
              "all 6 original layout packs must remain preserved")
        check(layoutKeys.isSuperset(of: ["pipboy", "stargate", "liquid_glass", "m3_expressive"]),
              "all 4 linkpoint-design layout packs must be present")
        check(layoutKeys.isSuperset(of: ["winamp", "win95", "frutiger_aero", "psp_xmb", "mac_aqua"]),
              "all 5 classic app skin layout packs must be present")
        check(MacLayoutPacks.byKey("unknown") == MacLayoutPacks.default, "unknown layout key must fall back to default")
        check(MacLayoutPacks.byKey(nil) == MacLayoutPacks.default, "nil layout key must fall back to default")
        check(MacPalettes.byKey("unknown").key == MacPalettes.all[0].key, "unknown palette key must fall back to first palette")
        return failures
    }

    // MARK: - V2: new palettes (trunk `Palettes.kt` +5 rows)

    /// The 5 classic app-skin palettes: keys, display
    /// names, light flags, and spot hex tokens verbatim
    /// from the landed Android defs.
    static func checkNewPalettes() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append("V2 \(label)") }
        }
        let expected: [(key: String, name: String, light: Bool, bg: UInt32, pri: UInt32)] = [
            ("winamp_classic", "Winamp Classic LED", false, 0xFF0B0E12, 0xFF42FF68),
            ("aero_aurora", "Aero Aurora Glass", false, 0xFF071522, 0xFF56DCFF),
            ("xmb_wave", "XMB Midnight Wave", false, 0xFF0B1121, 0xFF7FD4FF),
            ("win95_classic", "Windows 95 Classic", true, 0xFFDCE0E4, 0xFF0B2C8A),
            ("aqua_pinstripe", "Mac OS Aqua Pinstripe", true, 0xFFEDF1F7, 0xFF095CC2),
        ]
        for row in expected {
            let palette = MacPalettes.byKey(row.key)
            check(palette.key == row.key, "\(row.key) must resolve by key")
            check(palette.name == row.name, "\(row.key) name must be \(row.name)")
            check(palette.light == row.light, "\(row.key) light must be \(row.light)")
            check(palette.tokens["bg"] == row.bg, "\(row.key) bg must be \(String(format: "0x%08X", row.bg))")
            check(palette.tokens["pri"] == row.pri, "\(row.key) pri must be \(String(format: "0x%08X", row.pri))")
        }
        return failures
    }

    // MARK: - V3: tokens + family partition (trunk `paletteFamiliesPartitionAllPalettes`)

    /// Every palette carries all 23 required tokens with
    /// unique keys; the exact 56-palette family partition
    /// is 17 / 13 / 13 / 13; every daylight palette is
    /// light and every non-daylight palette is dark.
    static func checkPaletteTokensAndFamilies() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append("V3 \(label)") }
        }
        let keys = MacPalettes.all.map(\.key)
        check(keys.count == Set(keys).count, "palette keys must be unique")
        for palette in MacPalettes.all {
            for token in MacPalettes.requiredTokens {
                check(palette.tokens[token] != nil, "\(palette.key) must carry token \(token)")
            }
        }
        let terminalNeon = MacPalettes.all.filter { macPaletteFamily(of: $0) == .terminalNeon }
        let consoleAmber = MacPalettes.all.filter { macPaletteFamily(of: $0) == .consoleAmber }
        let metalJewel = MacPalettes.all.filter { macPaletteFamily(of: $0) == .metalJewel }
        let daylight = MacPalettes.all.filter { macPaletteFamily(of: $0) == .daylight }
        check(terminalNeon.count == 17, "terminalNeon must be 17, got \(terminalNeon.count)")
        check(consoleAmber.count == 13, "consoleAmber must be 13, got \(consoleAmber.count)")
        check(metalJewel.count == 13, "metalJewel must be 13, got \(metalJewel.count)")
        check(daylight.count == 13, "daylight must be 13, got \(daylight.count)")
        check(daylight.allSatisfy(\.light), "every daylight palette must be light")
        check(MacPalettes.all.filter { macPaletteFamily(of: $0) != .daylight }.allSatisfy { !$0.light },
              "every non-daylight palette must be dark")
        return failures
    }

    // MARK: - V4: new layout packs (trunk `layoutDisplayNamesFollowDesignD219CanonicalNames`)

    /// The 5 classic app-skin packs: name/key/geometry
    /// verbatim, the LIQUID_GLASS subtitle change, and
    /// the headline-weight rule for the new chrome.
    static func checkNewLayoutPacks() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append("V4 \(label)") }
        }
        check(MacLayoutPacks.winamp.name == "Winamp Classic" && MacLayoutPacks.winamp.key == "winamp", "WINAMP name/key")
        check(MacLayoutPacks.win95.name == "Windows 95" && MacLayoutPacks.win95.key == "win95", "WIN95 name/key")
        check(MacLayoutPacks.frutigerAero.name == "Frutiger Aero" && MacLayoutPacks.frutigerAero.key == "frutiger_aero", "FRUTIGER_AERO name/key")
        check(MacLayoutPacks.pspXmb.name == "PSP XMB" && MacLayoutPacks.pspXmb.key == "psp_xmb", "PSP_XMB name/key")
        check(MacLayoutPacks.macAqua.name == "Mac OS Aqua" && MacLayoutPacks.macAqua.key == "mac_aqua", "MAC_AQUA name/key")
        check(MacLayoutPacks.winamp.cornerSmall == 0 && MacLayoutPacks.winamp.cornerMedium == 1 && MacLayoutPacks.winamp.cornerLarge == 2
            && MacLayoutPacks.winamp.borderWidth == 1.5 && MacLayoutPacks.winamp.displayFont == .mono && MacLayoutPacks.winamp.bodyFont == .mono
            && MacLayoutPacks.winamp.spacingUnit == 8 && MacLayoutPacks.winamp.headerLetterSpacing == 1.1
            && MacLayoutPacks.winamp.uppercaseHeaders, "WINAMP geometry")
        check(MacLayoutPacks.win95.cornerSmall == 0 && MacLayoutPacks.win95.cornerMedium == 0 && MacLayoutPacks.win95.cornerLarge == 0
            && MacLayoutPacks.win95.borderWidth == 1.5 && MacLayoutPacks.win95.spacingUnit == 8
            && MacLayoutPacks.win95.headerLetterSpacing == 0.0, "WIN95 geometry")
        check(MacLayoutPacks.frutigerAero.cornerSmall == 10 && MacLayoutPacks.frutigerAero.cornerMedium == 14 && MacLayoutPacks.frutigerAero.cornerLarge == 18
            && MacLayoutPacks.frutigerAero.borderWidth == 1 && MacLayoutPacks.frutigerAero.spacingUnit == 10
            && MacLayoutPacks.frutigerAero.headerLetterSpacing == 0.2, "FRUTIGER_AERO geometry")
        check(MacLayoutPacks.pspXmb.cornerSmall == 8 && MacLayoutPacks.pspXmb.cornerMedium == 12 && MacLayoutPacks.pspXmb.cornerLarge == 16
            && MacLayoutPacks.pspXmb.borderWidth == 0.75 && MacLayoutPacks.pspXmb.spacingUnit == 10
            && MacLayoutPacks.pspXmb.headerLetterSpacing == 0.45, "PSP_XMB geometry")
        check(MacLayoutPacks.macAqua.cornerSmall == 8 && MacLayoutPacks.macAqua.cornerMedium == 12 && MacLayoutPacks.macAqua.cornerLarge == 16
            && MacLayoutPacks.macAqua.borderWidth == 1 && MacLayoutPacks.macAqua.spacingUnit == 10
            && MacLayoutPacks.macAqua.headerLetterSpacing == 0.15, "MAC_AQUA geometry")
        check(MacLayoutPacks.liquidGlass.subtitle == "Frosted refractive AGSL glass capsules, specular rims & HUD lenses",
              "LIQUID_GLASS subtitle must carry the AGSL wording")
        check(MacLayoutPacks.pspXmb.headlineWeight == .light, "PSP_XMB headline must be light")
        check(MacLayoutPacks.winamp.headlineWeight == .bold, "WINAMP headline must be bold")
        check(MacLayoutPacks.win95.headlineWeight == .bold, "WIN95 headline must be bold")
        check(MacLayoutPacks.frutigerAero.headlineWeight == .semibold, "FRUTIGER_AERO headline must be semibold")
        check(MacLayoutPacks.macAqua.headlineWeight == .semibold, "MAC_AQUA headline must be semibold")
        return failures
    }

    // MARK: - V5: glass predicate (trunk `NavChrome.supportsGlassEffects`)

    /// Exactly LIQUID_GLASS, FRUTIGER_AERO, MAC_AQUA,
    /// ORBITAL_HUD, BOTTOM_DOCK, and PSP_XMB support
    /// glass effects; the other 11 chrome values do not.
    static func checkGlassEffectsPredicate() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append("V5 \(label)") }
        }
        let glass: [MacNavChrome] = [.liquidGlass, .frutigerAero, .macAqua, .orbitalHud, .bottomDock, .pspXmb]
        for chrome in MacNavChrome.allCases {
            check(chrome.supportsGlassEffects == glass.contains(chrome),
                  "\(chrome.rawValue) supportsGlassEffects must be \(glass.contains(chrome))")
        }
        return failures
    }

    // MARK: - V6: featured combos (trunk `featuredDesignCombosResolveToValidLayoutsAndPalettes`)

    /// 12 curated combos with unique ids; every combo's
    /// layout and palette keys resolve; the 6 new combos
    /// (5 classic skins + Zune Metro) are present.
    static func checkFeaturedCombos() -> [String] {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append("V6 \(label)") }
        }
        let combos = MacFeaturedDesignCombos.all
        check(combos.count == 12, "expected 12 featured combos, got \(combos.count)")
        let ids = combos.map(\.id)
        check(ids.count == Set(ids).count, "featured combo ids must be unique")
        check(Set(ids).isSuperset(of: ["winamp_classic_combo", "win95_desktop", "frutiger_aero_glass",
                                        "psp_xmb_wave", "mac_aqua_gel", "metro_zune_hd"]),
              "all 6 new featured combos must be present")
        let layoutKeys = Set(MacLayoutPacks.all.map(\.key))
        let paletteKeys = Set(MacPalettes.all.map(\.key))
        for combo in combos {
            check(layoutKeys.contains(combo.layoutKey), "combo \(combo.id) layoutKey \(combo.layoutKey) must resolve")
            check(paletteKeys.contains(combo.paletteKey), "combo \(combo.id) paletteKey \(combo.paletteKey) must resolve")
        }
        return failures
    }

    // MARK: - V7: glass default (trunk `Prefs.glass_effects_enabled` / `Theme.kt`)

    /// Glass effects default on — the same default as
    /// Android's `glass_effects_enabled` and the CRT
    /// flag beside it.
    static func checkGlassEffectsDefault() -> [String] {
        var failures: [String] = []
        if !MacAppearanceSettings().glassEffectsEnabled {
            failures.append("V7 glassEffectsEnabled must default to true")
        }
        if !MacAppearanceSettings().crtEffectsEnabled {
            failures.append("V7 crtEffectsEnabled must still default to true")
        }
        return failures
    }
}

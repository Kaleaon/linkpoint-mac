import Foundation

// MARK: - Design-token contract (mirror cycle 478)
//
// Android PR #235 (merge 5de466d5) made design tokens build-time
// codegen: a checked-in canonical snapshot of linkpoint-design
// (13 layout packs + 43 palettes, each palette carrying 7 explicit
// M3 tonal surface tokens), deterministic generation of immutable
// catalogues, a parity verify wired into check/CI, zero new runtime
// dependencies, and platform extensions kept in separate files
// (8 layout + 19 palette = 21 x 62 = 1,302 combinations).
//
// macOS translation — the CONTRACT travels, not the generated
// Kotlin copies: no Gradle here, so the mac equivalents are a
// checked-in canonical snapshot + an Xcode build-phase parity
// check (or the vectors below until that phase exists), generated
// Swift catalogues that are never hand-edited, and mac extensions
// declared separately from canonical entries. Until the 6 new
// canonical palettes / 4 new canonical packs land as data, this
// policy pins exactly what is missing so the gap is measured, not
// vibes: mac today registers 37 canonical + 19 extension palettes
// (56) and 9 canonical + 8 extension packs (17).
//
// Credited prior macOS: cycle 35 MacPalettes/MacLayoutPacks/
// MacTheme/MacColorContrast (blend already interpolates sRGB
// channels — PR #235 moved Android's tint/shade from HSV to the
// same sRGB lerp, e.g. retro_os #000080 keeps exact hue under
// WCAG clamping), cycle 370 classic-skin palettes/packs, cycle
// 477 status-badge contrast over the compiled-in catalogue.
//
// Defects in the Android delta, recorded not copied:
//  * resolveKey does not trim or lowercase, so " pipboy " and
//    "PIPBOY" miss; mac normalises before lookup.
//  * metro's explicit surfaceContainerLow (0xFF0F0F0F) and
//    surfaceBright (0xFF1F1F1F) break the tonal ramp (near-black
//    steps inside a blue ramp) — canonical-data suspect to fix
//    upstream in linkpoint-design, not silently here.
//  * A sibling test still pinned the stale 56x17 catalogue after
//    the move to 62x21 (cycle 477 note); mac vectors pin ratios
//    and this contract's counts in one place only.

/// The seven explicit M3 tonal surface tokens a canonical palette
/// may carry (Android `PaletteDef.surfaceDim...surfaceBright`).
/// All optional: extension palettes carry none and fall back to
/// blends, exactly as Android does.
struct MacSurfaceTokens: Equatable {
    var surfaceDim: MacRGB?
    var surfaceContainerLowest: MacRGB?
    var surfaceContainerLow: MacRGB?
    var surfaceContainer: MacRGB?
    var surfaceContainerHigh: MacRGB?
    var surfaceContainerHighest: MacRGB?
    var surfaceBright: MacRGB?

    static let none = MacSurfaceTokens()
}

/// Resolved tonal surfaces for one palette (Android Theme.kt
/// surfLowest/surfLow/surfDefault/surfHigh/surfHighest/surfDim/
/// surfBright + rawSurf2 precedence).
struct MacResolvedSurfaces: Equatable {
    let surface2: MacRGB
    let lowest: MacRGB
    let low: MacRGB
    let container: MacRGB
    let high: MacRGB
    let highest: MacRGB
    let dim: MacRGB
    let bright: MacRGB
}

enum MacDesignTokenPolicy {
    // Canonical catalogue (linkpoint-design via PR #235 snapshot).
    static let canonicalPaletteKeys: [String] = [
        "ink", "pipboy_green", "pipboy_amber", "vaporwave",
        "retro_os", "cassette", "bauhaus", "midcentury",
        "vaulttec", "lcars", "metro", "metro_zune", "aero",
        "navy", "paper", "deco", "noir", "emerald", "amber",
        "crimson", "nouveau", "aurora", "burgundy", "calm",
        "charcoal", "deep", "forest", "rose", "royalb",
        "royals", "slatec", "slateg", "solarpunk", "cobalt",
        "gold", "lcars_tng", "metro_cyan", "stargate_atlantis",
        "stargate_sg1", "material_design", "material_design_dark",
        "liquid_glass", "liquid_glass_dark",
    ]
    static let canonicalLayoutKeys: [String] = [
        "terminal", "pipboy", "swiss", "brutalist", "skeuomorph",
        "lcars", "metro", "frutiger_aero", "rule_rail", "press",
        "liquid_glass", "m3_expressive", "cyberpunk",
    ]
    // Platform extensions: never canonical, never in the snapshot.
    static let extensionPaletteKeys: [String] = [
        "cyberv", "phosphor", "pipboy_blue", "pipboy_white",
        "synthwave", "cyber_ice", "winamp_classic",
        "obsidian_copper", "lcars_picard", "stargate_destiny",
        "aero_aurora", "celestial", "xmb_wave", "frost",
        "parchment", "pipboy_manual", "liquid_sky",
        "win95_classic", "aqua_pinstripe",
    ]
    static let extensionLayoutKeys: [String] = [
        "polished", "orbital", "compact", "stargate", "winamp",
        "win95", "psp_xmb", "mac_aqua",
    ]
    static let paletteAliases: [String: String] = [
        "pipboy": "pipboy_green",
    ]
    static let layoutAliases: [String: String] = [
        "art_deco": "rule_rail",
        "modern_glass": "liquid_glass",
        "material3": "m3_expressive",
        "sweep": "lcars",
        "tiles": "metro",
        "glass": "frutiger_aero",
        "rules": "rule_rail",
    ]
    /// New in PR #235; the measured mac catch-up queue.
    static let missingCanonicalPalettes: [String] = [
        "vaporwave", "retro_os", "cassette", "bauhaus",
        "midcentury", "vaulttec",
    ]
    static let missingCanonicalLayouts: [String] = [
        "swiss", "brutalist", "skeuomorph", "cyberpunk",
    ]
    /// Canonical fixes PR #235 made that mac data must match when
    /// the snapshot lands: rule_rail corners are 0pt, press body
    /// font is serif; drifted hexes reconciled for lcars, metro,
    /// pipboy_green, paper.
    static let canonicalFixNotes: [String] = [
        "rule_rail cornerSmall/Medium/Large = 0",
        "press bodyFontFamily = serif",
        "hex reconciled: lcars, metro, pipboy_green, paper",
    ]

    private static func normalised(_ key: String?) -> String? {
        guard let key else { return nil }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Resolve a palette key/alias against a registered set.
    /// Alias targets must themselves be registered (Android rule);
    /// unknown or blank resolves to nil, never a silent default.
    static func resolvePaletteKey(
        _ key: String?, registered: Set<String>
    ) -> String? {
        guard let raw = normalised(key) else { return nil }
        let mapped = paletteAliases[raw] ?? raw
        return registered.contains(mapped) ? mapped : nil
    }

    static func resolveLayoutKey(
        _ key: String?, registered: Set<String>
    ) -> String? {
        guard let raw = normalised(key) else { return nil }
        let mapped = layoutAliases[raw] ?? raw
        return registered.contains(mapped) ? mapped : nil
    }

    static func isCanonicalPalette(_ key: String?) -> Bool {
        guard let raw = normalised(key) else { return false }
        return canonicalPaletteKeys.contains(paletteAliases[raw] ?? raw)
    }

    static func isCanonicalLayout(_ key: String?) -> Bool {
        guard let raw = normalised(key) else { return false }
        return canonicalLayoutKeys.contains(layoutAliases[raw] ?? raw)
    }

    /// Catalogue audit: canonical entries not yet registered, and
    /// registered keys that are neither canonical nor declared
    /// extensions (drift the parity check must fail on).
    static func audit(
        registeredPalettes: Set<String>,
        registeredLayouts: Set<String>
    ) -> (missingPalettes: [String], missingLayouts: [String],
          undeclaredPalettes: [String], undeclaredLayouts: [String]) {
        (
            canonicalPaletteKeys.filter { !registeredPalettes.contains($0) },
            canonicalLayoutKeys.filter { !registeredLayouts.contains($0) },
            registeredPalettes
                .subtracting(canonicalPaletteKeys)
                .subtracting(extensionPaletteKeys).sorted(),
            registeredLayouts
                .subtracting(canonicalLayoutKeys)
                .subtracting(extensionLayoutKeys).sorted()
        )
    }

    /// Android Theme.kt surface precedence, verbatim semantics:
    /// explicit token wins only when not forceVoid (LCARS void
    /// overrides preserved); surfaceContainerHigh also replaces
    /// surf2 (the status-token third surface); otherwise the
    /// pre-#235 blends. `ink` is the contrast-resolved ink.
    static func resolveSurfaces(
        explicit: MacSurfaceTokens,
        forceVoid: Bool,
        effectiveLight: Bool,
        rawBg: MacRGB,
        rawSurf: MacRGB,
        rawSurf2: MacRGB,
        ink: MacRGB
    ) -> MacResolvedSurfaces {
        func pick(_ token: MacRGB?, _ fallback: MacRGB) -> MacRGB {
            (!forceVoid ? token : nil) ?? fallback
        }
        let surface2 = pick(explicit.surfaceContainerHigh, rawSurf2)
        let lowest = pick(
            explicit.surfaceContainerLowest,
            effectiveLight ? .white : rawBg)
        let low = pick(
            explicit.surfaceContainerLow,
            MacColorContrast.blend(rawBg, rawSurf, 0.55))
        let container = pick(explicit.surfaceContainer, rawSurf)
        let high = pick(explicit.surfaceContainerHigh, surface2)
        let highest = pick(
            explicit.surfaceContainerHighest,
            MacColorContrast.blend(
                rawSurf2, ink, effectiveLight ? 0.08 : 0.10))
        let dim = pick(
            explicit.surfaceDim,
            effectiveLight
                ? MacColorContrast.blend(rawBg, ink, 0.06) : rawBg)
        let bright = pick(
            explicit.surfaceBright,
            effectiveLight ? .white : highest)
        return MacResolvedSurfaces(
            surface2: surface2, lowest: lowest, low: low,
            container: container, high: high, highest: highest,
            dim: dim, bright: bright)
    }
}

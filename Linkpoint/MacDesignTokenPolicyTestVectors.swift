import Foundation

// Mirror cycle 478 pinned vectors: design-token contract
// (Android PR #235). Pure Foundation; on this VM verified by the
// python mirror in docs/MIRROR-CYCLE-478.md (no Xcode —
// UNVERIFIED-ON-APPLE).

enum MacDesignTokenPolicyTestVectors {
    static func pinnedVectors478() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Policy = MacDesignTokenPolicy

        out["canonicalCounts"] =
            Policy.canonicalPaletteKeys.count == 43
            && Policy.canonicalLayoutKeys.count == 13
            && Policy.extensionPaletteKeys.count == 19
            && Policy.extensionLayoutKeys.count == 8
            && (43 + 19) * (13 + 8) == 1302
        out["noCanonicalExtensionOverlap"] =
            Set(Policy.canonicalPaletteKeys)
                .isDisjoint(with: Policy.extensionPaletteKeys)
            && Set(Policy.canonicalLayoutKeys)
                .isDisjoint(with: Policy.extensionLayoutKeys)
            && Set(Policy.canonicalPaletteKeys).count == 43
            && Set(Policy.canonicalLayoutKeys).count == 13

        // Current mac catalogue: exactly the PR #235 additions
        // missing, nothing undeclared.
        let palettes = Set(MacPalettes.all.map { $0.key })
        let layouts = Set(MacLayoutPacks.all.map { $0.key })
        let audit = Policy.audit(
            registeredPalettes: palettes, registeredLayouts: layouts)
        out["macCatalogueGapIsPr235Additions"] =
            palettes.count == 56 && layouts.count == 17
            && audit.missingPalettes == Policy.missingCanonicalPalettes
            && audit.missingLayouts == Policy.missingCanonicalLayouts
            && audit.undeclaredPalettes.isEmpty
            && audit.undeclaredLayouts.isEmpty

        // Aliases resolve only to registered targets; mac
        // normalisation fixes Android's no-trim/no-case defect.
        out["aliases"] =
            Policy.resolvePaletteKey("pipboy", registered: palettes)
                == "pipboy_green"
            && Policy.resolvePaletteKey(" PIPBOY ", registered: palettes)
                == "pipboy_green"
            && Policy.resolveLayoutKey("art_deco", registered: layouts)
                == "rule_rail"
            && Policy.resolveLayoutKey("material3", registered: layouts)
                == "m3_expressive"
            && Policy.resolveLayoutKey("modern_glass", registered: layouts)
                == "liquid_glass"
            && Policy.resolvePaletteKey("vaporwave", registered: palettes)
                == nil
            && Policy.resolvePaletteKey("  ", registered: palettes) == nil
            && Policy.resolvePaletteKey(nil, registered: palettes) == nil
            && Policy.isCanonicalPalette("pipboy")
            && !Policy.isCanonicalPalette("cyberv")
            && Policy.isCanonicalLayout("cyberpunk")
            && !Policy.isCanonicalLayout("mac_aqua")

        // Surface precedence: explicit wins, void overrides,
        // containerHigh replaces surf2, blends are the fallback.
        let bg = MacRGB(argb: 0xFF101418)
        let surf = MacRGB(argb: 0xFF1A2028)
        let surf2 = MacRGB(argb: 0xFF242E3A)
        let ink = MacRGB(argb: 0xFFE8EEF4)
        var explicit = MacSurfaceTokens.none
        explicit.surfaceContainerHigh = MacRGB(argb: 0xFF33404F)
        explicit.surfaceBright = MacRGB(argb: 0xFF3D4A5C)
        let resolved = Policy.resolveSurfaces(
            explicit: explicit, forceVoid: false,
            effectiveLight: false, rawBg: bg, rawSurf: surf,
            rawSurf2: surf2, ink: ink)
        out["explicitSurfacesWin"] =
            resolved.surface2 == MacRGB(argb: 0xFF33404F)
            && resolved.high == MacRGB(argb: 0xFF33404F)
            && resolved.bright == MacRGB(argb: 0xFF3D4A5C)
            && resolved.container == surf
            && resolved.lowest == bg
            && resolved.dim == bg
            && resolved.low == MacColorContrast.blend(bg, surf, 0.55)
            && resolved.highest
                == MacColorContrast.blend(surf2, ink, 0.10)
        let voided = Policy.resolveSurfaces(
            explicit: explicit, forceVoid: true,
            effectiveLight: false, rawBg: bg, rawSurf: surf,
            rawSurf2: surf2, ink: ink)
        out["voidOverridesExplicit"] =
            voided.surface2 == surf2 && voided.high == surf2
            && voided.bright == voided.highest
        let light = Policy.resolveSurfaces(
            explicit: .none, forceVoid: false,
            effectiveLight: true, rawBg: bg, rawSurf: surf,
            rawSurf2: surf2, ink: ink)
        out["lightFallbacks"] =
            light.lowest == .white && light.bright == .white
            && light.dim == MacColorContrast.blend(bg, ink, 0.06)
            && light.highest
                == MacColorContrast.blend(surf2, ink, 0.08)

        // sRGB lerp (PR #235 tint/shade): midpoint of #000080
        // toward white keeps blue dominant, hue preserved.
        let navy = MacRGB(argb: 0xFF000080)
        let tinted = MacColorContrast.blend(navy, .white, 0.5)
        out["srgbTintPreservesHue"] =
            tinted.blue > tinted.red && tinted.red == tinted.green

        return out
    }
}

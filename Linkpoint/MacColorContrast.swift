import Foundation

// MARK: - WCAG 2.1 contrast + hue-preserving colour adjustment (mirror cycle 35)
//
// A line-for-line port of Android's `ColorContrast.kt` (Linkpoint-Android
// commit `4c7ea6f7`, theme/ColorContrast.kt, 149 lines) into framework-free
// Swift, so the same numbers can be verified here without a device and
// without Xcode. The design contract is NEW-VERSION-DESIGN.md §7:
// every semantic foreground token passes `ensureMinContrast` against
// both `bg` and `surf` (>= 4.5:1 text, >= 3.0:1 chrome), hue-preserving.
//
// `MacRGB` carries sRGB channels as Doubles in [0, 1]; alpha is always
// opaque (the Kotlin side copies alpha = 1f everywhere before measuring,
// and this port does the same at the boundary — palette tokens are
// 0xFF-prefixed ARGB hex, so nothing is ever translucent here).
//
// Differences from the Kotlin original, all deliberate:
//   * No Compose `Color` — `MacRGB` is plain data, and `Color` only
//     enters in `MacTheme.swift` where the resolved scheme is handed
//     to SwiftUI. The pure math stays testable in the Python vectors
//     harness, which transliterates these functions exactly.
//   * `lerp` is spelled out (Swift has no Compose `lerp`).

/// An opaque sRGB colour: channels in [0, 1].
struct MacRGB: Equatable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    static let black = MacRGB(red: 0, green: 0, blue: 0)
    static let white = MacRGB(red: 1, green: 1, blue: 1)

    /// From a 0xAARRGGBB token (the Android palette form). The alpha
    /// byte is ignored — every token in `MacPalettes` is 0xFF opaque,
    /// and every contrast measurement is made on opaque colours.
    init(argb: UInt32) {
        self.red = Double((argb >> 16) & 0xFF) / 255.0
        self.green = Double((argb >> 8) & 0xFF) / 255.0
        self.blue = Double(argb & 0xFF) / 255.0
    }

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Back to a 0xFFRRGGBB token (for the vectors harness and logs).
    var argbToken: UInt32 {
        let r = UInt32((red * 255.0).rounded()) & 0xFF
        let g = UInt32((green * 255.0).rounded()) & 0xFF
        let b = UInt32((blue * 255.0).rounded()) & 0xFF
        return 0xFF000000 | (r << 16) | (g << 8) | b
    }
}

/// WCAG 2.1 contrast and hue-preserving colour adjustment helpers
/// (design §7). Pure Swift, no framework calls.
enum MacColorContrast {
    /// WCAG AA minimum for text.
    static let wcagAAText = 4.5
    /// WCAG AA minimum for chrome (non-text UI).
    static let wcagAAChrome = 3.0

    private static func linearize(_ channel: Double) -> Double {
        let c = min(max(channel, 0.0), 1.0)
        if c <= 0.04045 {
            return c / 12.92
        }
        return pow((c + 0.055) / 1.055, 2.4)
    }

    /// Relative luminance per WCAG 2.1 (0.0 black .. 1.0 white).
    static func relativeLuminance(_ color: MacRGB) -> Double {
        0.2126 * linearize(color.red)
            + 0.7152 * linearize(color.green)
            + 0.0722 * linearize(color.blue)
    }

    /// Contrast ratio in [1.0, 21.0] between two opaque colours.
    static func contrastRatio(_ a: MacRGB, _ b: MacRGB) -> Double {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        let hi = max(la, lb)
        let lo = min(la, lb)
        return (hi + 0.05) / (lo + 0.05)
    }

    /// Blend `a` toward `b` by `fraction` in [0, 1].
    static func blend(_ a: MacRGB, _ b: MacRGB, _ fraction: Double) -> MacRGB {
        let f = min(max(fraction, 0.0), 1.0)
        return MacRGB(
            red: a.red + (b.red - a.red) * f,
            green: a.green + (b.green - a.green) * f,
            blue: a.blue + (b.blue - a.blue) * f
        )
    }

    /// Adjusts `fg` in lightness (blending toward white or black to
    /// preserve hue) until its contrast ratio against `bg` is at
    /// least `minRatio`. Returns `fg` untouched if it already meets
    /// `minRatio`.
    static func ensureMinContrast(_ fg: MacRGB, _ bg: MacRGB, minRatio: Double = wcagAAText) -> MacRGB {
        if contrastRatio(fg, bg) >= minRatio { return fg }

        let bgLum = relativeLuminance(bg)
        let towardWhite = searchToward(fg, .white, bg, minRatio)
        let towardBlack = searchToward(fg, .black, bg, minRatio)

        let preferLight = bgLum < 0.35
        let primaryCandidate = preferLight ? towardWhite : towardBlack
        let fallbackCandidate = preferLight ? towardBlack : towardWhite

        if let primaryCandidate { return primaryCandidate }
        if let fallbackCandidate { return fallbackCandidate }

        // Neither direction reached minRatio (e.g. mid-grey bg with a
        // high threshold): pick maximum contrast.
        return contrastRatio(.white, bg) >= contrastRatio(.black, bg) ? .white : .black
    }

    /// Adjusts `fg` so it meets `minRatio` against BOTH `bg1` and
    /// `bg2` (e.g. screen `bg` and elevated `surf`), preserving hue
    /// where possible.
    static func ensureMinContrastAgainstBoth(
        _ fg: MacRGB,
        _ bg1: MacRGB,
        _ bg2: MacRGB,
        minRatio: Double = wcagAAText
    ) -> MacRGB {
        if contrastRatio(fg, bg1) >= minRatio && contrastRatio(fg, bg2) >= minRatio {
            return fg
        }

        let avgLum = (relativeLuminance(bg1) + relativeLuminance(bg2)) / 2.0
        let towardWhite = searchTowardBoth(fg, .white, bg1, bg2, minRatio)
        let towardBlack = searchTowardBoth(fg, .black, bg1, bg2, minRatio)

        let preferLight = avgLum < 0.35
        let primaryCandidate = preferLight ? towardWhite : towardBlack
        let fallbackCandidate = preferLight ? towardBlack : towardWhite

        if let primaryCandidate { return primaryCandidate }
        if let fallbackCandidate { return fallbackCandidate }

        let whiteMin = min(contrastRatio(.white, bg1), contrastRatio(.white, bg2))
        let blackMin = min(contrastRatio(.black, bg1), contrastRatio(.black, bg2))
        return whiteMin >= blackMin ? .white : .black
    }

    /// Picks the best legible foreground on `container`: keeps
    /// `preferred` if it meets `minRatio`, otherwise tries
    /// `alternate`, otherwise adjusts `preferred` via
    /// `ensureMinContrast`.
    static func bestOnColor(
        _ container: MacRGB,
        preferred: MacRGB,
        alternate: MacRGB? = nil,
        minRatio: Double = wcagAAText
    ) -> MacRGB {
        if contrastRatio(preferred, container) >= minRatio { return preferred }
        if let alternate, contrastRatio(alternate, container) >= minRatio { return alternate }
        return ensureMinContrast(preferred, container, minRatio: minRatio)
    }

    private static func searchToward(_ fg: MacRGB, _ target: MacRGB, _ bg: MacRGB, _ minRatio: Double) -> MacRGB? {
        if contrastRatio(target, bg) < minRatio { return nil }
        var lo = 0.0
        var hi = 1.0
        for _ in 0..<16 {
            let mid = (lo + hi) * 0.5
            let c = blend(fg, target, mid)
            if contrastRatio(c, bg) >= minRatio { hi = mid } else { lo = mid }
        }
        return blend(fg, target, hi)
    }

    private static func searchTowardBoth(
        _ fg: MacRGB,
        _ target: MacRGB,
        _ bg1: MacRGB,
        _ bg2: MacRGB,
        _ minRatio: Double
    ) -> MacRGB? {
        if contrastRatio(target, bg1) < minRatio || contrastRatio(target, bg2) < minRatio { return nil }
        var lo = 0.0
        var hi = 1.0
        for _ in 0..<16 {
            let mid = (lo + hi) * 0.5
            let c = blend(fg, target, mid)
            if contrastRatio(c, bg1) >= minRatio && contrastRatio(c, bg2) >= minRatio { hi = mid } else { lo = mid }
        }
        return blend(fg, target, hi)
    }
}

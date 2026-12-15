import Foundation
import Observation
import SwiftUI

// MARK: - Resolved theme (mirror cycle 35)
//
// A slot-for-slot port of Android's `buildLinkpointColorScheme` +
// `buildLinkpointExtraColors` (Linkpoint-Android commit `4c7ea6f7`,
// theme/Theme.kt) into macOS parameters. There is no Material 3
// `ColorScheme` on macOS, so the resolved scheme is a plain struct of
// `MacRGB` slots the views read directly — same token names, same
// blends, same WCAG enforcement, same LCARS-void handling — and a
// `Color` accessor per slot for SwiftUI. The Python vectors harness
// transliterates `MacThemeBuilder.build` exactly and asserts the same
// WCAG matrix Android's `ThemeAndLayoutTest` asserts (4.5:1 text /
// 3.0:1 chrome, 56 palettes × 17 layouts = 952 combinations).
//
// Cycle 81 note (mirror cycle 81, Dec 2, 2026): Android 1440e2c4
// LANDED here (PR #7 follow-up) — the ok/warn/info/badge status
// tokens are now enforced to ≥3.0:1 chrome against a THIRD surface
// (surf2 / surfaceContainerHigh) via `statusToken`, and accent
// chrome resolves its matched on-colour via
// `MacResolvedTheme.onColorFor` (never `onPrimary` over a
// non-primary accent). No palette token values changed: the trio
// is builder-side, exactly as on Android (see the cycle-81 vectors
// Part D / V4). The V4 raw values stand: aero pri vs bg 2.11,
// solarpunk pri vs bg 2.49 — the builder lifts the resolved pri
// to ≥3.0 chrome; the raw tokens are never edited.
//
// The fallback `?? .black` on a missing token is unreachable in
// practice: the catalogue is compiled in and the vectors assert all
// 56 palettes carry all 23 required tokens. It exists only so a
// corrupt hand-edited file can never crash the app at launch.

/// The fully resolved colours for one palette × layout pair.
struct MacResolvedTheme: Equatable {
    let background: MacRGB
    let surface: MacRGB
    let surface2: MacRGB
    let ink: MacRGB
    let ink2: MacRGB
    let primary: MacRGB
    let onPrimary: MacRGB
    let primaryContainer: MacRGB
    let onPrimaryContainer: MacRGB
    let secondary: MacRGB
    let onSecondary: MacRGB
    let secondaryContainer: MacRGB
    let onSecondaryContainer: MacRGB
    let tertiary: MacRGB
    let onTertiary: MacRGB
    let tertiaryContainer: MacRGB
    let onTertiaryContainer: MacRGB
    let error: MacRGB
    let onError: MacRGB
    let errorContainer: MacRGB
    let onErrorContainer: MacRGB
    let outline: MacRGB
    let outlineVariant: MacRGB
    let inverseSurface: MacRGB
    let inverseOnSurface: MacRGB
    let inversePrimary: MacRGB
    let surfaceBright: MacRGB
    let surfaceDim: MacRGB
    let surfaceLowest: MacRGB
    let surfaceLow: MacRGB
    let surfaceHigh: MacRGB
    let surfaceHighest: MacRGB
    let ok: MacRGB
    let warn: MacRGB
    let info: MacRGB
    let badge: MacRGB
    let onBadge: MacRGB
    let onOk: MacRGB
    let onWarn: MacRGB
    let onInfo: MacRGB
    let sky1: MacRGB
    let sky2: MacRGB
    let ground: MacRGB
    let ground2: MacRGB
    /// Whether the resolved scheme reads as light (drives
    /// `preferredColorScheme` at the app level). LCARS void forces
    /// dark regardless of palette polarity.
    let isLight: Bool

    /// SwiftUI colours, one accessor per slot.
    var backgroundColor: Color { Color(macRGB: background) }
    var surfaceColor: Color { Color(macRGB: surface) }
    var inkColor: Color { Color(macRGB: ink) }
    var ink2Color: Color { Color(macRGB: ink2) }
    var primaryColor: Color { Color(macRGB: primary) }
    var onPrimaryColor: Color { Color(macRGB: onPrimary) }
    var secondaryColor: Color { Color(macRGB: secondary) }
    var errorColor: Color { Color(macRGB: error) }
    var outlineColor: Color { Color(macRGB: outline) }
    var outlineVariantColor: Color { Color(macRGB: outlineVariant) }
    var okColor: Color { Color(macRGB: ok) }
    var warnColor: Color { Color(macRGB: warn) }
    var infoColor: Color { Color(macRGB: info) }
    var badgeColor: Color { Color(macRGB: badge) }

    /// The foreground token the theme pairs with `accent` when it
    /// is one of the scheme's or Linkpoint's accent slots
    /// (secondary / tertiary / error / ok / warn / info / badge).
    /// Falls back to `onPrimary` for the primary slot and any
    /// custom accent — Android `ColorScheme.onColorFor`
    /// (`ThemedToolChrome.kt`, 1440e2c4), translated: macOS has
    /// no Material 3 `ColorScheme`, so the resolved theme struct
    /// carries the rule. Using the matched on-colour keeps panel
    /// titles and active HUD-chip labels legible for every
    /// palette × layout combination (onPrimary alone drops below
    /// 2.4:1 on some accents). The if-chain is deliberate: a
    /// `switch` over an `Equatable` struct would bind its cases
    /// instead of comparing them.
    /// No call sites on macOS yet — there is no ThemedToolChrome
    /// port (the rule lands with the helper so the chrome cannot
    /// be built without it).
    func onColorFor(accent: MacRGB) -> MacRGB {
        if accent == secondary { return onSecondary }
        if accent == tertiary { return onTertiary }
        if accent == error { return onError }
        if accent == ok { return onOk }
        if accent == warn { return onWarn }
        if accent == info { return onInfo }
        if accent == badge { return onBadge }
        return onPrimary
    }
}

extension Color {
    /// A SwiftUI colour from an opaque sRGB triple.
    init(macRGB: MacRGB) {
        self.init(red: macRGB.red, green: macRGB.green, blue: macRGB.blue)
    }
}

/// Pure, unit-testable resolved-scheme builder for any
/// `MacPaletteDef` × `MacLayoutPack` pair — the Android
/// `buildLinkpointColorScheme` / `buildLinkpointExtraColors` logic,
/// transliterated.
enum MacThemeBuilder {
    static func build(palette: MacPaletteDef, layout: MacLayoutPack) -> MacResolvedTheme {
        func token(_ key: String) -> MacRGB { palette.color(key) ?? .black }

        let forceVoid = layout.useVoidBackground
        let effectiveLight = palette.light && !forceVoid

        let rawBg = forceVoid ? .black : token("bg")
        let rawSurf = forceVoid ? MacRGB(argb: 0xFF0E0E14) : token("surf")
        let rawSurf2 = forceVoid ? MacRGB(argb: 0xFF1A1A24) : token("surf2")

        let rawInk = (forceVoid && palette.light) ? MacRGB(argb: 0xFFF4F6FA) : token("ink")
        let rawInk2 = (forceVoid && palette.light) ? MacRGB(argb: 0xFFC2C9D6) : token("ink2")

        let ink = MacColorContrast.ensureMinContrastAgainstBoth(rawInk, rawBg, rawSurf)
        let ink2 = MacColorContrast.ensureMinContrastAgainstBoth(rawInk2, rawBg, rawSurf)

        let pri = MacColorContrast.ensureMinContrastAgainstBoth(token("pri"), rawBg, rawSurf, minRatio: MacColorContrast.wcagAAChrome)
        let onPri = MacColorContrast.bestOnColor(pri, preferred: token("onpri"), alternate: ink)

        let rawPriC = (forceVoid && palette.light) ? MacColorContrast.blend(pri, rawBg, 0.72) : token("priC")
        let onPriC = MacColorContrast.bestOnColor(rawPriC, preferred: token("onpriC"), alternate: ink)

        let sec = MacColorContrast.ensureMinContrastAgainstBoth(token("sec"), rawBg, rawSurf, minRatio: MacColorContrast.wcagAAChrome)
        let onSec = MacColorContrast.bestOnColor(sec, preferred: token("onsec"), alternate: ink)

        let secContainer = effectiveLight
            ? MacColorContrast.blend(sec, rawSurf, 0.76)
            : MacColorContrast.blend(sec, rawSurf2, 0.65)
        let onSecContainer = MacColorContrast.bestOnColor(secContainer, preferred: ink, alternate: rawBg)

        let tert = MacColorContrast.ensureMinContrastAgainstBoth(token("sec2"), rawBg, rawSurf, minRatio: MacColorContrast.wcagAAChrome)
        let onTert = MacColorContrast.bestOnColor(tert, preferred: rawBg, alternate: ink)

        let tertContainer = effectiveLight
            ? MacColorContrast.blend(tert, rawSurf, 0.78)
            : MacColorContrast.blend(tert, rawSurf2, 0.68)
        let onTertContainer = MacColorContrast.bestOnColor(tertContainer, preferred: ink, alternate: rawBg)

        let err = MacColorContrast.ensureMinContrastAgainstBoth(token("err"), rawBg, rawSurf)
        let onErr = MacColorContrast.bestOnColor(err, preferred: effectiveLight ? .white : rawBg, alternate: ink)
        let errContainer = effectiveLight
            ? MacColorContrast.blend(err, .white, 0.84)
            : MacColorContrast.blend(err, rawBg, 0.72)
        let onErrContainer = MacColorContrast.bestOnColor(errContainer, preferred: ink, alternate: err)

        let outv = forceVoid ? MacColorContrast.blend(pri, rawSurf2, 0.55) : token("outv")

        let surfLowest = effectiveLight ? MacRGB.white : rawBg
        let surfLow = MacColorContrast.blend(rawBg, rawSurf, 0.55)
        let surfHigh = rawSurf2
        let surfHighest = effectiveLight
            ? MacColorContrast.blend(rawSurf2, ink, 0.08)
            : MacColorContrast.blend(rawSurf2, ink, 0.10)
        let surfDim = effectiveLight ? MacColorContrast.blend(rawBg, ink, 0.06) : rawBg
        let surfBright = effectiveLight ? MacRGB.white : surfHighest

        let inverseSurface = ink
        let inverseOnSurface = MacColorContrast.bestOnColor(inverseSurface, preferred: rawBg, alternate: rawSurf)
        let inversePrimary = MacColorContrast.ensureMinContrast(pri, inverseSurface, minRatio: MacColorContrast.wcagAAChrome)

        // Status tokens are drawn as text and accents on
        // elevated tool-panel containers, not only on bg/surf, so
        // they must hold chrome contrast against the third
        // surface too (surf2 == surfaceContainerHigh) — Android
        // `statusToken` (`Theme.kt`, 1440e2c4; mirror cycle 81).
        func statusToken(_ raw: MacRGB) -> MacRGB {
            MacColorContrast.ensureMinContrast(
                MacColorContrast.ensureMinContrastAgainstBoth(
                    raw, rawBg, rawSurf, minRatio: MacColorContrast.wcagAAChrome),
                rawSurf2,
                minRatio: MacColorContrast.wcagAAChrome)
        }

        let ok = statusToken(token("ok"))
        let warn = statusToken(token("warn"))
        let info = statusToken(token("info"))
        let badge = statusToken(token("bdg"))
        let onBadge = MacColorContrast.bestOnColor(badge, preferred: token("onbdg"), alternate: ink)
        let onOk = MacColorContrast.bestOnColor(ok, preferred: rawBg, alternate: ink)
        let onWarn = MacColorContrast.bestOnColor(warn, preferred: rawBg, alternate: ink)
        let onInfo = MacColorContrast.bestOnColor(info, preferred: rawBg, alternate: ink)

        return MacResolvedTheme(
            background: rawBg, surface: rawSurf, surface2: rawSurf2,
            ink: ink, ink2: ink2,
            primary: pri, onPrimary: onPri,
            primaryContainer: rawPriC, onPrimaryContainer: onPriC,
            secondary: sec, onSecondary: onSec,
            secondaryContainer: secContainer, onSecondaryContainer: onSecContainer,
            tertiary: tert, onTertiary: onTert,
            tertiaryContainer: tertContainer, onTertiaryContainer: onTertContainer,
            error: err, onError: onErr,
            errorContainer: errContainer, onErrorContainer: onErrContainer,
            outline: ink2, outlineVariant: outv,
            inverseSurface: inverseSurface, inverseOnSurface: inverseOnSurface,
            inversePrimary: inversePrimary,
            surfaceBright: surfBright, surfaceDim: surfDim,
            surfaceLowest: surfLowest, surfaceLow: surfLow,
            surfaceHigh: surfHigh, surfaceHighest: surfHighest,
            ok: ok, warn: warn, info: info,
            badge: badge, onBadge: onBadge,
            onOk: onOk, onWarn: onWarn, onInfo: onInfo,
            sky1: token("sky1"), sky2: token("sky2"),
            ground: token("gnd"), ground2: token("gnd2"),
            isLight: effectiveLight
        )
    }
}

// MARK: - Appearance settings (per account)

/// The persisted appearance choice: one layout pack key + one colour
/// pack key + the docked-layout flag. Defaults match Android's `Prefs` defaults
/// (palette "ink", layout "polished", docked layout off).
struct MacAppearanceSettings: Codable, Equatable {
    var paletteKey: String = MacAppearanceSettings.defaultPaletteKey
    var layoutKey: String = MacAppearanceSettings.defaultLayoutKey
    /// Docked layout (desktop overhaul O2, mirror cycle 125): the
    /// session window's docked (docked-panels) shape vs the
    /// diagnostics scaffold. Default ON since the 2026-12-04
    /// modernization programme (Joe's order: "fix and modernize
    /// all of linkpoint-pc", mirror cycle 137) — the world-first
    /// docked window is the default experience, and the scaffold
    /// stays reachable by unchecking the Settings toggle (an
    /// explicitly stored "false" is honoured forever; only a
    /// missing key defaults to docked — the Codable default
    /// below). The Windows key is `layout.docked.enabled`
    /// (`AppConfig.dockedLayoutEnabled`); this JSON field is the
    /// macOS store's name for the same flag. Read once, at
    /// session-window build time; toggling takes effect at the
    /// next login, never mid-session (D-O2-1/D-O2-2).
    var dockedLayoutEnabled: Bool = true

    /// CRT scanline & phosphor vignette overlay when the
    /// Pip-Boy layout pack is active (mirror cycle 350, R2:
    /// Android `Prefs.crt_effects_enabled`, default true —
    /// `AppearancePicker.kt` reads it through the host and
    /// the live preview card + layout section switch ride
    /// on it). Persisted per account like the pack keys;
    /// the Appearance pane's CRT toggle writes it, the live
    /// preview card reads it.
    var crtEffectsEnabled: Bool = true

    /// Liquid Glass refractive shaders, frosted blur, and animated
    /// silk-wave effects (mirror cycle 370: Android
    /// `Prefs.glass_effects_enabled`, default true — `Theme.kt`
    /// carries it as `LocalGlassEffectsEnabled` +
    /// `LinkpointTheme(glassEffectsEnabled:)`; macOS has no
    /// CompositionLocal, so this per-account store field is the
    /// carrier. Persisted per account like the pack keys; the
    /// Appearance pane's glass toggle writes it. No call sites
    /// read it yet — the glass-capable views (Liquid Glass /
    /// Frutiger Aero / Mac OS Aqua chrome) land with the
    /// design-gated ClassicAppShells piece, not this cycle
    /// (O370-2).
    var glassEffectsEnabled: Bool = true

    static let defaultPaletteKey = "ink"
    static let defaultLayoutKey = "polished"

    static let viewerDefaults = MacAppearanceSettings()
}

/// Owns the appearance file for one account: loads the stored choice
/// (or the defaults when nothing is stored), persists every change.
/// File-based, not UserDefaults — the TextMode/Director precedent:
/// the file is one the user can read, copy, or hand-edit, and two
/// accounts on one Mac keep separate appearances.
///
/// Home: `~/Library/Application Support/Linkpoint/Appearance/<account>/appearance.json`
/// (the sandboxed container's Application Support — allowed without
/// an entitlement, the diagnostics precedent).
@MainActor
@Observable
final class MacAppearanceStore {
    private(set) var settings: MacAppearanceSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate appearances.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var settingsURL: URL?

    /// The resolved theme for the current choice.
    var resolved: MacResolvedTheme {
        MacThemeBuilder.build(
            palette: MacPalettes.byKey(settings.paletteKey),
            layout: MacLayoutPacks.byKey(settings.layoutKey)
        )
    }

    var palette: MacPaletteDef { MacPalettes.byKey(settings.paletteKey) }
    var layout: MacLayoutPack { MacLayoutPacks.byKey(settings.layoutKey) }

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("appearance.json")
        if let url = settingsURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(MacAppearanceSettings.self, from: data) {
            self.settings = decoded
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the defaults when
    /// it has none. A nil account clears back to the defaults —
    /// another account's appearance must never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("appearance.json")
        if let url = settingsURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(MacAppearanceSettings.self, from: data) {
            settings = decoded
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. With no
    /// account (signed out) the value still updates in memory but
    /// is not written anywhere — there is no account to file it under.
    func update(_ newValue: MacAppearanceSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    func setPaletteKey(_ key: String) {
        var next = settings
        next.paletteKey = key
        update(next)
    }

    func setLayoutKey(_ key: String) {
        var next = settings
        next.layoutKey = key
        update(next)
    }

    /// Flip the docked-layout flag (O2, mirror cycle 125): persisted
    /// per account like the pack keys; takes effect at the next login.
    func setDockedLayoutEnabled(_ enabled: Bool) {
        var next = settings
        next.dockedLayoutEnabled = enabled
        update(next)
    }

    /// Flip the CRT-effects flag (mirror cycle 350, R2):
    /// persisted per account like the pack keys; the live
    /// preview card + the Pip-Boy scanline overlay read it
    /// immediately, no relogin needed (it is a pure overlay
    /// preference, not a session verb).
    func setCrtEffectsEnabled(_ enabled: Bool) {
        var next = settings
        next.crtEffectsEnabled = enabled
        update(next)
    }

    /// Flip the glass-effects flag (mirror cycle 370):
    /// persisted per account like the pack keys; the Appearance
    /// pane shows the toggle only while the active pack's chrome
    /// supports glass effects. Takes effect when the glass-capable
    /// views read it — no relogin needed, it is a pure overlay
    /// preference, not a session verb.
    func setGlassEffectsEnabled(_ enabled: Bool) {
        var next = settings
        next.glassEffectsEnabled = enabled
        update(next)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Appearance")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own Appearance directory. Same sanitiser as the
    /// text-mode / macro / Director stores — the stores must agree,
    /// so an account maps to the same directory name in each.
    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    private func save() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(settings)
            try data.write(to: settingsURL, options: .atomic)
        } catch {
            MacLog.e("appearance", "could not save appearance settings \(settingsURL.path)", error: error)
        }
    }
}

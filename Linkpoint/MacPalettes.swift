import Foundation

// MARK: - Colour packs (mirror cycle 35)
//
// A verbatim port of Android's `Palettes.kt` (Linkpoint-Android commit
// `4c7ea6f7`, theme/Palettes.kt — "Colour packs ported from
// src/theme/palettes.js. Generated once; edit by hand now."). Every key,
// name, light flag, note, and token hex below is copied token-for-token
// from that file; the vectors harness asserts byte-equality against the
// Android source, so a drift here is a test failure, not a judgement call.
//
// The catalogue is 41 palettes (cycle 234, mirror cycle 234, Dec 6,
// 2026): design D220 (W11) ported from Android `9e8e10e9` — cobalt,
// gold, lcars_tng, metro_cyan, metro_zune, stargate_atlantis,
// stargate_sg1, material_design, material_design_dark, liquid_glass,
// liquid_glass_dark — token values verbatim from design palettes.js
// mkPal via the landed Android defs. The 10 remaining mkPal keys
// (pipboy, pipboy_amber, vaporwave, retro_os, cassette, bauhaus,
// midcentury, vaulttec, lcars_blue, metro_magenta) are the next
// palette queue (likely D221/D222); do NOT invent them — landing
// them is a follow-up once Android (or the design doc) names them
// (O-THEME-3).
//
// Cycle 80 (mirror cycle 80, Dec 2, 2026): the 6 palettes Joe's
// Studio push e71692c4 added to Android (kept by the takeover
// repair 9caf359c) land here verbatim — cyberv, phosphor,
// obsidian_copper, celestial, frost, parchment — taking the
// catalogue 24 → 30. The 1440e2c4 theme-compliance change (status
// tokens also enforced vs surf2) is NOT applied here: it is a
// PR #7 follow-up, recorded in docs/MIRROR-CYCLE-80.md.
//
// Cycle 157 (mirror cycle 157, Dec 5, 2026): design D206 (W1) ported
// from Android `d8dc1da7` — 25 token values across 8 palettes (aero
// pri/onpri, solarpunk pri/onpri/sec2/info/warn, sec2/info/warn on
// nouveau, calm, forest, rose, slatec, slateg), copied verbatim; the
// warn-on-surf2 bar is >= 4.55:1 on the 7 lifted palettes and
// pri-vs-bg >= 4.5:1 on aero + solarpunk. `onwarn` is NOT expressible
// here either: the 23-token model carries no onwarn token (same gap
// as Android's PaletteDef — recorded, not invented).
//
// Cycle 157 also fixes a latent cycle-80 defect in this file: the 6
// cycle-80 palettes (cyberv, phosphor, obsidian_copper, celestial,
// frost, parchment) were appended inside the `requiredTokens:
// [String]` literal instead of `all` — a Swift type error (`all`
// held 24 palettes, not the documented 30) that no Xcode compile
// has ever caught and the regex-based vectors harness could not
// see. They are moved back into `all` here, values untouched;
// `requiredTokens` is again exactly the 23 token strings.
//
// Token keys (23, required by `MacTheme` + the vectors): bg, surf,
// surf2, ink, ink2, pri, onpri, priC, onpriC, sec, onsec, sec2, bdg,
// onbdg, info, outv, ok, err, warn, sky1, sky2, gnd, gnd2.

/// One colour pack: a key, a display name, a light/dark flag, a
/// provenance note, and 23 sRGB tokens as 0xAARRGGBB.
struct MacPaletteDef: Equatable {
    let key: String
    let name: String
    let light: Bool
    let note: String
    let tokens: [String: UInt32]

    /// The token as an opaque `MacRGB`, or nil when the pack lacks it.
    func color(_ token: String) -> MacRGB? {
        tokens[token].map { MacRGB(argb: $0) }
    }
}

/// The four palette families per NEW-VERSION-DESIGN.md §7.
enum MacPaletteFamily: String, CaseIterable {
    case all = "All"
    case terminalNeon = "Terminal & Neon"
    case consoleAmber = "Console & Amber"
    case metalJewel = "Metal & Jewel"
    case daylight = "Daylight"
}

enum MacPalettes {
    private static func p(_ key: String, _ name: String, _ light: Bool, _ note: String, _ c: (String, UInt32)...) -> MacPaletteDef {
        MacPaletteDef(key: key, name: name, light: light, note: note, tokens: Dictionary(uniqueKeysWithValues: c))
    }

    static let all: [MacPaletteDef] = [
        p("ink", "Ink Terminal", false, "ink-terminal-modern, phosphor green on near-black", ("bg", 0xFF0A1112), ("surf", 0xFF101A1C), ("surf2", 0xFF1B2A2D), ("ink", 0xFFD7F5E6), ("ink2", 0xFFA7C8BC), ("pri", 0xFF6CFF9A), ("onpri", 0xFF0A1112), ("priC", 0xFF1F6640), ("onpriC", 0xFFD7F5E6), ("sec", 0xFF3E4E5E), ("onsec", 0xFFD7F5E6), ("sec2", 0xFF8AD0B0), ("bdg", 0xFF8AD0B0), ("onbdg", 0xFF0A1112), ("info", 0xFF8AD0B0), ("outv", 0xFF365047), ("ok", 0xFF6CFF9A), ("err", 0xFFCF6679), ("warn", 0xFFFFC98A), ("sky1", 0xFF1C4A5C), ("sky2", 0xFF12333A), ("gnd", 0xFF10241D), ("gnd2", 0xFF0A1112)),
        p("lcars", "LCARS Amber", false, "lcars, amber + violet + mauve on aubergine", ("bg", 0xFF120C1C), ("surf", 0xFF1C132A), ("surf2", 0xFF3D1F5C), ("ink", 0xFFF3E9FF), ("ink2", 0xFFD0B3E6), ("pri", 0xFFF2A65A), ("onpri", 0xFF120C1C), ("priC", 0xFFCC7A2B), ("onpriC", 0xFF120C1C), ("sec", 0xFFA485F7), ("onsec", 0xFF120C1C), ("sec2", 0xFFC5678D), ("bdg", 0xFFA485F7), ("onbdg", 0xFF120C1C), ("info", 0xFFC5678D), ("outv", 0xFF4D2F5C), ("ok", 0xFFF2A65A), ("err", 0xFFCF6679), ("warn", 0xFFFFC46B), ("sky1", 0xFF3D1F5C), ("sky2", 0xFF241338), ("gnd", 0xFF1C132A), ("gnd2", 0xFF120C1C)),
        p("metro", "Windows Phone Metro", false, "windows-phone-metro, flat cyan on deep blue", ("bg", 0xFF001A33), ("surf", 0xFF002448), ("surf2", 0xFF3D4854), ("ink", 0xFFF0F8FF), ("ink2", 0xFFB8CAD6), ("pri", 0xFF00AEEF), ("onpri", 0xFF001A33), ("priC", 0xFF0070CA), ("onpriC", 0xFFF0F8FF), ("sec", 0xFF2D89EF), ("onsec", 0xFF001A33), ("sec2", 0xFF00AEEF), ("bdg", 0xFF2D89EF), ("onbdg", 0xFF001A33), ("info", 0xFF00AEEF), ("outv", 0xFF4D5A66), ("ok", 0xFF00AEEF), ("err", 0xFFCF6679), ("warn", 0xFFFFC300), ("sky1", 0xFF0A3A63), ("sky2", 0xFF04263F), ("gnd", 0xFF062033), ("gnd2", 0xFF001A33)),
        p("aero", "Frutiger Aero", true, "frutiger-aero, sky and nature, light-first", ("bg", 0xFFEAF7FF), ("surf", 0xFFF7FCFF), ("surf2", 0xFFDDF1FF), ("ink", 0xFF173A52), ("ink2", 0xFF34566E), ("pri", 0xFF12729F), ("onpri", 0xFFFFFFFF), ("priC", 0xFFA9E6FF), ("onpriC", 0xFF173A52), ("sec", 0xFF79D87E), ("onsec", 0xFF173A52), ("sec2", 0xFF0A6FA0), ("bdg", 0xFF0A6FA0), ("onbdg", 0xFFEAF7FF), ("info", 0xFF0A6FA0), ("outv", 0xFFA9C7DA), ("ok", 0xFF0A6FA0), ("err", 0xFFBA1A1A), ("warn", 0xFF8A5A00), ("sky1", 0xFFBEEBFF), ("sky2", 0xFFDAF0FF), ("gnd", 0xFF79D87E), ("gnd2", 0xFF3F8F57)),
        p("navy", "Navy Gold", false, "navy-gold, metallic gold on navy", ("bg", 0xFF0A1630), ("surf", 0xFF1A2645), ("surf2", 0xFF2A3655), ("ink", 0xFFE8E3D8), ("ink2", 0xFFC9C4B9), ("pri", 0xFFD4AF37), ("onpri", 0xFF0A1630), ("priC", 0xFF715F33), ("onpriC", 0xFFE8E3D8), ("sec", 0xFF4A90E2), ("onsec", 0xFF0A1630), ("sec2", 0xFF9C8970), ("bdg", 0xFF4A90E2), ("onbdg", 0xFF0A1630), ("info", 0xFF4A90E2), ("outv", 0xFF44483E), ("ok", 0xFFD4AF37), ("err", 0xFFCF6679), ("warn", 0xFFE0B84C), ("sky1", 0xFF16305C), ("sky2", 0xFF0E1F3F), ("gnd", 0xFF141F38), ("gnd2", 0xFF0A1630)),
        p("paper", "Paper & Ink", true, "paper-ink, hueless, maximum legibility", ("bg", 0xFFF0F0EB), ("surf", 0xFFFAF9F6), ("surf2", 0xFFEBEAE4), ("ink", 0xFF2C2C2C), ("ink2", 0xFF454545), ("pri", 0xFF2C2C2C), ("onpri", 0xFFF0F0EB), ("priC", 0xFFEBEAE4), ("onpriC", 0xFF2C2C2C), ("sec", 0xFF595959), ("onsec", 0xFFF0F0EB), ("sec2", 0xFF6B6B6B), ("bdg", 0xFF2C2C2C), ("onbdg", 0xFFF0F0EB), ("info", 0xFF454545), ("outv", 0xFFC9C9C9), ("ok", 0xFF2C6B3F), ("err", 0xFFBA1A1A), ("warn", 0xFF8A5A00), ("sky1", 0xFFD9D9D2), ("sky2", 0xFFECEAE3), ("gnd", 0xFFCFCEC6), ("gnd2", 0xFFBFBEB6)),
        p("deco", "Art Deco", false, "art-deco, gold hairlines on ivory-black", ("bg", 0xFF0B0A0A), ("surf", 0xFF141314), ("surf2", 0xFF232124), ("ink", 0xFFF3E8D0), ("ink2", 0xFFC9BDA2), ("pri", 0xFFD4AF37), ("onpri", 0xFF0B0A0A), ("priC", 0xFF977B2F), ("onpriC", 0xFF0B0A0A), ("sec", 0xFFF4E7CF), ("onsec", 0xFF0B0A0A), ("sec2", 0xFFB8A17A), ("bdg", 0xFFB8A17A), ("onbdg", 0xFF0B0A0A), ("info", 0xFFB8A17A), ("outv", 0xFF4B4332), ("ok", 0xFFD4AF37), ("err", 0xFFFFB4AB), ("warn", 0xFFE0B84C), ("sky1", 0xFF1D1A14), ("sky2", 0xFF12100C), ("gnd", 0xFF191712), ("gnd2", 0xFF0B0A0A)),
        p("noir", "Neo-Noir Neon", false, "neo-noir-neon, violet and cyan glow", ("bg", 0xFF090A10), ("surf", 0xFF111420), ("surf2", 0xFF1C2130), ("ink", 0xFFE7EAF7), ("ink2", 0xFFB9C0D8), ("pri", 0xFFAA43FF), ("onpri", 0xFF090A10), ("priC", 0xFF4B1D73), ("onpriC", 0xFFE7EAF7), ("sec", 0xFF00D1FF), ("onsec", 0xFF090A10), ("sec2", 0xFFFF3D9E), ("bdg", 0xFF00D1FF), ("onbdg", 0xFF090A10), ("info", 0xFF00D1FF), ("outv", 0xFF363D52), ("ok", 0xFF00D1FF), ("err", 0xFFFF6B6B), ("warn", 0xFFFF3D9E), ("sky1", 0xFF2A1140), ("sky2", 0xFF12132A), ("gnd", 0xFF141827), ("gnd2", 0xFF090A10)),
        p("emerald", "Emerald Silver", false, "emerald-silver, silver on deep emerald", ("bg", 0xFF0D3B2E), ("surf", 0xFF1A5544), ("surf2", 0xFF2A6554), ("ink", 0xFFE8F5E8), ("ink2", 0xFFC9E4D9), ("pri", 0xFFC0C0C0), ("onpri", 0xFF0D3B2E), ("priC", 0xFF505050), ("onpriC", 0xFFE8F5E8), ("sec", 0xFF50C878), ("onsec", 0xFF0D3B2E), ("sec2", 0xFF8BA888), ("bdg", 0xFF50C878), ("onbdg", 0xFF0D3B2E), ("info", 0xFF50C878), ("outv", 0xFF3E4E44), ("ok", 0xFF50C878), ("err", 0xFFCF6679), ("warn", 0xFFE0B84C), ("sky1", 0xFF14584A), ("sky2", 0xFF0D3B2E), ("gnd", 0xFF123F33), ("gnd2", 0xFF0A2E24)),
        p("amber", "Midnight Amber", false, "midnight-amber, amber on midnight blue", ("bg", 0xFF0C1824), ("surf", 0xFF15202E), ("surf2", 0xFF253447), ("ink", 0xFFE8EEF5), ("ink2", 0xFFB8C5D6), ("pri", 0xFFFFBF00), ("onpri", 0xFF0C1824), ("priC", 0xFFCC9900), ("onpriC", 0xFF0C1824), ("sec", 0xFFD4A76A), ("onsec", 0xFF0C1824), ("sec2", 0xFFD4A76A), ("bdg", 0xFFD4A76A), ("onbdg", 0xFF0C1824), ("info", 0xFFD4A76A), ("outv", 0xFF3D4854), ("ok", 0xFFFFBF00), ("err", 0xFFCF6679), ("warn", 0xFFFFBF00), ("sky1", 0xFF16324A), ("sky2", 0xFF0C1824), ("gnd", 0xFF132234), ("gnd2", 0xFF0C1824)),
        p("crimson", "Obsidian Crimson", false, "obsidian-crimson, crimson on obsidian", ("bg", 0xFF0A0A0A), ("surf", 0xFF141414), ("surf2", 0xFF2D2D2D), ("ink", 0xFFF5F5F5), ("ink2", 0xFFD0D0D0), ("pri", 0xFFDC143C), ("onpri", 0xFFF5F5F5), ("priC", 0xFFB00F30), ("onpriC", 0xFFF5F5F5), ("sec", 0xFFA8505A), ("onsec", 0xFFF5F5F5), ("sec2", 0xFFA8505A), ("bdg", 0xFFA8505A), ("onbdg", 0xFFF5F5F5), ("info", 0xFFD0D0D0), ("outv", 0xFF3D3D3D), ("ok", 0xFFDC143C), ("err", 0xFFFF6B6B), ("warn", 0xFFDC143C), ("sky1", 0xFF241014), ("sky2", 0xFF12100F), ("gnd", 0xFF1A1414), ("gnd2", 0xFF0A0A0A)),
        p("nouveau", "Art Nouveau", true, "art-nouveau, organic curves, botanical accents, and decorative linework with a warm natural palette", ("bg", 0xFFF6F0E6), ("surf", 0xFFFFF8EE), ("surf2", 0xFFE7D8C7), ("ink", 0xFF2C2218), ("ink2", 0xFF584638), ("pri", 0xFF7B5737), ("onpri", 0xFFF6F0E6), ("priC", 0xFFD9C2A9), ("onpriC", 0xFF2C2218), ("sec", 0xFF769762), ("onsec", 0xFF2C2218), ("sec2", 0xFF8C502F), ("bdg", 0xFF769762), ("onbdg", 0xFF2C2218), ("info", 0xFF8C502F), ("outv", 0xFFCBB8A5), ("ok", 0xFF6B8F57), ("err", 0xFFBA1A1A), ("warn", 0xFF8C502F), ("sky1", 0xFFC4AF99), ("sky2", 0xFFFBF4EA), ("gnd", 0xFFFCF6EC), ("gnd2", 0xFFF6F0E6)),
        p("aurora", "Aurora Glass Night", false, "aurora-glass-night, night-first glass aesthetic with aurora accents and disciplined blur", ("bg", 0xFF0A1224), ("surf", 0xFF101C33), ("surf2", 0xFF1D2B4A), ("ink", 0xFFE7F0FF), ("ink2", 0xFFB5C7E9), ("pri", 0xFF6DE8FF), ("onpri", 0xFF0A1224), ("priC", 0xFF2A6F85), ("onpriC", 0xFFE7F0FF), ("sec", 0xFF8C7CFF), ("onsec", 0xFF0A1224), ("sec2", 0xFF7CFFD8), ("bdg", 0xFF8C7CFF), ("onbdg", 0xFF0A1224), ("info", 0xFF7CFFD8), ("outv", 0xFF334364), ("ok", 0xFF8C7CFF), ("err", 0xFFCF6679), ("warn", 0xFF7CFFD8), ("sky1", 0xFF2B4D6B), ("sky2", 0xFF0D172C), ("gnd", 0xFF0E192F), ("gnd2", 0xFF0A1224)),
        p("burgundy", "Burgundy Rose Gold", false, "burgundy-rose-gold, rich burgundy with elegant rose gold metallic accents", ("bg", 0xFF2D0F1A), ("surf", 0xFF3D1525), ("surf2", 0xFF5C2A3D), ("ink", 0xFFFFE6ED), ("ink2", 0xFFE6C0CC), ("pri", 0xFFB76E79), ("onpri", 0xFF2D0F1A), ("priC", 0xFF93575F), ("onpriC", 0xFFFFE6ED), ("sec", 0xFF4D1A2A), ("onsec", 0xFFFFE6ED), ("sec2", 0xFFC99BA5), ("bdg", 0xFF4D1A2A), ("onbdg", 0xFFFFE6ED), ("info", 0xFFC99BA5), ("outv", 0xFF6D3F4D), ("ok", 0xFF4D1A2A), ("err", 0xFFFFB4AB), ("warn", 0xFFC99BA5), ("sky1", 0xFF6C3648), ("sky2", 0xFF351220), ("gnd", 0xFF381322), ("gnd2", 0xFF2D0F1A)),
        p("calm", "Calm Clinical", true, "calm-clinical, low-stress healthcare/admin palette with clear status readability", ("bg", 0xFFF5FAFD), ("surf", 0xFFFFFFFF), ("surf2", 0xFFE5EEF4), ("ink", 0xFF1F394B), ("ink2", 0xFF445F72), ("pri", 0xFF38779E), ("onpri", 0xFFF5FAFD), ("priC", 0xFFC4DFF2), ("onpriC", 0xFF1F394B), ("sec", 0xFF61B48B), ("onsec", 0xFF1F394B), ("sec2", 0xFF506E87), ("bdg", 0xFF61B48B), ("onbdg", 0xFF1F394B), ("info", 0xFF506E87), ("outv", 0xFFB5C8D5), ("ok", 0xFF4DAA7C), ("err", 0xFFBA1A1A), ("warn", 0xFF506E87), ("sky1", 0xFFAECADB), ("sky2", 0xFFFAFDFE), ("gnd", 0xFFFCFEFE), ("gnd2", 0xFFF5FAFD)),
        p("charcoal", "Charcoal Champagne", false, "charcoal-champagne, sophisticated charcoal gray with warm champagne accents", ("bg", 0xFF1F1F1F), ("surf", 0xFF2A2A2A), ("surf2", 0xFF3D3D3D), ("ink", 0xFFF5F5F5), ("ink2", 0xFFD0D0D0), ("pri", 0xFFF7E7CE), ("onpri", 0xFF1F1F1F), ("priC", 0xFFC5B8A5), ("onpriC", 0xFF1F1F1F), ("sec", 0xFF3D3D3D), ("onsec", 0xFFF5F5F5), ("sec2", 0xFFD4C4A8), ("bdg", 0xFF3D3D3D), ("onbdg", 0xFFF5F5F5), ("info", 0xFFD4C4A8), ("outv", 0xFF4D4D4D), ("ok", 0xFF3D3D3D), ("err", 0xFFCF6679), ("warn", 0xFFD4C4A8), ("sky1", 0xFF5E5C57), ("sky2", 0xFF252525), ("gnd", 0xFF272727), ("gnd2", 0xFF1F1F1F)),
        p("deep", "Deep Purple Platinum", false, "deep-purple-platinum, deep purple background with luxurious platinum metallic accents", ("bg", 0xFF1A0F2E), ("surf", 0xFF24153D), ("surf2", 0xFF3D2A5C), ("ink", 0xFFF0EBFF), ("ink2", 0xFFD0C0E6), ("pri", 0xFFE5E4E2), ("onpri", 0xFF1A0F2E), ("priC", 0xFFB8B7B5), ("onpriC", 0xFF1A0F2E), ("sec", 0xFF2E1A50), ("onsec", 0xFFF0EBFF), ("sec2", 0xFFC8BFE0), ("bdg", 0xFF2E1A50), ("onbdg", 0xFFF0EBFF), ("info", 0xFFC8BFE0), ("outv", 0xFF4D3F6D), ("ok", 0xFF2E1A50), ("err", 0xFFCF6679), ("warn", 0xFFC8BFE0), ("sky1", 0xFF5B4B74), ("sky2", 0xFF1F1236), ("gnd", 0xFF211339), ("gnd2", 0xFF1A0F2E)),
        p("forest", "Forest Copper", false, "forest-copper, deep forest green with warm copper metallic accents", ("bg", 0xFF0D1F0D), ("surf", 0xFF152915), ("surf2", 0xFF2A4D2A), ("ink", 0xFFE8F5E8), ("ink2", 0xFFB8D9B8), ("pri", 0xFFB87333), ("onpri", 0xFF0D1F0D), ("priC", 0xFF935E29), ("onpriC", 0xFFE8F5E8), ("sec", 0xFF1A3D1A), ("onsec", 0xFFE8F5E8), ("sec2", 0xFFA4B99D), ("bdg", 0xFF1A3D1A), ("onbdg", 0xFFE8F5E8), ("info", 0xFFA4B99D), ("outv", 0xFF3D5A3D), ("ok", 0xFF1A3D1A), ("err", 0xFFCF6679), ("warn", 0xFFA4B99D), ("sky1", 0xFF44542C), ("sky2", 0xFF112411), ("gnd", 0xFF132613), ("gnd2", 0xFF0D1F0D)),
        p("rose", "Rose Gold", false, "rose-gold, warm and elegant rose gold with burgundy undertones", ("bg", 0xFF3D1F2B), ("surf", 0xFF4D2F3B), ("surf2", 0xFF5D3F4B), ("ink", 0xFFF5E5E8), ("ink2", 0xFFE5D5D8), ("pri", 0xFFC1818B), ("onpri", 0xFF3D1F2B), ("priC", 0xFF7D4A52), ("onpriC", 0xFFF5E5E8), ("sec", 0xFFD4A5A5), ("onsec", 0xFF3D1F2B), ("sec2", 0xFFCDB0B0), ("bdg", 0xFFD4A5A5), ("onbdg", 0xFF3D1F2B), ("info", 0xFFCDB0B0), ("outv", 0xFF4E3A3E), ("ok", 0xFFD4A5A5), ("err", 0xFFFFB4AB), ("warn", 0xFFCDB0B0), ("sky1", 0xFF6D4753), ("sky2", 0xFF452733), ("gnd", 0xFF482A36), ("gnd2", 0xFF3D1F2B)),
        p("royalb", "Royal Bronze", false, "royal-bronze, regal deep purple with luxurious bronze metallic accents", ("bg", 0xFF1A0A30), ("surf", 0xFF220D40), ("surf2", 0xFF3D1F5C), ("ink", 0xFFF0E6FF), ("ink2", 0xFFD0B3E6), ("pri", 0xFFCD7F32), ("onpri", 0xFF1A0A30), ("priC", 0xFF975929), ("onpriC", 0xFFF0E6FF), ("sec", 0xFF2D1550), ("onsec", 0xFFF0E6FF), ("sec2", 0xFF9B7A5F), ("bdg", 0xFF2D1550), ("onbdg", 0xFFF0E6FF), ("info", 0xFF9B7A5F), ("outv", 0xFF4D2F5C), ("ok", 0xFF2D1550), ("err", 0xFFCF6679), ("warn", 0xFF9B7A5F), ("sky1", 0xFF573054), ("sky2", 0xFF1E0C38), ("gnd", 0xFF200C3B), ("gnd2", 0xFF1A0A30)),
        p("royals", "Royal Silver", false, "royal-silver, royal purple background with elegant silver metallic accents", ("bg", 0xFF1A1535), ("surf", 0xFF211A40), ("surf2", 0xFF3D2F5C), ("ink", 0xFFF0EBFF), ("ink2", 0xFFC8BFE6), ("pri", 0xFFC0C0C0), ("onpri", 0xFF1A1535), ("priC", 0xFF9A9A9A), ("onpriC", 0xFF1A1535), ("sec", 0xFF2A1F50), ("onsec", 0xFFF0EBFF), ("sec2", 0xFFA89BC9), ("bdg", 0xFF2A1F50), ("onbdg", 0xFFF0EBFF), ("info", 0xFFA89BC9), ("outv", 0xFF4D3F66), ("ok", 0xFF2A1F50), ("err", 0xFFCF6679), ("warn", 0xFFA89BC9), ("sky1", 0xFF55496E), ("sky2", 0xFF1E183B), ("gnd", 0xFF1F193D), ("gnd2", 0xFF1A1535)),
        p("slatec", "Slate Cyan", false, "slate-cyan, cool modern slate gray with vibrant cyan metallic accents", ("bg", 0xFF1A1F24), ("surf", 0xFF232930), ("surf2", 0xFF3D4854), ("ink", 0xFFE8F0F5), ("ink2", 0xFFB8CAD6), ("pri", 0xFF00D9FF), ("onpri", 0xFF1A1F24), ("priC", 0xFF00A8CC), ("onpriC", 0xFF1A1F24), ("sec", 0xFF2A333D), ("onsec", 0xFFE8F0F5), ("sec2", 0xFF92BCCB), ("bdg", 0xFF2A333D), ("onbdg", 0xFFE8F0F5), ("info", 0xFF92BCCB), ("outv", 0xFF4D5A66), ("ok", 0xFF2A333D), ("err", 0xFFCF6679), ("warn", 0xFF92BCCB), ("sky1", 0xFF326273), ("sky2", 0xFF1F242A), ("gnd", 0xFF20262C), ("gnd2", 0xFF1A1F24)),
        p("slateg", "Slate Gunmetal", false, "slate-gunmetal, industrial slate gray with gunmetal metallic accents", ("bg", 0xFF1A2029), ("surf", 0xFF232C38), ("surf2", 0xFF3D4854), ("ink", 0xFFE6ECF2), ("ink2", 0xFFB8C5D6), ("pri", 0xFF8F9CA8), ("onpri", 0xFF1A2029), ("priC", 0xFF7D8A94), ("onpriC", 0xFF1A2029), ("sec", 0xFF2D3844), ("onsec", 0xFFE6ECF2), ("sec2", 0xFFACB7C1), ("bdg", 0xFF2D3844), ("onbdg", 0xFFE6ECF2), ("info", 0xFFACB7C1), ("outv", 0xFF4D5A66), ("ok", 0xFF2D3844), ("err", 0xFFCF6679), ("warn", 0xFFACB7C1), ("sky1", 0xFF4C5763), ("sky2", 0xFF1F2631), ("gnd", 0xFF202834), ("gnd2", 0xFF1A2029)),
        p("solarpunk", "Solarpunk Civic", true, "solarpunk-civic, optimistic civic palette with daylight greens and trust-building clarity", ("bg", 0xFFF2FBF4), ("surf", 0xFFFBFFFC), ("surf2", 0xFFE2F2E8), ("ink", 0xFF1E3A27), ("ink2", 0xFF456355), ("pri", 0xFF1D7B43), ("onpri", 0xFFFFFFFF), ("priC", 0xFFBFEFD0), ("onpriC", 0xFF1E3A27), ("sec", 0xFF4FAEEA), ("onsec", 0xFF1E3A27), ("sec2", 0xFF90630D), ("bdg", 0xFF4FAEEA), ("onbdg", 0xFF1E3A27), ("info", 0xFF90630D), ("outv", 0xFFB3D0BF), ("ok", 0xFF4FAEEA), ("err", 0xFFBA1A1A), ("warn", 0xFF90630D), ("sky1", 0xFFACDEC0), ("sky2", 0xFFF7FDF8), ("gnd", 0xFFF8FEFA), ("gnd2", 0xFFF2FBF4)),
        p("cyberv", "Cyber Violet", false, "cyber-violet, electric violet and cyan glow on deep obsidian-indigo", ("bg", 0xFF0A0914), ("surf", 0xFF131124), ("surf2", 0xFF211E3A), ("ink", 0xFFEDE8FF), ("ink2", 0xFFC0B8E8), ("pri", 0xFFD278FF), ("onpri", 0xFF0A0914), ("priC", 0xFF53287A), ("onpriC", 0xFFEDE8FF), ("sec", 0xFF5CE1E6), ("onsec", 0xFF0A0914), ("sec2", 0xFFFF6EC7), ("bdg", 0xFF5CE1E6), ("onbdg", 0xFF0A0914), ("info", 0xFF5CE1E6), ("outv", 0xFF3C3660), ("ok", 0xFF5CE1E6), ("err", 0xFFFF6B8B), ("warn", 0xFFFFC86B), ("sky1", 0xFF251646), ("sky2", 0xFF100E24), ("gnd", 0xFF151228), ("gnd2", 0xFF0A0914)),
        p("phosphor", "Phosphor Matrix", false, "phosphor-matrix, bright lime CRT phosphor on dark forest-graphite", ("bg", 0xFF061009), ("surf", 0xFF0D1B12), ("surf2", 0xFF182C1F), ("ink", 0xFFE3FCEC), ("ink2", 0xFFA5D1B6), ("pri", 0xFF67FF7D), ("onpri", 0xFF061009), ("priC", 0xFF1B572A), ("onpriC", 0xFFE3FCEC), ("sec", 0xFF72E5D4), ("onsec", 0xFF061009), ("sec2", 0xFFB8FF5C), ("bdg", 0xFF72E5D4), ("onbdg", 0xFF061009), ("info", 0xFF72E5D4), ("outv", 0xFF2B4A35), ("ok", 0xFF67FF7D), ("err", 0xFFFF758F), ("warn", 0xFFFFD166), ("sky1", 0xFF113521), ("sky2", 0xFF091B11), ("gnd", 0xFF0C2014), ("gnd2", 0xFF061009)),
        p("obsidian_copper", "Obsidian Copper", false, "obsidian-copper, warm burnished copper and titanium on dark obsidian", ("bg", 0xFF0E0C0C), ("surf", 0xFF1A1616), ("surf2", 0xFF2B2422), ("ink", 0xFFF7ECE6), ("ink2", 0xFFD2C0B8), ("pri", 0xFFE59866), ("onpri", 0xFF0E0C0C), ("priC", 0xFF6F3E22), ("onpriC", 0xFFF7ECE6), ("sec", 0xFFAEC0CC), ("onsec", 0xFF0E0C0C), ("sec2", 0xFFF2C17E), ("bdg", 0xFFE59866), ("onbdg", 0xFF0E0C0C), ("info", 0xFFAEC0CC), ("outv", 0xFF4D3E39), ("ok", 0xFF8CD19D), ("err", 0xFFFF7A85), ("warn", 0xFFF2C17E), ("sky1", 0xFF332119), ("sky2", 0xFF171210), ("gnd", 0xFF1C1614), ("gnd2", 0xFF0E0C0C)),
        p("celestial", "Celestial Sapphire", false, "celestial-sapphire, ice-blue and pale amethyst on midnight sapphire", ("bg", 0xFF08111E), ("surf", 0xFF101C30), ("surf2", 0xFF1C2D49), ("ink", 0xFFEAF3FF), ("ink2", 0xFFB6CAE6), ("pri", 0xFF6EC1FF), ("onpri", 0xFF08111E), ("priC", 0xFF1E4F7D), ("onpriC", 0xFFEAF3FF), ("sec", 0xFFB8A4FF), ("onsec", 0xFF08111E), ("sec2", 0xFF7BE8D8), ("bdg", 0xFF6EC1FF), ("onbdg", 0xFF08111E), ("info", 0xFF7BE8D8), ("outv", 0xFF324869), ("ok", 0xFF7BE8D8), ("err", 0xFFFF7A90), ("warn", 0xFFFFC978), ("sky1", 0xFF1B3A63), ("sky2", 0xFF0D1D36), ("gnd", 0xFF101F36), ("gnd2", 0xFF08111E)),
        p("frost", "Nordic Frost", true, "nordic-frost, crisp glacial daylight surfaces with fjord cobalt and spruce", ("bg", 0xFFEEF4FA), ("surf", 0xFFFAFCFF), ("surf2", 0xFFDDE8F3), ("ink", 0xFF172A3A), ("ink2", 0xFF3F586E), ("pri", 0xFF1D63B8), ("onpri", 0xFFFAFCFF), ("priC", 0xFFCFE2F7), ("onpriC", 0xFF172A3A), ("sec", 0xFF267A62), ("onsec", 0xFFFAFCFF), ("sec2", 0xFF4C7C9E), ("bdg", 0xFF1D63B8), ("onbdg", 0xFFFAFCFF), ("info", 0xFF25688C), ("outv", 0xFFB0C4D8), ("ok", 0xFF207552), ("err", 0xFFBA1A1A), ("warn", 0xFF945700), ("sky1", 0xFFB7D6F0), ("sky2", 0xFFE3EFF9), ("gnd", 0xFFD5E3EE), ("gnd2", 0xFFC1D2E0)),
        p("parchment", "Parchment Warm", true, "parchment-warm, archival linen paper with sepia ink and terracotta accents", ("bg", 0xFFF8F3E8), ("surf", 0xFFFFFBF2), ("surf2", 0xFFEBE1CE), ("ink", 0xFF2A1F18), ("ink2", 0xFF5A483B), ("pri", 0xFF9A4A28), ("onpri", 0xFFFFFBF2), ("priC", 0xFFF0D4C2), ("onpriC", 0xFF2A1F18), ("sec", 0xFF3F6E4A), ("onsec", 0xFFFFFBF2), ("sec2", 0xFF8C6A32), ("bdg", 0xFF9A4A28), ("onbdg", 0xFFFFFBF2), ("info", 0xFF47697E), ("outv", 0xFFCDBFA7), ("ok", 0xFF346B43), ("err", 0xFFBA1A1A), ("warn", 0xFF8C5A00), ("sky1", 0xFFDCD0BA), ("sky2", 0xFFF3ECE0), ("gnd", 0xFFE8DEC9), ("gnd2", 0xFFD5C8AF)),
        p("cobalt", "Linkpoint Cobalt", false, "linkpoint-cobalt, deep cobalt blue metallic on near-black", ("bg", 0xFF030712), ("surf", 0xFF111827), ("surf2", 0xFF1F2937), ("ink", 0xFFF9FAFB), ("ink2", 0xFF9CA3AF), ("pri", 0xFF38BDF8), ("onpri", 0xFF030712), ("priC", 0xFF0369A1), ("onpriC", 0xFFE0F2FE), ("sec", 0xFF818CF8), ("onsec", 0xFF030712), ("sec2", 0xFFF43F5E), ("bdg", 0xFF818CF8), ("onbdg", 0xFF030712), ("info", 0xFFF43F5E), ("outv", 0xFF374961), ("ok", 0xFF38BDF8), ("err", 0xFFF16060), ("warn", 0xFFF59E0B), ("sky1", 0xFF123A6B), ("sky2", 0xFF0A2038), ("gnd", 0xFF0E1626), ("gnd2", 0xFF030712)),
        p("gold", "Linkpoint Gold", false, "linkpoint-gold, metallic gold on deep navy obsidian", ("bg", 0xFF0A0D14), ("surf", 0xFF141722), ("surf2", 0xFF1F293D), ("ink", 0xFFF3F4F6), ("ink2", 0xFF9CA3AF), ("pri", 0xFFD4AF37), ("onpri", 0xFF0A0D14), ("priC", 0xFF856D34), ("onpriC", 0xFFFFF8DC), ("sec", 0xFF818CF8), ("onsec", 0xFF0A0D14), ("sec2", 0xFF38BDF8), ("bdg", 0xFF818CF8), ("onbdg", 0xFF0A0D14), ("info", 0xFF38BDF8), ("outv", 0xFF354769), ("ok", 0xFFD4AF37), ("err", 0xFFF16060), ("warn", 0xFFF59E0B), ("sky1", 0xFF16305C), ("sky2", 0xFF0E1F3F), ("gnd", 0xFF121A2E), ("gnd2", 0xFF0A0D14)),
        p("lcars_tng", "LCARS — TNG", false, "lcars-tng, canonical TNG Okuda palette on pure black", ("bg", 0xFF000000), ("surf", 0xFF000000), ("surf2", 0xFF1F1F3D), ("ink", 0xFFFFCC99), ("ink2", 0xFFFFCC99), ("pri", 0xFFFF9900), ("onpri", 0xFF000000), ("priC", 0xFFFFCC99), ("onpriC", 0xFF000000), ("sec", 0xFFCC99CC), ("onsec", 0xFF000000), ("sec2", 0xFFCC6699), ("bdg", 0xFFCC99CC), ("onbdg", 0xFF000000), ("info", 0xFFCC6699), ("outv", 0xFFCC99CC), ("ok", 0xFFFF9900), ("err", 0xFFFF4040), ("warn", 0xFFFFC46B), ("sky1", 0xFF333366), ("sky2", 0xFF1F1F3D), ("gnd", 0xFF1A1A33), ("gnd2", 0xFF000000)),
        p("metro_cyan", "Metro Cyan", false, "metro-cyan, vivid cyan tiles on black", ("bg", 0xFF000000), ("surf", 0xFF0F0F0F), ("surf2", 0xFF272E35), ("ink", 0xFFF0F8FF), ("ink2", 0xFFB8CAD6), ("pri", 0xFF00AEEF), ("onpri", 0xFF001A33), ("priC", 0xFF0078D7), ("onpriC", 0xFF000508), ("sec", 0xFF2D89EF), ("onsec", 0xFF001A33), ("sec2", 0xFF00CC6A), ("bdg", 0xFF2D89EF), ("onbdg", 0xFF001A33), ("info", 0xFF00CC6A), ("outv", 0xFF4B4B4B), ("ok", 0xFF00AEEF), ("err", 0xFFF46672), ("warn", 0xFFF0A30A), ("sky1", 0xFF0F3A5C), ("sky2", 0xFF081F33), ("gnd", 0xFF0D1A26), ("gnd2", 0xFF000000)),
        p("metro_zune", "Metro Zune Orange", false, "metro-zune, published WP7 Metro orange on black with neutral greys", ("bg", 0xFF000000), ("surf", 0xFF000000), ("surf2", 0xFF242424), ("ink", 0xFFFFFFFF), ("ink2", 0xFFCCCCCC), ("pri", 0xFFF09609), ("onpri", 0xFF000000), ("priC", 0xFF9F6306), ("onpriC", 0xFFFFFFFF), ("sec", 0xFFCCCCCC), ("onsec", 0xFF000000), ("sec2", 0xFF999999), ("bdg", 0xFFF09609), ("onbdg", 0xFF000000), ("info", 0xFFCCCCCC), ("outv", 0xFF333333), ("ok", 0xFFF09609), ("err", 0xFFF25360), ("warn", 0xFFF0A30A), ("sky1", 0xFF3A1A10), ("sky2", 0xFF24120B), ("gnd", 0xFF201510), ("gnd2", 0xFF181818)),
        p("stargate_atlantis", "Stargate Atlantis", false, "stargate-atlantis, Atlantean blue glass and bronze", ("bg", 0xFF0B1B2E), ("surf", 0xFF133355), ("surf2", 0xFF1A4068), ("ink", 0xFFE8EFF7), ("ink2", 0xFF8FB0CC), ("pri", 0xFFC7A56A), ("onpri", 0xFF0B1B2E), ("priC", 0xFF8A6E3D), ("onpriC", 0xFFFFF9ED), ("sec", 0xFF6FCFE8), ("onsec", 0xFF001E2B), ("sec2", 0xFFE8D7A3), ("bdg", 0xFF6FCFE8), ("onbdg", 0xFF001E2B), ("info", 0xFFE8D7A3), ("outv", 0xFF255E92), ("ok", 0xFFC4A062), ("err", 0xFFD99A98), ("warn", 0xFFF59E0B), ("sky1", 0xFF1A4068), ("sky2", 0xFF0E2A44), ("gnd", 0xFF10283F), ("gnd2", 0xFF0B1B2E)),
        p("stargate_sg1", "Stargate SG-1", false, "stargate-sg1, iris-bronze and event-horizon teal", ("bg", 0xFF04141C), ("surf", 0xFF0E2C3E), ("surf2", 0xFF143A52), ("ink", 0xFFE8F4FF), ("ink2", 0xFF94B5C9), ("pri", 0xFFFFC15A), ("onpri", 0xFF1A0E04), ("priC", 0xFFB07820), ("onpriC", 0xFF251800), ("sec", 0xFF4FE0FF), ("onsec", 0xFF001E2B), ("sec2", 0xFFBE68FF), ("bdg", 0xFF4FE0FF), ("onbdg", 0xFF001E2B), ("info", 0xFFBE68FF), ("outv", 0xFF235B79), ("ok", 0xFFFFC15A), ("err", 0xFFFF7575), ("warn", 0xFFF59E0B), ("sky1", 0xFF143A52), ("sky2", 0xFF0A2536), ("gnd", 0xFF0E2C3E), ("gnd2", 0xFF04141C)),
        p("material_design", "Material Design 3", true, "material-design, M3 baseline light scheme, seed #6750A4", ("bg", 0xFFFEF7FF), ("surf", 0xFFFEF7FF), ("surf2", 0xFFE7E0EC), ("ink", 0xFF1D1B20), ("ink2", 0xFF49454F), ("pri", 0xFF6750A4), ("onpri", 0xFFFFFFFF), ("priC", 0xFFEADDFF), ("onpriC", 0xFF21005D), ("sec", 0xFF625B71), ("onsec", 0xFFFFFFFF), ("sec2", 0xFF7D5260), ("bdg", 0xFF625B71), ("onbdg", 0xFFFFFFFF), ("info", 0xFF7D5260), ("outv", 0xFFCAC4D0), ("ok", 0xFF6750A4), ("err", 0xFFB3261E), ("warn", 0xFF92400E), ("sky1", 0xFFEADDFF), ("sky2", 0xFFD0BCFF), ("gnd", 0xFFE6E0E9), ("gnd2", 0xFFDED8E1)),
        p("material_design_dark", "Material Design 3 Dark", false, "material-design-dark, M3 baseline dark scheme, seed #6750A4", ("bg", 0xFF141218), ("surf", 0xFF141218), ("surf2", 0xFF49454F), ("ink", 0xFFE6E0E9), ("ink2", 0xFFCAC4D0), ("pri", 0xFFD0BCFF), ("onpri", 0xFF381E72), ("priC", 0xFF4F378B), ("onpriC", 0xFFEADDFF), ("sec", 0xFFCCC2DC), ("onsec", 0xFF332D41), ("sec2", 0xFFEFB8C8), ("bdg", 0xFFCCC2DC), ("onbdg", 0xFF332D41), ("info", 0xFFEFB8C8), ("outv", 0xFF676270), ("ok", 0xFFD0BCFF), ("err", 0xFFF2B8B5), ("warn", 0xFFF6A41A), ("sky1", 0xFF4F378B), ("sky2", 0xFF381E72), ("gnd", 0xFF211F26), ("gnd2", 0xFF141218)),
        p("liquid_glass", "Liquid Glass", true, "liquid-glass, Apple Liquid Glass light, HIG system colours", ("bg", 0xFFFFFFFF), ("surf", 0xFFFFFFFF), ("surf2", 0xFFF2F2F7), ("ink", 0xFF000000), ("ink2", 0xFF3C3C43), ("pri", 0xFF0E64F3), ("onpri", 0xFFFFFFFF), ("priC", 0xFFE4EEFE), ("onpriC", 0xFF092149), ("sec", 0xFF564ADE), ("onsec", 0xFFFFFFFF), ("sec2", 0xFF008198), ("bdg", 0xFF564ADE), ("onbdg", 0xFFFFFFFF), ("info", 0xFF008198), ("outv", 0xFFC7C7CC), ("ok", 0xFF1E6EF4), ("err", 0xFFD9142A), ("warn", 0xFF92400E), ("sky1", 0xFFE4EEFE), ("sky2", 0xFFC7DBFC), ("gnd", 0xFFF2F2F7), ("gnd2", 0xFFE5E5EA)),
        p("liquid_glass_dark", "Liquid Glass Dark", false, "liquid-glass-dark, Apple Liquid Glass dark, HIG system colours", ("bg", 0xFF000000), ("surf", 0xFF000000), ("surf2", 0xFF1C1C1E), ("ink", 0xFFFFFFFF), ("ink2", 0xFFEBEBF5), ("pri", 0xFF0091FF), ("onpri", 0xFF000000), ("priC", 0xFF002C4C), ("onpriC", 0xFF5CB8FF), ("sec", 0xFF6D7CFF), ("onsec", 0xFF000000), ("sec2", 0xFF00D2E0), ("bdg", 0xFF6D7CFF), ("onbdg", 0xFF000000), ("info", 0xFF00D2E0), ("outv", 0xFF2C2C2E), ("ok", 0xFF0091FF), ("err", 0xFFFF4245), ("warn", 0xFFF59E0B), ("sky1", 0xFF002C4C), ("sky2", 0xFF000000), ("gnd", 0xFF2C2C2E), ("gnd2", 0xFF000000)),
    ]

    static func byKey(_ key: String?) -> MacPaletteDef {
        all.first(where: { $0.key == key }) ?? all[0]
    }

    /// The 23 tokens every palette must carry (Android
    /// `ThemeAndLayoutTest.requiredPaletteTokens`).
    static let requiredTokens: [String] = [
        "bg", "surf", "surf2", "ink", "ink2",
        "pri", "onpri", "priC", "onpriC",
        "sec", "onsec", "sec2",
        "bdg", "onbdg", "info", "outv",
        "ok", "err", "warn",
        "sky1", "sky2", "gnd", "gnd2",
    ]
}

/// A palette's family, by the design repo's explicit FAMILIES table
/// (palettes.js) as landed on Android 9e8e10e9 (D220 + s500
/// correction): light palettes are Daylight; the two named key sets
/// partition the dark ones; anything unlisted defaults to Metal &
/// Jewel. The three pre-D220 corrections: forest + royalb are
/// Console & Amber and slateg is Metal & Jewel (the old sets had
/// them the other way round). Groups now 11/9/12/9.
func macPaletteFamily(of palette: MacPaletteDef) -> MacPaletteFamily {
    if palette.light { return .daylight }
    switch palette.key {
    case "ink", "metro", "noir", "aurora", "slatec", "cyberv", "phosphor",
         "metro_cyan", "metro_zune", "material_design_dark", "liquid_glass_dark":
        return .terminalNeon
    case "lcars", "amber", "crimson", "obsidian_copper",
         "lcars_tng", "stargate_atlantis", "stargate_sg1", "forest", "royalb":
        return .consoleAmber
    default:
        return .metalJewel
    }
}

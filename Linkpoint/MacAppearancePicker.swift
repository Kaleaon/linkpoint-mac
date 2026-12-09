import Foundation
import SwiftUI

// MARK: - Appearance picker, live preview + featured combos (mirror cycle 350)
//
// R2 of the §1c remainder (cycle-349 D348-18 split: R1
// SettingsThemeStyle, R2 this file, R3 PeopleScreens, R4
// MoreScreens, R5 DesignPackShells + Root dispatch + CRT riders).
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c` "feat(viewer): add new UI layout
// packs and movement preferences", v2.0.0.106): the
// `AppearancePicker.kt` hunks (+279/−5) — blob
// `5e08c1e3db9d14006bd766f0f0c3ff9b43d85c47` (955 lines,
// SHA-verified this cycle: recomputed `blob <len>\0` SHA-1
// over the base64-decoded git-blob bytes matches the tree
// entry; the `gh.py` print path corrupts blob bytes, so the
// blob was fetched via the git-blobs API and decoded locally).
// Compare `cea65f1a...a60b1d1c` (46 files) read fresh this
// cycle; the patch is
// `hidden_files/c350/AppearancePicker.kt.patch`.
//
// SCOPE — exactly the a60b1d1c hunks in that one file:
//   * `LiveDesignPreviewCard` (new): the 72×48 wireframe +
//     formatted title + subtitle + family / CRT-or-Daylight
//     badges, with the CRT scanline overlay when Pip-Boy +
//     CRT on.
//   * `FeaturedDesignCombosStrip` (new): the horizontally
//     scrolling one-tap combo chips from
//     `LayoutPacks.FEATURED_COMBOS` (6 rows — the table is
//     defined in Android's `LayoutPacks.kt:96–104`, also
//     a60b1d1c-new; it travels here with its only consumer,
//     D-C350-3).
//   * `AppearanceLayoutPackSection`: the section title gains
//     the pack count ("Layout Pack (12)"), the subtitle names
//     the 51 colour presets, and the CRT switch appears when
//     Pip-Boy is active.
//   * `LayoutWireframePreview`: the corner-radius table
//     (ORBITAL_HUD 9→10, now shared with LIQUID_GLASS;
//     M3_EXPRESSIVE 9; COMPACT_DOCK 3 now shared with
//     STARGATE_COMMAND) and the four new-pack wireframe
//     branches — PIP_BOY, STARGATE_COMMAND, LIQUID_GLASS,
//     M3_EXPRESSIVE — replacing the pre-Android-geometry
//     approximations macOS drew since cycle 337 (same class
//     as the iOS V-907.2 drift: the old Pip-Boy had no
//     scanlines or segmented footer, Stargate accented the
//     wrong chevron, Liquid Glass had no canopy, M3's pill
//     sat on top instead of the bottom).
//   * `AppearanceBottomSheet` / `AppearanceSettingsPanel` /
//     `appearanceSettingsItems` gain the `crtEffectsEnabled`
//     plumbing (Android `Prefs.crt_effects_enabled`, default
//     true) — on macOS the per-account `MacAppearanceStore`
//     field + `setCrtEffectsEnabled(_:)` (MacTheme.swift).
//
// What R2 does NOT do (other cycles' scope): the
// `CrtScanlineOverlay` definition lives in Android's
// `DesignPackShells.kt` (R5) — the overlay drawn here is the
// preview-card-local equivalent with the same numbers
// (D-C350-5); no `DesignPackShells` port, no Root dispatch,
// no PeopleScreens / MoreScreens, no forward/back path, no
// joystick state, no iOS code, no base-seed touch.
//
// macOS parameters throughout (DIFFERENT PARAMETERS RULE):
// mouse + keyboard input, multi-window resizable desktop UI,
// no touch, no haptics, no Compose, no testTags. Dp → CGFloat
// points (same numbers). The bottom sheet becomes the
// Settings APPEARANCE pane (cycle-35 precedent); the
// horizontally scrolling chip row becomes a native
// horizontal ScrollView with Buttons (arrow keys + Tab move,
// Return/Space selects — no scroll gesture needed, no touch
// targets); the CRT AnimatedVisibility switch becomes a
// conditional Toggle section (native keyboard accessible);
// haptics are dropped (no haptic API on macOS).
//
// Surface mapping (D-C350-6): Android `surfaceContainer` →
// macOS `resolved.surface`; `surfaceContainerLow` →
// `resolved.surface2`; the badge's `surfaceContainerHigh` →
// `resolved.surfaceHigh` (blended with the accent at 0.24,
// `MacColorContrast.blend`, then `ensureMinContrast` — the
// same two calls Android's `SettingsAccentBadge` makes).
//
// FORWARD/BACK: this leg changes NO forward/back behaviour
// on macOS — there is no `setMovement` call site here, no
// pad, no WorldScreen dispatch; the file contains no
// movement verb at all (vectors Part D asserts it).
//
// STALE STICK: this leg adds no joystick state. The
// cycle-347 pad model (`MacWorldMovementPadModel`) already
// resets joystick state to NEUTRAL on EVERY movement-style
// change from any path; a layout-pack or combo change is not
// a movement-style change and does not alter the stick's
// meaning, so no new reset call site is needed here.
//
// V-910.1 (cycle 348): the LCARS chat-bar inputShape is
// 20/10/20/10 and the feed shape is 16/8/8/8 — those live in
// `MacNavChromeGeometry.swift`, NOT in this file, and this
// leg does not touch them. The vectors Part D re-asserts both
// values still hold after this change.
//
// Full parity spec + decision list:
// `docs/APPEARANCE-PICKER-MACOS.md`.

// MARK: - Featured combos

/// One curated layout × palette pairing — Android
/// `FeaturedDesignCombo` (`LayoutPacks.kt:341–349` at
/// `d7557524`): id, label, layout key, palette key.
struct MacFeaturedDesignCombo: Equatable {
    let id: String
    let label: String
    let layoutKey: String
    let paletteKey: String
}

enum MacFeaturedDesignCombos {
    /// Android `LayoutPacks.FEATURED_COMBOS`
    /// (`LayoutPacks.kt:96–104`): the six curated signature
    /// combinations from linkpoint-design, in order. Every
    /// palette key exists in `MacPalettes` (verified this
    /// cycle); every layout key exists in `MacLayoutPacks`.
    static let all: [MacFeaturedDesignCombo] = [
        MacFeaturedDesignCombo(id: "pipboy_3000", label: "Pip-Boy 3000", layoutKey: "pipboy", paletteKey: "pipboy_green"),
        MacFeaturedDesignCombo(id: "mojave_amber", label: "Mojave Amber", layoutKey: "pipboy", paletteKey: "pipboy_amber"),
        MacFeaturedDesignCombo(id: "stargate_atlantis", label: "Stargate Atlantis", layoutKey: "stargate", paletteKey: "stargate_atlantis"),
        MacFeaturedDesignCombo(id: "liquid_glass_light", label: "Liquid Glass", layoutKey: "liquid_glass", paletteKey: "liquid_glass"),
        MacFeaturedDesignCombo(id: "m3_expressive_dark", label: "M3 Expressive", layoutKey: "m3_expressive", paletteKey: "material_design_dark"),
        MacFeaturedDesignCombo(id: "lcars_tng", label: "LCARS TNG", layoutKey: "lcars", paletteKey: "lcars_tng"),
    ]
}

// MARK: - Panel shape rendering

/// `MacPanelShape` as a SwiftUI `Shape`, so a chip or badge
/// can take its background, border, and clip from the same
/// value. `.uniform(999)` renders as a capsule (the cycle-349
/// precedent: a 999pt radius is a capsule at the view
/// boundary); `.rectangle` is sharp.
struct MacPanelShapeShape: Shape {
    let shape: MacPanelShape

    func path(in rect: CGRect) -> Path {
        switch shape {
        case .rectangle:
            return Path(rect)
        case .uniform(let radius):
            if radius >= 500 {
                return Capsule().path(in: rect)
            }
            return Path(roundedRect: rect, cornerRadius: radius)
        case .asymmetric(let topLeading, let topTrailing, let bottomLeading, let bottomTrailing):
            return MacAsymmetricRoundedRect(
                topLeading: topLeading, topTrailing: topTrailing,
                bottomLeading: bottomLeading, bottomTrailing: bottomTrailing
            ).path(in: rect)
        }
    }
}

/// Per-corner rounded rectangle (macOS has no
/// `RoundedCornerShape(topStart, …)`; Android's
/// `MacPanelShape.asymmetric` order is clockwise from the
/// top leading corner).
private struct MacAsymmetricRoundedRect: Shape {
    let topLeading: CGFloat
    let topTrailing: CGFloat
    let bottomLeading: CGFloat
    let bottomTrailing: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let minX = rect.minX, minY = rect.minY, maxX = rect.maxX, maxY = rect.maxY
        let tl = min(topLeading, rect.width / 2, rect.height / 2)
        let tr = min(topTrailing, rect.width / 2, rect.height / 2)
        let br = min(bottomTrailing, rect.width / 2, rect.height / 2)
        let bl = min(bottomLeading, rect.width / 2, rect.height / 2)
        path.move(to: CGPoint(x: minX + tl, y: minY))
        path.addLine(to: CGPoint(x: maxX - tr, y: minY))
        path.addArc(center: CGPoint(x: maxX - tr, y: minY + tr), radius: tr, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: maxX, y: maxY - br))
        path.addArc(center: CGPoint(x: maxX - br, y: maxY - br), radius: br, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: minX + bl, y: maxY))
        path.addArc(center: CGPoint(x: minX + bl, y: maxY - bl), radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: minX, y: minY + tl))
        path.addArc(center: CGPoint(x: minX + tl, y: minY + tl), radius: tl, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}

// MARK: - Accent badge

/// Android `SettingsAccentBadge`
/// (`SettingsThemeStyle.kt:186–216` at `d7557524`): text in
/// the layout's `badgeShape`, background = the accent blended
/// into the surface-high slot at 0.24, foreground = the accent
/// lifted to WCAG AA text contrast against that background,
/// 1pt accent border at 0.55 alpha — except TOP_PIVOT, which
/// has no border. The text is `formatTitle`d (uppercased
/// when the pack uppercases headers) with 0.9pt tracking
/// under uppercase headers, 0.2pt otherwise.
struct MacAccentBadge: View {
    let text: String
    let accent: MacRGB
    let layout: MacLayoutPack
    let resolved: MacResolvedTheme

    var body: some View {
        let shape = MacPanelShapeShape(shape: MacSettingsThemeStyle.badgeShape(layout: layout))
        let bg = MacColorContrast.blend(resolved.surfaceHigh, accent, 0.24)
        let fg = MacColorContrast.ensureMinContrast(accent, bg)
        Text(MacSettingsThemeStyle.formatTitle(text, layout: layout))
            .font(.caption)
            .fontWeight(.semibold)
            .tracking(layout.uppercaseHeaders ? 0.9 : 0.2)
            .foregroundStyle(Color(macRGB: fg))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color(macRGB: bg), in: shape)
            .overlay {
                if layout.navChrome != .topPivot {
                    shape.stroke(Color(macRGB: accent).opacity(0.55), lineWidth: 1)
                }
            }
    }
}

// MARK: - CRT scanline overlay

/// The scanline + phosphor-glow + vignette overlay the live
/// preview card draws when Pip-Boy is active and CRT effects
/// are on. Numbers verbatim from Android's
/// `CrtScanlineOverlay` (`DesignPackShells.kt:45–99` at
/// `d7557524`): 3pt line step, 1pt stroke; dark packs draw
/// black lines at 0.14 alpha, light packs primary at 0.045;
/// the phosphor glow is a radial gradient (stops 0.0 / 0.68 /
/// 1.0, centre (0.5w, 0.45h), radius 0.78× the larger side)
/// from primary at 0.03 (light) / 0.045 (dark) to the vignette
/// edge (onSurface 0.06 light / black 0.22 dark).
///
/// This is the preview-card-local equivalent (D-C350-5): the
/// overlay's owning definition is `DesignPackShells.kt`,
/// whose full port is R5 — R5 reconciles this view with the
/// shell-wide overlay instead of duplicating it.
struct MacCrtScanlineOverlay: View {
    let resolved: MacResolvedTheme

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let lineColor: Color = resolved.isLight
                ? Color(macRGB: resolved.primary).opacity(0.045)
                : Color.black.opacity(0.14)
            var y: CGFloat = 0
            while y < h {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: w, y: y))
                context.stroke(path, with: .color(lineColor), lineWidth: 1)
                y += 3
            }
            let glowAlpha: Double = resolved.isLight ? 0.03 : 0.045
            let edgeAlpha: Double = resolved.isLight ? 0.06 : 0.22
            let edgeColor: Color = resolved.isLight
                ? Color(macRGB: resolved.ink).opacity(edgeAlpha)
                : Color.black.opacity(edgeAlpha)
            let radius = max(w, h) * 0.78
            if radius > 1 {
                let gradient = Gradient(stops: [
                    .init(color: Color(macRGB: resolved.primary).opacity(glowAlpha), location: 0.0),
                    .init(color: .clear, location: 0.68),
                    .init(color: edgeColor, location: 1.0),
                ])
                context.fill(
                    Path(CGRect(x: 0, y: 0, width: w, height: h)),
                    with: .radialGradient(
                        gradient,
                        center: CGPoint(x: w * 0.5, y: h * 0.45),
                        startRadius: 0,
                        endRadius: radius
                    )
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Live design preview card

/// Android `LiveDesignPreviewCard`
/// (`AppearancePicker.kt:272–353` at `d7557524`): the
/// currently selected Layout Pack × Palette as a bordered
/// card — 72×48 wireframe, bold formatted title ("[ layout ·
/// palette ]" under Pip-Boy, plain otherwise, one line),
/// subtitle (two lines), and a badge row: the palette family
/// label, then "CRT ON"/"CRT OFF" under Pip-Boy (accent `ok`
/// when on, `onSurfaceVariant` when off) or "Daylight"/"Dark"
/// otherwise (accent `info`). Border width is the pack's
/// `borderWidth` coerced to at least 1pt, in primary at 0.65
/// alpha. When Pip-Boy is active and CRT effects are on, the
/// scanline overlay covers the card.
struct MacLiveDesignPreviewCard: View {
    let layout: MacLayoutPack
    let palette: MacPaletteDef
    let resolved: MacResolvedTheme
    let crtEffectsEnabled: Bool

    private var isPipBoy: Bool { layout.navChrome == .pipBoy }

    var body: some View {
        ZStack {
            HStack(spacing: 12) {
                MacLayoutWireframeView(chrome: layout.navChrome, resolved: resolved)
                    .frame(width: 72, height: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(MacSettingsThemeStyle.formatTitle(
                        isPipBoy
                            ? "[ \(layout.name) · \(palette.name) ]"
                            : "\(layout.name) · \(palette.name)",
                        layout: layout
                    ))
                    .font(.callout)
                    .fontWeight(.bold)
                    .foregroundStyle(Color(macRGB: resolved.primary))
                    .lineLimit(1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(layout.subtitle)
                            .font(.caption)
                            .foregroundStyle(Color(macRGB: resolved.ink2))
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            MacAccentBadge(
                                text: macPaletteFamily(of: palette).rawValue,
                                accent: resolved.secondary,
                                layout: layout,
                                resolved: resolved
                            )
                            if isPipBoy {
                                MacAccentBadge(
                                    text: crtEffectsEnabled ? "CRT ON" : "CRT OFF",
                                    accent: crtEffectsEnabled ? resolved.ok : resolved.ink2,
                                    layout: layout,
                                    resolved: resolved
                                )
                            } else {
                                MacAccentBadge(
                                    text: palette.light ? "Daylight" : "Dark",
                                    accent: resolved.info,
                                    layout: layout,
                                    resolved: resolved
                                )
                            }
                        }
                    }
                }
            }
            .padding(12)
            if isPipBoy && crtEffectsEnabled {
                MacCrtScanlineOverlay(resolved: resolved)
            }
        }
        .background(
            Color(macRGB: resolved.surface),
            in: RoundedRectangle(cornerRadius: layout.cornerRadius(for: .medium))
        )
        .overlay(
            RoundedRectangle(cornerRadius: layout.cornerRadius(for: .medium))
                .stroke(Color(macRGB: resolved.primary).opacity(0.65), lineWidth: max(layout.borderWidth, 1))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live preview: \(layout.name), \(palette.name), \(macPaletteFamily(of: palette).rawValue)\(isPipBoy ? (crtEffectsEnabled ? ", CRT on" : ", CRT off") : (palette.light ? ", Daylight" : ", Dark"))")
    }
}

// MARK: - Featured design combos strip

/// Android `FeaturedDesignCombosStrip`
/// (`AppearancePicker.kt:355–423` at `d7557524`): the
/// "Featured Design Combos" section — a horizontally
/// scrolling row of one-tap chips, one per
/// `FEATURED_COMBOS` row. Each chip shows the combo
/// palette's bg / pri / sec swatches + the formatted label;
/// the selected combo (both keys match) renders in
/// `primaryContainer` at 0.65 alpha with a 1.5pt primary
/// border and bold label, the rest in the low surface with a
/// 1pt outline border. The chip shape is the current
/// layout's `buttonShape`. Selecting a combo applies both
/// its keys at once. macOS: a horizontal ScrollView of
/// Buttons (no touch, no haptics, no horizontal-scroll
/// gesture — arrow keys + Tab move, Return/Space selects).
struct MacFeaturedDesignCombosStrip: View {
    let currentLayoutKey: String
    let currentPaletteKey: String
    let layout: MacLayoutPack
    let resolved: MacResolvedTheme
    var onSelectCombo: (MacFeaturedDesignCombo) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Featured Design Combos")
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MacFeaturedDesignCombos.all, id: \.id) { combo in
                        let comboPalette = MacPalettes.byKey(combo.paletteKey)
                        let isSelected = currentLayoutKey == combo.layoutKey
                            && currentPaletteKey == combo.paletteKey
                        let shape = MacPanelShapeShape(
                            shape: MacSettingsThemeStyle.buttonShape(layout: layout)
                        )
                        Button {
                            onSelectCombo(combo)
                        } label: {
                            HStack(spacing: 6) {
                                HStack(spacing: 2) {
                                    ForEach(["bg", "pri", "sec"], id: \.self) { token in
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(Color(macRGB: comboPalette.color(token) ?? .black))
                                            .frame(width: 10, height: 10)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 2)
                                                    .stroke(Color(macRGB: resolved.outlineVariant), lineWidth: 0.5)
                                            )
                                    }
                                }
                                Text(MacSettingsThemeStyle.formatTitle(combo.label, layout: layout))
                                    .font(.caption)
                                    .fontWeight(isSelected ? .bold : .medium)
                                    .foregroundStyle(Color(macRGB: isSelected ? resolved.onPrimaryContainer : resolved.ink))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .frame(minHeight: 48)
                        .background(
                            Color(macRGB: isSelected ? resolved.primaryContainer : resolved.surface2)
                                .opacity(isSelected ? 0.65 : 1.0),
                            in: shape
                        )
                        .overlay(
                            shape.stroke(
                                Color(macRGB: isSelected ? resolved.primary : resolved.outlineVariant),
                                lineWidth: isSelected ? 1.5 : 1
                            )
                        )
                        .accessibilityLabel("Featured combo: \(combo.label)\(isSelected ? ", selected" : "")")
                    }
                }
            }
        }
    }
}

// MARK: - Wireframe preview

/// Miniature schematic showing where navigation & chrome live
/// for each layout pack — the same twelve schematics Android's
/// `LayoutWireframePreview` draws, re-drawn with SwiftUI
/// Canvas. Moved here from `AppearanceSettings.swift`
/// (D-C350-9): the wireframe belongs to the Appearance
/// picker, and this leg corrects its four new-pack branches
/// to the Android-verified geometry (D-C350-1) plus the
/// corner-radius table (D-C350-2). The eight pre-existing
/// arms are byte-identical to the cycle-35 drawing, which
/// already matches Android arm-for-arm.
struct MacLayoutWireframeView: View {
    let chrome: MacNavChrome
    let resolved: MacResolvedTheme

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let accent = resolved.primary
            let muted = resolved.outlineVariant
            let surface = resolved.surface2
            let frameBg: MacRGB = (chrome == .lcarsSplitFrame) ? .black : resolved.background

            func fill(_ rect: CGRect, _ color: MacRGB, _ radius: CGFloat = 0, _ alpha: Double = 1.0) {
                let path = Path(roundedRect: rect, cornerRadius: radius)
                context.fill(path, with: .color(Color(macRGB: color).opacity(alpha)))
            }
            func line(_ from: CGPoint, _ to: CGPoint, _ color: MacRGB, _ width: CGFloat, _ alpha: Double = 1.0) {
                var path = Path()
                path.move(to: from)
                path.addLine(to: to)
                context.stroke(path, with: .color(Color(macRGB: color).opacity(alpha)), lineWidth: width)
            }

            // Android `LayoutWireframePreview` corner-radius
            // table (`AppearancePicker.kt:806–817`): BOTTOM_DOCK
            // 6; ORBITAL_HUD + LIQUID_GLASS 10; M3_EXPRESSIVE 9;
            // LCARS_SPLIT_FRAME 8; COMPACT_DOCK +
            // STARGATE_COMMAND 3; TOP_PIVOT + BOTTOM_EDITORIAL 0;
            // everything else 2 (PIP_BOY, BOTTOM_TERMINAL,
            // LEFT_RAIL).
            let corner: CGFloat
            switch chrome {
            case .bottomDock: corner = 6
            case .orbitalHud, .liquidGlass: corner = 10
            case .m3Expressive: corner = 9
            case .lcarsSplitFrame: corner = 8
            case .compactDock, .stargateCommand: corner = 3
            case .topPivot, .bottomEditorial: corner = 0
            default: corner = 2
            }
            fill(CGRect(x: 0, y: 0, width: w, height: h), frameBg, corner)

            switch chrome {
            case .bottomDock:
                fill(CGRect(x: 3, y: 3, width: w - 6, height: h - 13), surface, 4)
                fill(CGRect(x: 6, y: h - 8, width: w - 12, height: 5), accent, 4)
            case .orbitalHud:
                fill(CGRect(x: 8, y: 2, width: w - 16, height: 3), muted, 3)
                fill(CGRect(x: 3, y: 7, width: w - 6, height: h - 15), surface, 6)
                fill(CGRect(x: 9, y: h - 6, width: w - 18, height: 4), accent, 4)
            case .compactDock:
                fill(CGRect(x: 2, y: 2, width: w - 4, height: 3), muted)
                fill(CGRect(x: 2, y: 6, width: w - 4, height: h - 12), surface)
                fill(CGRect(x: 4, y: h - 5, width: w - 8, height: 3), accent, 2)
            case .bottomTerminal:
                fill(CGRect(x: 2, y: 2, width: w - 4, height: 5), muted)
                fill(CGRect(x: 2, y: 9, width: w - 4, height: h - 18), surface)
                fill(CGRect(x: 2, y: h - 7, width: w - 4, height: 5), accent)
            case .lcarsSplitFrame:
                fill(CGRect(x: 2, y: 2, width: w - 4, height: 6), accent, 4)
                fill(CGRect(x: 2, y: 2, width: 11, height: h * 0.48), accent, 4)
                fill(CGRect(x: 2, y: h * 0.56, width: 11, height: h * 0.40), resolved.tertiary, 4)
                fill(CGRect(x: 16, y: 11, width: w - 18, height: h - 13), surface)
            case .topPivot:
                fill(CGRect(x: 2, y: 3, width: w * 0.45, height: 4), accent)
                fill(CGRect(x: w * 0.52, y: 3, width: w * 0.35, height: 4), muted)
                fill(CGRect(x: 2, y: 9, width: w * 0.35, height: 2), accent)
                fill(CGRect(x: 2, y: 13, width: w - 4, height: h - 15), surface)
            case .leftRail:
                fill(CGRect(x: 2, y: 2, width: 10, height: h - 4), accent)
                line(CGPoint(x: 14, y: 2), CGPoint(x: 14, y: h - 2), muted, 1.5)
                fill(CGRect(x: 16, y: 2, width: w - 18, height: h - 4), surface)
            case .bottomEditorial:
                line(CGPoint(x: 3, y: 7), CGPoint(x: w - 3, y: 7), accent, 1.5)
                fill(CGRect(x: 3, y: 10, width: w - 6, height: h - 18), surface)
                line(CGPoint(x: 3, y: h - 6), CGPoint(x: w - 3, y: h - 6), accent, 2)
            case .pipBoy:
                // Notched top CRT tab bar + phosphor scanline
                // screen + segmented bottom telemetry footer
                // (Android `AppearancePicker.kt:864–877`).
                line(CGPoint(x: 2, y: 7), CGPoint(x: w - 2, y: 7), accent, 1.5)
                fill(CGRect(x: 4, y: 3, width: w * 0.28, height: 4), accent)
                fill(CGRect(x: 2, y: 9, width: w - 4, height: h - 16), surface)
                line(CGPoint(x: 3, y: h * 0.42), CGPoint(x: w - 3, y: h * 0.42), accent, 1, 0.25)
                line(CGPoint(x: 3, y: h * 0.58), CGPoint(x: w - 3, y: h * 0.58), accent, 1, 0.25)
                // 3 bottom segmented telemetry blocks — the
                // first is accent, the rest muted.
                let segW = (w - 8) / 3
                for i in 0..<3 {
                    fill(
                        CGRect(x: 2 + CGFloat(i) * (segW + 2), y: h - 5, width: segW, height: 3),
                        i == 0 ? accent : muted
                    )
                }
            case .stargateCommand:
                // 7-chevron strip at top + angular viewport +
                // tactical bottom dock (Android
                // `AppearancePicker.kt:878–887`): the THIRD
                // chevron (index 2) is accent, the rest muted.
                let segW = (w - 10) / 7
                for i in 0..<7 {
                    fill(
                        CGRect(x: 2 + CGFloat(i) * (segW + 1), y: 2, width: segW, height: 3),
                        i == 2 ? accent : muted
                    )
                }
                fill(CGRect(x: 2, y: 7, width: w - 4, height: h - 14), surface)
                fill(CGRect(x: 2, y: h - 5, width: w - 4, height: 3), accent)
            case .liquidGlass:
                // Floating translucent capsule canopy +
                // floating capsule dock island (Android
                // `AppearancePicker.kt:888–893`).
                fill(CGRect(x: 5, y: 2, width: w - 10, height: 5), accent, 6, 0.45)
                fill(CGRect(x: 3, y: 9, width: w - 6, height: h - 17), surface, 6)
                fill(CGRect(x: 6, y: h - 7, width: w - 12, height: 5), accent, 8)
            case .m3Expressive:
                // Sculpted rounded viewport + bold oversized pill
                // indicator inside the bottom NavigationBar
                // (Android `AppearancePicker.kt:894–899`).
                fill(CGRect(x: 2, y: 3, width: w - 4, height: h - 11), surface, 6)
                fill(CGRect(x: 2, y: h - 7, width: w - 4, height: 5), muted, 0, 0.5)
                fill(CGRect(x: w * 0.16, y: h - 6, width: w * 0.28, height: 3.5), accent, 4)
            }
        }
    }
}

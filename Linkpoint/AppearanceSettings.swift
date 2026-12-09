import Foundation
import SwiftUI

// MARK: - Appearance settings (mirror cycle 35)
//
// The Settings APPEARANCE pane (12th pane of the menu-bar Settings
// window), translated to macOS parameters from Android's
// `AppearancePicker.kt` (Linkpoint-Android commit `4c7ea6f7`) —
// translation, never a copy:
//
//   * Android shows the picker in a ModalBottomSheet (touch, swipe
//     to dismiss, 84% of the screen). macOS has no sheets for this:
//     the picker is a pane of the app's Settings window (menu bar,
//     ⌘,), a resizable desktop window like every other pane.
//   * Android's family filter is a horizontally scrolling chip row.
//     macOS uses a segmented Picker — arrow keys move between
//     families, no scrolling, no touch targets.
//   * Android's layout tiles are a 2-column tap grid. macOS uses a
//     radio-group Picker — arrow keys move, Space/Return selects,
//     Tab moves on in order. The wireframe preview is the same six
//     schematics Android draws, re-drawn with SwiftUI Canvas.
//   * Android's palette rows are a lazy list with RadioButtons.
//     macOS uses the same radio-group Picker, one row per palette:
//     five token swatches + name + note + light/dark mark.
//   * Android c3c5a6e0 (mirror cycle 115) makes the preset groups
//     collapsible: all groups start minimized, an Expand all /
//     Minimize all toggle, an active-preset summary strip, and per-
//     group headers with preview swatches + chevron. macOS
//     translates that to native DisclosureGroups (keyboard
//     accessible, VoiceOver announces expanded/collapsed, no
//     haptics, no touch targets) — same default-minimized rule,
//     same group order, same taglines, same preview-swatches rule,
//     same active summary. The expanded state lives in @State
//     (pane lifetime; Android `rememberSaveable` survives a config
//     change, not an app restart — same shape, not persisted).
//   * Return commits a typed value elsewhere in this window; here
//     selection applies immediately and persists per account
//     (the store writes on every change). Escape closes the
//     Settings window (standard macOS behaviour).
//
// What the pane does NOT do: it does not restyle the session screens
// (O-THEME-4) — the resolved theme drives `preferredColorScheme` at
// the app level and the login window's tint/background this cycle;
// per-screen restyle is the follow-up, one screen at a time.

/// The APPEARANCE pane of the Settings window.
struct AppearanceSettingsView: View {
    @ObservedObject var store: MacAppearanceStore
    @State private var selectedFamily: MacPaletteFamily = .all

    /// Which preset groups are expanded. All groups start
    /// minimized (empty set) — Android c3c5a6e0, mirror cycle 115:
    /// `mutableStateOf(emptyList<String>())`.
    @State private var expandedGroups: Set<MacPaletteFamily> = []

    /// Called after every change so the session cycle can apply the
    /// new appearance to a live session when that wiring lands.
    /// Nil until then — the store itself already drives
    /// `preferredColorScheme` and the login window, so the pane
    /// works with no session attached.
    var onChange: ((MacAppearanceSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section {
                Picker("Layout pack", selection: layoutBinding) {
                    ForEach(MacLayoutPacks.all, id: \.key) { pack in
                        MacLayoutPackRow(pack: pack, resolved: store.resolved)
                            .tag(pack.key)
                    }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                Text("Structural geometry and navigation chrome — pairs independently with any colour pack. \(store.layout.name) · \(store.palette.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Docked layout (world-first)", isOn: dockedBinding)
                    .help("Show the session window as docked panels around the 3D view instead of the diagnostics scaffold — takes effect at your next login.")
            } footer: {
                Text("Replaces the session window's diagnostics scaffold with docked panels around the 3D view — Chat at the bottom, Friends left, Nearby right, minimap corner, floating windows for Offers, Settings, Camera and Voice. Panels that have not migrated yet stay in a MORE · LEGACY strip. On by default since the 2026-12-04 modernization; uncheck to return to the diagnostics scaffold at next login.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Colour family", selection: $selectedFamily) {
                    ForEach(MacPaletteFamily.allCases, id: \.self) { family in
                        Text(family.shortLabel).tag(family)
                    }
                }
                .pickerStyle(.segmented)
                .help("Filter the colour packs by family: Terminal & Neon, Console & Amber, Metal & Jewel, or Daylight (light packs).")

                // Collapsible preset groups (mirror cycle 115,
                // Android c3c5a6e0): all groups start minimized; the
                // active pack stays visible in the summary strip.
                HStack {
                    Text("Colour Presets (\(MacPalettes.all.count))")
                        .font(.headline)
                    Spacer()
                    Button(allVisibleExpanded ? "Minimize all" : "Expand all") {
                        if allVisibleExpanded {
                            expandedGroups.subtract(groupsToRender)
                        } else {
                            expandedGroups.formUnion(groupsToRender)
                        }
                    }
                    .help(allVisibleExpanded ? "Minimize every visible preset group" : "Expand every visible preset group")
                }

                MacActivePresetSummary(
                    palette: store.palette,
                    family: macPaletteFamily(of: store.palette),
                    resolved: store.resolved
                )

                ForEach(groupsToRender, id: \.self) { group in
                    let palettesInGroup = MacPalettes.all.filter { macPaletteFamily(of: $0) == group }
                    if !palettesInGroup.isEmpty {
                        DisclosureGroup(
                            isExpanded: Binding(
                                get: { expandedGroups.contains(group) },
                                set: { newValue in
                                    if newValue {
                                        expandedGroups.insert(group)
                                    } else {
                                        expandedGroups.remove(group)
                                    }
                                }
                            )
                        ) {
                            Picker("Colour pack", selection: paletteBinding) {
                                ForEach(palettesInGroup, id: \.key) { palette in
                                    MacPaletteRow(palette: palette, resolved: store.resolved)
                                        .tag(palette.key)
                                }
                            }
                            .pickerStyle(.radioGroup)
                        } label: {
                            MacPresetGroupHeader(
                                family: group,
                                count: palettesInGroup.count,
                                isExpanded: expandedGroups.contains(group),
                                activePalette: macPaletteFamily(of: store.palette) == group ? store.palette : nil,
                                previewPalettes: palettesInGroup
                            )
                        }
                        .help(expandedGroups.contains(group) ? "Minimize \(group.rawValue)" : "Expand \(group.rawValue)")
                    }
                }
            } footer: {
                Text("Colour mood — pairs independently with any layout pack. \(MacPalettes.all.count) packs × \(MacLayoutPacks.all.count) layouts = \(MacPalettes.all.count * MacLayoutPacks.all.count) combinations; every pair is WCAG AA-checked (≥ 4.5:1 text, ≥ 3.0:1 chrome) by the theme builder. Preset groups start minimized — expand a group to pick a pack.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset appearance to defaults") {
                    store.resetToViewerDefaults()
                    onChange?(store.settings)
                }
                .help("Restore the Ink Terminal colour pack and the Polished / Glass layout pack — the Android defaults.")
            } footer: {
                Text("Appearance is stored per account, in this account's Appearance folder under Application Support/Linkpoint — signing out returns to the defaults, and another account's appearance never leaks in. The design doc names 9 layout packs; 3 (Frutiger Aero, Material3, Cyberpunk) have no landed geometry on any platform yet, so this pane offers the 8 Android landed (O-THEME-2).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 420)
    }

    /// The preset groups to render: all four in Android's
    /// PRESET_GROUP_ORDER when the filter is All, else just the
    /// selected family (Android c3c5a6e0 `groupsToRender`).
    private var groupsToRender: [MacPaletteFamily] {
        if selectedFamily == .all {
            [.terminalNeon, .consoleAmber, .metalJewel, .daylight]
        } else {
            [selectedFamily]
        }
    }

    /// True when every visible group is expanded (drives the
    /// Expand all / Minimize all button label).
    private var allVisibleExpanded: Bool {
        !groupsToRender.isEmpty && groupsToRender.allSatisfy { expandedGroups.contains($0) }
    }

    private var layoutBinding: Binding<String> {
        Binding(
            get: { store.settings.layoutKey },
            set: { newValue in
                store.setLayoutKey(newValue)
                onChange?(store.settings)
            }
        )
    }

    private var paletteBinding: Binding<String> {
        Binding(
            get: { store.settings.paletteKey },
            set: { newValue in
                store.setPaletteKey(newValue)
                onChange?(store.settings)
            }
        )
    }

    /// The docked-layout flag (O2, mirror cycle 125): persisted per
    /// account by the store; read once at session-window build time,
    /// so it takes effect at the next login, never mid-session.
    private var dockedBinding: Binding<Bool> {
        Binding(
            get: { store.settings.dockedLayoutEnabled },
            set: { newValue in
                store.setDockedLayoutEnabled(newValue)
                onChange?(store.settings)
            }
        )
    }
}

extension MacPaletteFamily {
    /// Short label for the segmented family filter (the full label
    /// is the raw value; the segmented control is too narrow for it).
    var shortLabel: String {
        switch self {
        case .all: return "All"
        case .terminalNeon: return "Terminal"
        case .consoleAmber: return "Console"
        case .metalJewel: return "Metal"
        case .daylight: return "Daylight"
        }
    }

    /// Descriptive tagline per preset group — verbatim from
    /// Android's `SettingsThemeStyle.presetGroupTagline`
    /// (c3c5a6e0, mirror cycle 115).
    var tagline: String {
        switch self {
        case .all: return "All curated colour packs across every preset group"
        case .terminalNeon: return "High-contrast telemetry, phosphor & neon dark themes"
        case .consoleAmber: return "LCARS, warm amber, crimson & tactical command palettes"
        case .metalJewel: return "Deep jewel tones paired with gold, silver, bronze & platinum"
        case .daylight: return "High-legibility paper, aero, civic & glacial light themes"
        }
    }
}

// MARK: - Collapsible preset groups (mirror cycle 115)

/// The active-preset summary strip, always visible even when every
/// preset group is minimized: five token swatches (bg / surf / pri /
/// sec / sec2) of the active pack + its name + its group, mirroring
/// Android c3c5a6e0's `colour_presets_active_summary` (which shows
/// the same five swatches and "<group> · Tap any preset group below
/// to expand" — "Tap" becomes "Expand" here: mouse + keyboard, no
/// touch).
private struct MacActivePresetSummary: View {
    let palette: MacPaletteDef
    let family: MacPaletteFamily
    let resolved: MacResolvedTheme

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(["bg", "surf", "pri", "sec", "sec2"], id: \.self) { key in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(macRGB: palette.color(key) ?? .black))
                        .frame(width: 14, height: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(resolved.outlineVariantColor.opacity(0.6), lineWidth: 0.75)
                        )
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Active: \(palette.name)")
                    .font(.callout)
                    .lineLimit(1)
                Text("\(family.rawValue) · Expand a preset group below")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Active colour pack: \(palette.name), \(family.rawValue)")
    }
}

/// One preset-group header (the DisclosureGroup label): group label,
/// descriptive tagline, preset count, the active pack's name when
/// this group holds it, and representative colour swatches while
/// minimized — mirroring Android c3c5a6e0's
/// `PresetGroupHeaderStrip` (`expanded` / `activePresetName` /
/// `previewColors`, "$count presets"). The expand/collapse chevron
/// is the native DisclosureGroup chevron (macOS, not Android's
/// ExpandLess/ExpandMore icon). Preview swatches follow the trunk
/// rule exactly: the active pack's bg/surf/pri/sec/sec2 when this
/// group holds the active pack, else the first six packs' pri.
private struct MacPresetGroupHeader: View {
    let family: MacPaletteFamily
    let count: Int
    let isExpanded: Bool
    /// The active palette when it belongs to this group, else nil.
    let activePalette: MacPaletteDef?
    let previewPalettes: [MacPaletteDef]

    private var previewSwatches: [MacRGB] {
        if let active = activePalette {
            return ["bg", "surf", "pri", "sec", "sec2"].compactMap { active.color($0) }
        }
        return previewPalettes.prefix(6).compactMap { $0.color("pri") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(family.rawValue)
                    .font(.headline)
                if let active = activePalette {
                    Text(active.name)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.secondary.opacity(0.15), in: Capsule())
                }
                Spacer()
                Text("\(count) presets")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.secondary.opacity(0.15), in: Capsule())
            }
            Text(family.tagline)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if !isExpanded && !previewSwatches.isEmpty {
                HStack(spacing: 4) {
                    ForEach(previewSwatches.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(macRGB: previewSwatches[i]))
                            .frame(width: 16, height: 8)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Rows

/// One layout pack in the radio group: wireframe preview + name +
/// subtitle, in the current pack's corner radii.
private struct MacLayoutPackRow: View {
    let pack: MacLayoutPack
    let resolved: MacResolvedTheme

    var body: some View {
        HStack(spacing: 10) {
            MacLayoutWireframeView(chrome: pack.navChrome, resolved: resolved)
                .frame(width: 48, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(pack.uppercaseHeaders ? pack.name.uppercased() : pack.name)
                    .font(.body)
                Text(pack.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// One colour pack in the radio group: five token swatches + name +
/// note + light/dark mark.
private struct MacPaletteRow: View {
    let palette: MacPaletteDef
    let resolved: MacResolvedTheme

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 3) {
                ForEach(["bg", "surf", "pri", "sec", "sec2"], id: \.self) { key in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(macRGB: palette.color(key) ?? .black))
                        .frame(width: 18, height: 18)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(resolved.outlineVariantColor.opacity(0.6), lineWidth: 0.75)
                        )
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(palette.name)
                        .font(.body)
                    Image(systemName: palette.light ? "sun.max.fill" : "moon.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .help(palette.light ? "Light palette" : "Dark palette")
                }
                Text(palette.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Wireframe preview

/// Miniature schematic showing where navigation & chrome live for
/// each layout pack — the same twelve schematics Android's
/// `LayoutWireframePreview` draws, re-drawn with SwiftUI Canvas.
private struct MacLayoutWireframeView: View {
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

            func fill(_ rect: CGRect, _ color: MacRGB, _ radius: CGFloat = 0) {
                let path = Path(roundedRect: rect, cornerRadius: radius)
                context.fill(path, with: .color(Color(macRGB: color)))
            }
            func line(_ from: CGPoint, _ to: CGPoint, _ color: MacRGB, _ width: CGFloat) {
                var path = Path()
                path.move(to: from)
                path.addLine(to: to)
                context.stroke(path, with: .color(Color(macRGB: color)), lineWidth: width)
            }

            let corner: CGFloat
            switch chrome {
            case .bottomDock: corner = 6
            case .orbitalHud: corner = 9
            case .lcarsSplitFrame: corner = 8
            case .compactDock: corner = 3
            case .pipBoy: corner = 1
            case .stargateCommand: corner = 3
            case .liquidGlass: corner = 11
            case .m3Expressive: corner = 8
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
                // Notched top tabs + monospace telemetry bar.
                fill(CGRect(x: 2, y: 2, width: w * 0.22, height: 5), accent)
                fill(CGRect(x: w * 0.27, y: 2, width: w * 0.22, height: 5), muted)
                fill(CGRect(x: w * 0.54, y: 2, width: w * 0.22, height: 5), muted)
                fill(CGRect(x: 2, y: 9, width: w - 4, height: h - 18), surface)
                fill(CGRect(x: 2, y: h - 7, width: w - 4, height: 4), accent)
            case .stargateCommand:
                // 7-chevron telemetry strip + angular tactical frame.
                for i in 0..<7 {
                    let x = 2 + CGFloat(i) * (w - 4) / 7
                    fill(CGRect(x: x, y: 2, width: (w - 4) / 7 - 1, height: 4), i == 3 ? accent : muted)
                }
                fill(CGRect(x: 2, y: 8, width: w - 4, height: h - 16), surface)
                line(CGPoint(x: 2, y: h - 6), CGPoint(x: w - 2, y: h - 6), accent, 2)
            case .liquidGlass:
                // Frosted floating capsule dock with specular rim.
                fill(CGRect(x: 6, y: 3, width: w - 12, height: h - 13), surface, 9)
                fill(CGRect(x: 10, y: h - 8, width: w - 20, height: 5), accent, 3)
            case .m3Expressive:
                // Bold pill indicators over an expressive surface.
                fill(CGRect(x: 2, y: 3, width: w * 0.45, height: 5), accent, 3)
                fill(CGRect(x: w * 0.52, y: 3, width: w * 0.2, height: 5), muted, 3)
                fill(CGRect(x: w * 0.77, y: 3, width: w * 0.2, height: 5), muted, 3)
                fill(CGRect(x: 2, y: 10, width: w - 4, height: h - 18), surface, 6)
            }
        }
    }
}

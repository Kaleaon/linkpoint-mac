import SwiftUI

// MARK: - Design pack shells (mirror cycle 353, Android a60b1d1c)
//
// The macOS translation of Android's `DesignPackShells.kt`
// (NEW file, +991/−0, 991 lines at `a60b1d1c` —
// "feat(viewer): add new UI layout packs and movement
// preferences", v2.0.0.106) plus the `Root.kt` 4-shell
// dispatch (+340/−41) and the CRT riders — the fifth and
// LAST bounded piece of the §1c remainder (R1 cycle 349,
// R2 cycle 350, R3 cycle 351, R4 cycle 352).
//
// What lands here:
// - `MacCrtScanlineOverlay` — the ONE canonical overlay
//   (MOVED here from `MacAppearancePicker.swift`, D-C353-2).
// - `MacPipBoyConsoleShell`, `MacStargateCommandShell`,
//   `MacLiquidGlassShell`, `MacM3ExpressiveShell` — the four
//   shells, faithful to the Android geometry (all dp → pt,
//   same numbers).
// - `MacDesignPackShellView` — the `Root.kt` dispatch:
//   `switch` on `layout.navChrome`, the four new packs get
//   their shell, the other eight chromes pass content
//   through unchanged (their shells were never ported).
// - `MacDesignPackTab` — Android's six-tab model
//   (CHAT / PEOPLE / RADAR / MAP / WORLD / MORE).
//
// UNMOUNTED this cycle (D-C353-11): no shell mounts a live
// surface yet — the mount needs the tab→panel mapping
// decision (Android's six tabs vs the macOS docked panels)
// plus the title / subtitle / balance feeds and the
// presence adapter for the Account Hub popover. The
// Radar (D-C351-11) and More-hub (D-C352-11) mounts are
// still open for the same reason (their session feeds do
// not exist yet); this leg mounts nothing live.
//
// macOS parameters throughout (DIFFERENT PARAMETERS RULE):
// mouse + keyboard input, multi-window resizable desktop
// UI, menu bar, no touch, no haptics, no Compose, no
// testTags (accessibility labels instead). Dp → CGFloat
// points (same numbers).
//
// Decisions (D-C353-*, full text in
// `docs/DESIGN-PACK-SHELLS-MACOS.md`):
// - D-C353-1 SURFACE-SLOT RECONCILIATION (decided):
//   `surfaceContainerLow` → `surfaceLow`,
//   `surfaceContainerHigh` → `surface2` (= `surfaceHigh`).
//   D-C350-6 is SUPERSEDED — it mapped Low → `surface2`,
//   collapsing Low and High. Proof: Android `Theme.kt`
//   :125–128 + :174–178 at `a60b1d1c` (verbatim). Fixes in
//   this cycle: `MacAppearancePicker.swift:440`,
//   `MacRadarScopeStyle.surfaceFill` (2 arms),
//   `MacMoreHub.tileSurface` (STARGATE) +
//   `sectionSurface` (4 arms). New shells use `surfaceLow`
//   for every `surfaceContainerLow` slot.
// - D-C353-2 CRT RULE (reconciled): ONE store-owned boolean,
//   default `true`, persisted per account
//   (`MacAppearanceStore.setCrtEffectsEnabled`,
//   `appearance.json`); the overlay is the single
//   definition in this file; the Pip-Boy shell draws it
//   when `crtEnabled`; the radar reads it at crosshair /
//   ring / cone (wired cycle 351); the toggle is
//   Pip-Boy-only in the Appearance pane.
// - D-C353-3 HEADER ACTIONS: `onOpenMyProfile` +
//   `onLogout` collapse into `onOpenAccountHub` (D-C345-1
//   — the standalone Log Out button is gone); the shells
//   take `onOpenBalance` / `onOpenAccountHub` /
//   `onOpenAppearance`. The presence dot follows the
//   cycle-343 macOS mapping (green / orange / red), not
//   Android's primary / tertiary / error.
// - D-C353-4 TAB MODEL: `MacDesignPackTab` mirrors
//   Android's `Tab` (same six tabs, same order, same
//   labels); icons are SF Symbols (FIRST XCODE BUILD
//   check); the mount wires selection to macOS panel
//   navigation (D-C353-11).
// - D-C353-5 NO SNACKBAR: the shells take no snack
//   parameter — notices stay on the diagnostics / notices
//   path on macOS; Android's `SnackbarHostState` has no
//   macOS counterpart.
// - D-C353-6 NO IME: there is no soft keyboard on macOS,
//   so the narrow bottom bars always show (Android gates
//   them on `!imeVisible`).
// - D-C353-7 NO SYSTEM-BARS PADDING: macOS window chrome
//   is the traffic lights + menu bar; the shells apply no
//   status / navigation padding.
// - D-C353-8 ELEVATION DROPPED: `tonalElevation` /
//   `shadowElevation` have no macOS equivalent and no
//   in-tree `.shadow` precedent; the Liquid Glass capsules
//   rely on their translucent fill + rim border.
// - D-C353-9 M3 RAIL / BAR: no AppKit `NavigationRail` /
//   `NavigationBar` — built from buttons with the pill
//   indicator (56×32, corner 16) behind the icon.
// - D-C353-10 `isWide`: the mount derives it from the
//   window width ≥ 680 pt (Android `Root.kt:302`,
//   `maxWidth >= 680.dp`); the views take it as a
//   parameter and never measure the window themselves.
// - D-C353-11 MOUNT (open): see the header note above.
// - D-C353-12 VERIFY (first Xcode build): the six SF
//   Symbol names, `UnevenRoundedRectangle` (macOS 14
//   target — available), the `LinearGradient` rim border,
//   the notch `Path`, the chevron `Canvas`.
// - D-C353-13 R1 NOT CONSUMED: zero `SettingsThemeStyle`
//   references in this file; the `Root.kt` diff's one
//   `layout.borderWidth` read has no macOS counterpart
//   (`MacAccountHubView`'s alt row is a borderless
//   button).
// - D-C353-14 R2 CONSUMED (CRT store + the overlay move),
//   R3 / R4 NOT consumed by the shells (zero references);
//   R4's SettingsScreen CRT args ride the same store
//   (verified-already, cycle 352).
// - D-C353-15 ACCOUNT HUB VERIFIED-ALREADY: the `Root.kt`
//   `HeaderActionIcons` rework was ported in cycle 345
//   (`MacAccountHubView`, from `Root.kt` blob `18fa163`
//   at `a60b1d1c`); its Teleport History section stays
//   honestly omitted (D-C345-6 — the adapter is not
//   instantiated at app level and there is no
//   teleport-execution verb yet); the History menu
//   (⌘[ / ⌘]) stays the Back/Forward surface.
//
// FORWARD/BACK: this leg changes NO forward/back behaviour
// on macOS. The `Root.kt` diff only MOVES the teleport
// Back/Forward buttons (same calls, same testTags) from
// the header into the Account Hub sheet — no movement
// dispatch is touched anywhere in R5 (`setMovement` /
// joystick: zero hits in `DesignPackShells.kt` +
// `Root.diff`). There is no live forward/back path on
// macOS today (no viewport, no dispatch loop), and none
// is added. When the world view lands, forward/back will
// MOVE via the cycle-346 dispatch adapter.
//
// STALE STICK: this leg adds no joystick state and no
// style-change call site. The cycle-347 pad model
// (`MacWorldMovementPadModel`) already resets joystick
// state to NEUTRAL on EVERY movement-style change from any
// path; a layout-pack change is not a movement-style
// change and does not alter the stick's meaning, so no new
// reset call site is needed here.
//
// V-910.1 (cycle 348): the LCARS chat-bar inputShape is
// 20/10/20/10 and the feed shape is 16/8/8/8 — those live
// in `MacNavChromeGeometry.swift`, NOT in this file, and
// this leg touches neither.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): the six SF Symbol
// names in `MacDesignPackTab`; `UnevenRoundedRectangle`
// (macOS 14 target); the `LinearGradient` rim border on
// the Liquid Glass capsules; the notch `Path` geometry;
// the chevron `Canvas` path. No test target exists —
// established precedent, no Swift test file.

// MARK: - Tab model

/// Android `Tab` (`Root.kt:62–69` at `a60b1d1c`): the six
/// shell tabs, same order, same labels. The icon is the
/// macOS translation of Android's `Icons.*`: an SF Symbol
/// name (FIRST XCODE BUILD — symbol names are unchecked
/// on this VM). The mount wires `onSelectTab` to macOS
/// panel navigation (D-C353-11) — the tabs are a value
/// model here, not a live navigation yet.
enum MacDesignPackTab: String, CaseIterable {
    case chat = "CHAT"
    case people = "PEOPLE"
    case radar = "RADAR"
    case map = "MAP"
    case world = "WORLD"
    case more = "MORE"

    var label: String {
        switch self {
        case .chat: return "Chat"
        case .people: return "People"
        case .radar: return "Radar"
        case .map: return "Map"
        case .world: return "World"
        case .more: return "More"
        }
    }

    var sfSymbol: String {
        switch self {
        case .chat: return "message.fill"
        case .people: return "person.2.fill"
        case .radar: return "radar"
        case .map: return "map.fill"
        case .world: return "globe"
        case .more: return "ellipsis.circle.fill"
        }
    }
}

// MARK: - CRT scanline overlay (canonical definition)

/// The scanline + phosphor-glow + vignette overlay — MOVED
/// here from `MacAppearancePicker.swift` (D-C353-2); this
/// is now the single definition, used by the Pip-Boy shell
/// and by the Appearance live preview card. Numbers verbatim
/// from Android's `CrtScanlineOverlay`
/// (`DesignPackShells.kt:45–99` at `a60b1d1c`): 3pt line
/// step, 1pt stroke; dark packs draw black lines at 0.14
/// alpha, light packs primary at 0.045; the phosphor glow
/// is a radial gradient (stops 0.0 / 0.68 / 1.0, centre
/// (0.5w, 0.45h), radius 0.78× the larger side) from
/// primary at 0.03 (light) / 0.045 (dark) to the vignette
/// edge (onSurface 0.06 light / black 0.22 dark).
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

// MARK: - Shared shell style

/// Pure geometry for the four shells — every number from
/// `DesignPackShells.kt` at `a60b1d1c`, dp → pt unchanged.
enum MacDesignPackShellStyle {
    /// Wide rail widths: Pip-Boy 118, Stargate 96,
    /// Liquid Glass 84 (`DesignPackShells.kt:129, :404,
    /// :676`); M3 uses the 80pt rail (D-C353-9).
    static let pipBoyRailWidth: CGFloat = 118
    static let stargateRailWidth: CGFloat = 96
    static let liquidGlassRailWidth: CGFloat = 84
    static let m3RailWidth: CGFloat = 80
    /// Wide-mode threshold — the mount derives `isWide`
    /// from the window width ≥ 680pt (D-C353-10).
    static let wideWidthThresholdPt: CGFloat = 680
    /// Tab row minimum heights: Pip-Boy 48, Stargate 52,
    /// Liquid Glass pill 52, M3 indicator 32
    /// (`DesignPackShells.kt:148, :425, :695, :886`).
    static let pipBoyTabMinHeight: CGFloat = 48
    static let stargateTabMinHeight: CGFloat = 52
    static let liquidGlassTabMinHeight: CGFloat = 52
    /// M3 pill indicator behind the icon (56×32, corner
    /// 16 — the `NavigationRailItem` / `NavigationBarItem`
    /// indicator, D-C353-9).
    static let m3IndicatorWidth: CGFloat = 56
    static let m3IndicatorHeight: CGFloat = 32
    static let m3IndicatorCorner: CGFloat = 16
    /// Stargate chevron strip: 7 chevrons, 6pt gaps, 4pt
    /// tip (at most 25% of the segment width),
    /// 10pt strip height (`DesignPackShells.kt:600–634`).
    static let chevronCount = 7
    static let chevronGap: CGFloat = 6
    static let chevronTip: CGFloat = 4
    static let chevronStripHeight: CGFloat = 10
    /// Liquid Glass capsule corners: rail 28, top bar 24,
    /// dock 28, rail pill 20, dock pill 22
    /// (`DesignPackShells.kt:675, :741, :788, :695, :802`).
    static let liquidRailCorner: CGFloat = 28
    static let liquidTopCorner: CGFloat = 24
    static let liquidDockCorner: CGFloat = 28
    static let liquidRailPillCorner: CGFloat = 20
    static let liquidDockPillCorner: CGFloat = 22
    /// M3 content top corners, 24pt
    /// (`DesignPackShells.kt:963`).
    static let m3ContentTopCorner: CGFloat = 24
    /// Pip-Boy notch: 4pt notch top, 1.5pt stroke
    /// (`DesignPackShells.kt:262–284`).
    static let pipBoyNotchTop: CGFloat = 4
    static let pipBoyStroke: CGFloat = 1.5
    /// Presence dot on the account button: 9pt with a
    /// 1.5pt ring (`Root.kt:674–679`).
    static let accountDotSize: CGFloat = 9
    static let accountDotRing: CGFloat = 1.5
}

// MARK: - Header actions

/// The shells' shared header row — Android
/// `HeaderActionIcons` (`Root.kt:598`, now `internal`),
/// translated: the balance pill, the Theme & Layout
/// button, and the avatar + presence-dot button that
/// opens the Account Hub. My Profile + Log Out live
/// inside the hub (D-C353-3), so the shells take
/// `onOpenAccountHub` instead of the two separate
/// callbacks. The dot colour follows the cycle-343 macOS
/// mapping (green / orange / red).
struct MacDesignPackHeaderActions: View {
    let theme: MacResolvedTheme
    let balance: String
    let presenceStatus: MacPresenceStatus
    let onOpenBalance: () -> Void
    let onOpenAccountHub: () -> Void
    let onOpenAppearance: () -> Void

    /// The presence dot colour — the cycle-343 macOS
    /// mapping (`MacAccountHubView.dotColor`): online
    /// green, away orange, busy red.
    static func dotColor(for status: MacPresenceStatus) -> Color {
        switch status {
        case .online: return .green
        case .away: return .orange
        case .busy: return .red
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            // Anchor 1: compact L$ balance pill
            // (`Root.kt:617–637` — `primaryContainer` at
            // 0.55 alpha, extra-large shape).
            Button(action: onOpenBalance) {
                Text(balance)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color(macRGB: theme.ink))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(macRGB: theme.primaryContainer).opacity(0.55))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Balance: \(balance)")
            // Anchor 2: Theme & Layout selector.
            Button(action: onOpenAppearance) {
                Image(systemName: "paintpalette")
                    .font(.system(size: 18))
                    .foregroundStyle(Color(macRGB: theme.ink))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Theme and layout")
            // Anchor 3: avatar + presence-dot button opening
            // the Account Hub (`Root.kt:658–671`).
            Button(action: onOpenAccountHub) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color(macRGB: theme.ink))
                    Circle()
                        .fill(Self.dotColor(for: presenceStatus))
                        .frame(
                            width: MacDesignPackShellStyle.accountDotSize,
                            height: MacDesignPackShellStyle.accountDotSize
                        )
                        .overlay(
                            Circle().stroke(
                                Color(macRGB: theme.surface),
                                lineWidth: MacDesignPackShellStyle.accountDotRing
                            )
                        )
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Account menu (\(presenceStatus.label))")
        }
    }
}

// MARK: - 9. Pip-Boy console shell

/// Android `PipBoyConsoleShell`
/// (`DesignPackShells.kt:100–342`): authentic wrist-console
/// CRT shell with the notched top category tabs, monospace
/// bracketed headers, bottom segmented telemetry bar, and
/// the CRT scanline overlay when `crtEnabled` (D-C353-2).
/// Wide (≥ 680pt window): 118pt left rail; narrow: the
/// notched tab bar under the header. The bottom telemetry
/// bar shows whenever narrow (D-C353-6 — no IME on macOS).
/// `title` is the caller-formatted region title
/// (`layout.uppercaseHeaders` applied by the mount, Android
/// `Root.kt:185`); `balance` is "L$ …" or "L$ —" until the
/// first MoneyBalanceReply (cycle-77 rule); `presenceStatus`
/// feeds the STAT telemetry cell (Android reads
/// `host.session.presenceConfig`).
struct MacPipBoyConsoleShell<Content: View>: View {
    let theme: MacResolvedTheme
    let title: String
    let subtitle: String
    let balance: String
    let selectedTab: MacDesignPackTab
    let isWide: Bool
    let presenceStatus: MacPresenceStatus
    let crtEnabled: Bool
    let onSelectTab: (MacDesignPackTab) -> Void
    let onOpenBalance: () -> Void
    let onOpenAccountHub: () -> Void
    let onOpenAppearance: () -> Void
    let content: () -> Content

    var body: some View {
        ZStack {
            Color(macRGB: theme.background)
            HStack(spacing: 0) {
                if isWide {
                    pipBoyRail
                    Rectangle()
                        .fill(Color(macRGB: theme.primary).opacity(0.65))
                        .frame(width: MacDesignPackShellStyle.pipBoyStroke)
                }
                VStack(spacing: 0) {
                    pipBoyTopBar
                    content()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if !isWide {
                        pipBoyTelemetryBar
                    }
                }
            }
            // The CRT overlay draws last, over everything
            // (`DesignPackShells.kt:339`).
            if crtEnabled {
                MacCrtScanlineOverlay(resolved: theme)
            }
        }
    }

    /// The wide left rail — 118pt, `surface` background,
    /// "[ PIP-OS ]" header, 1.5pt divider, one 48pt tab row
    /// per tab (`DesignPackShells.kt:126–208`).
    private var pipBoyRail: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("[ PIP-OS ]")
                .font(.subheadline)
                .fontWeight(.bold)
                .foregroundStyle(Color(macRGB: theme.primary))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            Rectangle()
                .fill(Color(macRGB: theme.primary).opacity(0.7))
                .frame(height: MacDesignPackShellStyle.pipBoyStroke)
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                let active = selectedTab == tab
                Button(action: { onSelectTab(tab) }) {
                    HStack(spacing: 6) {
                        Image(systemName: tab.sfSymbol)
                            .font(.system(size: 16))
                            .foregroundStyle(
                                Color(macRGB: active ? theme.primary : theme.ink2)
                            )
                        Text(tab.label.uppercased())
                            .font(.caption)
                            .fontWeight(active ? .bold : .medium)
                            .foregroundStyle(
                                Color(macRGB: active ? theme.primary : theme.ink2)
                            )
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: MacDesignPackShellStyle.pipBoyTabMinHeight, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                active
                                    ? Color(macRGB: theme.primaryContainer).opacity(0.65)
                                    : Color.clear
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(
                                active
                                    ? Color(macRGB: theme.primary)
                                    : Color(macRGB: theme.outlineVariant).opacity(0.45),
                                lineWidth: active ? 1.5 : 0.75
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tab: \(tab.label)")
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: MacDesignPackShellStyle.pipBoyRailWidth)
        .background(Color(macRGB: theme.surface))
    }

    /// The top bar — 1.5pt phosphor bezel hairline, the
    /// bracketed title + uppercase subtitle, the header
    /// actions, then the notched tab bar (narrow) or a plain
    /// 1.5pt divider (wide)
    /// (`DesignPackShells.kt:209–323`).
    private var pipBoyTopBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(macRGB: theme.primary))
                .frame(height: MacDesignPackShellStyle.pipBoyStroke)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("[ \(title) ]")
                        .font(.headline)
                        .fontWeight(.bold)
                        .foregroundStyle(Color(macRGB: theme.primary))
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle.uppercased())
                            .font(.caption)
                            .foregroundStyle(Color(macRGB: theme.ink2))
                            .lineLimit(1)
                    }
                }
                Spacer()
                MacDesignPackHeaderActions(
                    theme: theme,
                    balance: balance,
                    presenceStatus: presenceStatus,
                    onOpenBalance: onOpenBalance,
                    onOpenAccountHub: onOpenAccountHub,
                    onOpenAppearance: onOpenAppearance
                )
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)
            .padding(.top, 4)
            .padding(.bottom, 2)
            if !isWide {
                pipBoyNotchedTabBar
            } else {
                Rectangle()
                    .fill(Color(macRGB: theme.primary).opacity(0.7))
                    .frame(height: MacDesignPackShellStyle.pipBoyStroke)
            }
        }
        .background(Color(macRGB: theme.surface))
    }

    /// The signature notched top category tab bar (narrow):
    /// a horizontally scrolling row; the active tab fills
    /// its opening into the console screen from 4pt down,
    /// with 1.5pt left / top / right rising notch borders
    /// (`DesignPackShells.kt:243–307`).
    private var pipBoyNotchedTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                    let active = selectedTab == tab
                    Button(action: { onSelectTab(tab) }) {
                        Text(tab.label.uppercased())
                            .font(.subheadline)
                            .fontWeight(active ? .bold : .medium)
                            .tracking(1.1)
                            .foregroundStyle(
                                Color(macRGB: active ? theme.primary : theme.ink2)
                            )
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .frame(minWidth: 56, minHeight: MacDesignPackShellStyle.pipBoyTabMinHeight)
                            .background(
                                MacPipBoyNotchedTabBackground(
                                    active: active,
                                    borderColor: Color(macRGB: theme.primary),
                                    fillColor: Color(macRGB: theme.background)
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tab: \(tab.label)")
                }
            }
            .padding(.horizontal, 6)
        }
    }

    /// The bottom segmented telemetry bar (narrow):
    /// `surface` bar, 1.5pt divider, TAB / BAL / STAT cells
    /// (`DesignPackShells.kt:324–341`).
    private var pipBoyTelemetryBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(macRGB: theme.primary).opacity(0.8))
                .frame(height: MacDesignPackShellStyle.pipBoyStroke)
            HStack(spacing: 6) {
                MacPipBoyTelemetryCell(
                    theme: theme, label: "TAB", value: selectedTab.label.uppercased()
                )
                MacPipBoyTelemetryCell(theme: theme, label: "BAL", value: balance)
                MacPipBoyTelemetryCell(
                    theme: theme, label: "STAT", value: presenceStatus.shortLabel.uppercased()
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(Color(macRGB: theme.surface))
    }
}

/// One telemetry cell — `primaryContainer` at 0.28 alpha,
/// 2pt corners, 1pt `primary` at 0.45 alpha border
/// (`DesignPackShells.kt:344–378`).
private struct MacPipBoyTelemetryCell: View {
    let theme: MacResolvedTheme
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(Color(macRGB: theme.ink2))
                .lineLimit(1)
            Spacer()
            Text(value)
                .font(.caption)
                .fontWeight(.bold)
                .foregroundStyle(Color(macRGB: theme.primary))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(macRGB: theme.primaryContainer).opacity(0.28))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 2)
                .stroke(Color(macRGB: theme.primary).opacity(0.45), lineWidth: 1)
        )
    }
}

/// The notched tab background — Android's `drawBehind`
/// notch (`DesignPackShells.kt:262–284`), drawn with two
/// `Path`s: the active tab fills its opening into the
/// console screen from 4pt down, with 1.5pt left / top /
/// right rising notch borders. Inactive tabs draw nothing.
private struct MacPipBoyNotchedTabBackground: View {
    let active: Bool
    let borderColor: Color
    let fillColor: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let s = MacDesignPackShellStyle.pipBoyStroke
            let topY = MacDesignPackShellStyle.pipBoyNotchTop
            ZStack {
                if active {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: topY))
                        p.addLine(to: CGPoint(x: w, y: topY))
                        p.addLine(to: CGPoint(x: w, y: h))
                        p.addLine(to: CGPoint(x: 0, y: h))
                        p.closeSubpath()
                    }
                    .fill(fillColor)
                    Path { p in
                        p.move(to: CGPoint(x: s / 2, y: h))
                        p.addLine(to: CGPoint(x: s / 2, y: topY))
                        p.move(to: CGPoint(x: 0, y: topY))
                        p.addLine(to: CGPoint(x: w, y: topY))
                        p.move(to: CGPoint(x: w - s / 2, y: topY))
                        p.addLine(to: CGPoint(x: w - s / 2, y: h))
                    }
                    .stroke(borderColor, lineWidth: s)
                }
            }
        }
    }
}

// MARK: - 10. Stargate Command shell

/// Android `StargateCommandShell`
/// (`DesignPackShells.kt:380–598`): angular tactical shell
/// crowned by a 7-chevron telemetry strip with the active
/// chevron lock indicator and geometric bottom / side
/// navigation. Wide (≥ 680pt window): 96pt left rail;
/// narrow: the bottom dock. Surfaces use the reconciled
/// slot (D-C353-1): `surfaceContainerLow` →
/// `theme.surfaceLow` (rail, top bar, dock backgrounds).
/// The active chevron is `selectedTab`'s ordinal, coerced
/// to 0...6 (`DesignPackShells.kt:396`).
struct MacStargateCommandShell<Content: View>: View {
    let theme: MacResolvedTheme
    let title: String
    let subtitle: String
    let balance: String
    let selectedTab: MacDesignPackTab
    let isWide: Bool
    let presenceStatus: MacPresenceStatus
    let onSelectTab: (MacDesignPackTab) -> Void
    let onOpenBalance: () -> Void
    let onOpenAccountHub: () -> Void
    let onOpenAppearance: () -> Void
    let content: () -> Content

    /// The active chevron index — the selected tab's
    /// ordinal, coerced to 0...6.
    var activeChevronIndex: Int {
        let ordinal = MacDesignPackTab.allCases.firstIndex(of: selectedTab) ?? 0
        return min(max(ordinal, 0), 6)
    }

    var body: some View {
        HStack(spacing: 0) {
            if isWide {
                stargateRail
                Rectangle()
                    .fill(Color(macRGB: theme.primary).opacity(0.45))
                    .frame(width: 1.25)
            }
            VStack(spacing: 0) {
                stargateTopBar
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !isWide {
                    stargateDock
                }
            }
        }
        .background(Color(macRGB: theme.background))
    }

    /// The wide left rail — 96pt, `surfaceLow` background,
    /// "SGC" header, 4pt-corner tab surfaces, 52pt minimum
    /// (`DesignPackShells.kt:404–459`).
    private var stargateRail: some View {
        VStack(spacing: 6) {
            Text("SGC")
                .font(.headline)
                .fontWeight(.bold)
                .tracking(2)
                .foregroundStyle(Color(macRGB: theme.primary))
            Rectangle()
                .fill(Color(macRGB: theme.primary).opacity(0.55))
                .frame(height: 1)
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                let active = selectedTab == tab
                Button(action: { onSelectTab(tab) }) {
                    VStack(spacing: 2) {
                        Image(systemName: tab.sfSymbol)
                            .font(.system(size: 18))
                            .foregroundStyle(
                                Color(macRGB: active ? theme.primary : theme.ink2)
                            )
                        Text(tab.label.uppercased())
                            .font(.caption)
                            .fontWeight(active ? .bold : .medium)
                            .foregroundStyle(
                                Color(macRGB: active ? theme.primary : theme.ink2)
                            )
                            .lineLimit(1)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: MacDesignPackShellStyle.stargateTabMinHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(
                                active
                                    ? Color(macRGB: theme.primaryContainer).opacity(0.72)
                                    : Color(macRGB: theme.surface)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(
                                active
                                    ? Color(macRGB: theme.primary)
                                    : Color(macRGB: theme.outlineVariant).opacity(0.6),
                                lineWidth: active ? 1.5 : 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tab: \(tab.label)")
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: MacDesignPackShellStyle.stargateRailWidth)
        .background(Color(macRGB: theme.surfaceLow))
    }

    /// The top bar — `surfaceLow` background, the
    /// 7-chevron telemetry strip, the title + "CHEVRON N ·
    /// subtitle" row, the 1.25pt divider
    /// (`DesignPackShells.kt:461–519`).
    private var stargateTopBar: some View {
        VStack(spacing: 0) {
            MacStargateChevronStrip(
                theme: theme,
                activeChevron: activeChevronIndex
            )
            .frame(height: MacDesignPackShellStyle.chevronStripHeight)
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .fontWeight(.bold)
                        .tracking(1.4)
                        .foregroundStyle(Color(macRGB: theme.primary))
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text("CHEVRON \(activeChevronIndex + 1) · \(subtitle.uppercased())")
                            .font(.caption)
                            .foregroundStyle(Color(macRGB: theme.ink2))
                            .lineLimit(1)
                    }
                }
                Spacer()
                MacDesignPackHeaderActions(
                    theme: theme,
                    balance: balance,
                    presenceStatus: presenceStatus,
                    onOpenBalance: onOpenBalance,
                    onOpenAccountHub: onOpenAccountHub,
                    onOpenAppearance: onOpenAppearance
                )
            }
            .padding(.leading, 12)
            .padding(.trailing, 4)
            .padding(.top, 2)
            .padding(.bottom, 6)
            Rectangle()
                .fill(Color(macRGB: theme.primary).opacity(0.55))
                .frame(height: 1.25)
        }
        .background(Color(macRGB: theme.surfaceLow))
    }

    /// The narrow bottom dock — `surfaceLow` background,
    /// 1.25pt divider, one 52pt tab box per tab with the
    /// active indicator bar (18pt wide when active, 8pt
    /// otherwise, 2.5pt tall)
    /// (`DesignPackShells.kt:520–594`).
    private var stargateDock: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(macRGB: theme.primary).opacity(0.5))
                .frame(height: 1.25)
            HStack(spacing: 4) {
                ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                    let active = selectedTab == tab
                    Button(action: { onSelectTab(tab) }) {
                        VStack(spacing: 2) {
                            Rectangle()
                                .fill(
                                    active
                                        ? Color(macRGB: theme.primary)
                                        : Color(macRGB: theme.outlineVariant).opacity(0.45)
                                )
                                .frame(width: active ? 18 : 8, height: 2.5)
                            Image(systemName: tab.sfSymbol)
                                .font(.system(size: 18))
                                .foregroundStyle(
                                    Color(macRGB: active ? theme.primary : theme.ink2)
                                )
                            Text(tab.label.uppercased())
                                .font(.system(size: 9))
                                .fontWeight(active ? .bold : .medium)
                                .foregroundStyle(
                                    Color(macRGB: active ? theme.primary : theme.ink2)
                                )
                                .lineLimit(1)
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity, minHeight: MacDesignPackShellStyle.stargateTabMinHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    active
                                        ? Color(macRGB: theme.primaryContainer).opacity(0.65)
                                        : Color.clear
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(
                                    active
                                        ? Color(macRGB: theme.primary)
                                        : Color(macRGB: theme.outlineVariant).opacity(0.4),
                                    lineWidth: active ? 1.25 : 0.75
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tab: \(tab.label)")
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .background(Color(macRGB: theme.surfaceLow))
    }
}

/// The 7-chevron telemetry strip — seven parallelogram
/// chevrons, 6pt gaps, 4pt tips (at most 25% of the
/// segment width); the locked chevron is `primary`, engaged
/// ones `secondary` at 0.7 alpha, the rest
/// `outlineVariant` at 0.45 alpha
/// (`DesignPackShells.kt:600–634`).
private struct MacStargateChevronStrip: View {
    let theme: MacResolvedTheme
    let activeChevron: Int

    var body: some View {
        Canvas { context, size in
            let count = MacDesignPackShellStyle.chevronCount
            let gap = MacDesignPackShellStyle.chevronGap
            let segWidth = max((size.width - gap * CGFloat(count - 1)) / CGFloat(count), 8)
            for i in 0..<count {
                let left = CGFloat(i) * (segWidth + gap)
                let isLocked = i == activeChevron
                let isEngaged = i < activeChevron
                let color: Color = {
                    if isLocked { return Color(macRGB: theme.primary) }
                    if isEngaged { return Color(macRGB: theme.secondary).opacity(0.7) }
                    return Color(macRGB: theme.outlineVariant).opacity(0.45)
                }()
                let tip = min(MacDesignPackShellStyle.chevronTip, segWidth * 0.25)
                var path = Path()
                path.move(to: CGPoint(x: left + tip, y: 0))
                path.addLine(to: CGPoint(x: left + segWidth - tip, y: 0))
                path.addLine(to: CGPoint(x: left + segWidth, y: size.height))
                path.addLine(to: CGPoint(x: left, y: size.height))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 11. Liquid Glass shell

/// Android `LiquidGlassShell`
/// (`DesignPackShells.kt:636–850`): luminous floating
/// frosted capsule canopy and bottom navigation island
/// with vertical specular hairline rim borders and generous
/// pill geometry. The rim is a vertical gradient from
/// `onSurface` at 0.26 alpha to `primary` at 0.18 alpha.
/// Labels are NOT uppercased here (unlike Pip-Boy and
/// Stargate). Tonal / shadow elevation is omitted
/// (D-C353-8 — no macOS equivalent, no in-tree `.shadow`
/// precedent). Wide (≥ 680pt window): 84pt floating
/// capsule rail; narrow: the floating capsule dock.
struct MacLiquidGlassShell<Content: View>: View {
    let theme: MacResolvedTheme
    let title: String
    let subtitle: String
    let balance: String
    let selectedTab: MacDesignPackTab
    let isWide: Bool
    let presenceStatus: MacPresenceStatus
    let onSelectTab: (MacDesignPackTab) -> Void
    let onOpenBalance: () -> Void
    let onOpenAccountHub: () -> Void
    let onOpenAppearance: () -> Void
    let content: () -> Content

    /// The vertical specular hairline rim border —
    /// `onSurface` at 0.26 alpha → `primary` at 0.18 alpha
    /// (`DesignPackShells.kt:652–658`).
    var glassRim: LinearGradient {
        LinearGradient(
            colors: [
                Color(macRGB: theme.ink).opacity(0.26),
                Color(macRGB: theme.primary).opacity(0.18),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            if isWide {
                liquidRail
                    .padding(.leading, 10)
                    .padding(.top, 10)
                    .padding(.bottom, 10)
            }
            VStack(spacing: 0) {
                liquidTopBar
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !isWide {
                    liquidDock
                }
            }
        }
        .background(Color(macRGB: theme.background))
    }

    /// The wide floating capsule rail — 84pt, 28pt
    /// corners, `surfaceHigh` at 0.84 alpha, 1pt glass-rim
    /// border, 20pt-corner pills, 52pt minimum
    /// (`DesignPackShells.kt:668–732`).
    private var liquidRail: some View {
        VStack(spacing: 6) {
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                let active = selectedTab == tab
                Button(action: { onSelectTab(tab) }) {
                    VStack(spacing: 2) {
                        Image(systemName: tab.sfSymbol)
                            .font(.system(size: 20))
                            .foregroundStyle(
                                Color(macRGB: active ? theme.onPrimaryContainer : theme.ink2)
                            )
                        Text(tab.label)
                            .font(.caption)
                            .fontWeight(active ? .semibold : .regular)
                            .foregroundStyle(
                                Color(macRGB: active ? theme.onPrimaryContainer : theme.ink2)
                            )
                            .lineLimit(1)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: MacDesignPackShellStyle.liquidGlassTabMinHeight)
                    .background(
                        RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidRailPillCorner)
                            .fill(
                                active
                                    ? Color(macRGB: theme.primaryContainer).opacity(0.85)
                                    : Color.clear
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tab: \(tab.label)")
            }
            Spacer()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .frame(width: MacDesignPackShellStyle.liquidGlassRailWidth)
        .background(
            RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidRailCorner)
                .fill(Color(macRGB: theme.surfaceHigh).opacity(0.84))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidRailCorner)
                .stroke(glassRim, lineWidth: 1)
        )
    }

    /// The floating capsule top bar — 24pt corners,
    /// `surfaceHigh` at 0.86 alpha, 1pt glass-rim border
    /// (`DesignPackShells.kt:734–781`).
    private var liquidTopBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color(macRGB: theme.ink))
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color(macRGB: theme.ink2))
                        .lineLimit(1)
                }
            }
            Spacer()
            MacDesignPackHeaderActions(
                theme: theme,
                balance: balance,
                presenceStatus: presenceStatus,
                onOpenBalance: onOpenBalance,
                onOpenAccountHub: onOpenAccountHub,
                onOpenAppearance: onOpenAppearance
            )
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .background(
            RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidTopCorner)
                .fill(Color(macRGB: theme.surfaceHigh).opacity(0.86))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidTopCorner)
                .stroke(glassRim, lineWidth: 1)
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    /// The floating capsule bottom dock (narrow) — 28pt
    /// corners, `surfaceHigh` at 0.88 alpha, 1pt glass-rim
    /// border, 22pt-corner pills, 48pt minimum, 10pt labels
    /// (`DesignPackShells.kt:783–845`).
    private var liquidDock: some View {
        HStack(spacing: 2) {
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                let active = selectedTab == tab
                Button(action: { onSelectTab(tab) }) {
                    VStack(spacing: 2) {
                        Image(systemName: tab.sfSymbol)
                            .font(.system(size: 19))
                            .foregroundStyle(
                                Color(macRGB: active ? theme.onPrimaryContainer : theme.ink2)
                            )
                        Text(tab.label)
                            .font(.system(size: 10))
                            .fontWeight(active ? .semibold : .regular)
                            .foregroundStyle(
                                Color(macRGB: active ? theme.onPrimaryContainer : theme.ink2)
                            )
                            .lineLimit(1)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidDockPillCorner)
                            .fill(
                                active
                                    ? Color(macRGB: theme.primaryContainer).opacity(0.85)
                                    : Color.clear
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tab: \(tab.label)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidDockCorner)
                .fill(Color(macRGB: theme.surfaceHigh).opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MacDesignPackShellStyle.liquidDockCorner)
                .stroke(glassRim, lineWidth: 1)
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

// MARK: - 12. Material 3 Expressive shell

/// Android `M3ExpressiveShell`
/// (`DesignPackShells.kt:852–991`): bold tactile M3
/// NavigationBar / Rail with oversized pill active
/// indicators, expressive typography, and sculpted tonal
/// surface contrast. Surfaces use the reconciled slot
/// (D-C353-1): root and top bar `surfaceLow`, rail
/// `surface` (= `surfaceContainer`), bottom bar
/// `surfaceHigh`, content `background` in a 24pt
/// top-cornered surface. The rail / bar are built from
/// buttons with the 56×32 pill indicator (D-C353-9 — no
/// AppKit `NavigationRail` / `NavigationBar`).
struct MacM3ExpressiveShell<Content: View>: View {
    let theme: MacResolvedTheme
    let title: String
    let subtitle: String
    let balance: String
    let selectedTab: MacDesignPackTab
    let isWide: Bool
    let presenceStatus: MacPresenceStatus
    let onSelectTab: (MacDesignPackTab) -> Void
    let onOpenBalance: () -> Void
    let onOpenAccountHub: () -> Void
    let onOpenAppearance: () -> Void
    let content: () -> Content

    var body: some View {
        HStack(spacing: 0) {
            if isWide {
                m3Rail
            }
            VStack(spacing: 0) {
                m3TopBar
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(macRGB: theme.background))
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: MacDesignPackShellStyle.m3ContentTopCorner,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: MacDesignPackShellStyle.m3ContentTopCorner
                        )
                    )
                if !isWide {
                    m3BottomBar
                }
            }
        }
        .background(Color(macRGB: theme.surfaceLow))
    }

    /// One M3 tab item — the icon in the 56×32 pill
    /// indicator (`primaryContainer` when selected) with
    /// the label below; selected icon `onPrimaryContainer`,
    /// selected text `primary`, unselected both
    /// `onSurfaceVariant` (`DesignPackShells.kt:886–912,
    /// :949–980`).
    private func m3TabItem(_ tab: MacDesignPackTab) -> some View {
        let active = selectedTab == tab
        return Button(action: { onSelectTab(tab) }) {
            VStack(spacing: 4) {
                Image(systemName: tab.sfSymbol)
                    .font(.system(size: 20))
                    .foregroundStyle(
                        Color(macRGB: active ? theme.onPrimaryContainer : theme.ink2)
                    )
                    .frame(
                        width: MacDesignPackShellStyle.m3IndicatorWidth,
                        height: MacDesignPackShellStyle.m3IndicatorHeight
                    )
                    .background(
                        RoundedRectangle(cornerRadius: MacDesignPackShellStyle.m3IndicatorCorner)
                            .fill(
                                active
                                    ? Color(macRGB: theme.primaryContainer)
                                    : Color.clear
                            )
                    )
                Text(tab.label)
                    .font(.caption)
                    .fontWeight(active ? .bold : .medium)
                    .foregroundStyle(
                        Color(macRGB: active ? theme.primary : theme.ink2)
                    )
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tab: \(tab.label)")
    }

    /// The wide navigation rail — `surface` background
    /// (`DesignPackShells.kt:876–915`).
    private var m3Rail: some View {
        VStack(spacing: 12) {
            Spacer()
                .frame(height: 8)
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                m3TabItem(tab)
            }
            Spacer()
        }
        .frame(width: MacDesignPackShellStyle.m3RailWidth)
        .background(Color(macRGB: theme.surface))
    }

    /// The top app bar — `surfaceLow` background,
    /// `titleLarge` bold title, `labelSmall` `primary`
    /// semibold subtitle (`DesignPackShells.kt:918–943`).
    private var m3TopBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundStyle(Color(macRGB: theme.ink))
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color(macRGB: theme.primary))
                        .lineLimit(1)
                }
            }
            Spacer()
            MacDesignPackHeaderActions(
                theme: theme,
                balance: balance,
                presenceStatus: presenceStatus,
                onOpenBalance: onOpenBalance,
                onOpenAccountHub: onOpenAccountHub,
                onOpenAppearance: onOpenAppearance
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(macRGB: theme.surfaceLow))
    }

    /// The narrow bottom navigation bar — `surfaceHigh`
    /// background (`DesignPackShells.kt:945–987`).
    private var m3BottomBar: some View {
        HStack(spacing: 0) {
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                m3TabItem(tab)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .background(Color(macRGB: theme.surfaceHigh))
    }
}

// MARK: - Root dispatch

/// The `Root.kt` 4-shell dispatch (`Root.kt:443–510` at
/// `a60b1d1c`): `switch` on `layout.navChrome` — the four
/// new packs get their shell, the other eight chromes pass
/// `content` through unchanged (their shells were never
/// ported; the dispatch grows an arm when one lands).
/// `isWide` comes from the mount (window width ≥ 680pt,
/// D-C353-10); `title` is the caller-formatted region
/// title; `crtEnabled` is the store-owned CRT preference
/// (D-C353-2), read by the Pip-Boy shell only.
struct MacDesignPackShellView<Content: View>: View {
    let layout: MacLayoutPack
    let theme: MacResolvedTheme
    let title: String
    let subtitle: String
    let balance: String
    let selectedTab: MacDesignPackTab
    let isWide: Bool
    let presenceStatus: MacPresenceStatus
    let crtEnabled: Bool
    let onSelectTab: (MacDesignPackTab) -> Void
    let onOpenBalance: () -> Void
    let onOpenAccountHub: () -> Void
    let onOpenAppearance: () -> Void
    let content: () -> Content

    var body: some View {
        Group {
            switch layout.navChrome {
            case .pipBoy:
                MacPipBoyConsoleShell(
                    theme: theme,
                    title: title,
                    subtitle: subtitle,
                    balance: balance,
                    selectedTab: selectedTab,
                    isWide: isWide,
                    presenceStatus: presenceStatus,
                    crtEnabled: crtEnabled,
                    onSelectTab: onSelectTab,
                    onOpenBalance: onOpenBalance,
                    onOpenAccountHub: onOpenAccountHub,
                    onOpenAppearance: onOpenAppearance,
                    content: content
                )
            case .stargateCommand:
                MacStargateCommandShell(
                    theme: theme,
                    title: title,
                    subtitle: subtitle,
                    balance: balance,
                    selectedTab: selectedTab,
                    isWide: isWide,
                    presenceStatus: presenceStatus,
                    onSelectTab: onSelectTab,
                    onOpenBalance: onOpenBalance,
                    onOpenAccountHub: onOpenAccountHub,
                    onOpenAppearance: onOpenAppearance,
                    content: content
                )
            case .liquidGlass:
                MacLiquidGlassShell(
                    theme: theme,
                    title: title,
                    subtitle: subtitle,
                    balance: balance,
                    selectedTab: selectedTab,
                    isWide: isWide,
                    presenceStatus: presenceStatus,
                    onSelectTab: onSelectTab,
                    onOpenBalance: onOpenBalance,
                    onOpenAccountHub: onOpenAccountHub,
                    onOpenAppearance: onOpenAppearance,
                    content: content
                )
            case .m3Expressive:
                MacM3ExpressiveShell(
                    theme: theme,
                    title: title,
                    subtitle: subtitle,
                    balance: balance,
                    selectedTab: selectedTab,
                    isWide: isWide,
                    presenceStatus: presenceStatus,
                    onSelectTab: onSelectTab,
                    onOpenBalance: onOpenBalance,
                    onOpenAccountHub: onOpenAccountHub,
                    onOpenAppearance: onOpenAppearance,
                    content: content
                )
            default:
                content()
            }
        }
    }
}

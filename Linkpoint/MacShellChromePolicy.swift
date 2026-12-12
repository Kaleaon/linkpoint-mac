import Foundation

// Mirror cycle 468 (macOS) — Android PR #122 ShellChromeState /
// shell slots / single-skeleton ThemedToolPanel extraction,
// translated to desktop SwiftUI parameters.
//
// Android source (read exactly via PAT at HEAD form): PR #122
// feature 6e7104717337a0f3e78217bec73da70e23eae13c, merge
// 34ca9f657e12c16ea4b6c12e98e3ae0d9ef0a3cf, 9 files
// +2249/-2702 "Extract shared ShellChromeState, shell slots,
// and single-skeleton ThemedToolPanel" (Root.kt,
// DesignPackShells.kt, ClassicAppShells.kt,
// ThemedToolChrome.kt, ThemedToolPanelStyleTest.kt + 4
// source-contract test updates; behaviour-preserving, 483
// Android unit tests passed per PR). This is a refactor, not
// new behaviour: what mirrors is the extracted contract —
// one immutable shell state dispatched to all 17 NavChrome
// shells, shared scaffold/header/nav-tab slots, and one
// token-driven panel skeleton (PanelChromeStyle) — so the
// macOS shells stop re-deriving it per pack.
//
// Translation rule: Compose never copies. No Scaffold, no
// SnackbarHost, no IME/bottom-bar hiding, no 48dp touch
// targets as a touch rule, no movableContentOf. Desktop
// parameters instead: mouse + keyboard (pointer targets,
// keyboard shortcuts / menu-bar commands for the same five
// actions), multi-window resizable (isWide is a per-window
// width class, each window owns its ShellChromeState),
// menu bar (balance/profile/appearance/logout are also
// menu commands), macOS sandbox/file conventions untouched.
// iOS touch shell is a different target — nothing here is
// shared with it by copy. Existing macOS definitions are
// credited, not redone: MacNavChrome (17 cases),
// MacLayoutPack/MacLayoutPacks.all (17), MacDesignPackTab
// (6 tabs) in MacLayoutPacks.swift / MacDesignPackShells.swift.
// No Xcode here — UNVERIFIED-ON-APPLE.

// MARK: - ShellChromeState (Root.kt:76)

/// The five shell actions Android bundles as callbacks in
/// ShellChromeState (onSelectTab, onOpenBalance,
/// onOpenMyProfile, onOpenAppearance, onLogout). On macOS
/// they are intents: the window/menu-bar layer routes them,
/// which keeps the state value Equatable and testable.
enum MacShellChromeAction468: Equatable {
    case selectTab(MacDesignPackTab)
    case openBalance
    case openMyProfile
    case openAppearance
    case logout
}

/// Header trailing actions in Android HeaderActionIcons
/// order: balance pill, notification bell (host-only),
/// appearance, account hub (profile/presence/logout inside).
/// macOS: same order in the toolbar; logout additionally
/// lives in the app menu, appearance in Settings (Cmd-,).
enum MacShellHeaderAction468: Equatable, CaseIterable {
    case balancePill
    case notificationBell
    case appearance
    case accountHub
}

/// Immutable per-window shell state — the macOS form of
/// `@Immutable ShellChromeState(title, subtitle, balance,
/// selectedTab, isWide, snack, host, callbacks)`. snack/host
/// are not values: transient messages and the session host
/// stay owned by the window controller (see scaffold rules).
struct MacShellChromeState468: Equatable {
    var title: String
    var subtitle: String
    var balance: String
    var selectedTab: MacDesignPackTab
    var isWide: Bool

    /// Android wide breakpoint: maxWidth >= 680dp. On macOS
    /// the same 680pt threshold classifies a resizable
    /// window; each window classifies independently.
    static let wideBreakpoint: CGFloat = 680

    static func isWide(windowWidth: CGFloat) -> Bool {
        windowWidth >= wideBreakpoint
    }

    /// Header subtitle rule (ShellHeaderRow default):
    /// blank subtitle renders nothing.
    var headerSubtitle: String? {
        subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty ? nil : subtitle
    }
}

// MARK: - Shell dispatch (Root.kt:434-450)

/// The 17 shells, one per MacNavChrome, in Android dispatch
/// order. Every shell receives the same (state, content)
/// pair — that uniformity is the PR #122 contract.
enum MacShellKind468: Equatable, CaseIterable {
    case lcarsSplitFrame
    case metroPivot
    case ruleAndRail
    case terminalWireframe
    case pressEditorial
    case polishedGlass
    case orbitalHud
    case compactDock
    case pipBoyConsole
    case stargateCommand
    case liquidGlass
    case m3Expressive
    case winampClassic
    case win95Classic
    case frutigerAero
    case pspXmb
    case macAqua

    var navChrome: MacNavChrome {
        switch self {
        case .lcarsSplitFrame: return .lcarsSplitFrame
        case .metroPivot: return .topPivot
        case .ruleAndRail: return .leftRail
        case .terminalWireframe: return .bottomTerminal
        case .pressEditorial: return .bottomEditorial
        case .polishedGlass: return .bottomDock
        case .orbitalHud: return .orbitalHud
        case .compactDock: return .compactDock
        case .pipBoyConsole: return .pipBoy
        case .stargateCommand: return .stargateCommand
        case .liquidGlass: return .liquidGlass
        case .m3Expressive: return .m3Expressive
        case .winampClassic: return .winampClassic
        case .win95Classic: return .win95Classic
        case .frutigerAero: return .frutigerAero
        case .pspXmb: return .pspXmb
        case .macAqua: return .macAqua
        }
    }

    static func shell(for chrome: MacNavChrome) -> MacShellKind468 {
        allCases.first { $0.navChrome == chrome } ?? .polishedGlass
    }
}

// MARK: - Shared slots (ShellScaffoldFrame / ShellHeaderRow / NavTabItem)

/// Scaffold-frame rules. Android: SnackbarHost(state.snack),
/// keyboardSafeScaffoldBody, bottomBar shown only when
/// present && (!hideBottomBarOnWide || !isWide) && !imeVisible,
/// optional in-body ErrorRecoveryBanner. macOS: no IME —
/// the keyboard term drops out; transient messages are a
/// window banner queue, error banner stays in-body optional.
struct MacShellScaffoldRules468: Equatable {
    var hideBottomBarOnWide: Bool = true
    var showErrorBannerInBody: Bool = false

    func bottomBarVisible(hasBottomBar: Bool, isWide: Bool) -> Bool {
        hasBottomBar && (!hideBottomBarOnWide || !isWide)
    }
}

/// Header-row rules: heading semantics on the title, title
/// and subtitle single-line ellipsis, leading badge slot,
/// trailing HeaderActionIcons by default.
struct MacShellHeaderRules468: Equatable {
    var titleIsHeading: Bool = true
    var titleMaxLines: Int = 1
    var subtitleMaxLines: Int = 1
    var truncatesWithEllipsis: Bool = true
}

/// Nav-tab item rules. Android pins 48dp min touch target,
/// Role.Tab, testTag nav_tab_<tab>. macOS pointer/keyboard:
/// the 48pt floor is kept as the hit-target floor (packs
/// may exceed it), selection is exposed to VoiceOver as a
/// tab, and the identifier is the accessibility identifier.
struct MacNavTabItemRules468: Equatable {
    var minWidth: CGFloat = 48
    var minHeight: CGFloat = 48

    func identifier(for tab: MacDesignPackTab) -> String {
        "nav_tab_\(tab.rawValue.lowercased())"
    }

    func isSelected(tab: MacDesignPackTab,
                    state: MacShellChromeState468) -> Bool {
        tab == state.selectedTab
    }
}

// MARK: - PanelChromeStyle tokens (ThemedToolChrome.kt:152-549)

enum MacPanelSpine468: Equatable { case none, lcarsElbow, artDecoRule }

enum MacPanelLeadingBadge468: Equatable {
    case none, orbitalDot, stargateChevron, winampBar
    case macAquaTrafficLights, m3Pill, pspDot
}

enum MacPanelDivider468: Equatable { case none, single, doubleEditorial }

enum MacPanelSubtitlePlacement468: Equatable { case inHeader, belowHeader }

enum MacPanelCloseStyle468: Equatable { case iconButton, beveledSquare }

/// Colour slots, not colours: the theme layer resolves them
/// (Android ColorScheme/LinkpointColors names kept so the
/// mapping stays auditable against panelChromeStyle).
enum MacPanelColorSlot468: Equatable {
    case black, background, surface, surfaceContainer
    case surfaceContainerLow, surfaceContainerHigh
    case surfaceContainerHighest, accent, primary, secondary
    case onSurface, onSurfaceVariant, outlineVariant, white
    case transparent, headerForeground
}

/// Header colour rule groups from panelHeaderColors:
/// accent fill / accent-tinted blend (ratio) / plain slot,
/// always WCAG AA (>= 4.5:1) foreground via
/// activeAccentForeground + ColorContrast on Android; the
/// macOS theme layer owes the same contrast floor.
enum MacPanelHeaderColorRule468: Equatable {
    case accentFill
    case blendBackgroundAccent14
    case blendHighestAccent12
    case blendLowAccent14
    case blendHighAccent10
    case plainHigh
    case plainLow
    case plainSurface
    case plainContainer
}

enum MacPanelTitleFormat468: Equatable {
    case identity, uppercase, lowercase
    case bracketedUppercase   // "[ TITLE ]" terminal/pip-boy
    case diamondUppercase     // "◆ TITLE" left rail
}

enum MacPanelSubtitleFormat468: Equatable {
    case identity, uppercase, slashes   // "// subtitle"
}

enum MacPanelTitleKind468: Equatable {
    case labelLarge, labelMedium, titleSmall, titleMedium
    case titleLarge, headlineSmallLight
}

struct MacEdge468: Equatable {
    var leading: CGFloat
    var top: CGFloat
    var trailing: CGFloat
    var bottom: CGFloat

    static func all(_ v: CGFloat) -> MacEdge468 {
        MacEdge468(leading: v, top: v, trailing: v, bottom: v)
    }
    static func hv(_ h: CGFloat, _ v: CGFloat) -> MacEdge468 {
        MacEdge468(leading: h, top: v, trailing: h, bottom: v)
    }
}

/// Resolved per-pack panel tokens — macOS form of
/// PanelChromeStyle. Corner radii are points (Android dp
/// 1:1 at the token level; Retina scaling is the renderer's).
struct MacPanelChromeStyle468: Equatable {
    var cornerTopLeading: CGFloat
    var cornerTopTrailing: CGFloat
    var cornerBottomLeading: CGFloat
    var cornerBottomTrailing: CGFloat
    var chamfer: CGFloat = 0          // stargate 8, else 0
    var containerSlot: MacPanelColorSlot468
    var containerAlpha: CGFloat
    var borderWidth: CGFloat?         // nil = no border
    var borderSlot: MacPanelColorSlot468 = .transparent
    var borderAlpha: CGFloat = 1
    var elevatedChrome: Bool
    var outerPadding: CGFloat = 0
    var topStripHeight: CGFloat = 0
    var spine: MacPanelSpine468 = .none
    var leadingBadge: MacPanelLeadingBadge468 = .none
    var headerColorRule: MacPanelHeaderColorRule468
    var headerBackgroundSlot: MacPanelColorSlot468 = .transparent
    var headerBackgroundAlpha: CGFloat = 1
    var useMacAquaPinstripeHeader: Bool = false
    var headerPadding: MacEdge468
    var headerSpacing: CGFloat = 0
    var titleKind: MacPanelTitleKind468
    var titleLetterSpacing: CGFloat = 0
    var titleBold: Bool = false
    var titleBlack: Bool = false
    var titleSemiBold: Bool = false
    var titleFormat: MacPanelTitleFormat468 = .identity
    var subtitlePlacement: MacPanelSubtitlePlacement468 = .inHeader
    var subtitleSlot: MacPanelColorSlot468 = .onSurfaceVariant
    var subtitleFormat: MacPanelSubtitleFormat468 = .identity
    var subtitleLetterSpacing: CGFloat = 0
    var subtitleSingleLine: Bool = false
    var subtitleBelowPadding: MacEdge468 = .hv(10, 4)
    var divider: MacPanelDivider468 = .single
    var dividerThickness: CGFloat = 1
    var dividerSlot: MacPanelColorSlot468 = .transparent
    var dividerAlpha: CGFloat = 1
    var closeStyle: MacPanelCloseStyle468 = .iconButton
    var closeIconSize: CGFloat?       // nil = default 24
    var bodyPadding: MacEdge468
    var bodySpacing: CGFloat

    /// Single-skeleton contract: exactly one surface and one
    /// close affordance per panel, identifier tool_panel_close,
    /// 48pt minimum hit target (beveled square face is 22pt,
    /// bevel thickness 1.5). macOS: the close button is also
    /// reachable by Cmd-W / Esc in a panel window.
    static let surfaceCount = 1
    static let closeButtonCount = 1
    static let closeIdentifier = "tool_panel_close"
    static let closeMinTarget: CGFloat = 48
    static let beveledFaceSize: CGFloat = 22
    static let beveledThickness: CGFloat = 1.5
    static let defaultCloseIconSize: CGFloat = 24

    var effectiveCloseIconSize: CGFloat {
        closeIconSize ?? Self.defaultCloseIconSize
    }

    func formatTitle(_ raw: String) -> String {
        switch titleFormat {
        case .identity: return raw
        case .uppercase: return raw.uppercased()
        case .lowercase: return raw.lowercased()
        case .bracketedUppercase: return "[ \(raw.uppercased()) ]"
        case .diamondUppercase: return "◆ \(raw.uppercased())"
        }
    }

    func formatSubtitle(_ raw: String) -> String {
        switch subtitleFormat {
        case .identity: return raw
        case .uppercase: return raw.uppercased()
        case .slashes: return "// \(raw)"
        }
    }
}

/// panelChromeStyle(pack:) — exact token table for all 17
/// packs. cornerLarge/cornerMedium come from the pack, as
/// on Android (pack.cornerLarge / pack.cornerMedium).
func macPanelChromeStyle468(pack: MacLayoutPack) -> MacPanelChromeStyle468 {
    let chrome = pack.navChrome

    // Shape (ThemedToolChrome.kt:218-234)
    var tl: CGFloat = 0, tr: CGFloat = 0, bl: CGFloat = 0, br: CGFloat = 0
    var chamfer: CGFloat = 0
    switch chrome {
    case .topPivot, .winampClassic, .win95Classic:
        break
    case .lcarsSplitFrame:
        tl = 24; tr = 10; bl = 24; br = 10
    case .bottomTerminal, .pipBoy, .bottomEditorial:
        tl = 2; tr = 2; bl = 2; br = 2
    case .leftRail:
        tl = 6; tr = 6; bl = 6; br = 6
    case .stargateCommand:
        chamfer = 8
    case .orbitalHud, .liquidGlass, .m3Expressive, .bottomDock:
        tl = pack.cornerLarge; tr = pack.cornerLarge
        bl = pack.cornerLarge; br = pack.cornerLarge
    case .frutigerAero, .macAqua:
        tl = 14; tr = 14; bl = 14; br = 14
    case .pspXmb:
        tl = 10; tr = 10; bl = 10; br = 10
    case .compactDock:
        tl = pack.cornerMedium; tr = pack.cornerMedium
        bl = pack.cornerMedium; br = pack.cornerMedium
    }

    // Container colour + alpha (kt:236-252)
    let container: (MacPanelColorSlot468, CGFloat)
    switch chrome {
    case .lcarsSplitFrame: container = (.black, 0.94)
    case .bottomTerminal, .pipBoy: container = (.background, 0.95)
    case .stargateCommand: container = (.surfaceContainerLow, 0.95)
    case .topPivot: container = (.surface, 0.97)
    case .winampClassic: container = (.surfaceContainer, 0.96)
    case .win95Classic: container = (.surfaceContainer, 0.98)
    case .frutigerAero: container = (.surfaceContainerHigh, 0.86)
    case .pspXmb: container = (.surfaceContainerLow, 0.82)
    case .macAqua: container = (.surface, 0.96)
    case .orbitalHud: container = (.surfaceContainerHigh, 0.89)
    case .liquidGlass: container = (.transparent, 1)
    case .m3Expressive: container = (.surfaceContainerHigh, 0.96)
    case .compactDock: container = (.surfaceContainer, 0.94)
    case .bottomDock: container = (.surfaceContainerHigh, 0.92)
    case .leftRail, .bottomEditorial: container = (.surfaceContainer, 0.96)
    }

    // Border (kt:254-268); nil width = no border
    var borderWidth: CGFloat? = nil
    var borderSlot: MacPanelColorSlot468 = .transparent
    var borderAlpha: CGFloat = 1
    switch chrome {
    case .bottomTerminal:
        borderWidth = 1; borderSlot = .accent; borderAlpha = 0.7
    case .pipBoy:
        borderWidth = 1.5; borderSlot = .accent; borderAlpha = 0.85
    case .stargateCommand:
        borderWidth = 1.25; borderSlot = .accent; borderAlpha = 0.65
    case .orbitalHud:
        borderWidth = 1; borderSlot = .accent; borderAlpha = 0.48
    case .liquidGlass, .lcarsSplitFrame, .topPivot,
         .winampClassic, .win95Classic:
        break
    case .frutigerAero:
        borderWidth = 1; borderSlot = .white; borderAlpha = 0.42
    case .pspXmb:
        borderWidth = 0.75; borderSlot = .primary; borderAlpha = 0.36
    case .macAqua:
        borderWidth = 1; borderSlot = .outlineVariant; borderAlpha = 0.75
    case .m3Expressive:
        borderWidth = 1; borderSlot = .outlineVariant; borderAlpha = 0.5
    case .compactDock:
        borderWidth = 0.75; borderSlot = .outlineVariant; borderAlpha = 0.65
    case .leftRail, .bottomEditorial:
        borderWidth = 1; borderSlot = .outlineVariant; borderAlpha = 1
    case .bottomDock:
        borderWidth = 1; borderSlot = .outlineVariant; borderAlpha = 0.55
    }

    // Elevated chrome (kt:270-274)
    let elevated = chrome == .bottomDock || chrome == .orbitalHud
        || chrome == .frutigerAero || chrome == .macAqua
        || chrome == .m3Expressive

    // Header colour rule (panelHeaderColors, kt:96-150)
    let headerRule: MacPanelHeaderColorRule468
    switch chrome {
    case .lcarsSplitFrame, .win95Classic: headerRule = .accentFill
    case .bottomTerminal, .pipBoy: headerRule = .blendBackgroundAccent14
    case .winampClassic: headerRule = .blendHighestAccent12
    case .stargateCommand: headerRule = .blendLowAccent14
    case .orbitalHud, .liquidGlass, .frutigerAero:
        headerRule = .blendHighAccent10
    case .m3Expressive, .macAqua: headerRule = .plainHigh
    case .pspXmb: headerRule = .plainLow
    case .topPivot: headerRule = .plainSurface
    case .bottomDock: headerRule = .plainHigh
    case .leftRail, .bottomEditorial, .compactDock:
        headerRule = .plainContainer
    }

    var s = MacPanelChromeStyle468(
        cornerTopLeading: tl, cornerTopTrailing: tr,
        cornerBottomLeading: bl, cornerBottomTrailing: br,
        chamfer: chamfer,
        containerSlot: container.0, containerAlpha: container.1,
        borderWidth: borderWidth, borderSlot: borderSlot,
        borderAlpha: borderAlpha,
        elevatedChrome: elevated,
        headerColorRule: headerRule,
        headerPadding: .hv(12, 6),
        titleKind: .titleSmall,
        closeIconSize: nil,
        bodyPadding: .all(12), bodySpacing: 8)

    // Per-pack remainder (kt:276-549)
    switch chrome {
    case .lcarsSplitFrame:
        s.spine = .lcarsElbow
        s.headerBackgroundSlot = .accent
        s.headerPadding = .hv(12, 6)
        s.titleKind = .labelLarge; s.titleLetterSpacing = 1.6
        s.titleBold = true; s.titleFormat = .uppercase
        s.subtitlePlacement = .belowHeader
        s.subtitleSlot = .secondary; s.subtitleFormat = .uppercase
        s.subtitleLetterSpacing = 1.2
        s.subtitleBelowPadding = .hv(12, 4)
        s.divider = .none
        s.closeIconSize = 18
        s.bodyPadding = .all(12); s.bodySpacing = 8
    case .bottomTerminal, .pipBoy:
        s.topStripHeight = chrome == .pipBoy ? 2 : 0
        s.headerBackgroundSlot = .accent; s.headerBackgroundAlpha = 0.14
        s.headerPadding = .hv(10, 6)
        s.titleKind = .labelLarge; s.titleLetterSpacing = 1.1
        s.titleFormat = .bracketedUppercase
        s.subtitlePlacement = .belowHeader
        s.subtitleFormat = .slashes
        s.subtitleBelowPadding = .hv(10, 4)
        s.dividerSlot = .accent; s.dividerAlpha = 0.5
        s.closeIconSize = 18
        s.bodyPadding = .all(10); s.bodySpacing = 8
    case .topPivot:
        s.topStripHeight = 4
        s.headerPadding = MacEdge468(leading: 14, top: 10, trailing: 6, bottom: 4)
        s.titleKind = .headlineSmallLight; s.titleFormat = .lowercase
        s.subtitleSlot = .accent
        s.divider = .none
        s.closeIconSize = nil
        s.bodyPadding = .hv(14, 10); s.bodySpacing = 10
    case .leftRail:
        s.spine = .artDecoRule
        s.headerPadding = MacEdge468(leading: 12, top: 8, trailing: 6, bottom: 6)
        s.titleKind = .labelLarge; s.titleLetterSpacing = 1.5
        s.titleFormat = .diamondUppercase
        s.dividerSlot = .outlineVariant
        s.closeIconSize = 18
        s.bodyPadding = .all(12); s.bodySpacing = 8
    case .bottomEditorial:
        s.headerPadding = MacEdge468(leading: 14, top: 10, trailing: 6, bottom: 6)
        s.titleKind = .titleLarge
        s.divider = .doubleEditorial
        s.closeIconSize = nil
        s.bodyPadding = .all(14); s.bodySpacing = 10
    case .orbitalHud:
        s.leadingBadge = .orbitalDot
        s.headerBackgroundSlot = .accent; s.headerBackgroundAlpha = 0.10
        s.headerPadding = MacEdge468(leading: 14, top: 10, trailing: 8, bottom: 8)
        s.headerSpacing = 8
        s.titleKind = .titleSmall; s.titleLetterSpacing = 1.1
        s.titleFormat = .uppercase
        s.subtitleSlot = .accent
        s.dividerSlot = .accent; s.dividerAlpha = 0.35
        s.closeIconSize = nil
        s.bodyPadding = .all(14); s.bodySpacing = 10
    case .compactDock:
        s.headerPadding = MacEdge468(leading: 12, top: 8, trailing: 6, bottom: 6)
        s.titleKind = .titleSmall
        s.dividerSlot = .outlineVariant; s.dividerAlpha = 0.45
        s.closeIconSize = 18
        s.bodyPadding = .all(10); s.bodySpacing = 8
    case .stargateCommand:
        s.leadingBadge = .stargateChevron
        s.headerBackgroundSlot = .accent; s.headerBackgroundAlpha = 0.14
        s.headerPadding = MacEdge468(leading: 12, top: 8, trailing: 6, bottom: 6)
        s.headerSpacing = 8
        s.titleKind = .labelLarge; s.titleLetterSpacing = 1.4
        s.titleBold = true; s.titleFormat = .uppercase
        s.subtitleFormat = .uppercase
        s.dividerThickness = 1.25
        s.dividerSlot = .accent; s.dividerAlpha = 0.55
        s.closeIconSize = 18
        s.bodyPadding = .all(12); s.bodySpacing = 8
    case .winampClassic:
        s.leadingBadge = .winampBar
        s.headerBackgroundSlot = .surfaceContainerHighest
        s.headerPadding = .hv(8, 5); s.headerSpacing = 6
        s.titleKind = .labelMedium; s.titleBlack = true
        s.titleLetterSpacing = 1.2; s.titleFormat = .uppercase
        s.subtitlePlacement = .belowHeader
        s.subtitleSlot = .secondary; s.subtitleFormat = .uppercase
        s.subtitleBelowPadding = .hv(10, 3)
        s.dividerSlot = .outlineVariant
        s.closeStyle = .beveledSquare; s.closeIconSize = 13
        s.bodyPadding = .all(10); s.bodySpacing = 8
    case .win95Classic:
        s.outerPadding = 3
        s.headerBackgroundSlot = .accent
        s.headerPadding = MacEdge468(leading: 8, top: 4, trailing: 4, bottom: 4)
        s.headerSpacing = 6
        s.titleKind = .labelLarge; s.titleBold = true
        s.subtitleSlot = .headerForeground
        s.subtitleSingleLine = true
        s.divider = .none
        s.closeStyle = .beveledSquare; s.closeIconSize = 13
        s.bodyPadding = .all(10); s.bodySpacing = 8
    case .macAqua:
        s.leadingBadge = .macAquaTrafficLights
        s.useMacAquaPinstripeHeader = true
        s.headerPadding = .hv(12, 6); s.headerSpacing = 10
        s.titleKind = .titleSmall; s.titleSemiBold = true
        s.subtitleSingleLine = true
        s.dividerSlot = .outlineVariant; s.dividerAlpha = 0.65
        s.closeIconSize = 18
        s.bodyPadding = .all(12); s.bodySpacing = 10
    case .frutigerAero, .pspXmb, .bottomDock, .liquidGlass, .m3Expressive:
        s.leadingBadge = chrome == .m3Expressive ? .m3Pill
            : (chrome == .pspXmb ? .pspDot : .none)
        s.headerPadding = MacEdge468(leading: 16, top: 12, trailing: 8, bottom: 8)
        s.titleKind = .titleMedium
        s.titleBold = chrome == .m3Expressive
        s.dividerSlot = .outlineVariant; s.dividerAlpha = 0.45
        s.closeIconSize = nil
        s.bodyPadding = .all(14); s.bodySpacing = 10
    }
    return s
}

// MARK: - Spine / badge geometry (kt:590-670)

/// Spine decoration geometry: LCARS elbow column 14 wide,
/// vertical padding 4, spacing 3, segment weights
/// 1.4/0.6/0.8 with 20pt outer corners; Art Deco rule 3 wide.
struct MacPanelSpineGeometry468: Equatable {
    var width: CGFloat
    var verticalPadding: CGFloat
    var spacing: CGFloat
    var segmentWeights: [CGFloat]
    var outerCorner: CGFloat

    static func geometry(for spine: MacPanelSpine468)
        -> MacPanelSpineGeometry468? {
        switch spine {
        case .none: return nil
        case .lcarsElbow:
            return MacPanelSpineGeometry468(
                width: 14, verticalPadding: 4, spacing: 3,
                segmentWeights: [1.4, 0.6, 0.8], outerCorner: 20)
        case .artDecoRule:
            return MacPanelSpineGeometry468(
                width: 3, verticalPadding: 0, spacing: 0,
                segmentWeights: [1], outerCorner: 0)
        }
    }
}

/// Leading-badge geometry (width x height, corner, trailing
/// spacer, alpha). Traffic lights are drawn by the existing
/// Mac Aqua shell geometry, hence nil here.
struct MacPanelBadgeGeometry468: Equatable {
    var width: CGFloat
    var height: CGFloat
    var corner: CGFloat
    var trailingSpacer: CGFloat
    var alpha: CGFloat

    static func geometry(for badge: MacPanelLeadingBadge468)
        -> MacPanelBadgeGeometry468? {
        switch badge {
        case .none, .macAquaTrafficLights: return nil
        case .orbitalDot:
            return MacPanelBadgeGeometry468(
                width: 10, height: 10, corner: 999,
                trailingSpacer: 0, alpha: 1)
        case .stargateChevron:
            return MacPanelBadgeGeometry468(
                width: 14, height: 6, corner: 2,
                trailingSpacer: 0, alpha: 1)
        case .winampBar:
            return MacPanelBadgeGeometry468(
                width: 12, height: 4, corner: 0,
                trailingSpacer: 0, alpha: 0.7)
        case .m3Pill:
            return MacPanelBadgeGeometry468(
                width: 4, height: 22, corner: 999,
                trailingSpacer: 10, alpha: 1)
        case .pspDot:
            return MacPanelBadgeGeometry468(
                width: 8, height: 8, corner: 4,
                trailingSpacer: 8, alpha: 1)
        }
    }
}

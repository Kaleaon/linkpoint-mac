import SwiftUI

// MARK: - More hub 4-pack style branches (mirror cycle 352, Android a60b1d1c)
//
// The macOS translation of the `MoreScreen` hub rewrite in Android
// `MoreScreens.kt` (+431/−34 in `a60b1d1c` — all seven hunks live
// inside `MoreScreen(host)` :212 and `SettingsScreen` :711, plus the
// `MoreScreen` / `MoreSection` enum rework :87–:210). Fourth bounded
// piece (R4) of the §1c remainder split R1..R5 decided in cycle 349
// (D348-18): R1 SettingsThemeStyle (cycle 349), R2 AppearancePicker
// (cycle 350), R3 PeopleScreens / RadarScreen (cycle 351), R4 this
// file, R5 DesignPackShells + Root dispatch + CRT riders.
//
// What R4 is on Android: the old flat `ListItem` More list becomes
// a hub — a profile card (presence dot + resident name), a 2-column
// quick-tiles grid (Inventory / Outfits / Groups / Grid Search),
// and three sectioned lists (Avatar & Creation / World & Social /
// Viewer & System) with per-pack shape / surface / border whens;
// plus, in `SettingsScreen`, the CRT preference is read from the
// host and handed to `AppearanceSettingsPanel` as
// `crtEffectsEnabled` + `onToggleCrtEffects`.
//
// macOS parameters throughout: mouse + keyboard input, multi-window
// resizable desktop UI, menu bar, macOS entitlements/sandbox — a
// TRANSLATION, never a copy of the Android Compose code or of the
// iOS shell (iOS has its own repo and its own leg).
//
// What is NOT here (scope negatives, D-C352-10):
// - No `MoreScreen` host exists on macOS yet — there is no More hub
//   surface in the tree (no `MoreScreen` symbol anywhere before this
//   file). `MacMoreHubView` is therefore UNMOUNTED this cycle —
//   it is the hub dressing + destination table, ready to mount
//   when the session window gains a More surface; the R5 Root
//   dispatch work owns the mount (D-C352-11). It is NOT grafted
//   onto the docked session window's MORE · LEGACY strip: that
//   strip lists unmigrated panels, a different surface with
//   different semantics.
// - No destination BODIES: the 17 destinations are a table only
//   (label / short title / subtitle / SF Symbol / section /
//   quick-tile flag). The panels behind them (Inventory, Outfits,
//   Groups, Grid Search, Gestures, Asset Upload, Controls, Area
//   Search, Objects, Parcel, Sound, Contacts, Blocked, Calendar,
//   Settings, Diagnostics, Developer Settings) already exist on
//   macOS as their own views where ported; wiring a destination
//   to its panel is the mount's work, not this file's.
// - No CRT wiring is added here: Android's R4 CRT call site
//   (`host.crtEffectsEnabled` → `AppearanceSettingsPanel`) is
//   VERIFIED-ALREADY on macOS — `AppearanceSettingsView`
//   already passes `store.settings.crtEffectsEnabled` into
//   `MacLiveDesignPreviewCard` and already shows the Pip-Boy-only
//   CRT toggle bound to the same store (cycle 350, R2). The R4
//   change adds nothing macOS does not already have.
// - No presence session verb: Android reads the live
//   `host.session.presenceConfig`. Base has NO presenceConfig /
//   setPresence (live presence is BLOCKED ON BASE), so the hub
//   takes `MacPresenceStatus` as an init parameter — the R5 mount
//   supplies it from `MacPresenceSessionAdapter.config.status`
//   (local store, cycle 343 precedent), never from a base call
//   that does not exist.
// - No account lookup: Android calls `host.activeAccountLabel()`
//   and `host.openOwnProfile()`. macOS has neither symbol, so the
//   hub takes `accountLabel: String` and an optional
//   `onOpenOwnProfile` callback as init parameters — the mount
//   supplies the label (MacAccountHub) and the action when they
//   exist. Nothing is guessed.
// - No `setMovement`, no forward/back dispatch, no pad, no
//   joystick state (D-C352-10).
//
// Colour mapping (D-C353-1, mirror cycle 353 — SUPERSEDES
// D-C350-6): Android `cs.background` → `theme.background`;
// `cs.surfaceContainer` → `theme.surface`;
// `cs.surfaceContainerLow` → `theme.surfaceLow`;
// `cs.surfaceContainerHigh` → `theme.surfaceHigh`;
// `cs.primary` → `theme.primary`; `cs.primaryContainer` →
// `theme.primaryContainer`; `cs.onPrimaryContainer` →
// `theme.onPrimaryContainer`; `cs.onSurface` → `theme.ink`;
// `cs.onSurfaceVariant` → `theme.ink2`;
// `cs.outlineVariant` → `theme.outlineVariant`;
// `cs.tertiary` → `theme.tertiary`; `cs.error` → `theme.error`.
// (D-C352-9, now RESOLVED by D-C353-1: D-C350-6 mapped Low →
// `surface2`, collapsing Low and High, while
// `MacNavChromeGeometry.swift`'s slot map said Low =
// `surfaceLow`. Android `Theme.kt:174–178` at `a60b1d1c`
// proves Low = `surfLow`; the tile / section surfaces in
// this file now read `surfaceLow`.)
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the SF Symbol names chosen
// for the 17 destinations (no symbol catalogue on this VM to
// check them against); the `RoundedRectangle` / `Circle` avatar
// corner branch; the `Button` + `PlainButtonStyle` row form
// (keyboard Return/Space activation, Tab order — the macOS
// translation of Android's `clickable(role = Role.Button)`).

/// The three More-hub sections — Android `MoreSection`
/// (`MoreScreens.kt:87–91`), verbatim order and titles.
enum MacMoreSection: String, CaseIterable {
    case avatarCreation = "AVATAR_CREATION"
    case worldSocial = "WORLD_SOCIAL"
    case viewerSystem = "VIEWER_SYSTEM"

    var title: String {
        switch self {
        case .avatarCreation: return "Avatar & Creation"
        case .worldSocial: return "World & Social"
        case .viewerSystem: return "Viewer & System"
        }
    }
}

/// One More-hub destination — Android `MoreScreen`
/// (`MoreScreens.kt:93–210`), verbatim order, labels,
/// subtitles, section and quick-tile flags. The icon is the
/// macOS translation of Android's `Icons.Filled.*`: an SF
/// Symbol name (see FIRST XCODE BUILD — symbol names are
/// unchecked on this VM).
enum MacMoreDestination: String, CaseIterable {
    case inventory = "INVENTORY"
    case outfits = "OUTFITS"
    case groups = "GROUPS"
    case gridSearch = "GRID_SEARCH"
    case gestures = "GESTURES"
    case assetUpload = "ASSET_UPLOAD"
    case controls = "CONTROLS"
    case areaSearch = "AREA_SEARCH"
    case objects = "OBJECTS"
    case parcel = "PARCEL"
    case sound = "SOUND"
    case contacts = "CONTACTS"
    case blocked = "BLOCKED"
    case calendar = "CALENDAR"
    case settings = "SETTINGS"
    case diagnostics = "DIAGNOSTICS"
    case developerSettings = "DEVELOPER_SETTINGS"

    var label: String {
        switch self {
        case .inventory: return "Inventory"
        case .outfits: return "Outfits, wear & shape"
        case .groups: return "Groups"
        case .gridSearch: return "Grid search"
        case .gestures: return "Gestures"
        case .assetUpload: return "Upload local assets"
        case .controls: return "Controls & keybindings"
        case .areaSearch: return "Area search"
        case .objects: return "Nearby objects"
        case .parcel: return "Land & parcel admin"
        case .sound: return "Sound, voice & media"
        case .contacts: return "Contacts"
        case .blocked: return "Blocked & muted"
        case .calendar: return "Calendar event (.ics)"
        case .settings: return "Settings & appearance"
        case .diagnostics: return "Diagnostics & bug reports"
        case .developerSettings: return "Developer settings"
        }
    }

    /// Android `shortTitle` — the quick-tile title (defaults
    /// to `label` on Android; only Inventory / Outfits / Groups /
    /// Grid Search carry a distinct one).
    var shortTitle: String {
        switch self {
        case .inventory: return "Inventory"
        case .outfits: return "Outfits"
        case .groups: return "Groups"
        case .gridSearch: return "Grid Search"
        default: return label
        }
    }

    var subtitle: String {
        switch self {
        case .inventory: return "Folders, wearables & items"
        case .outfits: return "Looks, attachments & shape"
        case .groups: return "Notices, roles & tags"
        case .gridSearch: return "Places, people & events"
        case .gestures: return "Trigger animations, sounds & text"
        case .assetUpload: return "Import textures, sounds & animations"
        case .controls: return "Movement pad, camera & shortcuts"
        case .areaSearch: return "Find objects across the region"
        case .objects: return "Inspect, touch, sit or edit prims"
        case .parcel: return "Parcel info, media & access tools"
        case .sound: return "Audio mix, parcel stream & WebRTC"
        case .contacts: return "Saved resident notes & links"
        case .blocked: return "Manage muted residents & objects"
        case .calendar: return "Create & export in-world invites"
        case .settings: return "Themes, layout packs & graphics"
        case .diagnostics: return "Connection health, logs & reports"
        case .developerSettings: return ""
        }
    }

    /// macOS translation of Android's `Icons.Filled.*` — an SF
    /// Symbol name per destination (FIRST XCODE BUILD: names
    /// unchecked on this VM).
    var sfSymbol: String {
        switch self {
        case .inventory: return "archivebox"
        case .outfits: return "tshirt"
        case .groups: return "person.3"
        case .gridSearch: return "magnifyingglass"
        case .gestures: return "waveform"
        case .assetUpload: return "icloud.and.arrow.up"
        case .controls: return "gamecontroller"
        case .areaSearch: return "scope"
        case .objects: return "cube"
        case .parcel: return "map"
        case .sound: return "speaker.wave.2"
        case .contacts: return "person.text.rectangle"
        case .blocked: return "nosign"
        case .calendar: return "calendar"
        case .settings: return "gearshape"
        case .diagnostics: return "stethoscope"
        case .developerSettings: return "hammer"
        }
    }

    var section: MacMoreSection? {
        switch self {
        case .inventory, .outfits, .groups, .gridSearch: return nil
        case .gestures, .assetUpload, .controls: return .avatarCreation
        case .areaSearch, .objects, .parcel, .sound, .contacts, .blocked, .calendar: return .worldSocial
        case .settings, .diagnostics: return .viewerSystem
        case .developerSettings: return nil
        }
    }

    /// Android `isQuickTile` — the four destinations in the
    /// 2-column quick-tiles grid. Developer Settings is neither
    /// a quick tile nor in a section (Android dropped its
    /// `showInMoreList = false` flag and left `section = null`,
    /// so it appears nowhere in the hub — same here).
    var isQuickTile: Bool {
        switch self {
        case .inventory, .outfits, .groups, .gridSearch: return true
        default: return false
        }
    }

    static var quickTiles: [MacMoreDestination] {
        allCases.filter { $0.isQuickTile }
    }

    static func items(in section: MacMoreSection) -> [MacMoreDestination] {
        allCases.filter { $0.section == section }
    }
}

/// More-hub geometry + style, as pure data — a verbatim port of
/// the `when (navChrome)` switches in Android `MoreScreens.kt`
/// `MoreScreen(host)`. Every function is exhaustive over
/// `MacNavChrome` (12 cases) and pure: same inputs, same outputs,
/// no views, no session. All numbers are Android's, in points
/// (dp == pt at 1×).
enum MacMoreHubStyle {

    // MARK: Shapes (Android `MoreScreens.kt:242–267`)

    /// Profile-card corner — PIP_BOY 3, STARGATE 4,
    /// LIQUID 26, M3 24, else `shapes.large` (the pack's
    /// `cornerLarge` on macOS).
    static func profileCornerRadius(chrome: MacNavChrome, layout: MacLayoutPack) -> CGFloat {
        switch chrome {
        case .pipBoy: return 3
        case .stargateCommand: return 4
        case .liquidGlass: return 26
        case .m3Expressive: return 24
        default: return layout.cornerLarge
        }
    }

    /// Quick-tile corner — PIP_BOY 2, STARGATE 4, LIQUID 20,
    /// M3 18, else `shapes.medium` (the pack's `cornerMedium`).
    static func tileCornerRadius(chrome: MacNavChrome, layout: MacLayoutPack) -> CGFloat {
        switch chrome {
        case .pipBoy: return 2
        case .stargateCommand: return 4
        case .liquidGlass: return 20
        case .m3Expressive: return 18
        default: return layout.cornerMedium
        }
    }

    /// Section-card corner — PIP_BOY 3, STARGATE 4, LIQUID 22,
    /// M3 20, else `shapes.medium` (the pack's `cornerMedium`).
    static func sectionCornerRadius(chrome: MacNavChrome, layout: MacLayoutPack) -> CGFloat {
        switch chrome {
        case .pipBoy: return 3
        case .stargateCommand: return 4
        case .liquidGlass: return 22
        case .m3Expressive: return 20
        default: return layout.cornerMedium
        }
    }

    // MARK: Surfaces (Android `MoreScreens.kt:248–267`, D-C353-1)

    /// Profile-card surface — PIP_BOY background, STARGATE
    /// surfaceContainer, LIQUID surfaceContainerHigh α0.78,
    /// M3 surfaceContainerHigh, else surfaceContainerHigh.
    static func profileSurface(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .pipBoy: return .opaque(theme.background)
        case .stargateCommand: return .opaque(theme.surface)
        case .liquidGlass: return MacChromeFill(color: theme.surfaceHigh, alpha: 0.78)
        case .m3Expressive: return .opaque(theme.surfaceHigh)
        default: return .opaque(theme.surfaceHigh)
        }
    }

    /// Quick-tile surface — PIP_BOY background, STARGATE
    /// surfaceContainerLow, LIQUID surfaceContainer α0.74,
    /// M3 surfaceContainer, else surfaceContainer.
    static func tileSurface(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .pipBoy: return .opaque(theme.background)
        case .stargateCommand: return .opaque(theme.surfaceLow)
        case .liquidGlass: return MacChromeFill(color: theme.surface, alpha: 0.74)
        case .m3Expressive: return .opaque(theme.surface)
        default: return .opaque(theme.surface)
        }
    }

    /// Section-card surface — PIP_BOY background, STARGATE
    /// surfaceContainerLow, LIQUID surfaceContainerLow α0.72,
    /// M3 surfaceContainerLow, else surfaceContainerLow.
    static func sectionSurface(chrome: MacNavChrome, theme: MacResolvedTheme) -> MacChromeFill {
        switch chrome {
        case .pipBoy: return .opaque(theme.background)
        case .stargateCommand: return .opaque(theme.surfaceLow)
        case .liquidGlass: return MacChromeFill(color: theme.surfaceLow, alpha: 0.72)
        case .m3Expressive: return .opaque(theme.surfaceLow)
        default: return .opaque(theme.surfaceLow)
        }
    }

    // MARK: Border (Android `MoreScreens.kt:268–275`)

    /// Card border shared by profile card, tiles and sections —
    /// PIP_BOY 1.25pt primary α0.70, STARGATE 1.25pt primary
    /// α0.48, LIQUID 1pt onSurface α0.20, M3 1pt outlineVariant
    /// α0.7, else the pack's `borderWidth` in outlineVariant
    /// (nil when the pack has no border width — Android's
    /// `else null` arm).
    static func cardBorder(chrome: MacNavChrome, theme: MacResolvedTheme, layout: MacLayoutPack) -> MacChromeBorder? {
        switch chrome {
        case .pipBoy:
            return MacChromeBorder(width: 1.25, fill: MacChromeFill(color: theme.primary, alpha: 0.70))
        case .stargateCommand:
            return MacChromeBorder(width: 1.25, fill: MacChromeFill(color: theme.primary, alpha: 0.48))
        case .liquidGlass:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.ink, alpha: 0.20))
        case .m3Expressive:
            return MacChromeBorder(width: 1, fill: MacChromeFill(color: theme.outlineVariant, alpha: 0.7))
        default:
            guard layout.borderWidth > 0 else { return nil }
            return MacChromeBorder(width: layout.borderWidth, fill: .opaque(theme.outlineVariant))
        }
    }

    // MARK: Spacing (Android `MoreScreens.kt:241, 294–295`)

    /// Hub vertical spacing — `SettingsThemeStyle.listSpacing`
    /// (R1), coerced to at least 10pt. On macOS the R1 values
    /// are already 10/12/14 for every pack, so the coerce is a
    /// no-op for all 12 chromes — asserted by vectors.
    static func hubSpacing(layout: MacLayoutPack) -> CGFloat {
        max(MacSettingsThemeStyle.listSpacing(layout: layout), 10)
    }

    // MARK: Presence (Android `MoreScreens.kt:286–292, 349–356`)

    /// Presence dot — ONLINE primary, AWAY tertiary, BUSY error
    /// (Android `PresenceStatus` → `cs.primary / cs.tertiary /
    /// cs.error`).
    static func presenceDotColor(status: MacPresenceStatus, theme: MacResolvedTheme) -> MacRGB {
        switch status {
        case .online: return theme.primary
        case .away: return theme.tertiary
        case .busy: return theme.error
        }
    }

    /// Resident title — PIP_BOY brackets + uppercases the account
    /// label (`"[ LABEL ]"`); every other pack shows it verbatim.
    static func residentTitle(accountLabel: String, chrome: MacNavChrome) -> String {
        chrome == .pipBoy ? "[ \(accountLabel.uppercased()) ]" : accountLabel
    }

    /// Presence label — uppercased when the pack uppercases
    /// headers (`layout.uppercaseHeaders`), else the status label
    /// verbatim (`Online` / `Away` / `Busy (Do Not Disturb)`).
    static func presenceLabel(status: MacPresenceStatus, layout: MacLayoutPack) -> String {
        layout.uppercaseHeaders ? status.label.uppercased() : status.label
    }

    /// Quick-tile title — `SettingsThemeStyle.formatTitle`
    /// (R1): uppercased when the pack uppercases headers.
    static func tileTitle(_ destination: MacMoreDestination, layout: MacLayoutPack) -> String {
        MacSettingsThemeStyle.formatTitle(destination.shortTitle, layout: layout)
    }

    // MARK: Geometry constants (Android `MoreScreens.kt`, dp == pt)

    static let contentPadding: CGFloat = 12
    static let profilePaddingHorizontal: CGFloat = 14
    static let profilePaddingVertical: CGFloat = 12
    static let profileRowSpacing: CGFloat = 12
    static let avatarBoxSize: CGFloat = 44
    static let avatarIconSize: CGFloat = 28
    static let presenceDotSize: CGFloat = 8
    static let quickTileGridSpacing: CGFloat = 8
    static let quickTileMinHeight: CGFloat = 68
    static let quickTilePaddingHorizontal: CGFloat = 12
    static let quickTilePaddingVertical: CGFloat = 10
    static let quickTileRowSpacing: CGFloat = 10
    static let tileIconBoxSize: CGFloat = 36
    static let tileIconSize: CGFloat = 20
    static let sectionListSpacing: CGFloat = 6
    static let sectionRowMinHeight: CGFloat = 56
    static let sectionRowPaddingHorizontal: CGFloat = 14
    static let sectionRowPaddingVertical: CGFloat = 10
    static let sectionRowSpacing: CGFloat = 12
    static let sectionIconSize: CGFloat = 22
    static let sectionChevronSize: CGFloat = 20
    static let sectionDividerStartInset: CGFloat = 48
    static let sectionDividerAlpha: Double = 0.55
    static let sectionChevronAlpha: Double = 0.7
    static let tileIconBoxAlphaPipBoy: Double = 0.16
    static let tileIconBoxAlphaOther: Double = 0.72
}

/// One section title — the macOS form of Android's
/// `ThemedSectionTitle` (`MoreScreens.kt:465`): a leading
/// headline, no chevron, no interaction. (Same shape as the
/// private `MacQuickPrefsSectionTitle` — defined here because
/// that one is file-private to `MacQuickPrefsView.swift`.)
private struct MacMoreHubSectionTitle: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The More hub — Android `MoreScreen(host)` (`MoreScreens.kt:212–:530`)
/// translated to macOS parameters. UNMOUNTED (D-C352-11): no More
/// surface exists on macOS yet; the R5 Root dispatch work owns the
/// mount and supplies `accountLabel`, `presence`,
/// `onOpenOwnProfile` and `onOpen` from the live session. The view
/// itself holds no session, no host, no base calls.
///
/// macOS translations (DIFFERENT PARAMETERS RULE): the
/// `LazyColumn` becomes a `ScrollView` + `LazyVStack` (mouse
/// wheel + keyboard scroll, no touch); Android's
/// `clickable(role = Role.Button)` rows become `Button`s with
/// `PlainButtonStyle` (Return/Space activates, Tab moves in
/// order — no touch targets); `testTag`s become
/// `accessibilityLabel`s; `HorizontalDivider` becomes a
/// `Divider` with a leading inset; the profile avatar box keeps
/// its 44pt size with a 4pt corner on PIP_BOY / STARGATE and a
/// circle on every other pack.
struct MacMoreHubView: View {
    var layout: MacLayoutPack
    var resolved: MacResolvedTheme
    var accountLabel: String
    var presence: MacPresenceStatus
    var onOpenOwnProfile: (() -> Void)?
    var onOpen: (MacMoreDestination) -> Void

    private var chrome: MacNavChrome { layout.navChrome }

    var body: some View {
        ScrollView {
            LazyVStack(
                alignment: .leading,
                spacing: MacMoreHubStyle.hubSpacing(layout: layout)
            ) {
                profileCard
                quickTilesGrid
                ForEach(MacMoreSection.allCases, id: \.self) { section in
                    sectionList(section)
                }
            }
            .padding(.horizontal, MacMoreHubStyle.contentPadding)
            .padding(.vertical, MacMoreHubStyle.contentPadding)
        }
        .accessibilityLabel("More")
    }

    // MARK: Profile card (Android `MoreScreens.kt:297–:373`)

    private var profileCard: some View {
        let border = MacMoreHubStyle.cardBorder(chrome: chrome, theme: resolved, layout: layout)
        let shape = RoundedRectangle(
            cornerRadius: MacMoreHubStyle.profileCornerRadius(chrome: chrome, layout: layout)
        )
        return Button(action: { onOpenOwnProfile?() }) {
            HStack(spacing: MacMoreHubStyle.profileRowSpacing) {
                avatarBox
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(MacMoreHubStyle.residentTitle(accountLabel: accountLabel, chrome: chrome))
                            .font(.headline)
                            .fontWeight(.semibold)
                            .foregroundStyle(Color(macRGB: chrome == .pipBoy ? resolved.primary : resolved.ink))
                            .lineLimit(1)
                        Circle()
                            .fill(Color(macRGB: MacMoreHubStyle.presenceDotColor(status: presence, theme: resolved)))
                            .frame(width: MacMoreHubStyle.presenceDotSize, height: MacMoreHubStyle.presenceDotSize)
                        Text(MacMoreHubStyle.presenceLabel(status: presence, layout: layout))
                            .font(.caption)
                            .foregroundStyle(Color(macRGB: resolved.ink2))
                    }
                    Text("My profile · Bio, picks, classifieds & notes")
                        .font(.caption)
                        .foregroundStyle(Color(macRGB: resolved.ink2))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color(macRGB: (chrome == .pipBoy || chrome == .stargateCommand) ? resolved.primary : resolved.ink2))
            }
            .padding(.horizontal, MacMoreHubStyle.profilePaddingHorizontal)
            .padding(.vertical, MacMoreHubStyle.profilePaddingVertical)
        }
        .buttonStyle(.plain)
        .background(Color(macRGB: MacMoreHubStyle.profileSurface(chrome: chrome, theme: resolved).color)
            .opacity(MacMoreHubStyle.profileSurface(chrome: chrome, theme: resolved).alpha))
        .clipShape(shape)
        .overlay(shape.strokeBorder(
            border.map { Color(macRGB: $0.fill.color).opacity($0.fill.alpha) } ?? Color.clear,
            lineWidth: border?.width ?? 0
        ))
        .accessibilityLabel("My profile, \(accountLabel), \(presence.label)")
    }

    private var avatarBox: some View {
        let isSquare = chrome == .pipBoy || chrome == .stargateCommand
        return ZStack {
            if isSquare {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(macRGB: resolved.primaryContainer))
            } else {
                Circle()
                    .fill(Color(macRGB: resolved.primaryContainer))
            }
            Image(systemName: "person.circle")
                .font(.system(size: MacMoreHubStyle.avatarIconSize))
                .foregroundStyle(Color(macRGB: resolved.onPrimaryContainer))
        }
        .frame(width: MacMoreHubStyle.avatarBoxSize, height: MacMoreHubStyle.avatarBoxSize)
    }

    // MARK: Quick tiles (Android `MoreScreens.kt:375–:451`)

    private var quickTilesGrid: some View {
        let tiles = MacMoreDestination.quickTiles
        let rows = stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) }
        return VStack(spacing: MacMoreHubStyle.quickTileGridSpacing) {
            ForEach(rows, id: \.first?.rawValue) { row in
                HStack(spacing: MacMoreHubStyle.quickTileGridSpacing) {
                    ForEach(row, id: \.self) { tile in
                        quickTile(tile)
                    }
                    if row.count == 1 {
                        Spacer().frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityLabel("Quick tiles")
    }

    private func quickTile(_ tile: MacMoreDestination) -> some View {
        let border = MacMoreHubStyle.cardBorder(chrome: chrome, theme: resolved, layout: layout)
        let shape = RoundedRectangle(
            cornerRadius: MacMoreHubStyle.tileCornerRadius(chrome: chrome, layout: layout)
        )
        return Button(action: { onOpen(tile) }) {
            HStack(spacing: MacMoreHubStyle.quickTileRowSpacing) {
                ZStack {
                    RoundedRectangle(cornerRadius: tileIconBoxCornerRadius)
                        .fill(tileIconBoxFill)
                    Image(systemName: tile.sfSymbol)
                        .font(.system(size: MacMoreHubStyle.tileIconSize))
                        .foregroundStyle(Color(macRGB: chrome == .pipBoy ? resolved.primary : resolved.onPrimaryContainer))
                }
                .frame(width: MacMoreHubStyle.tileIconBoxSize, height: MacMoreHubStyle.tileIconBoxSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MacMoreHubStyle.tileTitle(tile, layout: layout))
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color(macRGB: resolved.ink))
                        .lineLimit(1)
                    Text(tile.subtitle)
                        .font(.caption)
                        .foregroundStyle(Color(macRGB: resolved.ink2))
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, MacMoreHubStyle.quickTilePaddingHorizontal)
            .padding(.vertical, MacMoreHubStyle.quickTilePaddingVertical)
            .frame(minHeight: MacMoreHubStyle.quickTileMinHeight)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .background(Color(macRGB: MacMoreHubStyle.tileSurface(chrome: chrome, theme: resolved).color)
            .opacity(MacMoreHubStyle.tileSurface(chrome: chrome, theme: resolved).alpha))
        .clipShape(shape)
        .overlay(shape.strokeBorder(
            border.map { Color(macRGB: $0.fill.color).opacity($0.fill.alpha) } ?? Color.clear,
            lineWidth: border?.width ?? 0
        ))
        .accessibilityLabel("\(tile.shortTitle), \(tile.subtitle)")
    }

    private var tileIconBoxCornerRadius: CGFloat {
        switch chrome {
        case .liquidGlass, .m3Expressive: return 12
        default: return layout.cornerSmall
        }
    }

    private var tileIconBoxFill: Color {
        if chrome == .pipBoy {
            return Color(macRGB: resolved.primary).opacity(MacMoreHubStyle.tileIconBoxAlphaPipBoy)
        }
        return Color(macRGB: resolved.primaryContainer).opacity(MacMoreHubStyle.tileIconBoxAlphaOther)
    }

    // MARK: Sectioned lists (Android `MoreScreens.kt:453–:530`)

    private func sectionList(_ section: MacMoreSection) -> some View {
        let items = MacMoreDestination.items(in: section)
        let border = MacMoreHubStyle.cardBorder(chrome: chrome, theme: resolved, layout: layout)
        let shape = RoundedRectangle(
            cornerRadius: MacMoreHubStyle.sectionCornerRadius(chrome: chrome, layout: layout)
        )
        return VStack(alignment: .leading, spacing: MacMoreHubStyle.sectionListSpacing) {
            MacMoreHubSectionTitle(title: section.title)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element) { index, destination in
                    sectionRow(destination)
                    if index < items.count - 1 {
                        Divider()
                            .background(Color(macRGB: resolved.outlineVariant)
                                .opacity(MacMoreHubStyle.sectionDividerAlpha))
                            .padding(.leading, MacMoreHubStyle.sectionDividerStartInset)
                    }
                }
            }
            .background(Color(macRGB: MacMoreHubStyle.sectionSurface(chrome: chrome, theme: resolved).color)
                .opacity(MacMoreHubStyle.sectionSurface(chrome: chrome, theme: resolved).alpha))
            .clipShape(shape)
            .overlay(shape.strokeBorder(
                border.map { Color(macRGB: $0.fill.color).opacity($0.fill.alpha) } ?? Color.clear,
                lineWidth: border?.width ?? 0
            ))
        }
    }

    private func sectionRow(_ destination: MacMoreDestination) -> some View {
        Button(action: { onOpen(destination) }) {
            HStack(spacing: MacMoreHubStyle.sectionRowSpacing) {
                // Cycle 444 (PR68 More): icon/chevron intrinsic,
                // label+subtitle truncate tail in a narrow window.
                Image(systemName: destination.sfSymbol)
                    .fixedSize()
                    .font(.system(size: MacMoreHubStyle.sectionIconSize))
                    .foregroundStyle(Color(macRGB: resolved.primary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination.label)
                        .font(.body)
                        .foregroundStyle(Color(macRGB: resolved.ink))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if !destination.subtitle.isEmpty {
                        Text(destination.subtitle)
                            .font(.caption)
                            .foregroundStyle(Color(macRGB: resolved.ink2))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .fixedSize()
                    .font(.system(size: MacMoreHubStyle.sectionChevronSize))
                    .foregroundStyle(Color(macRGB: resolved.ink2).opacity(MacMoreHubStyle.sectionChevronAlpha))
            }
            .padding(.horizontal, MacMoreHubStyle.sectionRowPaddingHorizontal)
            .padding(.vertical, MacMoreHubStyle.sectionRowPaddingVertical)
            .frame(minHeight: MacMoreHubStyle.sectionRowMinHeight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(destination.label), \(destination.subtitle)")
    }
}

import SwiftUI

// MARK: - Root dispatcher (mirror cycle 357, D-MOUNT-1..4)
//
// The macOS translation of Android's `activeContent`
// dispatcher (`Root.kt:222–:286` at `a60b1d1c`, blob
// `18fa1635f1171abffbc2b5e452f6180025ac969a`): one content
// slot, six arms — CHAT / PEOPLE / RADAR / MAP / WORLD /
// MORE — each rendering its screen in the dispatcher's
// slot, framed by the design-pack shell. The dispatcher
// owns the selected tab, the wide/narrow rule, and the
// shell selection; the shells take a content slot only
// (D-C357-1, D-MOUNT-1 / D-MOUNT-4).
//
// Tab model: `MacDesignPackTab` is REUSED, not duplicated —
// the shells already take it as `selectedTab`, so the
// dispatcher's tab IS the shells' tab; a second six-case
// enum could only drift (D-C357-1).
//
// Translation decisions (full text in
// `docs/ROOT-DISPATCHER-MACOS.md`):
// - WORLD arm = the O2 docked root (D-C357-5): the docked
//   layout IS the macOS world screen (3D base + docks +
//   chat bar + minimap corner). The docked store is a
//   `@StateObject` owned by the App, so it survives tab
//   switches — the macOS equivalent of Android's
//   `movableContentOf` keeping the world alive.
// - CHAT / PEOPLE / MAP arms are host-supplied closures
//   (D-C357-6): the docked local-chat view, the groups
//   view (snooze store nil — the snooze controls hide),
//   the minimap view. The dispatcher does not own those
//   adapters.
// - RADAR arm = `MacRadarScreenView`, a NEW host view
//   (D-C357-2, D-MOUNT-2) — NOT a MinimapView
//   reconciliation. Its feed comes from the MINIMAP
//   adapter (nearby / selfPosition / regionName /
//   cameraBearing); the radar adapter publishes none of
//   those (D-C357-7).
// - MORE arm = `MacMoreHubView` (D-C357-3, D-MOUNT-3),
//   with the 17 destinations resolved by
//   `MacMoreDestinationResolution` (D-C357-15).
// - The radar session adapter's FIRST owner is this
//   dispatcher (D-C357-8): it was never instantiated at
//   app level (see `MacAccountHub.swift:30-31`). Hoisting
//   it to the App level (for the hub's Teleport History
//   section + menu bar + minimap window) is a session-cycle
//   follow-up.
// - `isWide` = window width >= 680pt (D-C353-10),
//   measured by this dispatcher's own GeometryReader —
//   the session window's width, the same window the
//   docked root measures (D-C357-17).
// - Keyboard-first (D-C357-16): Cmd+1..Cmd+6 switch tabs
//   (`.onKeyPress`, handled ONLY for Cmd+digit, `.ignored`
//   for everything else); Tab / Return work natively on
//   the buttons; Escape is NOT handled here — sheets and
//   dialogs own it. The dispatcher swallows no key.
// - No `setMovement`, no forward/back path, no pad, no
//   joystick, no world viewport, no iOS code, no
//   base-seed touch, no live-socket tests. No Xcode
//   compile — Apple proof pending.
//
// FIRST XCODE BUILD items: the `Cmd+1..6` key handling
// (`.onKeyPress`, macOS 14), the Account Hub popover
// anchor (attached to the dispatcher view — see
// SessionView; ideally it anchors to the shell's account
// button), the six SF Symbol names (shared with the
// shells, D-C353-12), `onOpenAppearance` opening the
// Settings scene programmatically (the `showSettingsWindow:`
// AppKit action — until then the SETTINGS destination
// opens the docked Settings panel, whose content is the
// honest placeholder).

/// The session window's root content switch — Android
/// `LinkpointApp`'s `activeContent`, translated to macOS
/// parameters (multi-window resizable desktop UI, mouse +
/// keyboard, menu bar; never an iOS copy).
struct MacRootDispatcher: View {
    let layout: MacLayoutPack
    let theme: MacResolvedTheme
    let crtEnabled: Bool
    /// Region title for the shell header — the minimap
    /// feed's region name, or "Linkpoint" before the first
    /// feed (never a guessed name).
    let title: String
    /// Self name for the shell header — the session's full
    /// name.
    let subtitle: String
    /// Balance pill text — "L$ N" once the grid reports
    /// it, "L$ —" before (the established SessionView
    /// pattern).
    let balance: String
    let presenceStatus: MacPresenceStatus
    let accountLabel: String
    /// Self id for the radar bar's self-guards — the
    /// session's agent id parsed as a UUID, or nil.
    let selfId: UUID?
    @ObservedObject var minimapAdapter: MacMinimapSessionAdapter
    @ObservedObject var dockedStore: MacDockedSessionStore
    /// Diagnostics lines, computed live on open (the
    /// SessionView pattern) — the dispatcher presents the
    /// sheet itself, so the DIAGNOSTICS destination works
    /// from the MORE tab too.
    var diagnosticsLines: () -> [String]
    var onOpenBalance: () -> Void
    var onOpenAccountHub: () -> Void
    /// The outbound sender for radar actions — the session
    /// cycle wires it once a live `ViewerSession` exists.
    /// Nil until then: taps still select, the scope still
    /// draws, but no teleport / walk-to / offer / request /
    /// follow packet is sent (D-C357-13). Defaults to nil
    /// — `SessionView` omits it this cycle.
    var onRadarOutbound: ((MacRadarOutbound) -> Void)? = nil
    /// The four pre-existing screens, supplied by the host
    /// (D-C357-6). The dispatcher mounts radar + more
    /// itself; these four arrive as closures so the
    /// dispatcher never owns their adapters.
    var chatScreen: () -> AnyView
    var peopleScreen: () -> AnyView
    var mapScreen: () -> AnyView
    var worldScreen: () -> AnyView

    /// The selected tab — `.world` first, so the first
    /// paint is exactly today's docked root.
    @State private var selectedTab: MacDesignPackTab = .world
    /// The radar session adapter's first owner (D-C357-8).
    @StateObject private var radarAdapter = MacRadarSessionAdapter()
    @State private var showDiagnosticsSheet = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        GeometryReader { geo in
            MacDesignPackShellView(
                layout: layout,
                theme: theme,
                title: title,
                subtitle: subtitle,
                balance: balance,
                selectedTab: selectedTab,
                isWide: geo.size.width >= 680,
                presenceStatus: presenceStatus,
                crtEnabled: crtEnabled,
                onSelectTab: { selectedTab = $0 },
                onOpenBalance: onOpenBalance,
                onOpenAccountHub: onOpenAccountHub,
                onOpenAppearance: { openDestination(.settings) },
                content: { AnyView(dispatcherContent) }
            )
        }
        .onKeyPress { press in
            guard press.modifiers == .command else { return .ignored }
            guard let digit = Int(String(press.key.character)),
                  (1...MacDesignPackTab.allCases.count).contains(digit)
            else { return .ignored }
            selectedTab = MacDesignPackTab.allCases[digit - 1]
            return .handled
        }
        .sheet(isPresented: $showDiagnosticsSheet) {
            MacDiagnosticsSheetView(lines: diagnosticsLines())
        }
    }

    /// The shell's content slot: the standard tab strip on
    /// legacy chromes (the four new packs render their own
    /// tab UI inside the shell), then the active screen.
    @ViewBuilder
    private var dispatcherContent: some View {
        VStack(spacing: 0) {
            if isLegacyChrome {
                MacRootTabStrip(
                    selectedTab: selectedTab,
                    theme: theme,
                    onSelectTab: { selectedTab = $0 }
                )
            }
            activeScreen
        }
    }

    /// True for the eight chromes whose shells were never
    /// ported — they render content bare (D-C353-11) and
    /// the dispatcher supplies the tab strip. The four new
    /// packs render their shell, which owns its tab UI.
    private var isLegacyChrome: Bool {
        switch layout.navChrome {
        case .pipBoy, .stargateCommand, .liquidGlass, .m3Expressive:
            return false
        default:
            return true
        }
    }

    /// The tab → screen switch — Android `activeContent`'s
    /// `when (currentTab)` (`Root.kt:262–:278`), translated:
    /// CHAT / PEOPLE / MAP / WORLD are the host's screens,
    /// RADAR and MORE are mounted here.
    @ViewBuilder
    private var activeScreen: some View {
        switch selectedTab {
        case .chat:
            chatScreen()
        case .people:
            peopleScreen()
        case .radar:
            MacRadarScreenView(
                layout: layout,
                theme: theme,
                crtEnabled: crtEnabled,
                selfId: selfId,
                minimapAdapter: minimapAdapter,
                radarAdapter: radarAdapter,
                onRadarOutbound: onRadarOutbound
            )
        case .map:
            mapScreen()
        case .world:
            worldScreen()
        case .more:
            MacMoreHubView(
                layout: layout,
                resolved: theme,
                accountLabel: accountLabel,
                presence: presenceStatus,
                onOpenOwnProfile: { openPanelDestination("profile") },
                onOpen: { openDestination($0) }
            )
        }
    }

    // MARK: - More destinations (D-C357-15)

    private func openDestination(_ destination: MacMoreDestination) {
        switch MacMoreDestinationResolution.resolve(destination) {
        case .window(let id):
            openWindow(id: id)
        case .panel(let id):
            openPanelDestination(id)
        case .diagnostics:
            showDiagnosticsSheet = true
        }
    }

    /// Open a docked panel: docked panels are only visible
    /// inside the WORLD arm (the docked root), so select it
    /// first; floating panels open their own window from
    /// any tab. `raisePanel` is the store's own open +
    /// float-or-select seam (D125-O2-15).
    private func openPanelDestination(_ id: String) {
        if dockedStore.state.panels[id]?.slot != .floating {
            selectedTab = .world
        }
        dockedStore.raisePanel(id)
    }
}

/// What a More-hub destination opens on macOS (D-C357-15).
/// Windows are the real surfaces today (the full-window
/// layouts — the panels for the same ids are honest
/// placeholders until O4 migrates them to dock width,
/// D-O2-3); panels are the session-window surfaces where
/// no window exists. Approximations are marked in the
/// spec; nothing routes to a dead row.
enum MacMoreDestinationResolution {
    case window(id: String)
    case panel(id: String)
    case diagnostics

    static func resolve(_ destination: MacMoreDestination) -> MacMoreDestinationResolution {
        switch destination {
        case .inventory: return .window(id: "inventory")
        case .outfits: return .panel(id: "outfits")
        case .groups: return .window(id: "groups")
        case .gridSearch: return .panel(id: "search")
        case .gestures: return .panel(id: "animation_override")
        case .assetUpload: return .window(id: "asset-upload")
        case .controls: return .window(id: "quick-prefs")
        case .areaSearch: return .window(id: "area-search")
        case .objects: return .panel(id: "objects")
        case .parcel: return .panel(id: "parcel")
        case .sound: return .window(id: "voice-moderation")
        case .contacts: return .panel(id: "friends")
        case .blocked: return .panel(id: "mute_list")
        case .calendar: return .window(id: "groups")
        case .settings: return .panel(id: "settings")
        case .diagnostics: return .diagnostics
        case .developerSettings: return .panel(id: "grid_console")
        }
    }
}

/// The standard tab strip — the dispatcher's own tab UI
/// for the eight legacy chromes (D-C357-4). The four new
/// packs do not render this: their shell owns its tab UI.
/// Six buttons, native Tab order, Return activates; the
/// Cmd+1..6 shortcuts live on the dispatcher, not here.
private struct MacRootTabStrip: View {
    let selectedTab: MacDesignPackTab
    let theme: MacResolvedTheme
    let onSelectTab: (MacDesignPackTab) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(MacDesignPackTab.allCases, id: \.self) { tab in
                Button(action: { onSelectTab(tab) }) {
                    Label(tab.label, systemImage: tab.sfSymbol)
                        .font(.callout)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(
                            selectedTab == tab
                                ? Color(macRGB: theme.primaryContainer)
                                : Color.clear
                        )
                        .foregroundStyle(
                            selectedTab == tab
                                ? Color(macRGB: theme.primary)
                                : Color(macRGB: theme.ink2)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.label)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(macRGB: theme.surfaceLow))
    }
}

// MARK: - Radar screen (D-MOUNT-2, D-C357-2)

/// Android `RadarScreen` (`PeopleScreens.kt:462–:1010` at
/// `a60b1d1c`, blob
/// `4f540701fcd24eb4fc0d0ec661bd0d05b0dad377`),
/// translated to macOS parameters. The scope dressing is
/// `MacRadarScopeView` (R3); this host adds the frame, the
/// avatar dots, the self dot, the tap handling, and the
/// selected-avatar bar — the pieces R3 deliberately left
/// out (D-C351-4 / D-C351-5).
///
/// Feed (D-C357-7): everything comes from the MINIMAP
/// adapter — `nearbyAvatars` (new public accessor on the
/// adapter, same `lastFeed` pattern as `regionName` /
/// `radarSummary`), `selfPosition`, `cameraBearing` (the
/// yaw provider, nil until a 3D view exists — the honest
/// nil, never a guessed heading). The radar adapter owns
/// only teleport history + Auto-Pilot + the outbound
/// verbs; it publishes no nearby / region / yaw.
///
/// Android behaviours carried verbatim:
/// - Tap-to-teleport defaults to TRUE (`:485`).
/// - A tap that hits an avatar dot (24pt radius) selects
///   it; a miss teleports (tap mode) or walks there (walk
///   mode) at the agent's z, else 30 (`:584–:614`).
/// - The selected avatar defaults to the FIRST nearby
///   avatar when nothing is selected (`:514–:516`).
/// - Dots: friend → ok, else primary; halo 9pt, dot 7pt;
///   selected ring 13pt secondary, 3pt stroke; self halo
///   11pt, fill 7.5pt (`:842–:874`).
/// - Primary action row: Teleport / Offer / Request /
///   Follow (`:930–:985`). The secondary row (Look-At,
///   Walk To, IM, Friend, Pay L$, Profile, Block) is NOT
///   mounted — each needs a verb the dispatcher does not
///   own yet (D-C357-12).
/// - The Map Backdrop chip is NOT mounted — no
///   map-backdrop layer exists on macOS yet (D-C351-3,
///   D-C357-18).
/// - The muted-dot arm is OMITTED — `MacMinimapNearbyAvatar`
///   carries no muted flag (D-C357-11).
/// - Action buttons render ONLY when the host supplies an
///   outbound sink (D-C357-13); without one the bar shows
///   name + position and the screen carries the honest
///   no-session line instead of dead buttons.
struct MacRadarScreenView: View {
    let layout: MacLayoutPack
    let theme: MacResolvedTheme
    let crtEnabled: Bool
    let selfId: UUID?
    @ObservedObject var minimapAdapter: MacMinimapSessionAdapter
    @ObservedObject var radarAdapter: MacRadarSessionAdapter
    var onRadarOutbound: ((MacRadarOutbound) -> Void)?

    /// Tap-to-teleport (true) or walk-to (false) — Android
    /// `:485`, default true.
    @State private var tapToTeleportMode = true
    @State private var selectedAvatarId: String?

    /// The offer message — verbatim from the adapter's own
    /// `acceptTeleportRequest` (`MacRadarSessionAdapter
    /// .swift:334`): the message macOS already sends for
    /// offers, reused for a fresh bar offer rather than
    /// inventing a second string.
    static let offerMessage = "Here is a teleport to my location"

    var body: some View {
        VStack(spacing: 6) {
            headerRow
            scopeFrame
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            selectedAvatarBar
            autoPilotLine
            noSessionLine
        }
        .padding(10)
    }

    // MARK: Header

    private var headerRow: some View {
        HStack {
            Text(minimapAdapter.radarSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button(tapToTeleportMode ? "Tap Radar: Teleport" : "Tap Radar: Walk To") {
                tapToTeleportMode.toggle()
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Radar tap mode")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: Scope frame (Android `PeopleScreens.kt:540–:560`)

    private var scopeFrame: some View {
        GeometryReader { geo in
            let canvasSize = CGSize(
                width: max(geo.size.width - 12, 0),
                height: max(geo.size.height - 12, 0)
            )
            ZStack {
                RoundedRectangle(cornerRadius: frameRadius)
                    .fill(frameSurfaceColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: frameRadius)
                            .strokeBorder(frameBorderColor, lineWidth: frameBorderWidth)
                    )
                radarCanvas(in: canvasSize)
            }
        }
    }

    /// Frame corner — LIQUID_GLASS / M3 take medium, the
    /// rest small (Android `:540–:543`, pack radii per
    /// D-C351-2).
    private var frameRadius: CGFloat {
        switch layout.navChrome {
        case .liquidGlass, .m3Expressive: return layout.cornerMedium
        default: return layout.cornerSmall
        }
    }

    /// Frame surface — PIP_BOY background, LIQUID_GLASS
    /// surfaceLow at 0.78, M3 surface2, the rest
    /// surfaceLow (Android `:544–:549`; surfaceContainerLow
    /// → surfaceLow per D-C353-1).
    private var frameSurfaceColor: Color {
        switch layout.navChrome {
        case .pipBoy: return Color(macRGB: theme.background)
        case .liquidGlass: return Color(macRGB: theme.surfaceLow).opacity(0.78)
        case .m3Expressive: return Color(macRGB: theme.surface2)
        default: return Color(macRGB: theme.surfaceLow)
        }
    }

    /// Frame border (Android `:550–:556`).
    private var frameBorderColor: Color {
        switch layout.navChrome {
        case .pipBoy: return Color(macRGB: theme.primary).opacity(0.78)
        case .stargateCommand: return Color(macRGB: theme.primary).opacity(0.58)
        case .liquidGlass: return Color(macRGB: theme.ink).opacity(0.22)
        case .m3Expressive: return Color(macRGB: theme.primary).opacity(0.45)
        default: return Color(macRGB: theme.outline)
        }
    }

    private var frameBorderWidth: CGFloat {
        switch layout.navChrome {
        case .pipBoy, .stargateCommand: return 1.5
        case .m3Expressive: return 1.25
        default: return 1
        }
    }

    // MARK: Scope canvas — dressing + dots + taps

    private func radarCanvas(in size: CGSize) -> some View {
        ZStack {
            MacRadarScopeView(
                layout: layout,
                theme: theme,
                crtEnabled: crtEnabled,
                selfPoint: selfPoint(in: size),
                yawDegrees: minimapAdapter.cameraBearing,
                accessibilityLabel: minimapAdapter.radarSummary
            )
            .frame(width: size.width, height: size.height)
            ForEach(minimapAdapter.nearbyAvatars, id: \.id) { avatar in
                avatarDot(avatar, in: size)
            }
            if let selfPt = selfPoint(in: size) {
                selfDot(at: selfPt)
            }
        }
        .frame(width: size.width, height: size.height)
        .onTapGesture { location in handleTap(at: location, size: size) }
    }

    /// Self position in canvas coordinates, or nil before
    /// the first feed — the scope's `selfPoint == nil`
    /// draws frame + reticle only, never a guessed self.
    private func selfPoint(in size: CGSize) -> CGPoint? {
        guard let selfPosition = minimapAdapter.selfPosition else { return nil }
        let (x, y) = MacRadarMap.regionCoordsToCanvasOffset(
            regionX: Float(selfPosition.x),
            regionY: Float(selfPosition.y),
            canvasWidth: Float(size.width),
            canvasHeight: Float(size.height)
        )
        return CGPoint(x: CGFloat(x), y: CGFloat(y))
    }

    /// One avatar dot — Android `:844–:864`: halo 9pt,
    /// dot 7pt, friend → ok else primary, selected ring
    /// 13pt secondary at 3pt stroke. No muted arm: the
    /// feed carries no muted flag (D-C357-11).
    private func avatarDot(_ avatar: MacMinimapNearbyAvatar, in size: CGSize) -> some View {
        let (x, y) = MacRadarMap.regionCoordsToCanvasOffset(
            regionX: Float(avatar.x),
            regionY: Float(avatar.y),
            canvasWidth: Float(size.width),
            canvasHeight: Float(size.height)
        )
        let isSelected = selectedAvatar?.id == avatar.id
        return ZStack {
            if isSelected {
                Circle()
                    .stroke(Color(macRGB: theme.secondary), lineWidth: 3)
                    .frame(width: 26, height: 26)
            }
            Circle()
                .fill(Color(macRGB: theme.background))
                .frame(width: 18, height: 18)
            Circle()
                .fill(Color(macRGB: avatar.isFriend ? theme.ok : theme.primary))
                .frame(width: 14, height: 14)
        }
        .position(x: CGFloat(x), y: CGFloat(y))
        .accessibilityLabel(avatar.name ?? "Avatar")
    }

    /// The self dot — Android `:867–:874`: halo 11pt,
    /// fill 7.5pt.
    private func selfDot(at point: CGPoint) -> some View {
        ZStack {
            Circle()
                .fill(Color(macRGB: theme.background))
                .frame(width: 22, height: 22)
            Circle()
                .fill(Color(macRGB: theme.ink))
                .frame(width: 15, height: 15)
        }
        .position(point)
        .accessibilityLabel("You")
    }

    /// Tap handling — Android `:584–:614` via
    /// `MacRadarMap.resolveTap` (cycle 184): a hit selects
    /// the avatar; a miss teleports (tap mode) or walks
    /// there (walk mode) at the agent's z, else 30. A miss
    /// with no outbound sink does nothing — the
    /// no-session line below says so.
    private func handleTap(at location: CGPoint, size: CGSize) {
        let resolution = MacRadarMap.resolveTap(
            tapX: Float(location.x),
            tapY: Float(location.y),
            canvasWidth: Float(size.width),
            canvasHeight: Float(size.height),
            nearby: minimapAdapter.nearbyAvatars,
            tapToTeleportMode: tapToTeleportMode,
            selfZ: minimapAdapter.selfPosition.map { Float($0.z) }
        )
        switch resolution {
        case .selectAvatar(let id):
            selectedAvatarId = id
        case .teleportLocal(let x, let y, let z):
            onRadarOutbound?(.teleportLocal(x: x, y: y, z: z))
        case .walkTo(let x, let y, let z):
            guard let selfPosition = minimapAdapter.selfPosition else { return }
            let outbound = radarAdapter.startWalkTo(
                x: x, y: y, z: z, label: nil,
                myPosition: (
                    x: Float(selfPosition.x),
                    y: Float(selfPosition.y),
                    z: Float(selfPosition.z)
                )
            )
            onRadarOutbound?(outbound)
        }
    }

    // MARK: Selected-avatar bar (Android `:885–:1010`, primary row only)

    /// The selected avatar — the tapped one, else the
    /// first nearby avatar (Android `:514–:516`); nil
    /// while the feed is empty, and the bar hides.
    private var selectedAvatar: MacMinimapNearbyAvatar? {
        let nearby = minimapAdapter.nearbyAvatars
        if let id = selectedAvatarId,
           let match = nearby.first(where: { $0.id == id }) {
            return match
        }
        return nearby.first
    }

    @ViewBuilder
    private var selectedAvatarBar: some View {
        if let target = selectedAvatar {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(target.name ?? "—")
                            .font(.headline)
                            .lineLimit(1)
                        Text("(\(Int(target.x)), \(Int(target.y)), \(Int(target.z))) · \(distanceLabel(for: target))\(target.isFriend ? " · Friend" : "")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                if let sink = onRadarOutbound,
                   let targetUUID = UUID(uuidString: target.id) {
                    HStack(spacing: 6) {
                        Button("Teleport") {
                            sink(.teleportToAvatar(id: targetUUID))
                        }
                        Button("Offer") {
                            sink(.offerTeleport(id: targetUUID, message: Self.offerMessage))
                        }
                        Button("Request") {
                            if let outbound = radarAdapter.requestTeleport(
                                toId: targetUUID, selfId: selfId
                            ) {
                                sink(outbound)
                            }
                        }
                        followButton(for: target, uuid: targetUUID, sink: sink)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(10)
            .background(Color(macRGB: theme.surface2))
            .clipShape(RoundedRectangle(cornerRadius: layout.cornerMedium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .accessibilityLabel("Radar selected action bar")
        }
    }

    /// Follow / Stop — Android `:962–:985`: following this
    /// avatar shows Stop, otherwise Follow. The Follow
    /// outbound goes to the sink; without one the button
    /// is not rendered at all (the bar's gate above).
    private func followButton(
        for target: MacMinimapNearbyAvatar,
        uuid: UUID,
        sink: @escaping (MacRadarOutbound) -> Void
    ) -> AnyView {
        if case .following(let targetId, _, _) = radarAdapter.autoPilot,
           targetId == uuid {
            return AnyView(Button("Stop") {
                if let outbound = radarAdapter.stopAutoPilot(reason: "Stopped following") {
                    sink(outbound)
                }
            })
        }
        return AnyView(Button("Follow") {
            if let outbound = radarAdapter.startFollow(
                targetId: uuid,
                selfId: selfId,
                targetName: target.name,
                knownName: nil,
                coarseName: target.name,
                targetKnown: true,
                distanceMeters: distanceMeters(to: target)
            ) {
                sink(outbound)
            }
        })
    }

    /// Distance to an avatar in whole metres — Android's
    /// `effectiveDistance` fallback (3D from self when no
    /// stored distance); "— m" while self has no position.
    private func distanceLabel(for avatar: MacMinimapNearbyAvatar) -> String {
        guard minimapAdapter.selfPosition != nil else { return "— m" }
        return "\(Int(distanceMeters(to: avatar))) m"
    }

    private func distanceMeters(to avatar: MacMinimapNearbyAvatar) -> Float {
        guard let selfPosition = minimapAdapter.selfPosition else { return 0 }
        let dx = Float(avatar.x - selfPosition.x)
        let dy = Float(avatar.y - selfPosition.y)
        let dz = Float(avatar.z - selfPosition.z)
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }

    // MARK: Auto-Pilot + no-session lines

    @ViewBuilder
    private var autoPilotLine: some View {
        if radarAdapter.autoPilot != .idle {
            HStack {
                Text(autoPilotText)
                    .font(.caption)
                Spacer()
                Button("Stop") {
                    if let outbound = radarAdapter.stopAutoPilot(reason: "Auto-Pilot stopped") {
                        onRadarOutbound?(outbound)
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
    }

    private var autoPilotText: String {
        switch radarAdapter.autoPilot {
        case .idle:
            return ""
        case .walkingTo(let label, _, _, _, _):
            return "Auto-Pilot: walking to \(label)"
        case .following(_, let name, _):
            return "Auto-Pilot: following \(name)"
        }
    }

    /// Shown while no outbound sink is wired: taps select,
    /// the scope draws, but no teleport / walk-to / offer /
    /// request / follow packet can be sent yet (D-C357-13).
    /// The session cycle removes this line by wiring the
    /// sink — it is not a state the screen can clear
    /// itself.
    @ViewBuilder
    private var noSessionLine: some View {
        if onRadarOutbound == nil {
            Text("Radar taps and actions need a connected session — the live session has not wired an outbound sender yet.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
        }
    }
}

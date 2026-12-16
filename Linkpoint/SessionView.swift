import SwiftUI

// MARK: - Post-login screen (scaffold)
//
// Shows what the login returned and owns the Log Out action. The 3D
// world view, chat, inventory and the rest land in later cycles; this
// screen's job is to prove the login round-trip end to end and to
// give the session a visible, honest state — it never claims a world
// connection the base has not opened yet. `ViewerSession.connect`
// (UDP circuit + handshake) is the next cycle's work; until it lands,
// Log Out tears down local state only (see
// LinkpointBaseLoginService.disconnect).

struct SessionView: View {
    var viewModel: LoginViewModel
    // The appearance store (mirror cycle 90, PR #12): the
    // session window is inside the main window group, which
    // injects it as an environment object (the LoginView
    // precedent) — the teleport section passes its resolved
    // theme to the milestone tiles. This view is only ever
    // shown inside that group.
    @Environment(MacAppearanceStore.self) private var appearance
    var voiceAdapter: VoiceSessionAdapter
    var textModeModel: TextModeViewModel
    var textureCache: GpuTextureCache
    var cameraModel: CameraViewModel
    var lodAdapter: MacMeshLodAdapter
    var streamingAdapter: MacAssetStreamingAdapter
    var teleportAdapter: MacTeleportSessionAdapter
    var moderationAdapter: MacVoiceModerationAdapter
    var dialogAdapter: MacScriptDialogAdapter
    var minimapAdapter: MacMinimapSessionAdapter
    // The viewer mode (U-56, mirror cycle 61): the store is the
    // persistence owner (the Settings pane writes it) and the
    // adapter is the session surface (the session cycle attaches
    // the live ViewerSession to it and loads the stored file).
    // The session screen presents the adapter's first-run
    // onboarding sheet and shows the mode's draw distance — it
    // never invents a mode of its own.
    var viewerModeStore: MacViewerModeStore
    @Bindable var viewerModeAdapter: MacViewerModeSessionAdapter
    // The render-others-as settings (U-57, mirror cycle 62): the
    // store is the persistence owner (the Settings pane writes
    // it) and the adapter is the session surface (the session
    // cycle attaches the live ViewerSession to it and loads the
    // stored files). The session screen shows the active mode
    // and the over-limit count — it never invents a decision of
    // its own.
    var renderModeStore: MacRenderSettingsStore
    var renderModeAdapter: MacRenderModeSessionAdapter
    // The per-face media producer (design §6, Phase 5, mirror
    // cycle 63): the adapter is the session surface (the session
    // cycle attaches the live ViewerSession + transport to it).
    // The session screen shows its one-line read-out — it never
    // claims a fetch the adapter has not performed, and never
    // claims a texture is playing.
    var objectMediaAdapter: MacObjectMediaSessionAdapter
    // Object-media playback (design §6, Phase 5, mirror cycle
    // 67): the adapter is the session surface for the impl
    // registry + frame queue + controls. The session screen shows
    // its one-line read-out — it never claims a frame was drawn:
    // the renderer cycle owns the drain, and no decoder exists
    // yet.
    var mediaPlaybackAdapter: MacMediaPlaybackSessionAdapter
    // Confirmed L$ payments (mirror cycle 77): the adapter is
    // the session surface for the balance, the payment modal,
    // and the notices list. The session screen shows the
    // balance pill — tappable, opening the balance & payments
    // window — and never claims a balance the grid has not
    // reported: "L$ —" until the first MoneyBalanceReply.
    var paymentAdapter: MacPaymentSessionAdapter
    // Group chat sessions, group notices, and pending offers
    // (PR #5, mirror cycle 82): the adapter is the session
    // surface for the groups list, the per-group transcripts,
    // the notices, and the offers queue. The session screen
    // shows the Groups button (opening the Groups window) and
    // the one-line status — it never claims a group the grid
    // has not sent.
    var groupChatAdapter: MacGroupChatSessionAdapter
    // AISv3 inventory mutations and item actions (PR #15,
    // mirror cycle 83): the adapter is the session surface for
    // the fetched folder tree, the current folder, and the
    // rename / move / trash / delete / landmark / notecard
    // verbs. The session screen shows the Inventory button
    // (opening the Inventory window) and the one-line status —
    // it never claims inventory the grid has not sent.
    var inventoryAdapter: MacInventorySessionAdapter
    // The asset-upload studio (mirror cycle 120/121): the
    // adapter is the session surface for the upload
    // capability, the target folder, and the seven per-kind
    // upload verbs. The session screen shows the Upload Asset
    // button (opening the Upload Asset window) and the
    // one-line status — it never claims an upload the grid
    // has not accepted.
    var assetUploadAdapter: MacAssetUploadSessionAdapter
    // The docked session window (O2, mirror cycle 125): the store
    // is the persistence owner (the per-account layout file) and
    // the floating-window owner; the flag lives in the appearance
    // settings. The session screen shows the docked root instead
    // of the scaffold when the flag was on at build time — never
    // mid-session (D-O2-1/D-O2-2).
    var dockedStore: MacDockedSessionStore
    // The docked Chat panel's LOCAL mode (O-O2-4, mirror cycle
    // 126): the local-chat adapter behind the bottom chat dock's
    // transcript + composer. Attached to the live session by the
    // session cycle (D126-O2-10); until then the Chat panel shows
    // the honest no-session state.
    var localChatAdapter: MacDockedLocalChatAdapter
    // The 3D render backend (mirror cycle 177, Android
    // 24c0ee3 backend selector): the store is the persistence
    // owner (the Settings GRAPHICS tab writes it) and the
    // session screen reads its status for the degraded-mode
    // banner, the world container's backend key, and the
    // diagnostics lines. No renderer consumes it yet — the
    // status lines are the honest surface until the renderer
    // cycle wires the world view in.
    var renderBackendStore: MacRenderBackendStore
    // Presence (Online / Away / Busy + auto-response,
    // mirror cycle 343): the adapter is the session
    // surface (the session cycle attaches the live
    // ViewerSession to it). The session screen shows
    // the presence chip — tappable, opening the
    // Presence window — and never claims a status
    // the adapter has not set: it reads the
    // adapter's config, which starts Online.
    var presenceAdapter: MacPresenceSessionAdapter
    @Environment(\.openWindow) private var openWindow

    /// The docked-layout flag as read once, at session-window
    /// build time (first appear): toggling the flag takes effect
    /// at the next login, never mid-session — there is no live
    /// container swap (D-O2-2). Nil until the first appear.
    @State private var dockedLayoutAtBuild: Bool?

    /// The G-D1 diagnostics dialog (mirror cycle 137): the sheet
    /// the scaffold's Diagnostics button and the docked header's
    /// Diagnostics button both open. The lines are computed on
    /// open (`diagnosticsLines` below) — live values only.
    @State private var showDiagnosticsSheet = false

    /// The unified Account Hub popover (mirror cycle 345,
    /// Android a60b1d1c Root.kt): the scaffold's account
    /// button opens it; the standalone Log Out button is
    /// gone — Log Out lives in the hub's footer.
    @State private var showAccountHub = false

    var body: some View {
        Group {
            if dockedLayoutAtBuild == true && viewModel.session != nil {
                // O5 (mirror cycle 131, D-O5-5/D-O5-10): the
                // quick-switcher's theme half — geometry first
                // (the store's switchPack, already run by the
                // Picker), then the appearance key persist +
                // theme re-resolve, so the two switcher surfaces
                // stay in sync. Kept on one line so the AN V-O2-2
                // pin (flag-on root is the dispatcher, whose
                // WORLD arm is the docked root — cycle 357)
                // keeps matching the call site.
                // O2 (mirror cycle 137) + O7-a slice 1 (mirror
                // cycle 138, D-O7-8): the geometry view rides as
                // the root's background — a saved frame
                // (position/size/zoomed) is restored on launch,
                // and the one-shot zoom survives inside it as
                // the fallback when no geometry was saved yet;
                // the tabbed fallback never installs it. The
                // menu-bar "Hide / Show HUD" item posts
                // `.macHudToggleRequested`; the docked store
                // answers it (D-O7-3).
                // Mirror cycle 357 (D-MOUNT-1..4): the session
                // window's root content is the dispatcher, not
                // the docked root directly — the docked root is
                // the WORLD arm's screen (D-C357-5), the radar
                // scope and the More hub mount through the
                // dispatcher's RADAR / MORE arms, and the
                // design-pack shells frame the dispatcher's
                // content slot. First paint is unchanged:
                // selectedTab starts at .world and the default
                // pack (polished) is a legacy chrome, so the
                // shell passes content through bare. The Account
                // Hub popover anchors to the dispatcher view
                // here (anchor polish is a follow-up — ideally
                // it anchors to the shell's account button);
                // the diagnostics sheet is the dispatcher's
                // own (its DIAGNOSTICS destination needs it
                // from the MORE tab).
                MacRootDispatcher(
                    layout: appearance.layout,
                    theme: appearance.resolved,
                    crtEnabled: appearance.settings.crtEffectsEnabled,
                    title: minimapAdapter.regionName ?? "Linkpoint",
                    subtitle: viewModel.session?.fullName ?? "Resident",
                    balance: paymentAdapter.balance.map { "L$ \($0)" } ?? "L$ —",
                    presenceStatus: presenceAdapter.config.status,
                    accountLabel: viewModel.session?.fullName ?? "Resident",
                    selfId: viewModel.session.flatMap { UUID(uuidString: $0.agentId) },
                    minimapAdapter: minimapAdapter,
                    dockedStore: dockedStore,
                    diagnosticsLines: { diagnosticsLines },
                    onOpenBalance: { paymentAdapter.openBalanceSheet() },
                    onOpenAccountHub: { showAccountHub = true },
                    chatScreen: { AnyView(MacDockedLocalChatView(adapter: localChatAdapter)) },
                    peopleScreen: { AnyView(MacGroupChatView(adapter: groupChatAdapter)) },
                    mapScreen: { AnyView(MinimapView(adapter: minimapAdapter, account: viewModel.session?.fullName)) },
                    worldScreen: {
                        AnyView(
                            MacDockedSessionRootView(store: dockedStore, panelContent: dockedPanelContent, onPackSwitch: { appearance.setLayoutKey($0) }, diagnosticsLines: { diagnosticsLines })
                                .background(MacSessionWindowGeometryView(windowId: "session"))
                                .onReceive(NotificationCenter.default.publisher(for: .macHudToggleRequested)) { _ in
                                    dockedStore.toggleZen()
                                }
                        )
                    }
                )
                .popover(isPresented: $showAccountHub, arrowEdge: .bottom) {
                    MacAccountHubView(
                        residentName: viewModel.session?.fullName ?? "Resident",
                        gridLabel: viewModel.grid.label,
                        balanceText: paymentAdapter.balance.map { "L$ \($0)" } ?? "L$ —",
                        savedAccountCount: viewModel.savedAccounts.count,
                        presenceAdapter: presenceAdapter,
                        onClose: { showAccountHub = false },
                        onLogOut: { performLogOut() }
                    )
                }
            } else {
                scaffoldView
            }
        }
        .onAppear {
            if dockedLayoutAtBuild == nil {
                dockedLayoutAtBuild = appearance.settings.dockedLayoutEnabled
            }
        }
        // Connect-failure banner (mirror cycle 653): per
        // window, above both the docked and scaffold
        // session windows. Details opens the sheet
        // (Cmd-Shift-E, same as the Session menu item);
        // Log Out is the honest recovery - the retained
        // result was consumed one-shot, so no retry.
        .safeAreaInset(edge: .top) {
            if let notice = viewModel.connectFailureNotice {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(MacConnectFailure653.bannerTitle)
                            .font(.headline)
                        Text(notice.message)
                            .font(.callout)
                        Text(MacConnectFailure653.recoveryHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Details…") {
                        viewModel.showConnectFailureSheet = true
                    }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    Button("Log Out…") { performLogOut() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(
                    "Connection failed. \(notice.message) "
                        + MacConnectFailure653.recoveryHint)
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.showConnectFailureSheet },
            set: { viewModel.showConnectFailureSheet = $0 })) {
            if let notice = viewModel.connectFailureNotice {
                VStack(alignment: .leading, spacing: 12) {
                    Text(MacConnectFailure653.bannerTitle)
                        .font(.title2)
                    Text("Account: \(notice.account)")
                        .font(.callout)
                    Text(notice.message)
                        .textSelection(.enabled)
                    Text(MacConnectFailure653.recoveryHint)
                        .foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        Button("Close") {
                            viewModel.showConnectFailureSheet = false
                        }
                        .keyboardShortcut(.cancelAction)
                        Button("Log Out…") {
                            viewModel.showConnectFailureSheet = false
                            performLogOut()
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(20)
                .frame(minWidth: 420)
            }
        }
    }

    /// The flag-off session window (the diagnostics scaffold) —
    /// the session screen as built before O2: login facts, the
    /// per-adapter diagnostics cards, the window-opening buttons
    /// and Log Out. Untouched by the docked path (D-O2-12): the
    /// flag-off path stays maintained as the fallback — the docked
    /// window is the default since the 2026-12-04 modernization
    /// (mirror cycle 137).
    private var scaffoldView: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let session = viewModel.session {
                Text("Logged in as \(session.fullName)")
                    .font(.title2)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow("Agent") { Text(session.agentId) }
                    GridRow("Session") { Text(session.sessionId) }
                    GridRow("Simulator") { Text("\(session.simIp):\(session.simPort)") }
                    GridRow("Region") { Text("(\(session.regionX), \(session.regionY))") }
                    GridRow("Buddies") { Text("\(session.buddyCount)") }
                    GridRow("Capabilities") { Text(session.seedCapabilityPresent ? "Seed capability received" : "No seed capability") }
                    GridRow("Voice") { Text(voiceAdapter.statusText) }
                }
                .font(.body.monospaced())
                .textSelection(.enabled)

                // The gate is a policy rule, not a call: the row
                // above says whether the region selects WebRTC, and
                // this line says what that does — and does not —
                // mean. It never claims a live voice session.
                Text(voiceAdapter.statusDetail)
                    .foregroundStyle(.secondary)
                if let decision = voiceAdapter.parcelJoinDecision {
                    switch decision {
                    case .allow:
                        Text("This parcel offers a voice channel — a join may proceed once the voice engine lands.")
                            .foregroundStyle(.secondary)
                    case .refuse(let reason):
                        Text("Voice join refused on this parcel: \(reason)")
                            .foregroundStyle(.secondary)
                    }
                }

                if session.firstLogin == true {
                    Text("Welcome — the grid reports this as the account's first login.")
                        .foregroundStyle(.secondary)
                }
                // Viewer mode (U-56, mirror cycle 61): the active
                // mode and the draw distance the sim streams
                // against, as the session holds them — or the
                // stored value while no session is attached. The
                // grid's first_login line above is the grid's
                // flag; the install first-run flag lives in the
                // Settings pane, and the two are never conflated.
                Text(viewerModeStatusLine)
                    .foregroundStyle(.secondary)
                // Render-others-as (U-57, mirror cycle 62): the
                // active mode and how many avatars in this region
                // are over the complexity limit, as the session
                // holds them — or the stored settings while no
                // session is attached. The warning bar itself
                // lands with the world view; this line is the
                // session screen's honest read-out of the same
                // numbers.
                Text(renderModeStatusLine)
                    .foregroundStyle(.secondary)
                // Object media (design §6, Phase 5, mirror cycle
                // 63): how many objects in this region carry
                // media, how many have fetched entries, how many
                // responses wait for their object — or that no
                // session is attached. Never claims a fetch the
                // adapter has not performed.
                Text(objectMediaAdapter.statusLine)
                    .foregroundStyle(.secondary)
                // Object-media playback (design §6, Phase 5,
                // mirror cycle 67): how many media faces have
                // impls, how many are playing, how many frames
                // wait for the renderer — or that no session is
                // attached. Never claims a frame was drawn.
                Text(mediaPlaybackAdapter.statusLine)
                    .foregroundStyle(.secondary)
                if !session.gridMessage.isEmpty {
                    Text(session.gridMessage)
                        .foregroundStyle(.secondary)
                }

                // The 3D render backend (mirror cycle 177,
                // Android 24c0ee3 backend selector): the world
                // container, keyed by backend — the macOS form
                // of Android's `key(renderEngineBackend)` in
                // `Root.kt`, which tears down the previous
                // engine and mounts the newly selected backend.
                // Today the container holds only the honest
                // placeholder + the degraded-mode banner; the
                // Filament view mounts under this same key in
                // the renderer cycle. The status line below it
                // is the session screen's read-out of the same
                // numbers.
                Group {
                    Text("World view (3D, chat, inventory) lands in the next cycle, once ViewerSession.connect is wired against the built framework.")
                        .foregroundStyle(.secondary)
                    MacRenderFallbackBanner(store: renderBackendStore)
                }
                .id(renderBackendStore.backend)
                Text(renderBackendStore.status.statusLine)
                    .foregroundStyle(.secondary)

                // GPU texture memory (design §6, mirror cycle 8):
                // the cache's live diagnostics — count, bytes
                // against the 256 MiB budget, evictions — plus a
                // manual purge. Zero until the Filament world view
                // lands and starts uploading through the cache.
                TextureEvictionDiagnosticsView(cache: textureCache)

                // Mesh LOD (design §6, mirror cycles 13–14): the
                // adapter's live diagnostics — factor, tracked
                // objects, selection changes, fetcher state.
                // Honest while the Filament world view is unwired:
                // with no mesh objects it says so instead of
                // showing a live-looking zero. The debug OVERLAY
                // itself is NOT shown here — it belongs on the 3D
                // view, which does not exist yet (G-LOD-4); this
                // is the session window's diagnostics surface.
                MeshLodDiagnosticsView(adapter: lodAdapter)

                // Asset streaming (U-69, mirror cycle 28): the
                // STREAMING detail card [NET-03-STRM] — queue
                // counts, bytes this session, budget + on-demand
                // state, polled 1 s. Honest while the base half
                // is unlanded: "—" on every row until the first
                // poll, never a zero that means "measured zero".
                // The M3 streaming pill is spec-only (no 3D view
                // yet); the card is the detail surface.
                StreamingDiagnosticsView(adapter: streamingAdapter)

                // Teleport (design §6, mirror cycle 17): the
                // progress panel — phase, destination, attempt id
                // (debug only), elapsed time, Retry / Cancel /
                // Dismiss — reading the same per-session adapter
                // as the teleport window and the Teleport menu.
                // Return does NOT submit here (the session
                // window's Log Out owns the default action);
                // Escape still dismisses a terminal state.
                TeleportProgressView(adapter: teleportAdapter, account: session.fullName, resolvedTheme: appearance.resolved, submitOnReturn: false)

                // Voice moderation (U-62, mirror cycle 18): the
                // Nearby-voice participant list with the
                // "Moderation options" menu (right-click /
                // Ctrl-click / per-row Moderation button), the
                // self-mute banner, and the status line — reading
                // the same per-session adapter as the moderation
                // window and the Moderation menu. The menu is
                // absent, never disabled, until the session cycle
                // feeds a context that makes the local user a
                // moderator; the verbs are seams until a live
                // session exists.
                VoiceModerationView(adapter: moderationAdapter, account: session.fullName)

                // Script dialogs (llDialog / llTextBox, mirror
                // cycle 37): the sheet shows the adapter's
                // oldest unanswered dialog, one at a time, in
                // arrival order — button grid in wire order,
                // text field + Submit for text boxes, Ignore
                // dismisses silently. Return submits a
                // text-box answer, Escape dismisses. The sheet
                // never opens on its own: the adapter holds no
                // dialogs until the session cycle attaches the
                // live ViewerSession's offers flow.
            } else {
                Text("No session.")
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack {
                Button("Macro Console") {
                    openWindow(id: "macro-console")
                }
                .keyboardShortcut("l", modifiers: [.control, .option])
                .help("Open the /lua macro console (U-59) — run the automation script or one command line at a time.")
                Button("Text Mode") {
                    openWindow(id: "text-mode")
                }
                .keyboardShortcut("t", modifiers: [.control, .command])
                .help("Open the text-mode window (U-60) — touch / grab, landmarks, animations and gestures without the 3D view.")
                Button("Camera") {
                    openWindow(id: "camera")
                }
                .keyboardShortcut("c", modifiers: [.control, .command])
                .help("Open the camera window (U-61) — preset picker, custom presets, live camera read-out, LEAP getCamera reply.")
                Button("Teleport") {
                    openWindow(id: "teleport")
                }
                .keyboardShortcut("p", modifiers: [.control, .command])
                .help("Open the teleport window — progress panel with phase, destination, attempt id, elapsed time, Retry / Cancel / Dismiss.")
                Button("Moderation") {
                    openWindow(id: "voice-moderation")
                }
                .keyboardShortcut("m", modifiers: [.control, .command])
                .help("Open the voice-moderation window (U-62) — Nearby-voice participant list with the \"Moderation options\" menu, the self-mute banner, and the status line.")
                Button("Minimap") {
                    openWindow(id: "minimap")
                }
                .keyboardShortcut("n", modifiers: [.control, .command])
                .help("Open the minimap window (U-79) — live markers, zoom, the waypoint row, and edge arrows.")
                Button(paymentAdapter.balance.map { "L$ \($0)" } ?? "L$ —") {
                    paymentAdapter.openBalanceSheet()
                }
                .help("Open the L$ balance & payments window (mirror cycle 77) — live region balance and session payment notices; tapping a notice re-opens the payment modal for its target.")
                // Presence (mirror cycle 343): the status
                // chip — the trunk's ChatScreen chip,
                // translated to the scaffold's window-button
                // row. Opens the Presence window; the label
                // is the adapter's live status, never a
                // guess. The docked-root header chip is a
                // follow-up (the docked header lives in
                // DockedSessionWindow).
                MacPresenceStatusChip(adapter: presenceAdapter)
                // Quick Prefs (mirror cycle 344): the
                // cockpit-bar "Quick" chip, translated — one
                // tap opens the Quick Prefs window. No
                // shortcut (the Window-menu precedent);
                // the window itself is the mount until the
                // world view embeds the view (M3).
                Button("Quick Prefs") {
                    openWindow(id: "quick-prefs")
                }
                .help("Open the Quick Prefs window (mirror cycle 344) — Presence, Movement & Controls, Camera Presets, Sky & Lighting, Graphics & Performance in one drawer.")
                Button("Groups") {
                    openWindow(id: "groups")
                }
                .keyboardShortcut("g", modifiers: [.control, .command])
                .help("Open the Groups window (PR #5) — group chat sessions, group notices, and pending offer cards. \(groupChatAdapter.statusLine)")
                Button("Inventory") {
                    openWindow(id: "inventory")
                }
                .keyboardShortcut("i", modifiers: [.control, .command])
                .help("Open the Inventory window (PR #15) — folder source list, contents, search, and the rename / move / trash / delete / landmark / notecard actions. \(inventoryAdapter.statusLine)")
                Button("Upload Asset") {
                    openWindow(id: "asset-upload")
                }
                .keyboardShortcut("u", modifiers: [.control, .command])
                .help("Open the Upload Asset window (mirror cycle 120) — the asset-upload studio: meshes (.dae → glTF 2.0), images, animations, sounds, materials & scripts, with offline conversion + local .glb save. \(assetUploadAdapter.statusLine)")
                // Diagnostics (modernization 2026-12-04, G-D1,
                // mirror cycle 137): the header button in the
                // scaffold shape — the docked root's header is
                // the other shape's. The dialog is the reachable
                // surface today.
                Button("Diagnostics") {
                    showDiagnosticsSheet = true
                }
                .help("Open the diagnostics dialog — version, grid, region, queued bug reports, cache limit, log ring, and the honest SimStats line.")
                Spacer()
                // Account Hub (mirror cycle 345): the trunk's
                // unified account menu (Root.kt HeaderActionIcons)
                // — avatar + presence dot, opening the hub
                // popover. Replaces the standalone Log Out
                // button (Android removed it in a60b1d1c); Log
                // Out now lives in the hub's footer and runs
                // the same cascade below via performLogOut().
                // Gated on a live session — the trunk's
                // `host != null` gate (Root.kt :650): with no
                // session there is no account to show a menu
                // for, and logOut() would be a no-op anyway.
                if viewModel.session != nil {
                    Button {
                        showAccountHub = true
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 20))
                            Circle()
                                .fill(hubDotColor)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().stroke(Color(nsColor: .controlBackgroundColor), lineWidth: 1.5))
                        }
                    }
                    .accessibilityIdentifier("mac_account_hub_button")
                    .help("Account menu (\(presenceAdapter.config.status.label)) — presence, switch alt, log out.")
                    .popover(isPresented: $showAccountHub, arrowEdge: .bottom) {
                        MacAccountHubView(
                            residentName: viewModel.session?.fullName ?? "Resident",
                            gridLabel: viewModel.grid.label,
                            balanceText: paymentAdapter.balance.map { "L$ \($0)" } ?? "L$ —",
                            savedAccountCount: viewModel.savedAccounts.count,
                            presenceAdapter: presenceAdapter,
                            onClose: { showAccountHub = false },
                            onLogOut: { performLogOut() }
                        )
                    }
                }
            }
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 320)
        .sheet(isPresented: $showDiagnosticsSheet) {
            MacDiagnosticsSheetView(lines: diagnosticsLines)
        }
        .sheet(
            isPresented: Binding(
                get: { dialogAdapter.current != nil },
                set: { showing in if !showing { dialogAdapter.dismissCurrent() } }
            )
        ) {
            ScriptDialogSheetView(adapter: dialogAdapter)
        }
        // The first-run onboarding sheet (U-56, mirror cycle 61):
        // presented by the adapter when the loaded state still
        // has firstRun; dismissing it never clears the flag —
        // only the successful login does. The sheet offers the
        // mode choice itself (Simplified kept by default).
        .sheet(isPresented: $viewerModeAdapter.showOnboarding) {
            ViewerModeOnboardingView(
                store: viewerModeStore,
                adapter: viewerModeAdapter,
                loginFirstLogin: viewModel.session?.firstLogin)
        }
    }

    /// The presence dot colour for the hub button — verbatim
    /// from `MacPresenceStatusChip.dotColor` (cycle 343):
    /// online green, away orange, busy red.
    private var hubDotColor: Color {
        switch presenceAdapter.config.status {
        case .online: return .green
        case .away: return .orange
        case .busy: return .red
        }
    }

    /// The session Log Out cascade — the old standalone
    /// button's action, moved here verbatim (mirror cycle
    /// 345, Android a60b1d1c): every adapter resets, the
    /// floating windows dispose, then the login view model
    /// logs out (local teardown only — the cycle-1 rule, no
    /// grid-side logout claimed). Called only from the
    /// Account Hub's footer now.
    private func performLogOut() {
        voiceAdapter.resetOnDisconnected()
        textModeModel.resetOnDisconnected()
        textureCache.reset()
        cameraModel.resetOnDisconnected()
        lodAdapter.reset()
        streamingAdapter.reset()
        teleportAdapter.resetOnDisconnected()
        moderationAdapter.resetOnDisconnected()
        dialogAdapter.resetOnDisconnected()
        minimapAdapter.resetOnDisconnected()
        viewerModeAdapter.resetOnDisconnected()
        renderModeAdapter.resetOnDisconnected()
        objectMediaAdapter.resetOnDisconnected()
        mediaPlaybackAdapter.resetOnDisconnected()
        paymentAdapter.resetOnDisconnected()
        groupChatAdapter.resetOnDisconnected()
        inventoryAdapter.resetOnDisconnected()
        assetUploadAdapter.resetOnDisconnected()
        localChatAdapter.resetOnDisconnected()
        dockedStore.disposeFloatingWindows()
        viewModel.logOut()
    }

    /// The docked root's panel-content provider (O2, D-O2-3): the
    /// panels whose window views can be hosted in a dock as-is.
    /// Map hosts the live minimap strip; Teleport hosts the
    /// progress panel (the same view the scaffold embeds); Chat
    /// hosts the local-chat view (mirror cycle 126, O-O2-4 — the
    /// transcript + composer in the bottom chat dock, LOCAL mode).
    /// Every other panel returns nil — the adapter shows the
    /// honest placeholder in its slot until O4 migrates it (the
    /// Groups / Camera / Inventory window views are full-window
    /// layouts, not yet dock-width — O-O2-4's remainder).
    /// Friends / Radar / Voice / Offers / Settings have no view
    /// yet either.
    private func dockedPanelContent(_ id: String) -> AnyView? {
        switch id {
        case "chat":
            return AnyView(MacDockedLocalChatView(adapter: localChatAdapter))
        case "map":
            return AnyView(MinimapView(adapter: minimapAdapter, account: viewModel.session?.fullName))
        case "teleport":
            guard let session = viewModel.session else { return nil }
            return AnyView(TeleportProgressView(adapter: teleportAdapter, account: session.fullName, resolvedTheme: appearance.resolved, submitOnReturn: false))
        case "parcel":
            // Mirror cycle 491 (#177b): Land & Parcel opens
            // read-only for everyone; base exposes no parcel
            // state yet (U-67), so the gate renders waiting
            // + readonly with mutations disabled.
            return AnyView(MacParcelAdminGateView491(parcel: nil, selfId: nil))
        case "photo_tools":
            // Mirror cycle 492 (PR #301): snapshot
            // preview gate state; no capture seam or
            // base quote verbs yet (U-61/U-66/U-67), so
            // Retake/Save/Upload render disabled.
            return AnyView(VStack(alignment: .leading, spacing: 10) {
                MacSnapshotPreviewView492()
                Divider()
                // Mirror cycle 494 (PR #264): unified
                // camera_bookmarks_v1 store; live rig
                // capture/apply waits on U-66.
                MacCameraBookmarksView494()
            })
        case "outfits":
            // Mirror cycle 493 (PR #149): link-aware outfit
            // actions gate state; base typed wear/attach
            // verbs do not exist yet (U-67), so Wear/Add
            // render disabled with NotConnected copy.
            return AnyView(MacOutfitActionView493())
        case "sound":
            // Mirror cycle 662: Sound registry
            // panel over the c553/c520/media
            // contracts; engine wiring pending.
            return AnyView(MacSoundPanelView662())
        default:
            return nil
        }
    }

    /// The G-D1 diagnostics dialog's lines (mirror cycle 137):
    /// live values only, computed on open — version from the
    /// bundle, grid from the login form, region as the session's
    /// coordinates (the session holds no region NAME — the
    /// coordinates are the real value, never a guessed name),
    /// the bug-report queue + crash count from the diagnostics
    /// center, the cache limit from the cache settings, the log
    /// ring's line count. No session, no region — the summary
    /// says "not connected" instead of inventing one.
    private var diagnosticsLines: [String] {
        MacDiagnosticsSummary.lines(
            version: MacVersionPolicy.marketingVersion(),
            gridKey: viewModel.grid.key,
            regionName: viewModel.session.map { "(\($0.regionX), \($0.regionY))" } ?? "",
            pendingReports: MacDiagnosticsCenter.shared.pendingCount,
            pendingCrashes: MacDiagnosticsCenter.shared.reporter.pendingCrashCount,
            cacheLimitMb: MacCacheSettingsStore.load(from: .standard).totalLimitMb,
            logLines: MacLog.buffer.size,
            renderBackendStatus: renderBackendStore.status)
    }

    /// One honest line for the viewer mode: the mode the live
    /// session holds and the draw distance it streams at — or
    /// the stored mode while no session is attached. Never
    /// claims a live mode the session has not driven.
    private var viewerModeStatusLine: String {
        if let mode = viewerModeAdapter.currentMode {
            return "Viewer mode: \(mode.displayName) — draw distance \(Int(mode.defaults.drawDistanceMeters)) m."
        }
        return "Viewer mode: \(viewerModeStore.state.mode.displayName) (stored — no session connected)."
    }

    /// One honest line for render-others-as: the mode the live
    /// session holds and how many avatars in this region are over
    /// the complexity limit — or the stored mode while no session
    /// is attached. Never claims a live decision the session has
    /// not driven, and never claims an imposter or a jelly is
    /// drawn — the renderer cycle owns those draws.
    private var renderModeStatusLine: String {
        if let settings = renderModeAdapter.currentSettings {
            if renderModeAdapter.overLimitCount > 0 {
                return "Render others as: \(settings.othersMode.displayName) — \(renderModeAdapter.overLimitCount) avatar(s) over the complexity limit."
            }
            return "Render others as: \(settings.othersMode.displayName) — no avatar over the complexity limit."
        }
        return "Render others as: \(renderModeStore.settings.othersMode.displayName) (stored — no session connected)."
    }
}



import SwiftUI
import Observation
import AppKit

// MARK: - Linkpoint for macOS — app entry
//
// macOS parameters: a desktop app, not a phone app scaled up.
//   * Multi-window: every window is a real resizable window; File >
//     New Window opens another login window (a second session window
//     waits on the session cycle).
//   * Menu bar: the app has a full menu bar (File, Account, Window,
//     Help) — the iOS app has none.
//   * Login window: centered per design B.3 — `.defaultSize`
//     680×480 + `.defaultPosition(.center)`; resizable +
//     fullscreen-capable since the 2026-12-04 modernization
//     (O3 spec §7, mirror cycle 137) — `.windowResizability
//     (.automatic)` so the standard traffic lights zoom the
//     window and it enters fullscreen, with the login form
//     column capped at 480 pt (`MacLoginFormGeometry`) instead
//     of stretching. Session windows are resizable too
//     (SessionView carries its own minimum size).
//   * Mouse + keyboard input throughout; no touch assumptions.
//   * Create-account (U-64) is its own resizable desktop window
//     (WKWebView + SLapp bridge interceptor), single instance,
//     opened from the login screen or the Account menu.
//   * macOS sandbox: the app runs sandboxed (see
//     Linkpoint.entitlements — network client + server for the UDP
//     circuit, user-selected file access); per-account data lives in
//     the container's Application Support, credentials in the Keychain.

@main
struct LinkpointApp: App {
    @State private var loginViewModel = LoginViewModel(service: LinkpointBaseLoginService())
    // Mirror cycle 490 (Android PR #177(a)): menu Log Out
    // confirms on the main window before disconnecting.
    @State private var confirmLogOut490 = false
    // Mirror cycle 676: Settings-window pane selection so
    // the Search pane can open a result in the same window.
    @State private var settingsPaneSelection676 = "text-mode"
    // The macro console's model lives at the app level so the console
    // window and the session screen share it — and so the session
    // cycle can attach the live ViewerSession's adapter to it once
    // a session exists (U-59). Until then the console opens in its
    // honest not-connected state.
    @State private var macroConsoleModel = MacroConsoleViewModel()
    // The voice gate's state lives at the app level so every
    // session window and the menu bar's Voice menu read the same
    // object (mirror cycle 6). It starts Unknown and stays there
    // until the session cycle feeds it from the live
    // ViewerSession's VoiceController — it never invents a state.
    @State private var voiceAdapter = VoiceSessionAdapter()
    // The text-mode window's model lives at the app level so the
    // window and the session screen share it — and so the session
    // cycle can attach the live ViewerSession's adapter to it once
    // a session exists (U-60). Until then the window opens in its
    // honest not-connected state.
    @State private var textModeModel = TextModeViewModel()
    // The text-mode settings store lives at the app level so the
    // Settings window's pane reads the same object the session
    // cycle applies on connect. Its account follows the login
    // (see the onChange below); signed out it holds the viewer
    // defaults and writes nothing.
    @State private var textModeSettingsStore = TextModeSettingsStore()
    // The GPU texture cache lives at the app level so the session
    // window and the menu bar's GPU menu read the same object —
    // and so the session cycle can attach the world view's
    // Filament upload/evict hook to it once a session exists
    // (mirror cycle 8, design §6). Until then it holds nothing:
    // no Filament scene exists yet, so the diagnostics honestly
    // read zero.
    @State private var textureCache = GpuTextureCache()
    // The macOS memory-pressure source (mirror cycle 136,
    // Android `a3349b9a` — `LinkpointApp.onTrimMemory` +
    // `ViewerHost.trimMemory`): one DispatchSource
    // memory-pressure source for the whole app — macOS
    // has no `onTrimMemory` lifecycle call, and a
    // multi-window desktop app shares one set of caches
    // across windows, so one source (not one per window)
    // is the macOS shape. Started in the launch `.task`
    // below, beside `backgroundAssetCacheEngine.start()`;
    // `start()` is idempotent, so a re-run of that task
    // (login/session view swap) is a no-op. The pressure
    // handler purges uploaded textures not used this
    // frame (`GpuTextureCache.handleMemoryPressure` —
    // the trunk's non-aggressive tier); the critical
    // tier's meshes/materials/sounds and the preview-mip
    // trim ride the same source once their seams are
    // wired (O-136-1, O-136-2 — open, never faked).
    // Cycle 615: Observation store, State-owned (was
    // StateObject); one instance shared by all windows.
    @State private var memoryPressure = MacMemoryPressure()
    // The MCP bridge lifecycle controller (mirror cycle 436,
    // Android PR80): one bridge for the whole multi-window app;
    // the menu bar carries its status + kill switch (the macOS
    // analogue of Android's persistent notification). No base
    // MCP server exists yet (U-67), so it honestly reads Stopped
    // and nothing auto-starts — a nil-intent start never
    // resurrects it, app termination tears it down cleanly, and
    // the idle watchdog thresholds match Android exactly.
    @State private var mcpBridge = MacMcpBridgeLifecycleController()
    // SwapChain surface registry (mirror cycle 437, Android
    // PR81): one bounded-teardown coordinator per window
    // surface, beginFrame gating, occlusion/minimize pause.
    // The Filament Metal view has not landed in the mac shell
    // yet, so the engine seam is nil and nothing creates a
    // real SwapChain — app termination still destroyAll()s
    // every coordinator, ready for the view to plug in.
    @State private var swapChainSurfaces = MacSwapChainSurfaceStore()
    // The camera window's model lives at the app level so the
    // window, the session screen, and the Settings pane share it —
    // and so the session cycle can attach the live ViewerSession's
    // adapter to it once a session exists (U-61). Until then the
    // window opens in its honest not-connected state. The model
    // owns its per-account preset store (see CameraViewModel).
    @State private var cameraModel = CameraViewModel()
    // The Director window's model lives at the app level so the
    // window and the session screen share it — and so the session
    // cycle can attach the live ViewerSession's adapter to it once
    // a session exists (U-66, mirror cycle 33). Until then the
    // window opens in its honest not-connected state. The model
    // owns its per-account track store (see DirectorViewModel).
    @State private var directorModel = DirectorViewModel()
    // The live material editor's model lives at the app level
    // so the window and the session screen share it — and so
    // the session cycle can attach the live ViewerSession's
    // adapter to it once a session exists (design §6, Phase 4
    // shell; mirror cycle 60). Until then the window opens in
    // its honest no-face state: no live session, no face, no
    // commits. The model owns no settings and no file.
    @State private var materialEditorModel = MaterialEditorViewModel()
    // The mesh LOD adapter lives at the app level so the session
    // window and the menu bar's GPU menu read the same object —
    // and so the session cycle can attach the world view's
    // draw-signature feed to it once a session exists (mirror
    // cycle 13, design §6). Until then it holds nothing: no
    // Filament scene exists yet, so the diagnostics honestly
    // read zero. The LOD settings store lives at the app level
    // so the Settings pane and the View menu's overlay toggle
    // read the same object (mirror cycle 14, LOD UI) — the
    // pane's onChange pushes the factor into this adapter.
    @State private var lodAdapter = MacMeshLodAdapter()
    // The asset-streaming adapter lives at the app level so
    // the session window and the menu bar's GPU menu read the
    // same object — and so the session cycle can attach the
    // live `lp_streaming_json` poll to it once a session
    // exists (U-69, mirror cycle 28, design §14). Until then
    // it holds no snapshot: no base half exists yet, so the
    // diagnostics honestly read "—".
    @State private var streamingAdapter = MacAssetStreamingAdapter()
    @State private var lodSettingsStore = LodSettingsStore()
    // The graphics-quality settings (mirror cycle 116, Android
    // 6bb511b5 render-settings half): the store is the
    // persistence owner (the Settings GRAPHICS tab writes it)
    // and the session cycle attaches the live renderer to it
    // once a consumer exists. Until then the pane's controls
    // persist only — the LOD draw-distance precedent.
    @State private var graphicsQualityStore = MacGraphicsQualitySettingsStore()
    // The render-backend store (mirror cycle 177, Android
    // 24c0ee3 backend selector): the persistence owner for
    // the selected 3D backend (Metal — the only Apple
    // backend) and the live Metal capability + degraded-mode
    // status. The Settings GRAPHICS tab, the session screen's
    // banner, and the diagnostics sheet all read this one
    // object — the graphics-quality-store precedent. Per
    // machine, not per account: the GPU is a machine fact.
    @State private var renderBackendStore = MacRenderBackendStore()
    // The teleport adapter lives at the app level so the session
    // window, the teleport window, and the menu bar's Teleport
    // menu read the same object — and so the session cycle can
    // attach the live ViewerSession's re-issue handler and core
    // teleportSession flow observation to it once a session
    // exists (mirror cycle 17, design §6). Until then it holds
    // the cycle-15 store only: no live session, no grid lookup,
    // no teleport send — the panel honestly reads idle.
    @State private var teleportAdapter = MacTeleportSessionAdapter()
    // The external-SLurl deep-link handler lives at the app
    // level (mirror cycle 74) so the OS entry point
    // (`.onOpenURL` on the main window, schemes registered in
    // `Info.plist`) and the confirm sheet share it. It holds
    // no session and issues nothing: a disconnected link
    // prefills the login view model, a connected link queues
    // the confirm sheet, and the confirm hands the
    // destination to `teleportAdapter.launchSlurlTeleport`.
    @State private var slurlDeepLink = MacSlurlDeepLinkHandler()
    // The minimap adapter lives at the app level so the minimap
    // window, the session screen, the Window menu, and the
    // text-mode MARKERS section read the same object — and so
    // the session cycle can attach the live ViewerSession's
    // nearby / region / ping feeds to it once a session exists
    // (U-79, mirror cycle 44). Until then it holds no feed and
    // no markers: no live session, no self position — the window
    // honestly reads not-connected.
    @State private var minimapAdapter = MacMinimapSessionAdapter()
    // The voice-moderation adapter lives at the app level so the
    // moderation window, the session screen, and the menu bar's
    // Moderation menu read the same object — and so the session
    // cycle can attach the live ViewerSession's moderate verbs
    // and moderationContext() feed to it once a session exists
    // (U-62, mirror cycle 18). Until then it holds an empty
    // participant list and no context: no live session, no menu,
    // no verbs — the panel honestly reads not-connected.
    @State private var moderationAdapter = MacVoiceModerationAdapter()
    // The script-dialog adapter lives at the app level so the
    // session window's dialog sheet reads the same object the
    // session cycle attaches the live ViewerSession's offers
    // flow to once a session exists (mirror cycle 37, design
    // §6). Until then it holds no dialogs and the sheet never
    // opens: no live session, no grid dialog, no reply send.
    @State private var dialogAdapter = MacScriptDialogAdapter()
    // The chat-history adapter lives at the app level so the
    // history window reads the same object the session cycle
    // attaches the live ViewerSession's chatHistoryStore /
    // requestChatHistory / chatHistoryEntries to once a session
    // exists (U-54, mirror cycle 55). Until then it holds no
    // lines and the window shows the no-session state: no live
    // session, no service rows, no fetch. Its account follows
    // the login (see the onChange below); signed out it holds
    // no archive and writes nothing.
    @State private var chatHistoryAdapter = MacChatHistorySessionAdapter()
    // The chat-modernisation adapter lives at the app level so
    // the Groups window (snooze store) and the Conversations menu
    // (torn-off IM windows) read the same object the session
    // cycle attaches the live ViewerSession's chat flow to once
    // a session exists (mirror cycle 139, pc be19cf5b slice 2).
    // Until then it holds no session and every verb refuses
    // honestly; the snooze store and the torn-off manager still
    // work per account (they need no session), so the Groups list
    // and the Conversations menu are live before login. Its
    // account follows the login (see the onChange below); signed
    // out it holds no snoozes and no detached windows.
    @State private var chatModernisationAdapter = MacChatModernisationSessionAdapter()
    // The group-chat adapter lives at the app level so the
    // Groups window reads the same object the session cycle
    // attaches the live ViewerSession's groups / chat /
    // groupStore / offers flows to once a session exists
    // (PR #5, mirror cycle 82). Until then it holds no groups
    // and the window shows the no-session state: no live
    // session, no group list, no notices, no offers. It holds
    // no per-account state, so there is no setAccount — the
    // session cycle owns attach, and Log Out owns detach (see
    // `MacGroupChatSessionAdapter.attach`).
    @State private var groupChatAdapter = MacGroupChatSessionAdapter()
    // The inventory adapter lives at the app level so the
    // Inventory window reads the same object the session cycle
    // attaches the live ViewerSession's inventory flow and
    // mutation verbs to once a session exists (PR #15, mirror
    // cycle 83). Until then it holds no inventory and the window
    // shows the no-session state: no live session, no folder
    // tree, no contents. It holds no per-account state, so there
    // is no setAccount — the session cycle owns attach, and Log
    // Out owns detach (see `MacInventorySessionAdapter.attach`).
    @State private var inventoryAdapter = MacInventorySessionAdapter()
    // Event teleport reminders (mirror cycle 678): app-level
    // store so the auxiliary window and Teleport menu share
    // one persisted list.
    @State private var eventReminderStore = MacEventReminderStore678()
    // Event-reminder notification delegate (mirror cycle
    // 680, G-679-mac-1): app-level so the weakly-held
    // center delegate stays alive; its Teleport action
    // routes through handleSlurlURL (confirm sheet when
    // connected, login prefill when not).
    @State private var eventNotificationDelegate680 =
        MacEventNotificationDelegate680()
    // The asset-upload adapter lives at the app level so the
    // Upload Asset window reads the same object the session
    // cycle attaches the live ViewerSession's upload verbs to
    // once a session exists (mirror cycle 120/121). Until then
    // it holds no capability and the window shows the
    // no-session state: offline conversion + local .glb save
    // stay available, no grid send is ever attempted. It holds
    // no per-account state, so there is no setAccount — the
    // session cycle owns attach, and Log Out owns detach (see
    // `MacAssetUploadSessionAdapter.attach`).
    @State private var assetUploadAdapter = MacAssetUploadSessionAdapter()
    // The Area Search adapter lives at the app level so the
    // search floater reads the same object the session cycle
    // attaches the live ViewerSession's searchArea / derender
    // / blacklist verbs to once a session exists (U-51,
    // mirror cycle 50). Until then it holds no results and
    // the floater never searches: no live session, no region
    // objects, no properties fetch. Its account follows the
    // login (see the onChange below); signed out it holds an
    // empty blacklist and writes nothing.
    @State private var areaSearchAdapter = MacAreaSearchSessionAdapter()
    // The world-tools adapter (mirror cycle 611, live
    // wiring of the cycle-609 #167 contract + cycle-608
    // #187 localization contract): app-level so the
    // auxiliary World Tools window and the menu bar read
    // the same capability snapshot. No base probe is
    // attached yet, so it holds no capabilities and the
    // menu verbs stay present-but-disabled; its account
    // follows the login (see the onChange below), and a
    // new login starts a new session generation.
    @State private var worldTools611 = MacWorldTools611Adapter()
    // The L$ payment adapter lives at the app level so the
    // session screen, the Area Search window, and the balance
    // window share one draft and one notices list — and so the
    // session cycle can attach the live ViewerSession to it once
    // a session exists (mirror cycle 77). Until then it opens
    // in its honest not-connected state: the balance reads
    // "L$ —", object pay prices cannot load (base follow-up
    // F77-B1), and no transfer is ever sent.
    @State private var paymentAdapter = MacPaymentSessionAdapter()
    // The voice-processing settings store lives at the app level
    // so the Settings window's pane reads the same object the
    // session cycle applies on connect. Its account follows the
    // login (see the onChange below); signed out it holds the
    // viewer defaults and writes nothing.
    @State private var voiceProcessingStore = MacVoiceProcessingSettingsStore()
    // The recording-consent store lives at the app level so
    // the Settings window's PRIVACY pane reads the same object
    // the session cycle pushes on login. Its account follows
    // the login (see the onChange below); signed out it holds
    // the viewer default and writes nothing. The adapter lives
    // at the app level beside it so the pane and the session
    // cycle share one push state (U-67, mirror cycle 22).
    @State private var recordingConsentStore = MacRecordingConsentStore()
    @State private var recordingConsentAdapter = MacRecordingConsentAdapter()
    // The language preference store lives at the app level so the
    // Settings window's pane reads the same object the session
    // cycle applies on connect. Its account follows the login
    // (see the onChange below); signed out it holds the viewer
    // defaults and writes nothing. The adapter lives at the app
    // level beside it so the pane and the session cycle share one
    // push state (U-63, mirror cycle 24).
    @State private var languagePreferenceStore = MacLanguagePreferenceStore()
    @State private var languageAdapter = MacLanguageAdapter()
    // The shadow-detail settings store lives at the app level so
    // the Settings window's SHADOWS pane reads the same object
    // the session cycle applies on connect (design §6, E-3 spot
    // shadows — mirror cycle 25). It is a rendering pref, stored
    // per machine in UserDefaults for now (the LOD precedent);
    // signed out it holds the viewer default and writes nothing.
    // There is no app-level punctual-light adapter yet — the
    // adapter is constructed by the session cycle when a session
    // exists — so the pane's onChange persists only until then.
    @State private var shadowDetailSettingsStore = MacShadowDetailSettingsStore()
    // The Omnifilter + CmdLine stores live at the app level so
    // the Settings window's CHAT pane and the message-rules
    // window read the same objects the session cycle applies on
    // connect (U-65, mirror cycle 30). Their accounts follow the
    // login (see the onChange below); signed out they hold the
    // viewer defaults and write nothing. The editor model lives
    // here too so the window and the pane share it — and so the
    // session cycle can attach the live session's adapters to it
    // once a session exists. Until then the window opens in its
    // honest not-connected state: rule editing + file
    // persistence work (they need no session), the filter log
    // reads empty, and import/export refuse with a status line.
    @State private var omnifilterStore = MacOmnifilterStore()
    @State private var cmdLineStore = MacCmdLineStore()
    @State private var omnifilterEditorModel = OmnifilterEditorModel()
    // The diagnostics center lives at the app level so the crash
    // handler, the Settings BUG REPORTS pane, and the Help menu
    // share one reporter + queue + store (Joe's Dec 1, 2026
    // order: automated bug/log reporting on every format, sent
    // to Tinker immediately). It is the shared singleton — the
    // crash handler needs a stable reference before any SwiftUI
    // view exists, so it is installed on that singleton in
    // `init` below, not on a view's lifetime.
    @State private var diagnosticsCenter = MacDiagnosticsCenter.shared
    // The auto bug reporter (mirror cycle 84, PR #20): the
    // Android-schema surface over the center — breadcrumbs,
    // fingerprint dedup, the pending-crash prompt, and the
    // GitHub Send flow. It adapts onto the center (persistence
    // + upload stay the center's); it is created here so the
    // login window, the session window, and the Settings BUG
    // REPORTS pane share the one instance, and so the crash
    // prompt can be restored from disk before any window
    // exists. Declared directly after the center: its init
    // reads the center's store.
    @State private var autoBugReporter = MacAutoBugReporter(center: MacDiagnosticsCenter.shared)
    // The appearance store lives at the app level so the Settings
    // window's APPEARANCE pane, the login window, and every session
    // window read the same object (mirror cycle 35, layout packs +
    // theme support). Its account follows the login (see the
    // onChange below); signed out it holds the viewer defaults and
    // writes nothing. It drives `preferredColorScheme` on the main
    // window group from the resolved theme's light/dark polarity.
    @State private var appearanceStore = MacAppearanceStore()
    // The docked session window store lives at the app level so the
    // session window's docked root and the floating-panel windows
    // (separate WindowGroup scenes — a scene cannot reach another
    // scene's environment) read the same object (mirror cycle 125,
    // O2 docked session window). Its account follows the login (see
    // the onChange below); signed out it holds the pack defaults
    // and writes nothing. The flag itself lives in the appearance
    // settings (`dockedLayoutEnabled`); this store owns the layout
    // state + the floating windows.
    @State private var dockedLayoutStore = MacDockedSessionStore()
    // The docked local-chat adapter lives at the app level so the
    // session window's docked root (the bottom chat dock's LOCAL
    // mode) reads the same object the session cycle attaches the
    // live ViewerSession's `chat` flow to once a session exists
    // (mirror cycle 126, O-O2-4). Until then it holds no lines
    // and the Chat panel shows the no-session state: no live
    // session, no nearby chat, no send. It holds no per-account
    // state, so there is no setAccount — the session cycle owns
    // attach, and Log Out owns detach (see
    // `MacDockedLocalChatAdapter.attach`).
    @State private var dockedLocalChatAdapter = MacDockedLocalChatAdapter()
    // The accessibility store lives at the app level so the
    // Settings window's ACCESSIBILITY pane reads the same object
    // the session cycle will read when the base half lands
    // (mirror cycle 43, U-74 accessibility pack). Its account
    // follows the login (see the onChange below); signed out it
    // holds the viewer defaults and writes nothing. The remap
    // store lives here too, for the same reason — the editor
    // section of the ACCESSIBILITY pane reads it.
    @State private var accessibilityStore = MacAccessibilitySettingsStore()
    @State private var remapStore = MacControllerMappingsStore()
    // The glow settings store lives at the app level so the
    // Settings window's GLOW pane reads the same object the
    // session cycle applies on connect (design §6, E-5
    // glow/bloom — mirror cycle 45). It is a rendering pref,
    // stored per machine in UserDefaults for now (the LOD
    // precedent); signed out it holds the viewer defaults and
    // writes nothing. There is no app-level glow adapter yet —
    // the adapter is constructed by the session cycle when a
    // session exists — so the pane's onChange persists only
    // until then.
    @State private var glowSettingsStore = MacGlowSettingsStore()
    // The aurora settings store lives at the app level so the
    // Settings window's AURORA pane reads the same object the
    // session cycle applies on connect (design §6, aurora /
    // god rays — mirror cycle 181, Android c6c98df0). It is a
    // rendering pref, stored per machine in UserDefaults for
    // now (the LOD precedent); signed out it holds the trunk
    // defaults and writes nothing. There is no app-level aurora
    // adapter yet — the adapter is constructed by the session
    // cycle when a session exists — so the pane's onChange
    // persists only until then.
    @State private var auroraSettingsStore = MacAuroraSettingsStore()
    // The adaptive-optimization settings store lives at the
    // app level so the Settings window's ADAPTIVE
    // OPTIMIZATION pane reads the same object the session
    // cycle applies on connect (the c6c98df0 pipeline
    // remainder — mirror cycle 185). It is a rendering
    // pref, stored per machine in UserDefaults for now
    // (the LOD precedent); signed out it holds the trunk
    // defaults and writes nothing. There is no app-level
    // adaptive-optimization adapter yet — the adapter is
    // constructed by the session cycle when a session
    // exists — so the pane's onChange persists only until
    // then.
    @State private var adaptiveOptimizationStore = MacAdaptiveOptimizationSettingsStore()
    // The animation-override store + adapter live at the app level
    // so the Settings window's ANIMATION OVERRIDE pane reads the
    // same objects the session cycle applies on connect (design
    // §14, U-52 — mirror cycle 52). The store's account follows
    // the login (see the onChange below); signed out it holds the
    // viewer defaults and writes nothing. The adapter is attached
    // by the session cycle when a session exists (see
    // `MacAnimationOverrideSessionAdapter.attach`); until then the
    // pane's toggle and set picker persist only — the LOD
    // precedent — and `applySettings` pushes them on attach.
    @State private var aoStore = AnimationOverrideSettingsStore()
    @State private var aoAdapter = MacAnimationOverrideSessionAdapter()
    // The D261 client-side AO store + adapter live at the
    // app level so the Settings window's ANIMATION
    // OVERRIDER pane reads the same objects the session
    // cycle applies on connect (mirror cycle 339 — the
    // trunk's client-side AO from Android a60b1d1c).
    // NOT the U-52 Animation Override above: different
    // model, different folder (`ClientAo/`), different
    // send path. The store's account follows the login
    // (see the onChange below); signed out it holds the
    // viewer defaults and writes nothing. The adapter is
    // attached by the session cycle when a session
    // exists (see `MacClientAoSessionAdapter.attach`);
    // until then the pane's values persist only — the
    // LOD precedent — and `reevaluate` pushes them on
    // attach / on change.
    @State private var clientAoStore = MacClientAoStore()
    @State private var clientAoAdapter = MacClientAoSessionAdapter()
    // The chat-log adapter lives at the app level so the
    // Chat Log window reads the same object the session
    // cycle attaches the live ViewerSession's chat flow
    // to once a session exists (mirror cycle 340, the
    // ChatLogStore half of Android a60b1d1c). Until then
    // it holds no records and the window shows the
    // no-session state: no live session, no transcript.
    // It owns its per-account store internally (the
    // ChatHistory adapter's archive precedent), so
    // there is no separate store object — its account
    // follows the login (see the onChange below);
    // signed out it holds no records and writes
    // nothing. The adapter is attached by the session
    // cycle when a session exists (see
    // `MacChatLogSessionAdapter.attach`); until then
    // the window shows the file's contents only.
    @State private var chatLogAdapter = MacChatLogSessionAdapter()
    // The presence adapter lives at the app level so the
    // Presence window + the Switch Alt window read the
    // same object the session cycle attaches the live
    // ViewerSession to once a session exists (mirror
    // cycle 343, the PresenceAndLogsUi half of Android
    // a60b1d1c). Until then it holds the stored
    // messages + flag and the session-lived status
    // (always Online at launch — the trunk's restore
    // rule), and the windows say the animation sync
    // waits on attach. It owns no account of its own
    // (the trunk's presence prefs are viewer-global,
    // not per-account), so there is no setAccount call
    // in the login onChange below; the adapter is
    // attached by the session cycle when a session
    // exists (see `MacPresenceSessionAdapter.attach`).
    @State private var presenceAdapter = MacPresenceSessionAdapter()
    // The Quick Prefs drawer (mirror cycle 344, the
    // QuickPrefsDrawer third of Android a60b1d1c): the
    // session adapter for Always Run / hover / sky /
    // camera, at the app level so the Quick Prefs
    // window reads the same object the session cycle
    // attaches on connect. The movement + graphics
    // rows are driven through their own stores
    // (movementControlStore, graphicsQualityStore),
    // so this adapter owns only the four session-live
    // rows; it is attached by the session cycle when
    // a session exists (see
    // `MacQuickPrefsSessionAdapter.attach`).
    @State private var quickPrefsAdapter = MacQuickPrefsSessionAdapter()
    // The photo studio (U-53, mirror cycle 53): the poser store +
    // adapter and the photo-tools store, at the app level for the
    // same reason as the AO ones — so the Settings window's POSER
    // and PHOTO TOOLS panes read the same objects the session
    // cycle applies on connect (design §14, U-53). The stores'
    // accounts follow the login (see the onChange below); signed
    // out they hold the viewer defaults and write nothing. The
    // adapter is attached by the session cycle when a session
    // exists (see `MacPoserSessionAdapter.attach`); until then
    // the panes' values persist only — the LOD precedent — and
    // `applyPhotoSettings` pushes the photo setup on attach.
    // Unlike AO, NO pose is auto-applied on login: a pose file
    // is loaded only when the user asks for it in the pane,
    // because applying a pose moves their avatar.
    @State private var poserStore = PoserSettingsStore()
    @State private var poserAdapter = MacPoserSessionAdapter()
    @State private var photoStore = MacPhotoSettingsStore()
    // The game controller (U-55, mirror cycle 56): the
    // game-control store + adapter, at the app level for the same
    // reason as the AO ones — so the Settings window's GAME
    // CONTROLLER pane reads the same objects the session cycle
    // applies on connect (design §14, U-55). The store's account
    // follows the login (see the onChange below); signed out it
    // holds the viewer defaults and writes nothing. The adapter
    // is attached by the session cycle when a session exists (see
    // `MacGameControlSessionAdapter.attach`); until then the
    // pane's values persist only — the LOD precedent — and
    // `applySettings` pushes them on attach.
    @State private var gameControlStore = MacGameControlSettingsStore()
    @State private var gameControlAdapter = MacGameControlSessionAdapter()
    // The world-input settings (mirror cycle 78, PR #17
    // a11y + input focus): the store at the app level for
    // the same reason as the game-control one — so the
    // Settings window's CONTROLS pane reads the same object
    // the world view applies on attach. There is no adapter
    // yet (no world view exists to attach one to), so the
    // pane's values persist only — the LOD precedent — and
    // the focus controller picks them up when the world
    // view lands. The store's account follows the login
    // (see the onChange below); signed out it holds the
    // viewer defaults and writes nothing.
    @State private var worldInputStore = MacWorldInputSettingsStore()
    // The movement control prefs (mirror cycle 338, the
    // Android movement preferences + VirtualTouchJoystick):
    // the store at the app level for the same reason as
    // the world-input one — so the Settings window's
    // MOVEMENT pane reads the same object the world view
    // applies on attach. There is no adapter yet (no
    // world view exists to attach one to), so the pane's
    // values persist only — the LOD precedent — and the
    // joystick feed (`MacJoystickFeed.axes` +
    // `feedGameControlInput`) picks them up when the
    // world view lands. The store's account follows the
    // login (see the onChange below); signed out it holds
    // the viewer defaults and writes nothing.
    @State private var movementControlStore = MacMovementControlStore()
    // The gamepad mapping (mirror cycle 123, the Android
    // gamepad controller mapping visualizer): the store at
    // the app level for the same reason as the world-input
    // one — so the Settings window's CONTROLLER MAPPING
    // pane reads the same object the follow-up GCController
    // binding applies on attach. There is no adapter yet
    // (the live GCController binding is the follow-up), so
    // the pane's values persist only — the LOD precedent —
    // and the binding picks them up when it lands. The
    // store's account follows the login (see the onChange
    // below); signed out it holds the viewer defaults and
    // writes nothing.
    @State private var gamepadMappingStore = MacGamepadMappingStore()
    // The viewer mode (U-56, mirror cycle 61): the mode store +
    // adapter, at the app level for the same reason as the AO
    // ones — so the Settings window's VIEWER MODE pane reads the
    // same objects the session cycle applies on connect (design
    // §14, U-56). The store's account follows the login (see
    // the onChange below); signed out it holds the fresh default
    // (Simplified, first run pending) and writes nothing. The
    // adapter is attached by the session cycle when a session
    // exists (see `MacViewerModeSessionAdapter.attach`); until
    // then the pane's picker persists only — the LOD precedent
    // — and `loadStored` pushes the stored file on attach.
    // The adapter also owns the first-run onboarding sheet the
    // session screen presents after login.
    @State private var viewerModeStore = MacViewerModeStore()
    @State private var viewerModeAdapter = MacViewerModeSessionAdapter()
    // The render-others-as settings (U-57, mirror cycle 62): the
    // store is the persistence owner (the Settings pane writes
    // it) and the adapter is the session surface (the session
    // cycle attaches the live ViewerSession to it and loads the
    // stored files). Until then the pane's controls persist
    // only — the U-56 precedent — and `loadStoredExceptions` +
    // `applySettings` push the stored values on attach.
    @State private var renderModeStore = MacRenderSettingsStore()
    @State private var renderModeAdapter = MacRenderModeSessionAdapter()
    // The per-face media (MoaP) producer (design §6, Phase 5,
    // mirror cycle 63): the adapter is the session surface (the
    // session cycle attaches the live ViewerSession + the
    // base-backed transport to it). Until then it tracks
    // nothing — the version table fills only from Full updates,
    // which need the base decode half first.
    @State private var objectMediaAdapter = MacObjectMediaSessionAdapter()
    // Object-media playback (design §6, Phase 5, mirror cycle
    // 67): the adapter is the session surface for the impl
    // registry + frame queue + controls (the session cycle
    // attaches the live ViewerSession + the base-backed navigate
    // transport to it). The store is the persistence owner for
    // the two auto-play flags (the Settings pane writes it); the
    // app applies the stored settings to the adapter on change
    // and on attach, and attaches the producer so freshly applied
    // entries start impls. Until then it tracks nothing — impls
    // exist only for faces with media, which need the producer
    // half first.
    @State private var mediaPlaybackStore = MacMediaPlaybackSettingsStore()
    @State private var mediaPlaybackAdapter = MacMediaPlaybackSessionAdapter()
    // The on-device local region (Android PR #23, mirror cycle
    // 180): the store lives at the app level so the Settings
    // window's LOCAL REGION pane reads the same object the
    // wiring cycle starts the base server from. Per-install,
    // not per-account (the trunk's Prefs is one
    // SharedPreferences per install — the media-playback
    // precedent). The store persists the hosting intent and the
    // invite code lives in the Keychain; the server start
    // itself is the base follow-up (F180-B1), so until base
    // lands it the pane's toggle persists only — the LOD
    // precedent — and the status reads waitingOnBase.
    @State private var localRegionStore = LocalRegionStore()
    // Streaming cache (mirror cycle 75): the settings store
    // lives at the app level so the Settings window's CACHE
    // pane reads the same object the session cycle applies —
    // the store is the persistence owner (the Settings pane
    // writes it); the manager + streaming controller are the
    // live objects, constructed in init() from the STORED
    // settings (not the defaults — constructing at the
    // default 2 GiB and applying later would trim a larger
    // stored cache down on launch). The manager's streaming
    // bucket is external (the controller's bytes, via the
    // provider closures — the trunk's AssetCacheManager
    // external-provider seam). Per-account root reconfigure
    // on login is the session cycle's wiring (see
    // docs/CACHE-MACOS.md) — until then the default root.
    @State private var cacheSettingsStore = MacCacheSettingsStore()
    private let cacheManager: MacAssetCacheManager
    private let streamingCacheController: MacStreamingCacheController
    // The background asset cache engine (mirror cycle
    // 120/121): constructed from the same manager in init()
    // and started once per launch from the main window's
    // task — it attaches the write-behind hooks to every
    // managed disk cache and runs the writer + periodic
    // auto-purge monitor. It holds no session and needs
    // none until the avatar prefetcher runs (O-UPL-3).
    private let backgroundAssetCacheEngine: MacBackgroundAssetCacheEngine
    // The self-updater (mirror cycle 76): the controller lives at
    // the app level so the main window's gate popup and the
    // Settings window's UPDATES pane read the same object —
    // and so the launch task can run the throttled automatic
    // check once per launch. It holds no session and needs
    // none: the releases fetch is a plain GitHub GET, the
    // download lands in the container's Caches, and the
    // installer hand-off is the user's tap, never automatic.
    @State private var updateController = MacUpdateController()
    // Session-recovery live wiring (mirror cycle 646,
    // G-645M-1): one adapter for the app; each main window
    // shows its non-modal banner, the Session menu carries
    // Retry Reconnect (Cmd-Shift-R). Base snapshot/handler
    // arrive via recoveryFeed649 (c649, G-646M-1) once the
    // session cycle attaches a live ViewerSession — until
    // then banner hidden, menu disabled, nothing faked.
    @State private var sessionRecovery646 =
        MacSessionRecovery646Adapter()
    // Friends live wiring (mirror cycle 647, G-638M-1):
    // one adapter for the app; the Friends window reads it,
    // Conversations > Friends (Cmd-Shift-F) opens it.
    @State private var friends647 = MacFriends647Adapter()
    // Base friends feed (mirror cycle 648, G-647M-1):
    // attached to the login's live ViewerSession.friends
    // flow into friends647 by the account-change handler
    // (mirror cycle 650); detached on logout/switch, it
    // holds nothing and the window keeps its honest
    // no-session state, nothing faked.
    @State private var friendsFeed648 =
        MacFriends648SessionAdapter()
    // Base recoveryState link (mirror cycle 649,
    // G-646M-1): attached to the login's live
    // ViewerSession.recoveryState flow into
    // sessionRecovery646 (wiring retryRecovery()) by the
    // account-change handler (mirror cycle 650);
    // detached on logout/switch, it holds nothing, the
    // banner stays hidden and Retry Reconnect disabled.
    @State private var recoveryFeed649 =
        MacSessionRecovery649SessionAdapter()
    @Environment(\.scenePhase) private var scenePhase646
    @Environment(\.openWindow) private var openWindow

    init() {
        // Install the uncaught-exception + signal handlers as
        // early as SwiftUI allows: before any window exists, so
        // a crash anywhere in the run is captured, persisted to
        // `bug-reports/`, and chained to the previous handler.
        MacDiagnosticsCrashHandler.install(center: MacDiagnosticsCenter.shared)
        MacLog.i("app", "Linkpoint starting.")
        // Streaming cache (mirror cycle 75): construct the
        // live objects from the stored settings (see above).
        let storedCache = MacCacheSettingsStore.load(from: .standard)
        let totalBytes = Int64(storedCache.totalLimitMb) * MacAssetCacheManager.bytesPerMiB
        let controller = MacStreamingCacheController(
            rootDir: MacCachePaths.defaultRootDirectory(),
            streamingLimitBytes: totalBytes * 25 / 100,
            downloadsLimitBytes: totalBytes * 10 / 100,
            streamingEnabled: storedCache.isBucketEnabled(.streaming),
            downloadsEnabled: storedCache.isBucketEnabled(.downloads))
        let manager = MacAssetCacheManager(
            rootDir: MacCachePaths.defaultRootDirectory(),
            totalLimitBytes: totalBytes,
            externalBytesProvider: { bucket in
                bucket == .streaming ? controller.streamingBytesUsed() : 0
            },
            externalEntryCountProvider: { _ in 0 },
            externalClearer: { bucket in
                if bucket == .streaming { controller.clearStreamingCache() }
            })
        storedCache.apply(to: manager, controller: controller)
        self.streamingCacheController = controller
        self.cacheManager = manager
        self.backgroundAssetCacheEngine = MacBackgroundAssetCacheEngine(cacheManager: manager)
    }

    // MARK: - External SLurl deep links (mirror cycle 74)

    /// Route an incoming OS URL through the deep-link handler
    /// (the trunk's `MainActivity.handleIncomingIntent` +
    /// `ViewerHost.handleExternalSlurl`, in macOS terms).
    /// Disconnected: the pending login destination is applied
    /// to the login view model at once (grid hint + custom
    /// start) and consumed. Connected: the handler holds the
    /// prompt and the sheet above shows it. A non-SLurl URL
    /// does nothing.
    private func handleSlurlURL(_ url: URL) {
        let handled = slurlDeepLink.handleExternalSlurl(
            url.absoluteString, isConnected: loginViewModel.session != nil)
        guard handled else { return }
        if let dest = slurlDeepLink.pendingLoginDestination {
            loginViewModel.applySlurlDestination(dest)
            slurlDeepLink.consumePendingLoginDestination()
        }
    }

    /// Confirm the pending in-session SLurl teleport (the
    /// trunk's `ViewerHost.confirmPendingTeleport`): start the
    /// teleport session for the destination and open the
    /// teleport window so its progress shows. The live send is
    /// the session cycle's job — today the re-issue parks in
    /// the adapter and the panel says so.
    private func confirmSlurlTeleport() {
        guard let dest = slurlDeepLink.takePendingTeleport() else { return }
        _ = teleportAdapter.launchSlurlTeleport(dest)
        openWindow(id: "teleport")
    }

    // MARK: - Post-crash popup (mirror cycle 84, PR #20)

    /// The crash sheet's presentation binding: the pure
    /// decision helper over the reporter's pending prompt.
    /// "Overlay open" is a pending MFA challenge (mirror cycle
    /// 418: the inline field replaced the sheet, so the
    /// challenge prompt is the login-window overlay). (The
    /// payment / SLurl sheets are session-state; if one is up
    /// while the crash sheet tries to present, SwiftUI shows
    /// the inner sheet and this binding re-evaluates on the
    /// next render — recorded as open item O84-3, not
    /// papered over.) Dismissing the sheet dismisses the
    /// prompt ("Not now").
    private var crashPromptBinding: Binding<Bool> {
        Binding(
            get: {
                MacLoginCrashPromptLogic.shouldShowPostCrashPopup(
                    pendingCrash: autoBugReporter.pendingCrashPrompt,
                    isLoginWorking: loginViewModel.isLoggingIn,
                    isOverlayOpen: loginViewModel.mfaChallengePending)
            },
            set: { newValue in
                if !newValue, let id = autoBugReporter.pendingCrashPrompt?.id {
                    autoBugReporter.dismissCrashPrompt(id)
                }
            })
    }

    /// Point the reporter's session context at the live
    /// login + theme. The region is "—" until the session
    /// cycle attaches a live ViewerSession (the cycle-73
    /// note stands: the app sets the provider once the
    /// session exists); connection state follows the login,
    /// and the layout pack / palette follow the appearance
    /// store's current choice. Called at launch and on every
    /// login change.
    private func refreshBugReporterContext() {
        autoBugReporter.contextProvider = {
            MacAutoBugSessionContext(
                regionName: "—",
                connectionState: self.loginViewModel.session == nil ? "DISCONNECTED" : "CONNECTED",
                layoutPack: self.appearanceStore.settings.layoutKey,
                palette: self.appearanceStore.settings.paletteKey,
                telemetryLines: [])
        }
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            Group {
                if loginViewModel.session == nil {
                    LoginView(viewModel: loginViewModel)
                } else {
                    SessionView(viewModel: loginViewModel, voiceAdapter: voiceAdapter, textModeModel: textModeModel, textureCache: textureCache, cameraModel: cameraModel, lodAdapter: lodAdapter, streamingAdapter: streamingAdapter, teleportAdapter: teleportAdapter, moderationAdapter: moderationAdapter, dialogAdapter: dialogAdapter, minimapAdapter: minimapAdapter, groupChatAdapter: groupChatAdapter, inventoryAdapter: inventoryAdapter, viewerModeStore: viewerModeStore, viewerModeAdapter: viewerModeAdapter, renderModeStore: renderModeStore, renderModeAdapter: renderModeAdapter, objectMediaAdapter: objectMediaAdapter, mediaPlaybackAdapter: mediaPlaybackAdapter, paymentAdapter: paymentAdapter, assetUploadAdapter: assetUploadAdapter, dockedStore: dockedLayoutStore, localChatAdapter: dockedLocalChatAdapter, renderBackendStore: renderBackendStore, presenceAdapter: presenceAdapter)
                }
            }
            // Whole-UI font scaling (mirror cycle 144, pc slice
            // 6): the stored scale applies when the window first
            // appears — the login window is built here, and the
            // walk primes the base-size capture on its controls
            // (SYSTEM is a no-op walk that still captures the
            // originals for a later pick).
            .onAppear {
                _ = MacUiFontScale.applyToAllWindows(scale: accessibilityStore.settings.textScale)
                eventNotificationDelegate680.onTeleportSlurl = { slurl in
                    if let url = URL(string: slurl) {
                        handleSlurlURL(url)
                    }
                }
                eventNotificationDelegate680.install()
            }
            // Cycle 646: per-window non-modal recovery banner
            // (top inset; world stays visible/interactive, no
            // focus theft) + scene-phase deferral feed.
            .overlay(alignment: .top) {
                MacSessionRecovery646Banner(
                    adapter: sessionRecovery646)
            }
            .onChange(of: scenePhase646) { _, phase in
                sessionRecovery646.setAppActive(phase == .active)
            }
            .alert(MacConfirmUndoPolicy490.logOutTitle,
                   isPresented: $confirmLogOut490) {
                Button(MacConfirmUndoPolicy490.logOutConfirmLabel,
                       role: .destructive) {
                    loginViewModel.logOut()
                }
                Button(MacConfirmUndoPolicy490.cancelLabel, role: .cancel) {}
            } message: {
                Text(MacConfirmUndoPolicy490.logOutMessage)
            }
            // The appearance store's account follows the login: a
            // new login reloads that account's appearance file (or
            // the defaults), a logout clears back to defaults so
            // another account's appearance never leaks into the pane.
            // The camera store follows the same login, the same way.
            .onChange(of: loginViewModel.session?.fullName) { _, newValue in
                // MCP idle-watchdog connected feed (cycle 436):
                // the analogue of ViewerHost wiring
                // McpRuntime.isSessionConnected.
                mcpBridge.sessionConnected = newValue != nil
                // Friends reset on account switch (c647):
                // no previous account's list leaks across.
                // Detach the base feed first (c648) so its
                // poll cannot re-ingest the old account.
                friendsFeed648.detach()
                friends647.reset()
                // Recovery feed detach on account switch
                // (c649): stop its poll and clear any
                // base-raised banner before setAccount
                // below clears the retry handler.
                recoveryFeed649.detach()
                // The bug reporter's session context follows
                // the login (mirror cycle 84, PR #20).
                refreshBugReporterContext()
                textModeSettingsStore.setAccount(newValue)
                appearanceStore.setAccount(newValue)
                accessibilityStore.setAccount(newValue)
                // Whole-UI font scaling (mirror cycle 144, pc
                // slice 6): the new account's stored scale
                // applies as the session window builds — the
                // login window becomes the session window in
                // place, so this walk covers it.
                _ = MacUiFontScale.applyToAllWindows(scale: accessibilityStore.settings.textScale)
                remapStore.setAccount(newValue)
                cameraModel.setAccount(newValue)
                directorModel.setAccount(newValue)
                minimapAdapter.setAccount(newValue)
                areaSearchAdapter.setAccount(newValue)
                paymentAdapter.setAccount(newValue)
                chatHistoryAdapter.setAccount(newValue)
                chatModernisationAdapter.setAccount(newValue)
                voiceProcessingStore.setAccount(newValue)
                recordingConsentStore.setAccount(newValue)
                languagePreferenceStore.setAccount(newValue)
                worldTools611.setAccount(newValue)
                sessionRecovery646.setAccount(newValue)
                // Session attach (mirror cycle 650): hand
                // the login's live ViewerSession owner to
                // the c648 friends feed and c649
                // recoveryState feed. Detach/reset above
                // already ran, and setAccount just cleared
                // the retry handler, so attach last -
                // c649 re-wires retryRecovery() for this
                // account. No owner / torn-down owner /
                // logout: policy says detach only and the
                // feeds keep their honest no-session
                // state. The session is DISCONNECTED
                // until connect(result:) lands; attaching
                // fabricates nothing.
                let attachOwner650 =
                    loginViewModel.liveSessionOwner
                if MacSessionAttach650.decide(
                    accountName: newValue,
                    hasLiveOwner: attachOwner650 != nil,
                    ownerTornDown:
                        attachOwner650?.isTornDown ?? true
                ) == .attach, let attachOwner650 {
                    friendsFeed648.attach(
                        session: attachOwner650.session,
                        selfName: MacSessionAttach650
                            .selfName(newValue),
                        into: friends647)
                    recoveryFeed649.attach(
                        session: attachOwner650.session,
                        into: sessionRecovery646)
                }
                omnifilterStore.setAccount(newValue)
                cmdLineStore.setAccount(newValue)
                aoStore.setAccount(newValue)
                aoAdapter.setAccount(newValue)
                // The AO selection follows the account switch at
                // once (same closure): the adapter's mirror was
                // cleared by setAccount, so applySettings loads
                // the new account's selected set into the core
                // and applies its enabled flag — the core never
                // serves the old account's set to the new login.
                aoAdapter.applySettings(aoStore.settings)
                // The photo studio follows the same login (U-53,
                // mirror cycle 53): the poser + photo stores and
                // the poser adapter point at the new account, and
                // the photo setup is pushed into the core — but
                // NO pose is applied (see the declaration above).
                poserStore.setAccount(newValue)
                poserAdapter.setAccount(newValue)
                photoStore.setAccount(newValue)
                poserAdapter.applyPhotoSettings(photoStore.settings)
                // The game controller follows the same login
                // (U-55, mirror cycle 56): the store + adapter
                // point at the new account, and the settings are
                // pushed into the core — but nothing is fed until
                // the session cycle attaches the adapter to a
                // live ViewerSession (see
                // `MacGameControlSessionAdapter.attach`).
                gameControlStore.setAccount(newValue)
                gameControlAdapter.setAccount(newValue)
                gameControlAdapter.applySettings(gameControlStore.settings)
                // The world-input settings follow the same login
                // (mirror cycle 78): the store points at the new
                // account. There is no adapter to push into yet
                // — the world view picks the values up on attach.
                worldInputStore.setAccount(newValue)
                // The movement control prefs follow the same
                // login (mirror cycle 338): the store points at
                // the new account. There is no adapter to push
                // into yet — the world view picks the values up
                // on attach.
                movementControlStore.setAccount(newValue)
                // The Quick Prefs live rows follow the same
                // login (mirror cycle 344): the adapter
                // re-seeds the hover from the new account
                // and resets the per-login state (Always Run,
                // sky, camera, rig) to the viewer defaults.
                // There is no adapter to push into yet — the
                // world view picks the values up on attach,
                // and the base verbs the staged sends need
                // (B344-1..B344-3) do not exist yet.
                quickPrefsAdapter.setAccount(newValue)
                // The D261 client-side AO profile follows the
                // same login (mirror cycle 339): the store
                // points at the new account. There is no
                // adapter to push into yet — the world view
                // picks the values up on attach, and the
                // adapter re-evaluates on profile change.
                clientAoStore.setAccount(newValue)
                // The chat-log transcript follows the same
                // login (mirror cycle 340): the adapter
                // re-reads the new account's transcript file
                // at once, and the live feed appends to it
                // once the session cycle attaches. Signed out
                // it holds no records and writes nothing.
                chatLogAdapter.setAccount(newValue)
                // The gamepad mapping follows the same login
                // (mirror cycle 123): the store points at the
                // new account. There is no adapter to push into
                // yet — the GCController binding picks the values
                // up on attach.
                gamepadMappingStore.setAccount(newValue)
                // The docked layout follows the same login
                // (mirror cycle 125, O2): the store points at
                // the new account, the old account's floating
                // windows die with its session, and that
                // account's layout file loads (or the defaults
                // when it has none). The default pack for a
                // fresh layout is the new account's appearance
                // layoutKey (mirror cycle 126, D126-O2-5) —
                // set before the load, so the store never
                // defaults a fresh layout to polished when Joe
                // picked another pack; a persisted layout
                // file's own packKey still wins.
                dockedLayoutStore.setDefaultPackKey(appearanceStore.settings.layoutKey)
                dockedLayoutStore.setAccount(newValue)
                // The viewer mode follows the same login (U-56,
                // mirror cycle 61): the store points at the new
                // account, and the session cycle loads that
                // account's file into the core on the next attach
                // (`loadStored`) — the adapter itself loads
                // nothing on an account switch, so the old
                // account's mode is never served to the new login.
                // The first-run flag the core clears on login is
                // persisted back by the session cycle's
                // `refreshAfterLogin` + `saveCoreText` call.
                viewerModeStore.setAccount(newValue)
                // The render settings follow the same login (U-57,
                // mirror cycle 62): the store points at the new
                // account, and the session cycle loads that
                // account's files into the core on the next attach
                // (`loadStoredExceptions` + `applySettings`) — the
                // adapter itself loads nothing on an account
                // switch, so the old account's settings are never
                // served to the new login.
                renderModeStore.setAccount(newValue)
                // Flush after login (spec §Shell duties 3): a
                // queued report from a crashed run goes out once
                // the viewer is back on the grid — never before
                // login, so a report is never sent for an account
                // that has not signed in. A logout does not flush.
                if newValue != nil {
                    Task { await diagnosticsCenter.flushIfEnabled() }
                }
            }
            // Flush at launch (spec §Shell duties 3): queued
            // reports from a crashed run go out first.
            .task {
                // The bug reporter's session context (mirror
                // cycle 84, PR #20): connection state + theme
                // for every capture from here on; the login
                // onChange below re-points it on each login.
                refreshBugReporterContext()
                // The self-update automatic check (mirror cycle
                // 76): once per launch, throttled to one network
                // hit per 6 h, fully silent — the controller's
                // `didRunAutoCheck` flag + the throttle make a
                // re-run of this task (login/session view swap)
                // a no-op.
                updateController.checkAuto()
                // The playback adapter reads entries from the
                // producer (mirror cycle 67): attach once here —
                // both calls are idempotent, so a re-run of this
                // task (login/session view swap) re-attaches the
                // same pair and re-applies the same settings.
                mediaPlaybackAdapter.attachProducer(objectMediaAdapter)
                mediaPlaybackAdapter.applySettings(mediaPlaybackStore.settings)
                // The background asset cache engine (mirror
                // cycle 120/121): attach the write-behind hooks
                // to every managed disk cache and start the
                // writer + periodic auto-purge monitor — once
                // per launch. `start()` is idempotent, so a
                // re-run of this task (login/session view swap)
                // is a no-op.
                backgroundAssetCacheEngine.start()
                // The macOS memory-pressure source (mirror
                // cycle 136, Android `a3349b9a`): the
                // DispatchSource delivers `.warning` /
                // `.critical` on its own queue and hops to the
                // main actor before calling this handler, so
                // the purge runs where the cache lives. The
                // handler releases uploaded textures not used
                // this frame at either level (the trunk's
                // non-aggressive tier); the critical tier's
                // meshes/materials/sounds + preview-mip trim
                // are still unwired (O-136-1, O-136-2) — the
                // source still delivers + counts critical
                // events, so the grading stays observable.
                memoryPressure.onPressure = { _ in
                    textureCache.handleMemoryPressure()
                }
                memoryPressure.start()
                await diagnosticsCenter.flushIfEnabled()
            }
            // MCP bridge teardown on app termination (cycle
            // 436): the macOS analogue of Android stopWithTask /
            // onTaskRemoved — clean shutdown, pref cleared.
            .onReceive(NotificationCenter.default.publisher(
                for: NSApplication.willTerminateNotification)) { _ in
                mcpBridge.handleAppTermination()
                // SwapChain teardown on app termination (cycle
                // 437): destroyAll every window coordinator
                // synchronously, cancelling deferred drains.
                swapChainSurfaces.handleAppTermination()
            }
            // The appearance store is the environment for the whole
            // main window: the login window reads it for its tint
            // and background, and the resolved light/dark polarity
            // drives the window's colour scheme (mirror cycle 35 —
            // layout packs + theme support). LCARS void forces dark
            // regardless of palette polarity, inside `resolved`.
            .environment(appearanceStore)
            // The bug reporter is the environment for the whole
            // main window too (mirror cycle 84, PR #20): the
            // login form's "Send bug report" button reads the
            // saved crash count from it, and the crash sheet
            // below reads the pending prompt from it.
            .environment(autoBugReporter)
            // The post-crash popup (mirror cycle 84, PR #20):
            // mounted once, here on the main window group, so
            // it shows on the login window AND in-session —
            // the trunk's `Root.kt` mounts the dialog whenever
            // the state is not DISCONNECTED. The binding's get
            // is the pure decision helper (pending crash, not
            // logging in, no overlay open); dismissing the
            // sheet dismisses the prompt ("Not now"), so it
            // never reappears for that crash.
            .sheet(isPresented: crashPromptBinding) {
                if let report = autoBugReporter.pendingCrashPrompt {
                    MacCrashDetectedView(report: report, reporter: autoBugReporter)
                }
            }
            .preferredColorScheme(appearanceStore.resolved.isLight ? .light : .dark)
            // External SLurl deep links (mirror cycle 74): the OS
            // delivers `secondlife://` / `sl://` / `hop://` URLs
            // here once the schemes are registered in
            // `Info.plist`. A disconnected link prefills the
            // login start location; a connected link queues the
            // confirm sheet below. Non-SLurl URLs are ignored
            // (`handleExternalSlurl` returns false).
            .onOpenURL { url in
                handleSlurlURL(url)
            }
            .sheet(item: $slurlDeepLink.pendingTeleportPrompt) { dest in
                MacExternalTeleportConfirmView(
                    destination: dest,
                    onCancel: { slurlDeepLink.dismissPendingTeleport() },
                    onConfirm: { confirmSlurlTeleport() })
            }
            // The confirmed L$ payment modal (mirror cycle 77):
            // presented whenever the adapter holds a target — a
            // resident from the session screen's balance pill or a
            // notice tap, an object from Area Search's Pay L$
            // action. The sheet is the modal; dismissing it
            // discards the draft and sends nothing.
            .sheet(item: $paymentAdapter.paymentTarget) { _ in
                MacPaymentModalView(adapter: paymentAdapter)
            }
            // The L$ balance & payments window (mirror cycle 77):
            // opened by the session screen's balance pill. Its
            // notices are tappable — tapping one re-opens the
            // payment modal for that notice's target.
            .sheet(isPresented: $paymentAdapter.showBalanceSheet) {
                MacBalanceAndPaymentsView(adapter: paymentAdapter)
            }
            // The self-update gate (mirror cycle 76): the
            // throttled automatic check runs in the launch
            // task above; this modifier pops the update
            // alert on the main window whenever the
            // controller reports one (available /
            // downloading / downloaded / failed). Idle /
            // checking / up-to-date show nothing here —
            // the Settings UPDATES pane carries those.
            .modifier(MacUpdateGateModifier(controller: updateController))
        }
        .windowResizability(.automatic)
        .defaultSize(width: 680, height: 480)
        .defaultPosition(.center)
        // The /lua console (U-59): its own resizable desktop window,
        // opened from the Window menu or the session screen. The
        // account comes from the login — nil until logged in, and the
        // console says so rather than running against nothing.
        WindowGroup(id: "macro-console") {
            MacroConsoleView(model: macroConsoleModel, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 640, height: 560)
        // The text-mode window (U-60): its own resizable desktop
        // window, opened from the Window menu or the session
        // screen. The account comes from the login — nil until
        // logged in, and the window says so rather than running
        // verbs against nothing.
        WindowGroup(id: "text-mode") {
            TextModeView(model: textModeModel, account: loginViewModel.session?.fullName, minimapAdapter: minimapAdapter)
        }
        .defaultSize(width: 640, height: 640)
        // The teleport window (mirror cycle 17): its own
        // resizable desktop window — the teleport progress panel
        // (phase, destination, attempt id, elapsed, Retry /
        // Cancel / Dismiss) — opened from the Teleport menu or
        // the session screen. The account comes from the login —
        // nil until logged in, and the panel says so rather than
        // offering teleports against nothing.
        WindowGroup(id: "teleport") {
            TeleportProgressView(adapter: teleportAdapter, account: loginViewModel.session?.fullName, resolvedTheme: appearanceStore.resolved)
                .padding(24)
                .frame(minWidth: 440, minHeight: 300)
        }
        .defaultSize(width: 480, height: 400)
        // The minimap window (U-79, mirror cycle 44): its own
        // resizable desktop window — the live minimap strip
        // (markers, zoom, WAYPOINT row, edge arrows) — opened
        // from the Window menu or the session screen. The
        // account comes from the login — nil until logged in,
        // and the window says so rather than drawing markers
        // against nothing. The M2 strip lives here until the
        // MAP tab lands; the M3 corner overlay over the 3D view
        // is specified-not-built.
        WindowGroup(id: "minimap") {
            MinimapView(adapter: minimapAdapter, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 560, height: 760)
        // The Area Search window (U-51, mirror cycle 50): its
        // own resizable desktop window — the search floater
        // (query form, results list with teleport-to /
        // derender / blacklist actions) + the Asset Blacklist
        // manager — opened from the Window menu. The account
        // comes from the login — nil until logged in, and the
        // window says so rather than searching against
        // nothing. The full Firestorm menu is NOT this chunk.
        WindowGroup(id: "area-search") {
            AreaSearchView(adapter: areaSearchAdapter, paymentAdapter: paymentAdapter, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 640, height: 720)
        // The World Tools window (mirror cycle 611): the
        // auxiliary window for the cycle-609 capability-
        // gated world tools, opened from the World Tools
        // menu. Resizable desktop window beside the world
        // window; while it is key, its capability snapshot
        // drives the menu bar. No base probe attached yet,
        // so it honestly reads pending / not-connected.
        // Copy is localized (cycle-608 contract): the
        // account locale is resolved through
        // MacLanguageResolver, nil pre-auth.
        WindowGroup(id: "world-tools") {
            MacWorldTools611View(
                adapter: worldTools611,
                accountLocale: loginViewModel.session == nil
                    ? nil
                    : MacLanguageResolver.resolve(
                        preference: languagePreferenceStore
                            .preference.language,
                        systemLanguage: macSystemLanguage()))
        }
        .defaultSize(width: 560, height: 640)
        // The voice-moderation window (U-62, mirror cycle 18):
        // its own resizable desktop window — the Nearby-voice
        // participant list with the "Moderation options" menu
        // (right-click / Ctrl-click / per-row Moderation button),
        // the self-mute banner, and the status line — opened
        // from the Moderation menu or the session screen. The
        // account comes from the login — nil until logged in,
        // and the window says so rather than showing a
        // participant list against nothing.
        WindowGroup(id: "voice-moderation") {
            VoiceModerationView(adapter: moderationAdapter, account: loginViewModel.session?.fullName)
                .padding(24)
                .frame(minWidth: 480, minHeight: 320)
        }
        .defaultSize(width: 560, height: 480)
        // The Director window (U-66, mirror cycle 33): its own
        // resizable desktop window — the timeline strip + window,
        // keyframe editor, playback controls, format bars +
        // rule-of-thirds preview, recorder seam — opened from the
        // Director menu. The account comes from the login — nil
        // until logged in, and the window says so for the
        // session-backed parts rather than offering playback
        // against nothing; track editing + file persistence work
        // without a session.
        WindowGroup(id: "director") {
            DirectorView(model: directorModel, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 780, height: 720)
        // The camera window (U-61): its own resizable desktop
        // window — the camera floater (cycle 11: zoom + FoV
        // sliders, Esc edit-cancel, mode row) — opened from the
        // Window menu or the session screen. The account comes
        // from the login — nil until logged in, and the window
        // says so rather than applying presets against nothing.
        WindowGroup(id: "camera") {
            CameraView(model: cameraModel, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 640, height: 680)
        // The live material editor window (design §6, Phase 4
        // shell; mirror cycle 60): the separate single-instance
        // `live_material_editor` floater, in its own resizable
        // desktop window — opened from the Window menu. The
        // model lives at the app level (see above); until a
        // session is attached and the session cycle resolves a
        // face, the window opens in its honest no-face state
        // and commits nothing.
        WindowGroup(id: "live-material-editor") {
            MaterialEditorView(model: materialEditorModel)
        }
        .defaultSize(width: 560, height: 760)
        // The message-rules window (U-65, mirror cycle 30): its
        // own resizable desktop window — the rule-set manager,
        // the rule list, the one-rule editor, and the filter-log
        // tab — opened from the Window menu or the Settings
        // CHAT pane. The account comes from the login — nil
        // until logged in, and the window says so for the
        // session-backed parts (log, notecards) rather than
        // showing them against nothing; rule editing + file
        // persistence work without a session.
        WindowGroup(id: "message-rules") {
            OmnifilterEditorView(store: omnifilterStore, model: omnifilterEditorModel, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 720, height: 560)
        // The chat-history window (U-54, mirror cycle 55): its
        // own resizable desktop window — the stitched
        // conversation for one resident (service rows the live
        // flow does not already cover, interleaved with this
        // login's live 1:1 messages by timestamp, oldest-first)
        // with search, a "Load older" page button, and the
        // transcript-consent toggle — opened from the Chat menu
        // or the session screen. The account comes from the
        // login — nil until logged in, and the window says so
        // rather than showing history against nothing; on a grid
        // without the caps (the local OpenSim) it says nothing
        // was fetched. The per-resident CSV archive is the
        // durable half and is read back after login.
        WindowGroup(id: "chat-history") {
            ChatHistoryView(adapter: chatHistoryAdapter, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 680, height: 720)
        // The chat-log window (mirror cycle 340, the
        // ChatLogStore half of Android a60b1d1c): the
        // per-account transcript — local chat, IMs, and
        // group messages as they arrived live, plus
        // everything the transcript file already held —
        // with a channel picker, search, plain-text
        // export through a Save panel, and Reveal in
        // Finder — opened from the Chat menu or the
        // session screen. The account comes from the
        // login — nil until logged in, and the window
        // says so rather than showing a log against
        // nothing. The file is the durable half and is
        // read back after login.
        WindowGroup(id: "chat-log") {
            MacChatLogView(adapter: chatLogAdapter, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 720, height: 560)
        // The presence window (mirror cycle 343, the
        // PresenceAndLogsUi half of Android a60b1d1c):
        // Online / Away / Busy status, the Away + Busy
        // auto-reply messages, and the Busy teleport
        // auto-decline — as a desktop window, opened
        // from the Window menu or the session screen's
        // presence button. The messages save now; the
        // live auto-reply / decline arm waits on the
        // base presence surface (B343-2 / B343-3),
        // and the window says so. The Away / Busy
        // animations apply while connected.
        WindowGroup(id: "presence") {
            MacPresenceSettingsView(adapter: presenceAdapter)
        }
        .defaultSize(width: 560, height: 600)
        // The Switch Alt window (mirror cycle 343, the
        // AltAccountSwitcherDialog third of the same
        // file): the quick presence picker + the saved
        // accounts (cycle 341) with Switch / Remove —
        // as a desktop window, opened from the Window
        // menu. Switch logs out first when a session
        // is live, then auto-logs-in when the Keychain
        // hash exists and the grid's ToS is accepted.
        WindowGroup(id: "alt-switcher") {
            MacAltAccountSwitcherView(adapter: presenceAdapter, loginViewModel: loginViewModel)
        }
        .defaultSize(width: 600, height: 560)
        // The Quick Prefs window (mirror cycle 344, the
        // QuickPrefsDrawer third of Android a60b1d1c):
        // the drawer's five sections (Presence ·
        // Movement & Controls · Camera Presets · Sky &
        // Lighting · Graphics & Performance) as a
        // desktop panel window. The drawer is an
        // in-world tool on Android; there is no world
        // view on macOS yet, so this window IS the
        // mount now — the view is standalone so the
        // future world view can embed it (M3). NOT
        // disabled without a session (the Upload Asset
        // precedent): the persisted prefs work signed
        // out and the live rows show their no-session
        // state. 560×680 fits all five sections with
        // the status line without crowding.
        WindowGroup(id: "quick-prefs") {
            MacQuickPrefsView(
                movementStore: movementControlStore,
                graphicsStore: graphicsQualityStore,
                presenceAdapter: presenceAdapter,
                quickPrefsAdapter: quickPrefsAdapter
            )
            .onAppear {
                graphicsQualityStore.setAccount(loginViewModel.session?.fullName)
                quickPrefsAdapter.setAccount(loginViewModel.session?.fullName)
            }
        }
        .defaultSize(width: 560, height: 680)
        // The Groups window (PR #5, mirror cycle 82): group
        // chat sessions as a desktop source-list / detail
        // window, group notices as list / detail / compose, and
        // interactive pending offer cards — keyboard-first
        // (Tab order, Return to send, Escape to close). It reads
        // the same group-chat adapter the session cycle attaches
        // the live ViewerSession to once a session exists; until
        // then it shows the no-session state. 900×640 fits the
        // sidebar + transcript + notices panel without crowding.
        WindowGroup(id: "groups") {
            MacGroupChatView(adapter: groupChatAdapter, snoozeStore: chatModernisationAdapter.snoozeStore)
        }
        .defaultSize(width: 900, height: 640)
        // The Friends window (mirror cycle 647, G-638M-1):
        // own-name header stacked full panel width with
        // actions underneath, segmented bar scrolling by
        // panel width (policy638), native list. Resizable
        // desktop window, not a sheet; 420x560 default.
        WindowGroup(id: "friends") {
            MacFriends647View(
                adapter: friends647,
                account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 420, height: 560)
        // The Inventory window (PR #15, mirror cycle 83): the
        // same inventory adapter the session cycle attaches the
        // live ViewerSession to once a session exists; until
        // then it shows the no-session state. 1000×680 fits the
        // folder source list + contents detail + search without
        // crowding. The notecard reader's SLurl chips set the
        // app-level `slurlDeepLink.pendingTeleportPrompt`, and
        // the app's existing confirm sheet asks before
        // teleporting.
        // The Places window (mirror cycle 673, Android PR
        // #1093): Favorites / Landmarks / History as its own
        // resizable desktop window over the shared inventory
        // adapter — mouse + keyboard (select, Return/double-
        // click teleport, Delete trash sheet, context menu),
        // opened from the Teleport menu. History feed and
        // Destinations URL are not wired on macOS yet.
        WindowGroup(id: "places") {
            MacPlaces673View(adapter: inventoryAdapter)
        }
        .defaultSize(width: 720, height: 560)
        // Event Reminders window (mirror cycle 678, Android
        // PR #1098): scheduled event teleport reminders as
        // their own resizable desktop window; Teleport goes
        // through the existing SLURL confirm prompt.
        WindowGroup(id: "event-reminders") {
            MacEventReminders678View(
                store: eventReminderStore
            ) { slurl in
                slurlDeepLink.handleExternalSlurl(
                    slurl,
                    isConnected: loginViewModel.session != nil)
            }
        }
        .defaultSize(width: 640, height: 440)
        WindowGroup(id: "inventory") {
            MacInventoryView(adapter: inventoryAdapter, slurlDeepLink: slurlDeepLink)
        }
        .defaultSize(width: 1000, height: 680)
        // The Upload Asset window (mirror cycle 120/121):
        // the asset-upload studio as its own resizable
        // desktop window — the macOS translation of the
        // trunk's `MeshUploadDialog` sheet (a phone dialog
        // becomes a desktop window, like Inventory). It
        // reads the same upload adapter the session cycle
        // attaches the live ViewerSession to once a session
        // exists; until then it shows the no-session state
        // with offline conversion + local .glb save still
        // available. 1000×680 fits the two-pane studio
        // (selection + metadata) without crowding.
        WindowGroup(id: "asset-upload") {
            MacAssetUploadView(
                model: MacAssetUploadViewModel(gltfCache: cacheManager.gltfAssets),
                adapter: assetUploadAdapter)
        }
        .defaultSize(width: 1000, height: 680)
        // The docked floating panels (O2, mirror cycle 125): one
        // resizable desktop window per floating panel id — floating
        // panels are separate windows on macOS, never dialogs inside
        // the session window (D125-O2-10). The store owns which ids
        // are open; this scene renders one window per id, with the
        // same provider the docked root uses. Each window's frame
        // comes from the model's float rect through the AppKit
        // applier installed in the floating view (mirror cycle 126,
        // O-O2-2, D126-O2-1..D126-O2-4); `.defaultSize` below is
        // only the pre-frame size, replaced as soon as the
        // applier runs.
        WindowGroup(id: "docked-floating", for: String.self) { panelId in
            MacDockedFloatingPanelView(store: dockedLayoutStore, panelId: panelId)
        }
        .defaultSize(width: 480, height: 360)
        // The create-account window (U-64, mirror cycle 20): its
        // own resizable desktop window — a WKWebView hosting
        // Linden's JoinURL page with the SLapp bridge interceptor
        // — opened from the login screen's CREATE ACCOUNT button
        // or the Account menu. `Window` (not `WindowGroup`) is
        // the single-instance shape: a second open focuses the
        // existing window, it never opens a second one (the
        // official floater is single-instance). 1024×768 is the
        // official `floater_join.xml` reference size; the window
        // is resizable, and the page owns its own scrolling.
        // The prefill lands in the shared login view model, so
        // the user then logs in normally from the login window.
        Window(id: "create-account") {
            MacJoinView(loginViewModel: loginViewModel)
        }
        .defaultSize(width: 1024, height: 768)
        .defaultPosition(.center)
        // The Settings window (U-60): SwiftUI's Settings scene —
        // the menu-bar Settings window, ⌘, for free. The text-mode
        // pane is its first pane, the camera pane (U-61) its
        // second, the LOD pane (mirror cycle 14, design §6) its
        // third, the voice-processing pane (U-62, mirror cycle
        // 18) its fourth, the privacy pane (U-67, mirror cycle
        // 22) its fifth, the graphics pane (U-68, mirror cycle
        // 23) its sixth, the language pane (U-63, mirror cycle
        // 24) its seventh, the shadows pane (E-3 spot shadows,
        // mirror cycle 25) its eighth, the network pane (U-69,
        // mirror cycle 28) its ninth, the chat pane (U-65
        // Omnifilter + CmdLine, mirror cycle 30) its tenth, and
        // the bug-reports pane (Joe's Dec 1, 2026 order, mirror
        // the bug-reports pane (Joe's Dec 1, 2026 order, mirror
        // cycle 34) its eleventh, the appearance pane (layout
        // packs + theme support, mirror cycle 35) its twelfth,
        // and the accessibility pane (U-74, mirror cycle 43) its
        // thirteenth, and the glow pane (E-5 glow/bloom, mirror
        // cycle 45) its fourteenth: the animesh pane (U-58) and
        // the macro pane (U-59) were written waiting for this
        // window and wire in when their stores gain a `setAccount`
        // like this one's — a follow-up, not this chunk. The
        // graphics pane's first content was the U-68 MOTION
        // SMOOTHING sub-section (visible-but-disabled in M2);
        // mirror cycle 116 landed the renderer rows above it
        // (Quality & Speed slider, saved presets, Battery Saver,
        // V-Sync, custom General settings — Android 6bb511b5's
        // render-settings half, translated; the LOD factor, ARC,
        // shadows, glow and dynamic sky stay in their own panes,
        // D116-8). The Shadows pane is its own tab for now, the LOD
        // precedent — the Shadows row moves into the Graphics
        // pane with the M3 renderer prefs, and the Glow pane
        // follows it there.
        Settings {
            TabView(selection: $settingsPaneSelection676) {
                MacSettingsSearchPane676(
                    selection: $settingsPaneSelection676)
                    .tag("search")
                    .tabItem { Text("Search") }
                TextModeSettingsView(store: textModeSettingsStore)
                    .onAppear {
                        textModeSettingsStore.setAccount(loginViewModel.session?.fullName)
                    }
                    .tag("text-mode")
                    .tabItem { Text("Text Mode") }
                CameraSettingsView(store: cameraModel.store, onChange: { _ in
                    cameraModel.pushStoreSettings()
                })
                .onAppear {
                    cameraModel.setAccount(loginViewModel.session?.fullName)
                }
                .tag("camera")
                .tabItem { Text("Camera") }
                LodSettingsView(store: lodSettingsStore, onChange: { settings in
                    // The Prefs wiring follow-up from cycle 13:
                    // the factor the user sets is the factor the
                    // adapter resolves with. Draw distance and
                    // the overlay toggle have no live consumer
                    // yet (no world view, no C-ABI surface —
                    // spec §6), so they persist only, until then.
                    lodAdapter.lodFactor = settings.lodFactor
                })
                .tag("lod")
                .tabItem { Text("LOD") }
                VoiceProcessingSettingsView(store: voiceProcessingStore, onChange: { settings in
                    // The session cycle's apply path (U-62): the
                    // engine applies these at join and on update
                    // — the APM itself is the engine's (U-32's
                    // half). Until a live session exists the
                    // staging is a no-op and the settings persist
                    // only.
                    moderationAdapter.stageVoiceProcessingSettings(settings)
                })
                .onAppear {
                    voiceProcessingStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("voice-processing")
                .tabItem { Text("Voice Processing") }
                RecordingConsentSettingsView(store: recordingConsentStore, adapter: recordingConsentAdapter, onChange: { consent in
                    // The session cycle's push seam (U-67): the
                    // adapter pushes the new value into the live
                    // session when its handler is attached (B8.17
                    // `lp_set_recording_consent`); until then the
                    // push is staged and the consent persists only.
                    recordingConsentAdapter.pushNow(consent: consent.recordingConsent)
                })
                .onAppear {
                    recordingConsentStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("privacy")
                .tabItem { Text("Privacy") }
                // The GRAPHICS tab (mirror cycle 116): the
                // graphics-quality sections (Quality & Speed
                // slider, saved presets, Battery Saver, V-Sync,
                // custom General settings — Android 6bb511b5's
                // render-settings half, translated) sit above
                // the motion-smoothing sub-section, the M3 note
                // in MotionInterpolation.swift. The LOD factor,
                // ARC, shadows, glow and dynamic sky stay in
                // their own panes (D116-8) — this tab does not
                // duplicate them. No renderer consumes these
                // values yet, so the tab persists only until the
                // renderer cycle wires it in.
                Form {
                    // The 3D RENDER ENGINE section (mirror cycle
                    // 177, Android 24c0ee3 backend selector): the
                    // Metal backend row + live capability status
                    // surface, above the graphics-quality
                    // sections — the trunk's "3D Render Engine"
                    // block at the top of its Graphics panel.
                    MacRenderBackendSettingsSections(store: renderBackendStore)
                    GraphicsQualitySettingsSections(store: graphicsQualityStore, onChange: { _ in
                        // No live consumer yet — the settings
                        // persist only (the LOD precedent). The
                        // session adapter wiring lands with the
                        // renderer cycle.
                    })
                    MotionSmoothingSettingsSections(display: MacMotionInterpolationSettings.viewerDefaults)
                }
                .formStyle(.grouped)
                .frame(minWidth: 420, minHeight: 640)
                .onAppear {
                    graphicsQualityStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("graphics")
                .tabItem { Text("Graphics") }
                LanguageSettingsView(store: languagePreferenceStore, adapter: languageAdapter, onChange: { preference in
                    // The session cycle's push seam (U-63): the
                    // adapter pushes the new value into the live
                    // session when its handler is attached — until
                    // then the push is staged and the preference
                    // persists only.
                    languageAdapter.pushNow(preference: preference)
                })
                .onAppear {
                    languagePreferenceStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("language")
                .tabItem { Text(macLocalizedString("macos.language.title")) }
                ShadowDetailSettingsView(store: shadowDetailSettingsStore, onChange: { _ in
                    // The session cycle's apply path (E-3 spot
                    // shadows, mirror cycle 25; E-7 sun shadows,
                    // mirror cycle 39): the cycle pushes the value
                    // into the session adapter's `shadowDetail`
                    // when a session exists (the LOD `lodFactor`
                    // pattern), and the adapter's `sunShadowSync`
                    // resolves the 4-split CSM state from it.
                    // There is no app-level punctual-light adapter
                    // yet, so until a session exists the setting
                    // persists only — the LOD draw-distance
                    // precedent.
                    // The closure body is intentionally empty
                    // until that wiring lands.
                })
                .tag("shadows")
                .tabItem { Text("Shadows") }
                // The NETWORK pane (U-69 streaming, mirror cycle
                // 28): Maximum Bandwidth DISABLED (no base
                // throttle); Disk Cache Capacity now shows the
                // stored cache budget (mirror cycle 75 — the
                // persistent-cache claim landed at shell level),
                // read-only from the cache store. The CACHE pane
                // is where the budget is set.
                NetworkSettingsView(cacheStore: cacheSettingsStore)
                .tag("network")
                .tabItem { Text("Network") }
                // The CACHE pane (mirror cycle 75): total budget
                // slider + presets, per-bucket toggles + Clear,
                // Clear All, and the Keychain saved-passwords
                // panel. The pane reads the app-level cache store
                // + manager + streaming controller; the saved
                // password count comes from the login view
                // model's saved accounts that hold a Keychain
                // hash, and clearing removes the hashes only
                // (profiles stay).
                CacheSettingsView(
                    store: cacheSettingsStore,
                    manager: cacheManager,
                    controller: streamingCacheController,
                    savedPasswordCount: { [loginViewModel] in
                        loginViewModel.savedAccounts.filter { account in
                            MacKeychainStore.passwordHash(account: account.fullName) != nil
                        }.count
                    },
                    onClearSavedPasswords: { [loginViewModel] in
                        for account in loginViewModel.savedAccounts {
                            MacKeychainStore.removePasswordHash(account: account.fullName)
                        }
                    })
                .tag("cache")
                .tabItem { Text("Cache") }
                // The CHAT pane (U-65 Omnifilter + CmdLine,
                // mirror cycle 30): the two master toggles +
                // the CmdLine word list + the link into the
                // editor window. The toggles are
                // visible-but-disabled until a session attaches
                // (the pane says so); the word list is
                // display-only — renaming a word is a follow-up.
                // The pane's onChange closures are the session
                // cycle's push seam (the LOD `lodFactor`
                // pattern): until a session exists the settings
                // persist only.
                OmnifilterSettingsView(
                    omnifilterStore: omnifilterStore,
                    cmdLineStore: cmdLineStore,
                    sessionAttached: omnifilterEditorModel.sessionAttached,
                    onOmnifilterChange: { settings in
                        omnifilterEditorModel.applySettings(settings)
                    },
                    onCmdLineChange: { _ in
                        // The CmdLine adapter's push seam (the
                        // session cycle attaches it the same way
                        // as the Omnifilter one); until then the
                        // closure body is intentionally empty.
                    }
                )
                .onAppear {
                    omnifilterStore.setAccount(loginViewModel.session?.fullName)
                    cmdLineStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("chat")
                .tabItem { Text("Chat") }
                // The BUG REPORTS pane (Joe's Dec 1, 2026 order,
                // mirror cycle 34): the "Send bug reports to
                // Tinker automatically" toggle (default ON) +
                // the endpoint override field + the queued
                // count + the "Send bug report now" MANUAL
                // button with its optional note. The pane reads
                // the same diagnostics center the crash handler
                // and the Help menu share.
                DiagnosticsSettingsView(center: diagnosticsCenter, store: diagnosticsCenter.settings, reporter: autoBugReporter)
                .tag("bug-reports")
                .tabItem { Text("Bug Reports") }
                // The APPEARANCE pane (mirror cycle 35, layout packs
                // + theme support): the 12 layout packs × 51 colour
                // packs picker, keyboard-first (radio groups +
                // segmented family filter), per-account persistence.
                // The pane reads the same appearance store the main
                // window's colour scheme and the login window read.
                // A layout-pack pick switches the live docked root
                // (mirror cycle 131, O5, D131-O5-4): the onChange
                // hands the new pack to the docked store's
                // switchPack, which loads that pack's stored state
                // (per-pack memory, D-O5-3) or its defaults on first
                // use — not the cycle-126 applyPack, which only
                // re-geometrised the CURRENT pack's state. The
                // trunk has no such call site (its docked window is
                // built once from `AppConfig.load().layoutKey`), so
                // this wiring is macOS-first (D126-O2-5). A
                // palette-only pick no-ops the switch (the key is
                // unchanged) and only re-themes.
                AppearanceSettingsView(store: appearanceStore, onChange: { settings in
                    dockedLayoutStore.switchPack(
                        settings.layoutKey, paletteKey: settings.paletteKey)
                })
                .onAppear {
                    appearanceStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("appearance")
                .tabItem { Text("Appearance") }
                // The ACCESSIBILITY pane (mirror cycle 43, U-74
                // accessibility pack): text size, colourblind
                // preset, high contrast (disabled — no Ktheme
                // variant minted), reduce motion, the keyboard
                // remap editor, comfort field of view, and the
                // honest captions / screen-reader rows.
                // Keyboard-first, per-account persistence. The
                // pane reads the app-level accessibility +
                // appearance + camera + remap stores.
                AccessibilitySettingsView(
                    store: accessibilityStore,
                    appearanceStore: appearanceStore,
                    cameraStore: cameraModel.store,
                    remapStore: remapStore,
                    onChange: { settings in
                        // Whole-UI font scaling (mirror cycle
                        // 144, pc slice 6): a scale pick applies
                        // live to every open window at once —
                        // the picker and the stepper both write
                        // through this closure.
                        _ = MacUiFontScale.applyToAllWindows(scale: settings.textScale)
                    }
                )
                .onAppear {
                    accessibilityStore.setAccount(loginViewModel.session?.fullName)
                    remapStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("accessibility")
                .tabItem { Text("Accessibility") }
                // The GLOW pane (mirror cycle 45, E-5 glow/bloom):
                // the enabled toggle, strength, blur iterations,
                // and glow resolution — plus the viewer values
                // carried, not applied (minimum luminance 9999
                // inert, width with no knob, noise dropped, HDR
                // off, the extract weights). Keyboard-first,
                // per-machine persistence (the LOD precedent).
                // The pane reads the app-level glow store; its
                // onChange is the session cycle's push seam (the
                // LOD `lodFactor` pattern): until a session
                // exists the settings persist only.
                GlowSettingsView(store: glowSettingsStore, onChange: { _ in
                    // The session cycle's apply path (E-5): the
                    // cycle pushes the value into the session
                    // adapter's `settings` when a session exists.
                    // There is no app-level glow adapter yet, so
                    // until a session exists the setting persists
                    // only — the LOD draw-distance precedent.
                    // The closure body is intentionally empty
                    // until that wiring lands.
                })
                .tag("glow")
                .tabItem { Text("Glow") }
                // The AURORA pane (mirror cycle 181, aurora /
                // god rays — Android c6c98df0): the god-ray
                // toggle + intensity, the sky-aurora toggle +
                // intensity, the session-only force-preview
                // toggle, the fog-density multiplier, and the
                // bloom strength (disabled while glow is off),
                // plus the progressive-avatar-load-in toggle
                // (stored, not yet enforced — F181-B5).
                // Keyboard-first, per-machine persistence (the
                // LOD precedent). The pane reads the app-level
                // aurora store; its onChange is the session
                // cycle's push seam (the LOD `lodFactor`
                // pattern): until a session exists the settings
                // persist only.
                AuroraSettingsView(
                    store: auroraSettingsStore,
                    glowOn: glowSettingsStore.settings.enabled,
                    onChange: { _ in
                        // The session cycle's apply path: the
                        // cycle pushes the value into the
                        // session adapter's `settings` when a
                        // session exists. There is no app-level
                        // aurora adapter yet, so until a session
                        // exists the setting persists only — the
                        // LOD draw-distance precedent. The
                        // closure body is intentionally empty
                        // until that wiring lands.
                    })
                .tag("aurora")
                .tabItem { Text("Aurora") }
                // The ADAPTIVE OPTIMIZATION pane (mirror
                // cycle 185, Android c6c98df0 pipeline
                // remainder): the governor enable toggle,
                // the target frame-rate stepper, and the
                // tier status line. Keyboard-first,
                // per-machine persistence (the LOD
                // precedent). The pane reads the app-level
                // adaptive-optimization store; its onChange
                // is the session cycle's push seam (the LOD
                // `lodFactor` pattern): until a session
                // exists the settings persist only.
                AdaptiveOptimizationSettingsView(
                    store: adaptiveOptimizationStore,
                    onChange: { _ in
                        // The session cycle's apply path: the
                        // cycle pushes the value into the
                        // session adapter when a session exists.
                        // There is no app-level
                        // adaptive-optimization adapter yet, so
                        // until a session exists the setting
                        // persists only — the LOD draw-distance
                        // precedent. The closure body is
                        // intentionally empty until that wiring
                        // lands.
                    })
                .tag("adaptive-optimization")
                .tabItem { Text("Adaptive Optimization") }
                // The ANIMATION OVERRIDE pane (mirror cycle 52,
                // U-52 built-in multi-track AO): the enable
                // toggle, the set picker, next/previous-stand
                // cycling, and the current-state + playing
                // read-out. Keyboard-first, per-account
                // persistence. The pane reads the app-level AO
                // store + adapter; its onChange is the session
                // cycle's push seam (the LOD `lodFactor`
                // pattern): until a session exists the selection
                // persists only, and `applySettings` pushes it
                // on attach.
                AnimationOverrideSettingsView(store: aoStore, adapter: aoAdapter, onChange: { settings in
                    aoAdapter.applySettings(settings)
                })
                .onAppear {
                    aoStore.setAccount(loginViewModel.session?.fullName)
                    aoAdapter.setAccount(loginViewModel.session?.fullName)
                    aoAdapter.applySettings(aoStore.settings)
                }
                .tag("animation-override")
                .tabItem { Text("Animation Override") }
                // The POSER pane (mirror cycle 53, U-53 photo
                // studio): the bone picker + precise numeric
                // steppers, mirror / copy / swap, undo / redo /
                // T-pose, pose files, presets, and the legacy
                // pose animation. Keyboard-first, per-account
                // persistence. The pane reads the app-level poser
                // store + adapter; its actions call the adapter's
                // verbs directly (like the AO pane's Cycle
                // buttons), and nothing is auto-applied on login
                // — a pose is loaded only when the user asks.
                PoserSettingsView(store: poserStore, adapter: poserAdapter)
                .onAppear {
                    poserStore.setAccount(loginViewModel.session?.fullName)
                    poserAdapter.setAccount(loginViewModel.session?.fullName)
                }
                .tag("poser")
                .tabItem { Text("Poser") }
                // The PHOTO TOOLS pane (mirror cycle 53, U-53
                // photo studio): depth of field, lens flare,
                // vignette, black & white, motion blur, and
                // shadow distance decoupled from draw distance.
                // Keyboard-first, per-account persistence. The
                // pane reads the app-level photo store; its
                // onChange is the session cycle's push seam (the
                // LOD `lodFactor` pattern): until a session
                // exists the setup persists only, and
                // `applyPhotoSettings` pushes it on attach.
                // The GAME CONTROLLER pane (mirror cycle 56,
                // U-55) is the fifteenth: enable, default mode,
                // sensitivity, per-axis dead zones + inversion,
                // send-to-server, per-action rumble, sit
                // target, live status + axis readout, default
                // button map. The VIEWER MODE pane (mirror cycle
                // 61, U-56) is the sixteenth: the Simplified /
                // Extended picker, the draw distance and camera
                // tuning the active mode carries, the first-run
                // status, and the grid's first_login flag shown
                // separately from the install flag.
                PhotoToolsSettingsView(store: photoStore, adapter: poserAdapter, onChange: { settings in
                    poserAdapter.applyPhotoSettings(settings)
                })
                .onAppear {
                    photoStore.setAccount(loginViewModel.session?.fullName)
                    poserAdapter.setAccount(loginViewModel.session?.fullName)
                    poserAdapter.applyPhotoSettings(photoStore.settings)
                }
                .tag("photo-tools")
                .tabItem { Text("Photo Tools") }
                // The GAME CONTROLLER pane (mirror cycle 56, U-55
                // game controller / joystick support): the enable
                // toggle, the default-mode picker, sensitivity,
                // per-axis dead zones + inversion, the
                // send-to-server toggle, the per-action rumble
                // toggles, the sit-target UUID field + Sit button,
                // the live status + axis readout, and the default
                // button map. Keyboard-first, per-account
                // persistence. The pane reads the app-level
                // game-control store + adapter; its onChange is
                // the session cycle's push seam (the LOD
                // `lodFactor` pattern): until a session exists
                // the settings persist only, and `applySettings`
                // pushes them on attach.
                GameControlSettingsView(store: gameControlStore, adapter: gameControlAdapter, onChange: { settings in
                    gameControlAdapter.applySettings(settings)
                })
                .onAppear {
                    gameControlStore.setAccount(loginViewModel.session?.fullName)
                    gameControlAdapter.setAccount(loginViewModel.session?.fullName)
                    gameControlAdapter.applySettings(gameControlStore.settings)
                }
                .tag("game-controller")
                .tabItem { Text("Game Controller") }
                // The CONTROLS pane (mirror cycle 78, PR #17
                // world HUD a11y + input focus): the input-split
                // toggles (keyboard / controller on-off), the
                // sensitivity + axes sliders, the invert toggles,
                // and the two pointer-split options (capture on
                // world drag, Escape releases capture).
                // Keyboard-first, per-account persistence. The
                // pane reads the app-level world-input store; its
                // onChange is the session cycle's push seam (the
                // LOD `lodFactor` pattern): until the world view
                // exists the settings persist only, and the focus
                // controller picks them up on attach.
                MacWorldInputSettingsView(store: worldInputStore, onChange: { _ in
                    // The session cycle's apply path: the focus
                    // controller reads the store when the world
                    // view attaches. Until then the closure body
                    // is intentionally empty.
                })
                .onAppear {
                    worldInputStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("controls")
                .tabItem { Text("Controls") }
                // The MOVEMENT pane (mirror cycle 338, the
                // Android movement preferences +
                // VirtualTouchJoystick): the control-style
                // picker (D-Pad / Touch Joystick), the
                // joystick horizontal-mode picker (Turn /
                // Strafe), and a live joystick preview that
                // resolves drags. Keyboard-first, per-account
                // persistence. The pane reads the app-level
                // movement-control store; the joystick feed
                // (`MacJoystickFeed.axes` +
                // `feedGameControlInput`) picks the values up
                // when the world view lands.
                MacMovementControlSettingsView(
                    store: movementControlStore,
                    theme: appearanceStore.resolved)
                .onAppear {
                    movementControlStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("movement")
                .tabItem { Text("Movement") }
                // The ANIMATION OVERRIDER pane (mirror cycle
                // 339, the D261 client-side AO from Android
                // a60b1d1c): the master toggle, the set picker
                // + create / delete, the stand-cycle stepper +
                // shuffle + override-sits, the 13-slot picker
                // with the assigned animations and inline
                // "Playing now" feedback, and the live runtime
                // read-out. Keyboard-first, per-account
                // persistence (AoCodec line records under
                // Application Support/Linkpoint/ClientAo/).
                // NOT the U-52 Animation Override pane — a
                // separate overrider with its own model. The
                // pane reads the app-level client-AO store +
                // adapter; its mutations re-evaluate the live
                // session through the adapter (the LOD
                // `lodFactor` pattern): until a session exists
                // the values persist only, and the adapter
                // pushes them on attach.
                MacClientAoSettingsView(
                    store: clientAoStore,
                    adapter: clientAoAdapter)
                .onAppear {
                    clientAoStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("animation-overrider")
                .tabItem { Text("Animation Overrider") }
                // The CONTROLLER MAPPING pane (mirror cycle 123,
                // the Android gamepad controller mapping
                // visualizer): the preset picker, the left-stick
                // mode picker, and the interactive controller
                // diagram with the rebind sheet. Keyboard-first,
                // per-account persistence. The pane reads the
                // app-level gamepad-mapping store; the invert
                // flags come from the Controls pane's store (the
                // right-stick role line). There is no adapter
                // yet — the live GCController binding is the
                // follow-up — so the pane's values persist only,
                // and the binding picks them up on attach.
                MacGamepadMappingView(
                    store: gamepadMappingStore,
                    invertLookX: worldInputStore.settings.invertLookX,
                    invertLookY: worldInputStore.settings.invertLookY)
                .onAppear {
                    gamepadMappingStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("controller-mapping")
                .tabItem { Text("Controller Mapping") }
                // The VIEWER MODE pane (mirror cycle 61, U-56
                // simplified / onboarding mode): the mode picker
                // (Simplified / Extended), the draw distance and
                // camera tuning the active mode carries, the
                // first-run status, and the grid's first_login
                // flag shown separately from the install flag.
                // Keyboard-first, per-account persistence. The
                // pane reads the app-level viewer-mode store +
                // adapter; its onChange is the session cycle's
                // push seam (the LOD `lodFactor` pattern): until
                // a session exists the mode persists only, and
                // `loadStored` pushes it on attach.
                ViewerModeSettingsView(store: viewerModeStore, onChange: { state in
                    viewerModeAdapter.setMode(state.mode)
                }, loginFirstLogin: loginViewModel.session?.firstLogin)
                .onAppear {
                    viewerModeStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("viewer-mode")
                .tabItem { Text("Viewer Mode") }
                // The RENDER MODE pane (mirror cycle 62, U-57
                // render-others-as / avatar-complexity management):
                // the complexity mode + cap, the non-impostor
                // count, the render-time limit, the friends
                // toggles, the nearby exceptions, the five-mode
                // Render-Others-As switch, the imposter / jelly
                // toggles, and the region report read-out.
                // Keyboard-first, per-account persistence. The
                // pane reads the app-level render-mode store +
                // adapter; its onChange is the session cycle's
                // push seam (the U-56 precedent): until a session
                // exists the settings persist only, and
                // `loadStoredExceptions` + `applySettings` push
                // them on attach.
                RenderModeSettingsView(store: renderModeStore, adapter: renderModeAdapter, onChange: { settings in
                    renderModeAdapter.applySettings(settings)
                })
                .onAppear {
                    renderModeStore.setAccount(loginViewModel.session?.fullName)
                }
                .tag("render-mode")
                .tabItem { Text("Render Mode") }
                // Object-media auto-play (design §6, Phase 5
                // playback, mirror cycle 67): the two flags the
                // entry's auto_play ANDs with. Per-install
                // (UserDefaults), not per-account — the trunk's
                // Prefs is one SharedPreferences per install.
                // The onChange is the session cycle's push seam
                // (the U-56 precedent): until a session exists
                // the settings persist only, and `applySettings`
                // pushes them into the playback adapter on change
                // and on attach.
                MediaPlaybackSettingsView(store: mediaPlaybackStore, onChange: { settings in
                    mediaPlaybackAdapter.applySettings(settings)
                })
                .tag("media")
                .tabItem { Text("Media") }
                // The UPDATES pane (mirror cycle 76, self-update):
                // the installed version line, the manual "Check
                // for Updates" button (ignores the 6 h throttle
                // + the skip list), and the inline checking /
                // up-to-date / downloading / failed line. An
                // available update surfaces through the gate
                // popup on the main window, not in the pane.
                // Keyboard-first, per-machine persistence (the
                // LOD precedent — the trunk's Prefs is one
                // SharedPreferences per install).
                MacUpdateSettingsView(controller: updateController)
                .tag("updates")
                .tabItem { Text("Updates") }
                // The LOCAL REGION pane (Android PR #23, mirror
                // cycle 180): the on-device single-region
                // simulator's hosting controls — the run toggle,
                // the Device only / Share on Wi-Fi/LAN picker,
                // the login URL + invite code with Copy buttons,
                // and the live status line. Keyboard-first,
                // per-install persistence (the trunk's Prefs is
                // one SharedPreferences per install). The pane
                // reads the app-level local-region store; the
                // server start itself is the base follow-up
                // (F180-B1), so until base lands it the toggle
                // persists only and the status reads
                // waitingOnBase — the LOD precedent.
                LocalRegionSettingsView(store: localRegionStore)
                .tag("local-region")
                .tabItem { Text("Local Region") }
                // The ABOUT pane (mirror cycle 110, TPV): the
                // running build's real version + build number,
                // the not-Linden-Lab disclosure (verbatim, the
                // same string the login window shows), and the
                // per-grid ToS acceptance state as it stands.
                // Keyboard-first, no store of its own — it reads
                // the version from the bundle and the acceptance
                // from the login screen's store. The pane is a
                // read-out, never a second gate: acceptance is
                // given (and withdrawn) only on the login screen.
                MacAboutSettingsView()
                .tag("about")
                .tabItem { Text("About") }
            }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Window") {
                    openWindow(id: "main")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu("Account") {
                Button("Create Account…") {
                    openWindow(id: "create-account")
                }
                .keyboardShortcut("j", modifiers: [.control, .command])
                // The LINKS row's gate, shared: Linden system
                // grids only, and only before login — once a
                // session exists the login screen (and its row)
                // is gone.
                .disabled(loginViewModel.session != nil
                    || !macIsSecondLifeLoginServer(loginViewModel.grid.loginUrl))
                .help("Create a Second Life account — Linden's own join page, in its own window.")
                Button("Forgot Password?…") {
                    _ = macOpenForgotPasswordExternally()
                }
                // The same gate as Create Account (core
                // `JoinFlow.isForgotPasswordAvailable`), and only
                // before login. Opens in the user's web browser,
                // never inside the viewer (G-U64-1 CLOSED, cycle 26).
                .disabled(loginViewModel.session != nil
                    || !macIsSecondLifeLoginServer(loginViewModel.grid.loginUrl))
                .help("Open Second Life's password-recovery page in your web browser.")
                Button("Log Out\u2026") {
                    confirmLogOut490 = true
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(loginViewModel.session == nil)
            }
            // The Session menu (mirror cycle 646): manual
            // recovery retry, enabled exactly when base
            // canRetry and a live handler is attached.
            CommandMenu("Session") {
                Button(LocalizedStringKey(
                    MacSessionRecovery645.retryMenuTitleKey)) {
                    sessionRecovery646.requestRetry()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!sessionRecovery646.retryEnabled)
                .help("Retry reconnecting the session after recovery was exhausted.")
                // Connect-failure details (mirror cycle
                // 653): enabled exactly while this window
                // carries a connect-failure notice; opens
                // its sheet. No retry item - recovery is
                // log out + fresh login (one-shot result).
                Button(MacConnectFailure653.menuTitle) {
                    loginViewModel.showConnectFailureSheet = true
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!MacConnectFailure653.menuEnabled(
                    notice: loginViewModel.connectFailureNotice))
                .help("Show why this window's session connection failed.")
            }
            // The Conversations menu (mirror cycle 139, pc
            // be19cf5b slice 2): the torn-off IM windows. Each
            // detached conversation lists here with Bring to
            // Front (reopens its window when it was closed — a
            // closed window stays detached) and Reattach (closes
            // the window and moves the conversation back). Empty
            // until a conversation is torn off; the 1:1 IM
            // transcript view lands with the session cycle, so
            // the Detach action itself lives there, not here.
            CommandMenu("Conversations") {
                Button("Friends") {
                    openWindow(id: "friends")
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                Divider()
                if chatModernisationAdapter.tornOffManager.detached.isEmpty {
                    Text("No torn-off conversations")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(chatModernisationAdapter.tornOffManager.detached.sorted(by: { $0.value < $1.value }), id: \.key) { partner in
                        Menu(partner.value) {
                            Button("Bring to Front") {
                                chatModernisationAdapter.bringDetachedToFront(partnerId: partner.key)
                            }
                            Button("Reattach to Conversations") {
                                chatModernisationAdapter.reattachConversation(partnerId: partner.key)
                            }
                        }
                    }
                }
            }
            // The Panels menu (O4 pass 2, mirror cycle 145,
            // D145-4): the pc's "PANELS ▾" launcher, translated
            // to macOS parameters — a menu-bar menu is the
            // native home for "open or close any panel", and the
            // menu bar is the primary keyboard surface (standard
            // macOS menu keyboard navigation; no per-panel chord
            // — 24 entries, no chord space). The entries are
            // built from the LIVE docked state
            // (`panelLauncherEntries()` + `launcherTitle(for:)`),
            // the same source as the header-row Panels menu, so
            // a panel that leaves the legacy strip is always
            // reachable from either surface. Before login the
            // menu shows the honest "Log in to open panels" line
            // instead of entries — the docked store has no
            // session to raise panels in until then.
            // c661: Window-menu mirror of the reopen
            // chip — same label/enabled state (c660
            // M660-3); hidden carries no stale pane
            // name, just the disabled generic item.
            CommandGroup(after: .windowList) {
                Button(dockedLayoutStore
                    .reopenPresentation660.visible
                    ? dockedLayoutStore
                        .reopenPresentation660.label
                    : "Reopen Pane") {
                    dockedLayoutStore.activateReopen660()
                }
                .disabled(!dockedLayoutStore
                    .reopenPresentation660.menuItemEnabled)
                .help("Reopen the collapsed docked pane.")
            }
            CommandMenu("Panels") {
                if loginViewModel.session == nil {
                    Text("Log in to open panels")
                        .foregroundStyle(.secondary)
                } else if dockedLayoutStore.panelLauncherEntries().isEmpty {
                    Text("No panels available")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(dockedLayoutStore.panelLauncherEntries(), id: \.self) { id in
                        Button(dockedLayoutStore.launcherTitle(for: id)) {
                            dockedLayoutStore.togglePanelFromLauncher(id)
                        }
                    }
                }
            }
            CommandMenu("Voice") {
                Text(voiceAdapter.statusText)
                Text(voiceAdapter.statusDetail)
                    .foregroundStyle(.secondary)
                // PR62 reactive mute: menu reads/writes the one
                // adapter value (moderator mutes land there too);
                // no local copy. Core sync via the session adapter
                // once a live session exists.
                Toggle("Microphone muted", isOn: Binding(
                    get: { voiceAdapter.microphoneMuted },
                    set: { voiceAdapter.setMicrophoneMuted($0) }
                ))
            }
            // MCP menu (mirror cycle 436, Android PR80): the
            // menu bar is the persistent surface replacing
            // Android's foreground-service notification — status,
            // notice, kill switch, stop. No base MCP server yet
            // (U-67), so it honestly reads stopped and the
            // actions are disabled until a bridge runs.
            CommandMenu("MCP") {
                Text(mcpBridge.statusText)
                // Cycle 446: scope + relay state lines (Android
                // McpRuntimeStatus.Running scope / relayState).
                Text(mcpBridge.accessScope.label)
                    .foregroundStyle(.secondary)
                Text("Relay: \(mcpBridge.relayState.statusText)")
                    .foregroundStyle(.secondary)
                // Cycle 447 control center: status summary,
                // per-scope display URL and the 4-scope picker
                // (menu-bar translation of the Android chips;
                // selection persists, transport dormant U-67).
                Text(mcpBridge.statusSummary447)
                    .foregroundStyle(.secondary)
                Text("\(MacMcpControlCenter447.endpointHeading(scope: mcpBridge.accessScope)): \(mcpBridge.primaryDisplayUrl447)")
                    .foregroundStyle(.secondary)
                Menu(MacMcpControlCenter447.scopeHeading) {
                    ForEach(MacMcpAccessScope.allCases, id: \.rawValue) { scope in
                        Button {
                            mcpBridge.selectAccessScope447(scope)
                        } label: {
                            if scope == mcpBridge.accessScope {
                                Label(scope.label, systemImage: "checkmark")
                            } else {
                                Label(scope.label,
                                      systemImage: MacMcpControlCenter447.scopeIconName(scope))
                            }
                        }
                    }
                }
                if let notice = mcpBridge.notice {
                    Text(notice)
                        .foregroundStyle(.secondary)
                }
                Button("Kill Switch") {
                    mcpBridge.triggerKillSwitch()
                }
                .disabled(!mcpBridge.isRunning)
                Button("Stop MCP Bridge") {
                    mcpBridge.stop()
                }
                .disabled(!mcpBridge.isRunning)
            }
            CommandMenu("GPU") {
                Text(textureCache.diagnostics.summaryLine)
                Text(textureCache.diagnostics.detailLine)
                    .foregroundStyle(.secondary)
                // Mesh LOD (design §6, mirror cycles 13–14): the
                // adapter's live diagnostics — factor, tracked
                // objects, selection changes, fetcher state. The
                // adapter header names this menu as a surface.
                Text(lodAdapter.diagnostics.summaryLine)
                    .foregroundStyle(.secondary)
                // Asset streaming (U-69, mirror cycle 28): the
                // adapter's live diagnostics — pending counts +
                // bytes this session, or the honest "no data
                // yet" line while the base half is unlanded.
                // The adapter header names this menu as a surface.
                Text(streamingAdapter.diagnostics.summaryLine)
                    .foregroundStyle(.secondary)
            }
            CommandMenu("View") {
                // The LOD debug overlay toggle (mirror cycle 14,
                // spec §4.1): one value, two controls — this menu
                // and the Settings LOD pane read the same store.
                // No 3D view exists yet, so the toggle arms an
                // overlay with nothing to overlay until the world
                // view lands (M3) — the menu says so, it never
                // claims a live overlay.
                Toggle("Show LOD debug overlay", isOn: Binding(
                    get: { lodSettingsStore.settings.showLodDebug },
                    set: { newValue in
                        var next = lodSettingsStore.settings
                        next.showLodDebug = newValue
                        lodSettingsStore.update(next)
                    }
                ))
                .keyboardShortcut("d", modifiers: [.control, .command])
                Text("No 3D view yet — the overlay has nothing to overlay until the world view lands (M3).")
                    .foregroundStyle(.secondary)
                // O7-a slice 1 (mirror cycle 138, D-O7-3): the
                // HUD toggle as a menu-bar item — the trunk's
                // TOGGLE_HUD action (renamed from TOGGLE_ZEN_HUD,
                // pc `c257520`), Ctrl+Alt+H translated to macOS
                // modifier names (Ctrl+Option+H; Ctrl+Cmd+H is
                // taken by Chat History). It posts
                // `.macHudToggleRequested`; the docked session
                // store answers it. The in-window ZEN button
                // (Ctrl+Cmd+Z) drives the same action — two
                // chords, one toggle, by design.
                Button("Hide / Show HUD") {
                    NotificationCenter.default.post(name: .macHudToggleRequested, object: nil)
                }
                .keyboardShortcut("h", modifiers: [.control, .option])
                .disabled(loginViewModel.session == nil)
                .help("Hide / Show HUD — hide every dock and floating panel, leaving only the 3D view. The old name TOGGLE_ZEN_HUD still works in gamepad config files.")
            }
            CommandMenu("Teleport") {
                Text(teleportAdapter.statusLine)
                Text(teleportAdapter.statusDetail)
                    .foregroundStyle(.secondary)
                Button("Teleport Window") {
                    openWindow(id: "teleport")
                }
                .keyboardShortcut("p", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the teleport window — progress panel with phase, destination, attempt id, elapsed time, Retry / Cancel / Dismiss.")
                Button("Places") {
                    openWindow(id: "places")
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(loginViewModel.session == nil)
                .help("Open Places — favorite and saved landmarks, teleport, rename, move to Trash.")
                Button("Event Reminders") {
                    openWindow(id: "event-reminders")
                }
                .keyboardShortcut("e", modifiers: [.command, .option])
                .help("Open Event Reminders — scheduled event teleport reminders, teleport, snooze, delete.")
            }
            CommandMenu("Moderation") {
                Text(moderationAdapter.statusLine)
                Text(moderationAdapter.statusDetail)
                    .foregroundStyle(.secondary)
                Button("Moderation Window") {
                    openWindow(id: "voice-moderation")
                }
                .keyboardShortcut("m", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the voice-moderation window (U-62) — Nearby-voice participant list with the \"Moderation options\" menu, the self-mute banner, and the status line.")
            }
            // The World Tools menu (mirror cycle 611, live
            // wiring of cycles 609/608): the menu-bar half
            // of the auxiliary World Tools window. Title is
            // a dotted catalog key (LocalizedStringKey
            // lookup, en/fr/ja); destructive verbs are
            // present-but-disabled unless the tools window
            // is key and its snapshot holds the capability
            // — never hidden, never a fake success. The
            // verbs themselves attach with the base probe
            // (session cycle); opening the window works
            // signed out and shows the honest state.
            CommandMenu("macos.world_tools.menu") {
                Button(macLocalizedString(
                    "macos.world_tools.open")) {
                    openWindow(id: "world-tools")
                }
                .help(macLocalizedString(
                    "macos.world_tools.destructive_note"))
                Button(macLocalizedString(
                    "macos.world_tools.capability.deleteObject")
                    + "…") {}
                    .disabled(!worldTools611
                        .menuEnabled(.deleteObject))
                Button(macLocalizedString(
                    "macos.world_tools.capability"
                        + ".returnParcelObjects") + "…") {}
                    .disabled(!worldTools611
                        .menuEnabled(.returnParcelObjects))
            }
            CommandMenu("Land") {
                // Mirror cycle 491 (#177b): parcel-admin
                // items are present-but-disabled until the
                // gate allows (owner / group officer /
                // estate owner); base parcel state is U-67,
                // so they ship disabled, never hidden.
                Button(MacParcelAdminGate491.returnOthersLabel + "…") {}
                    .disabled(!MacParcelAdminGate491.landMenuItemsEnabled(parcel: nil, selfId: nil, groups: []))
                    .help("Return non-owner objects on this parcel. Requires parcel-admin permission.")
                Button(MacParcelAdminGate491.returnGroupLabel + "…") {}
                    .disabled(!MacParcelAdminGate491.landMenuItemsEnabled(parcel: nil, selfId: nil, groups: []))
                    .help("Return group objects on this parcel. Requires parcel-admin permission.")
            }
            CommandMenu("Camera") {
                Text(modelStatusLine(cameraModel))
                    .foregroundStyle(.secondary)
                Button("Camera Window") {
                    openWindow(id: "camera")
                }
                .keyboardShortcut("c", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the camera window (U-61 floater) — zoom + FoV sliders, preset picker, live camera read-out, LEAP getCamera reply.")
                // Mirror cycle 492 (PR #301): snapshot
                // preview is present-but-disabled until
                // the viewport readback seam lands; the
                // PHOTO TOOLS panel hosts the gate state.
                Button("Snapshot Preview…") {}
                    .disabled(!MacSnapshotPreview492.menuItemEnabled(hasFrozenFrame: false))
                    .help("Freeze the viewport, frame the shot, save locally or upload to the Photo Album after a fee quote. Needs the capture seam.")
            }
            CommandMenu("Director") {
                Text(directorStatusLine(directorModel))
                    .foregroundStyle(.secondary)
                Button("Director Window") {
                    openWindow(id: "director")
                }
                .keyboardShortcut("d", modifiers: [.control, .command])
                .help("Open the Director window (U-66) — timeline, keyframes, playback controls, format bars + rule-of-thirds preview, recorder seam. Track editing works without a session; capture and playback need one.")
            }
            // Help > Send Bug Report Now (Joe's Dec 1, 2026
            // order, mirror cycle 34): the MANUAL report's quick
            // path — capture + send immediately, even when
            // automatic sending is off (the user explicitly
            // asked). No note field here: the Settings BUG
            // REPORTS pane carries the optional note; this button
            // sends with none. The queued count beside it is the
            // honest state — until the Vercel endpoint deploys,
            // a send queues the report on-device and the next
            // flush retries it.
            CommandGroup(after: .help) {
                Button("Send Bug Report Now…") {
                    Task {
                        _ = await diagnosticsCenter.sendManual(note: nil)
                    }
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .help("Capture a manual bug report (log tail + app version) and send it to Tinker immediately.")
                Text("Bug reports queued on-device: \(diagnosticsCenter.pendingCount)")
                    .foregroundStyle(.secondary)
            }
            CommandMenu("Window") {
                Button("Macro Console") {
                    openWindow(id: "macro-console")
                }
                // Cool VL's console shortcut (Ctrl+Alt+L),
                // translated to macOS modifier names.
                .keyboardShortcut("l", modifiers: [.control, .option])
                .disabled(loginViewModel.session == nil)
                Button("Text Mode") {
                    openWindow(id: "text-mode")
                }
                .keyboardShortcut("t", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the text-mode window (U-60) — touch / grab, landmarks, animations and gestures without the 3D view.")
                Button("Teleport") {
                    openWindow(id: "teleport")
                }
                .keyboardShortcut("p", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the teleport window — progress panel with phase, destination, attempt id, elapsed time, Retry / Cancel / Dismiss.")
                Button("Voice Moderation") {
                    openWindow(id: "voice-moderation")
                }
                .keyboardShortcut("m", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the voice-moderation window (U-62) — Nearby-voice participant list with the \"Moderation options\" menu, the self-mute banner, and the status line.")
                Button("Message Rules") {
                    openWindow(id: "message-rules")
                }
                .keyboardShortcut("r", modifiers: [.control, .command])
                .help("Open the message-rules window (U-65 Omnifilter) — rule sets, the rule list, the one-rule editor, and the filter log. Rule editing works without a session; the filter log and notecards need one.")
                Button("Minimap") {
                    openWindow(id: "minimap")
                }
                .keyboardShortcut("n", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the minimap window (U-79) — live markers, zoom, the waypoint row, and edge arrows. The M3 corner overlay over the 3D view is specified-not-built.")
                Button("Area Search") {
                    openWindow(id: "area-search")
                }
                .keyboardShortcut("a", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the Area Search window (U-51) — find objects in this region by name, owner, or description, with teleport-to, derender, and the Asset Blacklist manager.")
                // The Chat History entry is hidden in Simplified
                // mode (U-56, mirror cycle 61): Chat History is
                // the Communicate menu's core (1:1 DM history),
                // and Scenegate drops Communicate whole in
                // Simplified. The menu bar re-renders live, so
                // the entry returns at once when the mode flips
                // to Extended — no restart.
                if !MacViewerModeWindowEntry.chatHistory.isHidden(in: viewerModeStore.state.mode) {
                    Button("Chat History") {
                        openWindow(id: "chat-history")
                    }
                    .keyboardShortcut("h", modifiers: [.control, .command])
                    .disabled(loginViewModel.session == nil)
                    .help("Open the chat-history window (U-54) — the stitched conversation for one resident: service rows interleaved with this login's live 1:1 messages, with search and Load older. On a grid without the history caps it says nothing was fetched.")
                }
                // The Chat Log entry (mirror cycle 340, the
                // ChatLogStore half of Android a60b1d1c): the
                // per-account transcript — local chat, IMs, and
                // group messages with a channel picker, search,
                // and plain-text export. Same Communicate family
                // as Chat History; no Simplified-mode hiding
                // entry exists for it yet (a
                // MacViewerModeWindowEntry case is follow-up),
                // so it stays visible in both modes.
                Button("Chat Log…") {
                    openWindow(id: "chat-log")
                }
                .keyboardShortcut("l", modifiers: [.control, .command])
                .disabled(loginViewModel.session == nil)
                .help("Open the chat-log window (mirror cycle 340) — this account's transcript of local chat, IMs, and group messages, with a channel picker, search, plain-text export, and Reveal in Finder.")
                // The Presence + Switch Alt entries (mirror
                // cycle 343, the PresenceAndLogsUi half of
                // Android a60b1d1c): the presence settings
                // window and the alt-switcher window. Both
                // need a session — the trunk's dialogs need
                // a host, and the animation sync needs an
                // attached session. No keyboard shortcuts:
                // the free chords near these letters are
                // taken (⌃⌘L is the chat log, ⌃⌘A is Area
                // Search), and two more chords would crowd
                // the menu.
                Button("Presence…") {
                    openWindow(id: "presence")
                }
                .disabled(loginViewModel.session == nil)
                .help("Open the Presence window (mirror cycle 343) — Online / Away / Busy status, the Away + Busy auto-reply messages, and the Busy teleport auto-decline. The messages save now; live auto-replies wait on the base presence surface.")
                Button("Presence & Switch Alt…") {
                    openWindow(id: "alt-switcher")
                }
                .disabled(loginViewModel.session == nil)
                .help("Open the alt-switcher window (mirror cycle 343) — the quick presence picker plus the saved accounts with Switch / Remove.")
                // The Quick Prefs entry (mirror cycle 344,
                // the QuickPrefsDrawer third of Android
                // a60b1d1c): the five-section drawer as a
                // desktop panel window. NOT disabled without
                // a session (the Upload Asset precedent):
                // the persisted prefs work signed out and
                // the live rows show their no-session state.
                // No keyboard shortcut: the free chords near
                // these letters are taken (⌃⌘L is the chat
                // log, ⌃⌘A is Area Search, ⌃⌘Q is the
                // system Lock Screen chord) — the cycle-343
                // precedent, two more chords would crowd
                // the menu.
                Button("Quick Prefs…") {
                    openWindow(id: "quick-prefs")
                }
                .help("Open the Quick Prefs window (mirror cycle 344) — Presence, Movement & Controls, Camera Presets, Sky & Lighting, Graphics & Performance in one drawer, without leaving the session.")
                // The Groups entry (PR #5, mirror cycle 82):
                // group chat sessions, group notices, and
                // pending offer cards in one resizable desktop
                // window. Same Communicate family as Chat
                // History, so it shares the Simplified-mode
                // hiding rule above — no restart when the mode
                // flips to Extended.
                if !MacViewerModeWindowEntry.groups.isHidden(in: viewerModeStore.state.mode) {
                    Button("Groups") {
                        openWindow(id: "groups")
                    }
                    .keyboardShortcut("g", modifiers: [.control, .command])
                    .disabled(loginViewModel.session == nil)
                    .help("Open the Groups window (PR #5) — group chat sessions as a source list with a keyboard-first transcript, group notices with attachment answers and .ics export, and interactive pending offer cards.")
                }
                // The Inventory entry (PR #15, mirror cycle 83):
                // the AISv3 inventory workspace — folder source
                // list, contents detail, global search, and the
                // rename / move / trash / delete / landmark /
                // notecard actions. Same Communicate family as
                // Groups, so it shares the Simplified-mode
                // hiding rule — no restart when the mode flips
                // to Extended.
                if !MacViewerModeWindowEntry.inventory.isHidden(in: viewerModeStore.state.mode) {
                    Button("Inventory") {
                        openWindow(id: "inventory")
                    }
                    .keyboardShortcut("i", modifiers: [.control, .command])
                    .disabled(loginViewModel.session == nil)
                    .help("Open the Inventory window (PR #15) — folder source list with a keyboard-first contents list, global search, and the rename / move / trash / delete / landmark / notecard actions.")
                }
                // The Upload Asset entry (mirror cycle 120/121):
                // the asset-upload studio as its own desktop
                // window — meshes (.dae → glTF 2.0), images,
                // animations, sounds, materials & scripts, with
                // offline conversion + local .glb save before any
                // grid send. NOT disabled without a session (the
                // Message Rules precedent): the studio's offline
                // half works with no session, and the window says
                // so in its no-session state. Uploading is a
                // Build-family tool, so it shares the
                // Simplified-mode hiding rule with the Live
                // Material Editor — no restart when the mode flips
                // to Extended.
                if !MacViewerModeWindowEntry.assetUpload.isHidden(in: viewerModeStore.state.mode) {
                    Button("Upload Asset") {
                        openWindow(id: "asset-upload")
                    }
                    .keyboardShortcut("u", modifiers: [.control, .command])
                    .help("Open the Upload Asset window (mirror cycle 120) — the asset-upload studio: meshes (.dae → glTF 2.0), images, animations, sounds, materials & scripts, with offline conversion + local .glb save. \\(assetUploadAdapter.statusLine)")
                }
                // The Live Material Editor entry is hidden in
                // Simplified mode (U-56, mirror cycle 61): material
                // editing is a build tool, and Scenegate drops
                // Build whole in Simplified. Same live re-render
                // as Chat History above — no restart.
                if !MacViewerModeWindowEntry.liveMaterialEditor.isHidden(in: viewerModeStore.state.mode) {
                    Button("Live Material Editor") {
                        openWindow(id: "live-material-editor")
                    }
                    .keyboardShortcut("e", modifiers: [.control, .command])
                    .disabled(loginViewModel.session == nil)
                    .help("Open the live material editor (design §6, Phase 4 shell) — the separate single-instance live_material_editor floater: merged render material per face, every control commit sends immediately, no Apply/OK. Needs a session and a resolved face; object selection is a separate chunk, so the target is typed in until it lands.")
                }
            }
        }
    }

    /// One honest line for the Camera menu: the active preset and
    /// whether a live session is attached. Never claims a live
    /// camera the session has not driven.
    private func modelStatusLine(_ model: CameraViewModel) -> String {
        if model.isConnected {
            return "Active preset: \(model.store.settings.activeName) — live session attached."
        }
        return "Active preset: \(model.store.settings.activeName) — no session connected."
    }

    /// One honest line for the Director menu: the open track and
    /// the playback state, or that no track is open. Never claims
    /// playback the session has not driven.
    private func directorStatusLine(_ model: DirectorViewModel) -> String {
        guard let track = model.track else {
            return "No Director track open."
        }
        let state: String
        switch model.playbackState {
        case .idle: state = "idle"
        case .delay: state = "delay"
        case .playing: state = "playing"
        case .stopHold: state = "stop hold"
        case .endHold: state = "end hold"
        }
        if model.isConnected {
            return "Track: \(track.name) — \(state), live session attached."
        }
        return "Track: \(track.name) — \(state), no session connected."
    }
}



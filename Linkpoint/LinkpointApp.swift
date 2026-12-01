import SwiftUI

// MARK: - Linkpoint for macOS — app entry
//
// macOS parameters: a desktop app, not a phone app scaled up.
//   * Multi-window: every window is a real resizable window; File >
//     New Window opens another login window (a second session window
//     waits on the session cycle).
//   * Menu bar: the app has a full menu bar (File, Account, Window,
//     Help) — the iOS app has none.
//   * Login window: centered and fixed-size per design B.3 —
//     `.windowResizability(.contentSize)` with the login form's own
//     size, not full-screen. Session windows are resizable
//     (SessionView carries its own minimum size).
//   * Mouse + keyboard input throughout; no touch assumptions.
//   * macOS sandbox: the app runs sandboxed (see
//     Linkpoint.entitlements — network client + server for the UDP
//     circuit, user-selected file access); per-account data lives in
//     the container's Application Support, credentials in the Keychain.

@main
struct LinkpointApp: App {
    @StateObject private var loginViewModel = LoginViewModel(service: LinkpointBaseLoginService())
    // The macro console's model lives at the app level so the console
    // window and the session screen share it — and so the session
    // cycle can attach the live ViewerSession's adapter to it once
    // a session exists (U-59). Until then the console opens in its
    // honest not-connected state.
    @StateObject private var macroConsoleModel = MacroConsoleViewModel()
    // The voice gate's state lives at the app level so every
    // session window and the menu bar's Voice menu read the same
    // object (mirror cycle 6). It starts Unknown and stays there
    // until the session cycle feeds it from the live
    // ViewerSession's VoiceController — it never invents a state.
    @StateObject private var voiceAdapter = VoiceSessionAdapter()
    // The text-mode window's model lives at the app level so the
    // window and the session screen share it — and so the session
    // cycle can attach the live ViewerSession's adapter to it once
    // a session exists (U-60). Until then the window opens in its
    // honest not-connected state.
    @StateObject private var textModeModel = TextModeViewModel()
    // The text-mode settings store lives at the app level so the
    // Settings window's pane reads the same object the session
    // cycle applies on connect. Its account follows the login
    // (see the onChange below); signed out it holds the viewer
    // defaults and writes nothing.
    @StateObject private var textModeSettingsStore = TextModeSettingsStore()
    // The GPU texture cache lives at the app level so the session
    // window and the menu bar's GPU menu read the same object —
    // and so the session cycle can attach the world view's
    // Filament upload/evict hook to it once a session exists
    // (mirror cycle 8, design §6). Until then it holds nothing:
    // no Filament scene exists yet, so the diagnostics honestly
    // read zero.
    @StateObject private var textureCache = GpuTextureCache()
    // The camera window's model lives at the app level so the
    // window, the session screen, and the Settings pane share it —
    // and so the session cycle can attach the live ViewerSession's
    // adapter to it once a session exists (U-61). Until then the
    // window opens in its honest not-connected state. The model
    // owns its per-account preset store (see CameraViewModel).
    @StateObject private var cameraModel = CameraViewModel()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup(id: "main") {
            Group {
                if loginViewModel.session == nil {
                    LoginView(viewModel: loginViewModel)
                } else {
                    SessionView(viewModel: loginViewModel, voiceAdapter: voiceAdapter, textModeModel: textModeModel, textureCache: textureCache, cameraModel: cameraModel)
                }
            }
            // The settings store's account follows the login: a
            // new login reloads that account's text-mode file (or
            // the defaults), a logout clears back to defaults so
            // another account's settings never leak into the pane.
            // The camera store follows the same login, the same way.
            .onChange(of: loginViewModel.session?.fullName) { _, newValue in
                textModeSettingsStore.setAccount(newValue)
                cameraModel.setAccount(newValue)
            }
        }
        .windowResizability(.contentSize)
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
            TextModeView(model: textModeModel, account: loginViewModel.session?.fullName)
        }
        .defaultSize(width: 640, height: 640)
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
        // The Settings window (U-60): SwiftUI's Settings scene —
        // the menu-bar Settings window, ⌘, for free. The text-mode
        // pane is its first pane and the camera pane (U-61) its
        // second: the animesh pane (U-58) and the macro pane (U-59)
        // were written waiting for this window and wire in when
        // their stores gain a `setAccount` like this one's — a
        // follow-up, not this chunk.
        Settings {
            TabView {
                TextModeSettingsView(store: textModeSettingsStore)
                    .onAppear {
                        textModeSettingsStore.setAccount(loginViewModel.session?.fullName)
                    }
                    .tabItem { Text("Text Mode") }
                CameraSettingsView(store: cameraModel.store, onChange: { _ in
                    cameraModel.pushStoreSettings()
                })
                .onAppear {
                    cameraModel.setAccount(loginViewModel.session?.fullName)
                }
                .tabItem { Text("Camera") }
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
                Button("Log Out") {
                    loginViewModel.logOut()
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(loginViewModel.session == nil)
            }
            CommandMenu("Voice") {
                Text(voiceAdapter.statusText)
                Text(voiceAdapter.statusDetail)
                    .foregroundStyle(.secondary)
            }
            CommandMenu("GPU") {
                Text(textureCache.diagnostics.summaryLine)
                Text(textureCache.diagnostics.detailLine)
                    .foregroundStyle(.secondary)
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
}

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
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup(id: "main") {
            Group {
                if loginViewModel.session == nil {
                    LoginView(viewModel: loginViewModel)
                } else {
                    SessionView(viewModel: loginViewModel, voiceAdapter: voiceAdapter)
                }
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
            CommandMenu("Window") {
                Button("Macro Console") {
                    openWindow(id: "macro-console")
                }
                // Cool VL's console shortcut (Ctrl+Alt+L),
                // translated to macOS modifier names.
                .keyboardShortcut("l", modifiers: [.control, .option])
                .disabled(loginViewModel.session == nil)
            }
        }
    }
}

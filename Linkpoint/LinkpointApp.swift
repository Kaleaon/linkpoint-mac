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
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup(id: "main") {
            Group {
                if loginViewModel.session == nil {
                    LoginView(viewModel: loginViewModel)
                } else {
                    SessionView(viewModel: loginViewModel)
                }
            }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 680, height: 480)
        .defaultPosition(.center)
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
        }
    }
}

import SwiftUI

// MARK: - Self-update gate + Settings pane (mirror cycle 76)
//
// The macOS translation of the trunk's
// `app/.../viewer/update/UpdateGate.kt` (blob
// `9c8aa89814ab06b0185ac14ec0054987f7f8ba37` at remote
// `93fcd098`): the root-level update popup (run the
// throttled automatic check once per launch, pop the
// dialog whenever the controller reports one) + the
// Settings-row manual check.
//
// macOS PARAMETERS (translation, never an Android copy):
// - The popup is a stack of `.alert` modifiers on the
//   main window (a multi-window alert — the trunk's
//   `AlertDialog` in macOS form). One alert per state;
//   states are exclusive, so at most one presents.
//   Buttons are the trunk's three: Update now / Skip
//   this version / Later (Available), Open Installer /
//   Show in Finder / Later (Downloaded), Retry / Dismiss
//   (Failed). Return activates the default button,
//   Escape dismisses — standard macOS alert behaviour.
// - D76.9 the Downloading alert carries the percent in
//   its message text; a macOS alert does not live-update
//   its message while presented, so the live percent
//   lives in the Settings pane's inline status line —
//   the pane is the live source, the alert is a snapshot.
//   (A determinate progress bar inside a macOS alert is
//   not a native shape; the percent text is the honest
//   form.)
// - The Settings pane is the "Updates" tab of the
//   menu-bar Settings window (⌘,) — keyboard-first: Tab
//   moves through the controls in order, Return / Space
//   activates the focused button, Escape closes the
//   Settings window (standard macOS behaviour). No touch
//   targets, no safe areas, no sheets. The pane shows the
//   installed version line (the trunk's `Version
//   ${BuildConfig.VERSION_NAME}` row, macOS form:
//   `Version 1.0 (build 1)`), the "Check for Updates"
//   button (ignores the auto-check throttle), and the
//   inline checking / up-to-date / downloading / failed
//   line. An available update surfaces through the gate
//   popup on the main window, not in the pane.
// - D76.4 the downloaded-awaiting-install alert is the
//   macOS place of the trunk's permission dialog: no
//   settings screen to open, no grant to request — the
//   user opens the installer (or reveals it in the
//   Finder) when ready.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): the stacked
// `.alert(_:isPresented:presenting:actions:message:)`
// shape (one alert per state, `presenting:` carrying the
// release), and the alert message re-render while a
// download is in flight (see D76.9 — the pane carries
// the live percent regardless).

/// Root-level self-update UI: attach to the main window — runs the throttled automatic check once per launch and pops the update alert whenever the controller reports one.
struct MacUpdateGateModifier: ViewModifier {
    @ObservedObject var controller: MacUpdateController

    private var availableRelease: MacReleaseInfo? {
        if case .available(let release, _) = controller.state { return release }
        return nil
    }

    private var downloadingRelease: MacReleaseInfo? {
        if case .downloading(let release, _, _) = controller.state { return release }
        return nil
    }

    private var downloadedRelease: MacReleaseInfo? {
        if case .downloadedAwaitingInstall(let release, _) = controller.state { return release }
        return nil
    }

    private var downloadedFile: URL? {
        if case .downloadedAwaitingInstall(_, let file) = controller.state { return file }
        return nil
    }

    private var failedMessage: String? {
        if case .failed(let message, _) = controller.state { return message }
        return nil
    }

    func body(content: Content) -> some View {
        content
            .alert(
                "Update available",
                isPresented: Binding(
                    get: { availableRelease != nil },
                    set: { if !$0 { controller.dismiss() } }),
                presenting: availableRelease
            ) { release in
                Button("Update now") { controller.downloadAndInstall(release) }
                Button("Skip this version") { controller.skip(release) }
                Button("Later", role: .cancel) { controller.dismiss() }
            } message: { release in
                Text(
                    "Linkpoint \(release.tag) is ready to install. "
                    + "You're on v\(controller.installedVersionName). "
                    + "The new build downloads from the project's GitHub releases and installs over this one — your settings are kept.")
            }
            .alert(
                "Downloading update",
                isPresented: Binding(
                    get: { downloadingRelease != nil },
                    set: { _ in }),
                presenting: downloadingRelease
            ) { _ in
                Button("Please wait") { }.disabled(true)
            } message: { release in
                // D76.9: the percent here is a snapshot — the
                // live percent lives in the Settings pane.
                Text("Downloading Linkpoint \(release.tag) — \(controller.state.percent)%.")
            }
            .alert(
                "Update downloaded",
                isPresented: Binding(
                    get: { downloadedRelease != nil },
                    set: { if !$0 { controller.dismiss() } }),
                presenting: downloadedRelease
            ) { _ in
                Button("Open Installer") { controller.openInstaller() }
                Button("Show in Finder") { controller.revealDownloadInFinder() }
                Button("Later", role: .cancel) { controller.dismiss() }
            } message: { release in
                Text(
                    "Linkpoint \(release.tag) is downloaded and verified"
                    + (downloadedFile.map { " (\($0.lastPathComponent))" } ?? "")
                    + ". Open the installer to install it — your settings are kept.")
            }
            .alert(
                "Update failed",
                isPresented: Binding(
                    get: { failedMessage != nil },
                    set: { if !$0 { controller.dismiss() } }),
                presenting: failedMessage
            ) { _ in
                Button("Retry") { controller.retry() }
                Button("Dismiss", role: .cancel) { controller.dismiss() }
            } message: { message in
                Text(message)
            }
    }
}

/// Settings-pane controls for the manual path: the installed version line, a "Check for Updates" button (ignores the auto-check throttle) plus the inline status line. An available update surfaces through the gate popup on the main window.
struct MacUpdateSettingsView: View {
    @ObservedObject var controller: MacUpdateController

    var body: some View {
        Form {
            Section("Updates") {
                Text("Version \(controller.installedVersionName) (build \(controller.installedBuild))")
                Button("Check for Updates") { controller.checkManual() }
                    .disabled(controller.isBusy)
                    .help("Check GitHub for a newer Linkpoint release now — ignores the six-hour automatic-check throttle.")
                statusLine
                Text(
                    "Linkpoint checks GitHub for a newer release at launch, at most once every six hours. "
                    + "A newer release downloads its disk image or installer package with size and SHA-256 verification, "
                    + "then waits for you to open the installer — nothing installs on its own.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch controller.state {
        case .checking:
            Text("Checking for updates…")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .upToDate(let versionName):
            Text("You're on the latest version — v\(versionName)")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .available(let release, _):
            Text("Linkpoint \(release.tag) is ready — see the update window.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .downloading(let release, _, _):
            Text("Downloading Linkpoint \(release.tag) — \(controller.state.percent)%.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .downloadedAwaitingInstall(let release, _):
            Text("Linkpoint \(release.tag) is downloaded — open the installer to install it.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .failed(let message, _):
            Text(message)
                .font(.callout)
                .foregroundStyle(.red)
        case .idle:
            EmptyView()
        }
    }
}

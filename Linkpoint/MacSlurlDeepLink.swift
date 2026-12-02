import SwiftUI

// MARK: - External SLurl deep links (mirror cycle 74)
//
// macOS translation of the trunk's external-SLurl flow
// (Kaleaon/Linkpoint-Android remote main `9fc18230`):
//   * `ViewerHost.handleExternalSlurl` (blob
//     `7722b71ba799d80babc0a0e46f7c300bdf072e28`) — parse the
//     incoming link, prefill the login start location while
//     disconnected, or queue a confirmation prompt while
//     connected.
//   * `Root.ExternalTeleportConfirmDialog` (blob
//     `fc2772fc3c4f2277e44d7255e84b98599e861ace`) — the
//     "Teleport to SLurl?" dialog (confirm / cancel).
//   * `MainActivity.handleIncomingIntent` (blob
//     `7b6e477ad8ade5871189c61e45c696e30cd9173a`) — the OS
//     entry point, `ACTION_VIEW` on Android; on macOS the app
//     receives the URL through `.onOpenURL` (wired in
//     `LinkpointApp`), once the schemes are registered in
//     `Info.plist` (`CFBundleURLTypes`).
//
// macOS parameters, translated — never an Android copy:
//   * The confirm is a sheet on the main window, not a dialog
//     over a phone screen: Cancel is Escape
//     (`.keyboardShortcut(.cancelAction)`), Teleport is Return
//     (`.keyboardShortcut(.defaultAction)`).
//   * The handler owns no session and issues no teleport: the
//     confirm hands the destination to
//     `MacTeleportSessionAdapter.launchSlurlTeleport`, which
//     starts the session state and parks (or delivers) the
//     re-issue exactly like a retry — the live send is the
//     session cycle's job once a live `ViewerSession` exists.
//   * The login prefill goes through
//     `LoginViewModel.applySlurlDestination`, never by writing
//     the form fields directly.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the `.onOpenURL` wiring in
// `LinkpointApp`, the `.sheet(item:)` presentation of the
// confirm view, and the `MacSlurlDestination` `Identifiable`
// conformance it relies on.

/// The external-SLurl state, mirroring the trunk's
/// `ViewerHost.pendingLoginDestination` /
/// `pendingTeleportPrompt` pair. Pure state: it parses and
/// holds, and never touches a session or the network.
@MainActor
final class MacSlurlDeepLinkHandler: ObservableObject {
    /// External SLurl destination waiting to prefill the login
    /// start location when disconnected.
    @Published var pendingLoginDestination: MacSlurlDestination?
    /// External SLurl destination awaiting explicit resident
    /// confirmation before teleporting in-session.
    @Published var pendingTeleportPrompt: MacSlurlDestination?

    /// Handles an external SLurl deep link (`secondlife://`,
    /// `sl://`, `hop://`, `maps.secondlife.com/secondlife/`).
    /// Prefills the login start location when disconnected, or
    /// queues a confirmation dialog before triggering an
    /// in-session teleport when connected. Returns false when
    /// the URL is not a genuine SLurl link — plain region names
    /// and other schemes never reach the login or the prompt
    /// (`MacSlurlParser.parseUrl` is strict by design).
    @discardableResult
    func handleExternalSlurl(_ rawUrl: String, isConnected: Bool) -> Bool {
        guard let dest = MacSlurlParser.parseUrl(rawUrl) else { return false }
        if isConnected {
            pendingTeleportPrompt = dest
        } else {
            pendingLoginDestination = dest
        }
        return true
    }

    /// Clear the pending login destination after the login view
    /// model has consumed it.
    func consumePendingLoginDestination() {
        pendingLoginDestination = nil
    }

    /// Dismiss the pending teleport prompt without teleporting.
    func dismissPendingTeleport() {
        pendingTeleportPrompt = nil
    }

    /// Confirm the pending teleport: clears the prompt and
    /// returns the destination for the wiring
    /// (`MacTeleportSessionAdapter.launchSlurlTeleport`) to
    /// start. Nil when nothing is pending.
    func takePendingTeleport() -> MacSlurlDestination? {
        let dest = pendingTeleportPrompt
        pendingTeleportPrompt = nil
        return dest
    }
}

/// The "Teleport to SLurl?" confirmation, mirroring the trunk's
/// `ExternalTeleportConfirmDialog`: destination label, grid-host
/// line when the link names one, the external-link explainer,
/// Cancel / Teleport. Keyboard-first: Escape cancels, Return
/// teleports.
struct MacExternalTeleportConfirmView: View {
    var destination: MacSlurlDestination
    var onCancel: () -> Void
    var onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Teleport to SLurl?")
                .font(.headline)
            Text(destination.gridHost.map { "External link · \($0)" } ?? "External link")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(destination.toDisplayLabel())
                .font(.title3)
                .fontWeight(.semibold)
            if let gridHost = destination.gridHost, !gridHost.isEmpty {
                Text("Grid host: \(gridHost)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("An external link requested an in-world teleport to this region and coordinates. Confirm to teleport now.")
                .font(.body)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Teleport", action: onConfirm)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 420)
    }
}

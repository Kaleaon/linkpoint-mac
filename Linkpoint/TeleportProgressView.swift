import SwiftUI

// MARK: - Teleport progress panel (mirror cycle 17)
//
// The shell UI layer on top of the cycle-15 teleport store:
// the teleport progress panel as its own resizable desktop
// window (WindowGroup "teleport" in LinkpointApp) AND as a
// section of the session window — both read the same
// per-session `MacTeleportSessionAdapter`, so every window of
// a session shows the same teleport state. Plus the menu-bar
// Teleport menu (LinkpointApp), which reads the adapter's
// status line.
//
// macOS parameters (translation, never an iOS copy): mouse +
// keyboard input, multi-window resizable desktop UI, menu bar;
// keyboard-first tab order, Return submits (Retry), Escape
// dismisses (Dismiss / Clear). NOT an iOS-style sheet. No iOS
// code, settings, or pbxproj content copied.
//
// Phase display mirrors the TRUNK enum
// (`model/Models.kt:105-113`): INITIATING, CONTACTING,
// PREPARING, ARRIVING, COMPLETED, FAILED, CANCELLED — see the
// adapter header for the LOOKING_UP / REQUESTED / IN_PROGRESS
// correction (those phases do not exist in the trunk).
//
// The panel never fakes a live value: with no session it says
// so; the attempt id is a debug display only; the elapsed time
// is measured from the session's own `startedAt` /
// `completedAt`; lookup failures surface through the store's
// guarded failure (a stale attempt's failure is a no-op and
// never appears). Terminal states stay until dismissed —
// FAILED / CANCELLED have no auto-clear (OPEN); COMPLETED
// auto-clears after the trunk's 500 ms (adapter-owned).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): `Grid` / `ProgressView` /
// `.keyboardShortcut(.defaultAction/.cancelAction)` shapes,
// the 1-second elapsed timer, and the WindowGroup wiring in
// LinkpointApp. The panel has no live session behind it yet —
// the wiring chunk owns the live leg.

/// The teleport progress panel: phase, destination, attempt id
/// (debug only), elapsed time, status / error, and the
/// Retry / Cancel / Dismiss actions with their gates.
struct TeleportProgressView: View {
    @ObservedObject var adapter: MacTeleportSessionAdapter
    /// The logged-in account, or nil before login — the panel
    /// says so rather than offering teleports against nothing.
    var account: String?
    /// The resolved theme for the milestone tiles (mirror cycle
    /// 90, PR #12): the panel's two hosts pass it in — the
    /// teleport window reads the app's appearance store, the
    /// session window its environment object. Required, never
    /// defaulted: the milestone colors are contrast-measured
    /// against this theme, and an unmeasured fallback would
    /// break the contract.
    var resolvedTheme: MacResolvedTheme
    /// Return submits (Retry) when true. The session-window
    /// section passes false: the session window's Log Out
    /// already owns the default action there.
    var submitOnReturn: Bool = true

    /// The clock the elapsed time reads. Ticks once a second
    /// while the panel is visible (the LOD overlay's 1 Hz poll
    /// is the precedent); the adapter is re-read on every tick
    /// so a session-cycle feed lands in the UI.
    @State private var now = Date()
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Teleport")
                .font(.headline)
            if account == nil {
                Text("Sign in to teleport — no session connected.")
                    .foregroundStyle(.secondary)
            } else if let state = adapter.snapshot {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow("Phase") {
                        Text(MacTeleportSessionAdapter.phaseDisplayName(for: state.phase))
                    }
                    GridRow("Destination") {
                        Text(MacTeleportSessionAdapter.destinationDisplay(for: state.destination))
                    }
                    if let region = state.regionName, region != state.destination {
                        GridRow("Region") { Text(region) }
                    }
                    GridRow("Attempt") {
                        Text("Attempt \(state.attemptId) (debug)")
                            .font(.body.monospaced())
                    }
                    GridRow("Elapsed") {
                        Text(adapter.elapsedDisplay(now: now))
                            .font(.body.monospaced())
                    }
                    GridRow("Progress") {
                        ProgressView(value: Double(state.stepPercent), total: 100)
                            .frame(maxWidth: 240)
                            // Mirror cycle 90, PR #12: determinate
                            // progress semantics — the trunk's
                            // "Teleport progress" description +
                            // percent value.
                            .macDeterminateProgress(percent: state.stepPercent)
                        Text("\(state.stepPercent)%")
                            .font(.body.monospaced())
                    }
                    // Mirror cycle 90, PR #12: the trunk's
                    // four-stage milestone grid (Resolve 15 /
                    // Contact 40 / Prepare 65 / Arrive 90), each
                    // tile one VoiceOver element with its state
                    // as the value and contrast-safe colors.
                    GridRow("Stages") {
                        MacTeleportMilestoneRow(
                            percent: state.stepPercent,
                            isFailed: state.phase == .failed,
                            resolvedTheme: resolvedTheme)
                    }
                    if !state.statusText.isEmpty {
                        // Mirror cycle 90, PR #12: the status
                        // line is a polite live-region status.
                        GridRow("Status") { Text(state.statusText).macPoliteStatus() }
                    }
                    if let key = adapter.lastFailure?
                        .localizationKey {
                        // Cycle 612: localized canonical
                        // reason (macos.teleport.error.*);
                        // the raw simulator token never
                        // reaches the panel.
                        GridRow("Error") {
                            Text(macLocalizedString(key))
                                .macAssertiveAlert()
                        }
                    } else if let error = state.error {
                        // Mirror cycle 90, PR #12: the teleport
                        // error is an assertive alert.
                        GridRow("Error") { Text(error).macAssertiveAlert() }
                    }
                }
                .font(.body)
                .textSelection(.enabled)

                if state.phase == .failed, !adapter.isConnected {
                    Text("Not connected — Retry will fail synchronously until a live session is attached.")
                        .foregroundStyle(.secondary)
                }
                if adapter.pendingReissue != nil {
                    Text("Retry restarted the session; its re-issue is waiting on the session cycle — nothing has been sent yet.")
                        .foregroundStyle(.secondary)
                }

                HStack {
                    retryButton
                    Button("Cancel") {
                        adapter.cancel()
                    }
                    .disabled(!adapter.canCancel)
                    .help("Cancel the in-flight teleport attempt.")
                    Button("Dismiss") {
                        adapter.dismissTerminal()
                    }
                    .disabled(!adapter.canDismiss)
                    .keyboardShortcut(.cancelAction)
                    .help("Dismiss this teleport — Escape. Terminal states stay until dismissed; there is no timed auto-clear for a failed or cancelled teleport.")
                }
            } else {
                Text("No teleport in progress.")
                Text(adapter.statusDetail)
                    .foregroundStyle(.secondary)
            }
        }
        .onReceive(tick) { tickNow in
            now = tickNow
            adapter.refreshSnapshot()
        }
    }

    /// Retry, gated to FAILED (`canRetry`, home branch
    /// included — the trunk's always-rendered retry gap, closed
    /// here). Return submits when this panel is its own window;
    /// the session-window section passes `submitOnReturn: false`
    /// so it never steals the session window's default action.
    private var retryButton: some View {
        Group {
            if submitOnReturn {
                Button("Retry") {
                    _ = adapter.retry()
                }
                .disabled(!adapter.canRetry)
                .keyboardShortcut(.defaultAction)
                .help("Retry the failed teleport — only while the session is FAILED. Disconnected, the retry fails synchronously with “Not connected to Second Life”.")
            } else {
                Button("Retry") {
                    _ = adapter.retry()
                }
                .disabled(!adapter.canRetry)
                .help("Retry the failed teleport — only while the session is FAILED. Disconnected, the retry fails synchronously with “Not connected to Second Life”.")
            }
        }
    }
}


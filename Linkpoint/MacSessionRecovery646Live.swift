import Foundation
import Observation
import SwiftUI

// Mirror cycle 646 (macOS) — G-645M-1 live wiring of
// MacSessionRecovery645 into the session window + menu bar.
//
// macOS translation, never an iOS copy: the banner is a
// non-modal top inset on each main/session window (the world
// stays visible and interactive behind it, other windows are
// unaffected), Retry Reconnect lives in a Session menu
// (Cmd-Shift-R) mirrored by a banner button for mouse users,
// and nothing here steals keyboard focus — the banner is not
// focusable and no sheet/alert is presented. Background /
// offline retry requests defer instead of burning an attempt:
// they flush exactly once when the app is active again and
// the snapshot reports online. FAILED persists until
// dismissed or retried; RECOVERED auto-expires.
//
// The base-framework seam is explicit and honest: until the
// macOS base link exposes ViewerSession.recoveryState /
// retryRecovery(), no snapshot arrives and no retry handler
// is attached, so the banner stays hidden and the menu item
// stays disabled — nothing fakes a live retry (G-646M-1).
// UNVERIFIED-ON-APPLE (no Xcode).

/// Pure state machine under the adapter; test vectors drive
/// this directly (no window, no session, no network).
final class MacSessionRecovery646Core {
    typealias Snapshot = MacSessionRecovery645.Snapshot

    private(set) var snapshot = Snapshot()
    /// Increments on each entry into .failed / .recovered so
    /// dismissal and exactly-once retry are per-episode.
    private(set) var episode = 0
    private var dismissedEpisode = -1
    private var retriedEpisode = -1
    private(set) var pendingRetry = false
    private(set) var recoveredAt: Date?
    static let recoveredTransientSeconds: TimeInterval = 6

    var presentation: MacSessionRecovery645.Presentation {
        MacSessionRecovery645.presentation(snapshot)
    }

    /// Exactly-once ingest: an identical snapshot is a no-op
    /// (returns false), so a chatty base collector cannot
    /// re-announce or re-arm the same state.
    @discardableResult
    func ingest(_ next: Snapshot, now: Date = Date()) -> Bool {
        guard next != snapshot else { return false }
        let previous = snapshot.phase
        snapshot = next
        if next.phase != previous {
            switch next.phase {
            case .failed, .recovered:
                episode += 1
                if next.phase == .recovered { recoveredAt = now }
            case .detecting, .reconnecting:
                // A fresh attempt supersedes any deferred
                // manual retry — it is already happening.
                pendingRetry = false
            case .idle:
                pendingRetry = false
                recoveredAt = nil
            }
        }
        return true
    }

    func bannerVisible(now: Date = Date()) -> Bool {
        guard presentation.bannerVisible else { return false }
        if dismissedEpisode == episode,
           snapshot.phase == .failed || snapshot.phase == .recovered {
            return false
        }
        if snapshot.phase == .recovered, let recoveredAt,
           now.timeIntervalSince(recoveredAt)
               >= Self.recoveredTransientSeconds {
            return false
        }
        return true
    }

    func dismiss() {
        if presentation.dismissible { dismissedEpisode = episode }
    }

    enum RetryOutcome: Equatable {
        case sent
        case deferredBackground
        case deferredOffline
        case denied
    }

    /// Manual retry, exactly once per FAILED episode. While
    /// the app is inactive (background/minimized/other Space)
    /// or the snapshot is offline, the request defers without
    /// burning the episode's one retry.
    func requestRetry(appActive: Bool) -> RetryOutcome {
        guard presentation.retryMenuEnabled,
              retriedEpisode != episode else { return .denied }
        if !snapshot.isOnline {
            pendingRetry = true
            return .deferredOffline
        }
        if !appActive {
            pendingRetry = true
            return .deferredBackground
        }
        pendingRetry = false
        retriedEpisode = episode
        return .sent
    }

    /// Flush a deferred retry when conditions clear; returns
    /// true exactly once, when the caller must invoke the
    /// base retryRecovery().
    func flushDeferredRetry(appActive: Bool) -> Bool {
        guard pendingRetry else { return false }
        return requestRetry(appActive: appActive) == .sent
    }

    func reset() {
        snapshot = Snapshot()
        episode = 0
        dismissedEpisode = -1
        retriedEpisode = -1
        pendingRetry = false
        recoveredAt = nil
    }
}

@Observable
@MainActor
final class MacSessionRecovery646Adapter {
    private let core = MacSessionRecovery646Core()
    private var retryHandler: (() -> Void)?
    private(set) var appActive = true
    /// Bumped on every visible change so SwiftUI re-reads the
    /// core (the core itself is not observable).
    private(set) var revision = 0

    var snapshot: MacSessionRecovery646Core.Snapshot { core.snapshot }
    var presentation: MacSessionRecovery645.Presentation {
        core.presentation
    }
    var bannerVisible: Bool { core.bannerVisible() }
    /// Menu/banner retry is enabled exactly when base says
    /// canRetry AND a live handler is attached (G-646M-1).
    var retryEnabled: Bool {
        presentation.retryMenuEnabled && retryHandler != nil
    }

    /// Attach the live base seam (ViewerSession.retryRecovery)
    /// when the framework link exposes it.
    func attach(retryHandler: @escaping () -> Void) {
        self.retryHandler = retryHandler
        revision += 1
        flushDeferred()
    }

    func ingest(_ snapshot: MacSessionRecovery646Core.Snapshot) {
        if core.ingest(snapshot) {
            revision += 1
            flushDeferred()
        }
    }

    func requestRetry() {
        guard retryHandler != nil else { return }
        if core.requestRetry(appActive: appActive) == .sent {
            retryHandler?()
            revision += 1
        }
    }

    func dismiss() {
        core.dismiss()
        revision += 1
    }

    /// Scene-phase feed from each main window: returning to
    /// active flushes a background-deferred retry once.
    func setAppActive(_ active: Bool) {
        appActive = active
        if active { flushDeferred() }
    }

    func expireRecoveredIfNeeded() {
        if snapshot.phase == .recovered, !core.bannerVisible() {
            revision += 1
        }
    }

    /// Account switch / logout: recovery state never leaks
    /// across logins, and the old session's handler dies.
    func setAccount(_ account: String?) {
        core.reset()
        retryHandler = nil
        revision += 1
    }

    private func flushDeferred() {
        guard retryHandler != nil else { return }
        if core.flushDeferredRetry(appActive: appActive) {
            retryHandler?()
            revision += 1
        }
    }
}

/// Non-modal per-window banner. Not focusable, presents no
/// sheet — keyboard focus stays wherever the user left it.
struct MacSessionRecovery646Banner: View {
    var adapter: MacSessionRecovery646Adapter

    var body: some View {
        if adapter.bannerVisible {
            let p = adapter.presentation
            HStack(spacing: 10) {
                if p.showsProgress {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(messageText)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if p.retryBannerButtonVisible {
                    Button(
                        LocalizedStringKey(
                            MacSessionRecovery645.retryMenuTitleKey)
                    ) {
                        adapter.requestRetry()
                    }
                    .disabled(!adapter.retryEnabled)
                }
                if p.dismissible {
                    Button("Dismiss") { adapter.dismiss() }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial)
            .focusable(false)
            .accessibilityIdentifier(
                MacSessionRecovery645.bannerAccessibilityIdentifier)
            .task(id: adapter.revision) {
                // RECOVERED is transient: re-evaluate after
                // the window so the banner fades on its own.
                if adapter.snapshot.phase == .recovered {
                    try? await Task.sleep(
                        for: .seconds(
                            MacSessionRecovery646Core
                                .recoveredTransientSeconds))
                    adapter.expireRecoveredIfNeeded()
                }
            }
        }
    }

    private var messageText: String {
        let s = adapter.snapshot
        if let message = s.message, !message.isEmpty {
            return message
        }
        switch s.phase {
        case .detecting, .reconnecting:
            if !s.isOnline {
                return String(localized:
                    "session.recovery.waiting_network")
            }
            if s.attempts > 0 {
                return String(localized: "session.reconnecting")
                    + " (\(s.attempts)/\(max(s.maxRetries, s.attempts)))"
            }
            return String(localized: "session.reconnecting")
        case .recovered:
            return String(localized: "session.recovered")
        case .failed:
            return s.activeErrorMessage
                ?? String(localized: "session.recovery.failed")
        case .idle:
            return ""
        }
    }
}

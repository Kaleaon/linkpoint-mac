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
    /// Cycle 655: the deferred/sent retry is a token
    /// latch bound to its episode
    /// (MacReconnectRetry655), not a bare bool — a
    /// deferred request can no longer survive into
    /// (and auto-fire on) a later FAILED episode.
    /// Cycle 656: typed resolution state wraps the
    /// c655 latch (MacReconnectRetryResolution656) —
    /// a terminal refusal blocks re-issue for the
    /// episode instead of re-arming into a loop.
    private(set) var retryResolution =
        MacReconnectRetryResolution656.State()
    var retryLatch: MacReconnectRetry655.Latch {
        retryResolution.latch
    }
    var retryBlocked: Bool { retryResolution.blocked }
    var lastRetryOutcome:
        MacReconnectRetryResolution656.Outcome? {
        retryResolution.retainedOutcome
    }
    private var sentRetryToken = 0
    var pendingRetry: Bool { retryLatch.pending }
    var pendingRetryToken: Int {
        retryLatch.pendingToken
    }
    var alreadyRetriedCurrentEpisode: Bool {
        retriedEpisode == episode
    }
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
                break
            case .idle:
                recoveredAt = nil
            }
        }
        // Cycle 655 (M655-3): state-driven resolution
        // on every ingest — leaving FAILED, a
        // canRetry withdrawal, or an episode-identity
        // change clears the pending token; an
        // unchanged FAILED episode (offline/online
        // toggles included) keeps it.
        retryResolution =
            MacReconnectRetryResolution656.observe(
                retryResolution,
                currentEpisode: episode,
                snapshot: snapshot)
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
        case duplicatePending
        case denied
    }

    /// Manual retry, exactly once per FAILED episode
    /// (cycle 655 token latch). While the app is
    /// inactive (background/minimized/other Space)
    /// or the snapshot is offline, the issued token
    /// defers without burning the episode's one
    /// retry; a second request while one is pending
    /// is duplicatePending and mints nothing. The
    /// latch stays pending after `sent` until
    /// observe() sees recovery leave FAILED (or a
    /// consumer refusal releases the token), so the
    /// menu/banner stay disabled meanwhile.
    func requestRetry(appActive: Bool) -> RetryOutcome {
        guard presentation.retryMenuEnabled,
              retriedEpisode != episode else { return .denied }
        let result =
            MacReconnectRetryResolution656.issue(
                retryResolution,
                presentedEpisode: episode,
                currentEpisode: episode,
                snapshot: snapshot)
        guard result.verdict == .issued else {
            return result.verdict == .duplicatePending
                ? .duplicatePending : .denied
        }
        retryResolution = result.state
        if !snapshot.isOnline { return .deferredOffline }
        if !appActive { return .deferredBackground }
        retriedEpisode = episode
        sentRetryToken = result.token
        return .sent
    }

    /// Flush a deferred retry when conditions clear;
    /// returns true exactly once, when the caller
    /// must invoke the base retryRecovery(). Only
    /// the token minted for the CURRENT episode can
    /// flush — observe() has already cleared any
    /// token whose episode ended.
    func flushDeferredRetry(appActive: Bool) -> Bool {
        guard pendingRetry,
              retriedEpisode != episode,
              presentation.retryMenuEnabled,
              snapshot.isOnline, appActive else {
            return false
        }
        retriedEpisode = episode
        sentRetryToken = retryLatch.pendingToken
        return true
    }

    /// Typed consumer resolution (cycle 656
    /// M656-1/2): accepted keeps the latch pending
    /// and the episode retried; refusedRetryable
    /// re-arms this episode's one retry;
    /// refusedTerminal keeps it retried and blocked
    /// until the episode changes. Stale tokens and
    /// re-resolving an accepted token are ignored.
    @discardableResult
    func resolveRetry(
        token: Int,
        outcome: MacReconnectRetryResolution656.Outcome
    ) -> Bool {
        let result =
            MacReconnectRetryResolution656.resolve(
                retryResolution, token: token,
                outcome: outcome)
        guard result.verdict == .resolved else {
            return false
        }
        retryResolution = result.state
        if outcome == .refusedRetryable,
           token == sentRetryToken {
            sentRetryToken = 0
            retriedEpisode = -1
        }
        return true
    }

    /// Consumer refusal (cycle 655 M655-3), kept as
    /// the refusedRetryable spelling (cycle 656
    /// M656-4): releases only the exact pending
    /// token and re-arms; an accepted token can no
    /// longer be released through this path.
    @discardableResult
    func releaseRetry(token: Int) -> Bool {
        resolveRetry(token: token,
                     outcome: .refusedRetryable)
    }

    func reset() {
        snapshot = Snapshot()
        // Cycle 655: episode and token sequence stay
        // monotonic across logout/login — identities
        // are never reused for a later account.
        dismissedEpisode = -1
        retriedEpisode = -1
        retryResolution =
            MacReconnectRetryResolution656.cancel(
                retryResolution)
        sentRetryToken = 0
        recoveredAt = nil
    }
}

@Observable
@MainActor
final class MacSessionRecovery646Adapter {
    private let core = MacSessionRecovery646Core()
    /// Cycle 659: the seam carries the exact
    /// minted token so the consumer can answer
    /// it via resolveRetry(token:outcome:).
    private var retryHandler: ((Int) -> Void)?
    private(set) var appActive = true
    /// Bumped on every visible change so SwiftUI re-reads the
    /// core (the core itself is not observable).
    private(set) var revision = 0

    var snapshot: MacSessionRecovery646Core.Snapshot { core.snapshot }
    var presentation: MacSessionRecovery645.Presentation {
        core.presentation
    }
    var bannerVisible: Bool { core.bannerVisible() }
    /// Menu/banner retry is enabled exactly when a
    /// fresh token would mint (FAILED+canRetry, no
    /// request pending, episode not yet retried —
    /// cycle 655 M655-4) AND a live handler is
    /// attached (G-646M-1).
    var retryEnabled: Bool {
        MacReconnectRetryResolution656.actionEnabled(
            core.retryResolution,
            currentEpisode: core.episode,
            snapshot: core.snapshot,
            handlerAttached: retryHandler != nil,
            alreadyRetried:
                core.alreadyRetriedCurrentEpisode)
    }
    /// The outstanding retry token (0 = none), for
    /// consumer-refusal correlation (cycle 655).
    var pendingRetryToken: Int { core.pendingRetryToken }
    /// Terminal-refusal block + retained outcome for
    /// windows opened after the refusal (cycle 656).
    var retryBlocked: Bool { core.retryBlocked }
    var lastRetryOutcome:
        MacReconnectRetryResolution656.Outcome? {
        core.lastRetryOutcome
    }

    /// Typed consumer resolution (cycle 656); a
    /// stale token is ignored.
    func resolveRetry(
        token: Int,
        outcome: MacReconnectRetryResolution656.Outcome
    ) {
        if core.resolveRetry(token: token,
                             outcome: outcome) {
            revision += 1
        }
    }

    /// Consumer refusal of the pending token; a
    /// stale token is ignored (cycle 655 M655-3).
    func releaseRetry(token: Int) {
        if core.releaseRetry(token: token) {
            revision += 1
        }
    }

    /// Attach the live base seam (ViewerSession.retryRecovery)
    /// when the framework link exposes it. The handler
    /// receives the minted token and must answer it
    /// exactly once via resolveRetry (cycle 659).
    func attach(retryHandler: @escaping (Int) -> Void) {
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
        let outcome = core.requestRetry(appActive: appActive)
        if outcome == .sent {
            retryHandler?(core.pendingRetryToken)
        }
        if outcome != .denied
            && outcome != .duplicatePending {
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
            retryHandler?(core.pendingRetryToken)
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

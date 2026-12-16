import Foundation
import LinkpointBase
import Observation

// Mirror cycle 649 (macOS) - G-646M-1 base recoveryState
// link: the c646 banner/menu adapter now has its
// session-side feeder, following the c648 friends-feed
// precedent (attach/detach, 1s poll, synchronous `.value`
// snapshot, equality-suppressed ingest in the c646 core).
// Semantics translated from the iOS c648 bridge, expressed
// in macOS parameters: this feed drives the per-window
// non-modal banner and the Session-menu Retry Reconnect
// item (Cmd-Shift-R) - no sheet, no focus theft, other
// windows unaffected.
//
// Base surface (linkpoint-base PR #33, read c645/c648):
// `ViewerSession.recoveryState:
// StateFlow<SessionRecoveryState>` (phase IDLE / DETECTING
// / RECONNECTING / RECOVERED / FAILED, attempts,
// maxRetries, isOnline, message, activeError, canRetry)
// and `retryRecovery()` manual retry of exhausted tasks.
//
// Mapping rules (no invented state):
//   * unknown phase names are ignored, never guessed;
//   * IDLE only clears a banner this feed itself raised;
//   * RECOVERED is forwarded only after a base-raised
//     detecting/reconnecting/failed phase, so a stray or
//     replayed value never announces an unseen recovery;
//   * exact duplicate snapshots are dropped (poll replay);
//   * negative attempt counts clamp to zero;
//   * blank message text is dropped, never rendered;
//   * canRetry passes through exactly - the menu/banner
//     retry enables only when base says so AND the live
//     retryRecovery handler below is attached.
//
// FIRST XCODE BUILD: confirm in the generated header the
// `recoveryState` / `retryRecovery` spellings, the
// SessionRecoveryState field names/types, and the phase
// enum's string form (read via String(describing:) and
// normalized below, so qualified or bare names both map).
// `activeError` is deliberately not read yet - its type
// is unconfirmed, and the shell never renders raw
// diagnostics; the sanitized `message` carries the text.
// No live ViewerSession exists in the shell yet, so
// nothing attaches this until the session cycle - until
// then the banner stays hidden, the menu item stays
// disabled, and nothing fakes a live retry.
// UNVERIFIED-ON-APPLE (no Xcode).

/// One base `SessionRecoveryState` as the mapper consumes
/// it; vectors drive the mapper with these, no framework
/// needed.
struct MacSessionRecovery649FeedEntry: Equatable {
    let phaseName: String
    var attempts: Int
    var maxRetries: Int
    var isOnline: Bool
    var message: String?
    var canRetry: Bool
}

/// Stateful mapper: one per session adapter. Tracks what
/// the base feed last raised so IDLE/RECOVERED gating and
/// duplicate suppression can be decided without inventing
/// state. Returns the c645 snapshot to ingest, or nil to
/// leave the banner exactly as it is.
struct MacSessionRecovery649Mapper {
    private var lastEntry: MacSessionRecovery649FeedEntry?
    private var lastRaisedPhase: MacSessionRecovery645.Phase?

    /// True while the banner shows a base-raised phase.
    var baseFeedActive: Bool { lastRaisedPhase != nil }

    mutating func map(
        _ entry: MacSessionRecovery649FeedEntry
    ) -> MacSessionRecovery645.Snapshot? {
        if entry == lastEntry { return nil }
        lastEntry = entry
        let name = Self.normalized(entry.phaseName)
        if name == "idle" {
            guard lastRaisedPhase != nil else { return nil }
            lastRaisedPhase = nil
            return MacSessionRecovery645.Snapshot()
        }
        let phase: MacSessionRecovery645.Phase
        switch name {
        case "detecting": phase = .detecting
        case "reconnecting": phase = .reconnecting
        case "recovered": phase = .recovered
        case "failed": phase = .failed
        default: return nil
        }
        if phase == .recovered, lastRaisedPhase == nil {
            return nil
        }
        lastRaisedPhase = phase == .recovered ? nil : phase
        let message = entry.message?.trimmingCharacters(
            in: .whitespacesAndNewlines)
        return MacSessionRecovery645.Snapshot(
            phase: phase,
            attempts: max(entry.attempts, 0),
            maxRetries: max(entry.maxRetries, 0),
            isOnline: entry.isOnline,
            message: (message?.isEmpty ?? true) ? nil : message,
            activeErrorMessage: nil,
            canRetry: entry.canRetry)
    }

    mutating func reset() {
        lastEntry = nil
        lastRaisedPhase = nil
    }

    /// Kotlin enum name, possibly qualified
    /// (`RecoveryPhase.RECONNECTING`), to its bare
    /// lowercased tail.
    static func normalized(_ name: String) -> String {
        let tail = name.split(separator: ".").last
            .map(String.init) ?? name
        return tail.trimmingCharacters(
            in: .whitespacesAndNewlines).lowercased()
    }
}

/// Session-side feeder for the c646 recovery adapter. The
/// session cycle calls attach once a live ViewerSession
/// exists; Log Out / account switch calls detach first
/// (before the c646 adapter's setAccount clears the retry
/// handler), which stops polling and clears a base-raised
/// banner so no previous account's recovery state leaks
/// across logins.
@Observable
@MainActor
final class MacSessionRecovery649SessionAdapter {
    private(set) var isSessionAttached = false

    @ObservationIgnored
    private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored
    private weak var recovery: MacSessionRecovery646Adapter?
    @ObservationIgnored
    private var mapper = MacSessionRecovery649Mapper()
    @ObservationIgnored private var pollTimer: Timer?

    func attach(
        session: LinkpointBase.ViewerSession,
        into recovery: MacSessionRecovery646Adapter
    ) {
        self.session = session
        self.recovery = recovery
        mapper.reset()
        isSessionAttached = true
        // Live retry seam: Session menu / banner button
        // reach base retryRecovery() exactly once per
        // FAILED episode (c646 core enforces it). The
        // base answer resolves the exact token (cycle
        // 659, G-646M-1): count > 0 accepted, 0/error
        // refusedRetryable so a no-work call re-arms
        // the episode instead of burning it. The
        // completion may land off the main actor and
        // after logout/account switch — the hop plus
        // c656 stale-token refusal keep that inert.
        // Suspend spelling per the connect(result:)
        // precedent; FIRST XCODE BUILD confirms it.
        recovery.attach { [weak recovery] token in
            session.retryRecovery { count, error in
                let outcome = MacRetryFlush659.classify(
                    retriedCount: count.map {
                        Int(truncating: $0)
                    },
                    hasError: error != nil)
                Task { @MainActor in
                    recovery?.resolveRetry(
                        token: token, outcome: outcome)
                }
            }
        }
        startPolling()
        refreshFromCore()
    }

    func detach() {
        stopPolling()
        session = nil
        if isSessionAttached { isSessionAttached = false }
        if mapper.baseFeedActive {
            recovery?.ingest(MacSessionRecovery645.Snapshot())
        }
        mapper.reset()
        recovery = nil
    }

    /// Alias matching the other adapters' Log Out spelling.
    func resetOnDisconnected() {
        detach()
    }

    private func startPolling() {
        guard pollTimer == nil, session != nil else { return }
        pollTimer = Timer.scheduledTimer(
            withTimeInterval: 1.0, repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshFromCore() }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    /// One synchronous snapshot of base `recoveryState`,
    /// mapped and ingested; the mapper drops duplicates
    /// and the c646 core suppresses identical snapshots,
    /// so a steady state never churns the banner.
    func refreshFromCore() {
        guard let session, let recovery else { return }
        guard let state = session.recoveryState.value
            as? LinkpointBase.SessionRecoveryState
        else { return }
        let entry = MacSessionRecovery649FeedEntry(
            phaseName: String(describing: state.phase),
            attempts: Int(state.attempts),
            maxRetries: Int(state.maxRetries),
            isOnline: state.isOnline,
            message: state.message,
            canRetry: state.canRetry)
        if let snapshot = mapper.map(entry) {
            recovery.ingest(snapshot)
        }
    }
}

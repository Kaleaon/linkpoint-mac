import Foundation

// Mirror cycle 507 (macOS) — Android PR #380 "Fix
// disconnect ordering, retry cancellation, and FGS
// sync" (merge b90f15c1 = Android head at brief
// time, 8 files), read exactly via PAT
// (GH_LIMIT=1000000, uppercase GET pulls/380/files).
//
// Exact origin semantics (the diff, not the PR body):
//  - ViewerSession KickUser: the Disconnected(kicked)
//    notice is emitted BEFORE teardown runs (was:
//    inside the teardown coroutine, after it), so
//    observers see the kick reason while session
//    state still exists. Blank reason defaults to
//    "You were disconnected by the simulator".
//  - ViewerHost on kicked notice: lastDisconnectWasKick
//    = true AND userWantsConnected = false, the
//    auto-reconnect controller is cancelled, and the
//    foreground service is stopped — a kick never
//    auto-reconnects. Retained secret/remember are
//    NOT cleared (manual reconnect stays possible).
//  - retainedRemember: the login's remember flag is
//    retained alongside grid/name/secret and passed
//    to the auto-reconnect login (was: hardcoded
//    remember = true); cleared on logout and on
//    saved-account switch, with the secret.
//  - canAutoReconnectCredentials(grid, name, secret,
//    hasLocalSecret): false for nil grid or blank
//    name; otherwise a non-empty secret, OR the
//    LOCAL grid (key "local") with an active local
//    secret. Used by both canAutoReconnect and the
//    reconnect starter (the starter previously had
//    the LOCAL arm, canAutoReconnect did not).
//  - awaitReconnectAttempt: poll every 500 ms up to
//    45 s. CONNECTED -> CONNECTED; NeedsMfa ->
//    onNeedsMfa (stop service) + ABORT; Failed while
//    DISCONNECTED -> RETRY; timeout OR user intent
//    revoked -> onTimeoutCleanup (cancel login job,
//    cancelConnection, loginUi = Idle) + RETRY, with
//    a final CONNECTED check winning over cleanup.
//  - ViewerService.updateNotification gains explicit
//    clearStatusText / clearNowPlaying /
//    clearVoiceCallLabel: an explicit clear resets
//    status to the default and drops now-playing /
//    voice-call labels instead of resurrecting the
//    last values; a non-nil blank also clears; nil
//    without clear retains the previous value. The
//    host sync passes clear* whenever the resolved
//    value is absent, and FGS sync is consolidated
//    through syncForegroundService (Reconnecting…
//    override on RECONNECTING; no duplicate
//    "Connected" notification writes).
//  - PowerAndWifiLockManager wake-lock reasons are
//    reference-counted: overlapping acquires for one
//    reason need matching releases before the
//    underlying lock drops; blank reason -> "handshake".
//
// macOS translation (own parameters, never an iOS
// or Android copy): no foreground service, wake
// lock, or Wi-Fi lock exists here. The status
// surface is the menu-bar / Dock status label set
// (explicit-clear semantics preserved so a stale
// now-playing or voice label never resurrects after
// disconnect); the refcounted reason set maps to
// NSProcessInfo activity assertions held across a
// reconnect window; kick stops that surface and
// cancels auto-reconnect in the login/session
// window. Multi-window: the notice is emitted to
// the owning session window before its teardown,
// so other windows keep their own state. No ATS,
// entitlement, or sandbox change. Base session /
// notice seam untouched (U-67 in flight) — this is
// shell policy until base carries KickUser ordering.
//
// Defects recorded, not copied:
//  - awaitReconnectAttempt never validates
//    timeoutMs/pollIntervalMs: pollIntervalMs <= 0
//    with waitedMs += pollIntervalMs can spin
//    forever. Here both are validated (> 0) and an
//    invalid pair resolves to cleanup+retry at once.
//  - At exactly the timeout, Android's loop exits
//    before re-checking NeedsMfa, so an MFA demand
//    arriving in the final poll is treated as a
//    timeout cleanup+retry (which would retry into
//    MFA). Here MFA is checked before timeout.
//  - Wake-lock release of an unmatched reason while
//    the set is empty still releases the underlying
//    lock, and acquire counts a reason even when
//    the lock factory fails. Here an unmatched
//    release is a no-op and the caller begins the
//    assertion only on the first acquire.
//  - Kick leaves retainedSecret in memory
//    indefinitely (only logout/switch clear it).
//    Kept for manual-reconnect parity, recorded as
//    a base follow-up rather than silently changed.

enum MacDisconnectOrdering507 {
    static let defaultKickReason =
        "You were disconnected by the simulator"
    static let localGridKey = "local"
    static let reconnectAttemptTimeoutMs: Int64 = 45_000
    static let reconnectPollIntervalMs: Int64 = 500
    static let reconnectingStatus = "Reconnecting…"
    static let defaultActivityReason = "handshake"

    // MARK: Kick ordering

    enum KickStep: Equatable {
        case emitNotice, teardown
    }

    /// Notice first, teardown second — the whole
    /// point of #380's ViewerSession change.
    static let kickSequence: [KickStep] =
        [.emitNotice, .teardown]

    static func kickReason(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty ? defaultKickReason : raw
    }

    struct KickEffects: Equatable {
        var lastDisconnectWasKick = true
        var userWantsConnected = false
        var cancelAutoReconnect = true
        /// macOS: clear menu-bar/Dock status labels
        /// and end any reconnect activity assertion.
        var stopStatusSurface = true
        /// Retained credentials survive a kick for
        /// manual reconnect (Android parity).
        var clearRetainedCredentials = false
    }

    static func kickEffects() -> KickEffects { KickEffects() }

    // MARK: Retained login + remember

    struct RetainedLogin507: Equatable {
        private(set) var userWantsConnected = false
        private(set) var gridKey: String?
        private(set) var name = ""
        private(set) var secret = ""
        private(set) var remember = false

        mutating func retain(gridKey: String, name: String,
                             secret: String, remember: Bool) {
            userWantsConnected = true
            self.gridKey = gridKey
            self.name = name
            self.secret = secret
            self.remember = remember
        }

        /// Logout and saved-account switch: secret and
        /// remember cleared, caller cancels reconnect.
        @discardableResult
        mutating func clearOnLogoutOrSwitch() -> Bool {
            userWantsConnected = false
            secret = ""
            remember = false
            return true
        }

        /// The reconnect login replays the retained
        /// remember flag, never a hardcoded true.
        var reconnectRemember: Bool { remember }
    }

    static func canAutoReconnectCredentials(
        gridKey: String?, name: String, secret: String,
        hasLocalSecret: Bool) -> Bool {
        guard let gridKey,
              !name.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty
        else { return false }
        return !secret.isEmpty
            || (gridKey == localGridKey && hasLocalSecret)
    }

    // MARK: Reconnect attempt wait

    enum AttemptState: Equatable {
        case connected, reconnecting, connecting, disconnected
    }
    enum AttemptLoginUi: Equatable {
        case idle, working, needsMfa, failed
    }
    enum AttemptDecision: Equatable {
        case connected
        /// Stop the status surface, abort the loop.
        case abortForMfa
        /// Clean failure: next attempt, no cleanup.
        case retry
        /// Timeout / intent revoked / invalid timing:
        /// cancel login job + connection, loginUi idle,
        /// then retry.
        case retryAfterCleanup
        case keepWaiting
    }

    static func reconnectAttemptDecision(
        state: AttemptState, loginUi: AttemptLoginUi,
        waitedMs: Int64, userWantsConnected: Bool,
        timeoutMs: Int64 = reconnectAttemptTimeoutMs,
        pollIntervalMs: Int64 = reconnectPollIntervalMs
    ) -> AttemptDecision {
        if state == .connected { return .connected }
        if loginUi == .needsMfa { return .abortForMfa }
        if loginUi == .failed && state == .disconnected {
            return .retry
        }
        guard timeoutMs > 0, pollIntervalMs > 0 else {
            return .retryAfterCleanup
        }
        if !userWantsConnected || waitedMs >= timeoutMs {
            return .retryAfterCleanup
        }
        return .keepWaiting
    }

    // MARK: Status labels (explicit clear)

    struct StatusLabels: Equatable {
        var status: String?
        var nowPlaying: String?
        var voiceCallLabel: String?
        init(status: String? = nil, nowPlaying: String? = nil,
             voiceCallLabel: String? = nil) {
            self.status = status
            self.nowPlaying = nowPlaying
            self.voiceCallLabel = voiceCallLabel
        }
    }

    /// nil + no clear retains; explicit clear or a
    /// non-nil blank drops the label (status falls
    /// back to the caller's default, nil here so the
    /// menu-bar item hides instead of going stale).
    static func resolveLabels(
        previous: StatusLabels,
        status: String?, clearStatus: Bool,
        nowPlaying: String?, clearNowPlaying: Bool,
        voiceCallLabel: String?, clearVoiceCallLabel: Bool
    ) -> StatusLabels {
        func resolve(_ new: String?, _ clear: Bool,
                     _ old: String?) -> String? {
            if clear { return nil }
            guard let new else { return old }
            let trimmed = new.trimmingCharacters(
                in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : new
        }
        return StatusLabels(
            status: resolve(status, clearStatus, previous.status),
            nowPlaying: resolve(nowPlaying, clearNowPlaying,
                                previous.nowPlaying),
            voiceCallLabel: resolve(voiceCallLabel,
                                    clearVoiceCallLabel,
                                    previous.voiceCallLabel))
    }

    // MARK: Refcounted activity assertions

    struct ActivityAssertions: Equatable {
        private(set) var counts: [String: Int] = [:]
        var activeReasons: Set<String> { Set(counts.keys) }
        var isHeld: Bool { !counts.isEmpty }

        static func cleanReason(_ raw: String) -> String {
            let trimmed = raw.trimmingCharacters(
                in: .whitespacesAndNewlines)
            return trimmed.isEmpty
                ? MacDisconnectOrdering507.defaultActivityReason
                : trimmed
        }

        /// Returns true when the caller must begin the
        /// underlying assertion (first reason overall).
        @discardableResult
        mutating func acquire(reason: String) -> Bool {
            let key = Self.cleanReason(reason)
            let wasEmpty = counts.isEmpty
            counts[key, default: 0] += 1
            return wasEmpty
        }

        /// Returns true when the caller must end the
        /// underlying assertion (last reference gone).
        /// Unmatched release is a no-op.
        @discardableResult
        mutating func release(reason: String) -> Bool {
            let key = Self.cleanReason(reason)
            guard let count = counts[key] else { return false }
            if count <= 1 { counts.removeValue(forKey: key) }
            else { counts[key] = count - 1 }
            return counts.isEmpty
        }
    }
}

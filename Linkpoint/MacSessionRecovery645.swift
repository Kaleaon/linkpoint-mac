import Foundation

// Mirror cycle 645 (macOS) — linkpoint-base
// f9daa792..4d4101fc (22 commits, PRs #27/#32/#33/#36/#38,
// read exactly via PAT compare API). The shell-facing
// contract in that delta: ConnectionState gains RECOVERING;
// RecoveryPhase {IDLE, DETECTING, RECONNECTING, RECOVERED,
// FAILED}; SessionRecoveryState snapshot (phase, attempts,
// maxRetries, isOnline, message, activeError, canRetry)
// exposed as ViewerSession.recoveryState; retryRecovery()
// manual retry of exhausted tasks; budgets — event-queue
// recoveries 3, caps recovery retries 3, circuit recovery
// retries 2, EventQueue consecutive-failure budget 5 with
// 1s*failures backoff and an onHealthy reset; six new
// string keys (session.reconnecting[.attempt],
// session.recovered, session.recovery.failed,
// session.recovery.waiting_network, session.retry_reconnect)
// in en/fr/ja. BaseHttp/CapabilityAssetCache/release
// workflow are base-internal (appleMain HttpCFNetwork
// already rides BaseHttp in base) — no shell surface.
//
// Credited prior macOS work, not duplicated:
// MacConnectionState424.reconnecting + MacNetworkRecovery424
// (cycle 424 Android handover policy: watchdog, caps-exit,
// redaction). That policy predates the base verbs and used
// Android's numbers (EventQueue 15 transient failures);
// the base contract now governs, so this file is the
// binding alignment layer: base RECOVERING maps onto the
// shell's existing .reconnecting (no second state), the
// base budgets supersede where they differ, and the
// snapshot drives presentation. Live wiring waits on the
// macOS base-framework link exposing recoveryState /
// retryRecovery — nothing here fakes a live retry.
//
// macOS translation, never an iOS copy: recovery state is
// per session window in a multi-window desktop UI; the
// banner is non-modal (the world stays visible behind it,
// other windows unaffected), Retry Reconnect is a menu-bar
// item (Session menu, Cmd-Shift-R) enabled exactly when
// canRetry, mirrored by a banner button for mouse users;
// FAILED keeps the sanitized reason visible until
// dismissed or retried; RECOVERED is transient. Sandbox /
// entitlements unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacSessionRecovery645 {
    // Base budgets (ViewerSession / Caps, 4d4101fc).
    static let maxEventQueueRecoveries = 3
    static let capsRecoveryMaxRetries = 3
    static let circuitRecoveryMaxRetries = 2
    static let eventQueueMaxConsecutiveFailures = 5
    static let eventQueueRetryBaseDelayMs: Int64 = 1_000

    enum Phase: String, Equatable {
        case idle, detecting, reconnecting, recovered, failed
    }

    /// Mirror of base SessionRecoveryState (activeError is
    /// carried as its sanitized message; the shell never
    /// renders raw diagnostics).
    struct Snapshot: Equatable {
        var phase: Phase = .idle
        var attempts: Int = 0
        var maxRetries: Int = 0
        var isOnline: Bool = true
        var message: String?
        var activeErrorMessage: String?
        var canRetry: Bool = false
    }

    /// Base ConnectionState.RECOVERING is the shell's
    /// existing .reconnecting — one state, two names.
    static func shellState(
        baseRecovering: Bool,
        current: MacConnectionState424
    ) -> MacConnectionState424 {
        if baseRecovering { return .reconnecting }
        return current == .reconnecting ? .connected : current
    }

    struct Presentation: Equatable {
        let bannerVisible: Bool
        let messageKey: String?
        let message: String?
        let showsProgress: Bool
        let retryMenuEnabled: Bool
        let retryBannerButtonVisible: Bool
        let dismissible: Bool
        let transient: Bool
    }

    static func presentation(_ s: Snapshot) -> Presentation {
        switch s.phase {
        case .idle:
            return Presentation(
                bannerVisible: false, messageKey: nil,
                message: nil, showsProgress: false,
                retryMenuEnabled: false,
                retryBannerButtonVisible: false,
                dismissible: false, transient: false)
        case .detecting, .reconnecting:
            // Offline during recovery swaps the message to
            // waiting-for-network (base collector behaviour);
            // attempts are not burned while offline.
            let waiting = !s.isOnline
            let key = waiting
                ? "session.recovery.waiting_network"
                : (s.phase == .reconnecting && s.attempts > 0
                    ? "session.reconnecting.attempt"
                    : "session.reconnecting")
            return Presentation(
                bannerVisible: true, messageKey: key,
                message: s.message, showsProgress: !waiting,
                retryMenuEnabled: false,
                retryBannerButtonVisible: false,
                dismissible: false, transient: false)
        case .recovered:
            return Presentation(
                bannerVisible: true,
                messageKey: "session.recovered",
                message: s.message, showsProgress: false,
                retryMenuEnabled: false,
                retryBannerButtonVisible: false,
                dismissible: true, transient: true)
        case .failed:
            // Retry affordances exist exactly when base says
            // an exhausted task can be retried (canRetry);
            // the failure banner stays until dismissed.
            return Presentation(
                bannerVisible: true,
                messageKey: "session.recovery.failed",
                message: s.message, showsProgress: false,
                retryMenuEnabled: s.canRetry,
                retryBannerButtonVisible: s.canRetry,
                dismissible: true, transient: false)
        }
    }

    static let retryMenuTitleKey = "session.retry_reconnect"
    static let retryMenuShortcut = "cmd-shift-r"
    static let bannerAccessibilityIdentifier =
        "session_recovery_banner"

    /// EventQueue backoff: 1s * consecutive failures,
    /// exit (transientFailure) at the budget of 5; a
    /// healthy poll (2xx or held-poll 499/502/504) resets
    /// the counter via onHealthy. 404 is expired, never
    /// retried in place. Supersedes the cycle-424
    /// 15-failure Android number for the base path.
    enum EventQueueStep: Equatable {
        case healthyReset
        case expired
        case transientFailure(failures: Int, backoffMs: Int64)
        case exitTransientFailure
    }

    static func eventQueueStep(
        httpStatus: Int?,
        consecutiveFailures: Int
    ) -> EventQueueStep {
        if let httpStatus {
            switch httpStatus {
            case 404: return .expired
            case 499, 502, 504: return .healthyReset
            case 200...299: return .healthyReset
            default: break
            }
        }
        let failures = consecutiveFailures + 1
        if failures >= eventQueueMaxConsecutiveFailures {
            return .exitTransientFailure
        }
        return .transientFailure(
            failures: failures,
            backoffMs: eventQueueRetryBaseDelayMs
                * Int64(failures))
    }
}

import Foundation

// Mirror cycle 601 (macOS): Android bb0fb41b
// "fix(core-test): set Busy after connect in
// OfflineImTest" (1 file, SocialTest.kt +11/-2,
// parent eddd26e6, the cycle-600 target). Test-only
// on Android, but it pins two production behaviours
// the mac shell had no contract for:
//  1. connect() resets presence to ONLINE
//     (resetPresenceState), so a Busy/Away config
//     applied BEFORE connect is silently discarded;
//     it must be re-applied after connect.
//  2. Historical offline IMs (ReadOfflineMsgs) are
//     delivered to chat/offers but must NOT trigger
//     the Busy auto-reply or the Busy teleport
//     auto-decline, even when they are routed while
//     Busy. A live IM/lure while Busy still does.
// macOS gap: MacPresenceSessionAdapter.attach()
// syncs only the animation; nothing re-applies the
// config to the core after connect, and no mac type
// distinguishes historical from live IM origin.
// Base still has no presence surface (B343-2), so
// this lands as the contract the wiring consumes.
// Defect not copied: Android's test gates the
// offline fetch on a latch to force the ordering;
// production must not depend on that timing —
// suppression keys off the historical origin flag,
// so it holds whether Busy is applied before or
// after the offline batch is routed. Unknown
// origin fails closed (deliver, no auto-actions).
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacOfflinePresence601 {
    // MARK: Connect ordering

    enum Step: Equatable {
        case connect
        case applyPresence
        case routeOfflineBatch
        case routeLiveIm
    }

    /// The only safe order around a (re)connect:
    /// connect first (it resets presence to Online),
    /// then re-apply the desired config, and only
    /// then route the offline batch — so the batch
    /// is judged under the real status, and its
    /// suppression (below) is what protects it.
    static func connectPlan(
        desired: MacPresenceStatus
    ) -> [Step] {
        // Even Online is applied explicitly: a stale
        // Busy from a previous login must not leak
        // into this session's routing.
        _ = desired
        return [.connect, .applyPresence,
                .routeOfflineBatch]
    }

    /// Effective core status after a sequence:
    /// connect resets to Online; only an apply
    /// AFTER the last connect counts.
    static func effectiveStatus(
        desired: MacPresenceStatus,
        steps: [Step]
    ) -> MacPresenceStatus {
        var effective: MacPresenceStatus = .online
        for step in steps {
            switch step {
            case .connect:
                effective = .online
            case .applyPresence:
                effective = desired
            case .routeOfflineBatch, .routeLiveIm:
                break
            }
        }
        return effective
    }

    /// True when the desired status actually reached
    /// the core (applied after connect). The mac
    /// presence pill / menu checkmark must show the
    /// effective status, not the desired one, until
    /// this holds — showing Busy while the core is
    /// Online is the silent-loss bug bb0fb41b pins.
    static func presenceReachedCore(
        desired: MacPresenceStatus,
        steps: [Step]
    ) -> Bool {
        effectiveStatus(desired: desired, steps: steps)
            == desired
    }

    // MARK: IM routing

    enum Origin: Equatable {
        case live
        case historicalOffline
        /// Origin not proven live: fail closed.
        case unknown
    }

    enum Kind: Equatable {
        case agentIm
        case teleportLure
        case other
    }

    struct Route: Equatable {
        /// Always true: historical IMs still land
        /// in chat, historical lures in offers.
        var deliver: Bool
        var autoReplyText: String?
        var autoDeclineTeleport: Bool
        /// Why auto-actions were suppressed, for
        /// the diagnostics window; nil when a live
        /// auto-action was allowed or none applied.
        var suppressionReason: String?
    }

    static func route(
        origin: Origin,
        kind: Kind,
        config: MacPresenceConfig
    ) -> Route {
        guard origin == .live else {
            return Route(
                deliver: true,
                autoReplyText: nil,
                autoDeclineTeleport: false,
                suppressionReason: origin == .unknown
                    ? "origin-unknown"
                    : "historical-offline")
        }
        switch kind {
        case .agentIm:
            return Route(
                deliver: true,
                autoReplyText:
                    config.activeAutoReplyText(),
                autoDeclineTeleport: false,
                suppressionReason: nil)
        case .teleportLure:
            let decline = config.status == .busy
                && config.busyAutoDeclineTp
            return Route(
                deliver: true,
                autoReplyText: nil,
                autoDeclineTeleport: decline,
                suppressionReason: nil)
        case .other:
            return Route(
                deliver: true,
                autoReplyText: nil,
                autoDeclineTeleport: false,
                suppressionReason: nil)
        }
    }
}

// Golden checks for mirror cycle 601 (Android
// bb0fb41b OfflineImTest Busy-after-connect).
// Pure data + self-check; mirrored by the python
// replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacOfflinePresence601TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacOfflinePresence601
        let busy = MacPresenceConfig(
            status: .busy,
            busyMessage: "Currently busy",
            busyAutoDeclineTp: true)
        let busyNoDecline = MacPresenceConfig(
            status: .busy,
            busyMessage: "Currently busy",
            busyAutoDeclineTp: false)
        let away = MacPresenceConfig(status: .away)
        let online = MacPresenceConfig(status: .online)

        // Connect resets: Busy applied before
        // connect is lost (the bb0fb41b bug).
        check(P.effectiveStatus(
                desired: .busy,
                steps: [.applyPresence, .connect])
              == .online, "busy-before-connect-lost")
        check(!P.presenceReachedCore(
                desired: .busy,
                steps: [.applyPresence, .connect]),
              "busy-before-connect-not-reached")
        // Re-applied after connect: it sticks.
        check(P.effectiveStatus(
                desired: .busy,
                steps: [.connect, .applyPresence])
              == .busy, "busy-after-connect-sticks")
        check(P.presenceReachedCore(
                desired: .away,
                steps: P.connectPlan(desired: .away)),
              "plan-reaches-core")
        check(P.connectPlan(desired: .busy)
              == [.connect, .applyPresence,
                  .routeOfflineBatch], "plan-order")
        // Reconnect resets again.
        check(P.effectiveStatus(
                desired: .busy,
                steps: [.connect, .applyPresence,
                        .connect])
              == .online, "reconnect-resets")

        // Historical offline IM while Busy:
        // delivered, no auto-reply.
        let histIm = P.route(origin: .historicalOffline,
                             kind: .agentIm, config: busy)
        check(histIm.deliver
              && histIm.autoReplyText == nil
              && !histIm.autoDeclineTeleport
              && histIm.suppressionReason
                  == "historical-offline",
              "historical-im-suppressed")
        // Historical lure while Busy: delivered to
        // offers, no auto-decline.
        let histLure = P.route(
            origin: .historicalOffline,
            kind: .teleportLure, config: busy)
        check(histLure.deliver
              && !histLure.autoDeclineTeleport,
              "historical-lure-suppressed")
        // Live IM while Busy still auto-replies
        // with the configured text.
        let liveIm = P.route(origin: .live,
                             kind: .agentIm, config: busy)
        check(liveIm.autoReplyText == "Currently busy",
              "live-im-auto-reply")
        // Live lure while Busy + flag: declined;
        // flag off: not declined.
        check(P.route(origin: .live,
                      kind: .teleportLure, config: busy)
              .autoDeclineTeleport, "live-lure-declined")
        check(!P.route(origin: .live,
                       kind: .teleportLure,
                       config: busyNoDecline)
              .autoDeclineTeleport, "live-lure-flag-off")
        // Away live IM replies; historical does not.
        check(P.route(origin: .live, kind: .agentIm,
                      config: away).autoReplyText != nil,
              "away-live-reply")
        check(P.route(origin: .historicalOffline,
                      kind: .agentIm, config: away)
              .autoReplyText == nil,
              "away-historical-suppressed")
        // Online never auto-replies or declines.
        check(P.route(origin: .live, kind: .agentIm,
                      config: online).autoReplyText == nil,
              "online-no-reply")
        check(!P.route(origin: .live,
                       kind: .teleportLure, config: online)
              .autoDeclineTeleport, "online-no-decline")
        // Unknown origin fails closed.
        let unknown = P.route(origin: .unknown,
                              kind: .agentIm, config: busy)
        check(unknown.deliver
              && unknown.autoReplyText == nil
              && unknown.suppressionReason
                  == "origin-unknown",
              "unknown-fail-closed")
        // Other kinds never auto-act, even live.
        let other = P.route(origin: .live, kind: .other,
                            config: busy)
        check(other.deliver && other.autoReplyText == nil
              && !other.autoDeclineTeleport,
              "other-no-auto-action")
        return failed
    }
}

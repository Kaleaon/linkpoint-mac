import Foundation

// Mirror cycle 630 test vectors: @Observable batch 12
// (4 session adapters). No network, no session attach:
// presence/chat-log only detach and re-save equal
// values, script-dialog polls with no session, radar
// exercises history/request bookkeeping only.

@MainActor
enum MacObservable630TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy630.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy630.migratedAfterBatch == 47)
        check("remaining-approx",
            MacObservablePolicy630.remainingApprox == 49)
        check("suppress-equal",
            MacObservablePolicy630.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy630.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy630.mayIgnore(
                isReadByView: true))

        // Presence: detached by default; equal settings
        // save and detach are safe no-ops for config.
        let presence = MacPresenceSessionAdapter()
        check("presence-detached", !presence.isAttached)
        let configBefore = presence.config
        presence.updatePresenceSettings(
            awayMessage: configBefore.awayMessage,
            busyMessage: configBefore.busyMessage,
            busyAutoDeclineTp: configBefore.busyAutoDeclineTp)
        check("presence-config-stable",
            presence.config == configBefore)
        presence.detach()
        check("presence-still-detached",
            !presence.isAttached
                && presence.config.status == .online
                && presence.lastError == nil)

        // Script dialog: no session, empty queue, poll
        // and dismiss are safe.
        let dialog = MacScriptDialogAdapter()
        check("dialog-empty",
            dialog.current == nil
                && dialog.queuedCount == 0
                && dialog.notifications.isEmpty
                && dialog.unreadNotificationCount == 0)
        dialog.refreshFromCore()
        dialog.dismissCurrent()
        dialog.detach()
        check("dialog-still-empty",
            dialog.current == nil
                && dialog.queuedCount == 0)

        // Radar: idle Auto-Pilot, duplicate teleport
        // request ignored, decline/reset clear safely.
        let radar = MacRadarSessionAdapter()
        check("radar-idle",
            radar.autoPilot == .idle
                && !radar.canGoBack
                && !radar.canGoForward
                && radar.teleportRequests.isEmpty)
        check("radar-stop-idle",
            radar.stopAutoPilot(reason: nil) == nil)
        let offerId = UUID()
        radar.receiveTeleportRequest(
            id: offerId, fromName: "Resident",
            text: "Come here", fromId: UUID())
        radar.receiveTeleportRequest(
            id: offerId, fromName: "Resident",
            text: "Come here", fromId: UUID())
        check("radar-duplicate-ignored",
            radar.teleportRequests.count == 1)
        if let offer = radar.teleportRequests.first {
            radar.declineTeleportRequest(offer)
            radar.declineTeleportRequest(offer)
        }
        check("radar-declined",
            radar.teleportRequests.isEmpty)
        radar.resetOnLogout()
        check("radar-reset",
            radar.autoPilot == .idle
                && radar.teleportRequests.isEmpty)

        // Chat log: no account/session, equal consent
        // set and detach keep the empty state.
        let chatLog = MacChatLogSessionAdapter()
        check("chatlog-empty",
            chatLog.records.isEmpty
                && chatLog.selectedChannelKey == "all"
                && chatLog.channels.count == 1)
        chatLog.setChatLogsEnabled(chatLog.chatLogsEnabled)
        chatLog.loadLogs()
        chatLog.detach()
        check("chatlog-still-empty",
            chatLog.records.isEmpty
                && chatLog.selectedChannelKey == "all"
                && chatLog.channels.count == 1
                && chatLog.visibleRecords().isEmpty)

        return failures
    }
}

import Foundation

// Mirror cycle 633 test vectors: @Observable batch 15
// (4 session adapters). No network, no session attach:
// every adapter is exercised detached — resets, repeated
// clears and no-session verbs only.

@MainActor
enum MacObservable633TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy633.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy633.migratedAfterBatch == 59)
        check("remaining-approx",
            MacObservablePolicy633.remainingApprox == 37)
        check("suppress-equal",
            MacObservablePolicy633.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy633.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy633.mayIgnore(
                isReadByView: true))

        // Animation override: detached, account clears and
        // repeated disable are safe no-ops.
        let ao = MacAnimationOverrideSessionAdapter()
        check("ao-detached",
            !ao.isConnected && !ao.isEnabled
                && ao.selectedSetName == nil
                && ao.currentState == nil
                && ao.playing.isEmpty
                && ao.account == nil)
        ao.setAccount(nil)
        ao.setEnabled(false)
        ao.detach()
        ao.detach()
        check("ao-repeat-clears",
            ao.lastError == nil && !ao.isEnabled)
        ao.selectSet(named: nil)
        check("ao-deselect-nil", ao.selectedSetName == nil)

        // Asset streaming: no snapshot invented, feed
        // attach/reset settle to the honest empty state.
        let streaming = MacAssetStreamingAdapter()
        check("streaming-empty",
            streaming.snapshot == nil
                && streaming.snapshotAgeSeconds == nil
                && !streaming.feedAttached
                && streaming.diagnostics.snapshot == nil)
        streaming.attachFeed()
        streaming.attachFeed()
        check("streaming-feed-attached", streaming.feedAttached)
        streaming.reset()
        streaming.reset()
        check("streaming-reset",
            !streaming.feedAttached
                && streaming.snapshot == nil
                && streaming.capabilities
                    == MacStreamingCapabilities())

        // Asset upload: detached capability state and
        // repeated capability notes stay not-connected.
        let upload = MacAssetUploadSessionAdapter()
        check("upload-detached",
            !upload.isSessionAttached
                && upload.capabilityState == .notConnected
                && !upload.uploadBusy
                && upload.lastError == nil
                && !upload.hasUploadCapability)
        upload.noteCapabilities(
            ["NewFileAgentInventory": "https://example.invalid"])
        upload.noteInventoryState(MacInventoryState())
        check("upload-no-session-caps",
            upload.capabilityState == .notConnected
                && !upload.hasUploadCapability)
        upload.detach()
        upload.resetOnDisconnected()
        check("upload-repeat-detach",
            upload.capabilityState == .notConnected)

        // Chat history: detached clears, selection and
        // refreshes hold the no-session state.
        let history = MacChatHistorySessionAdapter()
        check("history-detached",
            history.lines.isEmpty
                && history.conversations.isEmpty
                && history.selectedResidentId == nil
                && !history.isSyncing
                && history.historyAllowed
                && !history.capsAbsent)
        history.setAccount(nil)
        history.refreshConversations()
        history.refreshFromCore()
        check("history-no-session-refresh",
            history.lines.isEmpty && !history.isSyncing)
        history.selectResident(id: "resident-1", name: "Resident")
        check("history-select",
            history.selectedResidentId == "resident-1"
                && history.selectedResidentName == "Resident")
        history.detach()
        history.detach()
        check("history-repeat-detach",
            history.selectedResidentId == nil
                && history.lines.isEmpty)
        return failures
    }
}

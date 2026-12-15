import Foundation

// Mirror cycle 631 test vectors: @Observable batch 13
// (4 session adapters). No network, no session attach:
// teleport/minimap/area-search/inventory only exercise
// detached defaults, equal-value refreshes and resets.

@MainActor
enum MacObservable631TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy631.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy631.migratedAfterBatch == 51)
        check("remaining-approx",
            MacObservablePolicy631.remainingApprox == 45)
        check("suppress-equal",
            MacObservablePolicy631.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy631.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy631.mayIgnore(
                isReadByView: true))

        // Teleport: no session, equal refresh/reset safe.
        let teleport = MacTeleportSessionAdapter()
        check("teleport-idle",
            teleport.snapshot == nil
                && teleport.pendingReissue == nil
                && teleport.lastFailure == nil
                && !teleport.canRetry
                && !teleport.canCancel)
        teleport.refreshSnapshot()
        teleport.resetOnDisconnected()
        check("teleport-still-idle",
            teleport.snapshot == nil
                && !teleport.isConnected)

        // Minimap: disconnected, equal zoom/rings/feed
        // refresh and reset are safe no-ops.
        let minimap = MacMinimapSessionAdapter()
        check("minimap-idle",
            !minimap.isConnected
                && minimap.markers.isEmpty
                && minimap.zoom == .medium
                && minimap.showRangeRings)
        minimap.setZoom(.medium)
        minimap.setShowRangeRings(true)
        minimap.refresh(feed: MacMinimapFeed(
            selfPosition: nil, regionName: nil,
            regionHandle: nil))
        minimap.refresh(feed: MacMinimapFeed(
            selfPosition: nil, regionName: nil,
            regionHandle: nil))
        minimap.resetOnDisconnected()
        check("minimap-still-idle",
            !minimap.isConnected
                && minimap.markers.isEmpty
                && minimap.selfPosition == nil)

        // Area search: detached, sort re-pick and
        // detach are safe; no results invented.
        let area = MacAreaSearchSessionAdapter()
        check("area-idle",
            area.results.isEmpty
                && !area.isSearching
                && !area.isConnected
                && area.sort == .name)
        area.sort = .name
        area.detach()
        check("area-still-idle",
            area.results.isEmpty
                && area.lastError == nil
                && area.blacklistedAssetIds.isEmpty)

        // Inventory: detached poll is a no-op, reset
        // keeps the no-session state.
        let inventory = MacInventorySessionAdapter()
        check("inventory-idle",
            !inventory.isSessionAttached
                && inventory.path.isEmpty
                && inventory.searchQuery.isEmpty)
        inventory.refreshFromCore()
        inventory.resetOnDisconnected()
        check("inventory-still-idle",
            !inventory.isSessionAttached
                && inventory.selectedFolderId == nil
                && inventory.lastError == nil)

        return failures
    }
}

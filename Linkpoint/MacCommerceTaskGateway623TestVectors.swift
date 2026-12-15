import Foundation

// Mirror cycle 623 test vectors: mac commerce +
// task-inventory capability gateways and Buy/Contents
// presentation policy. Pure checks; no sockets, no
// defaults, no windows. The async buy check is split
// out so the synchronous table stays synchronous.

enum MacCommerceTaskGateway623TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        let commerce = MacPendingBaseObjectCommerceGateway()
        check("commerce-status-pending-base",
            commerce.capabilityStatus == .pendingBase)
        check("commerce-notice-nonempty",
            !MacPendingBaseObjectCommerceGateway
                .pendingBaseNotice.isEmpty)

        let task = MacPendingBaseTaskInventoryGateway()
        check("task-status-pending-base",
            task.capabilityStatus == .pendingBase)
        check("task-cached-empty-with-session",
            task.cachedContents(localId: 42, hasSession: true)
                .isEmpty)
        check("task-cached-empty-no-session",
            task.cachedContents(localId: 42, hasSession: false)
                .isEmpty)
        check("task-request-pending-with-session",
            task.requestContents(localId: 42, hasSession: true)
                == .pendingBase)
        check("task-request-unavailable-no-session",
            task.requestContents(localId: 42, hasSession: false)
                == .unavailable)
        check("task-copy-pending",
            task.copyToInventory(localId: 42, hasSession: true)
                == .pendingBase(
                    "Copying object contents to Inventory is "
                        + "not available in this build yet."))
        check("task-copy-no-session",
            task.copyToInventory(localId: 42, hasSession: false)
                == .noSession)
        check("task-copy-and-wear-pending",
            task.copyAndWear(localId: 42, hasSession: true)
                == .pendingBase(
                    "Copy & Wear is not available in this "
                        + "build yet."))
        check("task-copy-and-wear-no-session",
            task.copyAndWear(localId: 42, hasSession: false)
                == .noSession)

        let item = MacBuySheetContentsItem(
            itemId: "item-1", name: "Widget",
            assetType: 6, nextOwnerMask: 0)
        check("task-copy-item-pending",
            task.copyItem(
                localId: 42, item: item, hasSession: true)
                == .pendingBase(
                    "Copying Widget to Inventory is not "
                        + "available in this build yet."))
        check("task-copy-item-no-session",
            task.copyItem(
                localId: 42, item: item, hasSession: false)
                == .noSession)
        check("task-remove-item-pending",
            task.removeItem(
                localId: 42, item: item, hasSession: true)
                == .pendingBase(
                    "Removing Widget from object contents "
                        + "is not available in this build yet."))
        check("task-remove-item-no-session",
            task.removeItem(
                localId: 42, item: item, hasSession: false)
                == .noSession)

        func buy(
            _ availability: MacCapabilityAvailability,
            _ hasSession: Bool,
            _ selectionCount: Int,
            _ saleType: Int
        ) -> MacCommercePresentation {
            MacCommerceTaskPolicy623.buyPresentation(
                availability: availability,
                hasSession: hasSession,
                selectionCount: selectionCount,
                saleType: saleType)
        }
        check("buy-no-selection-disabled",
            buy(.available, true, 0, 2)
                == .disabledNoSelection)
        check("buy-negative-selection-disabled",
            buy(.available, true, -1, 2)
                == .disabledNoSelection)
        check("buy-no-selection-beats-not-for-sale",
            buy(.pendingBase, false, 0, 0)
                == .disabledNoSelection)
        check("buy-not-for-sale-zero",
            buy(.available, true, 1, 0)
                == .disabledNotForSale)
        check("buy-not-for-sale-out-of-range",
            buy(.available, true, 1, 4)
                == .disabledNotForSale)
        check("buy-not-for-sale-beats-no-session",
            buy(.pendingBase, false, 1, 0)
                == .disabledNotForSale)
        check("buy-no-session-disabled",
            buy(.pendingBase, false, 1, 2)
                == .disabledNoSession)
        check("buy-pending-notice",
            buy(.pendingBase, true, 1, 1)
                == .pendingBaseNotice)
        check("buy-unavailable-with-session-notice",
            buy(.unavailable, true, 3, 3)
                == .pendingBaseNotice)
        check("buy-available-single",
            buy(.available, true, 1, 2) == .available)
        check("buy-available-multi-primary",
            buy(.available, true, 5, 2) == .available)

        func contents(
            _ availability: MacCapabilityAvailability,
            _ hasSession: Bool,
            _ selectionCount: Int
        ) -> MacCommercePresentation {
            MacCommerceTaskPolicy623.contentsPresentation(
                availability: availability,
                hasSession: hasSession,
                selectionCount: selectionCount)
        }
        check("contents-no-selection-disabled",
            contents(.available, true, 0)
                == .disabledNoSelection)
        check("contents-no-session-disabled",
            contents(.pendingBase, false, 1)
                == .disabledNoSession)
        check("contents-pending-notice",
            contents(.pendingBase, true, 1)
                == .pendingBaseNotice)
        check("contents-unavailable-with-session-notice",
            contents(.unavailable, true, 2)
                == .pendingBaseNotice)
        check("contents-available",
            contents(.available, true, 1) == .available)

        check("display-contents-live-only",
            MacCommerceTaskPolicy623.mayDisplayContents(
                availability: .available))
        check("never-display-pending-empty",
            !MacCommerceTaskPolicy623.mayDisplayContents(
                availability: .pendingBase))
        check("never-display-unavailable-empty",
            !MacCommerceTaskPolicy623.mayDisplayContents(
                availability: .unavailable))
        return failures
    }

    /// Async half: pending buy never reports `.sent`.
    static func runAsync() async -> [String] {
        var failures: [String] = []
        let commerce = MacPendingBaseObjectCommerceGateway()
        let withSession = await commerce.buyObject(
            localId: 42, saleType: 2, salePrice: 100,
            hasSession: true)
        if withSession != .invalidSale(
            reason: MacPendingBaseObjectCommerceGateway
                .pendingBaseNotice)
        {
            failures.append("buy-pending-invalid-sale")
        }
        let noSession = await commerce.buyObject(
            localId: 42, saleType: 2, salePrice: 100,
            hasSession: false)
        if noSession != .disconnected {
            failures.append("buy-no-session-disconnected")
        }
        return failures
    }
}

// Test vectors for MacWearableUdp566 (mirror cycle 566).
// Pure Foundation; runAll() returns failure labels, empty = pass.
// UNVERIFIED-ON-APPLE (G-566-mac-2): no Xcode in this sandbox;
// balance-checked and replica-verified on Linux instead.

import Foundation

public enum MacWearableUdp566TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ label: String, _ condition: Bool) {
            if !condition { failures.append(label) }
        }
        let null = MacWearableUdp566.nullUUID
        let agent = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let folder = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let clothing = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let root = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        let item = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
        let other = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        let asset = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        let tx = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!

        // Constants from PR #537.
        check("asset-types", MacWearableUdp566.assetType(isBodyPart: true) == 13
              && MacWearableUdp566.assetType(isBodyPart: false) == 5)
        check("inv-type", MacWearableUdp566.wearableInvType == 18)
        check("xfer", !MacWearableUdp566.needsXfer(payloadBytes: 1000)
              && MacWearableUdp566.needsXfer(payloadBytes: 1001))
        check("no-newfile-wearable",
              !MacWearableUdp566.usesNewFileAgentInventory(isWearable: true)
              && MacWearableUdp566.usesNewFileAgentInventory(isWearable: false))

        // Plans: copy creates first; upload-only never wears.
        check("plan-copy", MacWearableUdp566.plan(kind: .copy, wearAfterSave: true)
              == [.resolveFolder, .createInventoryItem, .awaitCreation,
                  .assetUploadRequest, .updateInventoryItem,
                  .awaitConfirmation, .cacheAssetBytes,
                  .syncCofLinks, .wearAndBake])
        check("plan-inplace", MacWearableUdp566.plan(kind: .inPlace, wearAfterSave: false)
              == [.assetUploadRequest, .updateInventoryItem,
                  .awaitConfirmation, .cacheAssetBytes])
        check("plan-upload-only",
              !MacWearableUdp566.plan(kind: .uploadOnly, wearAfterSave: true)
                  .contains(.wearAndBake))
        check("kinds-create", MacWearableSaveKind566.copy.createsItem
              && MacWearableSaveKind566.wornShapeAs.createsItem
              && !MacWearableSaveKind566.inPlace.createsItem
              && MacWearableSaveKind566.copy.resetsPermissionsAndSaleInfo)

        // Names: blank rejected, trimmed and capped.
        check("name-blank", MacWearableUdp566.cleanName("   ") == nil)
        check("name-trim", MacWearableUdp566.cleanName("  My Shape  ") == "My Shape")
        check("name-cap", MacWearableUdp566.cleanName(String(repeating: "a", count: 100))?.count == 63)
        check("desc-cap", MacWearableUdp566.cleanDescription(String(repeating: "b", count: 200)).count == 127)

        // Folder resolution order.
        check("folder-explicit", MacWearableUdp566.resolveTargetFolder(
            explicit: folder, isBodyPart: true, bodyPartsFolder: clothing,
            clothingFolder: clothing, rootFolder: root) == folder)
        check("folder-body", MacWearableUdp566.resolveTargetFolder(
            explicit: null, isBodyPart: true, bodyPartsFolder: folder,
            clothingFolder: clothing, rootFolder: root) == folder)
        check("folder-clothing", MacWearableUdp566.resolveTargetFolder(
            explicit: nil, isBodyPart: false, bodyPartsFolder: folder,
            clothingFolder: clothing, rootFolder: root) == clothing)
        check("folder-root", MacWearableUdp566.resolveTargetFolder(
            explicit: nil, isBodyPart: false, bodyPartsFolder: nil,
            clothingFolder: nil, rootFolder: root) == root)
        check("folder-none", MacWearableUdp566.resolveTargetFolder(
            explicit: null, isBodyPart: true, bodyPartsFolder: null,
            clothingFolder: null, rootFolder: null) == nil)

        // Timing defaults and clamps (defect 4).
        let timing = MacWearableUdp566.Timing566()
        check("timing-defaults", timing.createTimeoutMs == 1500
              && timing.updateTimeoutMs == 1500
              && timing.fallbackPollAttempts == 4
              && timing.fallbackPollDelayMs == 450)
        check("timing-poll-delays", timing.pollDelayMs(attempt: 0) == 450
              && timing.pollDelayMs(attempt: 1) == 600
              && timing.pollDelayMs(attempt: 3) == 600)
        check("timing-confirm-min", timing.confirmTimeoutMs(sessionConfirmTimeoutMs: 900) == 900
              && timing.confirmTimeoutMs(sessionConfirmTimeoutMs: 60000) == 1500)
        let clamped = MacWearableUdp566.Timing566(createTimeoutMs: 0,
                                                   updateTimeoutMs: -5,
                                                   fallbackPollAttempts: 99,
                                                   fallbackPollDelayMs: 0)
        check("timing-clamped", clamped.createTimeoutMs == 100
              && clamped.updateTimeoutMs == 100
              && clamped.fallbackPollAttempts == 8
              && clamped.fallbackPollDelayMs == 10)

        // Copy permissions / sale reset.
        let perms = MacWearableUdp566.copyPermissions(
            agentId: agent, nextOwnerMask: 0x1_FFFFFFFF)
        check("perms", perms.baseMask == MacWearableUdp566.permAll
              && perms.ownerMask == MacWearableUdp566.permAll
              && perms.groupMask == 0 && perms.everyoneMask == 0
              && perms.nextOwnerMask == 0xFFFFFFFF
              && perms.creatorId == agent && perms.ownerId == agent
              && perms.lastOwnerId == null && perms.groupId == null)
        check("sale-reset", MacWearableUdp566.SaleInfo566().forSale == false
              && MacWearableUdp566.SaleInfo566(forSale: true, salePrice: -3).salePrice == 0)

        // Delivery matching.
        let pendingCreate = MacWearableUdp566.PendingCreation566(
            callbackId: 42, transactionId: tx, folderId: folder)
        func delivered(_ id: UUID, asset a: UUID?, parent: UUID,
                       cb: Int64, tx t: UUID) -> MacWearableUdp566.DeliveredItem566 {
            MacWearableUdp566.DeliveredItem566(itemId: id, assetId: a,
                                               parentId: parent,
                                               callbackId: cb, transactionId: t)
        }
        check("create-cb", MacWearableUdp566.creationMatches(
            pending: pendingCreate,
            delivered: delivered(item, asset: nil, parent: root, cb: 42, tx: null)))
        check("create-tx-folder", MacWearableUdp566.creationMatches(
            pending: pendingCreate,
            delivered: delivered(item, asset: nil, parent: folder, cb: 0, tx: tx)))
        check("create-tx-wrong-folder", !MacWearableUdp566.creationMatches(
            pending: pendingCreate,
            delivered: delivered(item, asset: nil, parent: root, cb: 0, tx: tx)))
        check("create-null-item", !MacWearableUdp566.creationMatches(
            pending: pendingCreate,
            delivered: delivered(null, asset: nil, parent: folder, cb: 42, tx: tx)))

        let pendingUpdate = MacWearableUdp566.PendingUpdate566(
            callbackId: 7, transactionId: tx, itemId: item, expectedAssetId: asset)
        check("update-cb", MacWearableUdp566.updateMatches(
            pending: pendingUpdate,
            delivered: delivered(other, asset: nil, parent: folder, cb: 7, tx: null)))
        check("update-tx-item", MacWearableUdp566.updateMatches(
            pending: pendingUpdate,
            delivered: delivered(item, asset: nil, parent: folder, cb: 0, tx: tx)))
        check("update-tx-wrong-item", !MacWearableUdp566.updateMatches(
            pending: pendingUpdate,
            delivered: delivered(other, asset: nil, parent: folder, cb: 0, tx: tx)))
        check("update-pair", MacWearableUdp566.updateMatches(
            pending: pendingUpdate,
            delivered: delivered(item, asset: asset, parent: folder, cb: 0, tx: null)))
        check("update-pair-wrong-asset", !MacWearableUdp566.updateMatches(
            pending: pendingUpdate,
            delivered: delivered(item, asset: other, parent: folder, cb: 0, tx: null)))
        check("update-zero-cb-null-tx", !MacWearableUdp566.updateMatches(
            pending: pendingUpdate,
            delivered: delivered(other, asset: asset, parent: folder, cb: 0, tx: null)))

        // Registry cap returns evicted (defect 3); logout drains.
        var registry = MacWearableUdp566.PendingRegistry566()
        var evicted: [MacWearableUdp566.PendingUpdate566] = []
        for i in 0...64 {
            evicted += registry.register(MacWearableUdp566.PendingUpdate566(
                callbackId: Int64(i), transactionId: tx,
                itemId: item, expectedAssetId: asset))
        }
        check("registry-cap", registry.entries.count == 64
              && evicted.count == 1 && evicted[0].callbackId == 0)
        registry.remove(callbackId: 64)
        check("registry-remove", registry.entries.count == 63)
        check("registry-logout", registry.clearOnLogout().count == 63
              && registry.entries.isEmpty)

        // Fallback candidate: name must match (defect 1).
        func folderItem(_ id: UUID, _ name: String, _ type: Int)
            -> MacWearableUdp566.FolderItem566 {
            MacWearableUdp566.FolderItem566(itemId: id, name: name, assetType: type)
        }
        check("fallback-found", MacWearableUdp566.fallbackCandidate(
            items: [folderItem(item, "my shape", 13)], beforeIds: [],
            expectedAssetType: 13, expectedName: "My Shape") == .found(item))
        check("fallback-name-mismatch", MacWearableUdp566.fallbackCandidate(
            items: [folderItem(item, "Someone Elses", 13)], beforeIds: [],
            expectedAssetType: 13, expectedName: "My Shape") == .notYet)
        check("fallback-before", MacWearableUdp566.fallbackCandidate(
            items: [folderItem(item, "My Shape", 13)], beforeIds: [item],
            expectedAssetType: 13, expectedName: "My Shape") == .notYet)
        check("fallback-wrong-type", MacWearableUdp566.fallbackCandidate(
            items: [folderItem(item, "My Shape", 5)], beforeIds: [],
            expectedAssetType: 13, expectedName: "My Shape") == .notYet)
        check("fallback-ambiguous", MacWearableUdp566.fallbackCandidate(
            items: [folderItem(item, "My Shape", 13),
                    folderItem(other, "My Shape", 13)], beforeIds: [],
            expectedAssetType: 13, expectedName: "My Shape") == .ambiguous)
        check("update-fallback", MacWearableUdp566.updateFallbackConfirms(
            fetchedItemId: item, fetchedAssetId: asset,
            expectedItemId: item, uploadedAssetId: asset)
              && !MacWearableUdp566.updateFallbackConfirms(
            fetchedItemId: item, fetchedAssetId: other,
            expectedItemId: item, uploadedAssetId: asset))

        // Confirmation verdicts.
        check("confirm-ok", MacWearableUdp566.confirmVerdict(
            confirmedItemId: item, confirmedAssetId: asset,
            uploadedAssetId: asset) == .confirmed(assetId: asset))
        check("confirm-null-asset", MacWearableUdp566.confirmVerdict(
            confirmedItemId: item, confirmedAssetId: null,
            uploadedAssetId: asset) == .confirmed(assetId: asset))
        check("confirm-rejected", MacWearableUdp566.confirmVerdict(
            confirmedItemId: item, confirmedAssetId: other,
            uploadedAssetId: asset) == .rejected)
        check("confirm-timeout", MacWearableUdp566.confirmVerdict(
            confirmedItemId: null, confirmedAssetId: asset,
            uploadedAssetId: asset) == .timedOutRetryable)

        // Cache keys and fetch verdicts.
        check("cache-keys", MacWearableUdp566.cacheKey(isBodyPart: true, assetId: asset)
              == "wearable_bodypart_77777777-7777-7777-7777-777777777777"
              && MacWearableUdp566.cacheKey(isBodyPart: false, assetId: asset)
              == "wearable_clothing_77777777-7777-7777-7777-777777777777"
              && MacWearableUdp566.legacyShapeCacheKey(assetId: asset)
              == "wearable_77777777-7777-7777-7777-777777777777")
        check("fetch-none", MacWearableUdp566.fetchVerdict(
            existingAssetId: null, cacheHit: false,
            gridFetchSucceeded: nil, parsed: nil) == .noExistingAsset)
        check("fetch-cache", MacWearableUdp566.fetchVerdict(
            existingAssetId: asset, cacheHit: true,
            gridFetchSucceeded: nil, parsed: true) == .useCached)
        check("fetch-cache-corrupt", MacWearableUdp566.fetchVerdict(
            existingAssetId: asset, cacheHit: true,
            gridFetchSucceeded: nil, parsed: false) == .abortRetryable)
        check("fetch-grid", MacWearableUdp566.fetchVerdict(
            existingAssetId: asset, cacheHit: false,
            gridFetchSucceeded: nil, parsed: nil) == .fetchFromGrid)
        check("fetch-grid-fail", MacWearableUdp566.fetchVerdict(
            existingAssetId: asset, cacheHit: false,
            gridFetchSucceeded: false, parsed: nil) == .abortRetryable)
        check("fetch-grid-parse-fail", MacWearableUdp566.fetchVerdict(
            existingAssetId: asset, cacheHit: false,
            gridFetchSucceeded: true, parsed: false) == .abortRetryable)

        // COF gate and macOS shell parameters.
        check("cof-gate", MacWearableUdp566.mayWearAndBake(cofSyncSucceeded: true)
              && !MacWearableUdp566.mayWearAndBake(cofSyncSucceeded: false))
        let menus = MacWearableUdp566.menuCommands(saveInFlight: true)
        check("menus", menus.count == 2 && menus.allSatisfy { !$0.enabled }
              && menus[0].keyEquivalent == "s" && !menus[0].shift
              && menus[1].shift
              && MacWearableUdp566.menuCommands(saveInFlight: false)
                  .allSatisfy { $0.enabled })
        check("sheet-keys", MacWearableUdp566.sheetKeyAction(key: "return") == "confirm"
              && MacWearableUdp566.sheetKeyAction(key: "escape") == "cancel"
              && MacWearableUdp566.sheetKeyAction(key: "tab") == "ignore")

        return failures
    }
}

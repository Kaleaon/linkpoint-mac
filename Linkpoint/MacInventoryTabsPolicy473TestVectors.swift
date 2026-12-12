import Foundation

// Mirror cycle 473 (macOS) — pinned vectors for PR #190
// inventory tabs/filters/sharing/properties/crawler policy.
// Pure values; the future XCTest target asserts these on a
// Mac. UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacInventoryTabsPolicy473TestVectors {
    static func pinnedVectors473() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacInventoryPermissions473
        typealias T = MacInventoryTabsPolicy473

        func folder(_ id: String, _ parent: String?, _ name: String,
                    _ type: Int = -1) -> MacInventoryFolder {
            MacInventoryFolder(id: id, parentId: parent, name: name,
                               typeDefault: type, version: 1)
        }
        func item(_ id: String, _ parent: String, _ name: String,
                  _ type: Int, created: Int32 = 0,
                  owner: UInt32 = P.all, base: UInt32 = P.all,
                  next: UInt32 = P.all, assetId: String? = nil)
            -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: name,
                             assetType: type, invType: type,
                             description: "", assetId: assetId,
                             baseMask: base, ownerMask: owner,
                             nextOwnerMask: next, creationDate: created)
        }

        let folders = [
            folder("root", nil, "My Inventory", 8),
            folder("objs", "root", "Objects", 6),
            folder("inbox", "root", "Received Items", 50),
            folder("cof", "root", "Current Outfit", 46),
            folder("trash", "root", "Trash", 14),
            folder("mine", "root", "Mine"),
        ]
        let shirt = item("shirt", "mine", "Shirt", 5, created: 100)
        let box = item("box", "mine", "Box", 6, created: 300,
                       owner: P.copy | P.modify) // no transfer
        let note = item("note", "mine", "Note", 7, created: 200)
        let gift = item("gift", "inbox", "Gift", 6, created: 400,
                        owner: P.transfer) // no copy
        let trashed = item("old", "trash", "Old", 6, created: 500)
        let cofLink = item("coflink", "cof", "Shirt link", 24,
                           assetId: "shirt")
        let state = MacInventoryState(
            rootId: "root",
            folders: Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) }),
            items: ["mine": [shirt, box, note], "inbox": [gift],
                    "trash": [trashed], "cof": [cofLink]],
            loaded: ["root", "mine", "inbox", "cof", "trash"])

        // Permission bits + summary + sale labels.
        check("bits", P.transfer == 0x2000 && P.modify == 0x4000
              && P.copy == 0x8000 && P.move == 0x80000
              && P.cmt == (P.copy | P.modify | P.transfer))
        check("summary", P.permissionSummary(shirt) == "Copy · Mod · Trans"
              && P.permissionSummary(box) == "Copy · Mod · No Trans")
        check("sale-labels", P.saleTypeLabel(0) == "Not for sale"
              && P.saleTypeLabel(1) == "Original"
              && P.saleTypeLabel(2) == "Copy"
              && P.saleTypeLabel(3) == "Contents"
              && P.saleTypeLabel(9) == "Not for sale")

        // effectiveAllowedMask = owner & base, never widen.
        let clampedItem = item("c", "mine", "C", 6,
                               owner: P.copy | P.transfer,
                               base: P.copy | P.modify)
        check("effective-allowed",
              P.effectiveAllowedMask(clampedItem) == P.copy)

        // Tabs: All folder view, Recent order, Worn dedupe,
        // Inbox scope + badge.
        let all = T.resolveVisibleEntries(
            state: state, currentFolderId: "mine", query: "",
            filter: MacInventoryFilterState473(tab: .all))
        check("tab-all", !all.isGlobalSearch
              && all.items.map { $0.id } == ["shirt", "box", "note"])
        let recent = T.resolveVisibleEntries(
            state: state, currentFolderId: "mine", query: "",
            filter: MacInventoryFilterState473(tab: .recent))
        check("tab-recent", recent.isGlobalSearch && recent.folders.isEmpty
              && recent.items.map { $0.id } == ["gift", "box", "note", "shirt"])
        let worn = T.resolveVisibleEntries(
            state: state, currentFolderId: "mine", query: "",
            filter: MacInventoryFilterState473(tab: .worn),
            worn: [MacWornWearable(wearableType: .shirt, itemId: "shirt")])
        check("tab-worn-dedupe", worn.items.map { $0.id } == ["shirt"])
        let inbox = T.resolveVisibleEntries(
            state: state, currentFolderId: "mine", query: "",
            filter: MacInventoryFilterState473(tab: .inbox))
        check("tab-inbox", !inbox.isGlobalSearch
              && inbox.items.map { $0.id } == ["gift"]
              && T.inboxBadgeCount(state: state) == 1)
        let noInbox = T.resolveVisibleEntries(
            state: MacInventoryState(), currentFolderId: "x", query: "",
            filter: MacInventoryFilterState473(tab: .inbox))
        check("tab-inbox-missing", noInbox.items.isEmpty && !noInbox.isGlobalSearch)

        // Filter chips: asset family + permission, resolved.
        let clothing = T.resolveVisibleEntries(
            state: state, currentFolderId: "mine", query: "",
            filter: MacInventoryFilterState473(tab: .all, assetFilter: .clothing))
        // COF link resolves to clothing too (effective type).
        check("filter-clothing", clothing.items.map { $0.id }
              == ["shirt", "coflink"])
        let transferable = T.resolveVisibleEntries(
            state: state, currentFolderId: "mine", query: "",
            filter: MacInventoryFilterState473(
                tab: .recent, permissionFilters: [.transferable]))
        check("filter-transfer", transferable.items.map { $0.id }
              == ["gift", "note", "shirt"])
        check("filter-active", MacInventoryFilterState473(assetFilter: .objects)
              .hasActiveItemFilter
              && !MacInventoryFilterState473().hasActiveItemFilter)
        check("tab-shortcuts", MacInventoryScopeTab473.allCases
              .map { $0.shortcutIndex } == [1, 2, 3, 4])

        // Sharing guards.
        typealias S = MacInventorySharingPolicy473
        check("share-item-ok", S.shareItemDecision(
            state: state, item: gift, recipientId: "friend")
            == .allowed(bucketAssetType: 6, requiresNoCopyConfirm: true))
        check("share-item-notransfer", S.shareItemDecision(
            state: state, item: box, recipientId: "friend")
            == .blocked(reason: "This item is not transferable."))
        check("share-item-link", S.shareItemDecision(
            state: state, item: cofLink, recipientId: "friend")
            == .blocked(reason: "Inventory links cannot be shared directly."))
        check("share-item-null-recipient", S.shareItemDecision(
            state: state, item: shirt,
            recipientId: MacInventoryItem.nullUuid)
            == .blocked(reason: "Recipient UUID cannot be null."))
        check("share-folder-ok", S.shareFolderDecision(
            state: state, folder: folders[5], recipientId: "friend")
            == .allowed(bucketAssetType: 8, requiresNoCopyConfirm: false))
        check("share-folder-protected", S.shareFolderDecision(
            state: state, folder: folders[1], recipientId: "friend")
            == .blocked(reason: "Protected system folders cannot be shared."))
        check("share-folder-root", S.shareFolderDecision(
            state: state, folder: folders[0], recipientId: "friend")
            == .blocked(reason: "Protected system folders cannot be shared."))
        let capItem = S.capabilities(state: state, target: .item(gift))
        check("cap-item", capItem.canShare
              && capItem.requiresNoCopyTransferConfirm
              && capItem.canViewProperties)
        let capFolder = S.capabilities(state: state, target: .folder(folders[5]))
        check("cap-folder", capFolder.canShare && !capFolder.canViewProperties)
        let capTrash = S.capabilities(state: state, target: .folder(folders[4]))
        check("cap-trash", !capTrash.canShare)

        // Properties clamp: requested CMT beyond allowed is
        // narrowed; non-CMT current bits preserved.
        typealias PP = MacInventoryPropertiesPolicy473
        let withMove = item("m", "mine", "M", 6,
                            owner: P.copy, base: P.copy,
                            next: P.move | P.copy)
        if case .allowed(let clean) = PP.sanitize(
            item: withMove,
            update: MacInventoryPropertiesUpdate473(
                name: "  Renamed  ",
                nextOwnerMask: P.cmt, groupMask: P.cmt,
                everyoneMask: P.cmt, saleType: 2, salePrice: 10)) {
            check("props-clamp", clean.nextOwnerMask == (P.copy | P.move)
                  && clean.groupMask == P.copy
                  && clean.everyoneMask == P.copy
                  && clean.name == "Renamed" && clean.saleType == 2)
        } else {
            check("props-clamp", false)
        }
        check("props-invalid-sale", PP.sanitize(
            item: shirt, update: MacInventoryPropertiesUpdate473(saleType: 4))
            == .invalid(reason: "Invalid sale type: 4"))
        check("props-invalid-price", PP.sanitize(
            item: shirt, update: MacInventoryPropertiesUpdate473(salePrice: -1))
            == .invalid(reason: "Sale price cannot be negative"))
        check("props-blank-name-unchanged", PP.sanitize(
            item: shirt, update: MacInventoryPropertiesUpdate473(name: "   "))
            == .allowed(update: MacInventoryPropertiesUpdate473()))
        check("props-can-offer", PP.canOffer(item: clampedItem, bit: P.copy)
              && !PP.canOffer(item: clampedItem, bit: P.transfer))

        // Crawler bounds 2x8, priority, attempted, lifecycle.
        typealias C = MacInventoryCrawlerPolicy473
        check("crawl-bounds", C.effectiveBatchSize(requested: 99) == 8
              && C.effectiveBatchSize(requested: 0) == 1
              && C.effectiveConcurrency(requested: 99) == 2
              && C.effectiveConcurrency(requested: 0) == 1
              && C.defaultBatchDelayMs == 50)
        check("crawl-start-guards", C.shouldStart(
                connected: true, hasFetchDescendentsCap: true,
                alreadyActive: false)
              && !C.shouldStart(connected: false,
                                hasFetchDescendentsCap: true,
                                alreadyActive: false)
              && !C.shouldStart(connected: true,
                                hasFetchDescendentsCap: false,
                                alreadyActive: false)
              && !C.shouldStart(connected: true,
                                hasFetchDescendentsCap: true,
                                alreadyActive: true))
        var many = folders
        for i in 0..<20 {
            many.append(folder("u\(i)", "root", "U\(i)"))
        }
        let crawlState = MacInventoryState(
            rootId: "root",
            folders: Dictionary(uniqueKeysWithValues: many.map { ($0.id, $0) }),
            items: state.items, loaded: ["root"])
        let wave = C.waveBatches(state: crawlState, attempted: [],
                                 batchSize: 99, maxConcurrent: 99)
        check("crawl-wave-2x8", wave.count == 2
              && wave.allSatisfy { $0.count == 8 })
        check("crawl-priority", wave.first?.first == "inbox"
              && wave.first?[1] == "cof")
        check("crawl-trash-last", C.unloadedFolderIds(
            state: crawlState, attempted: []).last == "trash")
        var life = MacInventoryCrawlLifecycle473()
        check("crawl-life-start", life.start(connected: true,
                                             hasFetchDescendentsCap: true)
              && !life.start(connected: true, hasFetchDescendentsCap: true))
        let first = life.nextWave(state: crawlState)
        check("crawl-life-wave", first.count == 2 && life.isActive
              && life.attempted.count == 16)
        life.stop(reason: .leftInventoryWindow)
        check("crawl-life-stop-leave", !life.isActive
              && life.lastStopReason == .leftInventoryWindow
              && life.nextWave(state: crawlState).isEmpty)
        check("crawl-stopped-progress", C.stoppedProgress(
            state: state, reason: .teardown)
            == MacInventoryCrawlProgress473(
                isCrawling: false, loadedFolders: 5,
                totalFolders: 6, indexedItems: 6))

        return failures
    }
}

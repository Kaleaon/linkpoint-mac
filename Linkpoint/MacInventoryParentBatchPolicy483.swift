import Foundation

// Mirror cycle 483 (macOS) — Android PR #194 merge
// c47f9d334563624a5cbebebb3e553052fe1aa066 ("index inventory
// item parent batch sort"; PR #197 rulesets/Dependabot is
// tooling-only). Credited existing mac code (not duplicated):
// MacInventoryStreaming.mergeLiveInventoryUpdate (cycle 461 —
// folder-field preservation, null skips, crc fill, delivery
// event), MacInventoryTabsPolicy473 (cycle 473 tabs/crawler),
// MacInventoryState/Item/Folder. This file adds only the
// PR #194 delta: an item->parent index so a live batch
// resolves prior folders in O(1), each touched destination
// folder sorted ONCE after the whole batch (not per item),
// replaceItemIds removal via the index, and index
// maintenance for every other mutation path Android wired
// (add/move/copy/link/delete/purge/fetch-replace/COF/login).
//
// Exact Android semantics pinned: sort key is
// name.lowercase() ONLY — no tie-break; Kotlin sortBy is
// stable, so equal lowercase names keep pre-sort order
// (existing list order, then batch append order; an
// in-place same-parent replacement keeps its slot). No
// batch-size limit (Android test: 100-item batch against a
// 20k inventory). Source folder of a move is NOT added to
// touched/delivery folderIds (dest only) — preserved.
// Folder merge preserves prior typeDefault (-1), parent
// (nil), name (blank), version (0); Android also preserves
// descendents, which MacInventoryFolder does not carry yet
// (catch-up, recorded in docs/MIRROR-CYCLE-483.md).
//
// Defects recorded, NOT copied: (1) Android trusts the index
// absolutely — an item present in state but missing from
// the index (any un-wired insertion path) is never removed
// from its old folder on move, duplicating it; here an
// index miss falls back to one scan. (2) Android returns
// early when folders+items are empty BEFORE processing
// replaceItemIds, so a replace-only call silently no-ops;
// here replace-only calls process. (3) Android emits the
// delivery event even when every record was null-skipped
// (empty touched set); preserved as-is for parity of the
// event stream, flagged for the base session to decide.
// (4) CofSyncCoordinator callbacks fire inside the state
// transform, before the new state is assigned; here index
// maintenance is a pure value update returned with state.
//
// macOS translation (DIFFERENT PARAMETERS RULE): pure value
// core shared by every resizable session window; the lock
// Android adds (synchronized inventoryLock around every
// mutation) maps to the session actor/serial queue owning
// state+index as one value — windows never mutate it
// directly. Menu-bar/context-menu inventory actions are
// host wiring over these intents. UNVERIFIED-ON-APPLE.

/// Item id -> parent folder id (Android `itemParentIndex`).
struct MacInventoryParentIndex483: Equatable {
    private(set) var parentByItem: [String: String] = [:]

    func parent(of itemId: String) -> String? {
        parentByItem[itemId]
    }

    /// Build from a fetched state (login skeleton starts
    /// empty on Android; a state with items indexes them).
    static func build(from state: MacInventoryState)
        -> MacInventoryParentIndex483 {
        var index = MacInventoryParentIndex483()
        for (fid, list) in state.items {
            for item in list { index.parentByItem[item.id] = fid }
        }
        return index
    }

    mutating func record(itemId: String, folderId: String) {
        parentByItem[itemId] = folderId
    }

    mutating func record(folderId: String, itemIds: [String]) {
        for id in itemIds { parentByItem[id] = folderId }
    }

    @discardableResult
    mutating func remove(itemId: String) -> String? {
        parentByItem.removeValue(forKey: itemId)
    }

    /// Android COF/delete guard: drop only if the index
    /// still points at the folder being emptied.
    mutating func remove(itemId: String, ifIn folderId: String) {
        if parentByItem[itemId] == folderId {
            parentByItem.removeValue(forKey: itemId)
        }
    }

    mutating func remove(folderId: String, itemIds: [String]) {
        for id in itemIds { remove(itemId: id, ifIn: folderId) }
    }

    /// Folder delete/purge/fetch-replace: drop entries for
    /// the items currently listed under each folder.
    mutating func removeContents(of folderIds: [String],
                                 in state: MacInventoryState) {
        for fid in folderIds {
            for item in state.items[fid] ?? [] {
                remove(itemId: item.id, ifIn: fid)
            }
        }
    }

    /// Fetch merge: replaced parents lose their old entries,
    /// then every fetched item is indexed under its parent.
    mutating func replaceFetched(newItems: [String: [MacInventoryItem]],
                                 in state: MacInventoryState) {
        removeContents(of: Array(newItems.keys), in: state)
        for (fid, list) in newItems {
            for item in list { parentByItem[item.id] = fid }
        }
    }

    mutating func clear() { parentByItem.removeAll() }
}

struct MacInventoryBatchMergeResult483: Equatable {
    let state: MacInventoryState
    let index: MacInventoryParentIndex483
    let event: MacInventoryDeliveryEvent?
    /// Destination folders sorted, in first-touch order —
    /// each exactly once per batch (the PR #194 point).
    let sortedFolderIds: [String]
}

enum MacInventoryParentBatchPolicy483 {
    /// Stable sort by lowercase name only (Android
    /// `sortBy { it.name.lowercase() }`); explicit offset
    /// tie-break pins stability regardless of stdlib.
    static func stableNameSort(_ list: [MacInventoryItem])
        -> [MacInventoryItem] {
        list.enumerated().sorted { a, b in
            let (ka, kb) = (a.element.name.lowercased(),
                            b.element.name.lowercased())
            if ka != kb { return ka < kb }
            return a.offset < b.offset
        }.map { $0.element }
    }

    /// Android `mergeLiveInventoryUpdate` after PR #194,
    /// with the two defect fixes noted in the header.
    static func mergeLiveBatch(
        state: MacInventoryState,
        index: MacInventoryParentIndex483,
        folders: [MacInventoryFolder],
        items: [MacInventoryItem],
        replaceItemIds: Set<String> = []
    ) -> MacInventoryBatchMergeResult483 {
        if folders.isEmpty && items.isEmpty
            && replaceItemIds.isEmpty {
            return MacInventoryBatchMergeResult483(
                state: state, index: index, event: nil,
                sortedFolderIds: [])
        }
        var index = index
        var touched = Set<String>()
        var nextFolders = state.folders
        for folder in folders {
            if folder.id == MacInventoryItem.nullUuid { continue }
            let prior = nextFolders[folder.id]
            let effectiveParent = folder.parentId ?? prior?.parentId
            nextFolders[folder.id] = MacInventoryFolder(
                id: folder.id, parentId: effectiveParent,
                name: folder.name.isEmpty
                    ? (prior?.name ?? "") : folder.name,
                typeDefault: folder.typeDefault != -1
                    ? folder.typeDefault : (prior?.typeDefault ?? -1),
                version: folder.version != 0
                    ? folder.version : (prior?.version ?? 0))
            touched.insert(folder.id)
            if let effectiveParent { touched.insert(effectiveParent) }
        }

        var mutableLists: [String: [MacInventoryItem]] = [:]
        func listFor(_ fid: String) -> [MacInventoryItem] {
            mutableLists[fid] ?? state.items[fid] ?? []
        }
        // Index-miss fallback (defect fix 1): one scan finds
        // an un-indexed item's current folder, if any.
        func scannedParent(of itemId: String) -> String? {
            for (fid, list) in state.items
            where mutableLists[fid] == nil {
                if list.contains(where: { $0.id == itemId }) {
                    return fid
                }
            }
            for (fid, list) in mutableLists {
                if list.contains(where: { $0.id == itemId }) {
                    return fid
                }
            }
            return nil
        }

        for replaceId in replaceItemIds {
            let priorFolder = index.remove(itemId: replaceId)
                ?? scannedParent(of: replaceId)
            guard let priorFolder else { continue }
            var list = listFor(priorFolder)
            let before = list.count
            list.removeAll { $0.id == replaceId }
            if list.count != before {
                mutableLists[priorFolder] = list
                touched.insert(priorFolder)
            }
        }

        var foldersToSort: [String] = []
        for raw in items {
            if raw.id == MacInventoryItem.nullUuid
                || raw.parentId == MacInventoryItem.nullUuid {
                continue
            }
            let item = raw.crc32 != 0 ? raw : MacInventoryItem(
                id: raw.id, parentId: raw.parentId, name: raw.name,
                assetType: raw.assetType, invType: raw.invType,
                description: raw.description, assetId: raw.assetId,
                flags: raw.flags, creatorId: raw.creatorId,
                ownerId: raw.ownerId, lastOwnerId: raw.lastOwnerId,
                groupId: raw.groupId, groupOwned: raw.groupOwned,
                baseMask: raw.baseMask, ownerMask: raw.ownerMask,
                groupMask: raw.groupMask,
                everyoneMask: raw.everyoneMask,
                nextOwnerMask: raw.nextOwnerMask,
                saleType: raw.saleType, salePrice: raw.salePrice,
                creationDate: raw.creationDate,
                crc32: raw.computeCrc32())
            let priorFolder = index.parent(of: item.id)
                ?? scannedParent(of: item.id)
            if let priorFolder, priorFolder != item.parentId {
                var prev = listFor(priorFolder)
                prev.removeAll { $0.id == item.id }
                mutableLists[priorFolder] = prev
            }
            var dest = listFor(item.parentId)
            if priorFolder == item.parentId,
               let existing = dest.firstIndex(
                   where: { $0.id == item.id }) {
                dest[existing] = item
            } else {
                dest.append(item)
            }
            mutableLists[item.parentId] = dest
            index.record(itemId: item.id, folderId: item.parentId)
            if !foldersToSort.contains(item.parentId) {
                foldersToSort.append(item.parentId)
            }
            touched.insert(item.parentId)
        }

        var nextItems = state.items
        for fid in foldersToSort {
            if let list = mutableLists[fid] {
                mutableLists[fid] = stableNameSort(list)
            }
        }
        for (fid, list) in mutableLists { nextItems[fid] = list }

        let next = MacInventoryState(
            rootId: state.rootId, folders: nextFolders,
            items: nextItems, loaded: state.loaded)
        return MacInventoryBatchMergeResult483(
            state: next, index: index,
            event: MacInventoryDeliveryEvent(
                folderIds: touched, folders: folders, items: items),
            sortedFolderIds: foldersToSort)
    }
}

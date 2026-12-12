import Foundation

// Mirror cycle 499 pinned vectors: PR #280 Recent tab,
// asset-type chips, Give to resident (defects not
// copied). Pure Foundation; UNVERIFIED-ON-APPLE.

enum MacInventoryRecentGive499TestVectors {
    static func pinnedVectors499() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias M = MacInventoryRecentGive499
        let root = "root", trash = "trash", box = "box"
        func folder(_ id: String, _ parent: String?,
                    _ name: String, _ type: Int = -1)
            -> MacInventoryFolder {
            MacInventoryFolder(id: id, parentId: parent,
                name: name, typeDefault: type, version: 1)
        }
        func item(_ id: String, _ parent: String, _ name: String,
                  _ type: Int, created: Int32,
                  owner: UInt32 = 0x7FFF_FFFF,
                  desc: String = "", assetId: String? = nil)
            -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: name,
                assetType: type, invType: 0, description: desc,
                assetId: assetId, ownerMask: owner,
                creationDate: created)
        }
        let now: Int64 = 1_800_000_000
        let state = MacInventoryState(
            rootId: root,
            folders: [root: folder(root, nil, "My Inventory", 8),
                      trash: folder(trash, root, "Trash", 14),
                      box: folder(box, root, "Box")],
            items: [box: [
                item("a", box, "Alpha dress", 5,
                     created: Int32(now - 3_600)),
                item("b", box, "beta lamp", 6,
                     created: Int32(now - 90_000), desc: "shiny"),
                item("link", box, "Alpha link", 24,
                     created: Int32(now - 60), assetId: "a"),
                item("old", box, "Old note", 7,
                     created: Int32(now - 40 * 86_400)),
                item("a", box, "Alpha dress", 5,
                     created: Int32(now - 3_600)),
            ], trash: [
                item("t", trash, "Trashed dress", 5,
                     created: Int32(now - 60)),
            ]],
            loaded: [root, box])

        // Modes / windows / cutoffs.
        out["modeLabels"] = MacInventoryViewMode499.allCases
            .map(\.label) == ["All", "Recent"]
        out["windowLabels"] = MacRecentTimeWindow499.allCases
            .map(\.label) == ["Since login", "24h", "7d", "30d"]
        out["cutoff24"] = MacRecentTimeWindow499.last24h
            .cutoffEpochSec(nowEpochSec: now, loginEpochSec: nil)
            == now - 86_400
        out["cutoff7d"] = MacRecentTimeWindow499.last7d
            .cutoffEpochSec(nowEpochSec: now, loginEpochSec: 1)
            == now - 7 * 86_400
        out["cutoffLogin"] = MacRecentTimeWindow499.sinceLogin
            .cutoffEpochSec(nowEpochSec: now,
                            loginEpochSec: now - 500) == now - 500
        out["cutoffLoginUnknown"] = MacRecentTimeWindow499.sinceLogin
            .cutoffEpochSec(nowEpochSec: now,
                            loginEpochSec: nil) == nil
        out["cutoffClamp"] = MacRecentTimeWindow499.last30d
            .cutoffEpochSec(nowEpochSec: 100, loginEpochSec: nil) == 0
            && MacRecentTimeWindow499.sinceLogin.cutoffEpochSec(
                nowEpochSec: now, loginEpochSec: Int64.max)
                == Int64(Int32.max)

        // Chips exact + toggle.
        out["chips"] = M.assetTypeChips.map(\.label) == [
            "Clothing", "Object", "Landmark", "Notecard",
            "Texture", "Animation", "Gesture", "Script", "Sound"]
            && M.assetTypeChips.map(\.assetType)
                == [5, 6, 3, 7, 0, 20, 21, 10, 1]
        out["chipToggle"] = M.toggleChip([5], assetType: 6) == [5, 6]
            && M.toggleChip([5, 6], assetType: 5) == [6]

        // Sort orders + tiebreak.
        let sorted = MacInventorySortOrder499.nameAsc.sort(
            state.items[box] ?? [])
        out["sortName"] = sorted.first?.id == "a"
        let newest = MacInventorySortOrder499.newestFirst.sort(
            [item("z", box, "Same", 6, created: 10),
             item("y", box, "Same", 6, created: 10),
             item("x", box, "New", 6, created: 20)])
        out["sortNewestTie"] = newest.map(\.id) == ["x", "y", "z"]
        out["sortLabels"] = MacInventorySortOrder499.allCases
            .map(\.label) == ["A-Z", "Newest"]

        // Unloaded count + indicator.
        out["unloadedCount"] = M.unloadedFolderCount(state: state) == 1
        let ind = M.unloadedIndicator(count: 1, isRecentView: true,
            isGlobalSearch: false, hasTypeFilter: false)
        out["unloadedShow"] = ind.visible
            && ind.text == "1 folder not loaded yet"
            && !ind.backgroundCrawl
        out["unloadedHide"] = !M.unloadedIndicator(count: 3,
            isRecentView: false, isGlobalSearch: false,
            hasTypeFilter: false).visible
            && M.unloadedIndicator(count: 3, isRecentView: false,
                isGlobalSearch: true, hasTypeFilter: false).text
                == "3 folders not loaded yet"

        // Recent: dedupe, link+trash excluded, cutoff, chips, query.
        let recent = M.recentItems(state: state,
            cutoffEpochSec: now - 7 * 86_400)
        out["recentIds"] = recent.map(\.id) == ["a", "b"]
        out["recentUnknownCutoff"] = M.recentItems(
            state: state, cutoffEpochSec: nil).isEmpty
        out["recentChips"] = M.recentItems(state: state,
            cutoffEpochSec: 0, selectedAssetTypes: [7])
            .map(\.id) == ["old"]
        out["recentQueryDesc"] = M.recentItems(state: state,
            cutoffEpochSec: 0, query: "SHINY").map(\.id) == ["b"]
        out["recentNameSort"] = M.recentItems(state: state,
            cutoffEpochSec: 0, sortOrder: .nameAsc)
            .map(\.id) == ["a", "b", "old"]

        // Resolve visible: all-blank / all-query / recent.
        let allBlank = M.resolveVisibleEntries(state: state,
            currentFolderId: root, query: "", viewMode: .all)
        out["allBlankFolders"] = allBlank.folders.count == 2
            && !allBlank.isGlobalSearch && !allBlank.isRecentView
            && allBlank.unloadedFolderCount == 1
        let allFiltered = M.resolveVisibleEntries(state: state,
            currentFolderId: box, query: "", viewMode: .all,
            selectedAssetTypes: [5])
        out["allTypeFilter"] = allFiltered.folders.isEmpty
            && allFiltered.items.allSatisfy { $0.assetType == 5 }
        let search = M.resolveVisibleEntries(state: state,
            currentFolderId: root, query: "dress", viewMode: .all)
        out["searchGlobal"] = search.isGlobalSearch
            && search.items.map(\.id) == ["a"]
        let recentView = M.resolveVisibleEntries(state: state,
            currentFolderId: root, query: "", viewMode: .recent,
            cutoffEpochSec: now - 86_400)
        out["recentView"] = recentView.isRecentView
            && recentView.folders.isEmpty
            && recentView.items.map(\.id) == ["a"]

        // Relative age thresholds + defects.
        out["ageJustNow"] = M.formatRelativeAge(
            creationDateSec: now - 30, nowEpochSec: now) == "Just now"
        out["ageMin"] = M.formatRelativeAge(
            creationDateSec: now - 300, nowEpochSec: now) == "5m ago"
        out["ageHour"] = M.formatRelativeAge(
            creationDateSec: now - 7_200, nowEpochSec: now) == "2h ago"
        out["ageDay"] = M.formatRelativeAge(
            creationDateSec: now - 3 * 86_400,
            nowEpochSec: now) == "3d ago"
        out["ageMonth"] = M.formatRelativeAge(
            creationDateSec: now - 90 * 86_400,
            nowEpochSec: now) == "3mo ago"
        out["ageUnknown"] = M.formatRelativeAge(
            creationDateSec: 0, nowEpochSec: now) == nil
            && M.formatRelativeAge(creationDateSec: now + 86_400,
                nowEpochSec: now) == nil

        // Recent row breadcrumb + age.
        let row = M.recentRow(state: state,
            item: (state.items[box] ?? [])[0], nowEpochSec: now)
        out["row"] = row.title == "Alpha dress"
            && row.breadcrumb == "My Inventory / Box"
            && row.ageLabel == "1h ago"
            && row.subtitle == "My Inventory / Box · 1h ago"

        // Give guards exact.
        let giveable = item("g", box, "Gift", 6, created: 1)
        let noCopy = item("n", box, "Rare", 6, created: 1,
                          owner: 0x2000)
        let noTrans = item("x", box, "Locked", 6, created: 1,
                           owner: 0x8000)
        out["canGive"] = M.canGive(state: state, item: giveable)
            && !M.canGive(state: state, item: noTrans)
            && M.isNoCopy(noCopy) && !M.isNoCopy(giveable)
        out["giveAllowed"] = M.giveDecision(state: state,
            item: giveable, recipientId: "friend", selfId: "me",
            connected: true) == .allowed(
                bucketAssetType: 6, dialog: 4, sessionIdForIm: "g",
                text: "Gift", requiresNoCopyConfirm: false,
                removeLocallyAfterSuccessfulSend: false)
        out["giveNoCopy"] = M.giveDecision(state: state,
            item: noCopy, recipientId: "friend", selfId: "me",
            connected: true) == .allowed(
                bucketAssetType: 6, dialog: 4, sessionIdForIm: "n",
                text: "Rare", requiresNoCopyConfirm: true,
                removeLocallyAfterSuccessfulSend: true)
        out["giveSelf"] = M.giveDecision(state: state,
            item: giveable, recipientId: "me", selfId: "me",
            connected: true) == .blocked(reason:
                "Choose another resident to receive this item.")
        out["giveOffline"] = M.giveDecision(state: state,
            item: giveable, recipientId: "friend", selfId: "me",
            connected: false) == .blocked(
                reason: "Not connected to a simulator.")
        out["giveLink"] = M.giveDecision(state: state,
            item: item("l", box, "L", 24, created: 1),
            recipientId: "friend", selfId: "me",
            connected: true) == .blocked(reason:
                "Inventory links cannot be given to another resident.")
        out["giveNoTrans"] = M.giveDecision(state: state,
            item: noTrans, recipientId: "friend", selfId: "me",
            connected: true) == .blocked(reason:
                "This item does not have transfer permission.")
        out["giveTrash"] = M.giveDecision(state: state,
            item: (state.items[trash] ?? [])[0],
            recipientId: "friend", selfId: "me",
            connected: true) == .blocked(reason:
                "Move this item out of Trash before giving it.")

        // Post-send removal only on success + no-copy.
        let withRare = MacInventoryState(rootId: root,
            folders: state.folders,
            items: [box: [giveable, noCopy]], loaded: [root, box])
        out["removeAfterSuccess"] = M.applyingSuccessfulGive(
            state: withRare, item: noCopy, sendSucceeded: true)
            .items[box]?.map(\.id) == ["g"]
        out["keepOnFailure"] = M.applyingSuccessfulGive(
            state: withRare, item: noCopy, sendSucceeded: false)
            .items[box]?.count == 2
        out["keepCopyable"] = M.applyingSuccessfulGive(
            state: withRare, item: giveable, sendSucceeded: true)
            .items[box]?.count == 2

        // Resident suggestions order/dedupe/self/uuid/cap.
        typealias S = M.ResidentSuggestion499
        let sugg = M.residentSuggestions(
            nearby: [S(id: "me", name: "Me", source: "nearby"),
                     S(id: "f1", name: "Fay", source: "nearby")],
            friends: [S(id: "f1", name: "Fay", source: "friend"),
                      S(id: "f2", name: "Finn", source: "friend")],
            directory: [S(id: "d1", name: "Dee", source: "directory")],
            query: "f", selfId: "me")
        out["suggestions"] = sugg.map(\.id) == ["f1", "f2"]
            && sugg.first?.source == "nearby"
        let uuid = "12345678-1234-1234-1234-1234567890AB"
        out["suggestionUuid"] = M.residentSuggestions(
            nearby: [], friends: [], directory: [],
            query: uuid, selfId: "me").first?.source == "uuid"

        // RLVa lock + window state.
        let lock = M.showInvLock(restricted: true)
        out["showInv"] = lock.locked
            && lock.emergencyReleaseReachable
            && (lock.message?.contains("@showinv") ?? false)
            && !M.showInvLock(restricted: false).locked
        var win = M.WindowState499()
        win.selectedAssetTypes = [5, 6]
        win.escapeClearsFilters()
        out["windowState"] = win.viewMode == .all
            && win.window == .last7d
            && win.selectedAssetTypes.isEmpty
        return out
    }
}

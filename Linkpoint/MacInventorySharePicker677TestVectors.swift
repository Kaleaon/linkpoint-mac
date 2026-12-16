import Foundation

// MARK: - Share-picker vectors (mirror cycle 677)
//
// Pins the Android PR #1178 contract as translated into
// MacInventorySharePicker677: recipient gate, item/folder
// eligibility (transfer, link, Trash, Current Outfit,
// Library, protected, no-copy, unloaded subtree), and
// browse-vs-global-search filtering. UNVERIFIED-ON-APPLE.

enum MacInventorySharePicker677TestVectors {

    static func folder(
        _ id: String, _ parent: String?, _ name: String,
        _ type: Int = -1
    ) -> MacInventoryFolder {
        MacInventoryFolder(
            id: id, parentId: parent, name: name,
            typeDefault: type, version: 1)
    }

    static func item(
        _ id: String, _ parent: String, _ name: String,
        assetType: Int = 3,
        ownerMask: UInt32 = 0x2000 | 0x4000 | 0x8000,
        description: String = ""
    ) -> MacInventoryItem {
        MacInventoryItem(
            id: id, parentId: parent, name: name,
            assetType: assetType, invType: 0,
            description: description, assetId: nil,
            ownerMask: ownerMask)
    }

    static func runAll() -> Bool {
        typealias P = MacInventorySharePicker677

        // Recipient gate.
        if !P.canOpenForRecipient(
            isConnected: true, selfId: "self",
            recipientId: "peer") { return false }
        if P.canOpenForRecipient(
            isConnected: false, selfId: "self",
            recipientId: "peer") { return false }
        if P.canOpenForRecipient(
            isConnected: true, selfId: "self",
            recipientId: "self") { return false }
        if P.canOpenForRecipient(
            isConnected: true, selfId: "self",
            recipientId: MacInventoryItem.nullUuid) {
            return false
        }

        let folders = [
            folder("root", nil, "My Inventory", 8),
            folder("gifts", "root", "Gifts"),
            folder("trash", "root", "Trash", 14),
            folder("cof", "root", "Current Outfit", 46),
            folder("lib", nil, "Library", 8),
            folder("clean", "root", "Gift Box"),
            folder("pending", "root", "Pending Pack"),
            folder("nested", "pending", "Nested"),
            folder("mixed", "root", "Mixed Pack"),
            folder("lm", "root", "Landmarks", 3),
            folder("notes", "root", "Notecards", 7),
        ]
        let ok = item("ok", "gifts", "Welcome Landmark")
        let noCopy = item(
            "nc", "clean", "Unique Token",
            ownerMask: 0x2000)
        let noTrans = item(
            "nt", "mixed", "Bound Item", ownerMask: 0x8000)
        let link = item(
            "ln", "gifts", "Outfit Link", assetType: 24)
        let trashItem = item("ti", "trash", "Old Notecard")
        let cofItem = item("ci", "cof", "Worn Jacket")
        let libItem = item("li", "lib", "Library Texture")
        let beach = item(
            "beach", "lm", "Sunset Beach",
            description: "Tropical cove")
        let club = item("club", "notes", "Club Rules")
        let state = MacInventoryState(
            rootId: "root",
            folders: Dictionary(
                uniqueKeysWithValues:
                    folders.map { ($0.id, $0) }),
            items: [
                "gifts": [ok, link],
                "clean": [noCopy],
                "mixed": [noTrans],
                "trash": [trashItem],
                "cof": [cofItem],
                "lib": [libItem],
                "lm": [beach],
                "notes": [club],
            ],
            loaded: Set(folders.map(\.id))
                .subtracting(["nested"]))

        // Item eligibility.
        let okEval = P.evaluateItem(
            state: state, item: ok, libraryRootId: "lib")
        if !okEval.canShare
            || okEval.requiresNoCopyConfirm
            || okEval.blockedReason != nil { return false }
        let ncEval = P.evaluateItem(
            state: state, item: noCopy,
            libraryRootId: "lib")
        if !ncEval.canShare
            || !ncEval.requiresNoCopyConfirm {
            return false
        }
        for blocked in [noTrans, link, trashItem, cofItem,
                        libItem] {
            let eval = P.evaluateItem(
                state: state, item: blocked,
                libraryRootId: "lib")
            if eval.canShare || eval.blockedReason == nil {
                return false
            }
        }
        if !(P.evaluateItem(
                state: state, item: link,
                libraryRootId: "lib").blockedReason ?? "")
            .lowercased().contains("link") { return false }
        if !(P.evaluateItem(
                state: state, item: trashItem,
                libraryRootId: "lib").blockedReason ?? "")
            .contains("Trash") { return false }
        if !(P.evaluateItem(
                state: state, item: cofItem,
                libraryRootId: "lib").blockedReason ?? "")
            .contains("Current Outfit") { return false }
        if !(P.evaluateItem(
                state: state, item: libItem,
                libraryRootId: "lib").blockedReason ?? "")
            .contains("Library") { return false }

        // Folder eligibility.
        func folderEval(_ id: String)
            -> MacShareCandidateEvaluation677 {
            P.evaluateFolder(
                state: state, folder: state.folders[id]!,
                libraryRootId: "lib")
        }
        let cleanEval = folderEval("clean")
        if !cleanEval.canShare
            || !cleanEval.requiresNoCopyConfirm
            || cleanEval.hasUnloadedSubtree {
            return false
        }
        let pendingEval = folderEval("pending")
        if !pendingEval.canShare
            || !pendingEval.hasUnloadedSubtree {
            return false
        }
        let mixedEval = folderEval("mixed")
        if mixedEval.canShare
            || !(mixedEval.blockedReason ?? "")
                .contains("non-transferable") {
            return false
        }
        for id in ["lib", "trash", "cof", "root", "lm"] {
            if folderEval(id).canShare { return false }
        }

        // Browse vs global search.
        let browse = P.filterEntries(
            state: state, currentFolderId: "root",
            query: "")
        if browse.isGlobalSearch
            || browse.folders.count != 8
            || !browse.items.isEmpty { return false }
        let searchBeach = P.filterEntries(
            state: state, currentFolderId: "root",
            query: "sunset")
        if !searchBeach.isGlobalSearch
            || searchBeach.items.map(\.id) != ["beach"] {
            return false
        }
        let searchDesc = P.filterEntries(
            state: state, currentFolderId: "root",
            query: "TROPICAL")
        if searchDesc.items.map(\.id) != ["beach"] {
            return false
        }
        let searchFolder = P.filterEntries(
            state: state, currentFolderId: "root",
            query: "notecard")
        if !searchFolder.isGlobalSearch
            || searchFolder.folders.map(\.id) != ["notes"] {
            return false
        }
        let browseGifts = P.filterEntries(
            state: state, currentFolderId: "gifts",
            query: "  ")
        if browseGifts.items.map(\.id) != ["ln", "ok"] {
            return false
        }
        return true
    }
}

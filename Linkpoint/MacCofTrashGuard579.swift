// Linkpoint for macOS — Current Outfit + Trash inventory guards
// (mirror cycle 579; Android PR #609, merge 99cec99f, head
// 912f1198 "Guard Current Outfit and Trash in core and UI
// inventory flows", 8f: core CofSyncCoordinator/ViewerSession/
// Models + UI InventoryActionLogic/InfoScreens + 3 test files).
//
// Audit at mac head 4dfcd0ad: code search isCurrentOutfit = 0;
// prior inventory cycles (547 multi-select/bulk, 562 give,
// 577 routes) protect root/Trash(14)/Lost&Found(16) but have no
// Current Outfit (FT_CURRENT_OUTFIT = 46) subtree guard. This
// file closes exactly that gap; prior cycles credited, not
// duplicated.
//
// Origin contract mirrored:
//  * isCurrentOutfitFolder = the type-46 folder or any folder
//    in its subtree; isItemInCurrentOutfit = parent is such a
//    folder. COF excluded from move/bulk-move destinations.
//  * Folder caps in COF: no create-subfolder / rename / move /
//    restore / move-to-Trash / permanent-delete / share; bulk
//    delete treats COF folders as protected.
//  * Item caps in COF: no create-subfolder / rename / move /
//    copy / create-link / restore / move-to-Trash / permanent-
//    delete / share — but Properties stays, and active wearable
//    actions (wear/detach) stay: leaving the outfit is the way
//    out, never a raw mutation. Bulk detach likewise stays.
//  * Active item actions hide when the item is in Trash OR a
//    link resolves into Trash (resolvedInTrash); trashed items
//    keep Restore / Delete Permanently / Properties.
//  * Session gate rejects BEFORE any repository/wire call, with
//    the origin's verbatim reasons: create folder in COF,
//    rename/move/delete/share/copy/link/trash COF items, folder
//    rename/move/delete in COF, COF as move/copy/link
//    destination, wear-outfit on COF or Trash (subtree).
//  * COF sync never emits a self-referential AT_LINK_FOLDER
//    targeting COF and never deletes the existing base-outfit
//    folder link when baseOutfitFolder resolves to COF; normal
//    AT_LINK creation still happens.
//  * Toolbar creation + folder-outfit banner hidden in COF
//    subtree (and Trash / global-search / recent views).
//
// Defects not copied: source-string UI tests (behaviour is
// pinned here instead); singular-COF assumption (every type-46
// folder is protected); unknown/cyclic parent chains failing
// open (here: unknown source rejects, a parent cycle reads as
// protected and rejects — no dispatch on a graph we cannot
// prove safe); resolved-link cycles enabling actions (here:
// unresolved/cyclic resolution hides active actions).
//
// macOS translation (never an iOS/Android copy): menu-bar and
// context-menu items stay present-but-disabled with the reason
// (not hidden like the Android toolbar), same verdict in every
// window (selection is per-window, the inventory graph is
// account-global), drag onto COF shows the not-allowed cursor,
// Command-Delete / Return-rename follow the same gate, 28 pt
// pointer rows, VoiceOver speaks the disabled reason. No touch
// targets, no safe areas, no single-window assumptions.
//
// UNVERIFIED-ON-APPLE (G-579-mac-1 live wiring: menus/context
// menu/drag/session gate/COF sync; G-579-mac-2 Xcode/Appetize).
// Policy + vectors only; no live call sites yet.

import Foundation

public struct MacInvFolder579: Equatable {
    public var id: String
    public var parentId: String?
    public var typeDefault: Int
    public var isProtectedSystem: Bool
    public init(id: String, parentId: String?, typeDefault: Int,
                isProtectedSystem: Bool = false) {
        self.id = id; self.parentId = parentId
        self.typeDefault = typeDefault
        self.isProtectedSystem = isProtectedSystem
    }
}

public struct MacInvItem579: Equatable {
    public var id: String
    public var parentId: String
    public var isLink: Bool
    public var canOwnerCopy: Bool
    public var canOwnerTransfer: Bool
    /// Parent folder of the item a link resolves to; nil for a
    /// non-link, or when resolution failed / cycled.
    public var resolvedParentId: String?
    public var resolutionFailed: Bool
    public init(id: String, parentId: String, isLink: Bool = false,
                canOwnerCopy: Bool = true,
                canOwnerTransfer: Bool = true,
                resolvedParentId: String? = nil,
                resolutionFailed: Bool = false) {
        self.id = id; self.parentId = parentId; self.isLink = isLink
        self.canOwnerCopy = canOwnerCopy
        self.canOwnerTransfer = canOwnerTransfer
        self.resolvedParentId = resolvedParentId
        self.resolutionFailed = resolutionFailed
    }
}

public struct MacCofTrashGuard579: Equatable {
    public static let folderTypeTrash = 14
    public static let folderTypeLostAndFound = 16
    public static let folderTypeCurrentOutfit = 46
    public static let minControlHeight = 28
    public static let trashKeyEquivalent = "command-delete"
    public static let renameKeyEquivalent = "return"

    public var folders: [String: MacInvFolder579]
    public var rootId: String?
    public init(folders: [MacInvFolder579], rootId: String? = nil) {
        self.folders = Dictionary(
            folders.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        self.rootId = rootId
    }

    /// Ancestor chain including self; nil on a parent cycle.
    public func ancestorChain(_ folderId: String) -> [String]? {
        var chain: [String] = []
        var seen: Set<String> = []
        var cursor: String? = folderId
        while let id = cursor {
            if seen.contains(id) { return nil }
            seen.insert(id); chain.append(id)
            cursor = folders[id]?.parentId
        }
        return chain
    }

    private func isInSubtreeOfType(_ folderId: String,
                                   _ type: Int) -> Bool {
        guard let chain = ancestorChain(folderId) else { return true }
        return chain.contains { folders[$0]?.typeDefault == type }
    }

    public func isCurrentOutfitFolder(_ folderId: String) -> Bool {
        isInSubtreeOfType(folderId, Self.folderTypeCurrentOutfit)
    }
    public func isTrashFolder(_ folderId: String) -> Bool {
        isInSubtreeOfType(folderId, Self.folderTypeTrash)
    }
    public func isItemInCurrentOutfit(_ item: MacInvItem579) -> Bool {
        isCurrentOutfitFolder(item.parentId)
    }
    public func isItemInTrash(_ item: MacInvItem579) -> Bool {
        isTrashFolder(item.parentId)
    }
    /// Link target sits in Trash, or resolution failed/cycled.
    public func resolvedInTrash(_ item: MacInvItem579) -> Bool {
        if item.resolutionFailed { return true }
        guard item.isLink, let parent = item.resolvedParentId
        else { return false }
        return isTrashFolder(parent)
    }

    // MARK: Capabilities (origin booleans, verbatim structure)

    public struct FolderCaps: Equatable {
        public var isProtectedSystemFolder = false
        public var isTrashRootFolder = false
        public var canCreateSubfolder = false
        public var canRename = false
        public var canMove = false
        public var canRestoreFromTrash = false
        public var canMoveToTrash = false
        public var canDeletePermanentlyWithConfirm = false
        public var canEmptyTrashWithConfirm = false
        public var canShare = false
        public var canViewProperties = true
    }

    public func folderCaps(_ folder: MacInvFolder579,
                           hasUnshareableDescendant: Bool = false,
                           trashExists: Bool = true) -> FolderCaps {
        let protected = folder.isProtectedSystem
            || folder.id == rootId
        let isTrashRoot = folder.typeDefault == Self.folderTypeTrash
        let inTrash = isTrashFolder(folder.id) && !isTrashRoot
        let inTrashSubtree = isTrashRoot || inTrash
        let inCof = isCurrentOutfitFolder(folder.id)
        let canShare = !protected && !inTrash && !isTrashRoot
            && !inCof && !hasUnshareableDescendant
        var caps = FolderCaps()
        caps.isProtectedSystemFolder = protected
        caps.isTrashRootFolder = isTrashRoot
        caps.canCreateSubfolder = !inTrashSubtree && !inCof
        caps.canRename = !protected && !inCof
        caps.canMove = !protected && !inCof
        caps.canRestoreFromTrash = !protected && !inCof && inTrash
        caps.canMoveToTrash = !protected && !inCof && trashExists
            && !inTrash && !isTrashRoot
        caps.canDeletePermanentlyWithConfirm = !protected && !inCof
            && (inTrash || !trashExists)
        caps.canEmptyTrashWithConfirm = isTrashRoot
        caps.canShare = canShare
        return caps
    }

    public struct ItemCaps: Equatable {
        public var canCreateSubfolder = false
        public var canRename = false
        public var canMove = false
        public var canCopy = false
        public var canCreateLink = false
        public var canRestoreFromTrash = false
        public var canMoveToTrash = false
        public var canDeletePermanentlyWithConfirm = false
        public var canShare = false
        public var requiresNoCopyTransferConfirm = false
        public var canViewProperties = true
        public var canUseItemActions = false
        /// Bulk detach/take-off: stays on for worn COF links.
        public var canDetach = false
    }

    public func itemCaps(_ item: MacInvItem579,
                         trashExists: Bool = true,
                         isWorn: Bool = false) -> ItemCaps {
        let inTrash = isItemInTrash(item)
        let inCof = isItemInCurrentOutfit(item)
        let transferable = !inCof && !inTrash && !item.isLink
            && item.canOwnerTransfer
        var caps = ItemCaps()
        caps.canCreateSubfolder = !inCof
            && (!trashExists || !isTrashFolder(item.parentId))
        caps.canRename = !inCof
        caps.canMove = !inCof
        caps.canCopy = !inCof && !inTrash && !item.isLink
            && item.canOwnerCopy
        caps.canCreateLink = !inCof && !inTrash && !item.isLink
        caps.canRestoreFromTrash = !inCof && inTrash
        caps.canMoveToTrash = !inCof && trashExists && !inTrash
        caps.canDeletePermanentlyWithConfirm = !inCof
            && (inTrash || !trashExists)
        caps.canShare = transferable
        caps.requiresNoCopyTransferConfirm = transferable
            && !item.canOwnerCopy
        // COF does NOT block active actions (detach is the exit);
        // Trash — direct or via a resolved link — does.
        caps.canUseItemActions = !inTrash && !resolvedInTrash(item)
        caps.canDetach = isWorn && caps.canUseItemActions
        return caps
    }

    public func isProtectedForBulkDelete(
        _ folder: MacInvFolder579) -> Bool {
        folder.isProtectedSystem
            || isCurrentOutfitFolder(folder.id)
            || folder.id == rootId
            || folder.typeDefault == Self.folderTypeTrash
            || folder.typeDefault == Self.folderTypeLostAndFound
    }

    /// Move/bulk-move destination: never COF, never Trash,
    /// never the moving folder or its own descendant.
    public func isEligibleMoveDestination(
        _ destinationId: String,
        movingFolderId: String? = nil) -> Bool {
        if folders[destinationId] == nil { return false }
        if isCurrentOutfitFolder(destinationId) { return false }
        if isTrashFolder(destinationId) { return false }
        if let moving = movingFolderId {
            if destinationId == moving { return false }
            if let chain = ancestorChain(destinationId),
               chain.contains(moving) { return false }
            if ancestorChain(destinationId) == nil { return false }
        }
        return true
    }

    // MARK: Session gate (reject before any dispatch)

    public enum Mutation: String, Equatable {
        case createFolderIn, renameFolder, moveFolder, deleteFolder
        case renameItem, moveItem, trashItem, deleteItem
        case copyItem, createLinkFrom, shareItem
        case moveToDestination, copyToDestination, linkToDestination
        case wearOutfitFolder
    }

    public struct Verdict: Equatable {
        public var allowed: Bool
        public var reason: String?
        /// macOS: present-but-disabled with this reason spoken.
        public var menuItemEnabled: Bool { allowed }
        public var dragCursorNotAllowed: Bool { !allowed }
    }

    private func reject(_ reason: String) -> Verdict {
        Verdict(allowed: false, reason: reason)
    }

    public func gate(_ mutation: Mutation,
                     folderId: String? = nil,
                     item: MacInvItem579? = nil,
                     destinationId: String? = nil) -> Verdict {
        switch mutation {
        case .createFolderIn:
            guard let id = folderId, folders[id] != nil else {
                return reject("Folder not found.")
            }
            if isCurrentOutfitFolder(id) {
                return reject(
                    "Cannot create folders inside Current Outfit.")
            }
        case .renameFolder, .moveFolder, .deleteFolder:
            guard let id = folderId, folders[id] != nil else {
                return reject("Folder not found.")
            }
            if isCurrentOutfitFolder(id) {
                return reject("Folders inside Current Outfit cannot "
                    + "be renamed, moved, or deleted.")
            }
        case .renameItem, .moveItem, .trashItem, .deleteItem,
             .copyItem, .createLinkFrom, .shareItem:
            guard let item else { return reject("Item not found.") }
            if isItemInCurrentOutfit(item) {
                switch mutation {
                case .renameItem:
                    return reject("Items in Current Outfit cannot "
                        + "be renamed directly.")
                case .moveItem:
                    return reject("Items in Current Outfit cannot "
                        + "be moved directly.")
                case .trashItem:
                    return reject("Items in Current Outfit cannot "
                        + "be moved to Trash directly. Take off or "
                        + "detach the worn item instead.")
                case .deleteItem:
                    return reject("Items in Current Outfit cannot "
                        + "be deleted directly. Take off or detach "
                        + "the worn item instead.")
                case .copyItem:
                    return reject("Items in Current Outfit cannot "
                        + "be copied directly.")
                case .createLinkFrom:
                    return reject("Cannot create a link from an "
                        + "item inside Current Outfit.")
                default:
                    return reject("Items in Current Outfit cannot "
                        + "be shared directly.")
                }
            }
            if mutation == .shareItem && isItemInTrash(item) {
                return reject(
                    "Move this item out of Trash before sharing it.")
            }
        case .moveToDestination, .copyToDestination,
             .linkToDestination:
            guard let id = destinationId, folders[id] != nil else {
                return reject("Destination folder not found.")
            }
            if isCurrentOutfitFolder(id) {
                return reject("Current Outfit cannot be a move, "
                    + "copy, or link destination.")
            }
        case .wearOutfitFolder:
            guard let id = folderId, folders[id] != nil else {
                return reject("Folder not found.")
            }
            if isCurrentOutfitFolder(id) {
                return reject(
                    "Current Outfit cannot be worn as an outfit folder.")
            }
            if isTrashFolder(id) {
                return reject("Restore this folder from Trash "
                    + "before wearing it as an outfit.")
            }
        }
        return Verdict(allowed: true, reason: nil)
    }

    // MARK: COF sync base-outfit link plan

    public struct CofSyncPlan: Equatable {
        public var emitBaseOutfitFolderLink: Bool
        public var deleteExistingBaseOutfitLink: Bool
        public var emitNormalItemLinks: Bool
    }

    /// baseOutfitFolder resolving to COF (itself or a descendant)
    /// suppresses BOTH the self-referential folder link and the
    /// stale-link deletion; normal item links still emit.
    public func cofSyncPlan(baseOutfitFolderId: String?)
        -> CofSyncPlan {
        guard let base = baseOutfitFolderId,
              folders[base] != nil,
              !isCurrentOutfitFolder(base) else {
            return CofSyncPlan(emitBaseOutfitFolderLink: false,
                               deleteExistingBaseOutfitLink: false,
                               emitNormalItemLinks: true)
        }
        return CofSyncPlan(emitBaseOutfitFolderLink: true,
                           deleteExistingBaseOutfitLink: true,
                           emitNormalItemLinks: true)
    }

    // MARK: Toolbar / banner presentation

    public func showsCreationControls(currentFolderId: String,
                                      isGlobalSearch: Bool,
                                      isRecentView: Bool) -> Bool {
        !isGlobalSearch && !isRecentView
            && !isTrashFolder(currentFolderId)
            && !isCurrentOutfitFolder(currentFolderId)
    }

    public func showsOutfitBanner(currentFolderId: String,
                                  wearableCountInFolder: Int) -> Bool {
        wearableCountInFolder > 0
            && !isTrashFolder(currentFolderId)
            && !isCurrentOutfitFolder(currentFolderId)
    }
}

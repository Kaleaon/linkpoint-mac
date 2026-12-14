// Test vectors for MacCofTrashGuard579 (mirror cycle 579;
// Android PR #609). Pure Foundation; runAll() returns failure
// labels, empty = pass. UNVERIFIED-ON-APPLE: no Xcode in this
// sandbox; balance-checked and replica-verified instead.

import Foundation

public enum MacCofTrashGuard579TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ label: String, _ condition: Bool) {
            if !condition { failures.append(label) }
        }

        let root = MacInvFolder579(id: "root", parentId: nil,
                                   typeDefault: 8)
        let cof = MacInvFolder579(id: "cof", parentId: "root",
                                  typeDefault: 46)
        let cofSub = MacInvFolder579(id: "cofSub", parentId: "cof",
                                     typeDefault: -1)
        let trash = MacInvFolder579(id: "trash", parentId: "root",
                                    typeDefault: 14)
        let trashedOutfit = MacInvFolder579(
            id: "trashedOutfit", parentId: "trash", typeDefault: 47)
        let custom = MacInvFolder579(id: "custom", parentId: "root",
                                     typeDefault: -1)
        let guard579 = MacCofTrashGuard579(
            folders: [root, cof, cofSub, trash, trashedOutfit, custom],
            rootId: "root")

        // Subtree classification.
        check("cof-subtree",
              guard579.isCurrentOutfitFolder("cof")
              && guard579.isCurrentOutfitFolder("cofSub")
              && !guard579.isCurrentOutfitFolder("custom"))
        check("trash-subtree",
              guard579.isTrashFolder("trash")
              && guard579.isTrashFolder("trashedOutfit")
              && !guard579.isTrashFolder("custom"))

        let cofLink = MacInvItem579(id: "link", parentId: "cof",
                                    isLink: true,
                                    resolvedParentId: "custom")
        let cofItem = MacInvItem579(id: "nested", parentId: "cofSub")
        let worn = MacInvItem579(id: "worn", parentId: "custom")
        check("item-in-cof",
              guard579.isItemInCurrentOutfit(cofLink)
              && guard579.isItemInCurrentOutfit(cofItem)
              && !guard579.isItemInCurrentOutfit(worn))

        // Destinations exclude COF + descendants + Trash.
        check("destinations",
              !guard579.isEligibleMoveDestination("cof")
              && !guard579.isEligibleMoveDestination("cofSub")
              && !guard579.isEligibleMoveDestination("trash")
              && guard579.isEligibleMoveDestination("custom")
              && !guard579.isEligibleMoveDestination(
                    "custom", movingFolderId: "custom")
              && !guard579.isEligibleMoveDestination("missing"))

        // Folder caps in COF: everything raw blocked.
        for folder in [cof, cofSub] {
            let caps = guard579.folderCaps(folder)
            check("folder-caps-\(folder.id)",
                  !caps.canCreateSubfolder && !caps.canRename
                  && !caps.canMove && !caps.canRestoreFromTrash
                  && !caps.canMoveToTrash
                  && !caps.canDeletePermanentlyWithConfirm
                  && !caps.canShare && caps.canViewProperties
                  && guard579.isProtectedForBulkDelete(folder))
        }
        let customCaps = guard579.folderCaps(custom)
        check("folder-caps-custom",
              customCaps.canCreateSubfolder && customCaps.canRename
              && customCaps.canMove && customCaps.canMoveToTrash
              && customCaps.canShare
              && !guard579.isProtectedForBulkDelete(custom))
        let trashCaps = guard579.folderCaps(trash)
        check("folder-caps-trash",
              trashCaps.isTrashRootFolder
              && trashCaps.canEmptyTrashWithConfirm
              && !trashCaps.canCreateSubfolder
              && guard579.isProtectedForBulkDelete(trash))

        // Item caps in COF: raw blocked, Properties + detach stay.
        for item in [cofLink, cofItem] {
            let caps = guard579.itemCaps(item, isWorn: true)
            check("item-caps-\(item.id)",
                  !caps.canCreateSubfolder && !caps.canRename
                  && !caps.canMove && !caps.canCopy
                  && !caps.canCreateLink && !caps.canRestoreFromTrash
                  && !caps.canMoveToTrash
                  && !caps.canDeletePermanentlyWithConfirm
                  && !caps.canShare && caps.canViewProperties
                  && caps.canUseItemActions && caps.canDetach)
        }

        // Trash + link-to-Trash hide active actions only.
        let trashed = MacInvItem579(id: "trashed", parentId: "trash")
        let linkToTrashed = MacInvItem579(
            id: "linkTrash", parentId: "custom", isLink: true,
            resolvedParentId: "trash")
        let trashedCaps = guard579.itemCaps(trashed)
        check("trashed-caps",
              !trashedCaps.canUseItemActions
              && trashedCaps.canRestoreFromTrash
              && trashedCaps.canDeletePermanentlyWithConfirm
              && trashedCaps.canViewProperties)
        check("link-to-trash",
              !guard579.itemCaps(linkToTrashed).canUseItemActions
              && guard579.itemCaps(worn).canUseItemActions)
        let failed = MacInvItem579(id: "failed", parentId: "custom",
                                   isLink: true,
                                   resolutionFailed: true)
        check("resolution-failed-closed",
              !guard579.itemCaps(failed).canUseItemActions)

        // Session gate: verbatim reasons, reject before dispatch.
        check("gate-create-cof",
              guard579.gate(.createFolderIn, folderId: "cofSub")
                  .reason
                  == "Cannot create folders inside Current Outfit."
              && guard579.gate(.createFolderIn, folderId: "custom")
                  .allowed)
        check("gate-item-cof",
              !guard579.gate(.renameItem, item: cofItem).allowed
              && !guard579.gate(.moveItem, item: cofItem).allowed
              && !guard579.gate(.copyItem, item: cofItem).allowed
              && !guard579.gate(.createLinkFrom, item: cofItem)
                  .allowed
              && !guard579.gate(.shareItem, item: cofItem).allowed
              && (guard579.gate(.trashItem, item: cofItem).reason?
                  .contains("Take off or detach") ?? false)
              && guard579.gate(.renameItem, item: worn).allowed)
        check("gate-destination-cof",
              !guard579.gate(.moveToDestination,
                             destinationId: "cof").allowed
              && !guard579.gate(.copyToDestination,
                                destinationId: "cofSub").allowed
              && !guard579.gate(.linkToDestination,
                                destinationId: "cof").allowed
              && guard579.gate(.moveToDestination,
                               destinationId: "custom").allowed)
        check("gate-wear-outfit",
              (guard579.gate(.wearOutfitFolder, folderId: "cof")
                  .reason?.contains("Current Outfit") ?? false)
              && !guard579.gate(.wearOutfitFolder,
                                folderId: "cofSub").allowed
              && (guard579.gate(.wearOutfitFolder,
                                folderId: "trashedOutfit").reason?
                  .contains("Trash") ?? false)
              && guard579.gate(.wearOutfitFolder,
                               folderId: "custom").allowed)
        check("gate-unknown-closed",
              !guard579.gate(.renameFolder, folderId: "missing")
                  .allowed
              && !guard579.gate(.moveToDestination,
                                destinationId: "missing").allowed)

        // COF sync: no self-referential folder link, no stale
        // deletion, normal item links still emit.
        let selfPlan = guard579.cofSyncPlan(
            baseOutfitFolderId: "cof")
        check("cof-sync-self",
              !selfPlan.emitBaseOutfitFolderLink
              && !selfPlan.deleteExistingBaseOutfitLink
              && selfPlan.emitNormalItemLinks)
        let normalPlan = guard579.cofSyncPlan(
            baseOutfitFolderId: "custom")
        check("cof-sync-normal",
              normalPlan.emitBaseOutfitFolderLink
              && normalPlan.deleteExistingBaseOutfitLink
              && normalPlan.emitNormalItemLinks)

        // Toolbar / banner gates.
        check("toolbar-banner",
              !guard579.showsCreationControls(
                    currentFolderId: "cof", isGlobalSearch: false,
                    isRecentView: false)
              && !guard579.showsCreationControls(
                    currentFolderId: "custom", isGlobalSearch: true,
                    isRecentView: false)
              && guard579.showsCreationControls(
                    currentFolderId: "custom", isGlobalSearch: false,
                    isRecentView: false)
              && !guard579.showsOutfitBanner(
                    currentFolderId: "cofSub",
                    wearableCountInFolder: 3)
              && guard579.showsOutfitBanner(
                    currentFolderId: "custom",
                    wearableCountInFolder: 3)
              && !guard579.showsOutfitBanner(
                    currentFolderId: "custom",
                    wearableCountInFolder: 0))

        // Parent cycle reads protected, never dispatchable.
        let cyclic = MacCofTrashGuard579(folders: [
            MacInvFolder579(id: "a", parentId: "b", typeDefault: -1),
            MacInvFolder579(id: "b", parentId: "a", typeDefault: -1),
        ])
        check("cycle-closed",
              cyclic.isCurrentOutfitFolder("a")
              && !cyclic.gate(.renameFolder, folderId: "a").allowed
              && !cyclic.isEligibleMoveDestination("a"))

        // macOS parameters, not touch parameters.
        check("mac-params",
              MacCofTrashGuard579.minControlHeight == 28
              && MacCofTrashGuard579.trashKeyEquivalent
                  == "command-delete"
              && MacCofTrashGuard579.folderTypeCurrentOutfit == 46
              && MacCofTrashGuard579.folderTypeTrash == 14)
        let denied = guard579.gate(.moveItem, item: cofItem)
        check("menu-present-disabled",
              !denied.menuItemEnabled && denied.dragCursorNotAllowed
              && denied.reason != nil)
        return failures
    }
}

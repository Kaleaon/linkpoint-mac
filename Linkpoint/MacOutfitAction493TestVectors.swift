import Foundation

// Mirror cycle 493 pinned vectors: link-aware outfit
// actions with typed results (Android PR #149). Cases
// mirror InventoryActionLogicTest / OutfitActionResultTest
// where they exist, plus the macOS picker/panel
// translation. Pure Foundation; verified on this VM by
// the python mirror in docs/MIRROR-CYCLE-493.md (no
// Xcode — UNVERIFIED-ON-APPLE).

enum MacOutfitAction493TestVectors {
    static func pinnedVectors493() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacOutfitAction493
        typealias R = MacOutfitActionResult493

        func item(_ id: String, _ type: Int, inv: Int = 0,
                  assetId: String? = nil, flags: Int = 0)
            -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "root", name: id,
                             assetType: type, invType: inv,
                             description: "", assetId: assetId,
                             flags: flags)
        }
        let cloth = item("cloth", 5, inv: 18, flags: 4)
        let mesh = item("mesh", 49, inv: 22)
        let object = item("obj", 6, inv: 6)
        let landmark = item("lm", 3, inv: 3)
        let linkCloth = item("linkCloth", 24, inv: 18,
                             assetId: "cloth", flags: 4)
        let linkMesh = item("linkMesh", 24, inv: 22,
                            assetId: "mesh")
        let linkGoneMesh = item("linkGoneMesh", 24, inv: 22,
                                assetId: "missing")
        let linkGoneObj = item("linkGoneObj", 24, inv: 17,
                               assetId: "missing2")
        let state = MacInventoryState(
            rootId: "root", folders: [:],
            items: ["root": [cloth, mesh, object, landmark,
                             linkCloth, linkMesh,
                             linkGoneMesh, linkGoneObj]],
            loaded: ["root"])

        out["wearableSplit"] =
            P.isWearable(state: state, item: cloth)
            && P.isWearable(state: state, item: linkCloth)
            && !P.isWearable(state: state, item: mesh)
            && P.isAttachableObject(state: state, item: mesh)
            && P.isAttachableObject(state: state, item: object)
            && P.isAttachableObject(state: state, item: linkMesh)
            && !P.isAttachableObject(state: state, item: cloth)

        // PR #149 headline: mesh + unresolved mesh/object
        // links (invType 22 -> 49, 17 -> 6) are attachable.
        out["meshAttachable"] =
            P.isWearableOrAttachable(state: state, item: mesh)
            && P.isWearableOrAttachable(state: state, item: linkGoneMesh)
            && P.isWearableOrAttachable(state: state, item: linkGoneObj)
            && MacInventoryAction447.isWearableOrAttachable(
                state: state, item: mesh)
            && !P.isWearableOrAttachable(state: state, item: landmark)

        let worn = [MacWornWearable(wearableType: .shirt,
                                    itemId: "cloth")]
        out["findWorn"] =
            P.findWornWearable(state: state, item: cloth,
                               worn: worn)?.wearableType == .shirt
            && P.findWornWearable(state: state, item: linkCloth,
                                  worn: worn)?.itemId == "cloth"
            && P.findWornWearable(state: state, item: mesh,
                                  worn: worn) == nil

        out["encodePoint"] =
            P.encodeAttachmentPoint(1, add: true) == 0x81
            && P.encodeAttachmentPoint(1, add: false) == 1
            && P.encodeAttachmentPoint(0x81, add: true) == 0x81
            && P.encodeAttachmentPoint(0x81, add: false) == 1
            && P.encodeAttachmentPoint(38, add: true) == 0xA6

        out["formatCopy"] =
            P.format(.notConnected)
                == "Not connected to Second Life. Connect first to make outfit changes."
            && P.format(.blockedByRlva(reason: nil))
                == "Action is restricted by RLVa."
            && P.format(.blockedByRlva(reason: "  "))
                == "Action is restricted by RLVa."
            && P.format(.blockedByRlva(reason: "@remoutfit"))
                == "@remoutfit"
            && P.format(.mandatoryBodyPart(wearableType: .shape))
                == "Cannot remove required Shape without a replacement."
            && P.format(.mandatoryBodyPart(wearableType: nil))
                == "Cannot remove required body part without a replacement."
            && P.format(.unsupportedItem(assetType: 3, detail: nil))
                == "This item type cannot be worn, attached, or rezzed."
            && P.format(.notWorn(detail: nil))
                == "Item is not currently worn."
            && P.format(.failed(reason: ""))
                == "Outfit action failed."
            && P.format(.failed(reason: "Outfit folder is empty"))
                == "Outfit folder is empty"
            && R.success().isSuccess
            && !R.notConnected.isSuccess

        out["gatePrecedence"] =
            P.wearGate(connected: false, rlvaReason: "x",
                       state: state, item: landmark)
                == .notConnected
            && P.wearGate(connected: true, rlvaReason: "x",
                          state: state, item: landmark)
                == .unsupportedItem(assetType: 3, detail: nil)
            && P.wearGate(connected: true, rlvaReason: "x",
                          state: state, item: mesh)
                == .blockedByRlva(reason: "x")
            && P.wearGate(connected: true, rlvaReason: nil,
                          state: state, item: mesh) == nil
            && P.takeOffGate(connected: true, rlvaReason: "x",
                             slot: .eyes, isWorn: false)
                == .mandatoryBodyPart(wearableType: .eyes)
            && P.takeOffGate(connected: true, rlvaReason: nil,
                             slot: .shirt, isWorn: false)
                == .notWorn(detail: "Shirt is not currently worn.")
            && P.takeOffGate(connected: true, rlvaReason: nil,
                             slot: .shirt, isWorn: true) == nil

        let picker = P.AttachmentPicker(itemName: "Hat")
        out["picker"] =
            picker.addMode
            && picker.helperText
                == "Adds alongside existing attachments on the chosen point."
            && P.AttachmentPicker(itemName: "Hat", addMode: false)
                .helperText
                == "Replaces existing attachments on the chosen point."
            && picker.encoded(pointId: 2) == 0x82
            && P.FolderWearMode.replace.rawValue == "Wear (Replace)"
            && P.FolderWearMode.replace.replaceFlag
            && !P.FolderWearMode.add.replaceFlag

        out["bomChips"] =
            P.bomChipKind(slot: .shape)
                == .mandatoryBadge(slot: .shape)
            && P.bomChipKind(slot: .tattoo)
                == .removable(slot: .tattoo)
            && P.bomChipKind(slot: nil) == .statusOnly
            && P.appliedOutfitDetail(folderName: "Red")
                == "Applied outfit \"Red\""
            && P.wearingDetail(name: "Tee", slot: .shirt)
                == "Wearing Tee (Shirt)"
            && P.rezzedDetail(name: "Chair")
                == "Rezzed Chair in front of avatar"

        return out
    }
}

import Foundation

// Mirror cycle 479 pinned vectors: SSA shape save / live bake
// status (Android PR #304, ShapeSaveAndBakeStatusTest semantics).
// Pure Foundation; on this VM verified by the python mirror in
// docs/MIRROR-CYCLE-479.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacShapeSaveBakePolicyTestVectors {
    static func pinnedVectors479() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Policy = MacShapeSaveBakePolicy
        typealias Asset = MacWearableAssetPolicy
        let nullId = Asset.nullUuid

        // State machine: defaults, isActive, clear, bake events.
        out["stateDefaults"] =
            MacAppearanceSyncState.uploadingDefault
                == .uploading(message: "Uploading Shape wearable…")
            && MacAppearanceSyncState.bakingDefault
                == .baking(message: "Requesting grid bake…")
            && MacAppearanceSyncState.succeededDefault
                == .succeeded(message: "Appearance synced to grid")
            && MacAppearanceSyncState.uploadingDefault.isActive
            && MacAppearanceSyncState.bakingDefault.isActive
            && !MacAppearanceSyncState.idle.isActive
            && !MacAppearanceSyncState.succeededDefault.isActive
        out["clearOnlySettled"] =
            MacAppearanceSyncState.succeededDefault.cleared == .idle
            && MacAppearanceSyncState.disconnected.cleared == .idle
            && MacAppearanceSyncState.bakingDefault.cleared
                == MacAppearanceSyncState.bakingDefault
        out["bakeEventDoesNotClobber"] =
            MacAppearanceSyncState.uploadingDefault
                .applyingBakeEvent(Policy.bakeSucceeded)
                == MacAppearanceSyncState.uploadingDefault
            && MacAppearanceSyncState.idle
                .applyingBakeEvent(MacAppearanceSyncState.bakingDefault)
                == MacAppearanceSyncState.bakingDefault
        out["disconnectedAndNoModify"] =
            MacAppearanceSyncState.disconnected
                == .failed(message: "Not connected to a grid.",
                           requiresSaveAsNew: false, retryable: true)
            && MacAppearanceSyncState.noModify
                == .failed(
                    message: "Worn Shape is no-modify. Use Save as New Shape to create an editable copy.",
                    requiresSaveAsNew: true, retryable: false)

        // PERM_MODIFY on the real inventory item type.
        let modifiable = MacInventoryItem(
            id: "i1", parentId: "f", name: "Shape", assetType: 13,
            invType: 18, description: "", assetId: "a1",
            ownerMask: 0x7FFFFFFF)
        let noModify = MacInventoryItem(
            id: "i2", parentId: "f", name: "Bought", assetType: 13,
            invType: 18, description: "", assetId: "a2",
            ownerMask: 0x0000_8000)
        out["canModifyBit"] =
            MacInventoryItem.permModify == 0x4000
            && modifiable.canModify && !noModify.canModify

        // Serializer round-trip preserving metadata (Android
        // wearableAssetSerializerRoundTripsVisualParams...).
        let existingText = """
        LLWearable version 22
        Original Shape

        \tpermissions 0
        \t{
        \t\tbase_mask\t7fffffff
        \t\towner_mask\t0000c000
        \t\tcreator_id\t\(nullId)
        \t}
        \tsale_info\t0
        \t{
        \t\tsale_type\tnot
        \t\tsale_price\t10
        \t}
        type 0
        parameters 2
        33 0.5000
        105 0.2500
        textures 1
        0 11111111-2222-3333-4444-555555555555
        """
        let parsed = Asset.parse(existingText)
        out["parsePreservesBlocks"] =
            parsed?.version == 22 && parsed?.name == "Original Shape"
            && parsed?.wearableTypeCode == 0
            && parsed?.parameters[33] == 0.5
            && parsed?.textures[0] == "11111111-2222-3333-4444-555555555555"
            && (parsed?.permissionsBlock?.contains("owner_mask\t0000c000") ?? false)
            && (parsed?.saleInfoBlock?.contains("sale_price\t10") ?? false)
            && Asset.parse("not a wearable") == nil
        let serialized = Asset.serializeShape(
            sliderValues: [33: 0.75], existing: parsed)
        let reparsed = Asset.parse(serialized)
        out["serializeRoundTrip"] =
            reparsed?.parameters[33] == 0.75
            && reparsed?.parameters[105] == 0.25
            && reparsed?.textures[0] == "11111111-2222-3333-4444-555555555555"
            && serialized.hasPrefix("LLWearable version 22\nOriginal Shape\n")
            && serialized.contains("\ntype 0\nparameters 2\n")
        // Save-as-new drops the inherited no-modify block.
        let copy = Asset.serializeShape(
            sliderValues: [:], name: "Copy", existing: parsed,
            ownerId: "owner", creatorId: "owner", saveAsNew: true)
        out["saveAsNewFreshPermissions"] =
            copy.contains("owner_mask\t7fffffff")
            && copy.contains("next_owner_mask\t00082000")
            && !copy.contains("owner_mask\t0000c000")
            && copy.contains("creator_id\towner")
        out["serializeDefaultsAndName"] =
            Asset.serializeShape(sliderValues: [:])
                .contains("\nMy Shape\n")
            && Asset.sanitizedName("a\nb\rc").count == 5
            && Asset.sanitizedName(String(repeating: "x", count: 80)).count == 63

        // Save plan decision table.
        func plan(
            connected: Bool = true, ssa: Bool = true,
            saveAsNew: Bool = false, newName: String? = nil,
            wornName: String? = "My Shape", itemId: String? = "item-1",
            canModify: Bool? = true, update: Bool = true,
            newFile: Bool = true
        ) -> MacShapeSavePlan {
            Policy.plan(
                connected: connected, hasSsaCap: ssa,
                saveAsNew: saveAsNew, newShapeName: newName,
                wornShapeName: wornName, wornShapeItemId: itemId,
                wornShapeCanModify: canModify, hasUpdateCap: update,
                hasNewFileCap: newFile)
        }
        out["planTable"] =
            plan(connected: false) == .disconnected
            && plan(ssa: false) == .legacyAgentSetAppearance
            && plan(canModify: false) == .refuseNoModify
            && plan() == .updateInPlace(itemId: "item-1", targetName: "My Shape")
            && plan(saveAsNew: true, canModify: false)
                == .createWearAndLink(targetName: "My Shape (Edited)", duplicateOfInPlace: false)
            && plan(saveAsNew: true, newName: "  Tall  ")
                == .createWearAndLink(targetName: "Tall", duplicateOfInPlace: false)
            && plan(update: false)
                == .createWearAndLink(targetName: "My Shape", duplicateOfInPlace: true)
            && plan(saveAsNew: true, newFile: false)
                == .missingCapability(
                    message: "This region does not advertise NewFileAgentInventory to save a new Shape.")
            && plan(update: false, newFile: false)
                == .missingCapability(
                    message: "This region does not advertise UpdateAgentInventory or NewFileAgentInventory.")

        // Bake terminal mapping + caps/timeouts.
        out["bakeMapping"] =
            Policy.afterBake(baked: true, saveAsNew: false, targetName: "My Shape")
                == .succeeded(message: "Saved and synced Shape to grid")
            && Policy.afterBake(baked: true, saveAsNew: true, targetName: "Tall")
                == .succeeded(message: "Saved \"Tall\" and baked on grid")
            && Policy.afterBake(baked: false, saveAsNew: false, targetName: "My Shape")
                == .failed(
                    message: "Shape uploaded, but the grid bake request failed. Tap Retry to rebake.",
                    requiresSaveAsNew: false, retryable: true)
            && Policy.bakeFailure(httpStatus: 503)
                == .failed(
                    message: "Grid bake request failed (HTTP 503). Please try again.",
                    requiresSaveAsNew: false, retryable: true)
            && Policy.bakeFailure(message: "  ")
                == .failed(
                    message: "Grid bake request failed. Please try again.",
                    requiresSaveAsNew: false, retryable: true)
            && Policy.wantedCapability == "UpdateAgentInventory"
            && Policy.viewerAssetFetchTimeoutMs == 15_000
            && Policy.updateStepTimeoutMs == 30_000
            && Policy.uploadStepTimeoutMs == 45_000
        out["viewerAssetUrl"] =
            Policy.viewerAssetUrl(cap: "https://sim/cap", assetId: "abc", isBodyPart: true)
                == "https://sim/cap?bodypart_id=abc"
            && Policy.viewerAssetUrl(cap: "https://sim/cap?x=1", assetId: "abc", isBodyPart: false)
                == "https://sim/cap?x=1&clothing_id=abc"
            && Policy.viewerAssetUrl(cap: "https://sim/cap", assetId: nullId, isBodyPart: true) == nil

        // Desktop UI policy.
        out["uiPolicy"] =
            MacShapeSaveUiPolicy.banner(for: .idle, connected: false) == .disconnected
            && MacShapeSaveUiPolicy.banner(for: MacAppearanceSyncState.bakingDefault, connected: true) == .progress
            && MacShapeSaveUiPolicy.banner(for: MacAppearanceSyncState.noModify, connected: true)
                == .error(retry: false, saveAsNew: true)
            && !MacShapeSaveUiPolicy.saveEnabled(
                state: MacAppearanceSyncState.uploadingDefault, connected: true)
            && MacShapeSaveUiPolicy.rebakeLabel(state: MacAppearanceSyncState.bakingDefault) == "Rebaking…"
            && MacShapeSaveUiPolicy.rebakeLabel(state: .idle) == "Rebake"
        let shapeChip = MacShapeSaveUiPolicy.chipActions(
            slotLabel: "Shape", isShape: true, isMandatory: true,
            isBomLayer: false, canModify: false)
        let shirtChip = MacShapeSaveUiPolicy.chipActions(
            slotLabel: "Shirt", isShape: false, isMandatory: false,
            isBomLayer: true, canModify: true)
        out["chipActions"] =
            shapeChip.canEditInShapeStudio && !shapeChip.canTakeOff
            && shapeChip.permissionLine == "No-modify permission"
            && shapeChip.requiredBodyPartLine != nil
            && !shirtChip.canEditInShapeStudio && shirtChip.canTakeOff
            && shirtChip.bomBadge && shirtChip.slotLine == "Slot: Shirt"
        return out
    }
}

import Foundation

// Mirror cycle 461 (macOS): Android PR #117A core — streaming
// live inventory packets, authentic CRC32, hardened buy core.
// Source: Android feature c99b1162bce17093b26f8553a67c8a32b4bda3db
// "Stream live inventory packets with dedicated shopping sheets
// and safe unpacking", CORE files only (core/model/Models.kt,
// core/net/Messages.kt, core/net/Wire.kt, core/ViewerSession.kt,
// core test InventoryStreamingAndShoppingTest.kt). The 117B
// shopping-sheet / unpack UI is NOT in this chunk.
//
// Credited existing macOS surfaces: MacInventoryItem/Folder/State
// (MacInventory.swift — item now carries the 117A metadata +
// CRC), MacWireWriter/MacWireReader (MacRadarWire.swift — s8
// added), MacPaymentNotice (MacPaymentModel.swift),
// MacInventoryShoppingTools (unpack/shopping UI shells, 117B).
// Missing before this chunk: both live packet decoders, the
// live merge + delivery event, buy validation/folder/notice
// core, RezObject authentic-metadata packing, AIS
// permissions/sale parsing. No mac saleType/salePrice existed.
//
// macOS translation, never an iOS copy: pure value/wire core
// shared by every resizable session window; delivery events are
// values the window layer fans out (Android SharedFlow,
// extraBufferCapacity 64 DROP_OLDEST, is a session concern —
// the base session owns it, gap G-461-1). Mouse/keyboard,
// menu-bar and sandbox parameters do not touch this layer.
// Apple proof pending: no Xcode/swiftc in this sandbox,
// UNVERIFIED-ON-APPLE.

/// One outgoing UDP body (Android `Outgoing(id, body, reliable)`).
struct MacOutgoingMessage: Equatable {
    let id: Int
    let body: [UInt8]
    let reliable: Bool
}

/// `UpdateCreateInventoryItem` (Low 267) decoded.
struct MacUpdateCreateInventoryItem: Equatable {
    let agentId: String
    let simApproved: Bool
    let transactionId: String
    let items: [MacInventoryItem]
}

/// `BulkUpdateInventory` (Low 281) decoded.
struct MacBulkUpdateInventory: Equatable {
    let agentId: String
    let transactionId: String
    let folders: [MacInventoryFolder]
    let items: [MacInventoryItem]
}

/// Live delivery notification (Android `InventoryDeliveryEvent`).
struct MacInventoryDeliveryEvent: Equatable {
    let folderIds: Set<String>
    let folders: [MacInventoryFolder]
    let items: [MacInventoryItem]
}

/// Outcome of buy (Android `BuyObjectResult`).
enum MacBuyObjectResult: Equatable {
    case sent(destinationFolderId: String, notice: MacPaymentNotice?)
    case insufficientBalance(balance: Int, price: Int)
    case invalidSale(reason: String)
    case disconnected
}

/// What the session layer must do for a buy: send `sends` in
/// order, surface `errorNotice` / `systemMessage`, and — for a
/// synchronous Contents (saleType 3) buy — first create the
/// named folder under `baseFolderId`, then re-plan with
/// `buyObjectAsyncPlan` (Android launches that async and
/// returns Sent(baseFolder, nil) immediately).
struct MacBuyObjectPlan: Equatable {
    let result: MacBuyObjectResult
    let sends: [MacOutgoingMessage]
    let errorNotice: String?
    let systemMessage: String?
    let needsContentsFolderCreation: Bool
    let baseFolderId: String?
}

enum MacInventoryStreaming {
    // Android Msg (Wire.kt low(n) = 0xFFFF0000 | n).
    static let objectBuyId = 0xFFFF0000 | 102
    static let updateCreateInventoryItemId = 0xFFFF0000 | 267
    static let bulkUpdateInventoryId = 0xFFFF0000 | 281
    static let rezObjectId = 0xFFFF0000 | 293
    static let moneyBalanceRequestId = 0xFFFF0000 | 313

    static let nullUuid = MacInventoryItem.nullUuid

    // MARK: - Live packet decoders (Messages.kt parse)

    /// Shared ItemData block. Field order differs by message:
    /// UpdateCreateInventoryItem is ItemID, FolderID,
    /// CallbackID; BulkUpdateInventory is ItemID, CallbackID,
    /// FolderID. Everything after is identical. Types travel
    /// signed (s8); a null AssetID becomes nil; lastOwnerId is
    /// not on the wire and stays null (Android verbatim).
    private static func readItem(
        _ r: inout MacWireReader, bulkOrder: Bool
    ) -> MacInventoryItem? {
        guard let itemId = r.uuid() else { return nil }
        let folderId: String
        if bulkOrder {
            guard r.u32() != nil, let f = r.uuid() else { return nil }
            folderId = f.uuidString.lowercased()
        } else {
            guard let f = r.uuid(), r.u32() != nil else { return nil }
            folderId = f.uuidString.lowercased()
        }
        guard let creatorId = r.uuid(), let ownerId = r.uuid(),
              let groupId = r.uuid(),
              let baseMask = r.u32(), let ownerMask = r.u32(),
              let groupMask = r.u32(), let everyoneMask = r.u32(),
              let nextOwnerMask = r.u32(), let groupOwned = r.bool(),
              let assetRaw = r.uuid(),
              let assetType = r.s8(), let invType = r.s8(),
              let flagsRaw = r.u32(), let saleType = r.u8(),
              let salePrice = r.s32(), let name = r.str1(),
              let description = r.str1(),
              let creationDate = r.s32(), let crc = r.u32()
        else { return nil }
        let assetId = assetRaw.uuidString.lowercased()
        return MacInventoryItem(
            id: itemId.uuidString.lowercased(), parentId: folderId,
            name: name, assetType: assetType, invType: invType,
            description: description,
            assetId: assetId == nullUuid ? nil : assetId,
            flags: Int(Int32(bitPattern: flagsRaw)),
            creatorId: creatorId.uuidString.lowercased(),
            ownerId: ownerId.uuidString.lowercased(),
            groupId: groupId.uuidString.lowercased(),
            groupOwned: groupOwned, baseMask: baseMask,
            ownerMask: ownerMask, groupMask: groupMask,
            everyoneMask: everyoneMask,
            nextOwnerMask: nextOwnerMask, saleType: saleType,
            salePrice: Int(salePrice), creationDate: creationDate,
            crc32: crc)
    }

    static func decodeUpdateCreateInventoryItem(
        _ body: [UInt8]
    ) -> MacUpdateCreateInventoryItem? {
        var r = MacWireReader(body)
        guard let agentId = r.uuid(), let simApproved = r.bool(),
              let transactionId = r.uuid(), let count = r.u8()
        else { return nil }
        var items: [MacInventoryItem] = []
        for _ in 0..<count {
            guard let item = readItem(&r, bulkOrder: false)
            else { return nil }
            items.append(item)
        }
        return MacUpdateCreateInventoryItem(
            agentId: agentId.uuidString.lowercased(),
            simApproved: simApproved,
            transactionId: transactionId.uuidString.lowercased(),
            items: items)
    }

    static func decodeBulkUpdateInventory(
        _ body: [UInt8]
    ) -> MacBulkUpdateInventory? {
        var r = MacWireReader(body)
        guard let agentId = r.uuid(),
              let transactionId = r.uuid(),
              let folderCount = r.u8() else { return nil }
        var folders: [MacInventoryFolder] = []
        for _ in 0..<folderCount {
            guard let folderId = r.uuid(), let parentId = r.uuid(),
                  let type = r.s8(), let name = r.str1()
            else { return nil }
            let parent = parentId.uuidString.lowercased()
            folders.append(MacInventoryFolder(
                id: folderId.uuidString.lowercased(),
                parentId: parent == nullUuid ? nil : parent,
                name: name, typeDefault: type, version: 0))
        }
        guard let itemCount = r.u8() else { return nil }
        var items: [MacInventoryItem] = []
        for _ in 0..<itemCount {
            guard let item = readItem(&r, bulkOrder: true)
            else { return nil }
            items.append(item)
        }
        return MacBulkUpdateInventory(
            agentId: agentId.uuidString.lowercased(),
            transactionId: transactionId.uuidString.lowercased(),
            folders: folders, items: items)
    }

    // MARK: - Live merge (ViewerSession.mergeLiveInventoryUpdate)

    /// Merge live folders/items into state and build the
    /// delivery event. Empty input is a no-op with no event
    /// (Android returns before emitting; its callers also guard
    /// non-empty). Folder rules: null id skipped; typeDefault
    /// -1, nil parent, blank name and version 0 all preserve
    /// the prior folder's values. Item rules: null item/parent
    /// skipped; crc filled when 0; an item that moved folders
    /// is removed from its previous folder; destination list
    /// re-sorted by lowercase name. Touched folders: each
    /// merged folder + its effective parent + each item's
    /// parent.
    static func mergeLiveInventoryUpdate(
        state: MacInventoryState,
        folders: [MacInventoryFolder],
        items: [MacInventoryItem]
    ) -> (state: MacInventoryState, event: MacInventoryDeliveryEvent?) {
        if folders.isEmpty && items.isEmpty { return (state, nil) }
        var touched = Set<String>()
        var nextFolders = state.folders
        for folder in folders {
            if folder.id == nullUuid { continue }
            let prior = nextFolders[folder.id]
            let effectiveType = folder.typeDefault != -1
                ? folder.typeDefault : (prior?.typeDefault ?? -1)
            let effectiveParent = folder.parentId ?? prior?.parentId
            nextFolders[folder.id] = MacInventoryFolder(
                id: folder.id, parentId: effectiveParent,
                name: folder.name.isEmpty
                    ? (prior?.name ?? "") : folder.name,
                typeDefault: effectiveType,
                version: folder.version != 0
                    ? folder.version : (prior?.version ?? 0))
            touched.insert(folder.id)
            if let effectiveParent { touched.insert(effectiveParent) }
        }
        var nextItems = state.items
        for raw in items {
            if raw.id == nullUuid || raw.parentId == nullUuid {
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
            for (fid, list) in Array(nextItems) {
                if fid != item.parentId
                    && list.contains(where: { $0.id == item.id }) {
                    nextItems[fid] = list.filter { $0.id != item.id }
                }
            }
            let existing = nextItems[item.parentId] ?? []
            nextItems[item.parentId] =
                (existing.filter { $0.id != item.id } + [item])
                    .sorted {
                        $0.name.lowercased() < $1.name.lowercased()
                    }
            touched.insert(item.parentId)
        }
        let next = MacInventoryState(
            rootId: state.rootId, folders: nextFolders,
            items: nextItems, loaded: state.loaded)
        return (next, MacInventoryDeliveryEvent(
            folderIds: touched, folders: folders, items: items))
    }

    // MARK: - Buy core (ViewerSession.buyObject/buyObjectAsync)

    /// Preferred shopping delivery parent: Received Items
    /// (typeDefault 50), else Objects (6), else root, else null.
    static func receivedItemsOrObjectsFolderId(
        _ state: MacInventoryState
    ) -> String {
        if let f = state.folders.values.first(
            where: { $0.typeDefault == 50 }) { return f.id }
        if let f = state.folders.values.first(
            where: { $0.typeDefault == 6 }) { return f.id }
        return state.rootId ?? nullUuid
    }

    static func objectBuyBody(
        agentId: UUID, sessionId: UUID, localId: UInt32,
        saleType: Int, salePrice: Int, categoryId: UUID,
        groupId: UUID = UUID(uuidString: nullUuid)!
    ) -> [UInt8] {
        var w = MacWireWriter()
        w.uuid(agentId); w.uuid(sessionId)
        w.uuid(groupId); w.uuid(categoryId)
        w.u8(1); w.u32(localId)
        w.u8(saleType & 0xFF); w.s32(Int32(salePrice))
        return w.bytes
    }

    static func moneyBalanceRequestBody(
        agentId: UUID, sessionId: UUID
    ) -> [UInt8] {
        var w = MacWireWriter()
        w.uuid(agentId); w.uuid(sessionId)
        w.uuid(UUID(uuidString: nullUuid)!)
        return w.bytes
    }

    private static func buyPlan(
        connected: Bool, agentId: UUID, sessionId: UUID,
        state: MacInventoryState, localId: UInt32,
        saleType: Int, salePrice: Int, balance: Int?,
        objectName: String, objectId: UUID?, ownerName: String?,
        noticeId: Int64, timestampMs: Int64,
        contentsFolderId: String?, asyncContents: Bool
    ) -> MacBuyObjectPlan {
        func plan(_ result: MacBuyObjectResult,
                  sends: [MacOutgoingMessage] = [],
                  error: String? = nil, system: String? = nil,
                  needsFolder: Bool = false,
                  base: String? = nil) -> MacBuyObjectPlan {
            MacBuyObjectPlan(
                result: result, sends: sends, errorNotice: error,
                systemMessage: system,
                needsContentsFolderCreation: needsFolder,
                baseFolderId: base)
        }
        // Android async returns Disconnected; sync throws via
        // requireConnected. The plan value is the macOS form.
        if !connected { return plan(.disconnected) }
        if !(1...3).contains(saleType) || salePrice < 0 {
            return plan(.invalidSale(
                reason: "Object is not validly listed for sale."))
        }
        if salePrice > 0, let balance, balance < salePrice {
            return plan(
                .insufficientBalance(balance: balance,
                                     price: salePrice),
                error: "Insufficient L$ balance (need L$\(salePrice), have L$\(balance)).")
        }
        let resolvedName = objectName.isEmpty ? "Object" : objectName
        let baseFolder = receivedItemsOrObjectsFolderId(state)
        if saleType == 3 && !asyncContents {
            // Sync Contents: Android launches the async buy and
            // reports Sent(baseFolder, nil) at once.
            return plan(
                .sent(destinationFolderId: baseFolder, notice: nil),
                needsFolder: true, base: baseFolder)
        }
        let destFolderId: String
        if saleType == 3 && baseFolder != nullUuid {
            // Async Contents: created folder, or base on failure
            // (caller passes nil when creation failed).
            destFolderId = contentsFolderId ?? baseFolder
        } else {
            destFolderId = state.folders.values.first(
                where: { $0.typeDefault == 6 })?.id ?? baseFolder
        }
        let notice: MacPaymentNotice? = salePrice > 0
            ? MacPaymentNotice(
                id: noticeId, direction: .outgoing, status: .sent,
                targetId: objectId, targetName: resolvedName,
                isResident: false, ownerName: ownerName,
                amount: salePrice,
                description: "Object purchase (\(saleType == 1 ? "Original" : saleType == 2 ? "Copy" : saleType == 3 ? "Contents" : "Sale"))",
                simulatorMessage: "", balanceAfter: nil,
                timestampMs: timestampMs)
            : nil
        let category = UUID(uuidString: destFolderId)
            ?? UUID(uuidString: nullUuid)!
        return plan(
            .sent(destinationFolderId: destFolderId, notice: notice),
            sends: [
                MacOutgoingMessage(
                    id: objectBuyId,
                    body: objectBuyBody(
                        agentId: agentId, sessionId: sessionId,
                        localId: localId, saleType: saleType,
                        salePrice: salePrice, categoryId: category),
                    reliable: true),
                MacOutgoingMessage(
                    id: moneyBalanceRequestId,
                    body: moneyBalanceRequestBody(
                        agentId: agentId, sessionId: sessionId),
                    reliable: true),
            ],
            system: "Purchase request sent for \(resolvedName) (L$\(salePrice))",
            base: baseFolder)
    }

    /// Synchronous buy (Android `buyObject`). `objectName` is
    /// the caller-resolved scene/property name; blank becomes
    /// "Object" exactly as Android's fallback chain ends.
    static func buyObjectPlan(
        connected: Bool, agentId: UUID, sessionId: UUID,
        state: MacInventoryState, localId: UInt32,
        saleType: Int, salePrice: Int, balance: Int?,
        objectName: String = "", objectId: UUID? = nil,
        ownerName: String? = nil,
        noticeId: Int64 = 0, timestampMs: Int64 = 0
    ) -> MacBuyObjectPlan {
        buyPlan(connected: connected, agentId: agentId,
                sessionId: sessionId, state: state,
                localId: localId, saleType: saleType,
                salePrice: salePrice, balance: balance,
                objectName: objectName, objectId: objectId,
                ownerName: ownerName, noticeId: noticeId,
                timestampMs: timestampMs, contentsFolderId: nil,
                asyncContents: false)
    }

    /// Async buy (Android `buyObjectAsync`): for Contents the
    /// caller first creates a folder named for the object under
    /// the base folder and passes its id, or nil on failure
    /// (Android falls back to the base folder).
    static func buyObjectAsyncPlan(
        connected: Bool, agentId: UUID, sessionId: UUID,
        state: MacInventoryState, localId: UInt32,
        saleType: Int, salePrice: Int, balance: Int?,
        objectName: String = "", objectId: UUID? = nil,
        ownerName: String? = nil,
        noticeId: Int64 = 0, timestampMs: Int64 = 0,
        contentsFolderId: String? = nil
    ) -> MacBuyObjectPlan {
        buyPlan(connected: connected, agentId: agentId,
                sessionId: sessionId, state: state,
                localId: localId, saleType: saleType,
                salePrice: salePrice, balance: balance,
                objectName: objectName, objectId: objectId,
                ownerName: ownerName, noticeId: noticeId,
                timestampMs: timestampMs,
                contentsFolderId: contentsFolderId,
                asyncContents: true)
    }

    /// 117A sale-field merge fix: an object update's saleType /
    /// salePrice overwrite unconditionally — a reset to
    /// not-for-sale (0/0) must not resurrect the old listing
    /// (the pre-117A zero-preserving merge did).
    static func saleFieldsAfterObjectUpdate(
        existingSaleType: Int, existingSalePrice: Int,
        incomingSaleType: Int, incomingSalePrice: Int
    ) -> (saleType: Int, salePrice: Int) {
        _ = (existingSaleType, existingSalePrice)
        // Cycle 610 adversarial probe: an invalid incoming
        // saleType (outside 0...3) is not-for-sale, never a
        // listing a `saleType > 0` consumer could count.
        guard (0...3).contains(incomingSaleType) else {
            return (0, 0)
        }
        return (incomingSaleType, max(0, incomingSalePrice))
    }

    // MARK: - RezObject (Messages.rezObject / rezInventoryItem)

    /// RezObject (Low 293) with authentic metadata. Null
    /// creator/owner substitute the agent; crc32 0 computes
    /// over the effective ids; a non-zero crc32 is packed
    /// verbatim (masked to 32 bits). Name/description cap at
    /// 254 characters (Android `take(254)`).
    static func rezObjectMessage(
        agentId: UUID, sessionId: UUID, itemId: UUID,
        folderId: UUID, assetId: UUID, invType: Int,
        assetType: Int, rayStart: (Float, Float, Float),
        rayEnd: (Float, Float, Float), name: String,
        description: String = "",
        groupId: UUID = UUID(uuidString: nullUuid)!,
        creatorId: UUID? = nil, ownerId: UUID? = nil,
        lastOwnerId: UUID = UUID(uuidString: nullUuid)!,
        baseMask: UInt32 = 0x7FFFFFFF,
        ownerMask: UInt32 = 0x7FFFFFFF, groupMask: UInt32 = 0,
        everyoneMask: UInt32 = 0,
        nextOwnerMask: UInt32 = 0x7FFFFFFF,
        groupOwned: Bool = false, flags: Int = 0,
        saleType: Int = 0, salePrice: Int = 0,
        creationDate: Int32 = 0, crc32: UInt32 = 0
    ) -> MacOutgoingMessage {
        let null = UUID(uuidString: nullUuid)!
        let effectiveCreator = (creatorId == nil || creatorId == null)
            ? agentId : creatorId!
        let effectiveOwner = (ownerId == nil || ownerId == null)
            ? agentId : ownerId!
        let effectiveCrc = crc32 != 0 ? crc32
            : MacInventoryItem.computeCrc32(
                itemId: itemId.uuidString.lowercased(),
                parentId: folderId.uuidString.lowercased(),
                creatorId: effectiveCreator.uuidString.lowercased(),
                ownerId: effectiveOwner.uuidString.lowercased(),
                lastOwnerId: lastOwnerId.uuidString.lowercased(),
                groupId: groupId.uuidString.lowercased(),
                baseMask: baseMask, ownerMask: ownerMask,
                everyoneMask: everyoneMask, groupMask: groupMask,
                nextOwnerMask: nextOwnerMask,
                assetId: assetId.uuidString.lowercased(),
                assetType: assetType, invType: invType,
                flags: flags, salePrice: salePrice,
                saleType: saleType, creationDate: creationDate)
        var w = MacWireWriter()
        w.uuid(agentId); w.uuid(sessionId); w.uuid(groupId)
        // RezData
        w.uuid(null) // FromTaskID
        w.u8(1) // BypassRaycast
        w.vec3(rayStart.0, rayStart.1, rayStart.2)
        w.vec3(rayEnd.0, rayEnd.1, rayEnd.2)
        w.uuid(null) // RayTargetID
        w.u8(0) // RayEndIsIntersection
        w.u8(1) // RezSelected
        w.u8(0) // RemoveItem
        w.u32(UInt32(bitPattern: Int32(truncatingIfNeeded: flags)))
        w.u32(groupMask); w.u32(everyoneMask); w.u32(nextOwnerMask)
        // InventoryData
        w.uuid(itemId); w.uuid(folderId)
        w.uuid(effectiveCreator); w.uuid(effectiveOwner)
        w.uuid(groupId)
        w.u32(baseMask); w.u32(ownerMask); w.u32(groupMask)
        w.u32(everyoneMask); w.u32(nextOwnerMask)
        w.bool(groupOwned)
        w.uuid(assetId) // TransactionID
        w.u8(assetType & 0xFF); w.u8(invType & 0xFF)
        w.u32(UInt32(bitPattern: Int32(truncatingIfNeeded: flags)))
        w.u8(saleType & 0xFF); w.s32(Int32(salePrice))
        w.str1(String(name.prefix(254)))
        w.str1(String(description.prefix(254)))
        w.s32(creationDate); w.u32(effectiveCrc)
        return MacOutgoingMessage(
            id: rezObjectId, body: w.bytes, reliable: true)
    }

    /// Rez an inventory item with its authentic metadata
    /// (Android `rezInventoryItem`): null creator/owner become
    /// the agent on the wire, while the packed CRC is the
    /// item's `effectiveCrc32` computed BEFORE that
    /// substitution — Android passes it explicitly, verbatim.
    static func rezInventoryItemMessage(
        agentId: UUID, sessionId: UUID, item: MacInventoryItem,
        rayStart: (Float, Float, Float),
        rayEnd: (Float, Float, Float)
    ) -> MacOutgoingMessage {
        func uuid(_ s: String) -> UUID {
            UUID(uuidString: s) ?? UUID(uuidString: nullUuid)!
        }
        return rezObjectMessage(
            agentId: agentId, sessionId: sessionId,
            itemId: uuid(item.id), folderId: uuid(item.parentId),
            assetId: uuid(item.assetId ?? nullUuid),
            invType: item.invType, assetType: item.assetType,
            rayStart: rayStart, rayEnd: rayEnd, name: item.name,
            description: item.description,
            groupId: uuid(item.groupId),
            creatorId: item.creatorId == nullUuid
                ? agentId : uuid(item.creatorId),
            ownerId: item.ownerId == nullUuid
                ? agentId : uuid(item.ownerId),
            lastOwnerId: uuid(item.lastOwnerId),
            baseMask: item.baseMask, ownerMask: item.ownerMask,
            groupMask: item.groupMask,
            everyoneMask: item.everyoneMask,
            nextOwnerMask: item.nextOwnerMask,
            groupOwned: item.groupOwned, flags: item.flags,
            saleType: item.saleType, salePrice: item.salePrice,
            creationDate: item.creationDate,
            crc32: item.effectiveCrc32)
    }

    // MARK: - AIS metadata parsing (ViewerSession fetch parse)

    /// Android `parseSaleType`: strings not/none/0,
    /// orig/original/1, copy/2, cntn/contents/3 (trimmed,
    /// lowercased), else integer parse, else 0. Cycle 610
    /// adversarial probe: only 0...3 are sale types
    /// (LLSaleInfo EForSale); an out-of-range number or
    /// numeric string (4, 99, -2) normalizes to 0
    /// not-for-sale instead of passing through for a
    /// `saleType > 0` consumer to count as for-sale while
    /// the label reads Not for sale.
    static func parseSaleType(rawNumber: Int?) -> Int {
        guard let rawNumber, (0...3).contains(rawNumber)
        else { return 0 }
        return rawNumber
    }

    static func parseSaleType(rawString: String?) -> Int {
        guard let raw = rawString else { return 0 }
        switch raw.trimmingCharacters(in: .whitespaces).lowercased() {
        case "not", "none", "0": return 0
        case "orig", "original", "1": return 1
        case "copy", "2": return 2
        case "cntn", "contents", "3": return 3
        default:
            let parsed = Int(raw.trimmingCharacters(
                in: .whitespaces)) ?? 0
            return (0...3).contains(parsed) ? parsed : 0
        }
    }

    /// Android `parseCreationDate`: epoch number, Date, integer
    /// string, or ISO-8601 instant string; else 0.
    static func parseCreationDate(epochSeconds: Int?) -> Int32 {
        Int32(truncatingIfNeeded: epochSeconds ?? 0)
    }

    static func parseCreationDate(rawString: String?) -> Int32 {
        guard let raw = rawString else { return 0 }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if let value = Int(trimmed) {
            return Int32(truncatingIfNeeded: value)
        }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: trimmed) {
            return Int32(truncatingIfNeeded:
                Int(date.timeIntervalSince1970))
        }
        return 0
    }

    /// AIS item metadata with Android's defaults: creator null,
    /// owner the agent, last-owner/group null, groupOwned
    /// false, base/owner/next masks 0x7FFFFFFF, group/everyone
    /// 0; crc is the parsed value when non-zero, else computed
    /// over the assembled fields.
    static func aisItemMetadata(
        agentId: String, itemId: String, parentId: String,
        assetId: String?, assetType: Int, invType: Int,
        flags: Int = 0,
        creatorId: String? = nil, ownerId: String? = nil,
        lastOwnerId: String? = nil, groupId: String? = nil,
        groupOwned: Bool? = nil,
        baseMask: UInt32? = nil, ownerMask: UInt32? = nil,
        groupMask: UInt32? = nil, everyoneMask: UInt32? = nil,
        nextOwnerMask: UInt32? = nil,
        saleType: Int = 0, salePrice: Int = 0,
        creationDate: Int32 = 0, parsedCrc: UInt32 = 0
    ) -> (creatorId: String, ownerId: String,
          lastOwnerId: String, groupId: String,
          groupOwned: Bool, baseMask: UInt32, ownerMask: UInt32,
          groupMask: UInt32, everyoneMask: UInt32,
          nextOwnerMask: UInt32, crc32: UInt32) {
        let creator = creatorId ?? nullUuid
        let owner = ownerId ?? agentId
        let lastOwner = lastOwnerId ?? nullUuid
        let group = groupId ?? nullUuid
        let base = baseMask ?? 0x7FFFFFFF
        let own = ownerMask ?? 0x7FFFFFFF
        let grp = groupMask ?? 0
        let every = everyoneMask ?? 0
        let next = nextOwnerMask ?? 0x7FFFFFFF
        let crc = parsedCrc != 0 ? parsedCrc
            : MacInventoryItem.computeCrc32(
                itemId: itemId, parentId: parentId,
                creatorId: creator, ownerId: owner,
                lastOwnerId: lastOwner, groupId: group,
                baseMask: base, ownerMask: own,
                everyoneMask: every, groupMask: grp,
                nextOwnerMask: next,
                assetId: assetId ?? nullUuid,
                assetType: assetType, invType: invType,
                flags: flags, salePrice: salePrice,
                saleType: saleType, creationDate: creationDate)
        return (creator, owner, lastOwner, group,
                groupOwned ?? false, base, own, grp, every, next,
                crc)
    }
}
